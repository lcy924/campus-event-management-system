package com.campusevents.dto.registration;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record RegistrationSummaryResponse(
        Long activityId,
        Long registrationId,
        String myStatus,
        Integer capacity,
        long registeredCount,
        long waitlistedCount,
        long remainingCapacity,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime queueAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime registeredAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime cancelledAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime checkedInAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime updatedAt
) {
}
