package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.common.PageResult;
import com.campusevents.dto.activity.ActivityResponse;
import com.campusevents.service.ActivityService;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@Validated
@RestController
@RequestMapping("/api/activities")
public class ActivityController {

    private final ActivityService activityService;

    public ActivityController(ActivityService activityService) {
        this.activityService = activityService;
    }

    @GetMapping
    public ApiResponse<PageResult<ActivityResponse>> list(
            @RequestParam(defaultValue = "1")
            @Min(value = 1, message = "页码必须大于 0")
            int page,
            @RequestParam(defaultValue = "12")
            @Min(value = 1, message = "每页数量至少为 1")
            @Max(value = 24, message = "每页数量不能超过 24")
            int size,
            @RequestParam(required = false)
            @Size(max = 60, message = "搜索关键词不能超过 60 个字符")
            String keyword,
            @RequestParam(required = false)
            @Size(max = 50, message = "分类名称不能超过 50 个字符")
            String category
    ) {
        return ApiResponse.success(activityService.pagePublished(page, size, keyword, category));
    }

    @GetMapping("/{id}")
    public ApiResponse<ActivityResponse> detail(@PathVariable Long id) {
        return ApiResponse.success(activityService.getPublished(id));
    }
}
