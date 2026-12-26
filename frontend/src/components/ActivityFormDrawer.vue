<script setup lang="ts">
import { computed, nextTick, reactive, ref, watch } from 'vue'
import { ElMessage } from 'element-plus'
import type { FormInstance, FormRules } from 'element-plus'
import { CalendarClock, MapPin, Save, Users } from 'lucide-vue-next'
import dayjs from 'dayjs'
import { createActivity, updateActivity } from '../api/activities'
import { getApiErrorMessage } from '../api/http'
import type { Activity, ActivityPayload } from '../types'
import { categoryNames } from '../utils/activity'

const props = defineProps<{
  modelValue: boolean
  activity: Activity | null
}>()

const emit = defineEmits<{
  (event: 'update:modelValue', value: boolean): void
  (event: 'saved', value: Activity): void
}>()

const formRef = ref<FormInstance>()
const submitting = ref(false)
const form = reactive<ActivityPayload>(createDefaultForm())

const visible = computed({
  get: () => props.modelValue,
  set: (value: boolean) => emit('update:modelValue', value),
})

const isEdit = computed(() => Boolean(props.activity))
const drawerTitle = computed(() => (isEdit.value ? '编辑活动草稿' : '新建活动'))

const rules: FormRules = {
  title: [
    { required: true, message: '请输入活动标题', trigger: 'blur' },
    { min: 2, max: 120, message: '活动标题长度需在 2-120 个字符之间', trigger: 'blur' },
  ],
  category: [{ required: true, message: '请选择活动分类', trigger: 'change' }],
  organizer: [
    { required: true, message: '请输入主办方', trigger: 'blur' },
    { max: 100, message: '主办方不能超过 100 个字符', trigger: 'blur' },
  ],
  location: [
    { required: true, message: '请输入活动地点', trigger: 'blur' },
    { max: 160, message: '活动地点不能超过 160 个字符', trigger: 'blur' },
  ],
  capacity: [{ required: true, message: '请输入活动容量', trigger: 'change' }],
  description: [
    { required: true, message: '请输入活动介绍', trigger: 'blur' },
    { max: 2000, message: '活动介绍不能超过 2000 个字符', trigger: 'blur' },
  ],
  startTime: [{ required: true, message: '请选择活动开始时间', trigger: 'change' }],
  endTime: [{ required: true, message: '请选择活动结束时间', trigger: 'change' }],
  registrationDeadline: [{ required: true, message: '请选择报名截止时间', trigger: 'change' }],
}

function createDefaultForm(): ActivityPayload {
  const start = dayjs().add(7, 'day').hour(14).minute(0).second(0).millisecond(0)
  const deadline = start.subtract(2, 'day').hour(18).minute(0).second(0)
  return {
    title: '',
    category: '学术讲座',
    description: '',
    location: '',
    startTime: start.format('YYYY-MM-DD HH:mm:ss'),
    endTime: start.add(2, 'hour').format('YYYY-MM-DD HH:mm:ss'),
    registrationDeadline: deadline.format('YYYY-MM-DD HH:mm:ss'),
    capacity: 100,
    organizer: '',
  }
}

function fillForm() {
  if (props.activity) {
    Object.assign(form, {
      title: props.activity.title,
      category: props.activity.category,
      description: props.activity.description,
      location: props.activity.location,
      startTime: props.activity.startTime,
      endTime: props.activity.endTime,
      registrationDeadline: props.activity.registrationDeadline,
      capacity: props.activity.capacity,
      organizer: props.activity.organizer,
    })
  } else {
    Object.assign(form, createDefaultForm())
  }
  nextTick(() => formRef.value?.clearValidate())
}

watch(
  () => props.modelValue,
  (open) => {
    if (open) {
      fillForm()
    }
  },
)

function disablePastDate(date: Date): boolean {
  return dayjs(date).isBefore(dayjs().startOf('day'))
}

function closeDrawer() {
  if (!submitting.value) {
    visible.value = false
  }
}

function beforeClose(done: () => void) {
  if (!submitting.value) {
    done()
  }
}

function validateSchedule(): boolean {
  const start = dayjs(form.startTime)
  const end = dayjs(form.endTime)
  const deadline = dayjs(form.registrationDeadline)
  const now = dayjs()

  if (!start.isValid() || !end.isValid() || !deadline.isValid()) {
    ElMessage.warning('请选择完整且有效的活动时间')
    return false
  }
  if (!start.isAfter(now)) {
    ElMessage.warning('活动开始时间需晚于当前时间')
    return false
  }
  if (!end.isAfter(start)) {
    ElMessage.warning('活动结束时间必须晚于开始时间')
    return false
  }
  if (deadline.isAfter(start)) {
    ElMessage.warning('报名截止时间不得晚于活动开始时间')
    return false
  }
  if (!deadline.isAfter(now)) {
    ElMessage.warning('报名截止时间需晚于当前时间')
    return false
  }
  return true
}

async function submit() {
  if (!formRef.value || submitting.value) {
    return
  }
  const valid = await formRef.value.validate().catch(() => false)
  if (!valid || !validateSchedule()) {
    return
  }

  submitting.value = true
  try {
    const payload: ActivityPayload = {
      title: form.title.trim(),
      category: form.category.trim(),
      description: form.description.trim(),
      location: form.location.trim(),
      startTime: form.startTime,
      endTime: form.endTime,
      registrationDeadline: form.registrationDeadline,
      capacity: form.capacity,
      organizer: form.organizer.trim(),
    }
    const saved = props.activity
      ? await updateActivity(props.activity.id, payload)
      : await createActivity(payload)
    ElMessage.success(props.activity ? '活动草稿已更新' : '活动草稿已创建')
    emit('saved', saved)
    visible.value = false
  } catch (error) {
    ElMessage.error(getApiErrorMessage(error, '保存活动失败'))
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <el-drawer
    v-model="visible"
    :title="drawerTitle"
    size="560px"
    :close-on-click-modal="!submitting"
    :before-close="beforeClose"
  >
    <el-form
      ref="formRef"
      class="activity-form"
      :model="form"
      :rules="rules"
      label-position="top"
      @submit.prevent="submit"
    >
      <el-form-item label="活动标题" prop="title">
        <el-input
          v-model="form.title"
          maxlength="120"
          show-word-limit
          placeholder="例如：人工智能与校园生活主题讲座"
          clearable
        />
      </el-form-item>

      <div class="form-row">
        <el-form-item label="活动分类" prop="category">
          <el-select v-model="form.category" placeholder="请选择分类" style="width: 100%">
            <el-option v-for="category in categoryNames" :key="category" :label="category" :value="category" />
          </el-select>
        </el-form-item>

        <el-form-item label="主办方" prop="organizer">
          <el-input
            v-model="form.organizer"
            maxlength="100"
            placeholder="例如：校学生会"
            clearable
          />
        </el-form-item>
      </div>

      <div class="form-row">
        <el-form-item label="活动地点" prop="location">
          <el-input
            v-model="form.location"
            maxlength="160"
            placeholder="例如：图书馆报告厅"
            clearable
          >
            <template #prefix>
              <MapPin :size="17" />
            </template>
          </el-input>
        </el-form-item>

        <el-form-item label="活动容量" prop="capacity">
          <el-input-number
            v-model="form.capacity"
            :min="1"
            :max="5000"
            :step="10"
            controls-position="right"
            style="width: 100%"
          />
        </el-form-item>
      </div>

      <el-form-item label="活动介绍" prop="description">
        <el-input
          v-model="form.description"
          type="textarea"
          :rows="5"
          maxlength="2000"
          show-word-limit
          resize="none"
          placeholder="介绍活动内容、参与方式和注意事项"
        />
      </el-form-item>

      <section class="schedule-panel">
        <div class="schedule-heading">
          <span class="schedule-icon">
            <CalendarClock :size="19" />
          </span>
          <div>
            <strong>时间安排</strong>
            <small>活动开始、结束与报名截止</small>
          </div>
        </div>

        <el-form-item label="活动开始时间" prop="startTime">
          <el-date-picker
            v-model="form.startTime"
            type="datetime"
            format="YYYY-MM-DD HH:mm"
            value-format="YYYY-MM-DD HH:mm:ss"
            placeholder="选择开始时间"
            :disabled-date="disablePastDate"
            style="width: 100%"
          />
        </el-form-item>

        <div class="form-row">
          <el-form-item label="活动结束时间" prop="endTime">
            <el-date-picker
              v-model="form.endTime"
              type="datetime"
              format="YYYY-MM-DD HH:mm"
              value-format="YYYY-MM-DD HH:mm:ss"
              placeholder="选择结束时间"
              :disabled-date="disablePastDate"
              style="width: 100%"
            />
          </el-form-item>

          <el-form-item label="报名截止时间" prop="registrationDeadline">
            <el-date-picker
              v-model="form.registrationDeadline"
              type="datetime"
              format="YYYY-MM-DD HH:mm"
              value-format="YYYY-MM-DD HH:mm:ss"
              placeholder="选择截止时间"
              :disabled-date="disablePastDate"
              style="width: 100%"
            />
          </el-form-item>
        </div>
      </section>
    </el-form>

    <template #footer>
      <div class="drawer-footer">
        <span class="capacity-reminder">
          <Users :size="15" />
          最多 5000 人
        </span>
        <div class="footer-actions">
          <el-button :disabled="submitting" @click="closeDrawer">取消</el-button>
          <el-button type="primary" :loading="submitting" :icon="Save" @click="submit">
            {{ isEdit ? '保存修改' : '创建草稿' }}
          </el-button>
        </div>
      </div>
    </template>
  </el-drawer>
</template>

<style scoped>
.activity-form :deep(.el-form-item) {
  margin-bottom: 19px;
}

.activity-form :deep(.el-form-item__label) {
  height: auto;
  margin-bottom: 7px;
  color: var(--ink-soft);
  font-size: 13px;
  font-weight: 680;
  line-height: 1.35;
}

.activity-form :deep(.el-input__prefix) {
  color: #8a9690;
}

.form-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 14px;
}

.schedule-panel {
  margin-top: 4px;
  padding: 17px 16px 0;
  border: 1px solid var(--line);
  border-radius: 8px;
  background: var(--surface-soft);
}

.schedule-heading {
  display: flex;
  align-items: center;
  gap: 10px;
  margin-bottom: 16px;
}

.schedule-icon {
  display: grid;
  width: 36px;
  height: 36px;
  flex: none;
  place-items: center;
  border-radius: 7px;
  background: var(--brand-soft);
  color: var(--brand);
}

.schedule-heading > div {
  display: flex;
  flex-direction: column;
}

.schedule-heading strong {
  color: var(--ink);
  font-size: 14px;
  font-weight: 720;
}

.schedule-heading small {
  margin-top: 2px;
  color: var(--muted);
  font-size: 11px;
}

.drawer-footer {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 14px;
}

.capacity-reminder {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  color: var(--muted);
  font-size: 12px;
  font-weight: 630;
}

.footer-actions {
  display: flex;
  gap: 8px;
}

@media (max-width: 520px) {
  .form-row {
    grid-template-columns: 1fr;
    gap: 0;
  }

  .drawer-footer {
    align-items: stretch;
    flex-direction: column;
  }

  .capacity-reminder {
    display: none;
  }

  .footer-actions {
    display: grid;
    grid-template-columns: 1fr 1.4fr;
  }
}
</style>
