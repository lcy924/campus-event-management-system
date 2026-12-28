<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import {
  ArrowLeft,
  CircleCheckBig,
  LogIn,
  QrCode,
  ShieldAlert,
} from 'lucide-vue-next'
import BrandMark from '../components/BrandMark.vue'
import { submitCheckin } from '../api/checkins'
import { getApiErrorMessage } from '../api/http'
import { useAuthStore } from '../stores/auth'
import type { CheckinResult } from '../types'

const TOKEN_KEY = 'campus_events_checkin_token'

const auth = useAuthStore()
const router = useRouter()
const phase = ref<'loading' | 'redirecting' | 'submitting' | 'success' | 'error' | 'admin' | 'missing'>('loading')
const result = ref<CheckinResult | null>(null)
const errorMessage = ref('')

function readTokenFromLocation(): string {
  const hash = window.location.hash || ''
  if (!hash.startsWith('#t=')) return ''
  const token = hash.slice(3)
  if (/^[A-Za-z0-9_-]{43}$/.test(token)) {
    sessionStorage.setItem(TOKEN_KEY, token)
  }
  window.history.replaceState(
    window.history.state,
    '',
    `${window.location.pathname}${window.location.search}`,
  )
  return token
}

async function verify(token: string) {
  phase.value = 'submitting'
  try {
    result.value = await submitCheckin(token)
    sessionStorage.removeItem(TOKEN_KEY)
    phase.value = 'success'
  } catch (error) {
    sessionStorage.removeItem(TOKEN_KEY)
    errorMessage.value = getApiErrorMessage(error, '签到失败，请联系现场管理员')
    phase.value = 'error'
  }
}

function switchAccount() {
  auth.clearSession()
  router.replace({ path: '/login', query: { redirect: '/check-in' } })
}

onMounted(async () => {
  const token = readTokenFromLocation() || sessionStorage.getItem(TOKEN_KEY) || ''
  if (!token) {
    phase.value = 'missing'
    return
  }
  if (!auth.initialized) await auth.bootstrap()
  if (!auth.isAuthenticated) {
    phase.value = 'redirecting'
    await router.replace({ path: '/login', query: { redirect: '/check-in' } })
    return
  }
  if (auth.isAdmin) {
    phase.value = 'admin'
    return
  }
  await verify(token)
})
</script>

<template>
  <main class="checkin-page">
    <header class="standalone-header">
      <router-link to="/" class="brand-link" aria-label="返回校园活动">
        <BrandMark :size="35" />
        <span>
          <strong>CampusFlow</strong>
          <small>二维码签到</small>
        </span>
      </router-link>
      <span v-if="auth.user" class="account-chip">{{ auth.user.realName }} · {{ auth.user.username }}</span>
    </header>

    <section class="checkin-panel surface-panel">
      <div v-if="phase === 'loading' || phase === 'redirecting' || phase === 'submitting'" class="state-content">
        <span class="state-icon working"><QrCode :size="34" /></span>
        <p class="eyebrow">活动签到</p>
        <h1>{{ phase === 'submitting' ? '正在验证签到凭证' : '正在准备签到' }}</h1>
        <p class="state-copy">
          {{ phase === 'redirecting' ? '请先登录学生账号，随后会自动继续签到。' : '正在确认当前账号、二维码有效期和报名状态。' }}
        </p>
        <el-button v-if="phase === 'submitting'" type="primary" size="large" loading>
          正在签到
        </el-button>
      </div>

      <div v-else-if="phase === 'success' && result" class="state-content success-content">
        <span class="state-icon success"><CircleCheckBig :size="37" /></span>
        <p class="eyebrow">签到成功</p>
        <h1>已完成活动签到</h1>
        <p class="activity-name">{{ result.activityTitle }}</p>
        <div class="result-time">
          <span>签到时间</span>
          <strong>{{ result.checkedInAt }}</strong>
        </div>
        <div class="state-actions">
          <el-button type="primary" size="large" @click="router.push('/my-activities')">
            查看我的活动
          </el-button>
          <el-button size="large" @click="router.push('/activities')">返回活动大厅</el-button>
        </div>
      </div>

      <div v-else-if="phase === 'error'" class="state-content">
        <span class="state-icon warning"><ShieldAlert :size="35" /></span>
        <p class="eyebrow">未能签到</p>
        <h1>签到没有完成</h1>
        <p class="state-copy error-copy">{{ errorMessage }}</p>
        <div class="state-actions">
          <el-button type="primary" size="large" @click="router.push('/activities')">
            返回活动大厅
          </el-button>
          <el-button size="large" :icon="ArrowLeft" @click="router.back()">返回上一页</el-button>
        </div>
      </div>

      <div v-else-if="phase === 'admin'" class="state-content">
        <span class="state-icon warning"><ShieldAlert :size="35" /></span>
        <p class="eyebrow">账号不匹配</p>
        <h1>请使用学生账号签到</h1>
        <p class="state-copy">当前登录的是管理员账号。二维码签到只接受已正式报名的学生本人登录。</p>
        <el-button type="primary" size="large" :icon="LogIn" @click="switchAccount">
          切换学生账号
        </el-button>
      </div>

      <div v-else class="state-content">
        <span class="state-icon neutral"><QrCode :size="35" /></span>
        <p class="eyebrow">等待扫码</p>
        <h1>未识别到签到二维码</h1>
        <p class="state-copy">请重新扫描活动现场展示的签到二维码，二维码过期后需由管理员重新生成。</p>
        <el-button type="primary" size="large" @click="router.push('/activities')">
          返回活动大厅
        </el-button>
      </div>
    </section>
  </main>
</template>

<style scoped>
.checkin-page {
  display: flex;
  min-height: 100vh;
  align-items: center;
  flex-direction: column;
  padding: 24px;
  background:
    linear-gradient(135deg, rgba(20, 107, 74, 0.09), transparent 45%),
    var(--canvas);
}

.standalone-header {
  display: flex;
  width: 100%;
  max-width: 760px;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 26px;
}

.brand-link {
  display: flex;
  align-items: center;
  gap: 10px;
}

.brand-link > span {
  display: flex;
  flex-direction: column;
}

.brand-link strong {
  color: var(--ink);
  font-size: 16px;
  font-weight: 760;
}

.brand-link small {
  margin-top: 2px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 650;
}

.account-chip {
  display: inline-flex;
  max-width: 55%;
  min-height: 32px;
  align-items: center;
  overflow: hidden;
  padding: 4px 11px;
  border: 1px solid var(--line);
  border-radius: 999px;
  background: rgba(255, 255, 255, 0.72);
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.checkin-panel {
  display: grid;
  width: 100%;
  max-width: 760px;
  min-height: 510px;
  place-items: center;
  padding: 50px 42px;
  animation: rise-in 0.42s ease both;
}

.state-content {
  display: flex;
  max-width: 540px;
  align-items: center;
  flex-direction: column;
  text-align: center;
}

.state-icon {
  display: grid;
  width: 76px;
  height: 76px;
  margin-bottom: 22px;
  place-items: center;
  border-radius: 18px;
}

.state-icon.working {
  background: #e1efe8;
  color: var(--brand);
}

.state-icon.success {
  background: #dcefe3;
  color: #11613f;
}

.state-icon.warning {
  background: #f9e8e1;
  color: #a54732;
}

.state-icon.neutral {
  background: #e9eeea;
  color: #607068;
}

.state-content h1 {
  color: var(--ink);
  font-size: clamp(27px, 5vw, 36px);
  font-weight: 750;
  line-height: 1.22;
}

.state-copy {
  margin-top: 13px;
  color: var(--muted);
  font-size: 15px;
  line-height: 1.75;
}

.error-copy {
  color: #8f4033;
  font-weight: 630;
}

.activity-name {
  margin-top: 12px;
  color: var(--ink-soft);
  font-size: 17px;
  font-weight: 680;
  line-height: 1.55;
}

.result-time {
  display: flex;
  align-items: baseline;
  gap: 12px;
  margin-top: 20px;
  padding: 11px 16px;
  border: 1px solid #cce0d5;
  border-radius: 7px;
  background: #f0f7f3;
}

.result-time span {
  color: var(--muted);
  font-size: 12px;
  font-weight: 650;
}

.result-time strong {
  color: var(--brand-deep);
  font-size: 15px;
  font-variant-numeric: tabular-nums;
  font-weight: 720;
}

.state-actions {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 9px;
  margin-top: 26px;
}

.state-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

@media (max-width: 560px) {
  .checkin-page {
    padding: 16px;
  }

  .standalone-header {
    margin-bottom: 16px;
  }

  .account-chip {
    display: none;
  }

  .checkin-panel {
    min-height: 500px;
    padding: 36px 20px;
  }

  .state-actions,
  .state-actions :deep(.el-button) {
    width: 100%;
  }
}
</style>
