<script setup lang="ts">
import { onMounted, reactive, ref } from 'vue'
import { useRoute, useRouter } from 'vue-router'
import { ElMessage } from 'element-plus'
import type { FormInstance, FormRules } from 'element-plus'
import {
  ArrowRight,
  CalendarCheck2,
  GraduationCap,
  LockKeyhole,
  ShieldCheck,
  UserRound,
} from 'lucide-vue-next'
import BrandMark from '../components/BrandMark.vue'
import loginCampus from '../assets/login-campus.jpg'
import { getApiErrorMessage } from '../api/http'
import { useAuthStore } from '../stores/auth'
import type { LoginPayload } from '../types'

const auth = useAuthStore()
const route = useRoute()
const router = useRouter()
const formRef = ref<FormInstance>()
const loading = ref(false)

const form = reactive<LoginPayload>({
  username: '',
  password: '',
})

const rules: FormRules<LoginPayload> = {
  username: [
    { required: true, message: '请输入用户名', trigger: 'blur' },
    { max: 50, message: '用户名不能超过 50 个字符', trigger: 'blur' },
  ],
  password: [
    { required: true, message: '请输入密码', trigger: 'blur' },
    { max: 100, message: '密码长度不合法', trigger: 'blur' },
  ],
}

onMounted(() => {
  if (route.query.expired === '1') {
    ElMessage.warning('登录已过期，请重新登录')
  }
})

async function performLogin() {
  loading.value = true
  try {
    await auth.login({
      username: form.username.trim(),
      password: form.password,
    })
    ElMessage.success(`欢迎回来，${auth.user?.realName || form.username}`)

    const requested = typeof route.query.redirect === 'string' ? route.query.redirect : ''
    const safeRedirect = requested.startsWith('/') && !requested.startsWith('//') ? requested : ''
    await router.replace(safeRedirect || (auth.isAdmin ? '/admin/activities' : '/activities'))
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '登录失败，请检查用户名和密码'))
  } finally {
    loading.value = false
  }
}

async function submit() {
  if (!formRef.value || loading.value) {
    return
  }
  const valid = await formRef.value.validate().catch(() => false)
  if (valid) {
    await performLogin()
  }
}

async function demoLogin(role: 'student' | 'admin') {
  form.username = role === 'admin' ? 'admin' : 'student'
  form.password = role === 'admin' ? 'Admin@123456' : 'Student@123456'
  await submit()
}
</script>

<template>
  <div class="login-page">
    <section class="visual-panel" :style="{ backgroundImage: `url(${loginCampus})` }">
      <div class="visual-shade"></div>
      <div class="visual-top">
        <BrandMark :size="40" />
        <div>
          <strong>CampusFlow</strong>
          <span>校园活动中心</span>
        </div>
      </div>

      <div class="visual-copy">
        <span class="season-tag">2026 校园活动季</span>
        <h1>把每一次<br />校园相遇，<br />安排得刚刚好。</h1>
        <p>发现讲座、演出、志愿与创新活动，让校园生活更有节奏。</p>
      </div>

      <div class="visual-meta">
        <div class="meta-icon">
          <CalendarCheck2 :size="19" />
        </div>
        <div>
          <strong>校园活动报名与签到管理系统</strong>
          <span>统一活动发布与校园参与入口</span>
        </div>
      </div>
    </section>

    <main class="form-panel">
      <div class="form-wrap">
        <div class="mobile-brand">
          <BrandMark :size="36" />
          <div>
            <strong>CampusFlow</strong>
            <span>校园活动中心</span>
          </div>
        </div>

        <p class="eyebrow">欢迎回来</p>
        <h2>登录你的校园账户</h2>
        <p class="form-subtitle">学生与管理员使用各自账户进入对应工作台</p>

        <el-form
          ref="formRef"
          class="login-form"
          :model="form"
          :rules="rules"
          label-position="top"
          size="large"
          @submit.prevent="submit"
        >
          <el-form-item label="用户名" prop="username">
            <el-input
              v-model="form.username"
              placeholder="请输入用户名"
              autocomplete="username"
              clearable
            >
              <template #prefix>
                <UserRound :size="18" />
              </template>
            </el-input>
          </el-form-item>

          <el-form-item label="密码" prop="password">
            <el-input
              v-model="form.password"
              type="password"
              placeholder="请输入密码"
              autocomplete="current-password"
              show-password
              @keyup.enter="submit"
            >
              <template #prefix>
                <LockKeyhole :size="18" />
              </template>
            </el-input>
          </el-form-item>

          <el-button
            class="submit-button"
            type="primary"
            size="large"
            native-type="submit"
            :loading="loading"
            @click="submit"
          >
            登录
            <ArrowRight v-if="!loading" :size="19" />
          </el-button>
        </el-form>

        <div class="demo-zone">
          <div class="demo-title">
            <span>演示账号</span>
            <i></i>
          </div>
          <div class="demo-grid">
            <button type="button" class="demo-account" :disabled="loading" @click="demoLogin('student')">
              <span class="demo-icon student">
                <GraduationCap :size="20" />
              </span>
              <span class="demo-copy">
                <strong>学生入口</strong>
                <small>浏览已发布活动</small>
              </span>
              <ArrowRight :size="17" />
            </button>
            <button type="button" class="demo-account" :disabled="loading" @click="demoLogin('admin')">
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
      </div>

      <p class="copyright">CampusFlow · 校园活动服务平台</p>
    </main>
  </div>
</template>

<style scoped>
.login-page {
  display: grid;
  min-height: 100vh;
  grid-template-columns: minmax(480px, 1.06fr) minmax(460px, 0.94fr);
  background: #f6f6f2;
}

.visual-panel {
  position: relative;
  display: flex;
  overflow: hidden;
  min-height: 100vh;
  flex-direction: column;
  justify-content: space-between;
  padding: 36px 46px 40px;
  background-color: #1b2d26;
  background-position: center;
  background-size: cover;
  color: #fff;
  isolation: isolate;
}

.visual-shade {
  position: absolute;
  z-index: -1;
  inset: 0;
  background: rgba(12, 28, 22, 0.69);
}

.visual-top {
  display: flex;
  align-items: center;
  gap: 12px;
}

.visual-top > div {
  display: flex;
  flex-direction: column;
}

.visual-top strong {
  font-size: 18px;
  font-weight: 760;
  line-height: 1.2;
}

.visual-top span:not(.brand-mark) {
  margin-top: 2px;
  color: #c0cfc8;
  font-size: 12px;
}

.visual-copy {
  max-width: 600px;
  padding: 52px 0;
}

.season-tag {
  display: inline-flex;
  align-items: center;
  gap: 9px;
  margin-bottom: 24px;
  color: #ffd5c3;
  font-size: 14px;
  font-weight: 700;
  letter-spacing: 0;
}

.season-tag::before {
  width: 26px;
  height: 2px;
  background: var(--accent);
  content: "";
}

.visual-copy h1 {
  color: #fffdf7;
  font-size: clamp(46px, 5vw, 72px);
  font-weight: 740;
  letter-spacing: 0;
  line-height: 1.16;
  text-shadow: 0 5px 24px rgba(0, 0, 0, 0.2);
}

.visual-copy p {
  max-width: 470px;
  margin-top: 24px;
  color: #d4dfda;
  font-size: 17px;
  line-height: 1.75;
}

.visual-meta {
  display: flex;
  max-width: 470px;
  align-items: center;
  gap: 13px;
  padding-top: 22px;
  border-top: 1px solid rgba(255, 255, 255, 0.18);
}

.meta-icon {
  display: grid;
  width: 40px;
  height: 40px;
  flex: none;
  place-items: center;
  border-radius: 8px;
  background: rgba(255, 255, 255, 0.11);
  color: #ffd1bd;
}

.visual-meta > div:last-child {
  display: flex;
  flex-direction: column;
}

.visual-meta strong {
  font-size: 14px;
  font-weight: 680;
}

.visual-meta span {
  margin-top: 3px;
  color: #aebfb7;
  font-size: 12px;
}

.form-panel {
  position: relative;
  display: flex;
  min-height: 100vh;
  align-items: center;
  justify-content: center;
  padding: 54px 48px 74px;
  background: #f7f7f3;
}

.form-wrap {
  width: 100%;
  max-width: 430px;
  animation: rise-in 0.55s cubic-bezier(0.22, 1, 0.36, 1) both;
}

.mobile-brand {
  display: none;
}

.form-wrap h2 {
  color: var(--ink);
  font-size: clamp(30px, 3vw, 39px);
  font-weight: 740;
  line-height: 1.2;
}

.form-subtitle {
  margin-top: 12px;
  color: var(--muted);
  font-size: 15px;
  line-height: 1.7;
}

.login-form {
  margin-top: 32px;
}

.login-form :deep(.el-form-item) {
  margin-bottom: 22px;
}

.login-form :deep(.el-form-item__label) {
  height: auto;
  margin-bottom: 8px;
  color: var(--ink-soft);
  font-size: 14px;
  font-weight: 680;
  line-height: 1.3;
}

.login-form :deep(.el-input__wrapper) {
  min-height: 48px;
  background: #fff;
}

.login-form :deep(.el-input__prefix) {
  color: #89968f;
}

.submit-button {
  width: 100%;
  min-height: 50px;
  margin-top: 4px;
  box-shadow: 0 8px 20px rgba(20, 107, 74, 0.2);
}

.submit-button :deep(span) {
  display: inline-flex;
  align-items: center;
  gap: 8px;
}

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

.copyright {
  position: absolute;
  bottom: 24px;
  color: var(--subtle);
  font-size: 12px;
}

@media (max-width: 1020px) {
  .login-page {
    grid-template-columns: minmax(410px, 0.9fr) minmax(430px, 1.1fr);
  }

  .visual-panel {
    padding: 30px 32px 34px;
  }

  .visual-copy h1 {
    font-size: 46px;
  }
}

@media (max-width: 820px) {
  .login-page {
    display: block;
    background: #f7f7f3;
  }

  .visual-panel {
    min-height: 280px;
    padding: 22px 20px 28px;
  }

  .visual-top {
    display: none;
  }

  .visual-copy {
    margin: auto 0;
    padding: 26px 0 8px;
  }

  .season-tag {
    margin-bottom: 13px;
    font-size: 12px;
  }

  .visual-copy h1 {
    font-size: 36px;
  }

  .visual-copy p {
    margin-top: 13px;
    font-size: 14px;
    line-height: 1.6;
  }

  .visual-meta {
    display: none;
  }

  .form-panel {
    min-height: auto;
    align-items: flex-start;
    padding: 28px 20px 60px;
  }

  .form-wrap {
    max-width: 480px;
  }

  .mobile-brand {
    display: flex;
    align-items: center;
    gap: 10px;
    margin-bottom: 34px;
  }

  .mobile-brand > div {
    display: flex;
    flex-direction: column;
  }

  .mobile-brand strong {
    color: var(--ink);
    font-size: 16px;
    line-height: 1.2;
  }

  .mobile-brand span:not(.brand-mark) {
    margin-top: 2px;
    color: var(--muted);
    font-size: 11px;
  }

  .form-wrap h2 {
    font-size: 29px;
  }

  .login-form {
    margin-top: 26px;
  }
}

@media (max-width: 420px) {
  .visual-panel {
    min-height: 252px;
  }

  .visual-copy h1 {
    font-size: 31px;
  }

  .form-panel {
    padding-top: 24px;
  }
}
</style>
