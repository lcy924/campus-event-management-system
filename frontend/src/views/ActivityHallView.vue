<script setup lang="ts">
import { computed, onMounted, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import { CalendarDays, RefreshCw, Search } from 'lucide-vue-next'
import ActivityCard from '../components/ActivityCard.vue'
import hallCampus from '../assets/login-campus.jpg'
import { getHallActivities } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import { useAuthStore } from '../stores/auth'
import type { Activity } from '../types'
import { categoryNames, getCategoryTheme } from '../utils/activity'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const pageSize = 9
const activities = ref<Activity[]>([])
const total = ref(0)
const page = ref(1)
const activeKeyword = ref('')
const activeCategory = ref('')
const keywordInput = ref('')
const loading = ref(false)
const loadError = ref('')
let requestSequence = 0

const greeting = computed(() => {
  const hour = new Date().getHours()
  if (hour < 6) return '夜深了'
  if (hour < 11) return '上午好'
  if (hour < 14) return '中午好'
  if (hour < 18) return '下午好'
  return '晚上好'
})

const displayName = computed(() => auth.user?.realName || '同学')

const todayText = computed(() =>
  new Intl.DateTimeFormat('zh-CN', {
    month: 'long',
    day: 'numeric',
    weekday: 'long',
  }).format(new Date()),
)

function readQueryValue(value: unknown): string {
  return typeof value === 'string' ? value.trim() : ''
}

async function loadActivities() {
  const sequence = ++requestSequence
  loading.value = true
  loadError.value = ''
  try {
    const result = await getHallActivities({
      page: page.value,
      size: pageSize,
      keyword: activeKeyword.value || undefined,
      category: activeCategory.value || undefined,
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
    loadError.value = getApiErrorMessage(error, '活动加载失败')
  } finally {
    if (sequence === requestSequence) {
      loading.value = false
    }
  }
}

async function syncRouteAndLoad() {
  keywordInput.value = activeKeyword.value
  const query: Record<string, string> = {}
  if (activeKeyword.value) query.keyword = activeKeyword.value
  if (activeCategory.value) query.category = activeCategory.value
  if (page.value > 1) query.page = String(page.value)
  await router.replace({ query })
  await loadActivities()
}

async function applySearch() {
  activeKeyword.value = keywordInput.value.trim()
  page.value = 1
  await syncRouteAndLoad()
}

async function selectCategory(category: string) {
  if (activeCategory.value === category) return
  activeCategory.value = category
  page.value = 1
  await syncRouteAndLoad()
}

async function changePage(nextPage: number) {
  page.value = nextPage
  await syncRouteAndLoad()
  window.scrollTo({ top: 0, behavior: 'smooth' })
}

async function resetFilters() {
  keywordInput.value = ''
  activeKeyword.value = ''
  activeCategory.value = ''
  page.value = 1
  await syncRouteAndLoad()
}

function retry() {
  ElMessage.info('正在重新加载活动')
  loadActivities()
}

onMounted(() => {
  activeKeyword.value = readQueryValue(route.query.keyword)
  activeCategory.value = readQueryValue(route.query.category)
  keywordInput.value = activeKeyword.value
  const parsedPage = Number(route.query.page)
  page.value = Number.isFinite(parsedPage) && parsedPage > 0 ? Math.floor(parsedPage) : 1
  loadActivities()
})
</script>

<template>
  <div class="page-wrap hall-page">
    <header
      class="page-heading hall-heading hall-hero"
      :style="{ backgroundImage: `url(${hallCampus})` }"
    >
      <span class="hero-shade" aria-hidden="true"></span>
      <div class="hero-copy">
        <p class="eyebrow">活动大厅</p>
        <h1>{{ greeting }}，{{ displayName }}</h1>
        <p class="subline">{{ todayText }} · 看看校园里正在发生什么</p>
      </div>
      <div class="hall-count">
        <span class="count-icon">
          <CalendarDays :size="21" />
        </span>
        <div>
          <small>当前可参加</small>
          <strong>{{ total }}<em> 场活动</em></strong>
        </div>
      </div>
    </header>

    <section class="filter-panel surface-panel" aria-label="活动筛选">
      <div class="search-row">
        <el-input
          v-model="keywordInput"
          class="search-input"
          size="large"
          clearable
          placeholder="搜索活动名称、地点或主办方"
          aria-label="搜索活动"
          @keyup.enter="applySearch"
          @clear="applySearch"
        >
          <template #prefix>
            <Search :size="18" />
          </template>
        </el-input>
        <el-button type="primary" size="large" :loading="loading" @click="applySearch">
          搜索活动
        </el-button>
      </div>

      <div class="category-row">
        <span class="category-label">活动分类</span>
        <div class="category-options">
          <button
            type="button"
            class="category-chip"
            :class="{ active: activeCategory === '' }"
            @click="selectCategory('')"
          >
            全部
          </button>
          <button
            v-for="category in categoryNames"
            :key="category"
            type="button"
            class="category-chip"
            :class="{ active: activeCategory === category }"
            @click="selectCategory(category)"
          >
            <span
              class="chip-dot"
              :style="{ backgroundColor: getCategoryTheme(category).accent }"
            ></span>
            {{ category }}
          </button>
        </div>
      </div>
    </section>

    <div v-loading="loading" class="hall-body">
      <div v-if="loadError && !loading" class="state-box surface-panel">
        <el-empty :description="loadError" :image-size="96">
          <el-button type="primary" :icon="RefreshCw" @click="retry">重新加载</el-button>
        </el-empty>
      </div>

      <template v-else>
        <div v-if="activities.length" class="activity-grid">
          <ActivityCard
            v-for="(activity, index) in activities"
            :key="activity.id"
            :activity="activity"
            :index="index"
          />
        </div>

        <div v-else-if="!loading" class="state-box surface-panel">
          <el-empty description="暂时没有找到匹配的活动" :image-size="96">
            <el-button v-if="activeKeyword || activeCategory" @click="resetFilters">
              清空筛选条件
            </el-button>
          </el-empty>
        </div>
      </template>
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
.hall-page {
  animation: rise-in 0.4s ease both;
}

.hall-heading {
  align-items: center;
  position: relative;
  overflow: hidden;
  min-height: 218px;
  margin-bottom: 20px;
  padding: 32px 34px;
  border-radius: 8px;
  background-color: #183127;
  background-position: center 42%;
  background-size: cover;
  color: #fff;
  isolation: isolate;
}

.hero-shade {
  position: absolute;
  z-index: -1;
  inset: 0;
  background: rgba(12, 32, 24, 0.67);
}

.hero-copy {
  position: relative;
  z-index: 1;
  max-width: 700px;
}

.hall-hero .eyebrow {
  color: #f6c5ac;
}

.hall-hero h1 {
  color: #fffdf8;
  text-shadow: 0 4px 18px rgba(0, 0, 0, 0.18);
}

.hall-hero .subline {
  color: #d9e4df;
}

.hall-count {
  position: relative;
  z-index: 1;
  display: flex;
  flex: none;
  align-items: center;
  gap: 12px;
  padding: 11px 16px 11px 12px;
  border: 1px solid rgba(255, 255, 255, 0.28);
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.9);
  box-shadow: 0 12px 30px rgba(10, 25, 19, 0.16);
  backdrop-filter: blur(8px);
}

.count-icon {
  display: grid;
  width: 40px;
  height: 40px;
  place-items: center;
  border-radius: 7px;
  background: #dcebe3;
  color: var(--brand-deep);
}

.hall-count > div {
  display: flex;
  flex-direction: column;
}

.hall-count small {
  color: #69766f;
  font-size: 11px;
  font-weight: 650;
}

.hall-count strong {
  margin-top: 1px;
  color: #17231e;
  font-size: 20px;
  font-weight: 760;
  line-height: 1.2;
}

.hall-count em {
  color: #6f7a74;
  font-size: 12px;
  font-style: normal;
  font-weight: 600;
}

.filter-panel {
  padding: 18px 20px 16px;
  margin-bottom: 24px;
  box-shadow: 0 6px 20px rgba(23, 35, 30, 0.035);
}

.search-row {
  display: flex;
  gap: 10px;
}

.search-input {
  max-width: 520px;
  flex: 1;
}

.search-input :deep(.el-input__prefix) {
  color: #89958f;
}

.category-row {
  display: flex;
  align-items: flex-start;
  gap: 16px;
  margin-top: 15px;
  padding-top: 14px;
  border-top: 1px solid #edf0ec;
}

.category-label {
  flex: none;
  padding-top: 7px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 700;
}

.category-options {
  display: flex;
  flex-wrap: wrap;
  gap: 7px;
}

.category-chip {
  display: inline-flex;
  min-height: 33px;
  align-items: center;
  gap: 6px;
  padding: 0 12px;
  border: 1px solid transparent;
  border-radius: 999px;
  background: #f2f4f1;
  color: var(--ink-soft);
  cursor: pointer;
  font-size: 13px;
  font-weight: 630;
  transition: background-color 0.18s ease, color 0.18s ease, border-color 0.18s ease;
}

.category-chip:hover {
  border-color: #cfd8d1;
  background: #f8faf8;
}

.category-chip.active {
  border-color: #173b2d;
  background: #18382c;
  color: #fff;
}

.category-chip:focus-visible {
  outline: 2px solid var(--brand);
  outline-offset: 2px;
}

.chip-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
}

.category-chip.active .chip-dot {
  box-shadow: 0 0 0 2px rgba(255, 255, 255, 0.28);
}

.hall-body {
  min-height: 340px;
}

.activity-grid {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(300px, 1fr));
  gap: 20px;
}

.state-box {
  display: grid;
  min-height: 340px;
  place-items: center;
  padding: 28px;
}

.pagination-wrap {
  display: flex;
  justify-content: center;
  margin-top: 32px;
}

@media (max-width: 760px) {
  .hall-heading {
    align-items: flex-start;
    min-height: 256px;
    flex-direction: column;
    justify-content: flex-end;
    padding: 25px 22px;
    background-position: 58% center;
  }

  .hall-hero .subline {
    font-size: 13px;
    line-height: 1.55;
  }

  .hall-count {
    margin-top: 2px;
    padding: 8px 12px 8px 9px;
  }

  .count-icon {
    width: 34px;
    height: 34px;
  }

  .hall-count strong {
    font-size: 17px;
  }

  .filter-panel {
    padding: 14px;
    margin-bottom: 18px;
  }

  .search-row {
    flex-direction: column;
  }

  .search-input {
    max-width: none;
  }

  .category-row {
    flex-direction: column;
    gap: 8px;
  }

  .category-label {
    padding-top: 0;
  }

  .category-options {
    margin-right: -4px;
  }

  .activity-grid {
    grid-template-columns: 1fr;
    gap: 16px;
  }
}
</style>
