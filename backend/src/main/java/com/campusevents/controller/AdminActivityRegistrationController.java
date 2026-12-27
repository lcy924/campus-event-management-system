package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.common.PageResult;
import com.campusevents.dto.registration.AdminRegistrationResponse;
import com.campusevents.service.RegistrationService;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@Validated
@RestController
@RequestMapping("/api/admin/activities/{activityId}/registrations")
@PreAuthorize("hasRole('ADMIN')")
public class AdminActivityRegistrationController {

    private final RegistrationService registrationService;

    public AdminActivityRegistrationController(RegistrationService registrationService) {
        this.registrationService = registrationService;
    }

    @GetMapping
    public ApiResponse<PageResult<AdminRegistrationResponse>> list(
            @PathVariable Long activityId,
            @RequestParam(defaultValue = "1")
            @Min(value = 1, message = "页码必须大于 0")
            int page,
            @RequestParam(defaultValue = "20")
            @Min(value = 1, message = "每页数量至少为 1")
            @Max(value = 50, message = "每页数量不能超过 50")
            int size,
            @RequestParam(required = false)
            @Size(max = 20, message = "报名状态不能超过 20 个字符")
            String status
    ) {
        return ApiResponse.success(
                registrationService.pageForAdmin(activityId, page, size, status)
        );
    }
}
