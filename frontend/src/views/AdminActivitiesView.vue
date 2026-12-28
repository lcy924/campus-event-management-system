<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage, ElMessageBox } from 'element-plus'
import {
  Ban,
  Eye,
  Pencil,
  Plus,
  QrCode,
  RefreshCw,
  RotateCcw,
  Search,
  Send,
  UsersRound,
} from 'lucide-vue-next'
import ActivityFormDrawer from '../components/ActivityFormDrawer.vue'
import { cancelActivity, getAdminActivities, publishActivity } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import type { Activity, ActivityStatus } from '../types'
import {
  formatDateTime,
  formatUpdatedAt,
  getCategoryTheme,
  statusMeta,
} from '../utils/activity'

const route = useRoute()
const router = useRouter()

const pageSize = 8
const activities = ref<Activity[]>([])
const total = ref(0)
const page = ref(1)
const keywordInput = ref('')
const activeKeyword = ref('')
const statusInput = ref<ActivityStatus | ''>('')
const activeStatus = ref<ActivityStatus | ''>('')
const loading = ref(false)
const loadError = ref('')
const drawerOpen = ref(false)
const editingActivity = ref<Activity | null>(null)
const actionLoadingId = ref<number | null>(null)
const actionType = ref<'publish' | 'cancel' | null>(null)
let requestSequence = 0

const statusOptions: Array<{ value: ActivityStatus; label: string }> = [
  { value: 'DRAFT', label: '草稿' },
  { value: 'PUBLISHED', label: '已发布' },
  { value: 'CANCELLED', label: '已取消' },
]

function readQueryValue(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

function parseStatus(value: string): ActivityStatus | '' {
  return value === 'DRAFT' || value === 'PUBLISHED' || value === 'CANCELLED' ? value : ''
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
      status: activeStatus.value || undefined,
    })
    if (sequence !== requestSequence) return
    activities.value = result.records
    total.value = result.total
    if (result.pages > 0 && page.value > result.pages) {
      page.value = result.pages
      await syncRouteAndLoad()
    }
  } catch (error) {
    if (sequence !== requestSequence) return
    activities.value = []
    total.value = 0
    loadError.value = getApiErrorMessage(error, '活动列表加载失败')
  } finally {
    if (sequence === requestSequence) {
      loading.value = false
    }
  }
}

async function syncRouteAndLoad() {
  keywordInput.value = activeKeyword.value
  statusInput.value = activeStatus.value
  const query: Record<string, string> = {}
  if (activeKeyword.value) query.keyword = activeKeyword.value
  if (activeStatus.value) query.status = activeStatus.value
  if (page.value > 1) query.page = String(page.value)
  await router.replace({ query })
  await loadActivities()
}

async function applyFilters() {
  activeKeyword.value = keywordInput.value.trim()
  activeStatus.value = statusInput.value
  page.value = 1
  await syncRouteAndLoad()
}

async function resetFilters() {
  keywordInput.value = ''
  activeKeyword.value = ''
  statusInput.value = ''
  activeStatus.value = ''
  page.value = 1
  await syncRouteAndLoad()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await syncRouteAndLoad()
}

function openCreate() {
  editingActivity.value = null
  drawerOpen.value = true
}

function openEdit(activity: Activity) {
  editingActivity.value = activity
  drawerOpen.value = true
}

async function handleSaved() {
  const wasEdit = Boolean(editingActivity.value)
  if (!wasEdit) {
    keywordInput.value = ''
    activeKeyword.value = ''
    statusInput.value = 'DRAFT'
    activeStatus.value = 'DRAFT'
    page.value = 1
  }
  await syncRouteAndLoad()
}

function viewDetail(activity: Activity) {
  router.push({ name: 'activity-detail', params: { id: activity.id } })
}

function viewRegistrations(activity: Activity) {
  router.push({
    name: 'admin-activity-registrations',
    params: { id: activity.id },
  })
}

function viewCheckin(activity: Activity) {
  router.push({
    name: 'admin-activity-checkin',
    params: { id: activity.id },
  })
}

async function confirmPublish(activity: Activity) {
  try {
    await ElMessageBox.confirm(
      `发布《${activity.title}》后，活动将立即出现在学生活动大厅，且不能再编辑。`,
      '确认发布活动',
      {
        type: 'warning',
        confirmButtonText: '确认发布',
        cancelButtonText: '暂不发布',
        distinguishCancelAndClose: true,
      },
    )
  } catch {
    return
  }

  actionLoadingId.value = activity.id
  actionType.value = 'publish'
  try {
    await publishActivity(activity.id)
    ElMessage.success(`《${activity.title}》已发布`)
    await loadActivities()
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '发布活动失败'))
  } finally {
    actionLoadingId.value = null
    actionType.value = null
  }
}

async function confirmCancel(activity: Activity) {
  const extra = activity.status === 'PUBLISHED' ? '取消后，学生将无法在活动大厅查看该活动。' : ''
  try {
    await ElMessageBox.confirm(`确定取消《${activity.title}》吗？${extra}`, '确认取消活动', {
      type: 'warning',
      confirmButtonText: '确认取消',
      cancelButtonText: '暂不取消',
      distinguishCancelAndClose: true,
    })
  } catch {
    return
  }

  actionLoadingId.value = activity.id
  actionType.value = 'cancel'
  try {
    await cancelActivity(activity.id)
    ElMessage.success(`《${activity.title}》已取消`)
    await loadActivities()
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '取消活动失败'))
  } finally {
    actionLoadingId.value = null
    actionType.value = null
  }
}

onMounted(() => {
  activeKeyword.value = readQueryValue(route.query.keyword)
  keywordInput.value = activeKeyword.value
  activeStatus.value = parseStatus(readQueryValue(route.query.status))
  statusInput.value = activeStatus.value
  const parsedPage = Number(route.query.page)
  page.value = Number.isFinite(parsedPage) && parsedPage > 0 ? Math.floor(parsedPage) : 1
  loadActivities()
})
</script>

<template>
  <div class="page-wrap admin-page">
    <header class="page-heading">
      <div>
        <p class="eyebrow">管理端</p>
        <h1>活动管理</h1>
        <p class="subline">创建活动草稿，完成发布与取消，并随时查看当前状态。</p>
      </div>
      <el-button type="primary" size="large" :icon="Plus" @click="openCreate">
        新建活动
      </el-button>
    </header>

    <section class="toolbar surface-panel" aria-label="活动筛选">
      <div class="toolbar-search">
        <el-input
          v-model="keywordInput"
          clearable
          placeholder="搜索活动名称、地点或主办方"
          aria-label="搜索活动"
          @keyup.enter="applyFilters"
          @clear="applyFilters"
        >
          <template #prefix>
            <Search :size="17" />
          </template>
        </el-input>
      </div>

      <el-select
        v-model="statusInput"
        class="status-select"
        placeholder="全部状态"
        clearable
        aria-label="活动状态"
        @change="applyFilters"
      >
        <el-option
          v-for="option in statusOptions"
          :key="option.value"
          :label="option.label"
          :value="option.value"
        />
      </el-select>

      <div class="toolbar-actions">
        <el-button type="primary" :icon="Search" @click="applyFilters">筛选</el-button>
        <el-button :icon="RotateCcw" @click="resetFilters">重置</el-button>
      </div>
    </section>

    <section class="table-panel surface-panel">
      <div class="table-summary">
        <div>
          <strong>{{ total }}</strong>
          <span>个活动</span>
        </div>
        <el-tooltip content="刷新列表" placement="top">
          <el-button
            circle
            text
            :icon="RefreshCw"
            :loading="loading"
            aria-label="刷新活动列表"
            @click="loadActivities"
          />
        </el-tooltip>
      </div>

      <div v-if="loadError && !loading" class="table-error">
        <el-empty :description="loadError" :image-size="84">
          <el-button type="primary" :icon="RefreshCw" @click="loadActivities">重新加载</el-button>
        </el-empty>
      </div>

      <el-table
        v-else
        v-loading="loading"
        :data="activities"
        row-key="id"
        class="activity-table"
        table-layout="fixed"
        empty-text="暂无符合条件的活动"
      >
        <el-table-column label="活动" min-width="280">
          <template #default="{ row }: { row: Activity }">
            <div class="activity-cell">
              <span
                class="mini-art"
                :style="{
                  backgroundColor: getCategoryTheme(row.category).background,
                  color: getCategoryTheme(row.category).foreground,
                }"
              >
                <component :is="getCategoryTheme(row.category).icon" :size="20" :stroke-width="1.8" />
              </span>
              <div class="activity-copy">
                <strong>{{ row.title }}</strong>
                <span>{{ row.category }} · #{{ row.id }}</span>
              </div>
            </div>
          </template>
        </el-table-column>

        <el-table-column label="活动时间" min-width="160">
          <template #default="{ row }: { row: Activity }">
            <div class="two-line-cell">
              <strong>{{ formatDateTime(row.startTime) }}</strong>
              <span>至 {{ formatDateTime(row.endTime) }}</span>
            </div>
          </template>
        </el-table-column>

        <el-table-column label="地点与主办方" min-width="190">
          <template #default="{ row }: { row: Activity }">
            <div class="two-line-cell">
              <strong>{{ row.location }}</strong>
              <span>{{ row.organizer }}</span>
            </div>
          </template>
        </el-table-column>

        <el-table-column label="状态" width="104">
          <template #default="{ row }: { row: Activity }">
            <span class="status-pill" :class="statusMeta[row.status].tone">
              {{ statusMeta[row.status].label }}
            </span>
          </template>
        </el-table-column>

        <el-table-column label="名额" width="90">
          <template #default="{ row }: { row: Activity }">
            <span class="capacity-text">{{ row.capacity }} 人</span>
          </template>
        </el-table-column>

        <el-table-column label="更新于" width="118">
          <template #default="{ row }: { row: Activity }">
            <span class="updated-text">{{ formatUpdatedAt(row.updatedAt) }}</span>
          </template>
        </el-table-column>

        <el-table-column label="操作" width="258" fixed="right" align="right">
          <template #default="{ row }: { row: Activity }">
            <div class="row-actions">
              <el-tooltip content="查看详情" placement="top">
                <el-button
                  circle
                  text
                  :icon="Eye"
                  :aria-label="`查看${row.title}`"
                  @click="viewDetail(row)"
                />
              </el-tooltip>
              <el-tooltip content="查看报名名单" placement="top">
                <el-button
                  circle
                  text
                  :icon="UsersRound"
                  :aria-label="`查看${row.title}的报名名单`"
                  @click="viewRegistrations(row)"
                />
              </el-tooltip>
              <el-tooltip content="管理二维码签到" placement="top">
                <el-button
                  circle
                  text
                  :icon="QrCode"
                  :aria-label="`管理${row.title}的二维码签到`"
                  @click="viewCheckin(row)"
                />
              </el-tooltip>
              <el-tooltip v-if="row.status === 'DRAFT'" content="编辑草稿" placement="top">
                <el-button
                  circle
                  text
                  :icon="Pencil"
                  :disabled="actionLoadingId === row.id"
                  :aria-label="`编辑${row.title}`"
                  @click="openEdit(row)"
                />
              </el-tooltip>
              <el-tooltip v-if="row.status === 'DRAFT'" content="发布活动" placement="top">
                <el-button
                  circle
                  text
                  type="primary"
                  :icon="Send"
                  :loading="actionLoadingId === row.id && actionType === 'publish'"
                  :disabled="actionLoadingId !== null && actionLoadingId !== row.id"
                  :aria-label="`发布${row.title}`"
                  @click="confirmPublish(row)"
                />
              </el-tooltip>
              <el-tooltip
                v-if="row.status === 'DRAFT' || row.status === 'PUBLISHED'"
                content="取消活动"
                placement="top"
              >
                <el-button
                  circle
                  text
                  type="danger"
                  :icon="Ban"
                  :loading="actionLoadingId === row.id && actionType === 'cancel'"
                  :disabled="actionLoadingId !== null && actionLoadingId !== row.id"
                  :aria-label="`取消${row.title}`"
                  @click="confirmCancel(row)"
                />
              </el-tooltip>
            </div>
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

    <ActivityFormDrawer
      v-model="drawerOpen"
      :activity="editingActivity"
      @saved="handleSaved"
    />
  </div>
</template>

<style scoped>
.admin-page {
  animation: rise-in 0.4s ease both;
}

.toolbar {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 16px;
  padding: 14px 16px;
}

.toolbar-search {
  width: min(360px, 100%);
}

.toolbar-search :deep(.el-input__prefix) {
  color: #8b9791;
}

.status-select {
  width: 150px;
}

.toolbar-actions {
  display: flex;
  gap: 8px;
  margin-left: auto;
}

.table-panel {
  overflow: hidden;
}

.table-summary {
  display: flex;
  min-height: 55px;
  align-items: center;
  justify-content: space-between;
  padding: 0 18px 0 20px;
  border-bottom: 1px solid var(--line);
}

.table-summary > div {
  display: flex;
  align-items: baseline;
  gap: 5px;
}

.table-summary strong {
  color: var(--ink);
  font-size: 21px;
  font-weight: 760;
}

.table-summary span {
  color: var(--muted);
  font-size: 13px;
  font-weight: 620;
}

.activity-table {
  width: 100%;
  --el-table-border-color: #edf0ec;
  --el-table-header-bg-color: #f8f9f6;
  --el-table-row-hover-bg-color: #f7faf8;
  --el-table-header-text-color: #69756f;
  --el-table-text-color: #28362f;
}

.activity-table :deep(th.el-table__cell) {
  height: 46px;
  padding: 0;
  font-size: 12px;
  font-weight: 720;
}

.activity-table :deep(td.el-table__cell) {
  height: 72px;
  padding: 8px 0;
}

.activity-table :deep(.cell) {
  padding-inline: 14px;
}

.activity-cell {
  display: flex;
  min-width: 0;
  align-items: center;
  gap: 11px;
}

.mini-art {
  display: grid;
  width: 40px;
  height: 40px;
  flex: none;
  place-items: center;
  border-radius: 7px;
}

.activity-copy,
.two-line-cell {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.activity-copy strong,
.two-line-cell strong {
  overflow: hidden;
  color: var(--ink);
  font-size: 14px;
  font-weight: 680;
  line-height: 1.45;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.activity-copy span,
.two-line-cell span {
  overflow: hidden;
  margin-top: 3px;
  color: var(--muted);
  font-size: 12px;
  line-height: 1.4;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.capacity-text,
.updated-text {
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 600;
}

.row-actions {
  display: flex;
  align-items: center;
  justify-content: flex-end;
  gap: 2px;
}

.row-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.row-actions :deep(.el-button) {
  width: 32px;
  height: 32px;
  border-radius: 6px;
}

.row-actions :deep(.el-button:hover) {
  background: #edf2ee;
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

@media (max-width: 820px) {
  .toolbar {
    align-items: stretch;
    flex-wrap: wrap;
  }

  .toolbar-search {
    width: 100%;
  }

  .status-select {
    flex: 1;
    min-width: 130px;
  }

  .toolbar-actions {
    margin-left: 0;
  }
}

@media (max-width: 560px) {
  .admin-page .page-heading :deep(.el-button) {
    width: 100%;
  }

  .toolbar-actions {
    display: grid;
    width: 100%;
    grid-template-columns: 1fr 1fr;
  }

  .status-select {
    width: 100%;
    flex-basis: 100%;
  }
}
</style>
