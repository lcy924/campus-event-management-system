package com.campusevents.dto.checkin;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record AdminCheckinSummaryResponse(
        Long activityId,
        String state,
        Long sessionId,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime expiresAt,
        long uncheckedCount,
        long checkedInCount,
        long eligibleCount,
        double checkinRate,
        long remainingSeconds,
        boolean canOpen
) {
}
