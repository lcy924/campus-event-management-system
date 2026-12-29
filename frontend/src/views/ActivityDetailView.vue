<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  ArrowLeft,
  Ban,
  Building2,
  CalendarCheck2,
  CalendarDays,
  CircleCheck,
  Clock3,
  FileText,
  Hash,
  MapPin,
  RefreshCw,
  Users,
} from 'lucide-vue-next'
import CategoryArtwork from '../components/CategoryArtwork.vue'
import { getActivityDetail, getAdminActivityDetail } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import {
  cancelActivityRegistration,
  getMyRegistrationSummary,
  registerActivity,
} from '../api/registrations'
import { useAuthStore } from '../stores/auth'
import type { Activity, RegistrationSummary } from '../types'
import {
  formatDay,
  formatDeadline,
  formatTimeRange,
  getCategoryTheme,
  statusMeta,
} from '../utils/activity'
import {
  canCancelSummary,
  canRegisterSummary,
  registrationStatusMeta,
} from '../utils/registration'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const activity = ref<Activity | null>(null)
const summary = ref<RegistrationSummary | null>(null)
const loading = ref(true)
const summaryLoading = ref(false)
const actionLoading = ref<'register' | 'cancel' | null>(null)
const errorMessage = ref('')
const summaryError = ref('')

const theme = computed(() => getCategoryTheme(activity.value?.category || ''))
const date = computed(() => (activity.value ? formatDay(activity.value.startTime) : null))
const status = computed(() => (activity.value ? statusMeta[activity.value.status] : null))
const isStudent = computed(() => auth.user?.role === 'STUDENT')
const registrationStatus = computed(() =>
  summary.value?.myStatus ? registrationStatusMeta[summary.value.myStatus] : null,
)
const registrationPhase = computed(() => {
  if (!activity.value) return ''
  const now = Date.now()
  const deadline = Date.parse(activity.value.registrationDeadline.replace(' ', 'T'))
  const start = Date.parse(activity.value.startTime.replace(' ', 'T'))
  if (now < deadline) return '报名进行中'
  if (now < start) return '报名已截止'
  return '活动已开始'
})
const checkinPhase = computed(() => {
  if (!activity.value) return ''
  if (activity.value.status === 'CANCELLED') return '活动已取消'
  const now = Date.now()
  const start = Date.parse(activity.value.startTime.replace(' ', 'T'))
  const end = Date.parse(activity.value.endTime.replace(' ', 'T'))
  if (now < start) return '活动开始后开放'
  if (now < end) return '签到时段进行中'
  return '活动已结束'
})
const checkinPhaseActive = computed(() => checkinPhase.value === '签到时段进行中')
const registrationPhaseActive = computed(() => registrationPhase.value === '报名进行中')
const canRegister = computed(() => {
  if (!activity.value) return false
  return canRegisterSummary(
    summary.value,
    activity.value.registrationDeadline,
    activity.value.startTime,
    activity.value.status,
  )
})
const canCancel = computed(() => {
  if (!activity.value) return false
  return canCancelSummary(summary.value, activity.value.startTime, activity.value.status)
})
const quotaPercent = computed(() => {
  if (!summary.value || summary.value.capacity <= 0) return 0
  return Math.min(100, Math.round((summary.value.registeredCount / summary.value.capacity) * 100))
})
const registrationHeadline = computed(() => {
  if (summaryError.value) return '报名信息暂时不可用'
  if (!summary.value) return '正在读取报名信息'
  if (summary.value.myStatus === 'REGISTERED') return '已正式报名'
  if (summary.value.myStatus === 'WAITLISTED') return '正在候补'
  if (summary.value.myStatus === 'CHECKED_IN') return '已完成签到'
  if (summary.value.myStatus === 'CANCELLED') return '报名已取消'
  return summary.value.remainingCapacity > 0 ? '当前可报名' : '名额已满，可加入候补'
})
const registrationNote = computed(() => {
  if (!activity.value || !summary.value) return ''
  if (summary.value.myStatus === 'REGISTERED') {
    return summary.value.registeredAt
      ? `报名时间 ${summary.value.registeredAt.slice(5, 16)}`
      : '已占用一个正式名额'
  }
  if (summary.value.myStatus === 'WAITLISTED') {
    return summary.value.queueAt
      ? `候补时间 ${summary.value.queueAt.slice(5, 16)}，有名额时按顺序递补`
      : '有名额时将按候补顺序自动递补'
  }
  if (summary.value.myStatus === 'CHECKED_IN') {
    return summary.value.checkedInAt
      ? `签到时间 ${summary.value.checkedInAt.slice(5, 16)}`
      : '已完成现场签到'
  }
  if (summary.value.myStatus === 'CANCELLED') {
    return canRegister.value ? '当前仍可重新报名' : '当前已不能重新报名该活动'
  }
  return summary.value.remainingCapacity > 0
    ? `剩余 ${summary.value.remainingCapacity} 个正式名额`
    : '正式名额已满，报名后将进入候补队列'
})

async function loadDetail() {
  const id = String(route.params.id || '')
  loading.value = true
  errorMessage.value = ''
  summary.value = null
  summaryError.value = ''
  try {
    activity.value = auth.isAdmin ? await getAdminActivityDetail(id) : await getActivityDetail(id)
    if (activity.value) {
      document.title = `${activity.value.title} · 校园活动`
      if (isStudent.value) {
        await loadSummary()
      }
    }
  } catch (error) {
    activity.value = null
    errorMessage.value = getApiErrorMessage(error, '活动不存在或暂时无法查看')
  } finally {
    loading.value = false
  }
}

async function loadSummary() {
  if (!activity.value) return
  summaryLoading.value = true
  summaryError.value = ''
  try {
    summary.value = await getMyRegistrationSummary(activity.value.id)
  } catch (error) {
    summary.value = null
    summaryError.value = getApiErrorMessage(error, '报名信息加载失败')
  } finally {
    summaryLoading.value = false
  }
}

async function submitRegistration() {
  if (!activity.value || actionLoading.value || !canRegister.value) return
  actionLoading.value = 'register'
  try {
    const result = await registerActivity(activity.value.id)
    summary.value = result
    ElMessage.success(
      result.myStatus === 'WAITLISTED' ? '名额已满，已进入候补队列' : '报名成功',
    )
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '报名失败，请稍后重试'))
  } finally {
    actionLoading.value = null
  }
}

async function cancelRegistration() {
  if (!activity.value || !summary.value || actionLoading.value || !canCancel.value) return
  const isFormal = summary.value.myStatus === 'REGISTERED'
  try {
    await ElMessageBox.confirm(
      isFormal
        ? '取消正式报名后，系统将按候补顺序自动递补一位候补用户。'
        : '退出候补后，如再次报名将重新排到候补队尾。',
      isFormal ? '确认取消报名' : '确认退出候补',
      {
        type: 'warning',
        confirmButtonText: isFormal ? '确认取消' : '确认退出',
        cancelButtonText: '暂不操作',
        distinguishCancelAndClose: true,
      },
    )
  } catch {
    return
  }

  actionLoading.value = 'cancel'
  try {
    summary.value = await cancelActivityRegistration(activity.value.id)
    ElMessage.success(isFormal ? '已取消报名' : '已退出候补队列')
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '取消报名失败，请稍后重试'))
  } finally {
    actionLoading.value = null
  }
}

function goBack() {
  const historyState = window.history.state as { back?: string | null } | null
  if (historyState?.back) {
    router.back()
    return
  }
  router.push(auth.isAdmin ? '/admin/activities' : '/activities')
}

watch(() => route.params.id, loadDetail, { immediate: true })
</script>

<template>
  <div class="detail-page">
    <div class="detail-topbar">
      <button type="button" class="back-button" @click="goBack">
        <ArrowLeft :size="18" />
        返回{{ auth.isAdmin ? '活动管理' : '活动大厅' }}
      </button>
    </div>

    <div v-if="loading" class="detail-loading">
      <div class="loading-hero"></div>
      <div class="loading-grid">
        <div class="loading-panel wide"></div>
        <div class="loading-panel"></div>
      </div>
    </div>

    <div v-else-if="errorMessage || !activity" class="detail-error surface-panel">
      <el-result icon="warning" title="无法查看该活动" :sub-title="errorMessage">
        <template #extra>
          <el-button type="primary" @click="goBack">返回活动大厅</el-button>
        </template>
      </el-result>
    </div>

    <template v-else>
      <section
        class="detail-hero"
        :style="{ backgroundColor: theme.background, color: theme.foreground }"
      >
        <CategoryArtwork class="hero-artwork" :category="activity.category" variant="detail" />
        <div class="hero-content">
          <div class="hero-labels">
            <span class="category-label" :style="{ backgroundColor: theme.accent }">
              {{ activity.category }}
            </span>
            <span v-if="status" class="status-pill" :class="status.tone">
              {{ status.label }}
            </span>
          </div>
          <h1>{{ activity.title }}</h1>
          <div class="hero-meta">
            <span>
              <MapPin :size="18" />
              {{ activity.location }}
            </span>
            <span>
              <Clock3 :size="18" />
              {{ formatTimeRange(activity.startTime, activity.endTime) }}
            </span>
          </div>
        </div>

        <div v-if="date" class="hero-date" aria-label="活动日期">
          <span>{{ date.month }} · {{ date.weekday }}</span>
          <strong>{{ date.day }}</strong>
        </div>
      </section>

      <div v-if="activity.status === 'CANCELLED'" class="status-notice cancelled">
        <Ban :size="18" />
        <span>该活动已取消，不再面向学生展示。</span>
      </div>
      <div v-else-if="activity.status === 'DRAFT'" class="status-notice draft">
        <FileText :size="18" />
        <span>该活动当前为草稿，仅管理员可见。</span>
      </div>

      <section
        v-if="isStudent"
        v-loading="summaryLoading"
        class="registration-panel surface-panel"
        :class="summary?.myStatus ? `state-${summary.myStatus.toLowerCase()}` : 'state-none'"
      >
        <div class="registration-main">
          <span
            class="registration-icon"
            :class="registrationStatus ? registrationStatus.tone : 'available'"
          >
            <CalendarCheck2 v-if="summary?.myStatus === 'REGISTERED'" :size="24" />
            <CircleCheck v-else-if="summary?.myStatus === 'CHECKED_IN'" :size="24" />
            <Clock3 v-else-if="summary?.myStatus === 'WAITLISTED'" :size="24" />
            <Ban v-else-if="summary?.myStatus === 'CANCELLED'" :size="24" />
            <Users v-else :size="24" />
          </span>
          <div class="registration-copy">
            <span class="registration-kicker">我的报名</span>
            <div class="registration-title-line">
              <h2>{{ registrationHeadline }}</h2>
              <span
                v-if="registrationStatus"
                class="status-pill"
                :class="registrationStatus.tone"
              >
                {{ registrationStatus.label }}
              </span>
            </div>
            <p v-if="!summaryError">{{ registrationNote || '正在读取当前名额与报名状态' }}</p>
            <p v-else class="registration-error">{{ summaryError }}</p>
          </div>
        </div>

        <div v-if="summary" class="quota-panel" aria-label="活动名额统计">
          <div class="quota-heading">
            <span>正式名额</span>
            <strong>{{ summary.registeredCount }}<em>/{{ summary.capacity }}</em></strong>
          </div>
          <div class="quota-track">
            <i :style="{ width: `${quotaPercent}%` }"></i>
          </div>
          <div class="quota-meta">
            <span>剩余 {{ summary.remainingCapacity }} 个</span>
            <span>候补 {{ summary.waitlistedCount }} 人</span>
          </div>
        </div>

        <div class="registration-actions">
          <el-button
            v-if="summaryError"
            :icon="RefreshCw"
            :loading="summaryLoading"
            @click="loadSummary"
          >
            重新加载
          </el-button>
          <template v-else>
            <el-button
              v-if="summary?.myStatus === 'REGISTERED' || summary?.myStatus === 'WAITLISTED'"
              type="danger"
              plain
              :loading="actionLoading === 'cancel'"
              :disabled="!canCancel || actionLoading !== null"
              @click="cancelRegistration"
            >
              {{ summary.myStatus === 'REGISTERED' ? '取消报名' : '退出候补' }}
            </el-button>
            <el-button
              v-else-if="summary?.myStatus === 'CHECKED_IN'"
              type="success"
              plain
              disabled
            >
              已签到
            </el-button>
            <el-button
              v-else
              type="primary"
              :loading="actionLoading === 'register'"
              :disabled="!canRegister || actionLoading !== null || summaryLoading"
              @click="submitRegistration"
            >
              {{
                summary?.remainingCapacity === 0
                  ? summary?.myStatus === 'CANCELLED'
                    ? '重新加入候补'
                    : '加入候补'
                  : summary?.myStatus === 'CANCELLED'
                    ? '重新报名'
                    : '立即报名'
              }}
            </el-button>
          </template>
        </div>
      </section>

      <section v-if="isStudent && !summaryError" class="journey-strip" aria-label="活动参与进度">
        <div class="journey-step" :class="{ active: registrationPhaseActive }">
          <span class="step-index">01</span>
          <div>
            <small>报名阶段</small>
            <strong>{{ registrationPhase || '读取中' }}</strong>
          </div>
        </div>
        <span class="step-line" aria-hidden="true"></span>
        <div class="journey-step" :class="{ active: summary?.myStatus === 'WAITLISTED' }">
          <span class="step-index">02</span>
          <div>
            <small>候补状态</small>
            <strong>
              {{
                summary
                  ? summary.waitlistedCount > 0
                    ? `候补 ${summary.waitlistedCount} 人`
                    : '当前无候补'
                  : '读取中'
              }}
            </strong>
          </div>
        </div>
        <span class="step-line" aria-hidden="true"></span>
        <div class="journey-step" :class="{ active: checkinPhaseActive }">
          <span class="step-index">03</span>
          <div>
            <small>现场签到</small>
            <strong>{{ checkinPhase || '读取中' }}</strong>
          </div>
        </div>
      </section>

      <div class="detail-layout">
        <article class="description-panel surface-panel">
          <div class="section-title">
            <span class="title-mark" :style="{ backgroundColor: theme.accent }"></span>
            <div>
              <p>ABOUT</p>
              <h2>活动介绍</h2>
            </div>
          </div>
          <p class="description-text">{{ activity.description }}</p>
        </article>

        <aside class="facts-panel surface-panel">
          <h2>活动信息</h2>
          <dl>
            <div class="fact-row">
              <dt>
                <CalendarDays :size="18" />
                <span>活动时间</span>
              </dt>
              <dd>{{ formatTimeRange(activity.startTime, activity.endTime) }}</dd>
            </div>
            <div class="fact-row">
              <dt>
                <Clock3 :size="18" />
                <span>报名截止</span>
              </dt>
              <dd>{{ formatDeadline(activity.registrationDeadline) }}</dd>
            </div>
            <div class="fact-row">
              <dt>
                <MapPin :size="18" />
                <span>活动地点</span>
              </dt>
              <dd>{{ activity.location }}</dd>
            </div>
            <div class="fact-row">
              <dt>
                <Building2 :size="18" />
                <span>主办方</span>
              </dt>
              <dd>{{ activity.organizer }}</dd>
            </div>
            <div class="fact-row inline-facts">
              <div>
                <dt>
                  <Users :size="18" />
                  <span>活动名额</span>
                </dt>
                <dd>{{ activity.capacity }} 人</dd>
              </div>
              <div>
                <dt>
                  <Hash :size="18" />
                  <span>活动编号</span>
                </dt>
                <dd>#{{ activity.id }}</dd>
              </div>
            </div>
          </dl>
        </aside>
      </div>
    </template>
  </div>
</template>

<style scoped>
.detail-page {
  width: 100%;
  max-width: 1280px;
  margin: 0 auto;
  padding: 28px 38px 56px;
  animation: rise-in 0.42s ease both;
}

.detail-topbar {
  margin-bottom: 18px;
}

.back-button {
  display: inline-flex;
  min-height: 38px;
  align-items: center;
  gap: 7px;
  padding: 0 3px;
  border: 0;
  background: transparent;
  color: var(--ink-soft);
  cursor: pointer;
  font-size: 14px;
  font-weight: 670;
}

.back-button:hover {
  color: var(--brand);
}

.back-button:focus-visible {
  border-radius: 4px;
  outline: 2px solid var(--brand);
  outline-offset: 3px;
}

.detail-hero {
  position: relative;
  display: flex;
  overflow: hidden;
  min-height: 330px;
  align-items: flex-end;
  padding: 38px 42px 40px;
  border-radius: 8px;
  isolation: isolate;
}

.hero-artwork {
  position: absolute;
  z-index: -1;
  inset: 0;
}

.hero-content {
  max-width: calc(100% - 150px);
}

.hero-labels {
  display: flex;
  align-items: center;
  gap: 9px;
  margin-bottom: 18px;
}

.category-label {
  display: inline-flex;
  min-height: 27px;
  align-items: center;
  padding: 3px 11px;
  border-radius: 999px;
  color: #fff;
  font-size: 12px;
  font-weight: 720;
}

.detail-hero .status-pill {
  background: rgba(255, 255, 255, 0.72);
  color: #503718;
}

.detail-hero h1 {
  max-width: 840px;
  color: currentColor;
  font-size: clamp(34px, 4.4vw, 58px);
  font-weight: 760;
  line-height: 1.16;
}

.hero-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 10px 25px;
  margin-top: 23px;
  font-size: 15px;
  font-weight: 650;
  opacity: 0.9;
}

.hero-meta span {
  display: inline-flex;
  align-items: center;
  gap: 7px;
}

.hero-date {
  position: absolute;
  right: 38px;
  bottom: 38px;
  display: flex;
  width: 92px;
  height: 104px;
  align-items: center;
  justify-content: center;
  flex-direction: column;
  border: 1px solid rgba(23, 35, 30, 0.08);
  border-radius: 8px;
  background: #fffdf8;
  color: var(--ink);
  box-shadow: 0 12px 28px rgba(23, 35, 30, 0.12);
}

.hero-date span {
  color: var(--muted);
  font-size: 12px;
  font-weight: 680;
}

.hero-date strong {
  margin-top: 2px;
  font-size: 42px;
  font-weight: 780;
  line-height: 1;
}

.status-notice {
  display: flex;
  align-items: center;
  gap: 9px;
  margin-top: 18px;
  padding: 12px 15px;
  border: 1px solid;
  border-radius: 8px;
  font-size: 14px;
  font-weight: 650;
}

.status-notice.cancelled {
  border-color: #efc8c1;
  background: #fff1ef;
  color: #9e3d31;
}

.status-notice.draft {
  border-color: #ead7ae;
  background: #fbf4e5;
  color: #8a5c16;
}

.registration-panel {
  position: relative;
  display: grid;
  align-items: center;
  grid-template-columns: minmax(0, 1.15fr) minmax(240px, 0.75fr) auto;
  gap: 26px;
  margin-top: 18px;
  padding: 20px 24px;
  border-left: 4px solid var(--state-accent, #cbd3cc);
  overflow: hidden;
}

.registration-panel.state-registered,
.registration-panel.state-checked_in {
  --state-accent: #23805d;
}

.registration-panel.state-waitlisted {
  --state-accent: #d59a33;
}

.registration-panel.state-cancelled {
  --state-accent: #b85a4a;
}

.registration-main {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 14px;
}

.registration-icon {
  display: grid;
  width: 50px;
  height: 50px;
  flex: none;
  place-items: center;
  border-radius: 8px;
  background: var(--brand-soft);
  color: var(--brand);
}

.registration-icon.waitlisted {
  background: #fbf0d8;
  color: #966318;
}

.registration-icon.cancelled {
  background: #f8e5e2;
  color: #a54235;
}

.registration-icon.checked-in {
  background: #dceee4;
  color: #12613f;
}

.registration-copy {
  min-width: 0;
}

.registration-kicker {
  color: var(--muted);
  font-size: 11px;
  font-weight: 720;
}

.registration-copy h2 {
  margin-top: 2px;
  color: var(--ink);
  font-size: 20px;
  font-weight: 740;
}

.registration-title-line {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}

.registration-title-line .status-pill {
  margin-top: 2px;
}

.registration-copy p {
  margin-top: 4px;
  color: var(--muted);
  font-size: 13px;
  line-height: 1.5;
}

.registration-copy .registration-error {
  color: var(--danger);
}

.quota-panel {
  min-width: 0;
}

.quota-heading,
.quota-meta {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 12px;
}

.quota-heading span {
  color: var(--muted);
  font-size: 12px;
  font-weight: 650;
}

.quota-heading strong {
  color: var(--ink);
  font-size: 20px;
  font-weight: 760;
}

.quota-heading em {
  color: var(--muted);
  font-size: 13px;
  font-style: normal;
  font-weight: 620;
}

.quota-track {
  overflow: hidden;
  height: 6px;
  margin-top: 8px;
  border-radius: 99px;
  background: #e8ede9;
}

.quota-track i {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: var(--brand);
  transition: width 0.25s ease;
}

.quota-meta {
  margin-top: 7px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.registration-actions {
  display: flex;
  justify-content: flex-end;
}

.registration-actions :deep(.el-button) {
  min-width: 116px;
}

.journey-strip {
  display: grid;
  align-items: center;
  grid-template-columns: auto minmax(36px, 1fr) auto minmax(36px, 1fr) auto;
  gap: 14px;
  margin-top: 12px;
  padding: 13px 20px;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.58);
}

.journey-step {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 10px;
}

.step-index {
  display: grid;
  width: 31px;
  height: 31px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: #e9eeea;
  color: #69766f;
  font-size: 10px;
  font-weight: 760;
}

.journey-step.active .step-index {
  background: #dcece3;
  color: var(--brand-deep);
}

.journey-step > div {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.journey-step small {
  color: var(--muted);
  font-size: 10px;
  font-weight: 650;
}

.journey-step strong {
  overflow: hidden;
  margin-top: 2px;
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 690;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.journey-step.active strong {
  color: var(--brand-deep);
}

.step-line {
  height: 1px;
  background: #dfe4de;
}

.detail-layout {
  display: grid;
  align-items: start;
  grid-template-columns: minmax(0, 1.65fr) minmax(310px, 0.85fr);
  gap: 22px;
  margin-top: 22px;
}

.description-panel {
  min-height: 360px;
  padding: 30px 32px 36px;
}

.section-title {
  display: flex;
  align-items: center;
  gap: 12px;
  padding-bottom: 20px;
  border-bottom: 1px solid var(--line);
}

.title-mark {
  width: 5px;
  height: 38px;
  border-radius: 99px;
}

.section-title p {
  color: var(--subtle);
  font-size: 10px;
  font-weight: 760;
  letter-spacing: 0;
}

.section-title h2,
.facts-panel h2 {
  color: var(--ink);
  font-size: 20px;
  font-weight: 740;
}

.description-text {
  margin-top: 24px;
  color: var(--ink-soft);
  font-size: 16px;
  line-height: 1.95;
  white-space: pre-wrap;
}

.facts-panel {
  padding: 26px 24px 18px;
}

.facts-panel h2 {
  padding-bottom: 17px;
  border-bottom: 1px solid var(--line);
}

.facts-panel dl {
  margin: 0;
}

.fact-row {
  padding: 17px 0;
  border-bottom: 1px solid #edf0ec;
}

.fact-row:last-child {
  border-bottom: 0;
}

.fact-row dt {
  display: flex;
  align-items: center;
  gap: 7px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 650;
}

.fact-row dt svg {
  color: var(--brand);
}

.fact-row dd {
  margin: 7px 0 0 25px;
  color: var(--ink);
  font-size: 14px;
  font-weight: 660;
  line-height: 1.55;
}

.inline-facts {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 16px;
}

.inline-facts dd {
  margin-left: 0;
}

.detail-loading {
  display: grid;
  gap: 22px;
}

.loading-hero,
.loading-panel {
  border: 1px solid var(--line);
  border-radius: 8px;
  background: #e9ece8;
  animation: pulse 1.4s ease-in-out infinite;
}

.loading-hero {
  height: 330px;
}

.loading-grid {
  display: grid;
  grid-template-columns: 1.65fr 0.85fr;
  gap: 22px;
}

.loading-panel {
  height: 360px;
}

.detail-error {
  padding: 48px 20px;
}

@keyframes pulse {
  50% {
    opacity: 0.55;
  }
}

@media (max-width: 920px) {
  .detail-page {
    padding: 22px 20px 44px;
  }

  .registration-panel {
    grid-template-columns: minmax(0, 1fr) minmax(220px, 0.75fr);
  }

  .registration-actions {
    grid-column: 1 / -1;
  }

  .detail-layout {
    grid-template-columns: 1fr;
  }

  .description-panel {
    min-height: auto;
  }

  .journey-strip {
    grid-template-columns: 1fr 1fr 1fr;
  }

  .step-line {
    display: none;
  }
}

@media (max-width: 680px) {
  .detail-page {
    padding: 16px 16px 36px;
  }

  .detail-hero {
    min-height: 320px;
    align-items: flex-end;
    padding: 26px 22px 30px;
  }

  .hero-content {
    max-width: 100%;
  }

  .detail-hero h1 {
    font-size: 32px;
  }

  .hero-meta {
    flex-direction: column;
    gap: 8px;
    margin-top: 18px;
    padding-right: 0;
    font-size: 13px;
  }

  .hero-date {
    display: none;
  }

  .hero-artwork :deep(.art-icon) {
    display: none;
  }

  .hero-artwork :deep(.art-bar) {
    display: none;
  }

  .registration-panel {
    grid-template-columns: 1fr;
    gap: 18px;
    padding: 18px;
  }

  .registration-actions,
  .registration-actions :deep(.el-button) {
    width: 100%;
  }

  .journey-strip {
    grid-template-columns: 1fr;
    gap: 11px;
    padding: 14px 16px;
  }

  .journey-step {
    padding-bottom: 11px;
    border-bottom: 1px solid #e7ebe7;
  }

  .journey-step:last-child {
    padding-bottom: 0;
    border-bottom: 0;
  }

  .description-panel,
  .facts-panel {
    padding: 24px 20px;
  }
}
</style>
