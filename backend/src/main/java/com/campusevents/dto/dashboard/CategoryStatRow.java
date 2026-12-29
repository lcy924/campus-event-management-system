package com.campusevents.dto.dashboard;

public class CategoryStatRow {

    private String category;
    private Long activityCount;
    private Long capacity;
    private Long formalRegistrationCount;
    private Long waitlistCount;
    private Long checkedInCount;

    public String getCategory() {
        return category;
    }

    public void setCategory(String category) {
        this.category = category;
    }

    public Long getActivityCount() {
        return activityCount;
    }

    public void setActivityCount(Long activityCount) {
        this.activityCount = activityCount;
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
