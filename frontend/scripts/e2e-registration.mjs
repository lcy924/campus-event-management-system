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
const activityTitle = `Day2 浏览器报名测试-${runId}`
const waitStudentUsername = `e2ewait_${runId}`
const waitStudentName = 'E2E候补同学'
const studentPasswordHash = '$2a$10$ah9a3u29UOceTnH0PGS0juc6XSWHM5cs7iHdt8sOL2vjuj.r302NS'
const mysql = 'C:\\Program Files\\MySQL\\MySQL Server 5.7\\bin\\mysql.exe'
const consoleErrors = []
let checks = 0
let activityId = null
let waitStudentToken = null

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
      env: {
        ...process.env,
        MYSQL_PWD: projectEnv.MYSQL_ROOT_PASSWORD,
      },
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
  if (!found) {
    throw new Error('No Chrome or Edge executable found for Playwright.')
  }
  return found
}

function assert(condition, message) {
  if (!condition) {
    throw new Error(message)
  }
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
    if (message.type() === 'error') {
      consoleErrors.push(`${label} console: ${message.text()}`)
    }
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

async function prepareTestData() {
  const adminLogin = await api('POST', '/api/auth/login', {
    username: 'admin',
    password: 'Admin@123456',
  })
  if (adminLogin.status !== 200) {
    throw new Error(`Admin API login failed: ${adminLogin.text}`)
  }
  const adminToken = adminLogin.json.data.token
  const start = new Date(Date.now() + 3 * 24 * 60 * 60 * 1000)
  start.setMinutes(0, 0, 0)
  const end = new Date(start.getTime() + 2 * 60 * 60 * 1000)
  const deadline = new Date(start.getTime() - 24 * 60 * 60 * 1000)
  const created = await api('POST', '/api/admin/activities', {
    title: activityTitle,
    category: '社团活动',
    description: 'Day 2 浏览器端到端报名、候补、取消与管理员名单测试活动。',
    location: '大学生活动中心 208',
    startTime: localDateTime(start),
    endTime: localDateTime(end),
    registrationDeadline: localDateTime(deadline),
    capacity: 1,
    organizer: 'Day2 浏览器测试组',
  }, adminToken)
  if (created.status !== 200) {
    throw new Error(`Create activity failed: ${created.text}`)
  }
  activityId = Number(created.json.data.id)
  const published = await api('POST', `/api/admin/activities/${activityId}/publish`, undefined, adminToken)
  if (published.status !== 200) {
    throw new Error(`Publish activity failed: ${published.text}`)
  }

  runMySql(`
INSERT INTO app_user (username, password_hash, real_name, role, enabled)
VALUES (
  ${sqlString(waitStudentUsername)},
  ${sqlString(studentPasswordHash)},
  ${sqlString(waitStudentName)},
  'STUDENT',
  1
);
`)
  const waitLogin = await api('POST', '/api/auth/login', {
    username: waitStudentUsername,
    password: 'Student@123456',
  })
  if (waitLogin.status !== 200) {
    throw new Error(`Waitlist student login failed: ${waitLogin.text}`)
  }
  waitStudentToken = waitLogin.json.data.token
}

function cleanupTestData() {
  if (activityId !== null) {
    runMySql(`
DELETE FROM registration WHERE activity_id = ${activityId};
DELETE FROM operation_log WHERE target_type = 'ACTIVITY' AND target_id = ${activityId};
DELETE FROM activity WHERE id = ${activityId};
`)
  }
  runMySql(`DELETE FROM app_user WHERE username = ${sqlString(waitStudentUsername)};`)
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
  const page = await desktopContext.newPage()
  attachErrorCapture(page, 'desktop')

  await page.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await page.getByRole('button', { name: /学生入口/ }).click()
  await page.waitForURL('**/activities')

  await page.goto(`${baseUrl}/activities/${activityId}`, { waitUntil: 'networkidle' })
  await page.locator('.registration-panel').waitFor()
  await waitForText(
    page.locator('.registration-copy h2'),
    '当前可报名',
    'Student detail shows that registration is available',
  )
  await waitForText(
    page.locator('.quota-meta'),
    '剩余 1 个',
    'Detail quota panel shows the available place before registration',
  )
  await page.getByRole('button', { name: '立即报名' }).click()
  await waitForText(
    page.locator('.registration-copy h2'),
    '已正式报名',
    'Browser registration changes the student state to REGISTERED',
  )
  await waitForText(page.locator('.quota-heading'), '1/1', 'Registration fills the only formal place')
  const waitRegistration = await api(
    'POST',
    `/api/activities/${activityId}/registrations`,
    undefined,
    waitStudentToken,
  )
  assert(
    waitRegistration.status === 200 && waitRegistration.json.data.myStatus === 'WAITLISTED',
    'Second student enters the waitlist after the browser user fills the only place',
  )
  await assertNoHorizontalOverflow(page, 'Desktop registered detail')
  await takeScreenshot(page, 'day2-01-detail-registered-desktop.png')

  await page.getByRole('link', { name: '我的活动' }).click()
  await page.waitForURL('**/my-activities')
  await page.locator('.record-card').first().waitFor()
  const myCard = page.locator('.record-card').filter({ hasText: activityTitle }).first()
  await myCard.waitFor()
  await waitForText(myCard.locator('.status-pill'), '正式报名', 'My activities shows the REGISTERED state')
  await assertNoHorizontalOverflow(page, 'Desktop my activities')
  await takeScreenshot(page, 'day2-02-my-activities-registered.png')

  await myCard.getByRole('button', { name: '取消报名' }).click()
  await page.locator('.el-message-box').getByRole('button', { name: '确认取消' }).click()
  await page.locator('.el-message--success').last().waitFor()
  await waitForText(myCard.locator('.status-pill'), '已取消', 'Cancelling from my activities changes the visible state')

  await myCard.getByRole('button', { name: '重新报名' }).click()
  await page.waitForURL(`**/activities/${activityId}`)
  await page.locator('.registration-panel').waitFor()
  await waitForText(
    page.locator('.registration-copy h2'),
    '报名已取消',
    'Detail shows the CANCELLED state before re-registration',
  )
  await waitForText(
    page.locator('.quota-meta'),
    '剩余 0 个',
    'Automatic promotion refilled the only place before re-registration',
  )
  await page.getByRole('button', { name: '重新加入候补' }).click()
  await waitForText(
    page.locator('.registration-copy h2'),
    '正在候补',
    'Re-registration enters the waitlist when the activity is full',
  )
  await assertNoHorizontalOverflow(page, 'Desktop waitlisted detail')
  await takeScreenshot(page, 'day2-03-detail-waitlisted-desktop.png')

  await page.getByRole('link', { name: '我的活动' }).click()
  await page.waitForURL('**/my-activities')
  await page.locator('.record-card').first().waitFor()
  const waitCard = page.locator('.record-card').filter({ hasText: activityTitle }).first()
  await waitForText(waitCard.locator('.status-pill'), '候补中', 'My activities shows the WAITLISTED state')
  await page.locator('.status-tab').filter({ hasText: '候补中' }).click()
  await page.waitForTimeout(350)
  assert((await page.locator('.record-card').count()) >= 1, 'My activities status filter keeps the waitlisted activity')
  await takeScreenshot(page, 'day2-04-my-activities-waitlist.png')

  await page.getByRole('button', { name: '退出登录' }).click()
  await page.waitForURL('**/login')
  await page.getByRole('button', { name: /管理员入口/ }).click()
  await page.waitForURL('**/admin/activities')
  await page.locator('.activity-table .el-table__row').first().waitFor()
  const adminActivityRow = page.locator('.activity-table .el-table__row')
    .filter({ hasText: activityTitle })
    .first()
  await adminActivityRow.waitFor()
  await adminActivityRow
    .getByRole('button', { name: `查看${activityTitle}的报名名单` })
    .click()
  await page.waitForURL(`**/admin/activities/${activityId}/registrations`)
  await page.locator('.registration-table .el-table__row').first().waitFor()
  const formalRow = page.locator('.registration-table .el-table__row').filter({ hasText: waitStudentName }).first()
  await waitForText(formalRow.locator('.status-pill'), '正式报名', 'Admin formal list shows the promoted student')
  await assertNoHorizontalOverflow(page, 'Desktop admin registration list')
  await takeScreenshot(page, 'day2-05-admin-registrations-desktop.png')

  await page.locator('.list-tab').filter({ hasText: '候补名单' }).click()
  await page.waitForTimeout(400)
  const waitlistRow = page.locator('.registration-table .el-table__row').filter({ hasText: '林同学' }).first()
  await waitlistRow.waitFor()
  await waitForText(waitlistRow.locator('.status-pill'), '候补中', 'Admin waitlist tab shows the waitlisted student')
  await assertNoHorizontalOverflow(page, 'Desktop admin waitlist tab')
  await takeScreenshot(page, 'day2-06-admin-waitlist-desktop.png')

  const mobileContext = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    locale: 'zh-CN',
  })
  const mobilePage = await mobileContext.newPage()
  attachErrorCapture(mobilePage, 'mobile')
  await mobilePage.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await mobilePage.getByRole('button', { name: /学生入口/ }).click()
  await mobilePage.waitForURL('**/activities')
  await mobilePage.goto(`${baseUrl}/activities/${activityId}`, { waitUntil: 'networkidle' })
  await mobilePage.locator('.registration-panel').waitFor()
  await waitForText(
    mobilePage.locator('.registration-copy h2'),
    '正在候补',
    'Mobile detail shows the current waitlisted state',
  )
  await assertNoHorizontalOverflow(mobilePage, 'Mobile registration detail')
  await takeScreenshot(mobilePage, 'day2-07-detail-mobile.png')

  await mobilePage.getByRole('button', { name: '打开导航' }).click()
  await mobilePage.locator('.sidebar.open').waitFor()
  await mobilePage.getByRole('link', { name: '我的活动' }).click()
  await mobilePage.waitForURL('**/my-activities')
  await mobilePage.locator('.record-card').first().waitFor()
  await assertNoHorizontalOverflow(mobilePage, 'Mobile my activities')
  await takeScreenshot(mobilePage, 'day2-08-my-activities-mobile.png')

  assert(consoleErrors.length === 0, `Browser console has no errors (${consoleErrors.length})`)
  if (consoleErrors.length) {
    throw new Error(consoleErrors.join('\n'))
  }

  console.log('')
  console.log(`Day 2 browser E2E completed: ${checks} checks passed. Activity: ${activityTitle}`)
} finally {
  await browser.close()
  try {
    cleanupTestData()
    console.log('Day 2 browser test data was cleaned from MySQL.')
  } catch (error) {
    console.warn(`Day 2 browser cleanup failed: ${error}`)
  }
}
