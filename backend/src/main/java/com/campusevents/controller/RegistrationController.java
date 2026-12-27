package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.common.PageResult;
import com.campusevents.dto.registration.MyRegistrationResponse;
import com.campusevents.dto.registration.RegistrationSummaryResponse;
import com.campusevents.security.UserPrincipal;
import com.campusevents.service.RegistrationService;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@Validated
@RestController
@RequestMapping("/api")
@PreAuthorize("hasRole('STUDENT')")
public class RegistrationController {

    private final RegistrationService registrationService;

    public RegistrationController(RegistrationService registrationService) {
        this.registrationService = registrationService;
    }

    @PostMapping("/activities/{id}/registrations")
    public ApiResponse<RegistrationSummaryResponse> register(
            @PathVariable Long id,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(registrationService.register(id, principal));
    }

    @GetMapping("/activities/{id}/registrations/me")
    public ApiResponse<RegistrationSummaryResponse> summary(
            @PathVariable Long id,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(registrationService.getSummary(id, principal));
    }

    @DeleteMapping("/activities/{id}/registrations/me")
    public ApiResponse<RegistrationSummaryResponse> cancel(
            @PathVariable Long id,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(registrationService.cancel(id, principal));
    }

    @GetMapping("/registrations/me")
    public ApiResponse<PageResult<MyRegistrationResponse>> mine(
            @RequestParam(defaultValue = "1")
            @Min(value = 1, message = "页码必须大于 0")
            int page,
            @RequestParam(defaultValue = "10")
            @Min(value = 1, message = "每页数量至少为 1")
            @Max(value = 20, message = "每页数量不能超过 20")
            int size,
            @RequestParam(required = false)
            @Size(max = 20, message = "报名状态不能超过 20 个字符")
            String status,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(registrationService.pageMine(page, size, status, principal));
    }
}
