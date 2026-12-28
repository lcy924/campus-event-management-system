package com.campusevents.service;

import org.springframework.stereotype.Service;
import org.springframework.util.StringUtils;

import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.util.Base64;

@Service
public class CheckinTokenService {

    private static final int TOKEN_BYTES = 32;

    private final SecureRandom secureRandom = new SecureRandom();

    public String generateToken() {
        byte[] bytes = new byte[TOKEN_BYTES];
        secureRandom.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }

    public byte[] hashToken(String token) {
        if (!StringUtils.hasText(token)) {
            return null;
        }
        try {
            byte[] decoded = Base64.getUrlDecoder().decode(token);
            if (decoded.length != TOKEN_BYTES) {
                return null;
            }
            return MessageDigest.getInstance("SHA-256").digest(decoded);
        } catch (IllegalArgumentException | NoSuchAlgorithmException ex) {
            return null;
        }
    }
}
