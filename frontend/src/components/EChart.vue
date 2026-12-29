<script setup lang="ts">
import { nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue'
import { dispose, init, type ECharts, type EChartsCoreOption } from 'echarts/core'
import '../utils/echarts'

const props = withDefaults(
  defineProps<{
    option: EChartsCoreOption
    height?: string
    ariaLabel?: string
  }>(),
  {
    height: '320px',
    ariaLabel: '统计图表',
  },
)

const root = ref<HTMLDivElement | null>(null)
let chart: ECharts | null = null
let resizeObserver: ResizeObserver | null = null

function renderChart() {
  if (!root.value) return
  if (!chart) {
    chart = init(root.value, undefined, { renderer: 'canvas' })
  }
  chart.setOption(props.option, true)
  chart.resize()
}

function handleResize() {
  chart?.resize()
}

watch(
  () => props.option,
  () => {
    void nextTick(renderChart)
  },
  { deep: true },
)

onMounted(() => {
  renderChart()
  if (root.value) {
    resizeObserver = new ResizeObserver(handleResize)
    resizeObserver.observe(root.value)
  }
  window.addEventListener('resize', handleResize)
})

onBeforeUnmount(() => {
  resizeObserver?.disconnect()
  window.removeEventListener('resize', handleResize)
  if (chart) {
    dispose(chart)
    chart = null
  }
})
</script>

<template>
  <div
    ref="root"
    class="echart-root"
    role="img"
    :aria-label="ariaLabel"
    :style="{ height }"
  ></div>
</template>

<style scoped>
.echart-root {
  width: 100%;
  min-width: 0;
}
</style>
