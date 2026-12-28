package com.campusevents.dto.checkin;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record AdminCheckinOpenResponse(
        Long activityId,
        Long sessionId,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime expiresAt,
        String qrContent,
        String qrImageDataUrl
) {
}
