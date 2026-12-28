import http from './http'
import type {
  AdminCheckinOpened,
  AdminCheckinSummary,
  ApiResponse,
  CheckinResult,
} from '../types'

export async function getAdminCheckinSummary(
  activityId: number | string,
): Promise<AdminCheckinSummary> {
  const response = await http.get<ApiResponse<AdminCheckinSummary>>(
    `/admin/activities/${activityId}/check-in`,
  )
  return response.data.data
}

export async function openAdminCheckin(
  activityId: number | string,
): Promise<AdminCheckinOpened> {
  const response = await http.post<ApiResponse<AdminCheckinOpened>>(
    `/admin/activities/${activityId}/check-in/open`,
  )
  return response.data.data
}

export async function closeAdminCheckin(
  activityId: number | string,
): Promise<AdminCheckinSummary> {
  const response = await http.post<ApiResponse<AdminCheckinSummary>>(
    `/admin/activities/${activityId}/check-in/close`,
  )
  return response.data.data
}

export async function submitCheckin(token: string): Promise<CheckinResult> {
  const response = await http.post<ApiResponse<CheckinResult>>('/check-ins', { token })
  return response.data.data
}
