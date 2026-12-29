import { existsSync, mkdirSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { chromium } from 'playwright-core'

const __dirname = dirname(fileURLToPath(import.meta.url))
const frontendDir = resolve(__dirname, '..')
const projectRoot = resolve(frontendDir, '..')
const screenshotDir = join(projectRoot, '.runtime', 'screenshots')
const baseUrl = process.env.E2E_BASE_URL || 'http://127.0.0.1:5173'
const runId = Date.now()
const activityTitle = `端到端联调活动-${runId}`
const consoleErrors = []
let checks = 0

mkdirSync(screenshotDir, { recursive: true })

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

async function attachErrorCapture(page, label) {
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
  // Let result toasts dismiss and entrance animations finish so visual
  // artifacts show the settled interface rather than a transient frame.
  await page.waitForTimeout(3200)
  const path = join(screenshotDir, name)
  await page.screenshot({ path, fullPage })
  console.log(`[SHOT] ${path}`)
}

const browser = await chromium.launch({
  executablePath: browserPath(),
  headless: true,
  args: ['--disable-gpu', '--no-sandbox'],
})

try {
  const desktopContext = await browser.newContext({
    viewport: { width: 1440, height: 1000 },
    deviceScaleFactor: 1,
    locale: 'zh-CN',
  })
  const page = await desktopContext.newPage()
  await attachErrorCapture(page, 'desktop')

  await page.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await page.getByRole('heading', { name: '登录你的校园账户' }).waitFor()
  const visualBackground = await page.locator('.visual-panel').evaluate((element) => getComputedStyle(element).backgroundImage)
  assert(visualBackground.includes('url('), 'Login visual uses a real bitmap image asset')
  await assertNoHorizontalOverflow(page, 'Desktop login')
  await takeScreenshot(page, '01-login-desktop.png')

  await page.getByRole('button', { name: /学生入口/ }).click()
  await page.waitForURL('**/activities')
  await page.locator('.activity-card').first().waitFor()
  await waitForText(page.locator('.page-heading h1'), '林同学', 'Student enters the activity hall after login')
  assert((await page.locator('.activity-card').count()) >= 1, 'Currently published activities are visible in the hall')
  assert((await page.locator('.activity-card').first().locator('.date-badge strong').textContent())?.trim().length === 2, 'Activity date badge is rendered')
  await assertNoHorizontalOverflow(page, 'Desktop hall')
  await takeScreenshot(page, '02-hall-desktop.png')

  const firstCardTitle = await page.locator('.activity-card h3').first().innerText()
  await page.locator('.activity-card .detail-link').first().click()
  await page.waitForURL('**/activities/*')
  await waitForText(page.locator('.detail-hero h1'), firstCardTitle, 'Activity detail opens from the hall')
  assert((await page.locator('.facts-panel .fact-row').count()) >= 5, 'Activity detail shows structured facts')
  await assertNoHorizontalOverflow(page, 'Desktop detail')
  await takeScreenshot(page, '03-detail-desktop.png')

  await page.getByRole('button', { name: '返回活动大厅' }).click()
  await page.waitForURL('**/activities')
  await page.locator('.activity-card').first().waitFor()
  await page.getByRole('button', { name: '体育运动', exact: true }).click()
  await page.waitForTimeout(450)
  assert((await page.locator('.activity-card').count()) === 1, 'Category filter narrows the hall to one sports activity')
  assert((await page.locator('.activity-card h3').innerText()).includes('篮球'), 'Category filter returns the expected database event')
  await page.getByRole('button', { name: '全部', exact: true }).click()
  await page.waitForTimeout(300)

  await page.getByRole('button', { name: '退出登录' }).click()
  await page.waitForURL('**/login')
  await page.getByRole('button', { name: /管理员入口/ }).click()
  await page.waitForURL('**/admin/activities')
  await page.locator('.activity-table .el-table__row').first().waitFor()
  assert((await page.locator('.activity-table .el-table__row').count()) >= 6, 'Admin table loads activities from the API')
  await assertNoHorizontalOverflow(page, 'Desktop admin list')
  await takeScreenshot(page, '04-admin-desktop.png')

  await page.getByRole('button', { name: '新建活动' }).click()
  const drawer = page.locator('.el-drawer')
  await drawer.waitFor()
  await drawer.locator('.el-form-item').filter({ hasText: '活动标题' }).locator('input').fill(activityTitle)
  await drawer.locator('.el-form-item').filter({ hasText: '主办方' }).locator('input').fill('端到端测试组')
  await drawer.locator('.el-form-item').filter({ hasText: '活动地点' }).locator('input').fill('创新实践中心 302')
  await drawer.locator('.el-form-item').filter({ hasText: '活动介绍' }).locator('textarea').fill('通过真实浏览器创建并验证的活动草稿，用于检查前后端联调。')
  await drawer.getByRole('button', { name: '创建草稿' }).click()
  await page.locator('.el-message--success').last().waitFor()
  await drawer.waitFor({ state: 'hidden' })
  const createdRow = page.locator('.activity-table .el-table__row').filter({ hasText: activityTitle }).first()
  await createdRow.waitFor()
  await waitForText(createdRow.locator('.status-pill'), '草稿', 'Browser form creates a draft activity through the real API')

  await createdRow.getByRole('button', { name: `编辑${activityTitle}` }).click()
  await drawer.waitFor()
  const locationInput = drawer.locator('.el-form-item').filter({ hasText: '活动地点' }).locator('input')
  await locationInput.fill('创新实践中心 305')
  await drawer.getByRole('button', { name: '保存修改' }).click()
  await page.locator('.el-message--success').last().waitFor()
  await drawer.waitFor({ state: 'hidden' })
  await page.waitForTimeout(300)
  await waitForText(
    page.locator('.activity-table .el-table__row').filter({ hasText: activityTitle }).first(),
    '创新实践中心 305',
    'Browser edit saves the updated location',
  )

  await page.locator('.activity-table .el-table__row').filter({ hasText: activityTitle }).first()
    .getByRole('button', { name: `发布${activityTitle}` }).click()
  await page.locator('.el-message-box').getByRole('button', { name: '确认发布' }).click()
  await page.locator('.el-message--success').last().waitFor()
  await page.waitForTimeout(350)
  await page.getByRole('button', { name: /重置/ }).click()
  await page.waitForTimeout(450)
  const publishedRow = page.locator('.activity-table .el-table__row').filter({ hasText: activityTitle }).first()
  await publishedRow.waitFor()
  await waitForText(publishedRow.locator('.status-pill'), '已发布', 'Publish action changes the status to published')

  await publishedRow.getByRole('button', { name: `取消${activityTitle}` }).click()
  await page.locator('.el-message-box').getByRole('button', { name: '确认取消' }).click()
  await page.locator('.el-message--success').last().waitFor()
  const cancelledRow = page.locator('.activity-table .el-table__row').filter({ hasText: activityTitle }).first()
  await waitForText(cancelledRow.locator('.status-pill'), '已取消', 'Cancel action changes the status to cancelled')
  await takeScreenshot(page, '05-admin-flow-complete.png')

  const mobileContext = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 1,
    isMobile: true,
    hasTouch: true,
    locale: 'zh-CN',
  })
  const mobilePage = await mobileContext.newPage()
  await attachErrorCapture(mobilePage, 'mobile')
  await mobilePage.goto(`${baseUrl}/login`, { waitUntil: 'networkidle' })
  await mobilePage.getByRole('heading', { name: '登录你的校园账户' }).waitFor()
  await assertNoHorizontalOverflow(mobilePage, 'Mobile login')
  await takeScreenshot(mobilePage, '06-login-mobile.png')

  await mobilePage.getByRole('button', { name: /学生入口/ }).click()
  await mobilePage.waitForURL('**/activities')
  await mobilePage.locator('.activity-card').first().waitFor()
  await assertNoHorizontalOverflow(mobilePage, 'Mobile hall')
  const cardBox = await mobilePage.locator('.activity-card').first().boundingBox()
  assert(Boolean(cardBox && cardBox.width <= 358), 'Mobile activity card fits within the viewport')
  await takeScreenshot(mobilePage, '07-hall-mobile.png')

  await mobilePage.getByRole('button', { name: '打开导航' }).click()
  await mobilePage.locator('.sidebar.open').waitFor()
  await takeScreenshot(mobilePage, '08-mobile-navigation.png', false)
  await mobilePage.getByRole('button', { name: '关闭导航' }).last().click()
  await mobilePage.locator('.sidebar.open').waitFor({ state: 'hidden' })

  assert(consoleErrors.length === 0, `Browser console has no errors (${consoleErrors.length})`)
  if (consoleErrors.length) {
    throw new Error(consoleErrors.join('\n'))
  }

  console.log('')
  console.log(`Browser E2E completed: ${checks} checks passed. Activity: ${activityTitle}`)
} finally {
  await browser.close()
}
