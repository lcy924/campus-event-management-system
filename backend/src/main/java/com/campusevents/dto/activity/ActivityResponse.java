package com.campusevents.dto.activity;

import com.campusevents.entity.Activity;
import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record ActivityResponse(
        Long id,
        String title,
        String category,
        String description,
        String location,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime startTime,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime endTime,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime registrationDeadline,
        Integer capacity,
        String organizer,
        String status,
        Long createdBy,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime publishedAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime cancelledAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime createdAt,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime updatedAt
) {
    public static ActivityResponse from(Activity activity) {
        return new ActivityResponse(
                activity.getId(),
                activity.getTitle(),
                activity.getCategory(),
                activity.getDescription(),
                activity.getLocation(),
                activity.getStartTime(),
                activity.getEndTime(),
                activity.getRegistrationDeadline(),
                activity.getCapacity(),
                activity.getOrganizer(),
                activity.getStatus(),
                activity.getCreatedBy(),
                activity.getPublishedAt(),
                activity.getCancelledAt(),
                activity.getCreatedAt(),
                activity.getUpdatedAt()
        );
    }
}
