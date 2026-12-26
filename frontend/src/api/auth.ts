import http from './http'
import type { ApiResponse, LoginPayload, LoginResult, UserProfile } from '../types'

export async function loginRequest(payload: LoginPayload): Promise<LoginResult> {
  const response = await http.post<ApiResponse<LoginResult>>('/auth/login', payload)
  return response.data.data
}

export async function getCurrentUser(): Promise<UserProfile> {
  const response = await http.get<ApiResponse<UserProfile>>('/auth/me')
  return response.data.data
}
