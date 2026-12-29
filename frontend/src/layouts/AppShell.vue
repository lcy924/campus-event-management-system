<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import {
  CalendarCheck2,
  CalendarDays,
  ClipboardList,
  ListChecks,
  ListOrdered,
  LogOut,
  Menu,
  QrCode,
  ScrollText,
  ShieldCheck,
  X,
} from 'lucide-vue-next'
import BrandMark from '../components/BrandMark.vue'
import { useAuthStore } from '../stores/auth'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const mobileOpen = ref(false)

const initials = computed(() => auth.user?.realName?.slice(0, 1) || '访')
const roleLabel = computed(() => (auth.isAdmin ? '管理员' : '学生'))

watch(
  () => route.fullPath,
  () => {
    mobileOpen.value = false
  },
)

function handleLogout() {
  auth.clearSession()
  ElMessage.success('已退出登录')
  router.replace('/login')
}
</script>

<template>
  <div class="app-shell">
    <button
      v-if="mobileOpen"
      type="button"
      class="sidebar-scrim"
      aria-label="关闭导航"
      @click="mobileOpen = false"
    ></button>

    <aside class="sidebar" :class="{ open: mobileOpen }">
      <div class="sidebar-brand">
        <BrandMark :size="38" />
        <div>
          <strong>CampusFlow</strong>
          <span>校园活动中心</span>
        </div>
        <button
          type="button"
          class="mobile-close"
          aria-label="关闭导航"
          @click="mobileOpen = false"
        >
          <X :size="21" />
        </button>
      </div>

      <nav class="sidebar-nav" aria-label="主导航">
        <template v-if="!auth.isAdmin">
          <span class="nav-caption">学生工作台</span>
          <router-link to="/activities" class="nav-link">
            <CalendarDays :size="19" />
            <span>活动大厅</span>
          </router-link>
          <router-link to="/my-activities" class="nav-link">
            <CalendarCheck2 :size="19" />
            <span>我的活动</span>
          </router-link>
        </template>

        <template v-else>
          <span class="nav-caption">管理工作台</span>
          <router-link to="/admin/dashboard" class="nav-link">
            <ShieldCheck :size="19" />
            <span>数据仪表盘</span>
          </router-link>
          <router-link to="/admin/activities" class="nav-link">
            <ListChecks :size="19" />
            <span>活动管理</span>
          </router-link>

          <span class="nav-caption section-caption">报名与签到</span>
          <router-link to="/admin/registrations" class="nav-link">
            <ClipboardList :size="19" />
            <span>报名名单</span>
          </router-link>
          <router-link to="/admin/waitlist" class="nav-link">
            <ListOrdered :size="19" />
            <span>候补名单</span>
          </router-link>
          <router-link to="/admin/checkin" class="nav-link">
            <QrCode :size="19" />
            <span>签到管理</span>
          </router-link>

          <span class="nav-caption section-caption">系统审计</span>
          <router-link to="/admin/logs" class="nav-link">
            <ScrollText :size="19" />
            <span>操作日志</span>
          </router-link>
        </template>
      </nav>

      <div class="sidebar-user">
        <div class="user-avatar">{{ initials }}</div>
        <div class="user-copy">
          <strong>{{ auth.user?.realName }}</strong>
          <span>{{ roleLabel }} · {{ auth.user?.username }}</span>
        </div>
        <el-tooltip content="退出登录" placement="top">
          <button type="button" class="logout-button" aria-label="退出登录" @click="handleLogout">
            <LogOut :size="18" />
          </button>
        </el-tooltip>
      </div>
    </aside>

    <div class="shell-main">
      <header class="mobile-header">
        <button type="button" class="menu-button" aria-label="打开导航" @click="mobileOpen = true">
          <Menu :size="22" />
        </button>
        <div class="mobile-brand">
          <BrandMark :size="32" />
          <strong>CampusFlow</strong>
        </div>
        <div class="user-avatar small">{{ initials }}</div>
      </header>

      <main class="shell-content">
        <router-view />
      </main>
    </div>
  </div>
</template>

<style scoped>
.app-shell {
  min-height: 100vh;
  background: var(--canvas);
}

.sidebar {
  position: fixed;
  z-index: 40;
  inset: 0 auto 0 0;
  display: flex;
  width: 238px;
  flex-direction: column;
  padding: 24px 16px 18px;
  background: #15241e;
  color: #eef3ef;
}

.sidebar-brand {
  display: flex;
  align-items: center;
  gap: 11px;
  padding: 0 8px 25px;
}

.sidebar-brand > div {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.sidebar-brand strong {
  color: #fff;
  font-size: 17px;
  font-weight: 750;
  line-height: 1.2;
}

.sidebar-brand span:not(.brand-mark) {
  margin-top: 3px;
  color: #91a29a;
  font-size: 11px;
  font-weight: 600;
}

.sidebar-brand .mobile-close {
  display: none;
}

.sidebar-nav {
  display: grid;
  gap: 6px;
  margin-top: 8px;
}

.nav-caption {
  margin: 0 10px 5px;
  color: #758880;
  font-size: 11px;
  font-weight: 700;
  letter-spacing: 0;
}

.nav-caption.section-caption {
  margin-top: 13px;
}

.nav-link {
  display: flex;
  min-height: 44px;
  align-items: center;
  gap: 11px;
  padding: 0 12px;
  border-radius: 7px;
  color: #b7c5be;
  font-size: 14px;
  font-weight: 650;
  transition: background-color 0.18s ease, color 0.18s ease;
}

.nav-link:hover {
  background: rgba(255, 255, 255, 0.06);
  color: #fff;
}

.nav-link.router-link-active:not(.router-link-exact-active) {
  background: rgba(255, 255, 255, 0.08);
  color: #fff;
}

.nav-link.router-link-exact-active {
  background: #f2f5f1;
  color: #183128;
}

.nav-link.router-link-exact-active svg {
  color: var(--brand);
}

.sidebar-user {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-top: auto;
  padding: 14px 8px 3px;
  border-top: 1px solid rgba(255, 255, 255, 0.1);
}

.user-avatar {
  display: grid;
  width: 36px;
  height: 36px;
  flex: none;
  place-items: center;
  border-radius: 8px;
  background: #dce9e2;
  color: #175139;
  font-size: 15px;
  font-weight: 760;
}

.user-avatar.small {
  width: 32px;
  height: 32px;
  font-size: 13px;
}

.user-copy {
  display: flex;
  min-width: 0;
  flex: 1;
  flex-direction: column;
}

.user-copy strong {
  overflow: hidden;
  color: #f8fbf9;
  font-size: 13px;
  font-weight: 700;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.user-copy span {
  overflow: hidden;
  margin-top: 2px;
  color: #879991;
  font-size: 11px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.logout-button,
.menu-button,
.mobile-close {
  display: inline-grid;
  width: 34px;
  height: 34px;
  flex: none;
  place-items: center;
  border: 0;
  border-radius: 6px;
  background: transparent;
  cursor: pointer;
}

.logout-button {
  color: #9fb0a8;
}

.logout-button:hover {
  background: rgba(255, 255, 255, 0.08);
  color: #fff;
}

.shell-main {
  min-width: 0;
  min-height: 100vh;
  margin-left: 238px;
}

.shell-content {
  min-height: 100vh;
}

.mobile-header {
  display: none;
}

.sidebar-scrim {
  display: none;
}

@media (max-width: 920px) {
  .sidebar {
    width: 264px;
    box-shadow: 16px 0 40px rgba(10, 20, 16, 0.22);
    transform: translateX(-105%);
    transition: transform 0.24s cubic-bezier(0.22, 1, 0.36, 1);
  }

  .sidebar.open {
    transform: translateX(0);
  }

  .sidebar-brand .mobile-close {
    display: inline-grid;
    margin-left: auto;
    color: #c5d1cb;
  }

  .sidebar-scrim {
    position: fixed;
    z-index: 35;
    inset: 0;
    display: block;
    width: 100%;
    height: 100%;
    border: 0;
    background: rgba(15, 25, 21, 0.48);
  }

  .shell-main {
    margin-left: 0;
  }

  .mobile-header {
    position: sticky;
    z-index: 25;
    top: 0;
    display: flex;
    height: 62px;
    align-items: center;
    justify-content: space-between;
    padding: 0 16px;
    border-bottom: 1px solid var(--line);
    background: rgba(248, 249, 246, 0.94);
    backdrop-filter: blur(12px);
  }

  .menu-button {
    color: var(--ink);
  }

  .menu-button:hover {
    background: #e9eee9;
  }

  .mobile-brand {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .mobile-brand strong {
    color: var(--ink);
    font-size: 15px;
    font-weight: 750;
  }
}
</style>
