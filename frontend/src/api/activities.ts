import http from './http'
import type {
  Activity,
  ActivityPayload,
  AdminActivityQuery,
  ApiResponse,
  HallQuery,
  PageResult,
} from '../types'

function compactParams<T extends object>(params: T): Partial<T> {
  return Object.fromEntries(
    Object.entries(params).filter(([, value]) => value !== '' && value !== undefined && value !== null),
  ) as Partial<T>
}

export async function getHallActivities(query: HallQuery): Promise<PageResult<Activity>> {
  const response = await http.get<ApiResponse<PageResult<Activity>>>('/activities', {
    params: compactParams(query),
  })
  return response.data.data
}

export async function getActivityDetail(id: number | string): Promise<Activity> {
  const response = await http.get<ApiResponse<Activity>>(`/activities/${id}`)
  return response.data.data
}

export async function getAdminActivities(query: AdminActivityQuery): Promise<PageResult<Activity>> {
  const response = await http.get<ApiResponse<PageResult<Activity>>>('/admin/activities', {
    params: compactParams(query),
  })
  return response.data.data
}

export async function getAdminActivityDetail(id: number | string): Promise<Activity> {
  const response = await http.get<ApiResponse<Activity>>(`/admin/activities/${id}`)
  return response.data.data
}

export async function createActivity(payload: ActivityPayload): Promise<Activity> {
  const response = await http.post<ApiResponse<Activity>>('/admin/activities', payload)
  return response.data.data
}

export async function updateActivity(id: number, payload: ActivityPayload): Promise<Activity> {
  const response = await http.put<ApiResponse<Activity>>(`/admin/activities/${id}`, payload)
  return response.data.data
}

export async function publishActivity(id: number): Promise<Activity> {
  const response = await http.post<ApiResponse<Activity>>(`/admin/activities/${id}/publish`)
  return response.data.data
}

export async function cancelActivity(id: number): Promise<Activity> {
  const response = await http.post<ApiResponse<Activity>>(`/admin/activities/${id}/cancel`)
  return response.data.data
}
