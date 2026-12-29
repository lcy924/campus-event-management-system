import http from './http'
import type {
  ApiResponse,
  OperationLog,
  OperationLogQuery,
  PageResult,
} from '../types'

function compactParams<T extends object>(params: T): Partial<T> {
  return Object.fromEntries(
    Object.entries(params).filter(
      ([, value]) => value !== '' && value !== undefined && value !== null,
    ),
  ) as Partial<T>
}

export async function getAdminOperationLogs(
  query: OperationLogQuery,
): Promise<PageResult<OperationLog>> {
  const response = await http.get<ApiResponse<PageResult<OperationLog>>>(
    '/admin/operation-logs',
    { params: compactParams(query) },
  )
  return response.data.data
}
