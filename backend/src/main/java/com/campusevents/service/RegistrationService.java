package com.campusevents.service;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.conditions.update.LambdaUpdateWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.campusevents.common.BusinessException;
import com.campusevents.common.PageResult;
import com.campusevents.dto.activity.ActivityResponse;
import com.campusevents.dto.registration.AdminRegistrationResponse;
import com.campusevents.dto.registration.MyRegistrationResponse;
import com.campusevents.dto.registration.RegistrationSummaryResponse;
import com.campusevents.entity.Activity;
import com.campusevents.entity.AppUser;
import com.campusevents.entity.Registration;
import com.campusevents.mapper.ActivityMapper;
import com.campusevents.mapper.AppUserMapper;
import com.campusevents.mapper.RegistrationMapper;
import com.campusevents.security.UserPrincipal;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDateTime;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

@Service
public class RegistrationService {

    public static final String STATUS_REGISTERED = "REGISTERED";
    public static final String STATUS_WAITLISTED = "WAITLISTED";
    public static final String STATUS_CANCELLED = "CANCELLED";
    public static final String STATUS_CHECKED_IN = "CHECKED_IN";

    private final ActivityMapper activityMapper;
    private final RegistrationMapper registrationMapper;
    private final AppUserMapper appUserMapper;

    public RegistrationService(
            ActivityMapper activityMapper,
            RegistrationMapper registrationMapper,
            AppUserMapper appUserMapper
    ) {
        this.activityMapper = activityMapper;
        this.registrationMapper = registrationMapper;
        this.appUserMapper = appUserMapper;
    }

    @Transactional
    public RegistrationSummaryResponse register(Long activityId, UserPrincipal student) {
        requireStudent(student);
        Activity activity = lockActivity(activityId);
        LocalDateTime now = registrationMapper.selectDatabaseNow();
        validateRegistrationOpen(activity, now);

        Registration existing = registrationMapper.selectByActivityAndUser(activityId, student.getId());
        if (existing != null && !STATUS_CANCELLED.equals(existing.getStatus())) {
            String message = STATUS_REGISTERED.equals(existing.getStatus())
                    ? "您已正式报名该活动，请勿重复报名"
                    : STATUS_WAITLISTED.equals(existing.getStatus())
                    ? "您已在该活动的候补队列中"
                    : STATUS_CHECKED_IN.equals(existing.getStatus())
                    ? "您已完成签到，请勿重复报名"
                    : "当前报名状态不允许重复报名";
            throw BusinessException.conflict(message);
        }

        long registeredCount = registrationMapper.countOccupiedForActivity(activityId);
        boolean hasSpot = registeredCount < activity.getCapacity();
        String targetStatus = hasSpot ? STATUS_REGISTERED : STATUS_WAITLISTED;
        LocalDateTime queueAt = hasSpot ? null : nextQueueAt(activityId);
        LocalDateTime registeredAt = hasSpot ? now : null;

        if (existing == null) {
            Registration registration = new Registration();
            registration.setActivityId(activityId);
            registration.setUserId(student.getId());
            registration.setStatus(targetStatus);
            registration.setQueueAt(queueAt);
            registration.setRegisteredAt(registeredAt);
            registrationMapper.insert(registration);
            existing = registration;
        } else {
            int updated = registrationMapper.update(
                    null,
                    Wrappers.<Registration>lambdaUpdate()
                            .eq(Registration::getId, existing.getId())
                            .eq(Registration::getStatus, STATUS_CANCELLED)
                            .set(Registration::getStatus, targetStatus)
                            .set(Registration::getQueueAt, queueAt)
                            .set(Registration::getRegisteredAt, registeredAt)
                            .set(Registration::getCancelledAt, null)
            );
            if (updated != 1) {
                throw BusinessException.conflict("报名状态已变化，请刷新后重试");
            }
        }

        Registration saved = registrationMapper.selectById(existing.getId());
        return buildSummary(activity, saved);
    }

    @Transactional
    public RegistrationSummaryResponse cancel(Long activityId, UserPrincipal student) {
        requireStudent(student);
        Activity activity = lockActivity(activityId);
        LocalDateTime now = registrationMapper.selectDatabaseNow();
        validateCancellationOpen(activity, now);

        Registration existing = registrationMapper.selectByActivityAndUser(activityId, student.getId());
        if (existing == null) {
            throw BusinessException.notFound("未找到该活动的报名记录");
        }
        if (STATUS_CANCELLED.equals(existing.getStatus())) {
            throw BusinessException.conflict("您已取消该活动，请勿重复取消");
        }
        if (STATUS_CHECKED_IN.equals(existing.getStatus())) {
            throw BusinessException.conflict("您已完成签到，不能取消报名");
        }
        if (!STATUS_REGISTERED.equals(existing.getStatus())
                && !STATUS_WAITLISTED.equals(existing.getStatus())) {
            throw BusinessException.conflict("当前报名状态不允许取消");
        }

        boolean wasRegistered = STATUS_REGISTERED.equals(existing.getStatus());
        int cancelled = registrationMapper.update(
                null,
                Wrappers.<Registration>lambdaUpdate()
                        .eq(Registration::getId, existing.getId())
                        .eq(Registration::getStatus, existing.getStatus())
                        .set(Registration::getStatus, STATUS_CANCELLED)
                        .set(Registration::getQueueAt, null)
                        .set(Registration::getCancelledAt, now)
        );
        if (cancelled != 1) {
            throw BusinessException.conflict("报名状态已变化，请刷新后重试");
        }

        if (wasRegistered) {
            long registeredCount = registrationMapper.countOccupiedForActivity(activityId);
            if (registeredCount < activity.getCapacity()) {
                promoteFirstWaitlisted(activityId, now);
            }
        }

        Registration saved = registrationMapper.selectById(existing.getId());
        return buildSummary(activity, saved);
    }

    @Transactional(readOnly = true)
    public RegistrationSummaryResponse getSummary(Long activityId, UserPrincipal student) {
        requireStudent(student);
        Activity activity = requireActivity(activityId);
        if (!ActivityService.STATUS_PUBLISHED.equals(activity.getStatus())) {
            throw BusinessException.notFound("活动不存在或尚未发布");
        }
        Registration registration = registrationMapper.selectByActivityAndUser(activityId, student.getId());
        return buildSummary(activity, registration);
    }

    @Transactional(readOnly = true)
    public PageResult<MyRegistrationResponse> pageMine(
            int page,
            int size,
            String status,
            UserPrincipal student
    ) {
        requireStudent(student);
        String normalizedStatus = normalizeOptionalStatus(status);
        LambdaQueryWrapper<Registration> query = Wrappers.<Registration>lambdaQuery()
                .eq(Registration::getUserId, student.getId());
        if (normalizedStatus != null) {
            query.eq(Registration::getStatus, normalizedStatus);
        }
        query.orderByDesc(Registration::getUpdatedAt).orderByDesc(Registration::getId);

        Page<Registration> result = registrationMapper.selectPage(new Page<>(page, size), query);
        Map<Long, Activity> activities = loadActivities(result.getRecords());
        List<MyRegistrationResponse> records = result.getRecords().stream()
                .map(registration -> new MyRegistrationResponse(
                        registration.getId(),
                        registration.getStatus(),
                        registration.getQueueAt(),
                        registration.getRegisteredAt(),
                        registration.getCancelledAt(),
                        registration.getCheckedInAt(),
                        registration.getCreatedAt(),
                        registration.getUpdatedAt(),
                        ActivityResponse.from(activities.get(registration.getActivityId()))
                ))
                .toList();
        return new PageResult<>(
                records,
                result.getTotal(),
                result.getCurrent(),
                result.getSize(),
                result.getPages()
        );
    }

    @Transactional(readOnly = true)
    public PageResult<AdminRegistrationResponse> pageForAdmin(
            Long activityId,
            int page,
            int size,
            String status
    ) {
        requireActivity(activityId);
        String normalizedStatus = normalizeOptionalStatus(status);
        LambdaQueryWrapper<Registration> query = Wrappers.<Registration>lambdaQuery()
                .eq(Registration::getActivityId, activityId);
        if (normalizedStatus != null) {
            query.eq(Registration::getStatus, normalizedStatus);
        }
        applyAdminOrder(query, normalizedStatus);

        Page<Registration> result = registrationMapper.selectPage(new Page<>(page, size), query);
        Map<Long, AppUser> users = loadUsers(result.getRecords());
        List<AdminRegistrationResponse> records = result.getRecords().stream()
                .map(registration -> {
                    AppUser user = users.get(registration.getUserId());
                    return new AdminRegistrationResponse(
                            registration.getId(),
                            registration.getActivityId(),
                            registration.getUserId(),
                            user.getUsername(),
                            user.getRealName(),
                            registration.getStatus(),
                            registration.getQueueAt(),
                            registration.getRegisteredAt(),
                            registration.getCancelledAt(),
                            registration.getCheckedInAt(),
                            registration.getCreatedAt(),
                            registration.getUpdatedAt()
                    );
                })
                .toList();
        return new PageResult<>(
                records,
                result.getTotal(),
                result.getCurrent(),
                result.getSize(),
                result.getPages()
        );
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public int cancelOnActivityCancellation(Long activityId, LocalDateTime now) {
        LambdaUpdateWrapper<Registration> update = Wrappers.<Registration>lambdaUpdate()
                .eq(Registration::getActivityId, activityId)
                .in(Registration::getStatus, STATUS_REGISTERED, STATUS_WAITLISTED)
                .set(Registration::getStatus, STATUS_CANCELLED)
                .set(Registration::getQueueAt, null)
                .set(Registration::getCancelledAt, now);
        return registrationMapper.update(null, update);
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

    private void requireStudent(UserPrincipal principal) {
        if (principal == null || !"STUDENT".equals(principal.getRole())) {
            throw new BusinessException(HttpStatus.FORBIDDEN, "只有学生可以执行报名操作");
        }
    }

    private void validateRegistrationOpen(Activity activity, LocalDateTime now) {
        if (!ActivityService.STATUS_PUBLISHED.equals(activity.getStatus())) {
            throw BusinessException.conflict("活动当前不可报名");
        }
        if (!now.isBefore(activity.getRegistrationDeadline())) {
            throw BusinessException.conflict("报名截止时间已过");
        }
        if (!now.isBefore(activity.getStartTime())) {
            throw BusinessException.conflict("活动已开始，无法报名");
        }
    }

    private void validateCancellationOpen(Activity activity, LocalDateTime now) {
        if (!ActivityService.STATUS_PUBLISHED.equals(activity.getStatus())) {
            throw BusinessException.conflict("活动当前不可取消报名");
        }
        if (!now.isBefore(activity.getStartTime())) {
            throw BusinessException.conflict("活动已开始，无法取消报名");
        }
    }

    private LocalDateTime nextQueueAt(Long activityId) {
        LocalDateTime tail = registrationMapper.selectQueueTailForUpdate(activityId);
        if (tail == null) {
            return registrationMapper.selectDatabaseNow();
        }
        return registrationMapper.selectQueueTimeAfterTail(tail);
    }

    private void promoteFirstWaitlisted(Long activityId, LocalDateTime now) {
        Registration next = registrationMapper.selectFirstWaitlistedForUpdate(activityId);
        if (next == null) {
            return;
        }
        int promoted = registrationMapper.update(
                null,
                Wrappers.<Registration>lambdaUpdate()
                        .eq(Registration::getId, next.getId())
                        .eq(Registration::getStatus, STATUS_WAITLISTED)
                        .set(Registration::getStatus, STATUS_REGISTERED)
                        .set(Registration::getQueueAt, null)
                        .set(Registration::getRegisteredAt, now)
                        .set(Registration::getCancelledAt, null)
        );
        if (promoted != 1) {
            throw BusinessException.conflict("候补递补失败，请重试");
        }
    }

    private RegistrationSummaryResponse buildSummary(Activity activity, Registration registration) {
        long registeredCount = registrationMapper.countOccupiedForActivity(activity.getId());
        long waitlistedCount = registrationMapper.countByActivityAndStatus(
                activity.getId(),
                STATUS_WAITLISTED
        );
        long remainingCapacity = Math.max(0L, activity.getCapacity() - registeredCount);
        if (registration == null) {
            return new RegistrationSummaryResponse(
                    activity.getId(),
                    null,
                    null,
                    activity.getCapacity(),
                    registeredCount,
                    waitlistedCount,
                    remainingCapacity,
                    null,
                    null,
                    null,
                    null,
                    null
            );
        }
        return new RegistrationSummaryResponse(
                activity.getId(),
                registration.getId(),
                registration.getStatus(),
                activity.getCapacity(),
                registeredCount,
                waitlistedCount,
                remainingCapacity,
                registration.getQueueAt(),
                registration.getRegisteredAt(),
                registration.getCancelledAt(),
                registration.getCheckedInAt(),
                registration.getUpdatedAt()
        );
    }

    private String normalizeOptionalStatus(String status) {
        if (!StringUtils.hasText(status)) {
            return null;
        }
        String normalized = status.trim().toUpperCase(Locale.ROOT);
        if (!STATUS_REGISTERED.equals(normalized)
                && !STATUS_WAITLISTED.equals(normalized)
                && !STATUS_CHECKED_IN.equals(normalized)
                && !STATUS_CANCELLED.equals(normalized)) {
            throw BusinessException.badRequest("不支持的报名状态");
        }
        return normalized;
    }

    private void applyAdminOrder(LambdaQueryWrapper<Registration> query, String status) {
        if (STATUS_REGISTERED.equals(status)) {
            query.orderByAsc(Registration::getRegisteredAt).orderByAsc(Registration::getId);
            return;
        }
        if (STATUS_WAITLISTED.equals(status)) {
            query.orderByAsc(Registration::getQueueAt).orderByAsc(Registration::getId);
            return;
        }
        if (STATUS_CHECKED_IN.equals(status)) {
            query.orderByDesc(Registration::getCheckedInAt).orderByDesc(Registration::getId);
            return;
        }
        if (STATUS_CANCELLED.equals(status)) {
            query.orderByDesc(Registration::getCancelledAt).orderByDesc(Registration::getId);
            return;
        }
        query.orderByDesc(Registration::getUpdatedAt).orderByDesc(Registration::getId);
    }

    private Map<Long, Activity> loadActivities(List<Registration> registrations) {
        List<Long> ids = registrations.stream()
                .map(Registration::getActivityId)
                .distinct()
                .toList();
        if (ids.isEmpty()) {
            return Map.of();
        }
        return activityMapper.selectBatchIds(ids).stream()
                .collect(Collectors.toMap(Activity::getId, Function.identity()));
    }

    private Map<Long, AppUser> loadUsers(List<Registration> registrations) {
        List<Long> ids = registrations.stream()
                .map(Registration::getUserId)
                .distinct()
                .toList();
        if (ids.isEmpty()) {
            return Map.of();
        }
        return appUserMapper.selectBatchIds(ids).stream()
                .collect(Collectors.toMap(AppUser::getId, Function.identity()));
    }
}
