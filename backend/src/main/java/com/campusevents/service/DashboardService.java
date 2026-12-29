package com.campusevents.service;

import com.campusevents.dto.dashboard.CategoryStatRow;
import com.campusevents.dto.dashboard.DashboardResponse;
import com.campusevents.dto.dashboard.DashboardSummaryRow;
import com.campusevents.dto.dashboard.HotActivityRow;
import com.campusevents.mapper.DashboardMapper;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.time.LocalDateTime;
import java.util.List;

@Service
public class DashboardService {

    private static final int HOT_ACTIVITY_LIMIT = 8;

    private final DashboardMapper dashboardMapper;

    public DashboardService(DashboardMapper dashboardMapper) {
        this.dashboardMapper = dashboardMapper;
    }

    @Transactional(readOnly = true)
    public DashboardResponse overview() {
        DashboardSummaryRow summary = dashboardMapper.selectSummary();
        long activityCount = value(summary.getActivityCount());
        long publishedActivityCount = value(summary.getPublishedActivityCount());
        long draftActivityCount = value(summary.getDraftActivityCount());
        long cancelledActivityCount = value(summary.getCancelledActivityCount());
        long formalRegistrationCount = value(summary.getFormalRegistrationCount());
        long waitlistCount = value(summary.getWaitlistCount());
        long checkedInCount = value(summary.getCheckedInCount());
        long publishedCapacity = value(summary.getPublishedCapacity());

        List<DashboardResponse.CategoryStat> categories = dashboardMapper.selectCategoryStats().stream()
                .map(this::toCategoryStat)
                .toList();
        List<DashboardResponse.HotActivity> hotActivities = dashboardMapper
                .selectHotActivities(HOT_ACTIVITY_LIMIT)
                .stream()
                .map(this::toHotActivity)
                .toList();

        return new DashboardResponse(
                LocalDateTime.now(),
                activityCount,
                publishedActivityCount,
                draftActivityCount,
                cancelledActivityCount,
                formalRegistrationCount,
                waitlistCount,
                checkedInCount,
                publishedCapacity,
                rate(formalRegistrationCount, publishedCapacity),
                rate(checkedInCount, formalRegistrationCount),
                categories,
                hotActivities
        );
    }

    private DashboardResponse.CategoryStat toCategoryStat(CategoryStatRow row) {
        long capacity = value(row.getCapacity());
        long formalRegistrationCount = value(row.getFormalRegistrationCount());
        long waitlistCount = value(row.getWaitlistCount());
        long checkedInCount = value(row.getCheckedInCount());
        return new DashboardResponse.CategoryStat(
                row.getCategory(),
                value(row.getActivityCount()),
                capacity,
                formalRegistrationCount,
                waitlistCount,
                checkedInCount,
                rate(formalRegistrationCount, capacity),
                rate(checkedInCount, formalRegistrationCount)
        );
    }

    private DashboardResponse.HotActivity toHotActivity(HotActivityRow row) {
        long capacity = value(row.getCapacity());
        long formalRegistrationCount = value(row.getFormalRegistrationCount());
        long waitlistCount = value(row.getWaitlistCount());
        long checkedInCount = value(row.getCheckedInCount());
        return new DashboardResponse.HotActivity(
                row.getId(),
                row.getTitle(),
                row.getCategory(),
                row.getStatus(),
                row.getStartTime(),
                capacity,
                formalRegistrationCount,
                waitlistCount,
                checkedInCount,
                rate(formalRegistrationCount, capacity),
                rate(checkedInCount, formalRegistrationCount)
        );
    }

    static double rate(long numerator, long denominator) {
        if (denominator <= 0L) {
            return 0.0;
        }
        return Math.round((numerator * 10000.0) / denominator) / 100.0;
    }

    private long value(Long number) {
        return number == null ? 0L : number;
    }
}
