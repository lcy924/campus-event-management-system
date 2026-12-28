package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.dto.checkin.AdminCheckinOpenResponse;
import com.campusevents.dto.checkin.AdminCheckinSummaryResponse;
import com.campusevents.security.UserPrincipal;
import com.campusevents.service.CheckinService;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/admin/activities/{activityId}/check-in")
@PreAuthorize("hasRole('ADMIN')")
public class AdminActivityCheckinController {

    private final CheckinService checkinService;

    public AdminActivityCheckinController(CheckinService checkinService) {
        this.checkinService = checkinService;
    }

    @GetMapping
    public ApiResponse<AdminCheckinSummaryResponse> summary(@PathVariable Long activityId) {
        return ApiResponse.success(checkinService.summary(activityId));
    }

    @PostMapping("/open")
    public ApiResponse<AdminCheckinOpenResponse> open(
            @PathVariable Long activityId,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(checkinService.open(activityId, principal));
    }

    @PostMapping("/close")
    public ApiResponse<AdminCheckinSummaryResponse> close(
            @PathVariable Long activityId,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(checkinService.close(activityId, principal));
    }
}
