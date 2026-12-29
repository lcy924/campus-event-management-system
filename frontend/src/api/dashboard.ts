import http from './http'
import type { ApiResponse, DashboardData } from '../types'

export async function getAdminDashboard(): Promise<DashboardData> {
  const response = await http.get<ApiResponse<DashboardData>>('/admin/dashboard')
  return response.data.data
}
