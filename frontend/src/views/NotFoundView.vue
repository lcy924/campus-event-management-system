<script setup lang="ts">
import { useRouter } from 'vue-router'
import { ArrowLeft, Compass } from 'lucide-vue-next'

const router = useRouter()
</script>

<template>
  <main class="not-found">
    <div class="not-found-card surface-panel">
      <span class="not-found-icon">
        <Compass :size="34" />
      </span>
      <p class="error-code">404</p>
      <h1>这个页面不在活动路线里</h1>
      <p>地址可能已变更，回到熟悉的活动大厅继续看看吧。</p>
      <el-button type="primary" size="large" :icon="ArrowLeft" @click="router.replace('/')">
        返回首页
      </el-button>
    </div>
  </main>
</template>

<style scoped>
.not-found {
  display: grid;
  min-height: 100vh;
  place-items: center;
  padding: 24px;
  background: var(--canvas);
}

.not-found-card {
  width: min(520px, 100%);
  padding: 54px 36px 48px;
  text-align: center;
  animation: rise-in 0.45s ease both;
}

.not-found-icon {
  display: inline-grid;
  width: 68px;
  height: 68px;
  place-items: center;
  border-radius: 8px;
  background: var(--brand-soft);
  color: var(--brand);
}

.error-code {
  margin-top: 22px;
  color: var(--accent);
  font-size: 14px;
  font-weight: 780;
  letter-spacing: 0;
}

h1 {
  margin-top: 8px;
  color: var(--ink);
  font-size: 28px;
  font-weight: 740;
}

.not-found-card > p:last-of-type {
  margin: 13px auto 26px;
  color: var(--muted);
  font-size: 14px;
  line-height: 1.7;
}
</style>
