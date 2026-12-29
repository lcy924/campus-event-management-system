package com.campusevents.mapper;

import com.campusevents.dto.dashboard.CategoryStatRow;
import com.campusevents.dto.dashboard.DashboardSummaryRow;
import com.campusevents.dto.dashboard.HotActivityRow;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

public interface DashboardMapper {

    @Select("""
            SELECT
                (SELECT COUNT(*) FROM activity) AS activity_count,
                (SELECT COUNT(*) FROM activity WHERE status = 'PUBLISHED') AS published_activity_count,
                (SELECT COUNT(*) FROM activity WHERE status = 'DRAFT') AS draft_activity_count,
                (SELECT COUNT(*) FROM activity WHERE status = 'CANCELLED') AS cancelled_activity_count,
                (SELECT COUNT(*)
                    FROM registration r
                    INNER JOIN activity a ON a.id = r.activity_id
                    WHERE a.status = 'PUBLISHED'
                      AND r.status IN ('REGISTERED', 'CHECKED_IN')) AS formal_registration_count,
                (SELECT COUNT(*)
                    FROM registration r
                    INNER JOIN activity a ON a.id = r.activity_id
                    WHERE a.status = 'PUBLISHED'
                      AND r.status = 'WAITLISTED') AS waitlist_count,
                (SELECT COUNT(*)
                    FROM registration r
                    INNER JOIN activity a ON a.id = r.activity_id
                    WHERE a.status = 'PUBLISHED'
                      AND r.status = 'CHECKED_IN') AS checked_in_count,
                (SELECT COALESCE(SUM(capacity), 0)
                    FROM activity WHERE status = 'PUBLISHED') AS published_capacity
            """)
    DashboardSummaryRow selectSummary();

    @Select("""
            SELECT
                a.category AS category,
                COUNT(DISTINCT a.id) AS activity_count,
                COALESCE(SUM(CASE WHEN a.status = 'PUBLISHED' THEN a.capacity ELSE 0 END), 0) AS capacity,
                COALESCE(SUM(CASE WHEN a.status = 'PUBLISHED'
                    THEN COALESCE(r.formal_registration_count, 0) ELSE 0 END), 0)
                    AS formal_registration_count,
                COALESCE(SUM(CASE WHEN a.status = 'PUBLISHED'
                    THEN COALESCE(r.waitlist_count, 0) ELSE 0 END), 0)
                    AS waitlist_count,
                COALESCE(SUM(CASE WHEN a.status = 'PUBLISHED'
                    THEN COALESCE(r.checked_in_count, 0) ELSE 0 END), 0)
                    AS checked_in_count
            FROM activity a
            LEFT JOIN (
                SELECT
                    activity_id,
                    SUM(CASE WHEN status IN ('REGISTERED', 'CHECKED_IN') THEN 1 ELSE 0 END)
                        AS formal_registration_count,
                    SUM(CASE WHEN status = 'WAITLISTED' THEN 1 ELSE 0 END)
                        AS waitlist_count,
                    SUM(CASE WHEN status = 'CHECKED_IN' THEN 1 ELSE 0 END)
                        AS checked_in_count
                FROM registration
                GROUP BY activity_id
            ) r ON r.activity_id = a.id
            GROUP BY a.category
            ORDER BY activity_count DESC, a.category ASC
            """)
    List<CategoryStatRow> selectCategoryStats();

    @Select("""
            SELECT
                a.id AS id,
                a.title AS title,
                a.category AS category,
                a.status AS status,
                a.start_time AS start_time,
                a.capacity AS capacity,
                COALESCE(SUM(CASE WHEN r.status IN ('REGISTERED', 'CHECKED_IN') THEN 1 ELSE 0 END), 0)
                    AS formal_registration_count,
                COALESCE(SUM(CASE WHEN r.status = 'WAITLISTED' THEN 1 ELSE 0 END), 0)
                    AS waitlist_count,
                COALESCE(SUM(CASE WHEN r.status = 'CHECKED_IN' THEN 1 ELSE 0 END), 0)
                    AS checked_in_count
            FROM activity a
            LEFT JOIN registration r ON r.activity_id = a.id
            WHERE a.status = 'PUBLISHED'
            GROUP BY a.id, a.title, a.category, a.status, a.start_time, a.capacity
            ORDER BY formal_registration_count DESC, waitlist_count DESC,
                     checked_in_count DESC, a.start_time ASC, a.id ASC
            LIMIT #{limit}
            """)
    List<HotActivityRow> selectHotActivities(@Param("limit") int limit);
}
