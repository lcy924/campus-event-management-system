package com.campusevents.dto.dashboard;

public class DashboardSummaryRow {

    private Long activityCount;
    private Long publishedActivityCount;
    private Long draftActivityCount;
    private Long cancelledActivityCount;
    private Long formalRegistrationCount;
    private Long waitlistCount;
    private Long checkedInCount;
    private Long publishedCapacity;

    public Long getActivityCount() {
        return activityCount;
    }

    public void setActivityCount(Long activityCount) {
        this.activityCount = activityCount;
    }

    public Long getPublishedActivityCount() {
        return publishedActivityCount;
    }

    public void setPublishedActivityCount(Long publishedActivityCount) {
        this.publishedActivityCount = publishedActivityCount;
    }

    public Long getDraftActivityCount() {
        return draftActivityCount;
    }

    public void setDraftActivityCount(Long draftActivityCount) {
        this.draftActivityCount = draftActivityCount;
    }

    public Long getCancelledActivityCount() {
        return cancelledActivityCount;
    }

    public void setCancelledActivityCount(Long cancelledActivityCount) {
        this.cancelledActivityCount = cancelledActivityCount;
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

    public Long getPublishedCapacity() {
        return publishedCapacity;
    }

    public void setPublishedCapacity(Long publishedCapacity) {
        this.publishedCapacity = publishedCapacity;
    }
}
