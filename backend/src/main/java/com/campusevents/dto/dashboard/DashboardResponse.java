package com.campusevents.dto.dashboard;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;
import java.util.List;

public record DashboardResponse(
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime generatedAt,
        long activityCount,
        long publishedActivityCount,
        long draftActivityCount,
        long cancelledActivityCount,
        long formalRegistrationCount,
        long waitlistCount,
        long checkedInCount,
        long publishedCapacity,
        double registrationRate,
        double checkinRate,
        List<CategoryStat> categories,
        List<HotActivity> hotActivities
) {

    public record CategoryStat(
            String category,
            long activityCount,
            long capacity,
            long formalRegistrationCount,
            long waitlistCount,
            long checkedInCount,
            double registrationRate,
            double checkinRate
    ) {
    }

    public record HotActivity(
            Long id,
            String title,
            String category,
            String status,
            @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
            LocalDateTime startTime,
            long capacity,
            long formalRegistrationCount,
            long waitlistCount,
            long checkedInCount,
            double registrationRate,
            double checkinRate
    ) {
    }
}
