package com.campusevents.cli;

import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.security.crypto.password.PasswordEncoder;

import java.io.IOException;
import java.io.InputStream;
import java.io.PrintStream;
import java.nio.ByteBuffer;
import java.nio.charset.CharacterCodingException;
import java.nio.charset.CodingErrorAction;
import java.nio.charset.StandardCharsets;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.SQLException;
import java.util.Arrays;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

public final class CreateAdminCli {

    static final int EXIT_SUCCESS = 0;
    static final int EXIT_INPUT_ERROR = 2;
    static final int EXIT_DUPLICATE_USERNAME = 3;
    static final int EXIT_DATABASE_ERROR = 4;

    static final int MIN_PASSWORD_BYTES = 12;
    static final int MAX_PASSWORD_BYTES = 72;
    static final int BCRYPT_COST = 12;

    private static final String ADMIN_ROLE = "ADMIN";
    private static final String ADMIN_REAL_NAME = "\u7cfb\u7edf\u7ba1\u7406\u5458";
    private static final Set<String> RESERVED_USERNAMES = Set.of("admin", "student");
    private static final Pattern USERNAME_PATTERN =
            Pattern.compile("\\A[A-Za-z0-9][A-Za-z0-9._-]{2,49}\\z");
    private static final Pattern BCRYPT_PATTERN =
            Pattern.compile("\\A\\$2[aby]\\$" + BCRYPT_COST + "\\$[./A-Za-z0-9]{53}\\z");
    private static final String INSERT_SQL =
            "INSERT INTO app_user (username, password_hash, real_name, role, enabled) VALUES (?, ?, ?, ?, ?)";

    private CreateAdminCli() {
    }

    public static void main(String[] args) {
        int exitCode = run(
                args,
                System.in,
                System.out,
                System.err,
                CreateAdminCli::openConfiguredConnection
        );
        if (exitCode != EXIT_SUCCESS) {
            System.exit(exitCode);
        }
    }

    static int run(
            String[] args,
            InputStream passwordInput,
            PrintStream out,
            PrintStream err,
            ConnectionFactory connectionFactory
    ) {
        if (args.length != 1 || !isAllowedUsername(args[0])) {
            err.println("Administrator was not created: invalid or reserved username.");
            return EXIT_INPUT_ERROR;
        }
        String username = args[0];

        byte[] passwordBytes = null;
        try {
            passwordBytes = passwordInput.readNBytes(MAX_PASSWORD_BYTES + 1);
            if (passwordBytes.length < MIN_PASSWORD_BYTES || passwordBytes.length > MAX_PASSWORD_BYTES) {
                err.println("Administrator was not created: password must be 12-72 UTF-8 bytes.");
                return EXIT_INPUT_ERROR;
            }

            String rawPassword = decodeUtf8Strictly(passwordBytes);
            PasswordEncoder encoder = new BCryptPasswordEncoder(BCRYPT_COST);
            String passwordHash = encoder.encode(rawPassword);
            if (!isValidBcryptHash(passwordHash) || !encoder.matches(rawPassword, passwordHash)) {
                err.println("Administrator was not created: password hashing verification failed.");
                return EXIT_INPUT_ERROR;
            }

            insertAdminRow(connectionFactory, username, passwordHash);
            out.println("Production admin created: " + username);
            return EXIT_SUCCESS;
        } catch (CharacterCodingException | IllegalArgumentException exception) {
            err.println("Administrator was not created: password input is invalid.");
            return EXIT_INPUT_ERROR;
        } catch (IOException exception) {
            err.println("Administrator was not created: unable to read password input.");
            return EXIT_INPUT_ERROR;
        } catch (SQLException exception) {
            if (isDuplicateKey(exception)) {
                err.println("Administrator was not created: username already exists.");
                return EXIT_DUPLICATE_USERNAME;
            }
            err.println("Administrator was not created: database transaction failed.");
            return EXIT_DATABASE_ERROR;
        } finally {
            if (passwordBytes != null) {
                Arrays.fill(passwordBytes, (byte) 0);
            }
        }
    }

    static boolean isAllowedUsername(String username) {
        if (username == null || !USERNAME_PATTERN.matcher(username).matches()) {
            return false;
        }
        return !RESERVED_USERNAMES.contains(username.toLowerCase(Locale.ROOT));
    }

    static boolean isValidBcryptHash(String encoded) {
        return encoded != null && BCRYPT_PATTERN.matcher(encoded).matches();
    }

    static void insertAdminRow(
            ConnectionFactory connectionFactory,
            String username,
            String bcryptHash
    ) throws SQLException {
        try (Connection connection = connectionFactory.open()) {
            connection.setAutoCommit(false);
            try {
                try (PreparedStatement statement = connection.prepareStatement(INSERT_SQL)) {
                    statement.setString(1, username);
                    statement.setString(2, bcryptHash);
                    statement.setString(3, ADMIN_REAL_NAME);
                    statement.setString(4, ADMIN_ROLE);
                    statement.setInt(5, 1);

                    int insertedRows = statement.executeUpdate();
                    if (insertedRows != 1) {
                        throw new SQLException("Unexpected administrator insert count");
                    }
                }
                connection.commit();
            } catch (SQLException exception) {
                try {
                    connection.rollback();
                } catch (SQLException rollbackException) {
                    exception.addSuppressed(rollbackException);
                }
                throw exception;
            }
        }
    }

    private static String decodeUtf8Strictly(byte[] passwordBytes) throws CharacterCodingException {
        return StandardCharsets.UTF_8.newDecoder()
                .onMalformedInput(CodingErrorAction.REPORT)
                .onUnmappableCharacter(CodingErrorAction.REPORT)
                .decode(ByteBuffer.wrap(passwordBytes))
                .toString();
    }

    private static boolean isDuplicateKey(SQLException exception) {
        return exception.getErrorCode() == 1062
                && exception.getSQLState() != null
                && exception.getSQLState().startsWith("23");
    }

    private static Connection openConfiguredConnection() throws SQLException {
        String url = System.getenv("DB_URL");
        String username = System.getenv("DB_USERNAME");
        String password = System.getenv("DB_PASSWORD");
        if (isBlank(url) || isBlank(username) || password == null) {
            throw new SQLException("Database configuration is unavailable");
        }

        try {
            Class.forName("com.mysql.cj.jdbc.Driver");
        } catch (ClassNotFoundException exception) {
            throw new SQLException("Database driver is unavailable", exception);
        }
        return DriverManager.getConnection(url, username, password);
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    @FunctionalInterface
    interface ConnectionFactory {
        Connection open() throws SQLException;
    }
}
