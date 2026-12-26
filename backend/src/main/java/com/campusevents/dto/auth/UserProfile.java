package com.campusevents.dto.auth;

import com.campusevents.entity.AppUser;

public record UserProfile(
        Long id,
        String username,
        String realName,
        String role
) {
    public static UserProfile from(AppUser user) {
        return new UserProfile(user.getId(), user.getUsername(), user.getRealName(), user.getRole());
    }
}
