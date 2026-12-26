<script setup lang="ts">
import { computed } from 'vue'
import { useRouter } from 'vue-router'
import { ArrowUpRight, Building2, Clock3, MapPin, Users } from 'lucide-vue-next'
import CategoryArtwork from './CategoryArtwork.vue'
import type { Activity } from '../types'
import { formatDay, formatDeadline, formatTimeRange, getCategoryTheme } from '../utils/activity'

const props = defineProps<{
  activity: Activity
  index?: number
}>()

const router = useRouter()
const date = computed(() => formatDay(props.activity.startTime))
const theme = computed(() => getCategoryTheme(props.activity.category))

function openDetail() {
  router.push({ name: 'activity-detail', params: { id: props.activity.id } })
}
</script>

<template>
  <article
    class="activity-card"
    :style="{ animationDelay: `${Math.min(index || 0, 8) * 45}ms` }"
  >
    <div class="card-art">
      <CategoryArtwork :category="activity.category" />
      <div class="date-badge" aria-label="活动日期">
        <span>{{ date.month }} · {{ date.weekday }}</span>
        <strong>{{ date.day }}</strong>
      </div>
      <span class="capacity-badge">
        <Users :size="14" />
        限额 {{ activity.capacity }} 人
      </span>
    </div>

    <div class="card-body">
      <div class="category-line">
        <span class="category-dot" :style="{ backgroundColor: theme.accent }"></span>
        <span>{{ activity.category }}</span>
      </div>

      <h3>{{ activity.title }}</h3>
      <p class="description">{{ activity.description }}</p>

      <div class="info-list">
        <div class="info-row">
          <MapPin :size="17" />
          <span>{{ activity.location }}</span>
        </div>
        <div class="info-row">
          <Clock3 :size="17" />
          <span>{{ formatTimeRange(activity.startTime, activity.endTime) }}</span>
        </div>
        <div class="info-row">
          <Building2 :size="17" />
          <span>{{ activity.organizer }}</span>
        </div>
      </div>

      <div class="card-footer">
        <span class="deadline-note">报名截止 {{ formatDeadline(activity.registrationDeadline) }}</span>
        <button type="button" class="detail-link" @click="openDetail">
          查看详情
          <ArrowUpRight :size="17" />
        </button>
      </div>
    </div>
  </article>
</template>

<style scoped>
.activity-card {
  display: flex;
  overflow: hidden;
  flex-direction: column;
  min-width: 0;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: var(--surface);
  box-shadow: 0 2px 0 rgba(23, 35, 30, 0.02);
  opacity: 0;
  animation: rise-in 0.48s cubic-bezier(0.22, 1, 0.36, 1) forwards;
  transition: transform 0.22s ease, box-shadow 0.22s ease, border-color 0.22s ease;
}

.activity-card:hover {
  border-color: var(--line-strong);
  box-shadow: 0 14px 30px rgba(23, 35, 30, 0.09);
  transform: translateY(-4px);
}

.card-art {
  position: relative;
  height: 124px;
}

.date-badge {
  position: absolute;
  bottom: 14px;
  left: 16px;
  display: flex;
  width: 60px;
  height: 66px;
  align-items: center;
  justify-content: center;
  flex-direction: column;
  border: 1px solid rgba(23, 35, 30, 0.08);
  border-radius: 7px;
  background: #fffdf8;
  color: var(--ink);
  box-shadow: 0 6px 16px rgba(23, 35, 30, 0.1);
}

.date-badge span {
  color: var(--muted);
  font-size: 10px;
  font-weight: 700;
  white-space: nowrap;
}

.date-badge strong {
  margin-top: 1px;
  font-size: 25px;
  font-weight: 760;
  line-height: 1;
}

.capacity-badge {
  position: absolute;
  top: 14px;
  left: 16px;
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 5px 9px;
  border: 1px solid rgba(23, 35, 30, 0.08);
  border-radius: 999px;
  background: rgba(255, 253, 248, 0.88);
  color: var(--ink-soft);
  font-size: 12px;
  font-weight: 650;
  backdrop-filter: blur(4px);
}

.card-body {
  display: flex;
  flex: 1;
  flex-direction: column;
  padding: 19px 20px 18px;
}

.category-line {
  display: flex;
  align-items: center;
  gap: 7px;
  color: var(--muted);
  font-size: 13px;
  font-weight: 650;
}

.category-dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
}

h3 {
  display: -webkit-box;
  overflow: hidden;
  min-height: 52px;
  margin-top: 9px;
  color: var(--ink);
  font-size: 19px;
  font-weight: 720;
  line-height: 1.38;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.description {
  display: -webkit-box;
  overflow: hidden;
  min-height: 42px;
  margin-top: 9px;
  color: var(--muted);
  font-size: 14px;
  line-height: 1.55;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.info-list {
  display: grid;
  gap: 9px;
  margin-top: 17px;
}

.info-row {
  display: flex;
  min-width: 0;
  align-items: flex-start;
  gap: 9px;
  color: var(--ink-soft);
  font-size: 13px;
  line-height: 1.45;
}

.info-row svg {
  flex: none;
  margin-top: 1px;
  color: var(--muted);
}

.info-row span {
  overflow: hidden;
  text-overflow: ellipsis;
}

.card-footer {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  margin-top: auto;
  padding-top: 18px;
}

.deadline-note {
  color: var(--subtle);
  font-size: 12px;
}

.detail-link {
  display: inline-flex;
  min-height: 34px;
  align-items: center;
  gap: 5px;
  padding: 0 2px;
  border: 0;
  background: transparent;
  color: var(--brand);
  cursor: pointer;
  font-size: 14px;
  font-weight: 720;
}

.detail-link svg {
  transition: transform 0.18s ease;
}

.detail-link:hover svg {
  transform: translate(2px, -2px);
}

.detail-link:focus-visible {
  border-radius: 4px;
  outline: 2px solid var(--brand);
  outline-offset: 3px;
}
</style>
