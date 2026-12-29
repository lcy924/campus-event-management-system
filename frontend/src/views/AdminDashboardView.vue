<script setup lang="ts">
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import type { EChartsCoreOption } from 'echarts/core'
import {
  ArrowUpRight,
  CalendarDays,
  CircleCheckBig,
  Clock3,
  RefreshCw,
  Trophy,
  UsersRound,
} from 'lucide-vue-next'
import EChart from '../components/EChart.vue'
import { getAdminDashboard } from '../api/dashboard'
import { getApiErrorMessage } from '../api/http'
import type { DashboardData } from '../types'

const router = useRouter()
const data = ref<DashboardData | null>(null)
const loading = ref(false)
const loadError = ref('')
const compactViewport = ref(false)
let requestSequence = 0

const metricCards = computed(() => {
  const current = data.value
  if (!current) return []
  return [
    {
      key: 'activities',
      label: '活动数量',
      value: current.activityCount,
      suffix: '场',
      note: `已发布 ${current.publishedActivityCount} · 草稿 ${current.draftActivityCount} · 已取消 ${current.cancelledActivityCount}`,
      icon: CalendarDays,
      tone: 'forest',
    },
    {
      key: 'formal',
      label: '正式报名人数',
      value: current.formalRegistrationCount,
      suffix: '人',
      note: `已发布活动总容量 ${current.publishedCapacity} 人`,
      icon: UsersRound,
      tone: 'blue',
    },
    {
      key: 'waitlist',
      label: '候补人数',
      value: current.waitlistCount,
      suffix: '人',
      note: '当前仍在候补队列中',
      icon: Clock3,
      tone: 'amber',
    },
    {
      key: 'checked',
      label: '签到人数',
      value: current.checkedInCount,
      suffix: '人',
      note: '仅统计已完成签到记录',
      icon: CircleCheckBig,
      tone: 'teal',
    },
    {
      key: 'registrationRate',
      label: '报名率',
      value: current.registrationRate.toFixed(1),
      suffix: '%',
      note: `${current.formalRegistrationCount} / ${current.publishedCapacity} 个正式名额`,
      icon: UsersRound,
      tone: 'orange',
      progress: current.registrationRate,
    },
    {
      key: 'checkinRate',
      label: '签到率',
      value: current.checkinRate.toFixed(1),
      suffix: '%',
      note: `${current.checkedInCount} / ${current.formalRegistrationCount} 位应到学生`,
      icon: CircleCheckBig,
      tone: 'mint',
      progress: current.checkinRate,
    },
  ]
})

const categoryOption = computed<EChartsCoreOption>(() => {
  const rows = data.value?.categories || []
  return {
    animationDuration: 650,
    color: ['#146b4a', '#e59a2f', '#4f7fa8'],
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      backgroundColor: '#17231e',
      borderWidth: 0,
      textStyle: { color: '#ffffff', fontSize: 12 },
    },
    legend: {
      top: 0,
      right: 4,
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      textStyle: { color: '#66736c', fontSize: 12 },
    },
    grid: { left: 8, right: 12, top: 46, bottom: 6, containLabel: true },
    xAxis: {
      type: 'category',
      data: rows.map((item) => item.category),
      axisTick: { show: false },
      axisLine: { lineStyle: { color: '#dfe4de' } },
      axisLabel: {
        color: '#65716b',
        fontSize: compactViewport.value ? 10 : 11,
        interval: 0,
        rotate: compactViewport.value ? 28 : 0,
      },
    },
    yAxis: {
      type: 'value',
      minInterval: 1,
      axisLabel: { color: '#87918c', fontSize: 11 },
      splitLine: { lineStyle: { color: '#edf0ec' } },
    },
    series: [
      {
        name: '正式报名',
        type: 'bar',
        barMaxWidth: 22,
        data: rows.map((item) => item.formalRegistrationCount),
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      },
      {
        name: '候补',
        type: 'bar',
        barMaxWidth: 22,
        data: rows.map((item) => item.waitlistCount),
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      },
      {
        name: '已签到',
        type: 'bar',
        barMaxWidth: 22,
        data: rows.map((item) => item.checkedInCount),
        itemStyle: { borderRadius: [4, 4, 0, 0] },
      },
    ],
  }
})

const statusOption = computed<EChartsCoreOption>(() => {
  const current = data.value
  const rows = current
    ? [
        { name: '已发布', value: current.publishedActivityCount, itemStyle: { color: '#146b4a' } },
        { name: '草稿', value: current.draftActivityCount, itemStyle: { color: '#d69a34' } },
        { name: '已取消', value: current.cancelledActivityCount, itemStyle: { color: '#b85a4a' } },
      ]
    : []
  return {
    animationDuration: 650,
    tooltip: {
      trigger: 'item',
      formatter: '{b}：{c} 场（{d}%）',
      backgroundColor: '#17231e',
      borderWidth: 0,
      textStyle: { color: '#ffffff', fontSize: 12 },
    },
    legend: {
      bottom: 0,
      left: 'center',
      itemWidth: 9,
      itemHeight: 9,
      itemGap: 18,
      textStyle: { color: '#66736c', fontSize: 12 },
    },
    series: [
      {
        type: 'pie',
        radius: ['54%', '76%'],
        center: ['50%', '44%'],
        avoidLabelOverlap: true,
        itemStyle: { borderColor: '#ffffff', borderWidth: 3, borderRadius: 4 },
        label: { show: false },
        emphasis: { scaleSize: 5 },
        data: rows,
      },
    ],
  }
})

const hotOption = computed<EChartsCoreOption>(() => {
  const rows = [...(data.value?.hotActivities || [])].slice(0, 7).reverse()
  return {
    animationDuration: 650,
    color: ['#146b4a', '#e59a2f'],
    tooltip: {
      trigger: 'axis',
      axisPointer: { type: 'shadow' },
      backgroundColor: '#17231e',
      borderWidth: 0,
      textStyle: { color: '#ffffff', fontSize: 12 },
    },
    legend: {
      top: 0,
      right: 4,
      itemWidth: 10,
      itemHeight: 10,
      itemGap: 18,
      textStyle: { color: '#66736c', fontSize: 12 },
    },
    grid: { left: 8, right: 42, top: 42, bottom: 6, containLabel: true },
    xAxis: {
      type: 'value',
      minInterval: 1,
      axisLabel: { color: '#87918c', fontSize: 11 },
      splitLine: { lineStyle: { color: '#edf0ec' } },
    },
    yAxis: {
      type: 'category',
      data: rows.map((item) => (item.title.length > 13 ? `${item.title.slice(0, 13)}…` : item.title)),
      axisTick: { show: false },
      axisLine: { show: false },
      axisLabel: { color: '#34433c', fontSize: 12, width: 150, overflow: 'truncate' },
    },
    series: [
      {
        name: '正式报名',
        type: 'bar',
        barMaxWidth: 14,
        data: rows.map((item) => item.formalRegistrationCount),
        itemStyle: { borderRadius: [0, 4, 4, 0] },
        label: {
          show: true,
          position: 'right',
          color: '#34433c',
          fontSize: 11,
          formatter: '{c}',
        },
      },
      {
        name: '候补',
        type: 'bar',
        barMaxWidth: 14,
        data: rows.map((item) => item.waitlistCount),
        itemStyle: { borderRadius: [0, 4, 4, 0] },
      },
    ],
  }
})

async function loadDashboard(showToast = false) {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const result = await getAdminDashboard()
    if (sequence !== requestSequence) return
    data.value = result
    if (showToast) ElMessage.success('仪表盘数据已刷新')
  } catch (error) {
    if (sequence !== requestSequence) return
    loadError.value = getApiErrorMessage(error, '仪表盘数据加载失败')
    if (!data.value) data.value = null
  } finally {
    if (sequence === requestSequence) loading.value = false
  }
}

function goActivities() {
  router.push('/admin/activities')
}

function goRegistrations() {
  router.push('/admin/registrations')
}

function goWaitlist() {
  router.push('/admin/waitlist')
}

function openActivity(id: number) {
  router.push({ name: 'activity-detail', params: { id } })
}

function syncViewport() {
  compactViewport.value = window.innerWidth <= 680
}

onMounted(() => {
  syncViewport()
  window.addEventListener('resize', syncViewport)
  loadDashboard()
})

onBeforeUnmount(() => {
  window.removeEventListener('resize', syncViewport)
})
</script>

<template>
  <div class="page-wrap dashboard-page">
    <header class="page-heading dashboard-heading">
      <div>
        <p class="eyebrow">管理端 · 数据总览</p>
        <h1>数据仪表盘</h1>
        <p v-if="data" class="subline">
          聚合时间 {{ data.generatedAt.slice(5, 16) }} · 所有指标由后端实时统计
        </p>
        <p v-else class="subline">从报名、候补与签到数据中汇总当前运行状态。</p>
      </div>
      <div class="heading-actions">
        <el-button :icon="CalendarDays" @click="goActivities">活动管理</el-button>
        <el-button type="primary" :icon="RefreshCw" :loading="loading" @click="loadDashboard(true)">
          刷新数据
        </el-button>
      </div>
    </header>

    <div v-if="loadError && !data && !loading" class="dashboard-error surface-panel">
      <el-empty :description="loadError" :image-size="96">
        <el-button type="primary" :icon="RefreshCw" @click="loadDashboard()">重新加载</el-button>
      </el-empty>
    </div>

    <div v-else-if="!data && loading" class="dashboard-skeleton">
      <div class="skeleton-metrics">
        <div v-for="item in 6" :key="item" class="skeleton-block metric-skeleton"></div>
      </div>
      <div class="skeleton-charts">
        <div class="skeleton-block chart-skeleton wide"></div>
        <div class="skeleton-block chart-skeleton"></div>
      </div>
      <div class="skeleton-block ranking-skeleton"></div>
    </div>

    <template v-else-if="data">
      <div v-if="loadError" class="inline-warning">
        <span>{{ loadError }}</span>
        <button type="button" @click="loadDashboard()">重新加载</button>
      </div>

      <section v-loading="loading" class="metric-grid" aria-label="核心统计指标">
        <article
          v-for="metric in metricCards"
          :key="metric.key"
          class="metric-card surface-panel"
          :class="`tone-${metric.tone}`"
        >
          <div class="metric-top">
            <span class="metric-icon">
              <component :is="metric.icon" :size="20" />
            </span>
            <span class="metric-label">{{ metric.label }}</span>
          </div>
          <div class="metric-value">
            <strong>{{ metric.value }}</strong>
            <em>{{ metric.suffix }}</em>
          </div>
          <div v-if="metric.progress !== undefined" class="metric-progress" aria-hidden="true">
            <i :style="{ width: `${Math.min(100, Math.max(0, metric.progress))}%` }"></i>
          </div>
          <p>{{ metric.note }}</p>
        </article>
      </section>

      <section class="chart-grid">
        <article class="chart-panel surface-panel category-panel">
          <div class="panel-heading">
            <div>
              <p class="eyebrow">分类统计</p>
              <h2>各分类报名与签到</h2>
            </div>
            <button type="button" class="panel-link" @click="goRegistrations">
              查看名单
              <ArrowUpRight :size="16" />
            </button>
          </div>
          <EChart
            v-if="data.categories.length"
            :option="categoryOption"
            height="330px"
            aria-label="各活动分类的正式报名、候补与签到人数柱状图"
          />
          <div v-else class="chart-empty">
            <el-empty description="暂无活动分类数据" :image-size="76" />
          </div>
        </article>

        <article class="chart-panel surface-panel status-panel">
          <div class="panel-heading compact">
            <div>
              <p class="eyebrow">活动状态</p>
              <h2>活动构成</h2>
            </div>
            <span class="panel-total">{{ data.activityCount }} 场</span>
          </div>
          <EChart
            v-if="data.activityCount > 0"
            :option="statusOption"
            height="330px"
            aria-label="已发布、草稿和已取消活动数量环形图"
          />
          <div v-else class="chart-empty">
            <el-empty description="还没有活动数据" :image-size="76" />
          </div>
        </article>
      </section>

      <section class="ranking-panel surface-panel">
        <div class="panel-heading">
          <div class="ranking-title">
            <span class="ranking-icon"><Trophy :size="20" /></span>
            <div>
              <p class="eyebrow">热度排行</p>
              <h2>热门活动排行</h2>
            </div>
          </div>
          <div class="ranking-actions">
            <button type="button" class="panel-link" @click="goWaitlist">
              候补队列
              <ArrowUpRight :size="16" />
            </button>
          </div>
        </div>

        <div v-if="data.hotActivities.length" class="ranking-content">
          <EChart
            class="ranking-chart"
            :option="hotOption"
            :height="`${Math.max(310, data.hotActivities.slice(0, 7).length * 52 + 72)}px`"
            aria-label="热门活动正式报名与候补人数横向排行图"
          />
          <aside class="ranking-list" aria-label="热门活动明细">
            <button
              v-for="(item, index) in data.hotActivities.slice(0, 4)"
              :key="item.id"
              type="button"
              class="ranking-row"
              @click="openActivity(item.id)"
            >
              <span class="rank-number" :class="{ leading: index === 0 }">{{ index + 1 }}</span>
              <span class="rank-copy">
                <strong>{{ item.title }}</strong>
                <small>{{ item.category }} · {{ item.startTime.slice(5, 16) }}</small>
              </span>
              <span class="rank-rate">
                <strong>{{ item.registrationRate.toFixed(1) }}%</strong>
                <small>报名率</small>
              </span>
            </button>
          </aside>
        </div>
        <div v-else class="chart-empty ranking-empty">
          <el-empty description="暂无已发布活动可供排行" :image-size="82">
            <el-button type="primary" @click="goActivities">前往活动管理</el-button>
          </el-empty>
        </div>
      </section>
    </template>
  </div>
</template>

<style scoped>
.dashboard-page {
  animation: rise-in 0.4s ease both;
}

.dashboard-heading {
  align-items: center;
}

.heading-actions {
  display: flex;
  flex: none;
  gap: 9px;
}

.heading-actions :deep(.el-button + .el-button) {
  margin-left: 0;
}

.dashboard-error {
  display: grid;
  min-height: 420px;
  place-items: center;
}

.inline-warning {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 16px;
  padding: 11px 14px;
  border: 1px solid #efd2bf;
  border-radius: 8px;
  background: #fff5ee;
  color: #8f4e2a;
  font-size: 13px;
  font-weight: 630;
}

.inline-warning button {
  border: 0;
  background: transparent;
  color: var(--brand);
  cursor: pointer;
  font-weight: 720;
}

.metric-grid {
  display: grid;
  grid-template-columns: repeat(6, minmax(0, 1fr));
  gap: 14px;
}

.metric-card {
  position: relative;
  min-width: 0;
  padding: 17px 17px 16px;
  overflow: hidden;
}

.metric-card::after {
  position: absolute;
  top: 0;
  right: 0;
  width: 46px;
  height: 3px;
  background: var(--tone);
  content: "";
}

.metric-top {
  display: flex;
  align-items: center;
  gap: 9px;
}

.metric-icon {
  display: grid;
  width: 34px;
  height: 34px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: var(--tone-soft);
  color: var(--tone);
}

.metric-label {
  color: var(--muted);
  font-size: 12px;
  font-weight: 680;
}

.metric-value {
  display: flex;
  align-items: baseline;
  gap: 4px;
  margin-top: 15px;
}

.metric-value strong {
  color: var(--ink);
  font-size: 29px;
  font-variant-numeric: tabular-nums;
  font-weight: 770;
  line-height: 1;
}

.metric-value em {
  color: var(--muted);
  font-size: 12px;
  font-style: normal;
  font-weight: 650;
}

.metric-card p {
  overflow: hidden;
  margin-top: 10px;
  color: var(--subtle);
  font-size: 11px;
  font-weight: 580;
  line-height: 1.45;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.metric-progress {
  overflow: hidden;
  height: 5px;
  margin-top: 12px;
  border-radius: 99px;
  background: #edf0ed;
}

.metric-progress i {
  display: block;
  height: 100%;
  border-radius: inherit;
  background: var(--tone);
}

.tone-forest {
  --tone: #146b4a;
  --tone-soft: #e2f0e9;
}

.tone-blue {
  --tone: #386c9d;
  --tone-soft: #e6eef6;
}

.tone-amber {
  --tone: #a66b19;
  --tone-soft: #faeed8;
}

.tone-teal {
  --tone: #17786f;
  --tone-soft: #dff0ed;
}

.tone-orange {
  --tone: #c95d2f;
  --tone-soft: #fbe8df;
}

.tone-mint {
  --tone: #2e805c;
  --tone-soft: #e2f1e9;
}

.chart-grid {
  display: grid;
  grid-template-columns: minmax(0, 1.75fr) minmax(280px, 0.75fr);
  gap: 16px;
  margin-top: 16px;
}

.chart-panel,
.ranking-panel {
  min-width: 0;
  padding: 21px 22px 18px;
}

.panel-heading {
  display: flex;
  min-height: 42px;
  align-items: flex-start;
  justify-content: space-between;
  gap: 16px;
  margin-bottom: 8px;
}

.panel-heading.compact {
  margin-bottom: 4px;
}

.panel-heading .eyebrow {
  margin-bottom: 3px;
  font-size: 11px;
}

.panel-heading h2 {
  color: var(--ink);
  font-size: 19px;
  font-weight: 740;
}

.panel-link {
  display: inline-flex;
  min-height: 32px;
  align-items: center;
  gap: 4px;
  padding: 0 2px;
  border: 0;
  background: transparent;
  color: var(--brand);
  cursor: pointer;
  font-size: 13px;
  font-weight: 700;
}

.panel-total {
  color: var(--muted);
  font-size: 13px;
  font-weight: 650;
}

.chart-empty {
  display: grid;
  min-height: 330px;
  place-items: center;
}

.ranking-panel {
  margin-top: 16px;
}

.ranking-title {
  display: flex;
  align-items: center;
  gap: 11px;
}

.ranking-icon {
  display: grid;
  width: 40px;
  height: 40px;
  flex: none;
  place-items: center;
  border-radius: 8px;
  background: #f9ead3;
  color: #a46414;
}

.ranking-content {
  display: grid;
  align-items: start;
  grid-template-columns: minmax(0, 1.5fr) minmax(300px, 0.8fr);
  gap: 22px;
}

.ranking-list {
  display: grid;
  gap: 8px;
  padding: 6px 0 0 22px;
  border-left: 1px solid var(--line);
}

.ranking-row {
  display: grid;
  width: 100%;
  min-width: 0;
  align-items: center;
  grid-template-columns: 32px minmax(0, 1fr) auto;
  gap: 10px;
  padding: 11px 10px;
  border: 1px solid transparent;
  border-radius: 7px;
  background: transparent;
  cursor: pointer;
  text-align: left;
  transition: border-color 0.16s ease, background-color 0.16s ease;
}

.ranking-row:hover {
  border-color: var(--line);
  background: #f8faf8;
}

.rank-number {
  display: grid;
  width: 28px;
  height: 28px;
  place-items: center;
  border-radius: 7px;
  background: #eef1ee;
  color: #69766f;
  font-size: 12px;
  font-weight: 760;
}

.rank-number.leading {
  background: #f7e5c6;
  color: #9b5d10;
}

.rank-copy {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.rank-copy strong {
  overflow: hidden;
  color: var(--ink);
  font-size: 13px;
  font-weight: 690;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rank-copy small,
.rank-rate small {
  margin-top: 3px;
  color: var(--muted);
  font-size: 11px;
  font-weight: 580;
}

.rank-rate {
  display: flex;
  align-items: flex-end;
  flex-direction: column;
}

.rank-rate strong {
  color: var(--brand);
  font-size: 14px;
  font-variant-numeric: tabular-nums;
  font-weight: 750;
}

.ranking-empty {
  min-height: 290px;
}

.dashboard-skeleton {
  display: grid;
  gap: 16px;
}

.skeleton-metrics {
  display: grid;
  grid-template-columns: repeat(6, minmax(0, 1fr));
  gap: 14px;
}

.skeleton-charts {
  display: grid;
  grid-template-columns: 1.75fr 0.75fr;
  gap: 16px;
}

.skeleton-block {
  border: 1px solid var(--line);
  border-radius: 8px;
  background: #e8ece8;
  animation: dashboard-pulse 1.4s ease-in-out infinite;
}

.metric-skeleton {
  height: 148px;
}

.chart-skeleton {
  height: 390px;
}

.ranking-skeleton {
  height: 360px;
}

@keyframes dashboard-pulse {
  50% {
    opacity: 0.52;
  }
}

@media (max-width: 1260px) {
  .metric-grid,
  .skeleton-metrics {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}

@media (max-width: 960px) {
  .chart-grid,
  .skeleton-charts,
  .ranking-content {
    grid-template-columns: 1fr;
  }

  .ranking-list {
    padding: 12px 0 0;
    border-top: 1px solid var(--line);
    border-left: 0;
  }
}

@media (max-width: 680px) {
  .dashboard-heading {
    align-items: flex-start;
  }

  .heading-actions {
    width: 100%;
  }

  .heading-actions :deep(.el-button) {
    flex: 1;
  }

  .metric-grid,
  .skeleton-metrics {
    grid-template-columns: repeat(2, minmax(0, 1fr));
    gap: 10px;
  }

  .metric-card {
    padding: 14px;
  }

  .metric-value strong {
    font-size: 25px;
  }

  .metric-card p {
    white-space: normal;
  }

  .chart-panel,
  .ranking-panel {
    padding: 18px 15px 14px;
  }

  .panel-heading {
    margin-bottom: 8px;
  }

  .ranking-row {
    padding-inline: 4px;
  }
}

</style>
