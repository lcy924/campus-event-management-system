package com.campusevents.dto.checkin;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record CheckinResponse(
        Long registrationId,
        Long activityId,
        String activityTitle,
        String status,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime checkedInAt
) {
}
