<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  ArrowUpRight,
  Ban,
  CalendarCheck2,
  CalendarDays,
  Clock3,
  MapPin,
  RefreshCw,
} from 'lucide-vue-next'
import CategoryArtwork from '../components/CategoryArtwork.vue'
import { getApiErrorMessage } from '../api/http'
import {
  cancelActivityRegistration,
  getMyRegistrations,
} from '../api/registrations'
import type { MyRegistration, RegistrationStatus } from '../types'
import {
  formatDateTime,
  formatTimeRange,
  getCategoryTheme,
} from '../utils/activity'
import {
  registrationStatusMeta,
  registrationStatusOptions,
} from '../utils/registration'

const router = useRouter()
const pageSize = 8
const records = ref<MyRegistration[]>([])
const total = ref(0)
const page = ref(1)
const activeStatus = ref<RegistrationStatus | ''>('')
const loading = ref(false)
const loadError = ref('')
const actionId = ref<number | null>(null)
let requestSequence = 0

async function loadRecords() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const result = await getMyRegistrations({
      page: page.value,
      size: pageSize,
      status: activeStatus.value,
    })
    if (sequence !== requestSequence) return
    records.value = result.records
    total.value = result.total
    if (result.pages > 0 && page.value > result.pages) {
      page.value = result.pages
      await loadRecords()
    }
  } catch (error) {
    if (sequence !== requestSequence) return
    records.value = []
    total.value = 0
    loadError.value = getApiErrorMessage(error, '活动记录加载失败')
  } finally {
    if (sequence === requestSequence) {
      loading.value = false
    }
  }
}

async function selectStatus(value: RegistrationStatus | '') {
  if (activeStatus.value === value) return
  activeStatus.value = value
  page.value = 1
  await loadRecords()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await loadRecords()
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

function canOpenDetail(record: MyRegistration): boolean {
  return record.activity.status === 'PUBLISHED'
}

function canCancel(record: MyRegistration): boolean {
  if (record.activity.status !== 'PUBLISHED') return false
  if (record.status !== 'REGISTERED' && record.status !== 'WAITLISTED') return false
  return Date.now() < Date.parse(record.activity.startTime.replace(' ', 'T'))
}

function openDetail(record: MyRegistration) {
  router.push({ name: 'activity-detail', params: { id: record.activity.id } })
}

function statusTime(record: MyRegistration): { label: string; value: string } {
  if (record.status === 'REGISTERED') {
    return { label: '正式报名时间', value: formatDateTime(record.registeredAt) }
  }
  if (record.status === 'WAITLISTED') {
    return { label: '进入候补时间', value: formatDateTime(record.queueAt) }
  }
  if (record.status === 'CHECKED_IN') {
    return { label: '签到时间', value: formatDateTime(record.checkedInAt) }
  }
  return { label: '取消时间', value: formatDateTime(record.cancelledAt) }
}

async function cancelRegistration(record: MyRegistration) {
  const isFormal = record.status === 'REGISTERED'
  try {
    await ElMessageBox.confirm(
      isFormal
        ? `取消《${record.activity.title}》的正式报名后，系统将自动递补一位候补用户。`
        : `退出《${record.activity.title}》的候补后，如再次报名将重新排到队尾。`,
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

  actionId.value = record.id
  try {
    await cancelActivityRegistration(record.activity.id)
    ElMessage.success(isFormal ? '已取消报名' : '已退出候补队列')
    await loadRecords()
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '取消报名失败，请稍后重试'))
  } finally {
    actionId.value = null
  }
}

onMounted(loadRecords)
</script>

<template>
  <div class="page-wrap my-page">
    <header class="page-heading">
      <div>
        <p class="eyebrow">学生工作台</p>
        <h1>我的活动</h1>
        <p class="subline">查看正式报名、候补、已签到和已取消的活动记录。</p>
      </div>
      <div class="record-count">
        <CalendarCheck2 :size="20" />
        <span>
          当前筛选
          <strong>{{ total }}</strong>
          条
        </span>
      </div>
    </header>

    <section class="status-toolbar surface-panel" aria-label="报名状态筛选">
      <div class="status-tabs">
        <button
          v-for="option in registrationStatusOptions"
          :key="option.value"
          type="button"
          class="status-tab"
          :class="{ active: activeStatus === option.value }"
          @click="selectStatus(option.value)"
        >
          {{ option.label }}
        </button>
      </div>
      <el-tooltip content="刷新记录" placement="top">
        <el-button
          circle
          text
          :icon="RefreshCw"
          :loading="loading"
          aria-label="刷新我的活动"
          @click="loadRecords"
        />
      </el-tooltip>
    </section>

    <div v-loading="loading" class="records-body">
      <div v-if="loadError && !loading" class="state-panel surface-panel">
        <el-empty :description="loadError" :image-size="92">
          <el-button type="primary" :icon="RefreshCw" @click="loadRecords">重新加载</el-button>
        </el-empty>
      </div>

      <div v-else-if="records.length" class="record-grid">
        <article
          v-for="record in records"
          :key="record.id"
          class="record-card surface-panel"
        >
          <div class="record-head">
            <span
              class="record-art"
              :style="{
                backgroundColor: getCategoryTheme(record.activity.category).background,
                color: getCategoryTheme(record.activity.category).foreground,
              }"
            >
              <CategoryArtwork :category="record.activity.category" variant="mini" />
            </span>
            <div class="record-title">
              <span>{{ record.activity.category }} · #{{ record.activity.id }}</span>
              <h2>{{ record.activity.title }}</h2>
            </div>
            <span
              class="status-pill"
              :class="registrationStatusMeta[record.status].tone"
            >
              {{ registrationStatusMeta[record.status].label }}
            </span>
          </div>

          <div class="record-info">
            <span>
              <CalendarDays :size="16" />
              {{ formatTimeRange(record.activity.startTime, record.activity.endTime) }}
            </span>
            <span>
              <MapPin :size="16" />
              {{ record.activity.location }}
            </span>
          </div>

          <div class="record-foot">
            <div class="record-time">
              <Clock3 :size="16" />
              <span>{{ statusTime(record).label }}</span>
              <strong>{{ statusTime(record).value }}</strong>
            </div>
            <div class="record-actions">
              <el-button
                v-if="record.status === 'CANCELLED' && canOpenDetail(record)"
                type="primary"
                plain
                @click="openDetail(record)"
              >
                重新报名
              </el-button>
              <el-button
                v-else-if="canOpenDetail(record)"
                plain
                @click="openDetail(record)"
              >
                查看活动
                <ArrowUpRight :size="16" />
              </el-button>
              <el-button
                v-if="canCancel(record)"
                type="danger"
                plain
                :loading="actionId === record.id"
                :disabled="actionId !== null && actionId !== record.id"
                @click="cancelRegistration(record)"
              >
                <Ban v-if="record.status === 'REGISTERED'" :size="15" />
                {{ record.status === 'REGISTERED' ? '取消报名' : '退出候补' }}
              </el-button>
            </div>
          </div>
        </article>
      </div>

      <div v-else-if="!loading" class="state-panel surface-panel">
        <el-empty
          :description="activeStatus ? '当前状态下没有活动记录' : '还没有报名任何活动'"
          :image-size="92"
        >
          <el-button v-if="activeStatus" @click="selectStatus('')">查看全部记录</el-button>
          <el-button v-else type="primary" @click="router.push('/activities')">
            浏览活动大厅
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
.my-page {
  animation: rise-in 0.4s ease both;
}

.record-count {
  display: flex;
  flex: none;
  align-items: center;
  gap: 9px;
  padding: 10px 14px;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: var(--surface);
  color: var(--muted);
  font-size: 13px;
  font-weight: 620;
}

.record-count svg {
  color: var(--brand);
}

.record-count strong {
  margin-inline: 4px;
  color: var(--ink);
  font-size: 17px;
  font-weight: 760;
}

.status-toolbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 18px;
  padding: 10px 12px 10px 14px;
}

.status-tabs {
  display: flex;
  flex-wrap: wrap;
  gap: 4px;
}

.status-tab {
  min-height: 34px;
  padding: 0 14px;
  border: 0;
  border-radius: 6px;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  font-size: 13px;
  font-weight: 660;
}

.status-tab:hover {
  background: #f1f4f1;
  color: var(--ink-soft);
}

.status-tab.active {
  background: #e4f0ea;
  color: var(--brand-deep);
}

.status-tab:focus-visible {
  outline: 2px solid var(--brand);
  outline-offset: 2px;
}

.records-body {
  min-height: 320px;
}

.record-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 18px;
}

.record-card {
  display: flex;
  min-width: 0;
  flex-direction: column;
  padding: 20px;
}

.record-head {
  display: flex;
  min-width: 0;
  align-items: flex-start;
  gap: 12px;
}

.record-art {
  display: grid;
  width: 44px;
  height: 44px;
  flex: none;
  place-items: center;
  border-radius: 7px;
}

.record-art :deep(.category-artwork) {
  width: 100%;
  height: 100%;
}

.record-title {
  min-width: 0;
  flex: 1;
}

.record-title span {
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.record-title h2 {
  display: -webkit-box;
  overflow: hidden;
  margin-top: 4px;
  color: var(--ink);
  font-size: 17px;
  font-weight: 720;
  line-height: 1.4;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.record-head .status-pill {
  flex: none;
}

.record-info {
  display: grid;
  gap: 8px;
  margin-top: 18px;
  padding-top: 16px;
  border-top: 1px solid #edf0ec;
}

.record-info span {
  display: flex;
  min-width: 0;
  align-items: flex-start;
  gap: 8px;
  color: var(--ink-soft);
  font-size: 13px;
  line-height: 1.45;
}

.record-info svg {
  flex: none;
  margin-top: 1px;
  color: var(--muted);
}

.record-foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
  margin-top: auto;
  padding-top: 18px;
}

.record-time {
  display: grid;
  min-width: 0;
  grid-template-columns: auto 1fr;
  align-items: center;
  column-gap: 6px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 620;
}

.record-time svg {
  grid-row: 1 / 3;
  color: var(--brand);
}

.record-time strong {
  margin-top: 2px;
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 680;
}

.record-actions {
  display: flex;
  flex: none;
  flex-wrap: wrap;
  justify-content: flex-end;
  gap: 7px;
}

.record-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.state-panel {
  display: grid;
  min-height: 320px;
  place-items: center;
  padding: 28px;
}

.pagination-wrap {
  margin-top: 26px;
}

@media (max-width: 980px) {
  .record-grid {
    grid-template-columns: 1fr;
  }
}

@media (max-width: 620px) {
  .record-count {
    width: 100%;
  }

  .record-card {
    padding: 17px;
  }

  .record-head {
    flex-wrap: wrap;
  }

  .record-title {
    flex-basis: calc(100% - 58px);
  }

  .record-head .status-pill {
    margin-left: 56px;
  }

  .record-foot {
    align-items: stretch;
    flex-direction: column;
  }

  .record-actions,
  .record-actions :deep(.el-button) {
    width: 100%;
  }
}
</style>
