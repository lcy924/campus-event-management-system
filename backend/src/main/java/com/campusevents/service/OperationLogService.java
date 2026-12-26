package com.campusevents.service;

import com.campusevents.entity.OperationLog;
import com.campusevents.mapper.OperationLogMapper;
import com.campusevents.security.UserPrincipal;
import org.springframework.stereotype.Service;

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

    private String truncate(String value, int maxLength) {
        if (value == null || value.length() <= maxLength) {
            return value;
        }
        return value.substring(0, maxLength);
    }
}
