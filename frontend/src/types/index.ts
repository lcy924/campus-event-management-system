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

export type RegistrationStatus = 'REGISTERED' | 'WAITLISTED' | 'CANCELLED' | 'CHECKED_IN'

export interface RegistrationSummary {
  activityId: number
  registrationId?: number
  myStatus?: RegistrationStatus
  capacity: number
  registeredCount: number
  waitlistedCount: number
  remainingCapacity: number
  queueAt?: string
  registeredAt?: string
  cancelledAt?: string
  checkedInAt?: string
  updatedAt?: string
}

export interface MyRegistration {
  id: number
  status: RegistrationStatus
  queueAt?: string
  registeredAt?: string
  cancelledAt?: string
  checkedInAt?: string
  createdAt: string
  updatedAt: string
  activity: Activity
}

export interface AdminRegistration {
  id: number
  activityId: number
  userId: number
  username: string
  realName: string
  status: RegistrationStatus
  queueAt?: string
  registeredAt?: string
  cancelledAt?: string
  checkedInAt?: string
  createdAt: string
  updatedAt: string
}

export interface MyRegistrationQuery {
  page: number
  size: number
  status?: RegistrationStatus | ''
}

export interface AdminRegistrationQuery {
  page: number
  size: number
  status?: RegistrationStatus | ''
}

export type CheckinSessionState = 'NOT_OPENED' | 'OPEN' | 'EXPIRED' | 'CLOSED'

export interface AdminCheckinSummary {
  activityId: number
  state: CheckinSessionState
  sessionId?: number
  expiresAt?: string
  uncheckedCount: number
  checkedInCount: number
  eligibleCount: number
  checkinRate: number
  remainingSeconds: number
  canOpen: boolean
}

export interface AdminCheckinOpened {
  activityId: number
  sessionId: number
  expiresAt: string
  qrContent: string
  qrImageDataUrl: string
}

export interface CheckinResult {
  registrationId: number
  activityId: number
  activityTitle: string
  status: 'CHECKED_IN'
  checkedInAt: string
}

export interface DashboardCategoryStat {
  category: string
  activityCount: number
  capacity: number
  formalRegistrationCount: number
  waitlistCount: number
  checkedInCount: number
  registrationRate: number
  checkinRate: number
}

export interface DashboardHotActivity {
  id: number
  title: string
  category: string
  status: ActivityStatus
  startTime: string
  capacity: number
  formalRegistrationCount: number
  waitlistCount: number
  checkedInCount: number
  registrationRate: number
  checkinRate: number
}

export interface DashboardData {
  generatedAt: string
  activityCount: number
  publishedActivityCount: number
  draftActivityCount: number
  cancelledActivityCount: number
  formalRegistrationCount: number
  waitlistCount: number
  checkedInCount: number
  publishedCapacity: number
  registrationRate: number
  checkinRate: number
  categories: DashboardCategoryStat[]
  hotActivities: DashboardHotActivity[]
}

export interface OperationLog {
  id: number
  userId: number
  username: string
  action: string
  targetType: string
  targetId: number
  detail: string
  createdAt: string
}

export interface OperationLogQuery {
  page: number
  size: number
  action?: string
  keyword?: string
}
