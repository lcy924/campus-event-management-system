package com.campusevents.cli;

import com.campusevents.entity.AppUser;
import com.campusevents.security.UserPrincipal;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.condition.EnabledIfEnvironmentVariable;
import org.springframework.security.core.GrantedAuthority;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Proxy;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Statement;
import java.sql.Timestamp;
import java.util.Base64;
import java.util.Set;
import java.util.stream.Collectors;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertNotEquals;
import static org.junit.jupiter.api.Assertions.assertThrows;
import static org.junit.jupiter.api.Assertions.assertTrue;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

@EnabledIfEnvironmentVariable(named = "ADMIN_CLI_TEST_DB_URL", matches = ".+")
class CreateAdminCliIntegrationTest {

    private static final SecureRandom RANDOM = new SecureRandom();
    private static final String ADMIN_REAL_NAME = "\u7cfb\u7edf\u7ba1\u7406\u5458";

    private static String jdbcUrl;
    private static String dbUsername;
    private static String dbPassword;

    @BeforeAll
    static void prepareIsolatedTestDatabase() throws SQLException {
        jdbcUrl = System.getenv("ADMIN_CLI_TEST_DB_URL");
        dbUsername = System.getenv("ADMIN_CLI_TEST_DB_USERNAME");
        dbPassword = System.getenv("ADMIN_CLI_TEST_DB_PASSWORD");

        assumeTrue(jdbcUrl != null && jdbcUrl.startsWith("jdbc:mysql://"));
        assumeTrue(dbUsername != null && !dbUsername.isBlank());
        assumeTrue(dbPassword != null);

        String databaseName = databaseName(jdbcUrl);
        assertTrue(databaseName.endsWith("_test"), "Integration tests require a dedicated *_test database");
        assertNotEquals("campus_events", databaseName);

        try (Connection connection = openConnection(); Statement statement = connection.createStatement()) {
            statement.execute("""
                    CREATE TABLE IF NOT EXISTS app_user (
                      id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
                      username VARCHAR(50) NOT NULL,
                      password_hash VARCHAR(100) NOT NULL,
                      real_name VARCHAR(50) NOT NULL,
                      role VARCHAR(20) NOT NULL,
                      enabled TINYINT(1) NOT NULL DEFAULT 1,
                      created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
                      updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                      PRIMARY KEY (id),
                      UNIQUE KEY uk_app_user_username (username),
                      KEY idx_app_user_role (role)
                    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
                    """);
        }
    }

    @BeforeEach
    void clearTestTable() throws SQLException {
        try (Connection connection = openConnection(); Statement statement = connection.createStatement()) {
            statement.executeUpdate("TRUNCATE TABLE app_user");
        }
    }

    @Test
    void createsAdminThatBackendBcryptAndRoleMappingAccept() throws SQLException {
        String username = uniqueUsername();
        String password = randomPassword();

        Captured result = invoke(username, password.getBytes(StandardCharsets.UTF_8), CreateAdminCliIntegrationTest::openConnection);

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_SUCCESS);
        assertTrue(result.stdout().contains(username));
        assertFalse(result.stdout().contains(password));
        assertFalse(result.stdout().contains("$2"));
        assertFalse(result.stderr().contains(password));

        StoredUser stored = loadUser(username);
        assertTrue(CreateAdminCli.isValidBcryptHash(stored.passwordHash()));
        assertEquals(ADMIN_REAL_NAME, stored.realName());
        assertEquals("ADMIN", stored.role());
        assertTrue(stored.enabled());

        BCryptPasswordEncoder backendEncoder = new BCryptPasswordEncoder();
        assertTrue(backendEncoder.matches(password, stored.passwordHash()));
        assertFalse(backendEncoder.matches(password + "x", stored.passwordHash()));

        UserPrincipal principal = new UserPrincipal(toAppUser(stored));
        Set<String> authorities = principal.getAuthorities().stream()
                .map(GrantedAuthority::getAuthority)
                .collect(Collectors.toSet());
        assertTrue(authorities.contains("ROLE_ADMIN"));
        assertTrue(principal.isEnabled());
        assertTrue(principal.getPassword().equals(stored.passwordHash()));
        assertEquals(1, rowCount());
    }

    @Test
    void preservesLeadingAndTrailingSpacesAndSpecialPasswordCharacters() throws SQLException {
        String username = uniqueUsername();
        String password = "  " + randomPassword() + "\"'!;#--  ";

        Captured result = invoke(username, password.getBytes(StandardCharsets.UTF_8), CreateAdminCliIntegrationTest::openConnection);

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_SUCCESS);
        StoredUser stored = loadUser(username);
        BCryptPasswordEncoder backendEncoder = new BCryptPasswordEncoder();
        assertTrue(backendEncoder.matches(password, stored.passwordHash()));
        assertFalse(backendEncoder.matches(password.trim(), stored.passwordHash()));
        assertEquals(1, rowCount());
    }

    @Test
    void duplicateFailureLeavesEveryOriginalFieldUnchanged() throws Exception {
        String username = uniqueUsername();
        String originalPassword = randomPassword();
        String originalHash = new BCryptPasswordEncoder().encode(originalPassword);
        insertFixture(username, originalHash, "\u539f\u6709\u7528\u6237", "STUDENT", 0);
        StoredUser before = loadUser(username);

        Thread.sleep(1100L);
        Captured result = invoke(
                username,
                randomPassword().getBytes(StandardCharsets.UTF_8),
                CreateAdminCliIntegrationTest::openConnection
        );

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_DUPLICATE_USERNAME);
        assertTrue(result.stdout().isEmpty());
        assertTrue(result.stderr().contains("username already exists"));
        assertFalse(result.stderr().contains("Production admin created"));

        StoredUser after = loadUser(username);
        assertTrue(after.id() == before.id());
        assertTrue(after.username().equals(before.username()));
        assertTrue(after.passwordHash().equals(before.passwordHash()));
        assertTrue(after.realName().equals(before.realName()));
        assertTrue(after.role().equals(before.role()));
        assertTrue(after.enabled() == before.enabled());
        assertTrue(after.createdAt().equals(before.createdAt()));
        assertTrue(after.updatedAt().equals(before.updatedAt()));
        assertEquals("STUDENT", after.role());
        assertFalse(after.enabled());
        assertEquals(1, rowCount());
    }

    @Test
    void reservedDemoNamesCannotModifyDisabledDemoRows() throws SQLException {
        String originalHash = new BCryptPasswordEncoder().encode(randomPassword());
        insertFixture("admin", originalHash, "Demo Admin", "ADMIN", 0);
        StoredUser before = loadUser("admin");

        Captured result = invoke(
                "AdMiN",
                randomPassword().getBytes(StandardCharsets.UTF_8),
                CreateAdminCliIntegrationTest::openConnection
        );

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_INPUT_ERROR);
        assertTrue(result.stdout().isEmpty());
        StoredUser after = loadUser("admin");
        assertTrue(after.passwordHash().equals(before.passwordHash()));
        assertTrue(after.role().equals(before.role()));
        assertTrue(after.enabled() == before.enabled());
        assertTrue(after.updatedAt().equals(before.updatedAt()));
        assertEquals(1, rowCount());
    }

    @Test
    void sqlMetacharacterUsernameIsRejectedBeforeDatabaseAccess() throws SQLException {
        insertFixture("existing.admin", new BCryptPasswordEncoder().encode(randomPassword()), "Existing", "STUDENT", 0);
        StoredUser before = loadUser("existing.admin");

        Captured result = invoke(
                "x'); UPDATE app_user SET enabled=1; --",
                randomPassword().getBytes(StandardCharsets.UTF_8),
                CreateAdminCliIntegrationTest::openConnection
        );

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_INPUT_ERROR);
        assertTrue(result.stdout().isEmpty());
        StoredUser after = loadUser("existing.admin");
        assertTrue(after.passwordHash().equals(before.passwordHash()));
        assertTrue(after.role().equals(before.role()));
        assertTrue(after.enabled() == before.enabled());
        assertEquals(1, rowCount());
    }

    @Test
    void preparedStatementBindsMetacharactersAsLiteralData() throws SQLException {
        insertFixture("existing.admin", new BCryptPasswordEncoder().encode(randomPassword()), "Existing", "STUDENT", 0);
        String hostileLiteral = "odd.name' OR '1'='1";
        String passwordHash = new BCryptPasswordEncoder(CreateAdminCli.BCRYPT_COST).encode(randomPassword());

        CreateAdminCli.insertAdminRow(CreateAdminCliIntegrationTest::openConnection, hostileLiteral, passwordHash);

        StoredUser stored = loadUser(hostileLiteral);
        assertEquals(hostileLiteral, stored.username());
        assertEquals("ADMIN", stored.role());
        assertTrue(stored.enabled());
        assertTrue(loadUser("existing.admin").role().equals("STUDENT"));
        assertEquals(2, rowCount());
    }

    @Test
    void rollbackRemovesUncommittedRowAndNeverReportsSuccessWhenCommitFails() throws SQLException {
        String username = uniqueUsername();
        String password = randomPassword();
        CreateAdminCli.ConnectionFactory failingCommitFactory = () -> {
            Connection delegate = openConnection();
            return (Connection) Proxy.newProxyInstance(
                    Connection.class.getClassLoader(),
                    new Class<?>[]{Connection.class},
                    (proxy, method, args) -> {
                        if ("commit".equals(method.getName())) {
                            throw new SQLException("simulated commit failure");
                        }
                        try {
                            return method.invoke(delegate, args);
                        } catch (InvocationTargetException exception) {
                            throw exception.getCause();
                        }
                    }
            );
        };

        Captured result = invoke(username, password.getBytes(StandardCharsets.UTF_8), failingCommitFactory);

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_DATABASE_ERROR);
        assertTrue(result.stdout().isEmpty());
        assertTrue(result.stderr().contains("Administrator was not created"));
        assertEquals(0, rowCount());
    }

    @Test
    void insertFailureOtherThanDuplicateLeavesNoPartialAccount() throws SQLException {
        String passwordHash = new BCryptPasswordEncoder().encode(randomPassword());
        try (Connection connection = openConnection()) {
            assertThrows(SQLException.class, () -> CreateAdminCli.insertAdminRow(
                    () -> connection,
                    "a".repeat(51),
                    passwordHash
            ));
        }
        assertEquals(0, rowCount());
    }

    private static Captured invoke(
            String username,
            byte[] password,
            CreateAdminCli.ConnectionFactory factory
    ) {
        ByteArrayOutputStream stdout = new ByteArrayOutputStream();
        ByteArrayOutputStream stderr = new ByteArrayOutputStream();
        int exitCode;
        try (PrintStream out = new PrintStream(stdout, true, StandardCharsets.UTF_8);
             PrintStream err = new PrintStream(stderr, true, StandardCharsets.UTF_8)) {
            exitCode = CreateAdminCli.run(
                    new String[]{username},
                    new ByteArrayInputStream(password),
                    out,
                    err,
                    factory
            );
        }
        return new Captured(
                exitCode,
                stdout.toString(StandardCharsets.UTF_8),
                stderr.toString(StandardCharsets.UTF_8)
        );
    }

    private static Connection openConnection() throws SQLException {
        return DriverManager.getConnection(jdbcUrl, dbUsername, dbPassword);
    }

    private static String databaseName(String url) {
        int pathStart = url.indexOf('/', "jdbc:mysql://".length());
        assertTrue(pathStart > 0);
        String path = url.substring(pathStart + 1);
        int queryStart = path.indexOf('?');
        return queryStart >= 0 ? path.substring(0, queryStart) : path;
    }

    private static void insertFixture(
            String username,
            String passwordHash,
            String realName,
            String role,
            int enabled
    ) throws SQLException {
        String sql = "INSERT INTO app_user (username, password_hash, real_name, role, enabled) VALUES (?, ?, ?, ?, ?)";
        try (Connection connection = openConnection(); PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setString(1, username);
            statement.setString(2, passwordHash);
            statement.setString(3, realName);
            statement.setString(4, role);
            statement.setInt(5, enabled);
            assertTrue(statement.executeUpdate() == 1);
        }
    }

    private static StoredUser loadUser(String username) throws SQLException {
        String sql = """
                SELECT id, username, password_hash, real_name, role, enabled, created_at, updated_at
                FROM app_user
                WHERE username = ?
                """;
        try (Connection connection = openConnection(); PreparedStatement statement = connection.prepareStatement(sql)) {
            statement.setString(1, username);
            try (ResultSet resultSet = statement.executeQuery()) {
                assertTrue(resultSet.next(), "Expected test user to exist");
                return new StoredUser(
                        resultSet.getLong("id"),
                        resultSet.getString("username"),
                        resultSet.getString("password_hash"),
                        resultSet.getString("real_name"),
                        resultSet.getString("role"),
                        resultSet.getBoolean("enabled"),
                        resultSet.getTimestamp("created_at"),
                        resultSet.getTimestamp("updated_at")
                );
            }
        }
    }

    private static AppUser toAppUser(StoredUser stored) {
        AppUser user = new AppUser();
        user.setId(stored.id());
        user.setUsername(stored.username());
        user.setPasswordHash(stored.passwordHash());
        user.setRealName(stored.realName());
        user.setRole(stored.role());
        user.setEnabled(stored.enabled());
        user.setCreatedAt(stored.createdAt().toLocalDateTime());
        user.setUpdatedAt(stored.updatedAt().toLocalDateTime());
        return user;
    }

    private static int rowCount() throws SQLException {
        try (Connection connection = openConnection();
             Statement statement = connection.createStatement();
             ResultSet resultSet = statement.executeQuery("SELECT COUNT(*) FROM app_user")) {
            assertTrue(resultSet.next());
            return resultSet.getInt(1);
        }
    }

    private static String uniqueUsername() {
        byte[] bytes = new byte[4];
        RANDOM.nextBytes(bytes);
        return "prod.admin." + java.util.HexFormat.of().formatHex(bytes);
    }

    private static String randomPassword() {
        byte[] bytes = new byte[18];
        RANDOM.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    record Captured(int exitCode, String stdout, String stderr) {
    }

    record StoredUser(
            long id,
            String username,
            String passwordHash,
            String realName,
            String role,
            boolean enabled,
            Timestamp createdAt,
            Timestamp updatedAt
    ) {
    }
}
