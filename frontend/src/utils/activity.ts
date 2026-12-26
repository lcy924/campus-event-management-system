import type { Component } from 'vue'
import dayjs from 'dayjs'
import {
  CalendarDays,
  GraduationCap,
  HeartHandshake,
  Music2,
  Rocket,
  Trophy,
  UsersRound,
} from 'lucide-vue-next'
import type { ActivityStatus } from '../types'

export interface CategoryTheme {
  background: string
  foreground: string
  accent: string
  soft: string
  icon: Component
}

const themes: Record<string, CategoryTheme> = {
  学术讲座: {
    background: '#DCE8F0',
    foreground: '#214C6B',
    accent: '#E7AE3E',
    soft: '#EDF4F8',
    icon: GraduationCap,
  },
  文艺演出: {
    background: '#F3DDD5',
    foreground: '#87392E',
    accent: '#E29335',
    soft: '#FAEEEA',
    icon: Music2,
  },
  体育运动: {
    background: '#D9EBE1',
    foreground: '#1E6049',
    accent: '#E3B346',
    soft: '#ECF5EF',
    icon: Trophy,
  },
  志愿服务: {
    background: '#F1E6C8',
    foreground: '#6F541B',
    accent: '#CF6842',
    soft: '#F8F2E3',
    icon: HeartHandshake,
  },
  社团活动: {
    background: '#E6DFEC',
    foreground: '#594170',
    accent: '#E9774C',
    soft: '#F2EEF6',
    icon: UsersRound,
  },
  创新创业: {
    background: '#D8E9E5',
    foreground: '#155A57',
    accent: '#ED6A3A',
    soft: '#EAF4F2',
    icon: Rocket,
  },
}

const fallbackTheme: CategoryTheme = {
  background: '#E4E8E3',
  foreground: '#34453D',
  accent: '#ED6A3A',
  soft: '#EFF2EE',
  icon: CalendarDays,
}

export const categoryNames = ['学术讲座', '文艺演出', '体育运动', '志愿服务', '社团活动', '创新创业']

export function getCategoryTheme(category: string): CategoryTheme {
  return themes[category] || fallbackTheme
}

export const statusMeta: Record<ActivityStatus, { label: string; tone: string }> = {
  DRAFT: { label: '草稿', tone: 'draft' },
  PUBLISHED: { label: '已发布', tone: 'published' },
  CANCELLED: { label: '已取消', tone: 'cancelled' },
}

export function formatDateTime(value?: string): string {
  return value ? dayjs(value).format('M月D日 HH:mm') : '—'
}

export function formatDay(value: string): { month: string; day: string; weekday: string } {
  const date = dayjs(value)
  const weekdays = ['周日', '周一', '周二', '周三', '周四', '周五', '周六']
  return {
    month: `${date.month() + 1}月`,
    day: date.format('DD'),
    weekday: weekdays[date.day()],
  }
}

export function formatTimeRange(start: string, end: string): string {
  const startDate = dayjs(start)
  const endDate = dayjs(end)
  if (startDate.isSame(endDate, 'day')) {
    return `${startDate.format('YYYY年M月D日 HH:mm')} - ${endDate.format('HH:mm')}`
  }
  return `${startDate.format('YYYY年M月D日 HH:mm')} - ${endDate.format('M月D日 HH:mm')}`
}

export function formatDeadline(value: string): string {
  return dayjs(value).format('M月D日 HH:mm')
}

export function formatUpdatedAt(value: string): string {
  return dayjs(value).format('MM-DD HH:mm')
}
