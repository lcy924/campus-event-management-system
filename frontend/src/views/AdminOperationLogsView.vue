<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowUpRight,
  RefreshCw,
  RotateCcw,
  Search,
  ScrollText,
  UserRound,
} from 'lucide-vue-next'
import { getApiErrorMessage } from '../api/http'
import { getAdminOperationLogs } from '../api/operationLogs'
import type { OperationLog } from '../types'

const route = useRoute()
const router = useRouter()
const pageSize = 12
const logs = ref<OperationLog[]>([])
const total = ref(0)
const page = ref(1)
const actionInput = ref('')
const activeAction = ref('')
const keywordInput = ref('')
const activeKeyword = ref('')
const loading = ref(false)
const loadError = ref('')
let requestSequence = 0

const actionOptions = [
  { value: 'ACTIVITY_CREATE', label: '创建活动' },
  { value: 'ACTIVITY_UPDATE', label: '编辑活动' },
  { value: 'ACTIVITY_PUBLISH', label: '发布活动' },
  { value: 'ACTIVITY_CANCEL', label: '取消活动' },
  { value: 'CHECKIN_OPEN', label: '开启签到' },
  { value: 'CHECKIN_CLOSE', label: '关闭签到' },
]

const actionMeta: Record<string, { label: string; tone: string }> = {
  ACTIVITY_CREATE: { label: '创建活动', tone: 'create' },
  ACTIVITY_UPDATE: { label: '编辑活动', tone: 'edit' },
  ACTIVITY_PUBLISH: { label: '发布活动', tone: 'publish' },
  ACTIVITY_CANCEL: { label: '取消活动', tone: 'cancel' },
  CHECKIN_OPEN: { label: '开启签到', tone: 'checkin' },
  CHECKIN_CLOSE: { label: '关闭签到', tone: 'close' },
}

function readQueryValue(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

function metaFor(action: string): { label: string; tone: string } {
  return actionMeta[action] || { label: action, tone: 'default' }
}

function initial(value: string): string {
  return value.trim().slice(0, 1).toUpperCase() || 'A'
}

function datePart(value: string): string {
  return value ? value.slice(0, 10) : '—'
}

function timePart(value: string): string {
  return value ? value.slice(11, 16) : '—'
}

async function loadLogs() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const result = await getAdminOperationLogs({
      page: page.value,
      size: pageSize,
      action: activeAction.value || undefined,
      keyword: activeKeyword.value || undefined,
    })
    if (sequence !== requestSequence) return
    logs.value = result.records
    total.value = result.total
    if (result.pages > 0 && page.value > result.pages) {
      page.value = result.pages
      await syncRouteAndLoad()
    }
  } catch (error) {
    if (sequence !== requestSequence) return
    logs.value = []
    total.value = 0
    loadError.value = getApiErrorMessage(error, '操作日志加载失败')
  } finally {
    if (sequence === requestSequence) loading.value = false
  }
}

async function syncRouteAndLoad() {
  const query: Record<string, string> = {}
  if (activeAction.value) query.action = activeAction.value
  if (activeKeyword.value) query.keyword = activeKeyword.value
  if (page.value > 1) query.page = String(page.value)
  await router.replace({ query })
  await loadLogs()
}

async function applyFilters() {
  activeAction.value = actionInput.value
  activeKeyword.value = keywordInput.value.trim()
  page.value = 1
  await syncRouteAndLoad()
}

async function resetFilters() {
  actionInput.value = ''
  activeAction.value = ''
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

function openTarget(log: OperationLog) {
  if (log.targetType !== 'ACTIVITY') return
  router.push({ name: 'activity-detail', params: { id: log.targetId } })
}

onMounted(() => {
  activeAction.value = readQueryValue(route.query.action)
  actionInput.value = activeAction.value
  activeKeyword.value = readQueryValue(route.query.keyword)
  keywordInput.value = activeKeyword.value
  const parsedPage = Number(route.query.page)
  page.value = Number.isFinite(parsedPage) && parsedPage > 0 ? Math.floor(parsedPage) : 1
  loadLogs()
})
</script>

<template>
  <div class="page-wrap logs-page">
    <header class="page-heading logs-heading">
      <div>
        <p class="eyebrow">管理端 · 系统审计</p>
        <h1>操作日志</h1>
        <p class="subline">查看活动创建、发布、取消及签到控制等关键管理操作。</p>
      </div>
      <el-button :icon="RefreshCw" :loading="loading" @click="loadLogs">刷新日志</el-button>
    </header>

    <section class="log-filters surface-panel" aria-label="筛选操作日志">
      <el-select
        v-model="actionInput"
        class="action-select"
        clearable
        placeholder="全部操作"
        aria-label="操作类型"
        @change="applyFilters"
      >
        <el-option
          v-for="option in actionOptions"
          :key="option.value"
          :label="option.label"
          :value="option.value"
        />
      </el-select>
      <el-input
        v-model="keywordInput"
        class="keyword-input"
        clearable
        placeholder="搜索操作人或操作内容"
        aria-label="搜索操作日志"
        @keyup.enter="applyFilters"
        @clear="applyFilters"
      >
        <template #prefix><Search :size="17" /></template>
      </el-input>
      <div class="filter-actions">
        <el-button type="primary" :icon="Search" :loading="loading" @click="applyFilters">
          筛选
        </el-button>
        <el-button :icon="RotateCcw" @click="resetFilters">重置</el-button>
      </div>
    </section>

    <section class="log-panel surface-panel">
      <div class="log-panel-head">
        <div class="panel-title">
          <span class="panel-icon"><ScrollText :size="19" /></span>
          <div>
            <h2>审计记录</h2>
            <p>按操作时间倒序排列</p>
          </div>
        </div>
        <span class="log-total">共 <strong>{{ total }}</strong> 条</span>
      </div>

      <div v-if="loadError && !loading" class="state-panel">
        <el-empty :description="loadError" :image-size="90">
          <el-button type="primary" :icon="RefreshCw" @click="loadLogs">重新加载</el-button>
        </el-empty>
      </div>

      <div v-else v-loading="loading" class="log-body">
        <template v-if="logs.length">
          <article
            v-for="log in logs"
            :key="log.id"
            class="log-row"
            :class="{ clickable: log.targetType === 'ACTIVITY' }"
            @click="openTarget(log)"
          >
            <div class="log-time">
              <strong>{{ datePart(log.createdAt) }}</strong>
              <span>{{ timePart(log.createdAt) }}</span>
            </div>

            <span class="actor-avatar">{{ initial(log.username) }}</span>

            <div class="log-main">
              <div class="log-title">
                <span class="action-tag" :class="metaFor(log.action).tone">
                  {{ metaFor(log.action).label }}
                </span>
                <span class="target-id">{{ log.targetType }} #{{ log.targetId }}</span>
              </div>
              <p>{{ log.detail }}</p>
              <span class="operator-line">
                <UserRound :size="13" />
                {{ log.username }} · 用户 ID {{ log.userId }} · 记录 #{{ log.id }}
              </span>
            </div>

            <ArrowUpRight
              v-if="log.targetType === 'ACTIVITY'"
              class="row-arrow"
              :size="18"
            />
          </article>
        </template>

        <div v-else-if="!loading" class="state-panel">
          <el-empty
            :description="activeAction || activeKeyword ? '没有符合条件的操作日志' : '暂时还没有管理操作日志'"
            :image-size="92"
          >
            <el-button v-if="activeAction || activeKeyword" @click="resetFilters">
              清空筛选条件
            </el-button>
            <el-button v-else type="primary" @click="router.push('/admin/activities')">
              前往活动管理
            </el-button>
          </el-empty>
        </div>
      </div>

      <div v-if="total > pageSize && !loadError" class="log-pagination">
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
.logs-page {
  animation: rise-in 0.4s ease both;
}

.logs-heading {
  align-items: center;
}

.log-filters {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 16px;
  padding: 13px 15px;
}

.action-select {
  width: 165px;
}

.keyword-input {
  width: min(390px, 100%);
}

.keyword-input :deep(.el-input__prefix) {
  color: #8b9791;
}

.filter-actions {
  display: flex;
  gap: 8px;
  margin-left: auto;
}

.filter-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.log-panel {
  overflow: hidden;
}

.log-panel-head {
  display: flex;
  min-height: 68px;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  padding: 12px 20px;
  border-bottom: 1px solid var(--line);
}

.panel-title {
  display: flex;
  align-items: center;
  gap: 11px;
}

.panel-icon {
  display: grid;
  width: 38px;
  height: 38px;
  place-items: center;
  border-radius: 7px;
  background: #e5eee8;
  color: var(--brand);
}

.panel-title h2 {
  color: var(--ink);
  font-size: 17px;
  font-weight: 730;
}

.panel-title p {
  margin-top: 2px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 600;
}

.log-total {
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.log-total strong {
  margin-inline: 3px;
  color: var(--ink);
  font-size: 19px;
  font-weight: 760;
}

.log-body {
  min-height: 300px;
}

.log-row {
  display: grid;
  min-height: 94px;
  align-items: center;
  grid-template-columns: 112px 40px minmax(0, 1fr) 28px;
  gap: 15px;
  padding: 14px 20px;
  border-bottom: 1px solid #edf0ec;
  transition: background-color 0.14s ease;
}

.log-row:last-child {
  border-bottom: 0;
}

.log-row.clickable {
  cursor: pointer;
}

.log-row:hover {
  background: #f9fbf9;
}

.log-time {
  display: flex;
  align-items: flex-start;
  flex-direction: column;
  font-variant-numeric: tabular-nums;
}

.log-time strong {
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 680;
}

.log-time span {
  margin-top: 4px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 620;
}

.actor-avatar {
  display: grid;
  width: 38px;
  height: 38px;
  place-items: center;
  border-radius: 8px;
  background: #e1eee7;
  color: var(--brand-deep);
  font-size: 14px;
  font-weight: 760;
}

.log-main {
  min-width: 0;
}

.log-title {
  display: flex;
  align-items: center;
  flex-wrap: wrap;
  gap: 8px;
}

.action-tag {
  display: inline-flex;
  min-height: 24px;
  align-items: center;
  padding: 2px 9px;
  border-radius: 999px;
  font-size: 11px;
  font-weight: 720;
}

.action-tag.create,
.action-tag.publish {
  background: #e1f0e8;
  color: #146b4a;
}

.action-tag.edit {
  background: #e6eef6;
  color: #35648f;
}

.action-tag.cancel,
.action-tag.close {
  background: #f8e5e2;
  color: #a54235;
}

.action-tag.checkin {
  background: #f8ecd6;
  color: #956018;
}

.action-tag.default {
  background: #edf0ed;
  color: #66726c;
}

.target-id {
  color: var(--subtle);
  font-size: 11px;
  font-weight: 650;
}

.log-main p {
  overflow: hidden;
  margin-top: 7px;
  color: var(--ink);
  font-size: 14px;
  font-weight: 630;
  line-height: 1.45;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.operator-line {
  display: flex;
  align-items: center;
  gap: 5px;
  margin-top: 6px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 600;
}

.row-arrow {
  color: var(--subtle);
  transition: color 0.15s ease, transform 0.15s ease;
}

.log-row:hover .row-arrow {
  color: var(--brand);
  transform: translate(2px, -2px);
}

.state-panel {
  display: grid;
  min-height: 330px;
  place-items: center;
  padding: 28px;
}

.log-pagination {
  display: flex;
  justify-content: center;
  padding: 18px 16px 20px;
  border-top: 1px solid var(--line);
}

@media (max-width: 780px) {
  .logs-heading {
    align-items: flex-start;
  }

  .logs-heading :deep(.el-button) {
    width: 100%;
  }

  .log-filters {
    align-items: stretch;
    flex-wrap: wrap;
  }

  .action-select {
    width: 100%;
  }

  .keyword-input {
    width: 100%;
  }

  .filter-actions {
    width: 100%;
    margin-left: 0;
  }

  .filter-actions :deep(.el-button) {
    flex: 1;
  }
}

@media (max-width: 620px) {
  .log-panel-head {
    padding-inline: 15px;
  }

  .log-body {
    padding: 4px 14px 8px;
  }

  .log-row {
    min-height: 0;
    grid-template-columns: 38px minmax(0, 1fr) 22px;
    gap: 9px 11px;
    padding: 15px 2px;
  }

  .log-time {
    grid-column: 2;
    flex-direction: row;
    align-items: baseline;
    gap: 8px;
  }

  .log-time span {
    margin-top: 0;
  }

  .actor-avatar {
    grid-row: 1 / 3;
    grid-column: 1;
    align-self: start;
  }

  .log-main {
    grid-column: 2;
  }

  .row-arrow {
    grid-row: 1;
    grid-column: 3;
    align-self: center;
  }

  .log-main p {
    white-space: normal;
  }

  .operator-line {
    flex-wrap: wrap;
  }
}
</style>
