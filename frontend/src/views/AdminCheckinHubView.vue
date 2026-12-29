<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowUpRight,
  CalendarDays,
  CircleCheckBig,
  Clock3,
  MapPin,
  RefreshCw,
  Search,
  UsersRound,
} from 'lucide-vue-next'
import CategoryArtwork from '../components/CategoryArtwork.vue'
import { getAdminActivities } from '../api/activities'
import { getAdminCheckinSummary } from '../api/checkins'
import { getApiErrorMessage } from '../api/http'
import type {
  Activity,
  AdminCheckinSummary,
  CheckinSessionState,
} from '../types'
import { formatDateTime, getCategoryTheme } from '../utils/activity'

const route = useRoute()
const router = useRouter()
const pageSize = 8
const activities = ref<Activity[]>([])
const summaries = ref<Record<number, AdminCheckinSummary>>({})
const total = ref(0)
const page = ref(1)
const keywordInput = ref('')
const activeKeyword = ref('')
const loading = ref(false)
const loadError = ref('')
let requestSequence = 0

const stateMeta: Record<CheckinSessionState, { label: string; tone: string }> = {
  NOT_OPENED: { label: '待开启', tone: 'idle' },
  OPEN: { label: '签到中', tone: 'open' },
  EXPIRED: { label: '已过期', tone: 'expired' },
  CLOSED: { label: '已关闭', tone: 'closed' },
}

function readQueryValue(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

function summaryFor(id: number): AdminCheckinSummary | undefined {
  return summaries.value[id]
}

function stateFor(activity: Activity): CheckinSessionState {
  return summaryFor(activity.id)?.state || 'NOT_OPENED'
}

function stateLabel(activity: Activity): string {
  const meta = stateMeta[stateFor(activity)]
  return meta.label
}

function actionLabel(activity: Activity): string {
  const summary = summaryFor(activity.id)
  if (summary?.state === 'OPEN') return '进入签到控制'
  if (summary?.canOpen) return '开启签到'
  return '查看签到详情'
}

async function loadActivities() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const result = await getAdminActivities({
      page: page.value,
      size: pageSize,
      keyword: activeKeyword.value || undefined,
      status: 'PUBLISHED',
    })
    if (sequence !== requestSequence) return

    if (result.pages > 0 && page.value > result.pages) {
      page.value = result.pages
      await syncRouteAndLoad()
      return
    }

    const summaryResults = await Promise.allSettled(
      result.records.map((item) => getAdminCheckinSummary(item.id)),
    )
    if (sequence !== requestSequence) return

    const nextSummaries: Record<number, AdminCheckinSummary> = {}
    result.records.forEach((item, index) => {
      const settled = summaryResults[index]
      if (settled.status === 'fulfilled') {
        nextSummaries[item.id] = settled.value
      }
    })
    activities.value = result.records
    summaries.value = nextSummaries
    total.value = result.total
  } catch (error) {
    if (sequence !== requestSequence) return
    activities.value = []
    summaries.value = {}
    total.value = 0
    loadError.value = getApiErrorMessage(error, '签到管理数据加载失败')
  } finally {
    if (sequence === requestSequence) loading.value = false
  }
}

async function syncRouteAndLoad() {
  const query: Record<string, string> = {}
  if (activeKeyword.value) query.keyword = activeKeyword.value
  if (page.value > 1) query.page = String(page.value)
  await router.replace({ query })
  await loadActivities()
}

async function applySearch() {
  activeKeyword.value = keywordInput.value.trim()
  page.value = 1
  await syncRouteAndLoad()
}

async function resetSearch() {
  keywordInput.value = ''
  activeKeyword.value = ''
  page.value = 1
  await syncRouteAndLoad()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await syncRouteAndLoad()
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

function openCheckin(activity: Activity) {
  router.push({
    name: 'admin-activity-checkin',
    params: { id: activity.id },
  })
}

onMounted(() => {
  activeKeyword.value = readQueryValue(route.query.keyword)
  keywordInput.value = activeKeyword.value
  const parsedPage = Number(route.query.page)
  page.value = Number.isFinite(parsedPage) && parsedPage > 0 ? Math.floor(parsedPage) : 1
  loadActivities()
})
</script>

<template>
  <div class="page-wrap checkin-hub-page">
    <header class="page-heading hub-heading">
      <div>
        <p class="eyebrow">管理端 · 签到管理</p>
        <h1>签到管理</h1>
        <p class="subline">选择活动，开启或关闭现场签到二维码并查看实时签到进度。</p>
      </div>
      <el-button :icon="RefreshCw" :loading="loading" @click="loadActivities">刷新进度</el-button>
    </header>

    <section class="hub-toolbar surface-panel" aria-label="搜索已发布活动">
      <el-input
        v-model="keywordInput"
        class="hub-search"
        clearable
        placeholder="搜索活动名称、地点或主办方"
        aria-label="搜索签到活动"
        @keyup.enter="applySearch"
        @clear="applySearch"
      >
        <template #prefix><Search :size="17" /></template>
      </el-input>
      <div class="hub-toolbar-actions">
        <el-button type="primary" :icon="Search" :loading="loading" @click="applySearch">
          搜索
        </el-button>
        <el-button v-if="activeKeyword" @click="resetSearch">清空</el-button>
      </div>
      <span class="hub-total"><strong>{{ total }}</strong> 场已发布活动</span>
    </section>

    <div v-if="loadError && !loading" class="state-panel surface-panel">
      <el-empty :description="loadError" :image-size="92">
        <el-button type="primary" :icon="RefreshCw" @click="loadActivities">重新加载</el-button>
      </el-empty>
    </div>

    <div v-else v-loading="loading" class="hub-body">
      <div v-if="activities.length" class="checkin-grid">
        <article v-for="activity in activities" :key="activity.id" class="checkin-card surface-panel">
          <div
            class="card-banner"
            :style="{
              backgroundColor: getCategoryTheme(activity.category).background,
              color: getCategoryTheme(activity.category).foreground,
            }"
          >
            <CategoryArtwork :category="activity.category" />
            <span class="card-state" :class="stateMeta[stateFor(activity)].tone">
              {{ stateLabel(activity) }}
            </span>
            <span class="card-category">{{ activity.category }}</span>
          </div>

          <div class="card-content">
            <span class="card-id">活动 #{{ activity.id }}</span>
            <h2>{{ activity.title }}</h2>
            <div class="card-meta">
              <span><CalendarDays :size="15" />{{ formatDateTime(activity.startTime) }}</span>
              <span><MapPin :size="15" />{{ activity.location }}</span>
            </div>

            <div class="checkin-metrics">
              <div>
                <span><UsersRound :size="14" />正式应到</span>
                <strong>{{ summaryFor(activity.id)?.eligibleCount ?? '—' }}<em>人</em></strong>
              </div>
              <div>
                <span><CircleCheckBig :size="14" />已签到</span>
                <strong>{{ summaryFor(activity.id)?.checkedInCount ?? '—' }}<em>人</em></strong>
              </div>
              <div>
                <span><Clock3 :size="14" />签到率</span>
                <strong>
                  {{
                    summaryFor(activity.id)
                      ? summaryFor(activity.id)!.checkinRate.toFixed(1)
                      : '—'
                  }}<em>%</em>
                </strong>
              </div>
            </div>

            <div class="card-footer">
              <span v-if="summaryFor(activity.id)?.state === 'OPEN'" class="open-note">
                二维码当前开放中
              </span>
              <span v-else-if="summaryFor(activity.id)?.canOpen" class="ready-note">
                当前处于可签到时段
              </span>
              <span v-else class="idle-note">查看签到时段与历史名单</span>
              <button type="button" class="enter-button" @click="openCheckin(activity)">
                {{ actionLabel(activity) }}
                <ArrowUpRight :size="16" />
              </button>
            </div>
          </div>
        </article>
      </div>

      <div v-else-if="!loading" class="state-panel surface-panel">
        <el-empty
          :description="activeKeyword ? '没有找到匹配的已发布活动' : '暂无可管理签到的已发布活动'"
          :image-size="92"
        >
          <el-button v-if="activeKeyword" @click="resetSearch">清空搜索</el-button>
          <el-button v-else type="primary" @click="router.push('/admin/activities')">
            前往活动管理
          </el-button>
        </el-empty>
      </div>
    </div>

    <div v-if="total > pageSize" class="pagination-wrap">
      <el-pagination
        background
        layout="prev, pager, next"
        :total="total"
        :page-size="pageSize"
        :current-page="page"
        @current-change="changePage"
      />
    </div>
  </div>
</template>

<style scoped>
.checkin-hub-page {
  animation: rise-in 0.4s ease both;
}

.hub-heading {
  align-items: center;
}

.hub-toolbar {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 18px;
  padding: 13px 15px;
}

.hub-search {
  width: min(440px, 100%);
}

.hub-search :deep(.el-input__prefix) {
  color: #8b9791;
}

.hub-toolbar-actions {
  display: flex;
  gap: 8px;
}

.hub-toolbar-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.hub-total {
  margin-left: auto;
  padding-right: 3px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.hub-total strong {
  margin-right: 3px;
  color: var(--ink);
  font-size: 18px;
  font-weight: 760;
}

.hub-body {
  min-height: 320px;
}

.checkin-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 17px;
}

.checkin-card {
  display: flex;
  min-width: 0;
  overflow: hidden;
  flex-direction: column;
}

.card-banner {
  position: relative;
  height: 112px;
  overflow: hidden;
}

.card-banner :deep(.category-artwork) {
  position: absolute;
  inset: 0;
}

.card-state {
  position: absolute;
  top: 13px;
  right: 14px;
  display: inline-flex;
  min-height: 25px;
  align-items: center;
  padding: 3px 10px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 730;
  backdrop-filter: blur(5px);
}

.card-state.idle {
  background: rgba(248, 250, 248, 0.88);
  color: #637068;
}

.card-state.open {
  background: #dff1e7;
  color: #12613f;
}

.card-state.expired {
  background: #fbefd7;
  color: #956018;
}

.card-state.closed {
  background: #f8e4e1;
  color: #9f4034;
}

.card-category {
  position: absolute;
  bottom: 13px;
  left: 16px;
  display: inline-flex;
  min-height: 25px;
  align-items: center;
  padding: 3px 10px;
  border-radius: 999px;
  background: rgba(255, 253, 248, 0.86);
  color: #34433c;
  font-size: 11px;
  font-weight: 710;
}

.card-content {
  display: flex;
  flex: 1;
  flex-direction: column;
  padding: 18px 19px 17px;
}

.card-id {
  color: var(--muted);
  font-size: 11px;
  font-weight: 650;
}

.card-content h2 {
  display: -webkit-box;
  overflow: hidden;
  min-height: 47px;
  margin-top: 4px;
  color: var(--ink);
  font-size: 18px;
  font-weight: 730;
  line-height: 1.35;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.card-meta {
  display: grid;
  gap: 6px;
  margin-top: 11px;
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 600;
}

.card-meta span {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 7px;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.card-meta svg {
  flex: none;
  color: var(--muted);
}

.checkin-metrics {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  margin-top: 16px;
  border: 1px solid #e7ebe7;
  border-radius: 7px;
  background: #f8faf8;
}

.checkin-metrics > div {
  display: flex;
  min-width: 0;
  flex-direction: column;
  padding: 10px 11px;
  border-right: 1px solid #e7ebe7;
}

.checkin-metrics > div:last-child {
  border-right: 0;
}

.checkin-metrics span {
  display: flex;
  align-items: center;
  gap: 4px;
  color: var(--muted);
  font-size: 10px;
  font-weight: 650;
  white-space: nowrap;
}

.checkin-metrics strong {
  margin-top: 4px;
  color: var(--ink);
  font-size: 19px;
  font-weight: 760;
  line-height: 1.1;
}

.checkin-metrics em {
  margin-left: 2px;
  color: var(--muted);
  font-size: 10px;
  font-style: normal;
  font-weight: 620;
}

.card-footer {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-top: auto;
  padding-top: 16px;
}

.card-footer > span {
  color: var(--muted);
  font-size: 11px;
  font-weight: 620;
}

.card-footer .open-note {
  color: #146b4a;
}

.card-footer .ready-note {
  color: #986119;
}

.enter-button {
  display: inline-flex;
  min-height: 36px;
  flex: none;
  align-items: center;
  gap: 4px;
  padding: 0 3px;
  border: 0;
  background: transparent;
  color: var(--brand);
  cursor: pointer;
  font-size: 13px;
  font-weight: 720;
}

.enter-button:hover svg {
  transform: translate(2px, -2px);
}

.enter-button svg {
  transition: transform 0.16s ease;
}

.state-panel {
  display: grid;
  min-height: 340px;
  place-items: center;
  padding: 28px;
}

.pagination-wrap {
  display: flex;
  justify-content: center;
  margin-top: 27px;
}

@media (max-width: 940px) {
  .checkin-grid {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 680px) {
  .hub-heading {
    align-items: flex-start;
  }

  .hub-heading :deep(.el-button) {
    width: 100%;
  }

  .hub-toolbar {
    align-items: stretch;
    flex-wrap: wrap;
  }

  .hub-search {
    width: 100%;
  }

  .hub-toolbar-actions {
    flex: 1;
  }

  .hub-toolbar-actions :deep(.el-button:first-child) {
    flex: 1;
  }

  .hub-total {
    align-self: center;
    margin-left: 0;
  }

  .card-content {
    padding: 16px;
  }

  .card-footer {
    align-items: stretch;
    flex-direction: column;
  }

  .enter-button {
    width: 100%;
    justify-content: space-between;
    padding-inline: 12px;
    background: var(--brand-soft);
  }
}
</style>
