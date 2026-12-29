package com.campusevents.dto.operation;

import com.fasterxml.jackson.annotation.JsonFormat;

import java.time.LocalDateTime;

public record OperationLogResponse(
        Long id,
        Long userId,
        String username,
        String action,
        String targetType,
        Long targetId,
        String detail,
        @JsonFormat(pattern = "yyyy-MM-dd HH:mm:ss")
        LocalDateTime createdAt
) {
}
