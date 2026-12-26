<script setup lang="ts">
import { computed } from 'vue'
import { getCategoryTheme } from '../utils/activity'

const props = withDefaults(
  defineProps<{
    category: string
    variant?: 'card' | 'detail' | 'mini'
  }>(),
  {
    variant: 'card',
  },
)

const theme = computed(() => getCategoryTheme(props.category))
const iconSize = computed(() => {
  if (props.variant === 'detail') return 124
  if (props.variant === 'mini') return 22
  return 74
})
</script>

<template>
  <div
    class="category-artwork"
    :class="`variant-${variant}`"
    :style="{ backgroundColor: theme.background, color: theme.foreground }"
    aria-hidden="true"
  >
    <span class="art-ring" :style="{ borderColor: theme.accent }"></span>
    <span class="art-bar" :style="{ backgroundColor: theme.accent }"></span>
    <component :is="theme.icon" class="art-icon" :size="iconSize" :stroke-width="1.55" />
    <slot />
  </div>
</template>

<style scoped>
.category-artwork {
  position: relative;
  overflow: hidden;
  width: 100%;
  height: 100%;
  isolation: isolate;
}

.art-ring {
  position: absolute;
  z-index: -1;
  top: -52px;
  right: -36px;
  width: 158px;
  height: 158px;
  border: 28px solid;
  border-radius: 50%;
  opacity: 0.34;
}

.art-bar {
  position: absolute;
  z-index: -1;
  bottom: 20px;
  left: 20px;
  width: 42px;
  height: 6px;
  border-radius: 99px;
  opacity: 0.9;
}

.art-icon {
  position: absolute;
  right: 24px;
  bottom: 16px;
  opacity: 0.88;
}

.variant-detail .art-ring {
  top: -84px;
  right: 6%;
  width: 280px;
  height: 280px;
  border-width: 48px;
  opacity: 0.28;
}

.variant-detail .art-bar {
  bottom: 34px;
  left: 40px;
  width: 68px;
  height: 8px;
}

.variant-detail .art-icon {
  right: 11%;
  bottom: 26px;
  opacity: 0.8;
}

.variant-mini .art-ring,
.variant-mini .art-bar {
  display: none;
}

.variant-mini .art-icon {
  position: static;
  opacity: 1;
}

@media (max-width: 720px) {
  .variant-detail .art-icon {
    right: 18px;
    bottom: 22px;
    width: 88px;
    height: 88px;
  }

  .variant-detail .art-ring {
    right: -54px;
  }

  .variant-detail .art-bar {
    left: 24px;
  }
}
</style>
