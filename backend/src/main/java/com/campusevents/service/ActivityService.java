package com.campusevents.service;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.conditions.update.LambdaUpdateWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.campusevents.common.BusinessException;
import com.campusevents.common.PageResult;
import com.campusevents.dto.activity.ActivityRequest;
import com.campusevents.dto.activity.ActivityResponse;
import com.campusevents.entity.Activity;
import com.campusevents.mapper.ActivityMapper;
import com.campusevents.security.UserPrincipal;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.time.LocalDateTime;
import java.util.Locale;

@Service
public class ActivityService {

    public static final String STATUS_DRAFT = "DRAFT";
    public static final String STATUS_PUBLISHED = "PUBLISHED";
    public static final String STATUS_CANCELLED = "CANCELLED";

    private final ActivityMapper activityMapper;
    private final OperationLogService operationLogService;
    private final RegistrationService registrationService;
    private final CheckinService checkinService;

    public ActivityService(
            ActivityMapper activityMapper,
            OperationLogService operationLogService,
            RegistrationService registrationService,
            CheckinService checkinService
    ) {
        this.activityMapper = activityMapper;
        this.operationLogService = operationLogService;
        this.registrationService = registrationService;
        this.checkinService = checkinService;
    }

    @Transactional(readOnly = true)
    public PageResult<ActivityResponse> pagePublished(
            int page,
            int size,
            String keyword,
            String category
    ) {
        LocalDateTime now = activityMapper.selectDatabaseNow();
        LambdaQueryWrapper<Activity> query = Wrappers.<Activity>lambdaQuery()
                .eq(Activity::getStatus, STATUS_PUBLISHED)
                .gt(Activity::getEndTime, now);
        applyKeyword(query, keyword);
        if (StringUtils.hasText(category)) {
            query.eq(Activity::getCategory, category.trim());
        }
        query.orderByAsc(Activity::getStartTime).orderByAsc(Activity::getId);

        Page<Activity> result = activityMapper.selectPage(new Page<>(page, size), query);
        return PageResult.from(result, ActivityResponse::from);
    }

    @Transactional(readOnly = true)
    public PageResult<ActivityResponse> pageForAdmin(
            int page,
            int size,
            String keyword,
            String status
    ) {
        LambdaQueryWrapper<Activity> query = Wrappers.lambdaQuery();
        if (StringUtils.hasText(status)) {
            query.eq(Activity::getStatus, normalizeStatus(status));
        }
        applyKeyword(query, keyword);
        query.orderByDesc(Activity::getCreatedAt).orderByDesc(Activity::getId);

        Page<Activity> result = activityMapper.selectPage(new Page<>(page, size), query);
        return PageResult.from(result, ActivityResponse::from);
    }

    @Transactional(readOnly = true)
    public ActivityResponse getPublished(Long id) {
        Activity activity = requireActivity(id);
        if (!STATUS_PUBLISHED.equals(activity.getStatus())) {
            throw BusinessException.notFound("活动不存在或尚未发布");
        }
        return ActivityResponse.from(activity);
    }

    @Transactional(readOnly = true)
    public ActivityResponse getForAdmin(Long id) {
        return ActivityResponse.from(requireActivity(id));
    }

    @Transactional
    public ActivityResponse create(ActivityRequest request, UserPrincipal operator) {
        validateSchedule(request);

        Activity activity = new Activity();
        applyRequest(activity, request);
        activity.setStatus(STATUS_DRAFT);
        activity.setCreatedBy(operator.getId());
        activityMapper.insert(activity);

        operationLogService.record(
                operator,
                "ACTIVITY_CREATE",
                activity.getId(),
                "创建活动草稿《" + activity.getTitle() + "》"
        );
        return ActivityResponse.from(requireActivity(activity.getId()));
    }

    @Transactional
    public ActivityResponse update(Long id, ActivityRequest request, UserPrincipal operator) {
        Activity existing = requireActivity(id);
        if (!STATUS_DRAFT.equals(existing.getStatus())) {
            throw BusinessException.conflict("只有草稿状态的活动可以编辑");
        }
        validateSchedule(request);

        LambdaUpdateWrapper<Activity> update = Wrappers.<Activity>lambdaUpdate()
                .eq(Activity::getId, id)
                .eq(Activity::getStatus, STATUS_DRAFT)
                .set(Activity::getTitle, request.title())
                .set(Activity::getCategory, request.category())
                .set(Activity::getDescription, request.description())
                .set(Activity::getLocation, request.location())
                .set(Activity::getStartTime, request.startTime())
                .set(Activity::getEndTime, request.endTime())
                .set(Activity::getRegistrationDeadline, request.registrationDeadline())
                .set(Activity::getCapacity, request.capacity())
                .set(Activity::getOrganizer, request.organizer());
        if (activityMapper.update(null, update) == 0) {
            throw BusinessException.conflict("活动状态已变化，请刷新后重试");
        }

        operationLogService.record(
                operator,
                "ACTIVITY_UPDATE",
                id,
                "编辑活动草稿《" + request.title() + "》"
        );
        return ActivityResponse.from(requireActivity(id));
    }

    @Transactional
    public ActivityResponse publish(Long id, UserPrincipal operator) {
        Activity existing = requireActivity(id);
        if (!STATUS_DRAFT.equals(existing.getStatus())) {
            throw BusinessException.conflict("只有草稿状态的活动可以发布");
        }

        LocalDateTime now = activityMapper.selectDatabaseNow();
        if (!existing.getRegistrationDeadline().isAfter(now)) {
            throw BusinessException.conflict("报名截止时间已过，无法发布该活动");
        }
        if (!existing.getStartTime().isAfter(now)) {
            throw BusinessException.conflict("活动开始时间已过，无法发布该活动");
        }

        LambdaUpdateWrapper<Activity> update = Wrappers.<Activity>lambdaUpdate()
                .eq(Activity::getId, id)
                .eq(Activity::getStatus, STATUS_DRAFT)
                .set(Activity::getStatus, STATUS_PUBLISHED)
                .set(Activity::getPublishedAt, now);
        if (activityMapper.update(null, update) == 0) {
            throw BusinessException.conflict("活动状态已变化，请刷新后重试");
        }

        operationLogService.record(
                operator,
                "ACTIVITY_PUBLISH",
                id,
                "发布活动《" + existing.getTitle() + "》"
        );
        return ActivityResponse.from(requireActivity(id));
    }

    @Transactional
    public ActivityResponse cancel(Long id, UserPrincipal operator) {
        Activity existing = id == null || id <= 0 ? null : activityMapper.selectByIdForUpdate(id);
        if (existing == null) {
            throw BusinessException.notFound("活动不存在");
        }
        if (STATUS_CANCELLED.equals(existing.getStatus())) {
            throw BusinessException.conflict("活动已取消，无需重复操作");
        }
        if (!STATUS_DRAFT.equals(existing.getStatus()) && !STATUS_PUBLISHED.equals(existing.getStatus())) {
            throw BusinessException.conflict("当前活动状态不允许取消");
        }

        LocalDateTime now = activityMapper.selectDatabaseNow();
        LambdaUpdateWrapper<Activity> update = Wrappers.<Activity>lambdaUpdate()
                .eq(Activity::getId, id)
                .in(Activity::getStatus, STATUS_DRAFT, STATUS_PUBLISHED)
                .set(Activity::getStatus, STATUS_CANCELLED)
                .set(Activity::getCancelledAt, now);
        if (activityMapper.update(null, update) == 0) {
            throw BusinessException.conflict("活动状态已变化，请刷新后重试");
        }
        checkinService.closeOnActivityCancellation(id, now);
        int cancelledRegistrations = registrationService.cancelOnActivityCancellation(id, now);

        operationLogService.record(
                operator,
                "ACTIVITY_CANCEL",
                id,
                "取消活动《" + existing.getTitle() + "》"
                        + (cancelledRegistrations > 0
                        ? "，同时取消 " + cancelledRegistrations + " 条报名或候补记录"
                        : "")
        );
        return ActivityResponse.from(requireActivity(id));
    }

    private Activity requireActivity(Long id) {
        Activity activity = id == null || id <= 0 ? null : activityMapper.selectById(id);
        if (activity == null) {
            throw BusinessException.notFound("活动不存在");
        }
        return activity;
    }

    private void applyRequest(Activity activity, ActivityRequest request) {
        activity.setTitle(request.title());
        activity.setCategory(request.category());
        activity.setDescription(request.description());
        activity.setLocation(request.location());
        activity.setStartTime(request.startTime());
        activity.setEndTime(request.endTime());
        activity.setRegistrationDeadline(request.registrationDeadline());
        activity.setCapacity(request.capacity());
        activity.setOrganizer(request.organizer());
    }

    private void validateSchedule(ActivityRequest request) {
        if (!request.startTime().isBefore(request.endTime())) {
            throw BusinessException.badRequest("活动结束时间必须晚于开始时间");
        }
        if (request.registrationDeadline().isAfter(request.startTime())) {
            throw BusinessException.badRequest("报名截止时间不得晚于活动开始时间");
        }
    }

    private void applyKeyword(LambdaQueryWrapper<Activity> query, String keyword) {
        if (!StringUtils.hasText(keyword)) {
            return;
        }
        String value = keyword.trim();
        query.and(wrapper -> wrapper
                .like(Activity::getTitle, value)
                .or().like(Activity::getCategory, value)
                .or().like(Activity::getLocation, value)
                .or().like(Activity::getOrganizer, value));
    }

    private String normalizeStatus(String status) {
        String normalized = status.trim().toUpperCase(Locale.ROOT);
        if (!STATUS_DRAFT.equals(normalized)
                && !STATUS_PUBLISHED.equals(normalized)
                && !STATUS_CANCELLED.equals(normalized)) {
            throw BusinessException.badRequest("不支持的活动状态");
        }
        return normalized;
    }
}
