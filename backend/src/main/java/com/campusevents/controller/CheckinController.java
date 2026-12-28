package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import com.campusevents.dto.checkin.CheckinRequest;
import com.campusevents.dto.checkin.CheckinResponse;
import com.campusevents.security.UserPrincipal;
import com.campusevents.service.CheckinService;
import jakarta.validation.Valid;
import org.springframework.security.access.prepost.PreAuthorize;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/check-ins")
@PreAuthorize("hasRole('STUDENT')")
public class CheckinController {

    private final CheckinService checkinService;

    public CheckinController(CheckinService checkinService) {
        this.checkinService = checkinService;
    }

    @PostMapping
    public ApiResponse<CheckinResponse> checkIn(
            @Valid @RequestBody CheckinRequest request,
            @AuthenticationPrincipal UserPrincipal principal
    ) {
        return ApiResponse.success(checkinService.checkIn(request.token(), principal));
    }
}
