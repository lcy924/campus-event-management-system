package com.campusevents.service;

import com.campusevents.dto.dashboard.CategoryStatRow;
import com.campusevents.dto.dashboard.DashboardResponse;
import com.campusevents.dto.dashboard.DashboardSummaryRow;
import com.campusevents.dto.dashboard.HotActivityRow;
import com.campusevents.mapper.DashboardMapper;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.InjectMocks;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;

import java.time.LocalDateTime;
import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;
import static org.junit.jupiter.api.Assertions.assertNotNull;
import static org.mockito.Mockito.when;

@ExtendWith(MockitoExtension.class)
class DashboardServiceTest {

    @Mock
    private DashboardMapper dashboardMapper;

    @InjectMocks
    private DashboardService dashboardService;

    @Test
    void overviewBuildsAllStatisticsFromBackendRows() {
        DashboardSummaryRow summary = new DashboardSummaryRow();
        summary.setActivityCount(12L);
        summary.setPublishedActivityCount(8L);
        summary.setDraftActivityCount(2L);
        summary.setCancelledActivityCount(2L);
        summary.setFormalRegistrationCount(240L);
        summary.setWaitlistCount(30L);
        summary.setCheckedInCount(180L);
        summary.setPublishedCapacity(300L);

        CategoryStatRow category = new CategoryStatRow();
        category.setCategory("学术讲座");
        category.setActivityCount(4L);
        category.setCapacity(200L);
        category.setFormalRegistrationCount(160L);
        category.setWaitlistCount(20L);
        category.setCheckedInCount(120L);

        HotActivityRow hot = new HotActivityRow();
        hot.setId(1001L);
        hot.setTitle("人工智能与校园生活主题讲座");
        hot.setCategory("学术讲座");
        hot.setStatus("PUBLISHED");
        hot.setStartTime(LocalDateTime.of(2026, 12, 30, 14, 0));
        hot.setCapacity(200L);
        hot.setFormalRegistrationCount(160L);
        hot.setWaitlistCount(20L);
        hot.setCheckedInCount(120L);

        when(dashboardMapper.selectSummary()).thenReturn(summary);
        when(dashboardMapper.selectCategoryStats()).thenReturn(List.of(category));
        when(dashboardMapper.selectHotActivities(8)).thenReturn(List.of(hot));

        DashboardResponse result = dashboardService.overview();

        assertNotNull(result.generatedAt());
        assertEquals(12L, result.activityCount());
        assertEquals(240L, result.formalRegistrationCount());
        assertEquals(300L, result.publishedCapacity());
        assertEquals(80.0, result.registrationRate());
        assertEquals(75.0, result.checkinRate());
        assertEquals(1, result.categories().size());
        assertEquals(75.0, result.categories().get(0).checkinRate());
        assertEquals(1, result.hotActivities().size());
        assertEquals(80.0, result.hotActivities().get(0).registrationRate());
    }

    @Test
    void rateIsZeroWhenDenominatorIsZeroAndRoundsToTwoDecimals() {
        assertEquals(0.0, DashboardService.rate(3, 0));
        assertEquals(33.33, DashboardService.rate(1, 3));
        assertEquals(66.67, DashboardService.rate(2, 3));
    }
}
