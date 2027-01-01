package com.campusevents.cli;

import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.PrintStream;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.sql.SQLException;
import java.util.Base64;
import java.util.concurrent.atomic.AtomicInteger;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class CreateAdminCliTest {

    private static final SecureRandom RANDOM = new SecureRandom();

    @Test
    void rejectsReservedDemoUsernamesBeforeHashingOrOpeningDatabase() {
        AtomicInteger connectionAttempts = new AtomicInteger();
        CreateAdminCli.ConnectionFactory factory = () -> {
            connectionAttempts.incrementAndGet();
            throw new SQLException("must not be called");
        };

        for (String username : new String[]{"admin", "ADMIN", "AdMiN", "student", "STUDENT"}) {
            Captured result = invoke(username, randomPassword().getBytes(StandardCharsets.UTF_8), factory);

            assertTrue(result.exitCode() == CreateAdminCli.EXIT_INPUT_ERROR);
            assertFalse(result.stdout().contains("created"));
            assertFalse(result.stderr().contains("Production admin created"));
        }
        assertTrue(connectionAttempts.get() == 0);
    }

    @Test
    void rejectsInvalidAndSqlMetacharacterUsernames() {
        AtomicInteger connectionAttempts = new AtomicInteger();
        CreateAdminCli.ConnectionFactory factory = () -> {
            connectionAttempts.incrementAndGet();
            throw new SQLException("must not be called");
        };

        for (String username : new String[]{
                "ab",
                "-leading-hyphen",
                "ops'; DROP TABLE app_user; --",
                "ops admin",
                "a".repeat(51)
        }) {
            Captured result = invoke(username, randomPassword().getBytes(StandardCharsets.UTF_8), factory);
            assertTrue(result.exitCode() == CreateAdminCli.EXIT_INPUT_ERROR);
            assertFalse(result.stdout().contains("created"));
        }
        assertTrue(connectionAttempts.get() == 0);
    }

    @Test
    void rejectsPasswordsOutsideBcryptByteLimitsAndMalformedUtf8() {
        AtomicInteger connectionAttempts = new AtomicInteger();
        CreateAdminCli.ConnectionFactory factory = () -> {
            connectionAttempts.incrementAndGet();
            throw new SQLException("must not be called");
        };

        byte[][] invalidPasswords = {
                "A".repeat(CreateAdminCli.MIN_PASSWORD_BYTES - 1).getBytes(StandardCharsets.UTF_8),
                "A".repeat(CreateAdminCli.MAX_PASSWORD_BYTES + 1).getBytes(StandardCharsets.UTF_8),
                "\u5bc6\u7801".repeat(13).getBytes(StandardCharsets.UTF_8),
                new byte[]{-61, -61, -61, -61, -61, -61, -61, -61, -61, -61, -61, -61}
        };

        for (byte[] password : invalidPasswords) {
            Captured result = invoke("prod.ops", password, factory);
            assertTrue(result.exitCode() == CreateAdminCli.EXIT_INPUT_ERROR);
            assertFalse(result.stdout().contains("created"));
        }
        assertTrue(connectionAttempts.get() == 0);
    }

    @Test
    void acceptsExactlyTwelveAndSeventyTwoUtf8Bytes() {
        AtomicInteger connectionAttempts = new AtomicInteger();
        CreateAdminCli.ConnectionFactory factory = () -> {
            connectionAttempts.incrementAndGet();
            throw new SQLException("must not be called");
        };

        for (byte[] password : new byte[][]{
                "A".repeat(CreateAdminCli.MIN_PASSWORD_BYTES).getBytes(StandardCharsets.UTF_8),
                "A".repeat(CreateAdminCli.MAX_PASSWORD_BYTES).getBytes(StandardCharsets.UTF_8)
        }) {
            Captured result = invoke("prod.ops", password, factory);
            assertTrue(result.exitCode() == CreateAdminCli.EXIT_DATABASE_ERROR);
        }
        assertTrue(connectionAttempts.get() == 2);
    }

    @Test
    void enforcesStrictBcryptVersionCostLengthAndAlphabet() {
        BCryptPasswordEncoder encoder = new BCryptPasswordEncoder(CreateAdminCli.BCRYPT_COST);
        String valid = encoder.encode(randomPassword());

        assertTrue(CreateAdminCli.isValidBcryptHash(valid));
        assertTrue(CreateAdminCli.isValidBcryptHash(valid.replaceFirst("^\\$2a\\$", "\\$2b\\$")));
        assertTrue(CreateAdminCli.isValidBcryptHash(valid.replaceFirst("^\\$2a\\$", "\\$2y\\$")));
        assertFalse(CreateAdminCli.isValidBcryptHash(valid.replaceFirst("^\\$2a\\$12\\$", "\\$2x\\$12\\$")));
        assertFalse(CreateAdminCli.isValidBcryptHash(new BCryptPasswordEncoder(10).encode(randomPassword())));
        assertFalse(CreateAdminCli.isValidBcryptHash(valid.substring(0, valid.length() - 1)));
        assertFalse(CreateAdminCli.isValidBcryptHash(valid + "A"));
        assertFalse(CreateAdminCli.isValidBcryptHash(valid.substring(0, valid.length() - 1) + "!"));
        assertFalse(CreateAdminCli.isValidBcryptHash(null));
    }

    @Test
    void databaseConnectionFailureNeverReportsSuccess() {
        String password = randomPassword();
        CreateAdminCli.ConnectionFactory factory = () -> {
            throw new SQLException("simulated connection failure");
        };

        Captured result = invoke("prod.ops", password.getBytes(StandardCharsets.UTF_8), factory);

        assertTrue(result.exitCode() == CreateAdminCli.EXIT_DATABASE_ERROR);
        assertTrue(result.stdout().isEmpty());
        assertTrue(result.stderr().contains("Administrator was not created"));
        assertFalse(result.stderr().contains("Production admin created"));
        assertFalse(result.stderr().contains(password));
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

    private static String randomPassword() {
        byte[] bytes = new byte[18];
        RANDOM.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    record Captured(int exitCode, String stdout, String stderr) {
    }
}
