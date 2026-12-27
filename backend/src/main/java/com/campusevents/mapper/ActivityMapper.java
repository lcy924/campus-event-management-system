package com.campusevents.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.campusevents.entity.Activity;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

public interface ActivityMapper extends BaseMapper<Activity> {

    @Select("SELECT * FROM activity WHERE id = #{id} FOR UPDATE")
    Activity selectByIdForUpdate(@Param("id") Long id);
}
