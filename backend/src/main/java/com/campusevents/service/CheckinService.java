package com.campusevents.service;

import com.campusevents.common.BusinessException;
import com.campusevents.dto.checkin.AdminCheckinOpenResponse;
import com.campusevents.dto.checkin.AdminCheckinSummaryResponse;
import com.campusevents.dto.checkin.CheckinResponse;
import com.campusevents.entity.Activity;
import com.campusevents.entity.CheckinSession;
import com.campusevents.entity.Registration;
import com.campusevents.mapper.ActivityMapper;
import com.campusevents.mapper.CheckinSessionMapper;
import com.campusevents.mapper.RegistrationMapper;
import com.campusevents.security.UserPrincipal;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

import java.time.Duration;
import java.time.LocalDateTime;

@Service
public class CheckinService {

    public static final String STATE_NOT_OPENED = "NOT_OPENED";
    public static final String STATE_OPEN = "OPEN";
    public static final String STATE_EXPIRED = "EXPIRED";
    public static final String STATE_CLOSED = "CLOSED";

    private final ActivityMapper activityMapper;
    private final RegistrationMapper registrationMapper;
    private final CheckinSessionMapper checkinSessionMapper;
    private final CheckinTokenService tokenService;
    private final QrCodeService qrCodeService;
    private final OperationLogService operationLogService;
    private final int validityMinutes;
    private final String frontendUrl;

    public CheckinService(
            ActivityMapper activityMapper,
            RegistrationMapper registrationMapper,
            CheckinSessionMapper checkinSessionMapper,
            CheckinTokenService tokenService,
            QrCodeService qrCodeService,
            OperationLogService operationLogService,
            @Value("${app.checkin.validity-minutes:10}") int validityMinutes,
            @Value("${app.checkin.frontend-url:http://127.0.0.1:5173}") String frontendUrl
    ) {
        this.activityMapper = activityMapper;
        this.registrationMapper = registrationMapper;
        this.checkinSessionMapper = checkinSessionMapper;
        this.tokenService = tokenService;
        this.qrCodeService = qrCodeService;
        this.operationLogService = operationLogService;
        this.validityMinutes = validityMinutes;
        this.frontendUrl = frontendUrl;
    }

    @Transactional
    public AdminCheckinOpenResponse open(Long activityId, UserPrincipal operator) {
        requireAdmin(operator);
        Activity activity = lockActivity(activityId);
        LocalDateTime now = registrationMapper.selectDatabaseNow();
        validateActivityCheckinWindow(activity, now);
        if (validityMinutes <= 0) {
            throw new IllegalStateException("Check-in validity minutes must be positive");
        }

        int closed = checkinSessionMapper.closeAllOpenForActivity(activityId, now);
        String token = tokenService.generateToken();
        byte[] tokenHash = tokenService.hashToken(token);
        if (tokenHash == null) {
            throw new IllegalStateException("Generated check-in token is invalid");
        }

        LocalDateTime expiresAt = now.plusMinutes(validityMinutes);
        if (expiresAt.isAfter(activity.getEndTime())) {
            expiresAt = activity.getEndTime();
        }
        if (!expiresAt.isAfter(now)) {
            throw BusinessException.conflict("活动即将结束，无法开启签到");
        }

        CheckinSession session = new CheckinSession();
        session.setActivityId(activityId);
        session.setTokenHash(tokenHash);
        session.setCreatedBy(operator.getId());
        session.setExpiresAt(expiresAt);
        checkinSessionMapper.insert(session);

        String qrContent = normalizedFrontendUrl() + "/check-in#t=" + token;
        String qrImage = qrCodeService.toPngDataUrl(qrContent);
        operationLogService.record(
                operator,
                "CHECKIN_OPEN",
                activityId,
                (closed > 0 ? "重新生成" : "开启") + "活动签到二维码，有效至 "
                        + expiresAt.toString().replace('T', ' ')
        );
        return new AdminCheckinOpenResponse(
                activityId,
                session.getId(),
                expiresAt,
                qrContent,
                qrImage
        );
    }

    @Transactional
    public AdminCheckinSummaryResponse close(Long activityId, UserPrincipal operator) {
        requireAdmin(operator);
        Activity activity = lockActivity(activityId);
        LocalDateTime now = registrationMapper.selectDatabaseNow();
        int closed = checkinSessionMapper.closeAllOpenForActivity(activityId, now);
        if (closed == 0) {
            throw BusinessException.conflict("当前没有开放中的签到");
        }
        operationLogService.record(operator, "CHECKIN_CLOSE", activityId, "关闭活动签到");
        return buildSummary(activity, now);
    }

    @Transactional(readOnly = true)
    public AdminCheckinSummaryResponse summary(Long activityId) {
        Activity activity = requireActivity(activityId);
        return buildSummary(activity, registrationMapper.selectDatabaseNow());
    }

    @Transactional
    public CheckinResponse checkIn(String rawToken, UserPrincipal student) {
        requireStudent(student);
        byte[] tokenHash = tokenService.hashToken(rawToken);
        if (tokenHash == null) {
            throw BusinessException.badRequest("签到凭证无效");
        }

        // The immutable activity id is used only to choose the common activity lock.
        CheckinSession preview = checkinSessionMapper.selectByTokenHash(tokenHash);
        if (preview == null) {
            throw BusinessException.badRequest("签到凭证无效");
        }
        Activity activity = lockActivity(preview.getActivityId());
        CheckinSession session = checkinSessionMapper.selectByTokenHashForUpdate(tokenHash);
        LocalDateTime now = registrationMapper.selectDatabaseNow();
        validateSession(session, activity, now);
        validateActivityCheckinWindow(activity, now);

        Registration registration = registrationMapper.selectByActivityAndUserForUpdate(
                activity.getId(),
                student.getId()
        );
        if (registration == null) {
            throw BusinessException.conflict("您未正式报名该活动，不能签到");
        }
        if (RegistrationService.STATUS_CHECKED_IN.equals(registration.getStatus())
                || registration.getCheckedInAt() != null) {
            throw BusinessException.conflict("您已完成签到，请勿重复签到");
        }
        if (RegistrationService.STATUS_WAITLISTED.equals(registration.getStatus())) {
            throw BusinessException.conflict("候补用户不能签到，仅正式报名用户可以签到");
        }
        if (!RegistrationService.STATUS_REGISTERED.equals(registration.getStatus())) {
            throw BusinessException.conflict("当前报名状态不能签到");
        }

        int updated = registrationMapper.checkIn(registration.getId(), now);
        if (updated != 1) {
            throw BusinessException.conflict("签到状态已变化，请刷新后重试");
        }
        return new CheckinResponse(
                registration.getId(),
                activity.getId(),
                activity.getTitle(),
                RegistrationService.STATUS_CHECKED_IN,
                now
        );
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public int closeOnActivityCancellation(Long activityId, LocalDateTime now) {
        return checkinSessionMapper.closeAllOpenForActivity(activityId, now);
    }

    private AdminCheckinSummaryResponse buildSummary(Activity activity, LocalDateTime now) {
        CheckinSession latest = checkinSessionMapper.selectLatestByActivityId(activity.getId());
        String state = sessionState(latest, activity, now);
        long uncheckedCount = registrationMapper.countByActivityAndStatus(
                activity.getId(),
                RegistrationService.STATUS_REGISTERED
        );
        long checkedInCount = registrationMapper.countByActivityAndStatus(
                activity.getId(),
                RegistrationService.STATUS_CHECKED_IN
        );
        long eligibleCount = uncheckedCount + checkedInCount;
        double rate = eligibleCount == 0
                ? 0.0
                : Math.round((checkedInCount * 10000.0 / eligibleCount)) / 100.0;
        long remainingSeconds = STATE_OPEN.equals(state) && latest != null
                ? Math.max(0L, Duration.between(now, latest.getExpiresAt()).getSeconds())
                : 0L;
        boolean canOpen = ActivityService.STATUS_PUBLISHED.equals(activity.getStatus())
                && !now.isBefore(activity.getStartTime())
                && now.isBefore(activity.getEndTime());
        return new AdminCheckinSummaryResponse(
                activity.getId(),
                state,
                latest == null ? null : latest.getId(),
                latest == null ? null : latest.getExpiresAt(),
                uncheckedCount,
                checkedInCount,
                eligibleCount,
                rate,
                remainingSeconds,
                canOpen
        );
    }

    private String sessionState(
            CheckinSession latest,
            Activity activity,
            LocalDateTime now
    ) {
        if (latest == null) {
            return STATE_NOT_OPENED;
        }
        if (latest.getClosedAt() != null) {
            return STATE_CLOSED;
        }
        if (!latest.getExpiresAt().isAfter(now) || !now.isBefore(activity.getEndTime())) {
            return STATE_EXPIRED;
        }
        return STATE_OPEN;
    }

    private void validateSession(
            CheckinSession session,
            Activity activity,
            LocalDateTime now
    ) {
        if (session == null || !activity.getId().equals(session.getActivityId())) {
            throw BusinessException.badRequest("签到凭证无效");
        }
        if (session.getClosedAt() != null) {
            throw BusinessException.conflict("签到二维码已失效，请联系管理员重新生成");
        }
        if (!session.getExpiresAt().isAfter(now)) {
            throw BusinessException.conflict("签到二维码已过期，请联系管理员重新生成");
        }
    }

    private void validateActivityCheckinWindow(Activity activity, LocalDateTime now) {
        if (!ActivityService.STATUS_PUBLISHED.equals(activity.getStatus())) {
            throw BusinessException.conflict("当前活动不可签到");
        }
        if (now.isBefore(activity.getStartTime())) {
            throw BusinessException.conflict("活动尚未开始，暂不能签到");
        }
        if (!now.isBefore(activity.getEndTime())) {
            throw BusinessException.conflict("活动已结束，无法签到");
        }
    }

    private Activity lockActivity(Long activityId) {
        Activity activity = activityId == null || activityId <= 0
                ? null
                : activityMapper.selectByIdForUpdate(activityId);
        if (activity == null) {
            throw BusinessException.notFound("活动不存在");
        }
        return activity;
    }

    private Activity requireActivity(Long activityId) {
        Activity activity = activityId == null || activityId <= 0
                ? null
                : activityMapper.selectById(activityId);
        if (activity == null) {
            throw BusinessException.notFound("活动不存在");
        }
        return activity;
    }

    private String normalizedFrontendUrl() {
        String value = frontendUrl == null ? "" : frontendUrl.trim();
        while (value.endsWith("/")) {
            value = value.substring(0, value.length() - 1);
        }
        return value;
    }

    private void requireAdmin(UserPrincipal principal) {
        if (principal == null || !"ADMIN".equals(principal.getRole())) {
            throw new BusinessException(HttpStatus.FORBIDDEN, "只有管理员可以管理签到");
        }
    }

    private void requireStudent(UserPrincipal principal) {
        if (principal == null || !"STUDENT".equals(principal.getRole())) {
            throw new BusinessException(HttpStatus.FORBIDDEN, "只有学生可以签到");
        }
    }
}
