<script setup lang="ts">
import { computed, ref, watch } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import {
  ArrowLeft,
  Ban,
  Building2,
  CalendarDays,
  Clock3,
  FileText,
  Hash,
  MapPin,
  Users,
} from 'lucide-vue-next'
import CategoryArtwork from '../components/CategoryArtwork.vue'
import { getActivityDetail, getAdminActivityDetail } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import { useAuthStore } from '../stores/auth'
import type { Activity } from '../types'
import {
  formatDay,
  formatDeadline,
  formatTimeRange,
  getCategoryTheme,
  statusMeta,
} from '../utils/activity'

const route = useRoute()
const router = useRouter()
const auth = useAuthStore()

const activity = ref<Activity | null>(null)
const loading = ref(true)
const errorMessage = ref('')

const theme = computed(() => getCategoryTheme(activity.value?.category || ''))
const date = computed(() => (activity.value ? formatDay(activity.value.startTime) : null))
const status = computed(() => (activity.value ? statusMeta[activity.value.status] : null))

async function loadDetail() {
  const id = String(route.params.id || '')
  loading.value = true
  errorMessage.value = ''
  try {
    activity.value = auth.isAdmin ? await getAdminActivityDetail(id) : await getActivityDetail(id)
    if (activity.value) {
      document.title = `${activity.value.title} · 校园活动`
    }
  } catch (error) {
    activity.value = null
    errorMessage.value = getApiErrorMessage(error, '活动不存在或暂时无法查看')
  } finally {
    loading.value = false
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

  .detail-layout {
    grid-template-columns: 1fr;
  }

  .description-panel {
    min-height: auto;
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

  .description-panel,
  .facts-panel {
    padding: 24px 20px;
  }
}
</style>
