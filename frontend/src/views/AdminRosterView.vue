<script setup lang="ts">
import { computed, onMounted, reactive, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowUpRight,
  CalendarDays,
  Clock3,
  MapPin,
  QrCode,
  RefreshCw,
  UserRoundCheck,
  UsersRound,
} from 'lucide-vue-next'
import CategoryArtwork from '../components/CategoryArtwork.vue'
import { getAdminActivities, getAdminActivityDetail } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import { getAdminRegistrations } from '../api/registrations'
import type {
  Activity,
  AdminRegistration,
  RegistrationStatus,
} from '../types'
import {
  formatDateTime,
  formatTimeRange,
  getCategoryTheme,
} from '../utils/activity'
import { registrationStatusMeta } from '../utils/registration'

const props = defineProps<{
  mode: 'registration' | 'waitlist'
}>()

const route = useRoute()
const router = useRouter()
const pageSize = 10

const activities = ref<Activity[]>([])
const activitiesLoading = ref(false)
const activitiesError = ref('')
const selectedId = ref<number | null>(null)
const activity = ref<Activity | null>(null)
const records = ref<AdminRegistration[]>([])
const total = ref(0)
const page = ref(1)
const activeStatus = ref<RegistrationStatus>(props.mode === 'waitlist' ? 'WAITLISTED' : 'REGISTERED')
const loading = ref(false)
const loadError = ref('')
const counts = reactive<Record<RegistrationStatus, number>>({
  REGISTERED: 0,
  CHECKED_IN: 0,
  WAITLISTED: 0,
  CANCELLED: 0,
})
let optionSequence = 0
let rosterSequence = 0

const isWaitlist = computed(() => props.mode === 'waitlist')
const pageTitle = computed(() => (isWaitlist.value ? '候补名单' : '报名名单'))
const categoryTheme = computed(() => getCategoryTheme(activity.value?.category || ''))
const registrationTabs: Array<{ value: RegistrationStatus; label: string }> = [
  { value: 'REGISTERED', label: '正式报名' },
  { value: 'CHECKED_IN', label: '已签到' },
  { value: 'CANCELLED', label: '已取消' },
]
const timeLabel = computed(() => {
  if (activeStatus.value === 'CHECKED_IN') return '签到时间'
  if (activeStatus.value === 'WAITLISTED') return '进入候补时间'
  if (activeStatus.value === 'CANCELLED') return '取消时间'
  return '报名时间'
})
const overviewCards = computed(() => [
  {
    label: '正式报名',
    value: counts.REGISTERED,
    icon: UsersRound,
    tone: 'green',
  },
  {
    label: '已签到',
    value: counts.CHECKED_IN,
    icon: UserRoundCheck,
    tone: 'teal',
  },
  {
    label: '候补中',
    value: counts.WAITLISTED,
    icon: Clock3,
    tone: 'amber',
  },
  {
    label: '已取消',
    value: counts.CANCELLED,
    icon: CalendarDays,
    tone: 'muted',
  },
])

function initial(name: string): string {
  return name.trim().slice(0, 1) || '用'
}

function statusTime(record: AdminRegistration): string {
  if (record.status === 'CHECKED_IN') return formatDateTime(record.checkedInAt)
  if (record.status === 'WAITLISTED') return formatDateTime(record.queueAt)
  if (record.status === 'CANCELLED') return formatDateTime(record.cancelledAt)
  return formatDateTime(record.registeredAt)
}

function emptyDescription(): string {
  if (isWaitlist.value) return '当前活动没有候补学生'
  if (activeStatus.value === 'CHECKED_IN') return '当前活动还没有学生签到'
  if (activeStatus.value === 'CANCELLED') return '当前活动没有已取消的报名记录'
  return '当前活动还没有正式报名学生'
}

async function loadActivityOptions(keyword = '') {
  const sequence = ++optionSequence
  activitiesLoading.value = true
  activitiesError.value = ''
  try {
    const result = await getAdminActivities({
      page: 1,
      size: 30,
      keyword: keyword.trim() || undefined,
      status: 'PUBLISHED',
    })
    if (sequence !== optionSequence) return
    const records = [...result.records]
    if (activity.value && !records.some((item) => item.id === activity.value?.id)) {
      records.unshift(activity.value)
    }
    activities.value = records
  } catch (error) {
    if (sequence !== optionSequence) return
    activitiesError.value = getApiErrorMessage(error, '活动选项加载失败')
  } finally {
    if (sequence === optionSequence) activitiesLoading.value = false
  }
}

async function searchActivities(keyword: string) {
  await loadActivityOptions(keyword)
}

async function loadRoster() {
  const id = selectedId.value
  if (!id) {
    records.value = []
    total.value = 0
    activity.value = null
    return
  }

  const sequence = ++rosterSequence
  loading.value = true
  loadError.value = ''
  try {
    const statuses: RegistrationStatus[] = [
      'REGISTERED',
      'CHECKED_IN',
      'WAITLISTED',
      'CANCELLED',
    ]
    const active = activeStatus.value
    const [detailResult, ...registrationResults] = await Promise.all([
      getAdminActivityDetail(id),
      ...statuses.map((status) =>
        getAdminRegistrations(id, {
          page: status === active ? page.value : 1,
          size: status === active ? pageSize : 1,
          status,
        }),
      ),
    ])
    if (sequence !== rosterSequence) return

    activity.value = detailResult
    statuses.forEach((status, index) => {
      counts[status] = registrationResults[index].total
    })
    const activeIndex = statuses.indexOf(active)
    const activeResult = registrationResults[activeIndex]
    records.value = activeResult.records
    total.value = activeResult.total

    if (activeResult.pages > 0 && page.value > activeResult.pages) {
      page.value = activeResult.pages
      await loadRoster()
    }
  } catch (error) {
    if (sequence !== rosterSequence) return
    records.value = []
    total.value = 0
    loadError.value = getApiErrorMessage(error, `${pageTitle.value}加载失败`)
  } finally {
    if (sequence === rosterSequence) loading.value = false
  }
}

async function chooseActivity(id: number) {
  if (selectedId.value === id) return
  selectedId.value = id
  page.value = 1
  await router.replace({
    query: { ...route.query, activityId: String(id) },
  })
  await loadRoster()
}

async function selectStatus(status: RegistrationStatus) {
  if (activeStatus.value === status) return
  activeStatus.value = status
  page.value = 1
  await loadRoster()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await loadRoster()
}

function viewActivity() {
  if (!activity.value) return
  router.push({ name: 'activity-detail', params: { id: activity.value.id } })
}

function goCheckin() {
  if (!activity.value) return
  router.push({
    name: 'admin-activity-checkin',
    params: { id: activity.value.id },
  })
}

async function initialize() {
  await loadActivityOptions()
  const queryId = Number(route.query.activityId)
  const initialId =
    Number.isFinite(queryId) && queryId > 0
      ? queryId
      : activities.value[0]?.id
  selectedId.value = initialId || null
  if (selectedId.value) {
    await loadRoster()
  }
}

watch(
  () => props.mode,
  async () => {
    activeStatus.value = isWaitlist.value ? 'WAITLISTED' : 'REGISTERED'
    page.value = 1
    await loadRoster()
  },
)

onMounted(initialize)
</script>

<template>
  <div class="page-wrap roster-page">
    <header class="page-heading roster-heading">
      <div>
        <p class="eyebrow">管理端 · {{ pageTitle }}</p>
        <h1>{{ pageTitle }}</h1>
        <p class="subline">
          {{
            isWaitlist
              ? '按候补时间查看每个活动的候补队列，正式名额释放后自动递补。'
              : '按活动查看正式报名、已签到和已取消学生记录。'
          }}
        </p>
      </div>
      <el-button :icon="RefreshCw" :loading="loading || activitiesLoading" @click="loadRoster">
        刷新名单
      </el-button>
    </header>

    <section class="picker-panel surface-panel" aria-label="选择活动">
      <div class="picker-copy">
        <span>当前活动</span>
        <small>仅列出已发布活动</small>
      </div>
      <el-select
        v-model="selectedId"
        class="activity-select"
        filterable
        remote
        remote-show-suffix
        :remote-method="searchActivities"
        placeholder="选择活动"
        :loading="activitiesLoading"
        :empty-values="[null, undefined]"
        @change="chooseActivity"
      >
        <el-option
          v-for="item in activities"
          :key="item.id"
          :label="item.title"
          :value="item.id"
        >
          <div class="select-option">
            <span>{{ item.title }}</span>
            <small>{{ item.category }} · {{ formatDateTime(item.startTime) }}</small>
          </div>
        </el-option>
      </el-select>
    </section>

    <div v-if="activitiesError && !activitiesLoading" class="state-panel surface-panel">
      <el-empty :description="activitiesError" :image-size="88">
        <el-button type="primary" :icon="RefreshCw" @click="initialize">重新加载</el-button>
      </el-empty>
    </div>

    <div v-else-if="!activitiesLoading && !selectedId" class="state-panel surface-panel">
      <el-empty description="暂无可管理名单的已发布活动" :image-size="92">
        <el-button type="primary" @click="router.push('/admin/activities')">前往活动管理</el-button>
      </el-empty>
    </div>

    <template v-else-if="selectedId">
      <section v-if="activity" class="activity-context surface-panel">
        <span
          class="context-art"
          :style="{
            backgroundColor: categoryTheme.background,
            color: categoryTheme.foreground,
          }"
        >
          <CategoryArtwork :category="activity.category" variant="mini" />
        </span>
        <div class="context-copy">
          <div class="context-kicker">
            <span>{{ activity.category }}</span>
            <i>#{{ activity.id }}</i>
          </div>
          <h2>{{ activity.title }}</h2>
          <div class="context-meta">
            <span>
              <CalendarDays :size="15" />
              {{ formatTimeRange(activity.startTime, activity.endTime) }}
            </span>
            <span>
              <MapPin :size="15" />
              {{ activity.location }}
            </span>
            <span>容量 {{ activity.capacity }} 人</span>
          </div>
        </div>
        <div class="context-actions">
          <el-button plain @click="viewActivity">
            活动详情
            <ArrowUpRight :size="15" />
          </el-button>
          <el-button type="primary" plain :icon="QrCode" @click="goCheckin">签到管理</el-button>
        </div>
      </section>

      <section v-if="activity" class="roster-overview" aria-label="名单统计">
        <article
          v-for="item in overviewCards"
          :key="item.label"
          class="overview-tile surface-panel"
          :class="`tone-${item.tone}`"
        >
          <span class="overview-icon">
            <component :is="item.icon" :size="18" />
          </span>
          <div>
            <span>{{ item.label }}</span>
            <strong>{{ item.value }}<em>人</em></strong>
          </div>
        </article>
      </section>

      <section class="roster-panel surface-panel">
        <div class="roster-toolbar">
          <div v-if="!isWaitlist" class="status-tabs" aria-label="报名状态">
            <button
              v-for="tab in registrationTabs"
              :key="tab.value"
              type="button"
              class="status-tab"
              :class="{ active: activeStatus === tab.value }"
              @click="selectStatus(tab.value)"
            >
              {{ tab.label }}
              <span>{{ counts[tab.value] }}</span>
            </button>
          </div>
          <div v-else class="waitlist-heading">
            <span class="waitlist-icon"><Clock3 :size="17" /></span>
            <div>
              <strong>候补队列</strong>
              <small>按进入候补时间先后排序</small>
            </div>
          </div>
          <div class="roster-total">
            <strong>{{ total }}</strong>
            <span>条记录</span>
          </div>
        </div>

        <div v-if="loadError && !loading" class="state-panel roster-state">
          <el-empty :description="loadError" :image-size="88">
            <el-button type="primary" :icon="RefreshCw" @click="loadRoster">重新加载</el-button>
          </el-empty>
        </div>

        <div v-else v-loading="loading" class="roster-body">
          <template v-if="records.length">
            <div class="roster-head" :class="{ waitlist: isWaitlist }" aria-hidden="true">
              <span v-if="isWaitlist">候补顺位</span>
              <span>学生</span>
              <span>状态</span>
              <span>{{ timeLabel }}</span>
              <span v-if="!isWaitlist">记录编号</span>
            </div>

            <div
              v-for="(record, index) in records"
              :key="record.id"
              class="roster-row"
              :class="{ waitlist: isWaitlist }"
            >
              <span v-if="isWaitlist" class="queue-rank">
                <small>NO.</small>
                <strong>{{ (page - 1) * pageSize + index + 1 }}</strong>
              </span>

              <div class="student-cell">
                <span class="student-avatar">{{ initial(record.realName) }}</span>
                <span class="student-copy">
                  <strong>{{ record.realName }}</strong>
                  <small>{{ record.username }} · ID {{ record.userId }}</small>
                </span>
              </div>

              <span class="roster-status">
                <span class="status-pill" :class="registrationStatusMeta[record.status].tone">
                  {{ registrationStatusMeta[record.status].label }}
                </span>
              </span>

              <span class="roster-time">
                <small>{{ timeLabel }}</small>
                <strong>{{ statusTime(record) }}</strong>
              </span>

              <span v-if="!isWaitlist" class="record-number">#{{ record.id }}</span>
            </div>
          </template>

          <div v-else-if="!loading" class="state-panel roster-state">
            <el-empty :description="emptyDescription()" :image-size="88">
              <el-button
                v-if="!isWaitlist && activeStatus !== 'REGISTERED'"
                @click="selectStatus('REGISTERED')"
              >
                查看正式报名
              </el-button>
            </el-empty>
          </div>
        </div>

        <div v-if="total > pageSize && !loadError" class="roster-pagination">
          <el-pagination
            background
            layout="prev, pager, next"
            :total="total"
            :page-size="pageSize"
            :current-page="page"
            @current-change="changePage"
          />
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.roster-page {
  animation: rise-in 0.4s ease both;
}

.roster-heading {
  align-items: center;
}

.picker-panel {
  display: flex;
  align-items: center;
  gap: 18px;
  margin-bottom: 16px;
  padding: 14px 16px;
}

.picker-copy {
  display: flex;
  flex: none;
  flex-direction: column;
  padding-right: 18px;
  border-right: 1px solid var(--line);
}

.picker-copy span {
  color: var(--ink);
  font-size: 13px;
  font-weight: 720;
}

.picker-copy small {
  margin-top: 3px;
  color: var(--muted);
  font-size: 11px;
}

.activity-select {
  width: min(520px, 100%);
}

.select-option {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.select-option span {
  overflow: hidden;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.select-option small {
  margin-top: 2px;
  color: var(--muted);
  font-size: 11px;
}

.state-panel {
  display: grid;
  min-height: 360px;
  place-items: center;
  padding: 28px;
}

.activity-context {
  display: flex;
  align-items: center;
  gap: 15px;
  padding: 19px 20px;
}

.context-art {
  display: grid;
  width: 52px;
  height: 52px;
  flex: none;
  place-items: center;
  border-radius: 8px;
}

.context-art :deep(.category-artwork) {
  width: 100%;
  height: 100%;
}

.context-copy {
  min-width: 0;
  flex: 1;
}

.context-kicker {
  display: flex;
  align-items: center;
  gap: 8px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 650;
}

.context-kicker i {
  color: var(--subtle);
  font-style: normal;
}

.context-copy h2 {
  overflow: hidden;
  margin-top: 3px;
  color: var(--ink);
  font-size: 19px;
  font-weight: 740;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.context-meta {
  display: flex;
  flex-wrap: wrap;
  gap: 7px 17px;
  margin-top: 8px;
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 600;
}

.context-meta span {
  display: inline-flex;
  align-items: center;
  gap: 5px;
}

.context-meta svg {
  color: var(--muted);
}

.context-actions {
  display: flex;
  flex: none;
  gap: 8px;
}

.context-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.roster-overview {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 13px;
  margin-top: 14px;
}

.overview-tile {
  display: flex;
  align-items: center;
  gap: 11px;
  padding: 15px 16px;
}

.overview-icon {
  display: grid;
  width: 38px;
  height: 38px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: var(--tone-soft);
  color: var(--tone);
}

.overview-tile > div {
  display: flex;
  flex-direction: column;
}

.overview-tile span:not(.overview-icon) {
  color: var(--muted);
  font-size: 11px;
  font-weight: 650;
}

.overview-tile strong {
  margin-top: 2px;
  color: var(--ink);
  font-size: 21px;
  font-weight: 760;
  line-height: 1.15;
}

.overview-tile em {
  margin-left: 3px;
  color: var(--muted);
  font-size: 11px;
  font-style: normal;
  font-weight: 600;
}

.tone-green {
  --tone: #146b4a;
  --tone-soft: #e3f0e9;
}

.tone-teal {
  --tone: #1d766f;
  --tone-soft: #dff0ed;
}

.tone-amber {
  --tone: #a16a1b;
  --tone-soft: #f8ecd6;
}

.tone-muted {
  --tone: #68756e;
  --tone-soft: #edf0ed;
}

.roster-panel {
  overflow: hidden;
  margin-top: 14px;
}

.roster-toolbar {
  display: flex;
  min-height: 60px;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  padding: 10px 18px;
  border-bottom: 1px solid var(--line);
}

.status-tabs {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}

.status-tab {
  display: inline-flex;
  min-height: 36px;
  align-items: center;
  gap: 7px;
  padding: 0 12px;
  border: 0;
  border-radius: 6px;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  font-size: 13px;
  font-weight: 670;
}

.status-tab span {
  display: inline-grid;
  min-width: 23px;
  height: 21px;
  place-items: center;
  padding-inline: 5px;
  border-radius: 999px;
  background: #edf0ed;
  color: #6a766f;
  font-size: 11px;
  font-weight: 720;
}

.status-tab:hover {
  background: #f2f5f2;
  color: var(--ink-soft);
}

.status-tab.active {
  background: #e4f0ea;
  color: var(--brand-deep);
}

.status-tab.active span {
  background: #cfe3d9;
  color: var(--brand-deep);
}

.waitlist-heading {
  display: flex;
  align-items: center;
  gap: 10px;
}

.waitlist-icon {
  display: grid;
  width: 36px;
  height: 36px;
  place-items: center;
  border-radius: 7px;
  background: #f8ecd6;
  color: #986119;
}

.waitlist-heading > div {
  display: flex;
  flex-direction: column;
}

.waitlist-heading strong {
  color: var(--ink);
  font-size: 14px;
  font-weight: 720;
}

.waitlist-heading small {
  margin-top: 2px;
  color: var(--muted);
  font-size: 11px;
}

.roster-total {
  display: flex;
  flex: none;
  align-items: baseline;
  gap: 4px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.roster-total strong {
  color: var(--ink);
  font-size: 20px;
  font-weight: 760;
}

.roster-body {
  min-height: 230px;
}

.roster-head,
.roster-row {
  display: grid;
  align-items: center;
  grid-template-columns: minmax(190px, 1.35fr) 110px minmax(155px, 0.9fr) 86px;
  gap: 14px;
  padding-inline: 20px;
}

.roster-head.waitlist,
.roster-row.waitlist {
  grid-template-columns: 70px minmax(190px, 1.35fr) 110px minmax(170px, 0.9fr);
}

.roster-head {
  min-height: 43px;
  border-bottom: 1px solid var(--line);
  background: #f8f9f6;
  color: #6c7872;
  font-size: 11px;
  font-weight: 720;
}

.roster-row {
  min-height: 68px;
  border-bottom: 1px solid #edf0ec;
  transition: background-color 0.14s ease;
}

.roster-row:last-child {
  border-bottom: 0;
}

.roster-row:hover {
  background: #f9fbf9;
}

.queue-rank {
  display: flex;
  align-items: baseline;
  gap: 3px;
  color: #a06717;
}

.queue-rank small {
  color: #a6afa9;
  font-size: 9px;
  font-weight: 720;
}

.queue-rank strong {
  font-size: 19px;
  font-weight: 770;
  line-height: 1;
}

.student-cell {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 10px;
}

.student-avatar {
  display: grid;
  width: 36px;
  height: 36px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: #e1eee7;
  color: var(--brand-deep);
  font-size: 14px;
  font-weight: 760;
}

.student-copy {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.student-copy strong {
  overflow: hidden;
  color: var(--ink);
  font-size: 14px;
  font-weight: 690;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.student-copy small {
  overflow: hidden;
  margin-top: 3px;
  color: var(--muted);
  font-size: 11px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.roster-status {
  display: flex;
  justify-content: flex-start;
}

.roster-time {
  display: flex;
  align-items: flex-start;
  flex-direction: column;
}

.roster-time small {
  display: none;
  color: var(--muted);
  font-size: 10px;
  font-weight: 620;
}

.roster-time strong {
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 630;
}

.record-number {
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.roster-state {
  min-height: 280px;
}

.roster-pagination {
  display: flex;
  justify-content: center;
  padding: 17px 16px 20px;
  border-top: 1px solid var(--line);
}

@media (max-width: 1080px) {
  .roster-overview {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .activity-context {
    align-items: flex-start;
    flex-wrap: wrap;
  }

  .context-copy {
    flex-basis: calc(100% - 70px);
  }

  .context-actions {
    width: 100%;
    padding-left: 67px;
  }
}

@media (max-width: 760px) {
  .roster-heading {
    align-items: flex-start;
  }

  .roster-heading :deep(.el-button) {
    width: 100%;
  }

  .picker-panel {
    align-items: stretch;
    flex-direction: column;
    gap: 10px;
  }

  .picker-copy {
    padding-right: 0;
    padding-bottom: 9px;
    border-right: 0;
    border-bottom: 1px solid var(--line);
  }

  .activity-select {
    width: 100%;
  }

  .roster-toolbar {
    align-items: flex-start;
    flex-direction: column;
  }

  .status-tabs {
    display: grid;
    width: 100%;
    grid-template-columns: repeat(3, 1fr);
  }

  .status-tab {
    justify-content: center;
    padding-inline: 6px;
  }

  .roster-total {
    align-self: flex-end;
  }

  .roster-head {
    display: none;
  }

  .roster-body {
    display: grid;
    gap: 0;
    padding: 4px 14px 8px;
  }

  .roster-row,
  .roster-row.waitlist {
    display: grid;
    min-height: 0;
    align-items: start;
    grid-template-columns: auto minmax(0, 1fr) auto;
    gap: 10px 11px;
    padding: 15px 2px;
  }

  .queue-rank {
    grid-row: 1;
    grid-column: 1;
    align-self: center;
    padding: 5px 7px;
    border-radius: 6px;
    background: #f8ecd6;
  }

  .student-cell {
    grid-row: 1;
    grid-column: 2;
  }

  .roster-row.waitlist .student-cell {
    grid-column: 2;
  }

  .roster-status {
    grid-row: 1;
    grid-column: 3;
    align-self: center;
  }

  .roster-time {
    grid-row: 2;
    grid-column: 1 / -1;
    padding-top: 9px;
    border-top: 1px dashed #e4e8e4;
    flex-direction: row;
    align-items: baseline;
    justify-content: space-between;
    gap: 12px;
  }

  .roster-time small {
    display: block;
  }

  .record-number {
    display: none;
  }
}

@media (max-width: 540px) {
  .roster-overview {
    gap: 9px;
  }

  .overview-tile {
    padding: 12px;
  }

  .activity-context {
    padding: 16px;
  }

  .context-copy h2 {
    white-space: normal;
  }

  .context-actions {
    padding-left: 0;
  }

  .context-actions :deep(.el-button) {
    flex: 1;
  }

  .roster-toolbar {
    padding: 12px;
  }

  .student-avatar {
    width: 32px;
    height: 32px;
  }
}
</style>
