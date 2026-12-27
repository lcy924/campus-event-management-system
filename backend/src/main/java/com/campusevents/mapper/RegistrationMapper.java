package com.campusevents.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.campusevents.entity.Registration;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.time.LocalDateTime;

public interface RegistrationMapper extends BaseMapper<Registration> {

    @Select("""
            SELECT *
            FROM registration
            WHERE activity_id = #{activityId} AND user_id = #{userId}
            LIMIT 1
            """)
    Registration selectByActivityAndUser(
            @Param("activityId") Long activityId,
            @Param("userId") Long userId
    );

    @Select("""
            SELECT COUNT(*)
            FROM registration
            WHERE activity_id = #{activityId} AND status = #{status}
            """)
    long countByActivityAndStatus(
            @Param("activityId") Long activityId,
            @Param("status") String status
    );

    @Select("""
            SELECT queue_at
            FROM registration
            WHERE activity_id = #{activityId} AND status = 'WAITLISTED'
            ORDER BY queue_at DESC, id DESC
            LIMIT 1
            FOR UPDATE
            """)
    LocalDateTime selectQueueTailForUpdate(@Param("activityId") Long activityId);

    @Select("SELECT NOW(6)")
    LocalDateTime selectDatabaseNow();

    @Select("""
            SELECT GREATEST(NOW(6), DATE_ADD(#{tail}, INTERVAL 1 MICROSECOND))
            """)
    LocalDateTime selectQueueTimeAfterTail(@Param("tail") LocalDateTime tail);

    @Select("""
            SELECT *
            FROM registration
            WHERE activity_id = #{activityId} AND status = 'WAITLISTED'
            ORDER BY queue_at ASC, id ASC
            LIMIT 1
            FOR UPDATE
            """)
    Registration selectFirstWaitlistedForUpdate(@Param("activityId") Long activityId);
}
