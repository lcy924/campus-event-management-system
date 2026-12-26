package com.campusevents.dto.auth;

public record LoginResponse(
        String token,
        String tokenType,
        long expiresInSeconds,
        UserProfile user
) {
}
