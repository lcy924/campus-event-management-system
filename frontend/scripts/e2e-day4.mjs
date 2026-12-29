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
const activityTitle = `Day4 仪表盘浏览器联调-${runId}`
const formalUsername = `day4e2e_${runId}`
const formalName = 'Day4正式学生'
const passwordHash = '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS'
const mysql = 'C:\\Program Files\\MySQL\\MySQL Server 5.7\\bin\\mysql.exe'
const consoleErrors = []
let checks = 0
let activityId = null
let formalToken = null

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

function sqlString(value) {
  return `'${String(value).replaceAll('\\', '\\\\').replaceAll("'", "\\'")}'`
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

async function waitForText(locator, expected, message, timeout = 10000) {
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

async function takeScreenshot(page, name, fullPage = true) {
  await page.waitForTimeout(900)
  const path = join(screenshotDir, name)
  await page.screenshot({ path, fullPage })
  console.log(`[SHOT] ${path}`)
}

async function chartPaintStats(page) {
  return page.locator('.echart-root').evaluateAll((roots) => roots.map((root) => {
    const canvas = root.querySelector('canvas')
    if (!canvas) return { width: 0, height: 0, painted: 0 }
    const context = canvas.getContext('2d')
    const pixels = context.getImageData(0, 0, canvas.width, canvas.height).data
    let painted = 0
    for (let index = 3; index < pixels.length; index += 24) {
      if (pixels[index] > 0) painted += 1
    }
    return { width: canvas.width, height: canvas.height, painted }
  }))
}

async function prepareTestData() {
  const adminLogin = await api('POST', '/api/auth/login', {
    username: 'admin',
    password: 'Admin@123456',
  })
  if (adminLogin.status !== 200) throw new Error(`Admin login failed: ${adminLogin.text}`)
  const adminToken = adminLogin.json.data.token

  const start = new Date(Date.now() + 2 * 24 * 60 * 60 * 1000)
  start.setMinutes(0, 0, 0)
  const created = await api('POST', '/api/admin/activities', {
    title: activityTitle,
    category: '创新创业',
    description: '第 4 天浏览器端到端测试活动，用于验证仪表盘、名单、候补、日志和学生详情页。',
    location: '创新实践中心 402',
    startTime: localDateTime(start),
    endTime: localDateTime(new Date(start.getTime() + 2 * 60 * 60 * 1000)),
    registrationDeadline: localDateTime(new Date(start.getTime() - 24 * 60 * 60 * 1000)),
    capacity: 1,
    organizer: 'Day4 浏览器测试组',
  }, adminToken)
  if (created.status !== 200) throw new Error(`Create activity failed: ${created.text}`)
  activityId = Number(created.json.data.id)

  const published = await api('POST', `/api/admin/activities/${activityId}/publish`, undefined, adminToken)
  if (published.status !== 200) throw new Error(`Publish activity failed: ${published.text}`)

  runMySql(`
INSERT INTO app_user (username, password_hash, real_name, role, enabled)
VALUES (
  ${sqlString(formalUsername)},
  ${sqlString(passwordHash)},
  ${sqlString(formalName)},
  'STUDENT',
  1
);
`)
  const formalLogin = await api('POST', '/api/auth/login', {
    username: formalUsername,
    password: 'Student@123456',
  })
  if (formalLogin.status !== 200) throw new Error(`Formal student login failed: ${formalLogin.text}`)
  formalToken = formalLogin.json.data.token

  const formalRegistration = await api(
    'POST',
    `/api/activities/${activityId}/registrations`,
    undefined,
    formalToken,
  )
  if (formalRegistration.status !== 200) throw new Error(`Formal registration failed: ${formalRegistration.text}`)

  const studentLogin = await api('POST', '/api/auth/login', {
    username: 'student',
    password: 'Student@123456',
  })
  if (studentLogin.status !== 200) throw new Error(`Student login failed: ${studentLogin.text}`)
  const waitlistRegistration = await api(
    'POST',
    `/api/activities/${activityId}/registrations`,
    undefined,
    studentLogin.json.data.token,
  )
  if (waitlistRegistration.status !== 200) throw new Error(`Waitlist registration failed: ${waitlistRegistration.text}`)

  runMySql(`
UPDATE activity
SET start_time = DATE_SUB(NOW(), INTERVAL 1 MINUTE),
    end_time = DATE_ADD(NOW(), INTERVAL 1 HOUR)
WHERE id = ${activityId};
`)
  const opened = await api('POST', `/api/admin/activities/${activityId}/check-in/open`, undefined, adminToken)
  if (opened.status !== 200) throw new Error(`Open check-in failed: ${opened.text}`)
  const match = String(opened.json.data.qrContent).match(/#t=([A-Za-z0-9_-]{43})$/)
  if (!match) throw new Error('Check-in token was not present in the QR content.')
  const checkedIn = await api('POST', '/api/check-ins', { token: match[1] }, formalToken)
  if (checkedIn.status !== 200) throw new Error(`Formal student check-in failed: ${checkedIn.text}`)
}

function cleanupTestData() {
  if (activityId !== null) {
    runMySql(`
DELETE FROM checkin_session WHERE activity_id = ${activityId};
DELETE FROM registration WHERE activity_id = ${activityId};
DELETE FROM operation_log WHERE target_type = 'ACTIVITY' AND target_id = ${activityId};
DELETE FROM activity WHERE id = ${activityId};
`)
  }
  runMySql(`DELETE FROM app_user WHERE username = ${sqlString(formalUsername)};`)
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
  await adminPage.getByRole('link', { name: '数据仪表盘' }).click()
  const dashboardResponsePromise = adminPage.waitForResponse((response) =>
    response.url().endsWith('/api/admin/dashboard') && response.request().method() === 'GET',
  )
  await adminPage.waitForURL('**/admin/dashboard')
  const dashboardResponse = await dashboardResponsePromise
  const dashboard = (await dashboardResponse.json()).data
  assert(dashboardResponse.status() === 200, 'Dashboard loads statistics from the backend API')
  await waitForText(adminPage.locator('.metric-grid'), String(dashboard.formalRegistrationCount), 'Formal registration metric displays the backend value')
  await waitForText(adminPage.locator('.metric-grid'), `${dashboard.registrationRate.toFixed(1)}`, 'Registration rate displays the backend rate')
  await adminPage.waitForTimeout(1100)
  const stats = await chartPaintStats(adminPage)
  assert(stats.length === 3, 'Dashboard renders category, status and hot-ranking ECharts instances')
  assert(stats.every((item) => item.width > 250 && item.height > 250 && item.painted > 20), 'All three ECharts canvases contain painted content')
  await assertNoHorizontalOverflow(adminPage, 'Desktop dashboard')
  await takeScreenshot(adminPage, 'day4-01-admin-dashboard-desktop.png')

  await adminPage.getByRole('link', { name: '操作日志' }).click()
  await adminPage.waitForURL('**/admin/logs')
  await adminPage.locator('.log-row').filter({ hasText: activityTitle }).first().waitFor()
  await waitForText(adminPage.locator('.log-panel'), '创建活动', 'Operation logs show the fixture creation action')
  assert((await adminPage.locator('.log-row').count()) >= 3, 'Operation logs render custom audit rows instead of a default table')
  await assertNoHorizontalOverflow(adminPage, 'Desktop operation logs')
  await takeScreenshot(adminPage, 'day4-02-admin-logs-desktop.png')

  await adminPage.goto(`${baseUrl}/admin/registrations?activityId=${activityId}`, { waitUntil: 'networkidle' })
  await adminPage.locator('.status-tab').filter({ hasText: '已签到' }).click()
  const formalRow = adminPage.locator('.roster-row').filter({ hasText: formalName }).first()
  await formalRow.waitFor()
  await waitForText(formalRow.locator('.status-pill'), '已签到', 'Registration roster distinguishes checked-in formal students')
  assert((await adminPage.locator('.registration-table').count()) === 0, 'Registration roster uses the custom non-table layout')
  await assertNoHorizontalOverflow(adminPage, 'Desktop registration roster')
  await takeScreenshot(adminPage, 'day4-03-admin-registrations-desktop.png')

  await adminPage.goto(`${baseUrl}/admin/waitlist?activityId=${activityId}`, { waitUntil: 'networkidle' })
  const waitlistRow = adminPage.locator('.roster-row').filter({ hasText: '林同学' }).first()
  await waitlistRow.waitFor()
  await waitForText(waitlistRow, '候补中', 'Standalone waitlist page shows the queued student')
  await waitForText(waitlistRow.locator('.queue-rank'), '1', 'Waitlist queue displays backend-ordered rank one')
  await assertNoHorizontalOverflow(adminPage, 'Desktop waitlist')
  await takeScreenshot(adminPage, 'day4-04-admin-waitlist-desktop.png')

  await adminPage.goto(`${baseUrl}/admin/checkin`, { waitUntil: 'networkidle' })
  const hubCard = adminPage.locator('.checkin-card').filter({ hasText: activityTitle }).first()
  await hubCard.waitFor()
  await waitForText(hubCard, '签到中', 'Check-in hub shows the live session state from backend')
  await waitForText(hubCard, '100.0', 'Check-in hub displays backend check-in rate')
  await assertNoHorizontalOverflow(adminPage, 'Desktop check-in hub')
  await takeScreenshot(adminPage, 'day4-05-admin-checkin-hub-desktop.png')

  const studentContext = await browser.newContext({
    viewport: { width: 1440, height: 1000 },
    deviceScaleFactor: 1,
    locale: 'zh-CN',
  })
  const studentPage = await studentContext.newPage()
  attachErrorCapture(studentPage, 'student desktop')
  await studentPage.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await studentPage.getByRole('button', { name: /学生入口/ }).click()
  await studentPage.waitForURL('**/activities')
  await studentPage.locator('.activity-card').first().waitFor()
  const heroBackground = await studentPage.locator('.hall-hero').evaluate((element) => getComputedStyle(element).backgroundImage)
  assert(heroBackground.includes('url('), 'Activity hall welcome section uses a real bitmap background')
  await assertNoHorizontalOverflow(studentPage, 'Desktop polished activity hall')
  await takeScreenshot(studentPage, 'day4-06-student-hall-desktop.png')

  await studentPage.goto(`${baseUrl}/activities/${activityId}`, { waitUntil: 'networkidle' })
  await studentPage.locator('.registration-panel').waitFor()
  await waitForText(studentPage.locator('.registration-copy h2'), '正在候补', 'Student detail shows the live waitlisted state')
  await waitForText(studentPage.locator('.journey-strip'), '候补 1 人', 'Detail journey strip shows the backend waitlist count')
  await assertNoHorizontalOverflow(studentPage, 'Desktop polished activity detail')
  await takeScreenshot(studentPage, 'day4-07-student-detail-waitlist-desktop.png')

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
  await mobileAdmin.goto(`${baseUrl}/admin/dashboard`, { waitUntil: 'networkidle' })
  await mobileAdmin.locator('.metric-grid').waitFor()
  await mobileAdmin.waitForTimeout(1000)
  const mobileStats = await chartPaintStats(mobileAdmin)
  assert(mobileStats.length === 3 && mobileStats.every((item) => item.painted > 20), 'Mobile dashboard ECharts canvases remain rendered')
  await assertNoHorizontalOverflow(mobileAdmin, 'Mobile dashboard')
  await takeScreenshot(mobileAdmin, 'day4-08-admin-dashboard-mobile.png')

  const mobileStudentContext = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    locale: 'zh-CN',
  })
  const mobileStudent = await mobileStudentContext.newPage()
  attachErrorCapture(mobileStudent, 'student mobile')
  await mobileStudent.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await mobileStudent.getByRole('button', { name: /学生入口/ }).click()
  await mobileStudent.waitForURL('**/activities')
  await mobileStudent.locator('.activity-card').first().waitFor()
  await assertNoHorizontalOverflow(mobileStudent, 'Mobile polished activity hall')
  await takeScreenshot(mobileStudent, 'day4-09-student-hall-mobile.png')

  await mobileStudent.goto(`${baseUrl}/activities/${activityId}`, { waitUntil: 'networkidle' })
  await mobileStudent.locator('.registration-panel').waitFor()
  await waitForText(mobileStudent.locator('.registration-copy h2'), '正在候补', 'Mobile detail shows the waitlisted state')
  await assertNoHorizontalOverflow(mobileStudent, 'Mobile polished activity detail')
  await takeScreenshot(mobileStudent, 'day4-10-student-detail-mobile.png')

  assert(consoleErrors.length === 0, `Browser console has no errors (${consoleErrors.length})`)
  if (consoleErrors.length) throw new Error(consoleErrors.join('\n'))

  console.log('')
  console.log(`Day 4 browser E2E completed: ${checks} checks passed. Activity: ${activityTitle}`)
} finally {
  await browser.close()
  try {
    cleanupTestData()
    console.log('Day 4 browser test data was cleaned from MySQL.')
  } catch (error) {
    console.warn(`Day 4 browser cleanup failed: ${error}`)
  }
}
