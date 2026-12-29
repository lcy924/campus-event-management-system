import { createRouter, createWebHistory } from 'vue-router'
import { useAuthStore } from '../stores/auth'
import type { UserRole } from '../types'

declare module 'vue-router' {
  interface RouteMeta {
    requiresAuth?: boolean
    guestOnly?: boolean
    roles?: UserRole[]
    title?: string
  }
}

const router = createRouter({
  history: createWebHistory(),
  scrollBehavior: () => ({ top: 0 }),
  routes: [
    {
      path: '/login',
      name: 'login',
      component: () => import('../views/LoginView.vue'),
      meta: { guestOnly: true, title: '登录' },
    },
    {
      path: '/check-in',
      name: 'check-in',
      component: () => import('../views/CheckinView.vue'),
      meta: { title: '二维码签到' },
    },
    {
      path: '/',
      component: () => import('../layouts/AppShell.vue'),
      meta: { requiresAuth: true },
      children: [
        {
          path: '',
          redirect: '/activities',
        },
        {
          path: 'activities',
          name: 'activities',
          component: () => import('../views/ActivityHallView.vue'),
          meta: { requiresAuth: true, title: '活动大厅' },
        },
        {
          path: 'activities/:id',
          name: 'activity-detail',
          component: () => import('../views/ActivityDetailView.vue'),
          meta: { requiresAuth: true, title: '活动详情' },
        },
        {
          path: 'my-activities',
          name: 'my-activities',
          component: () => import('../views/MyActivitiesView.vue'),
          meta: { requiresAuth: true, roles: ['STUDENT'], title: '我的活动' },
        },
        {
          path: 'admin/dashboard',
          name: 'admin-dashboard',
          component: () => import('../views/AdminDashboardView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '数据仪表盘' },
        },
        {
          path: 'admin/activities',
          name: 'admin-activities',
          component: () => import('../views/AdminActivitiesView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '活动管理' },
        },
        {
          path: 'admin/registrations',
          name: 'admin-registrations',
          component: () => import('../views/AdminRosterView.vue'),
          props: { mode: 'registration' },
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '报名名单' },
        },
        {
          path: 'admin/waitlist',
          name: 'admin-waitlist',
          component: () => import('../views/AdminRosterView.vue'),
          props: { mode: 'waitlist' },
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '候补名单' },
        },
        {
          path: 'admin/checkin',
          name: 'admin-checkin',
          component: () => import('../views/AdminCheckinHubView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '签到管理' },
        },
        {
          path: 'admin/logs',
          name: 'admin-logs',
          component: () => import('../views/AdminOperationLogsView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '操作日志' },
        },
        {
          path: 'admin/activities/:id/registrations',
          name: 'admin-activity-registrations',
          component: () => import('../views/AdminActivityRegistrationsView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '报名名单' },
        },
        {
          path: 'admin/activities/:id/check-in',
          name: 'admin-activity-checkin',
          component: () => import('../views/AdminActivityCheckinView.vue'),
          meta: { requiresAuth: true, roles: ['ADMIN'], title: '签到管理' },
        },
      ],
    },
    {
      path: '/:pathMatch(.*)*',
      name: 'not-found',
      component: () => import('../views/NotFoundView.vue'),
      meta: { title: '页面不存在' },
    },
  ],
})

router.beforeEach(async (to) => {
  const auth = useAuthStore()
  if (!auth.initialized) {
    await auth.bootstrap()
  }

  if (to.meta.guestOnly && auth.isAuthenticated) {
    return auth.isAdmin ? '/admin/activities' : '/activities'
  }

  if (to.meta.requiresAuth && !auth.isAuthenticated) {
    return {
      path: '/login',
      query: to.fullPath !== '/' ? { redirect: to.fullPath } : undefined,
    }
  }

  if (to.meta.roles && auth.user && !to.meta.roles.includes(auth.user.role)) {
    return '/activities'
  }

  return true
})

router.afterEach((to) => {
  document.title = to.meta.title ? `${to.meta.title} · 校园活动` : '校园活动'
})

export default router
