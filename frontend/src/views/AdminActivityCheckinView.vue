<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  ArrowLeft,
  CircleCheckBig,
  Clock3,
  QrCode,
  RefreshCw,
  ScanLine,
  Square,
  UsersRound,
} from 'lucide-vue-next'
import { getAdminActivityDetail } from '../api/activities'
import {
  closeAdminCheckin,
  getAdminCheckinSummary,
  openAdminCheckin,
} from '../api/checkins'
import { getApiErrorMessage } from '../api/http'
import { getAdminRegistrations } from '../api/registrations'
import type {
  Activity,
  AdminCheckinOpened,
  AdminCheckinSummary,
  AdminRegistration,
  CheckinSessionState,
} from '../types'
import { formatDateTime } from '../utils/activity'

const route = useRoute()
const router = useRouter()
const activity = ref<Activity | null>(null)
const summary = ref<AdminCheckinSummary | null>(null)
const checkedRecords = ref<AdminRegistration[]>([])
const checkedTotal = ref(0)
const checkedPage = ref(1)
const pageSize = 8
const loading = ref(false)
const tableLoading = ref(false)
const loadError = ref('')
const action = ref<'open' | 'close' | null>(null)
const qr = ref<AdminCheckinOpened | null>(null)
const remainingSeconds = ref(0)
let countdownTimer: number | undefined
let expiryRefreshTriggered = false
let requestSequence = 0

const stateMeta: Record<CheckinSessionState, { label: string; tone: string }> = {
  NOT_OPENED: { label: '尚未开启', tone: 'idle' },
  OPEN: { label: '签到开放中', tone: 'open' },
  EXPIRED: { label: '二维码已过期', tone: 'expired' },
  CLOSED: { label: '签到已关闭', tone: 'closed' },
}

const currentState = computed<CheckinSessionState>(() => summary.value?.state || 'NOT_OPENED')
const qrIsVisible = computed(() => Boolean(qr.value && remainingSeconds.value > 0))
const countdownText = computed(() => {
  const minutes = Math.floor(remainingSeconds.value / 60)
  const seconds = remainingSeconds.value % 60
  return `${String(minutes).padStart(2, '0')}:${String(seconds).padStart(2, '0')}`
})
const windowHint = computed(() => {
  if (!activity.value) return ''
  if (activity.value.status !== 'PUBLISHED') return '只有已发布活动可以签到'
  const now = Date.now()
  const start = Date.parse(activity.value.startTime.replace(' ', 'T'))
  const end = Date.parse(activity.value.endTime.replace(' ', 'T'))
  if (now < start) return `活动开始后可开启：${formatDateTime(activity.value.startTime)}`
  if (now >= end) return '活动已经结束，签到入口不可再开启'
  return `签到时段：${formatDateTime(activity.value.startTime)} 至 ${formatDateTime(activity.value.endTime)}`
})

function activityId(): string {
  return String(route.params.id || '')
}

function startCountdown() {
  if (countdownTimer) window.clearInterval(countdownTimer)
  countdownTimer = window.setInterval(() => {
    if (remainingSeconds.value > 0) {
      remainingSeconds.value -= 1
      if (remainingSeconds.value === 0 && !expiryRefreshTriggered) {
        expiryRefreshTriggered = true
        void loadSummary().catch(() => undefined)
      }
    }
  }, 1000)
}

async function loadSummary() {
  const result = await getAdminCheckinSummary(activityId())
  summary.value = result
  remainingSeconds.value = result.remainingSeconds
  if (result.remainingSeconds > 0) expiryRefreshTriggered = false
}

async function loadCheckedRecords() {
  tableLoading.value = true
  try {
    const result = await getAdminRegistrations(activityId(), {
      page: checkedPage.value,
      size: pageSize,
      status: 'CHECKED_IN',
    })
    checkedRecords.value = result.records
    checkedTotal.value = result.total
    if (result.pages > 0 && checkedPage.value > result.pages) {
      checkedPage.value = result.pages
      await loadCheckedRecords()
    }
  } finally {
    tableLoading.value = false
  }
}

async function loadData() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const [activityResult, summaryResult, recordsResult] = await Promise.all([
      getAdminActivityDetail(activityId()),
      getAdminCheckinSummary(activityId()),
      getAdminRegistrations(activityId(), {
        page: checkedPage.value,
        size: pageSize,
        status: 'CHECKED_IN',
      }),
    ])
    if (sequence !== requestSequence) return
    activity.value = activityResult
    summary.value = summaryResult
    remainingSeconds.value = summaryResult.remainingSeconds
    expiryRefreshTriggered = summaryResult.remainingSeconds === 0
    checkedRecords.value = recordsResult.records
    checkedTotal.value = recordsResult.total
  } catch (error) {
    if (sequence !== requestSequence) return
    loadError.value = getApiErrorMessage(error, '签到信息加载失败')
  } finally {
    if (sequence === requestSequence) loading.value = false
  }
}

async function refreshData() {
  loading.value = true
  loadError.value = ''
  try {
    await Promise.all([loadSummary(), loadCheckedRecords()])
  } catch (error) {
    loadError.value = getApiErrorMessage(error, '签到信息加载失败')
  } finally {
    loading.value = false
  }
}

async function handleOpen() {
  if (!summary.value?.canOpen || action.value) return
  if (summary.value.state === 'OPEN') {
    try {
      await ElMessageBox.confirm(
        '重新生成后，当前已经展示或转发的二维码会立即失效。',
        '重新生成签到二维码',
        {
          type: 'warning',
          confirmButtonText: '重新生成',
          cancelButtonText: '暂不操作',
          distinguishCancelAndClose: true,
        },
      )
    } catch {
      return
    }
  }
  action.value = 'open'
  try {
    const result = await openAdminCheckin(activityId())
    qr.value = result
    await loadSummary()
    ElMessage.success(summary.value?.state === 'OPEN' ? '签到二维码已生成' : '签到已开启')
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '开启签到失败'))
  } finally {
    action.value = null
  }
}

async function handleClose() {
  if (action.value || summary.value?.state !== 'OPEN') return
  try {
    await ElMessageBox.confirm(
      '关闭后，当前二维码将立即失效，学生无法继续签到。',
      '确认关闭签到',
      {
        type: 'warning',
        confirmButtonText: '确认关闭',
        cancelButtonText: '暂不关闭',
        distinguishCancelAndClose: true,
      },
    )
  } catch {
    return
  }
  action.value = 'close'
  try {
    summary.value = await closeAdminCheckin(activityId())
    remainingSeconds.value = 0
    qr.value = null
    ElMessage.success('签到已关闭')
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '关闭签到失败'))
  } finally {
    action.value = null
  }
}

async function changePage(nextPage: number) {
  checkedPage.value = nextPage
  try {
    await loadCheckedRecords()
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '签到名单加载失败'))
  }
}

function goBack() {
  router.push('/admin/activities')
}

function initial(name: string): string {
  return name.trim().slice(0, 1) || '用'
}

onMounted(() => {
  startCountdown()
  loadData()
})

onBeforeUnmount(() => {
  if (countdownTimer) window.clearInterval(countdownTimer)
})
</script>

<template>
  <div class="page-wrap checkin-admin-page">
    <button type="button" class="back-link" @click="goBack">
      <ArrowLeft :size="18" />
      返回活动管理
    </button>

    <header class="page-heading checkin-heading">
      <div>
        <p class="eyebrow">管理端 · 二维码签到</p>
        <h1>{{ activity?.title || '活动签到管理' }}</h1>
        <p v-if="activity" class="subline">
          #{{ activity.id }} · {{ activity.location }} · {{ formatDateTime(activity.startTime) }}
        </p>
      </div>
      <el-button :icon="RefreshCw" :loading="loading" @click="refreshData">刷新签到数据</el-button>
    </header>

    <div v-if="loadError && !loading" class="surface-panel error-panel">
      <el-empty :description="loadError" :image-size="88">
        <el-button type="primary" :icon="RefreshCw" @click="loadData">重新加载</el-button>
      </el-empty>
    </div>

    <template v-else>
      <section v-loading="loading" class="control-panel surface-panel">
        <div class="control-copy">
          <span class="state-pill" :class="stateMeta[currentState].tone">
            {{ stateMeta[currentState].label }}
          </span>
          <h2>
            {{
              currentState === 'OPEN'
                ? '学生可扫描当前二维码签到'
                : summary?.canOpen
                  ? '当前可以开启签到'
                  : '当前不在可签到时段'
            }}
          </h2>
          <p>{{ windowHint }}</p>
          <p v-if="summary?.expiresAt" class="expiry-copy">
            最近场次有效至 {{ formatDateTime(summary.expiresAt) }}
            <template v-if="currentState === 'OPEN'"> · 剩余 {{ countdownText }}</template>
          </p>
        </div>
        <div class="control-actions">
          <el-button
            v-if="currentState === 'OPEN'"
            type="danger"
            plain
            :icon="Square"
            :loading="action === 'close'"
            :disabled="action !== null"
            @click="handleClose"
          >
            关闭签到
          </el-button>
          <el-button
            type="primary"
            :icon="QrCode"
            :loading="action === 'open'"
            :disabled="!summary?.canOpen || action !== null"
            @click="handleOpen"
          >
            {{ currentState === 'OPEN' ? '重新生成二维码' : '开启签到' }}
          </el-button>
        </div>
      </section>

      <section class="metric-grid" aria-label="签到统计">
        <article class="metric-tile surface-panel">
          <span class="metric-icon green"><CircleCheckBig :size="21" /></span>
          <div>
            <span>签到率</span>
            <strong>{{ summary?.checkinRate.toFixed(1) ?? '0.0' }}<em>%</em></strong>
          </div>
        </article>
        <article class="metric-tile surface-panel">
          <span class="metric-icon blue"><UsersRound :size="21" /></span>
          <div>
            <span>正式应到</span>
            <strong>{{ summary?.eligibleCount ?? 0 }}<em>人</em></strong>
          </div>
        </article>
        <article class="metric-tile surface-panel">
          <span class="metric-icon amber"><Clock3 :size="21" /></span>
          <div>
            <span>尚未签到</span>
            <strong>{{ summary?.uncheckedCount ?? 0 }}<em>人</em></strong>
          </div>
        </article>
      </section>

      <section class="qr-section surface-panel">
        <div v-if="qr && qrIsVisible" class="qr-layout">
          <div class="qr-image-wrap">
            <img :src="qr.qrImageDataUrl" alt="活动签到二维码" width="360" height="360" />
          </div>
          <div class="qr-copy">
            <span class="section-kicker"><ScanLine :size="17" /> 现场签到码</span>
            <h2>请学生使用手机扫码</h2>
            <p>二维码仅用于本次签到，学生仍需登录本人学生账号，且只有正式报名用户能够签到。</p>
            <div class="qr-countdown">
              <span>剩余有效时间</span>
              <strong>{{ countdownText }}</strong>
            </div>
          </div>
        </div>
        <div v-else class="qr-empty">
          <span class="qr-empty-icon"><QrCode :size="30" /></span>
          <div>
            <h2>{{ qr && !qrIsVisible ? '本次二维码已过期' : '二维码仅在生成时展示' }}</h2>
            <p>刷新页面或离开后不会保存原二维码；重新生成后，旧的二维码立即失效。</p>
          </div>
        </div>
      </section>

      <section class="table-panel surface-panel">
        <div class="table-heading">
          <div>
            <p class="eyebrow">签到记录</p>
            <h2>已签到名单</h2>
          </div>
          <span><strong>{{ checkedTotal }}</strong> 人已签到</span>
        </div>

        <el-table
          v-loading="tableLoading"
          :data="checkedRecords"
          row-key="id"
          table-layout="fixed"
          empty-text="暂时还没有学生签到"
        >
          <el-table-column label="学生" min-width="190">
            <template #default="{ row }: { row: AdminRegistration }">
              <div class="student-cell">
                <span class="student-avatar">{{ initial(row.realName) }}</span>
                <div>
                  <strong>{{ row.realName }}</strong>
                  <span>{{ row.username }} · ID {{ row.userId }}</span>
                </div>
              </div>
            </template>
          </el-table-column>
          <el-table-column label="报名时间" min-width="165" class-name="desktop-checkin-column">
            <template #default="{ row }: { row: AdminRegistration }">
              <span class="time-cell">{{ formatDateTime(row.registeredAt) }}</span>
            </template>
          </el-table-column>
          <el-table-column label="签到时间" min-width="145">
            <template #default="{ row }: { row: AdminRegistration }">
              <span class="time-cell strong">{{ formatDateTime(row.checkedInAt) }}</span>
            </template>
          </el-table-column>
          <el-table-column label="状态" width="105" class-name="desktop-checkin-column">
            <template #default>
              <span class="status-pill checked-in">已签到</span>
            </template>
          </el-table-column>
        </el-table>

        <div v-if="checkedTotal > pageSize" class="table-pagination">
          <el-pagination
            background
            layout="prev, pager, next"
            :total="checkedTotal"
            :page-size="pageSize"
            :current-page="checkedPage"
            @current-change="changePage"
          />
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.checkin-admin-page {
  animation: rise-in 0.4s ease both;
}

.back-link {
  display: inline-flex;
  min-height: 36px;
  align-items: center;
  gap: 7px;
  margin-bottom: 13px;
  padding: 0 2px;
  border: 0;
  background: transparent;
  color: var(--ink-soft);
  cursor: pointer;
  font-size: 14px;
  font-weight: 670;
}

.back-link:hover {
  color: var(--brand);
}

.checkin-heading {
  align-items: center;
}

.checkin-heading h1 {
  overflow-wrap: anywhere;
}

.error-panel {
  display: grid;
  min-height: 360px;
  place-items: center;
}

.control-panel {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 28px;
  padding: 24px 26px;
}

.control-copy {
  min-width: 0;
}

.state-pill {
  display: inline-flex;
  min-height: 25px;
  align-items: center;
  padding: 3px 10px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 720;
}

.state-pill.idle {
  background: #eef1ee;
  color: #65726b;
}

.state-pill.open {
  background: #dff1e7;
  color: #12613f;
}

.state-pill.expired {
  background: #fbefd7;
  color: #97631b;
}

.state-pill.closed {
  background: #f8e4e1;
  color: #9f4034;
}

.control-copy h2 {
  margin-top: 11px;
  color: var(--ink);
  font-size: 21px;
  font-weight: 740;
}

.control-copy p {
  margin-top: 6px;
  color: var(--muted);
  font-size: 13px;
  line-height: 1.55;
}

.control-copy .expiry-copy {
  color: var(--ink-soft);
  font-weight: 650;
}

.control-actions {
  display: flex;
  flex: none;
  gap: 9px;
}

.control-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.metric-grid {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 15px;
  margin-top: 16px;
}

.metric-tile {
  display: flex;
  align-items: center;
  gap: 14px;
  padding: 19px 21px;
}

.metric-icon {
  display: grid;
  width: 44px;
  height: 44px;
  flex: none;
  place-items: center;
  border-radius: 8px;
}

.metric-icon.green {
  background: #e0f0e7;
  color: #116345;
}

.metric-icon.blue {
  background: #e5edf6;
  color: #315f8e;
}

.metric-icon.amber {
  background: #fbefd9;
  color: #9b671a;
}

.metric-tile > div {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.metric-tile span:not(.metric-icon) {
  color: var(--muted);
  font-size: 12px;
  font-weight: 650;
}

.metric-tile strong {
  margin-top: 2px;
  color: var(--ink);
  font-size: 27px;
  font-weight: 760;
  line-height: 1.2;
}

.metric-tile em {
  margin-left: 3px;
  color: var(--muted);
  font-size: 13px;
  font-style: normal;
  font-weight: 650;
}

.qr-section {
  margin-top: 16px;
  padding: 24px 26px;
}

.qr-layout {
  display: grid;
  align-items: center;
  grid-template-columns: auto minmax(0, 1fr);
  gap: 30px;
}

.qr-image-wrap {
  display: grid;
  width: 280px;
  height: 280px;
  place-items: center;
  padding: 12px;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: #fff;
}

.qr-image-wrap img {
  display: block;
  width: 100%;
  height: 100%;
}

.section-kicker {
  display: inline-flex;
  align-items: center;
  gap: 7px;
  color: var(--brand);
  font-size: 12px;
  font-weight: 730;
}

.qr-copy h2,
.qr-empty h2 {
  margin-top: 10px;
  color: var(--ink);
  font-size: 24px;
  font-weight: 750;
}

.qr-copy p,
.qr-empty p {
  max-width: 560px;
  margin-top: 10px;
  color: var(--muted);
  font-size: 14px;
  line-height: 1.7;
}

.qr-countdown {
  display: inline-flex;
  align-items: baseline;
  gap: 12px;
  margin-top: 22px;
  padding: 10px 14px;
  border-left: 3px solid var(--brand);
  background: var(--brand-soft);
}

.qr-countdown span {
  color: var(--muted);
  font-size: 12px;
  font-weight: 650;
}

.qr-countdown strong {
  color: var(--brand-deep);
  font-size: 22px;
  font-variant-numeric: tabular-nums;
  font-weight: 760;
}

.qr-empty {
  display: flex;
  align-items: center;
  gap: 17px;
  min-height: 112px;
}

.qr-empty-icon {
  display: grid;
  width: 64px;
  height: 64px;
  flex: none;
  place-items: center;
  border-radius: 8px;
  background: #edf1ee;
  color: #65736b;
}

.qr-empty h2 {
  margin-top: 0;
  font-size: 19px;
}

.qr-empty p {
  margin-top: 5px;
}

.table-panel {
  overflow: hidden;
  margin-top: 16px;
}

.table-heading {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 18px;
  padding: 21px 24px 18px;
  border-bottom: 1px solid var(--line);
}

.table-heading .eyebrow {
  margin-bottom: 3px;
}

.table-heading h2 {
  color: var(--ink);
  font-size: 20px;
  font-weight: 740;
}

.table-heading > span {
  color: var(--muted);
  font-size: 13px;
  font-weight: 620;
}

.table-heading > span strong {
  margin-right: 3px;
  color: var(--ink);
  font-size: 20px;
  font-weight: 760;
}

.table-panel :deep(th.el-table__cell) {
  height: 46px;
  padding: 0;
  background: #f8f9f6;
  color: #69756f;
  font-size: 12px;
  font-weight: 720;
}

.table-panel :deep(td.el-table__cell) {
  height: 70px;
  padding: 8px 0;
}

.table-panel :deep(.cell) {
  padding-inline: 16px;
}

.student-cell {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 11px;
}

.student-avatar {
  display: grid;
  width: 38px;
  height: 38px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: #dfece5;
  color: var(--brand-deep);
  font-size: 14px;
  font-weight: 760;
}

.student-cell > div {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.student-cell strong {
  color: var(--ink);
  font-size: 14px;
  font-weight: 690;
}

.student-cell span:not(.student-avatar) {
  margin-top: 3px;
  color: var(--muted);
  font-size: 12px;
}

.time-cell {
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 600;
}

.time-cell.strong {
  color: var(--brand-deep);
  font-weight: 680;
}

.table-pagination {
  display: flex;
  justify-content: center;
  padding: 18px 16px 20px;
  border-top: 1px solid var(--line);
}

@media (max-width: 900px) {
  .control-panel {
    align-items: flex-start;
    flex-direction: column;
  }

  .metric-grid {
    grid-template-columns: 1fr;
  }

  .qr-layout {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 620px) {
  .checkin-heading :deep(.el-button) {
    width: 100%;
  }

  .control-panel,
  .qr-section {
    padding: 19px 17px;
  }

  .control-actions {
    width: 100%;
    flex-direction: column-reverse;
  }

  .control-actions :deep(.el-button) {
    width: 100%;
  }

  .qr-image-wrap {
    width: 100%;
    height: auto;
    aspect-ratio: 1;
    max-width: 340px;
    margin: 0 auto;
  }

  .qr-empty {
    align-items: flex-start;
  }

  .table-heading {
    align-items: flex-start;
    flex-direction: column;
  }

  .table-panel :deep(.desktop-checkin-column) {
    display: none;
  }
}
</style>
