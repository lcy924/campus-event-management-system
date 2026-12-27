<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowLeft,
  Ban,
  Clock3,
  RefreshCw,
  Users,
} from 'lucide-vue-next'
import { getAdminActivityDetail } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import { getAdminRegistrations } from '../api/registrations'
import type {
  Activity,
  AdminRegistration,
  RegistrationStatus,
} from '../types'
import { formatDateTime } from '../utils/activity'
import { registrationStatusMeta } from '../utils/registration'

const route = useRoute()
const router = useRouter()
const pageSize = 10
const activity = ref<Activity | null>(null)
const records = ref<AdminRegistration[]>([])
const total = ref(0)
const page = ref(1)
const activeStatus = ref<RegistrationStatus>('REGISTERED')
const loading = ref(false)
const loadError = ref('')
let requestSequence = 0

const statusOptions: Array<{ value: RegistrationStatus; label: string }> = [
  { value: 'REGISTERED', label: '正式报名' },
  { value: 'WAITLISTED', label: '候补名单' },
  { value: 'CANCELLED', label: '已取消' },
]

function activityId(): string {
  return String(route.params.id || '')
}

async function loadData() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const [activityResult, registrationResult] = await Promise.all([
      getAdminActivityDetail(activityId()),
      getAdminRegistrations(activityId(), {
        page: page.value,
        size: pageSize,
        status: activeStatus.value,
      }),
    ])
    if (sequence !== requestSequence) return
    activity.value = activityResult
    records.value = registrationResult.records
    total.value = registrationResult.total
    if (registrationResult.pages > 0 && page.value > registrationResult.pages) {
      page.value = registrationResult.pages
      await loadData()
    }
  } catch (error) {
    if (sequence !== requestSequence) return
    records.value = []
    total.value = 0
    loadError.value = getApiErrorMessage(error, '报名名单加载失败')
  } finally {
    if (sequence === requestSequence) {
      loading.value = false
    }
  }
}

async function selectStatus(status: RegistrationStatus) {
  if (activeStatus.value === status) return
  activeStatus.value = status
  page.value = 1
  await loadData()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await loadData()
}

function goBack() {
  router.push('/admin/activities')
}

function initial(name: string): string {
  return name.trim().slice(0, 1) || '用'
}

function emptyText(): string {
  if (activeStatus.value === 'REGISTERED') return '暂无正式报名用户'
  if (activeStatus.value === 'WAITLISTED') return '候补队列为空'
  return '暂无已取消记录'
}

onMounted(loadData)
</script>

<template>
  <div class="page-wrap registration-admin-page">
    <button type="button" class="back-link" @click="goBack">
      <ArrowLeft :size="18" />
      返回活动管理
    </button>

    <header class="page-heading registration-heading">
      <div class="heading-copy">
        <p class="eyebrow">管理端 · 报名名单</p>
        <h1>{{ activity?.title || '活动报名名单' }}</h1>
        <p v-if="activity" class="subline">
          #{{ activity.id }} · 活动容量 {{ activity.capacity }} 人 ·
          当前查看 {{ statusOptions.find((item) => item.value === activeStatus)?.label }}
        </p>
      </div>
      <el-button :icon="RefreshCw" :loading="loading" @click="loadData">刷新名单</el-button>
    </header>

    <section class="list-toolbar surface-panel" aria-label="报名状态切换">
      <div class="list-tabs">
        <button
          v-for="option in statusOptions"
          :key="option.value"
          type="button"
          class="list-tab"
          :class="{ active: activeStatus === option.value }"
          @click="selectStatus(option.value)"
        >
          <Users v-if="option.value === 'REGISTERED'" :size="16" />
          <Clock3 v-else-if="option.value === 'WAITLISTED'" :size="16" />
          <Ban v-else :size="16" />
          {{ option.label }}
        </button>
      </div>
      <div class="list-total">
        <strong>{{ total }}</strong>
        <span>人</span>
      </div>
    </section>

    <section class="table-panel surface-panel">
      <div v-if="loadError && !loading" class="table-error">
        <el-empty :description="loadError" :image-size="88">
          <el-button type="primary" :icon="RefreshCw" @click="loadData">重新加载</el-button>
        </el-empty>
      </div>

      <el-table
        v-else
        v-loading="loading"
        :data="records"
        row-key="id"
        class="registration-table"
        table-layout="fixed"
        :empty-text="emptyText()"
      >
        <el-table-column label="学生" min-width="230">
          <template #default="{ row }: { row: AdminRegistration }">
            <div class="student-cell">
              <span class="student-avatar">{{ initial(row.realName) }}</span>
              <div class="student-copy">
                <strong>{{ row.realName }}</strong>
                <span>{{ row.username }} · ID {{ row.userId }}</span>
              </div>
            </div>
          </template>
        </el-table-column>

        <el-table-column label="状态" width="108">
          <template #default="{ row }: { row: AdminRegistration }">
            <span class="status-pill" :class="registrationStatusMeta[row.status].tone">
              {{ registrationStatusMeta[row.status].label }}
            </span>
          </template>
        </el-table-column>

        <el-table-column label="报名时间" min-width="148">
          <template #default="{ row }: { row: AdminRegistration }">
            <span class="time-cell">{{ formatDateTime(row.registeredAt) }}</span>
          </template>
        </el-table-column>

        <el-table-column label="候补时间" min-width="148">
          <template #default="{ row }: { row: AdminRegistration }">
            <span class="time-cell">{{ formatDateTime(row.queueAt) }}</span>
          </template>
        </el-table-column>

        <el-table-column label="取消时间" min-width="148">
          <template #default="{ row }: { row: AdminRegistration }">
            <span class="time-cell">{{ formatDateTime(row.cancelledAt) }}</span>
          </template>
        </el-table-column>

        <el-table-column label="记录编号" width="104">
          <template #default="{ row }: { row: AdminRegistration }">
            <span class="record-id">#{{ row.id }}</span>
          </template>
        </el-table-column>
      </el-table>

      <div v-if="total > pageSize && !loadError" class="table-pagination">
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
  </div>
</template>

<style scoped>
.registration-admin-page {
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

.back-link:focus-visible {
  border-radius: 4px;
  outline: 2px solid var(--brand);
  outline-offset: 3px;
}

.registration-heading {
  align-items: center;
}

.heading-copy {
  min-width: 0;
}

.heading-copy h1 {
  overflow-wrap: anywhere;
}

.list-toolbar {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 16px;
  padding: 10px 14px;
}

.list-tabs {
  display: flex;
  flex-wrap: wrap;
  gap: 5px;
}

.list-tab {
  display: inline-flex;
  min-height: 36px;
  align-items: center;
  gap: 7px;
  padding: 0 15px;
  border: 0;
  border-radius: 6px;
  background: transparent;
  color: var(--muted);
  cursor: pointer;
  font-size: 13px;
  font-weight: 670;
}

.list-tab:hover {
  background: #f1f4f1;
  color: var(--ink-soft);
}

.list-tab.active {
  background: #e4f0ea;
  color: var(--brand-deep);
}

.list-tab:focus-visible {
  outline: 2px solid var(--brand);
  outline-offset: 2px;
}

.list-total {
  display: flex;
  align-items: baseline;
  gap: 4px;
  padding-right: 4px;
  color: var(--muted);
  font-size: 13px;
  font-weight: 620;
}

.list-total strong {
  color: var(--ink);
  font-size: 20px;
  font-weight: 760;
}

.table-panel {
  overflow: hidden;
}

.registration-table {
  width: 100%;
  --el-table-border-color: #edf0ec;
  --el-table-header-bg-color: #f8f9f6;
  --el-table-row-hover-bg-color: #f7faf8;
  --el-table-header-text-color: #69756f;
  --el-table-text-color: #28362f;
}

.registration-table :deep(th.el-table__cell) {
  height: 46px;
  padding: 0;
  font-size: 12px;
  font-weight: 720;
}

.registration-table :deep(td.el-table__cell) {
  height: 70px;
  padding: 8px 0;
}

.registration-table :deep(.cell) {
  padding-inline: 14px;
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

.student-copy span {
  overflow: hidden;
  margin-top: 3px;
  color: var(--muted);
  font-size: 12px;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.time-cell,
.record-id {
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 600;
}

.record-id {
  color: var(--muted);
}

.table-pagination {
  display: flex;
  justify-content: center;
  padding: 18px 16px 20px;
  border-top: 1px solid var(--line);
}

.table-error {
  display: grid;
  min-height: 320px;
  place-items: center;
  padding: 24px;
}

@media (max-width: 700px) {
  .registration-heading :deep(.el-button) {
    width: 100%;
  }

  .list-toolbar {
    align-items: stretch;
    flex-direction: column;
  }

  .list-tabs {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
  }

  .list-tab {
    justify-content: center;
    padding-inline: 8px;
  }

  .list-total {
    justify-content: flex-end;
    padding-right: 2px;
  }
}
</style>
