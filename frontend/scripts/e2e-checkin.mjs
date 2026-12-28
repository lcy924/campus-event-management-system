import { execFileSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chromium } from 'playwright-core'

const __dirname = dirname(fileURLToPath(import.meta.url))
const frontendDir = resolve(__dirname, '..')
const projectRoot = resolve(frontendDir, '..')
const screenshotDir = join(projectRoot, '.runtime', 'screenshots')
const baseUrl = process.env.E2E_BASE_URL || 'http://127.0.0.1:5173'
const apiUrl = process.env.E2E_API_URL || 'http://127.0.0.1:8080'
const runId = Date.now()
const activityTitle = `Day3 浏览器签到测试-${runId}`
const mysql = 'C:\\Program Files\\MySQL\\MySQL Server 5.7\\bin\\mysql.exe'
const consoleErrors = []
let checks = 0
let activityId = null

mkdirSync(screenshotDir, { recursive: true })

function readProjectEnv() {
  const content = readFileSync(join(projectRoot, '.env'), 'utf8')
  const values = {}
  for (const line of content.split(/\r?\n/)) {
    const trimmed = line.trim()
    if (!trimmed || trimmed.startsWith('#')) continue
    const index = trimmed.indexOf('=')
    if (index <= 0) continue
    values[trimmed.slice(0, index).trim()] = trimmed.slice(index + 1).trim()
  }
  return values
}

const projectEnv = readProjectEnv()

function runMySql(sql) {
  return execFileSync(
    mysql,
    [
      '--host=127.0.0.1',
      `--port=${projectEnv.MYSQL_PORT || '3307'}`,
      '--user=root',
      '--protocol=TCP',
      '--default-character-set=utf8mb4',
      '--database=campus_events',
      '--batch',
      '--skip-column-names',
    ],
    {
      input: sql,
      encoding: 'utf8',
      env: { ...process.env, MYSQL_PWD: projectEnv.MYSQL_ROOT_PASSWORD },
      stdio: ['pipe', 'pipe', 'pipe'],
    },
  )
}

function localDateTime(date) {
  const pad = (value) => String(value).padStart(2, '0')
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())} `
    + `${pad(date.getHours())}:${pad(date.getMinutes())}:${pad(date.getSeconds())}`
}

async function api(method, path, body, token) {
  const headers = { 'Content-Type': 'application/json' }
  if (token) headers.Authorization = `Bearer ${token}`
  const response = await fetch(`${apiUrl}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  })
  const text = await response.text()
  const json = text ? JSON.parse(text) : null
  return { status: response.status, json, text }
}

function browserPath() {
  const candidates = [
    process.env.E2E_BROWSER_PATH,
    'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  ].filter(Boolean)
  const found = candidates.find((candidate) => existsSync(candidate))
  if (!found) throw new Error('No Chrome or Edge executable found for Playwright.')
  return found
}

function assert(condition, message) {
  if (!condition) throw new Error(message)
  checks += 1
  console.log(`[PASS] ${message}`)
}

async function waitForText(locator, expected, message, timeout = 8000) {
  const deadline = Date.now() + timeout
  let actual = ''
  while (Date.now() < deadline) {
    actual = ((await locator.textContent().catch(() => '')) || '').trim()
    if (actual.includes(expected)) {
      assert(true, message)
      return
    }
    await new Promise((resolveWait) => setTimeout(resolveWait, 120))
  }
  throw new Error(`${message}; actual text: ${actual}`)
}

function attachErrorCapture(page, label) {
  page.on('pageerror', (error) => consoleErrors.push(`${label} pageerror: ${error.message}`))
  page.on('console', (message) => {
    if (message.type() === 'error') consoleErrors.push(`${label} console: ${message.text()}`)
  })
}

async function assertNoHorizontalOverflow(page, label) {
  const metrics = await page.evaluate(() => ({
    scrollWidth: document.documentElement.scrollWidth,
    innerWidth: window.innerWidth,
  }))
  assert(
    metrics.scrollWidth <= metrics.innerWidth + 1,
    `${label} has no horizontal overflow (${metrics.scrollWidth}/${metrics.innerWidth})`,
  )
}

async function takeScreenshot(page, name) {
  await page.waitForTimeout(700)
  const path = join(screenshotDir, name)
  await page.screenshot({ path, fullPage: true })
  console.log(`[SHOT] ${path}`)
}

async function prepareTestData() {
  const adminLogin = await api('POST', '/api/auth/login', {
    username: 'admin',
    password: 'Admin@123456',
  })
  if (adminLogin.status !== 200) throw new Error(`Admin login failed: ${adminLogin.text}`)
  const adminToken = adminLogin.json.data.token
  const studentLogin = await api('POST', '/api/auth/login', {
    username: 'student',
    password: 'Student@123456',
  })
  if (studentLogin.status !== 200) throw new Error(`Student login failed: ${studentLogin.text}`)

  const start = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000)
  start.setMinutes(0, 0, 0)
  const created = await api('POST', '/api/admin/activities', {
    title: activityTitle,
    category: '学术讲座',
    description: 'Day 3 浏览器端到端二维码签到、登录衔接与管理员签到名单测试活动。',
    location: '图书馆报告厅',
    startTime: localDateTime(start),
    endTime: localDateTime(new Date(start.getTime() + 2 * 60 * 60 * 1000)),
    registrationDeadline: localDateTime(new Date(start.getTime() - 24 * 60 * 60 * 1000)),
    capacity: 20,
    organizer: 'Day3 浏览器测试组',
  }, adminToken)
  if (created.status !== 200) throw new Error(`Create activity failed: ${created.text}`)
  activityId = Number(created.json.data.id)

  const published = await api('POST', `/api/admin/activities/${activityId}/publish`, undefined, adminToken)
  if (published.status !== 200) throw new Error(`Publish activity failed: ${published.text}`)
  const registered = await api(
    'POST',
    `/api/activities/${activityId}/registrations`,
    undefined,
    studentLogin.json.data.token,
  )
  if (registered.status !== 200) throw new Error(`Student registration failed: ${registered.text}`)

  runMySql(`
UPDATE activity
SET start_time = DATE_SUB(NOW(), INTERVAL 1 MINUTE),
    end_time = DATE_ADD(NOW(), INTERVAL 1 HOUR)
WHERE id = ${activityId};
`)
}

function cleanupTestData() {
  if (activityId === null) return
  runMySql(`
DELETE FROM checkin_session WHERE activity_id = ${activityId};
DELETE FROM registration WHERE activity_id = ${activityId};
DELETE FROM operation_log WHERE target_type = 'ACTIVITY' AND target_id = ${activityId};
DELETE FROM activity WHERE id = ${activityId};
`)
}

const browser = await chromium.launch({
  executablePath: browserPath(),
  headless: true,
  args: ['--disable-gpu', '--no-sandbox'],
})

try {
  await prepareTestData()

  const desktopContext = await browser.newContext({
    viewport: { width: 1440, height: 1000 },
    deviceScaleFactor: 1,
    locale: 'zh-CN',
  })
  const adminPage = await desktopContext.newPage()
  attachErrorCapture(adminPage, 'admin desktop')

  await adminPage.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await adminPage.getByRole('button', { name: /管理员入口/ }).click()
  await adminPage.waitForURL('**/admin/activities')
  const row = adminPage.locator('.activity-table .el-table__row')
    .filter({ hasText: activityTitle })
    .first()
  await row.waitFor()
  await row.getByRole('button', { name: `管理${activityTitle}的二维码签到` }).click()
  await adminPage.waitForURL(`**/admin/activities/${activityId}/check-in`)
  await waitForText(adminPage.locator('.control-copy h2'), '当前可以开启签到', 'Admin page is ready to open check-in')

  const openResponsePromise = adminPage.waitForResponse((response) =>
    response.url().endsWith(`/api/admin/activities/${activityId}/check-in/open`)
    && response.request().method() === 'POST',
  )
  await adminPage.getByRole('button', { name: '开启签到' }).click()
  const openResponse = await openResponsePromise
  const openPayload = await openResponse.json()
  assert(openResponse.status() === 200, 'Admin opens check-in through the browser')
  const qrContent = openPayload.data.qrContent
  assert(qrContent.includes('/check-in#t='), 'Admin response supplies a QR URL with an opaque token')
  await adminPage.locator('.qr-image-wrap img').waitFor()
  const qrDimensions = await adminPage.locator('.qr-image-wrap img').evaluate((image) => ({
    width: image.naturalWidth,
    height: image.naturalHeight,
  }))
  assert(qrDimensions.width === 360 && qrDimensions.height === 360, 'ZXing QR image renders at 360 by 360')
  await assertNoHorizontalOverflow(adminPage, 'Desktop admin check-in')
  await takeScreenshot(adminPage, 'day3-01-admin-qr-open.png')

  const mobileContext = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    locale: 'zh-CN',
  })
  const studentPage = await mobileContext.newPage()
  attachErrorCapture(studentPage, 'student mobile')
  await studentPage.goto(qrContent, { waitUntil: 'networkidle' })
  await studentPage.waitForURL(
    (url) => url.pathname === '/login' && url.searchParams.get('redirect') === '/check-in',
  )
  assert(
    !studentPage.url().includes('#t='),
    'Scanned credential is moved out of the browser address before login',
  )
  await studentPage.getByRole('button', { name: /学生入口/ }).click()
  await studentPage.waitForURL('**/check-in')
  await waitForText(studentPage.locator('.state-content h1'), '已完成活动签到', 'Logged-in student completes check-in after scanning')
  const tokenAfterSuccess = await studentPage.evaluate(() => sessionStorage.getItem('campus_events_checkin_token'))
  assert(tokenAfterSuccess === null, 'Temporary check-in token is removed after successful verification')
  await assertNoHorizontalOverflow(studentPage, 'Mobile student check-in result')
  await takeScreenshot(studentPage, 'day3-02-student-checkin-mobile.png')

  await studentPage.getByRole('button', { name: '查看我的活动' }).click()
  await studentPage.waitForURL('**/my-activities')
  const checkedCard = studentPage.locator('.record-card').filter({ hasText: activityTitle }).first()
  await checkedCard.waitFor()
  await waitForText(checkedCard.locator('.status-pill'), '已签到', 'My activities shows the persisted CHECKED_IN status')
  await waitForText(checkedCard.locator('.record-time'), '签到时间', 'My activities shows the check-in timestamp label')
  assert(
    (await checkedCard.getByRole('button', { name: '取消报名' }).count()) === 0,
    'Checked-in student can no longer cancel registration from my activities',
  )
  await assertNoHorizontalOverflow(studentPage, 'Mobile checked-in my activities')
  await takeScreenshot(studentPage, 'day3-03-my-activities-mobile.png')

  await adminPage.reload({ waitUntil: 'networkidle' })
  await waitForText(adminPage.locator('.state-pill'), '签到开放中', 'Admin reload preserves the active session state')
  await waitForText(adminPage.locator('.qr-empty'), '二维码仅在生成时展示', 'Admin reload does not recover a plaintext QR')
  await waitForText(adminPage.locator('.metric-tile').first(), '100.0', 'Admin check-in rate updates to 100 percent')
  const checkedRow = adminPage.locator('.checkin-admin-page .el-table__row')
    .filter({ hasText: '林同学' })
    .first()
  await checkedRow.waitFor()
  await waitForText(checkedRow.locator('.time-cell.strong'), '月', 'Admin checked-in roster displays the check-in time')
  await assertNoHorizontalOverflow(adminPage, 'Desktop admin checked-in roster')
  await takeScreenshot(adminPage, 'day3-04-admin-checked-roster.png')

  const mobileAdminContext = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    locale: 'zh-CN',
  })
  const mobileAdmin = await mobileAdminContext.newPage()
  attachErrorCapture(mobileAdmin, 'admin mobile')
  await mobileAdmin.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await mobileAdmin.getByRole('button', { name: /管理员入口/ }).click()
  await mobileAdmin.waitForURL('**/admin/activities')
  await mobileAdmin.goto(`${baseUrl}/admin/activities/${activityId}/check-in`, { waitUntil: 'networkidle' })
  await waitForText(mobileAdmin.locator('.state-pill'), '签到开放中', 'Mobile admin check-in page loads the current state')
  await assertNoHorizontalOverflow(mobileAdmin, 'Mobile admin check-in')
  await takeScreenshot(mobileAdmin, 'day3-05-admin-checkin-mobile.png')

  assert(consoleErrors.length === 0, `Browser console has no errors (${consoleErrors.length})`)
  if (consoleErrors.length) throw new Error(consoleErrors.join('\n'))

  console.log('')
  console.log(`Day 3 browser E2E completed: ${checks} checks passed. Activity: ${activityTitle}`)
} finally {
  await browser.close()
  try {
    cleanupTestData()
    console.log('Day 3 browser test data was cleaned from MySQL.')
  } catch (error) {
    console.warn(`Day 3 browser cleanup failed: ${error}`)
  }
}
