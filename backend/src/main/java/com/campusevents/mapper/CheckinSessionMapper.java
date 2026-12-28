package com.campusevents.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.campusevents.entity.CheckinSession;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;
import org.apache.ibatis.annotations.Update;

import java.time.LocalDateTime;

public interface CheckinSessionMapper extends BaseMapper<CheckinSession> {

    @Select("SELECT * FROM checkin_session WHERE token_hash = #{tokenHash} LIMIT 1")
    CheckinSession selectByTokenHash(@Param("tokenHash") byte[] tokenHash);

    @Select("""
            SELECT *
            FROM checkin_session
            WHERE token_hash = #{tokenHash}
            LIMIT 1
            FOR UPDATE
            """)
    CheckinSession selectByTokenHashForUpdate(@Param("tokenHash") byte[] tokenHash);

    @Select("""
            SELECT *
            FROM checkin_session
            WHERE activity_id = #{activityId}
            ORDER BY id DESC
            LIMIT 1
            """)
    CheckinSession selectLatestByActivityId(@Param("activityId") Long activityId);

    @Update("""
            UPDATE checkin_session
            SET closed_at = #{closedAt}
            WHERE activity_id = #{activityId}
              AND closed_at IS NULL
            """)
    int closeAllOpenForActivity(
            @Param("activityId") Long activityId,
            @Param("closedAt") LocalDateTime closedAt
    );
}
