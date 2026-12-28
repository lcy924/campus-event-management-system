package com.campusevents.dto.checkin;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

public record CheckinRequest(
        @NotBlank(message = "签到凭证不能为空")
        @Size(max = 64, message = "签到凭证格式错误")
        String token
) {
}
