package com.campusevents.controller;

import com.campusevents.common.ApiResponse;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

import javax.sql.DataSource;
import java.sql.Connection;
import java.sql.DatabaseMetaData;
import java.sql.SQLException;
import java.util.LinkedHashMap;
import java.util.Map;

@RestController
@RequestMapping("/api/health")
public class HealthController {

    private final DataSource dataSource;

    public HealthController(DataSource dataSource) {
        this.dataSource = dataSource;
    }

    @GetMapping
    public ApiResponse<Map<String, Object>> health() throws SQLException {
        try (Connection connection = dataSource.getConnection()) {
            DatabaseMetaData metadata = connection.getMetaData();
            Map<String, Object> result = new LinkedHashMap<>();
            result.put("status", "UP");
            result.put("database", "UP");
            result.put("databaseProduct", metadata.getDatabaseProductName());
            result.put("databaseVersion", metadata.getDatabaseProductVersion());
            return ApiResponse.success(result);
        }
    }
}
