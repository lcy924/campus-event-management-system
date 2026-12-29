package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.common.PageResult;
import com.campusevents.dto.operation.OperationLogResponse;
import com.campusevents.service.OperationLogService;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@Validated
@RestController
@RequestMapping("/api/admin/operation-logs")
@PreAuthorize("hasRole('ADMIN')")
public class AdminOperationLogController {

    private final OperationLogService operationLogService;

    public AdminOperationLogController(OperationLogService operationLogService) {
        this.operationLogService = operationLogService;
    }

    @GetMapping
    public ApiResponse<PageResult<OperationLogResponse>> list(
            @RequestParam(defaultValue = "1")
            @Min(value = 1, message = "页码必须大于 0")
            int page,
            @RequestParam(defaultValue = "12")
            @Min(value = 1, message = "每页数量至少为 1")
            @Max(value = 50, message = "每页数量不能超过 50")
            int size,
            @RequestParam(required = false)
            @Size(max = 40, message = "操作类型不能超过 40 个字符")
            String action,
            @RequestParam(required = false)
            @Size(max = 60, message = "搜索关键词不能超过 60 个字符")
            String keyword
    ) {
        return ApiResponse.success(operationLogService.pageForAdmin(page, size, action, keyword));
    }
}
