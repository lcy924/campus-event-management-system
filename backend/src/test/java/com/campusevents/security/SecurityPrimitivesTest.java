package com.campusevents.security;

import com.campusevents.entity.AppUser;
import org.junit.jupiter.api.Test;
import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

class SecurityPrimitivesTest {

    private static final String ADMIN_HASH = "$2a$10$ISbzCt5O31rBDVvixfPzHeBi4YLyJYKaOq2/Q9xJ.z.NcAAsfZvI2";
    private static final String STUDENT_HASH = "$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS";

    @Test
    void seededPasswordHashesMatchBcrypt() {
        BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();
        assertTrue(encoder.matches("Admin@123456", ADMIN_HASH));
        assertTrue(encoder.matches("Student@123456", STUDENT_HASH));
        assertFalse(encoder.matches("wrong-password", ADMIN_HASH));
    }

    @Test
    void jwtRoundTripPreservesIdentityAndRejectsTampering() {
        JwtService jwtService = new JwtService(
                "CampusEventsTestJwtSecretKeyMustContainAtLeastThirtyTwoBytes",
                30
        );
        AppUser user = new AppUser();
        user.setId(2L);
        user.setUsername("student");
        user.setPasswordHash(STUDENT_HASH);
        user.setRealName("林同学");
        user.setRole("STUDENT");
        user.setEnabled(true);
        UserPrincipal principal = new UserPrincipal(user);

        String token = jwtService.generateToken(principal);
        assertEquals("student", jwtService.extractUsername(token));
        assertTrue(jwtService.isTokenValid(token, principal));
        assertFalse(jwtService.isTokenValid(token + "tampered", principal));
        assertEquals(1800, jwtService.getExpirationSeconds());
    }
}
