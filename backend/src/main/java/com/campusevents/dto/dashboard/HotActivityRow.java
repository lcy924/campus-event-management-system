package com.campusevents.dto.dashboard;

import java.time.LocalDateTime;

public class HotActivityRow {

    private Long id;
    private String title;
    private String category;
    private String status;
    private LocalDateTime startTime;
    private Long capacity;
    private Long formalRegistrationCount;
    private Long waitlistCount;
    private Long checkedInCount;

    public Long getId() {
        return id;
    }

    public void setId(Long id) {
        this.id = id;
    }

    public String getTitle() {
        return title;
    }

    public void setTitle(String title) {
        this.title = title;
    }

    public String getCategory() {
        return category;
    }

    public void setCategory(String category) {
        this.category = category;
    }

    public String getStatus() {
        return status;
    }

    public void setStatus(String status) {
        this.status = status;
    }

    public LocalDateTime getStartTime() {
        return startTime;
    }

    public void setStartTime(LocalDateTime startTime) {
        this.startTime = startTime;
    }

    public Long getCapacity() {
        return capacity;
    }

    public void setCapacity(Long capacity) {
        this.capacity = capacity;
    }

    public Long getFormalRegistrationCount() {
        return formalRegistrationCount;
    }

    public void setFormalRegistrationCount(Long formalRegistrationCount) {
        this.formalRegistrationCount = formalRegistrationCount;
    }

    public Long getWaitlistCount() {
        return waitlistCount;
    }

    public void setWaitlistCount(Long waitlistCount) {
        this.waitlistCount = waitlistCount;
    }

    public Long getCheckedInCount() {
        return checkedInCount;
    }

    public void setCheckedInCount(Long checkedInCount) {
        this.checkedInCount = checkedInCount;
    }
}
