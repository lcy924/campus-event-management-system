<script setup lang="ts">
import { CalendarRange } from 'lucide-vue-next'

withDefaults(
  defineProps<{
    size?: number
  }>(),
  {
    size: 38,
  },
)
</script>

<template>
  <span
    class="brand-mark"
    :style="{ width: `${size}px`, height: `${size}px`, borderRadius: `${Math.max(7, size * 0.2)}px` }"
    aria-hidden="true"
  >
    <CalendarRange :size="Math.round(size * 0.56)" :stroke-width="2.4" />
  </span>
</template>

<style scoped>
.brand-mark {
  display: inline-grid;
  flex: none;
  place-items: center;
  background: var(--accent);
  color: #fffaf6;
  box-shadow: 0 5px 14px rgba(239, 106, 59, 0.22);
}
</style>
