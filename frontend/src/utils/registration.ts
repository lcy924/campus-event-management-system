import type { RegistrationStatus, RegistrationSummary } from '../types'

export const registrationStatusMeta: Record<
  RegistrationStatus,
  { label: string; tone: string }
> = {
  REGISTERED: { label: '正式报名', tone: 'registered' },
  WAITLISTED: { label: '候补中', tone: 'waitlisted' },
  CANCELLED: { label: '已取消', tone: 'cancelled' },
}

export const registrationStatusOptions: Array<{
  value: RegistrationStatus | ''
  label: string
}> = [
  { value: '', label: '全部' },
  { value: 'REGISTERED', label: '正式报名' },
  { value: 'WAITLISTED', label: '候补中' },
  { value: 'CANCELLED', label: '已取消' },
]

export function canRegisterSummary(
  summary: RegistrationSummary | null,
  registrationDeadline: string,
  startTime: string,
  activityStatus: string,
): boolean {
  if (!summary || activityStatus !== 'PUBLISHED') return false
  if (summary.myStatus === 'REGISTERED' || summary.myStatus === 'WAITLISTED') return false
  const now = Date.now()
  return now < Date.parse(registrationDeadline.replace(' ', 'T'))
    && now < Date.parse(startTime.replace(' ', 'T'))
}

export function canCancelSummary(
  summary: RegistrationSummary | null,
  startTime: string,
  activityStatus: string,
): boolean {
  if (!summary || activityStatus !== 'PUBLISHED') return false
  if (summary.myStatus !== 'REGISTERED' && summary.myStatus !== 'WAITLISTED') return false
  return Date.now() < Date.parse(startTime.replace(' ', 'T'))
}
