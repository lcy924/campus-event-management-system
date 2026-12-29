package com.campusevents.service;

import com.baomidou.mybatisplus.core.conditions.query.LambdaQueryWrapper;
import com.baomidou.mybatisplus.core.toolkit.Wrappers;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.campusevents.common.PageResult;
import com.campusevents.dto.operation.OperationLogResponse;
import com.campusevents.entity.OperationLog;
import com.campusevents.mapper.OperationLogMapper;
import com.campusevents.security.UserPrincipal;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.util.StringUtils;

import java.util.List;
import java.util.Locale;

@Service
public class OperationLogService {

    private final OperationLogMapper operationLogMapper;

    public OperationLogService(OperationLogMapper operationLogMapper) {
        this.operationLogMapper = operationLogMapper;
    }

    public void record(UserPrincipal operator, String action, Long targetId, String detail) {
        OperationLog log = new OperationLog();
        log.setUserId(operator.getId());
        log.setUsername(operator.getUsername());
        log.setAction(action);
        log.setTargetType("ACTIVITY");
        log.setTargetId(targetId);
        log.setDetail(truncate(detail, 255));
        operationLogMapper.insert(log);
    }

    @Transactional(readOnly = true)
    public PageResult<OperationLogResponse> pageForAdmin(
            int page,
            int size,
            String action,
            String keyword
    ) {
        LambdaQueryWrapper<OperationLog> query = Wrappers.lambdaQuery();
        if (StringUtils.hasText(action)) {
            query.eq(OperationLog::getAction, action.trim().toUpperCase(Locale.ROOT));
        }
        if (StringUtils.hasText(keyword)) {
            String value = keyword.trim();
            query.and(wrapper -> wrapper
                    .like(OperationLog::getUsername, value)
                    .or().like(OperationLog::getAction, value)
                    .or().like(OperationLog::getDetail, value));
        }
        query.orderByDesc(OperationLog::getCreatedAt).orderByDesc(OperationLog::getId);

        Page<OperationLog> result = operationLogMapper.selectPage(new Page<>(page, size), query);
        List<OperationLogResponse> records = result.getRecords().stream()
                .map(log -> new OperationLogResponse(
                        log.getId(),
                        log.getUserId(),
                        log.getUsername(),
                        log.getAction(),
                        log.getTargetType(),
                        log.getTargetId(),
                        log.getDetail(),
                        log.getCreatedAt()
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

    private String truncate(String value, int maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
