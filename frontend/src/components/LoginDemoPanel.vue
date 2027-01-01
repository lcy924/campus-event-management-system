<script setup lang="ts">
import { ArrowRight, GraduationCap, ShieldCheck } from 'lucide-vue-next'

defineProps<{
  disabled?: boolean
}>()

const emit = defineEmits<{
  login: [role: 'student' | 'admin']
}>()
</script>

<template>
  <div class="demo-zone">
    <div class="demo-title">
      <span>演示账号</span>
      <i></i>
    </div>
    <div class="demo-grid">
      <button type="button" class="demo-account" :disabled="disabled" @click="emit('login', 'student')">
        <span class="demo-icon student">
          <GraduationCap :size="20" />
        </span>
        <span class="demo-copy">
          <strong>学生入口</strong>
          <small>浏览已发布活动</small>
        </span>
        <ArrowRight :size="17" />
      </button>
      <button type="button" class="demo-account" :disabled="disabled" @click="emit('login', 'admin')">
        <span class="demo-icon admin">
          <ShieldCheck :size="20" />
        </span>
        <span class="demo-copy">
          <strong>管理员入口</strong>
          <small>管理活动全流程</small>
        </span>
        <ArrowRight :size="17" />
      </button>
    </div>
  </div>
</template>

<style scoped>
.demo-zone {
  margin-top: 34px;
}

.demo-title {
  display: flex;
  align-items: center;
  gap: 13px;
  color: var(--subtle);
  font-size: 12px;
  font-weight: 700;
  letter-spacing: 0;
}

.demo-title i {
  height: 1px;
  flex: 1;
  background: var(--line);
}

.demo-grid {
  display: grid;
  gap: 10px;
  margin-top: 16px;
}

.demo-account {
  display: flex;
  width: 100%;
  min-height: 64px;
  align-items: center;
  gap: 12px;
  padding: 10px 14px 10px 11px;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.62);
  cursor: pointer;
  text-align: left;
  transition: border-color 0.18s ease, background-color 0.18s ease, transform 0.18s ease;
}

.demo-account:hover:not(:disabled) {
  border-color: #bac8c0;
  background: #fff;
  transform: translateX(3px);
}

.demo-account:focus-visible {
  outline: 2px solid var(--brand);
  outline-offset: 2px;
}

.demo-account:disabled {
  cursor: wait;
  opacity: 0.65;
}

.demo-icon {
  display: grid;
  width: 40px;
  height: 40px;
  flex: none;
  place-items: center;
  border-radius: 7px;
}

.demo-icon.student {
  background: #e4f0ea;
  color: var(--brand);
}

.demo-icon.admin {
  background: #fbe9df;
  color: #b44d24;
}

.demo-copy {
  display: flex;
  min-width: 0;
  flex: 1;
  flex-direction: column;
}

.demo-copy strong {
  color: var(--ink);
  font-size: 14px;
  font-weight: 690;
}

.demo-copy small {
  margin-top: 3px;
  color: var(--muted);
  font-size: 12px;
}

.demo-account > svg {
  flex: none;
  color: var(--subtle);
}
</style>
