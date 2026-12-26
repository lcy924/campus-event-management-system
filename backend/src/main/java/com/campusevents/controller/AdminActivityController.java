package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.common.PageResult;
import com.campusevents.dto.activity.ActivityRequest;
import com.campusevents.dto.activity.ActivityResponse;
import com.campusevents.security.UserPrincipal;
import com.campusevents.service.ActivityService;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@Validated
@RestController
@RequestMapping("/api/admin/activities")
@PreAuthorize("hasRole('ADMIN')")
public class AdminActivityController {

    private final ActivityService activityService;

    public AdminActivityController(ActivityService activityService) {
        this.activityService = activityService;
    }

    @GetMapping
    public ApiResponse<PageResult<ActivityResponse>> list(
            @RequestParam(defaultValue = "1")
            @Min(value = 1, message = "页码必须大于 0")
            int page,
            @RequestParam(defaultValue = "10")
            @Min(value = 1, message = "每页数量至少为 1")
            @Max(value = 50, message = "每页数量不能超过 50")
            int size,
            @RequestParam(required = false)
            @Size(max = 60, message = "搜索关键词不能超过 60 个字符")
            String keyword,
            @RequestParam(required = false)
            @Size(max = 20, message = "状态名称不能超过 20 个字符")
            String status
    ) {
        return ApiResponse.success(activityService.pageForAdmin(page, size, keyword, status));
    }

    @GetMapping("/{id}")
    public ApiResponse<ActivityResponse> detail(@PathVariable Long id) {
        return ApiResponse.success(activityService.getForAdmin(id));
    }

    @PostMapping
    public ApiResponse<ActivityResponse> create(
            @Valid @RequestBody ActivityRequest request,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(activityService.create(request, principal));
    }

    @PutMapping("/{id}")
    public ApiResponse<ActivityResponse> update(
            @PathVariable Long id,
            @Valid @RequestBody ActivityRequest request,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(activityService.update(id, request, principal));
    }

    @PostMapping("/{id}/publish")
    public ApiResponse<ActivityResponse> publish(
            @PathVariable Long id,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(activityService.publish(id, principal));
    }

    @PostMapping("/{id}/cancel")
    public ApiResponse<ActivityResponse> cancel(
            @PathVariable Long id,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(activityService.cancel(id, principal));
    }
}
