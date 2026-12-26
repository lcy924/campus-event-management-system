package com.campusevents.dto.activity;

import com.fasterxml.jackson.annotation.JsonFormat;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

import java.time.LocalDateTime;

public record ActivityRequest(
        @NotBlank(message = "请输入活动标题")
        @Size(min = 2, max = 120, message = "活动标题长度需在 2-120 个字符之间")
        String title,

        @NotBlank(message = "请选择活动分类")
        @Size(max = 50, message = "活动分类不能超过 50 个字符")
        String category,

        @NotBlank(message = "请输入活动介绍")
        @Size(max = 2000, message = "活动介绍不能超过 2000 个字符")
        String description,

        @NotBlank(message = "请输入活动地点")
        @Size(max = 160, message = "活动地点不能超过 160 个字符")
        String location,

        @NotNull(message = "请选择活动开始时间")
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime startTime,

        @NotNull(message = "请选择活动结束时间")
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime endTime,

        @NotNull(message = "请选择报名截止时间")
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime registrationDeadline,

        @NotNull(message = "请输入活动容量")
        @Min(value = 1, message = "活动容量至少为 1 人")
        @Max(value = 5000, message = "活动容量不能超过 5000 人")
        Integer capacity,

        @NotBlank(message = "请输入主办方")
        @Size(max = 100, message = "主办方不能超过 100 个字符")
        String organizer
) {
    public ActivityRequest {
        title = trim(title);
        category = trim(category);
        description = trim(description);
        location = trim(location);
        organizer = trim(organizer);
    }

    private static String trim(String value) {
        return value == null ? null : value.trim();
    }
}
