export type UserRole = 'STUDENT' | 'ADMIN'

export interface UserProfile {
  id: number
  username: string
  realName: string
  role: UserRole
}

export interface ApiResponse<T> {
  code: number
  message: string
  data: T
  timestamp: string
}

export interface PageResult<T> {
  records: T[]
  total: number
  page: number
  size: number
  pages: number
}

export interface LoginPayload {
  username: string
  password: string
}

export interface LoginResult {
  token: string
  tokenType: string
  expiresInSeconds: number
  user: UserProfile
}

export type ActivityStatus = 'DRAFT' | 'PUBLISHED' | 'CANCELLED'

export interface Activity {
  id: number
  title: string
  category: string
  description: string
  location: string
  startTime: string
  endTime: string
  registrationDeadline: string
  capacity: number
  organizer: string
  status: ActivityStatus
  createdBy: number
  publishedAt?: string
  cancelledAt?: string
  createdAt: string
  updatedAt: string
}

export interface ActivityPayload {
  title: string
  category: string
  description: string
  location: string
  startTime: string
  endTime: string
  registrationDeadline: string
  capacity: number
  organizer: string
}

export interface HallQuery {
  page: number
  size: number
  keyword?: string
  category?: string
}

export interface AdminActivityQuery {
  page: number
  size: number
  keyword?: string
  status?: ActivityStatus | ''
}
