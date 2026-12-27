import http from './http'
import type {
  AdminRegistration,
  AdminRegistrationQuery,
  ApiResponse,
  MyRegistration,
  MyRegistrationQuery,
  PageResult,
  RegistrationSummary,
} from '../types'

function compactParams<T extends object>(params: T): Partial<T> {
  return Object.fromEntries(
    Object.entries(params).filter(
      ([, value]) => value !== '' && value !== undefined && value !== null,
    ),
  ) as Partial<T>
}

export async function registerActivity(
  activityId: number | string,
): Promise<RegistrationSummary> {
  const response = await http.post<ApiResponse<RegistrationSummary>>(
    `/activities/${activityId}/registrations`,
  )
  return response.data.data
}

export async function getMyRegistrationSummary(
  activityId: number | string,
): Promise<RegistrationSummary> {
  const response = await http.get<ApiResponse<RegistrationSummary>>(
    `/activities/${activityId}/registrations/me`,
  )
  return response.data.data
}

export async function cancelActivityRegistration(
  activityId: number | string,
): Promise<RegistrationSummary> {
  const response = await http.delete<ApiResponse<RegistrationSummary>>(
    `/activities/${activityId}/registrations/me`,
  )
  return response.data.data
}

export async function getMyRegistrations(
  query: MyRegistrationQuery,
): Promise<PageResult<MyRegistration>> {
  const response = await http.get<ApiResponse<PageResult<MyRegistration>>>(
    '/registrations/me',
    { params: compactParams(query) },
  )
  return response.data.data
}

export async function getAdminRegistrations(
  activityId: number | string,
  query: AdminRegistrationQuery,
): Promise<PageResult<AdminRegistration>> {
  const response = await http.get<ApiResponse<PageResult<AdminRegistration>>>(
    `/admin/activities/${activityId}/registrations`,
    { params: compactParams(query) },
  )
  return response.data.data
}
