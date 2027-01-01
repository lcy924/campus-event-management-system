# CampusFlow 生产环境验收报告

- 验收日期：2026-12-31（Asia/Shanghai）
- 生产地址：`http://122.51.165.99/`
- 项目目录：`D:\web开发期末项目`
- 验收方式：生产环境只读 HTTP/浏览器/数据库元数据检查；写入型业务在独立本机开发数据库执行
- 总体结论：**暂不建议正式验收（NO-GO）**

> 生产数据保护说明：生产环境未创建、修改或删除任何业务数据，未创建管理员，未执行任何 SQL 写操作。生产数据库只执行了 `START TRANSACTION READ ONLY` 下的健康查询和 `information_schema` 聚合查询。全部写入型活动、报名、签到和事务回滚测试均在本机 `127.0.0.1:3307` 的独立开发数据库执行，并在测试后清理。

## 1. 验收范围和结果定义

| 状态 | 定义 |
|---|---|
| PASS | 已实际执行，结果符合预期 |
| FAIL | 已实际执行，结果不符合预期 |
| BLOCKED | 缺少账号、授权或安全条件，未执行对应生产测试 |
| NOT TESTED | 未纳入本轮或没有合适测试条件 |

为便于阅读，同一接口或同一业务规则的连续自动化断言合并为一条测试记录，并在“实际结果”中注明脚本断言数量。代码审查仅用于定位接口和解释原因，不替代实际测试。

## 2. 生产环境基线

| 项目 | 实际观察 |
|---|---|
| backend | `campus-events-backend:v1.0.1-20261231`，running / healthy |
| frontend | `campus-events-frontend:v1.0.0-20261231`，running / healthy |
| MySQL | `mysql:5.7.37`，running / healthy |
| 公网入口 | 80 端口 HTTP 可访问 |
| HTTPS | 443 端口无监听，访问超时 |
| 公网端口 | 3306、8080 不可从公网连接 |

任务描述中的部署版本为 `v1.0.0-20261231`，实际观察为 frontend `v1.0.0`、backend `v1.0.1`。这与已批准的后端镜像升级记录一致，属于版本基线说明差异，不作为功能失败。

## 3. 自动化验证汇总

| 范围 | 环境 | 执行结果 |
|---|---|---|
| 生产健康、接口与安全检查 | 生产只读 | 27 项：26 PASS，1 FAIL（HTTPS） |
| 生产 Playwright 浏览器检查 | 生产只读 | 13/13 PASS |
| 生产数据库元数据检查 | 生产只读 | 4/4 PASS |
| 项目自带 API 回归 | 本机隔离开发环境 | 310/310 断言 PASS |
| 补充业务边界测试 | 本机隔离开发环境 | 10/10 PASS |
| 项目自带 Playwright E2E | 本机隔离开发环境 | 94/94 检查 PASS |
| Maven 单元测试 | 本机 | 13 PASS，8 SKIPPED，0 FAIL，`BUILD SUCCESS` |
| 前端类型检查与生产构建 | 本机 | PASS，存在 chunk 体积提示 |
| 管理员脚本 Shell 回归 | 本机 | 7/7 PASS |

上述主要自动化断言合计：**473 PASS，1 FAIL，8 SKIPPED**。唯一实际失败为生产 HTTPS 不可用；生产认证后的页面和写入业务流程因无安全测试账号/通道标记为 BLOCKED，其对应功能由本机隔离测试覆盖。

## 4. 阶段 1：生产环境健康检查

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 接口/代码 | 修复建议 |
|---|---|---|---|---|---|---|
| PH-01 | `GET http://122.51.165.99/` | HTTP 200，返回 CampusFlow HTML | HTTP 200，`text/html`，标题 CampusFlow | PASS | `frontend/nginx.conf:52-54` | 无 |
| PH-02 | 解析首页引用的 JS/CSS 并实际请求 | 两个资源均 HTTP 200 且非空 | JS 200（1,091,015 字节），CSS 200（368,459 字节） | PASS | `/assets/` 静态资源 | 无 |
| PH-03 | `GET /healthz` | HTTP 200，body 为 `ok` | HTTP 200，body=`ok` | PASS | `frontend/nginx.conf:20-24` | 无 |
| PH-04 | `GET /api/health` | HTTP 200，应用与数据库 UP | HTTP 200，`code=0`，app=UP，database=UP，MySQL 5.7.37 | PASS | `HealthController.java:25-40` | 无 |
| PH-05 | 生产浏览器加载首页/登录页（桌面 1440、移动 390） | 无 4xx/5xx、请求失败、页面异常 | 13/13 浏览器检查通过；首屏 `pageerror=0`、`requestfailed=0`、HTTP 错误=0、控制台错误=0 | PASS | Vue Router、Nginx | 无 |
| PH-06 | 浏览器内执行同源 `fetch('/api/health')` | 请求 `/api`，状态 200，数据库 UP | HTTP 200，`code=0`，database=UP | PASS | `frontend/src/api/http.ts:7-9` | 无 |
| PH-07 | 实际访问 `/login`、`/activities` 深链与刷新 | SPA 路由可达，未登录受保护路由跳登录并带 redirect | `/login` 200；`/activities` 跳转 `/login?redirect=/activities` | PASS | `router/index.ts:118-143` | 无 |
| PH-08 | 扫描首屏静态资源/API 请求 | 无 404、500、502 | 静态资源、`/healthz`、`/api/health` 全部 200；最近 Nginx 日志工具检查无 5xx | PASS | Nginx | 无 |

## 5. 阶段 2：身份认证测试

### 5.1 生产只读认证检查

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 接口/代码 | 修复建议 |
|---|---|---|---|---|---|---|
| PA-01 | 匿名请求 `/api/auth/me`、`/api/admin/activities`、`/api/admin/dashboard`、`/api/admin/operation-logs`、`/api/registrations/me`、`/api/activities` | 全部 HTTP 401 | 6 个接口均 HTTP 401 | PASS | `SecurityConfig.java:63-69` | 无 |
| PA-02 | 使用非法 Bearer JWT 请求 `/api/auth/me` | HTTP 401 | HTTP 401 | PASS | `JwtAuthenticationFilter.java`、`JwtService.java:55-66` | 无 |
| PA-03 | 使用随机不存在的用户名和合成错误密码登录 | HTTP 401，统一错误，不返回账号存在性、令牌或输入回显 | HTTP 401，`用户名或密码错误`，无 token/输入回显 | PASS | `AuthService.java:35-49` | 无 |
| PA-04 | 浏览器输入合成错误账号密码 | 页面显示统一错误，localStorage 不保存令牌 | HTTP 401，显示“用户名或密码错误”；token/user 均为空 | PASS | `LoginView.vue`、`stores/auth.ts` | 无 |
| PA-05 | 生产尝试使用源码中的默认演示管理员/学生凭证 | 生产演示账号不可登录 | 管理员、学生默认演示凭证均 HTTP 401 | PASS | `production-disable-demo-users.sql` | 无 |
| PA-06 | 生产普通用户、管理员有效登录；JWT 身份；角色边界；刷新保持；退出 | 分别验证登录、角色、刷新与退出 | 未提供可安全用于自动化的生产测试账号，管理员密码不得进入 Codex | BLOCKED | `/api/auth/login`、`/api/auth/me` | HTTPS 就绪后由操作者使用专用验收账号人工验证 |
| PA-07 | 生产构造已过期但签名有效的 JWT | HTTP 401 | 无生产 JWT Secret，禁止读取/使用，未构造 | BLOCKED | `JwtService.java:55-66` | 仅在受控测试环境执行，见 LA-06 |

### 5.2 本机隔离环境认证实测

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 接口/代码 | 修复建议 |
|---|---|---|---|---|---|---|
| LA-01 | 普通学生、管理员分别登录并访问 `/api/auth/me` | 登录 200，角色和 JWT 主体正确 | 两种角色均 200；JWT 三段式；`/me` 主体与数据库账号一致 | PASS | `/api/auth/login`、`/api/auth/me` | 无 |
| LA-02 | 错误密码登录 | HTTP 401，统一提示 | HTTP 401，`用户名或密码错误` | PASS | `AuthService.java:46-48` | 无 |
| LA-03 | 匿名访问受保护接口 | 401 | `/api/auth/me`、dashboard、logs、registrations 等均 401 | PASS | `SecurityConfig.java:63-69` | 无 |
| LA-04 | 篡改 JWT、非法格式 JWT | 401 | `invalid.jwt.token` 与篡改令牌均 401 | PASS | `JwtService.java:55-66` | 无 |
| LA-05 | 使用本地测试密钥签发已明确过期的 JWT 并请求 `/api/auth/me` | 401 | HTTP 401 | PASS | `JwtService.java:63` | 无 |
| LA-06 | 学生访问管理员接口；管理员调用学生报名/签到接口 | 越权均 403 | dashboard、logs、活动管理、签到管理、报名、签到接口越权均 403 | PASS | 控制器 `@PreAuthorize`、`SecurityConfig` | 无 |
| LA-07 | 账号签发 JWT 后在数据库禁用，再使用旧 JWT 与重新登录 | 旧 JWT 立即 401，重新登录 401 | `/api/auth/me` 与报名调用均 401；重新登录 401 | PASS | `JwtService.java:55-62` | 无 |
| LA-08 | 浏览器登录后刷新与退出；管理员签到页刷新 | 登录态可恢复，退出清除；刷新不恢复明文二维码 | 刷新后当前用户/页面状态保持；退出返回登录页；二维码明文不恢复 | PASS | `stores/auth.ts:34-64`、`e2e-checkin.mjs` | 无 |

## 6. 阶段 3：活动管理测试

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 接口/代码 | 修复建议 |
|---|---|---|---|---|---|---|
| ACT-01 | 本地 API 创建草稿活动并查询学生大厅/详情、管理员列表/筛选/分页 | 草稿仅管理员可见 | 创建 200、初始 DRAFT；学生大厅总数 0、详情 404；管理员筛选命中 | PASS | `/api/admin/activities`、`ActivityService.java:99-114` | 无 |
| ACT-02 | 管理员编辑草稿的标题、地点、容量，再读取 | 修改持久化，仅 DRAFT 可编辑 | 编辑 200，地点/容量回读一致；已发布后再次编辑 409 | PASS | `ActivityService.java:118-146` | 无 |
| ACT-03 | 发布活动并验证大厅、详情、publishedAt、状态转换 | DRAFT→PUBLISHED，学生可见 | 发布 200，publishedAt 存在，学生大厅/详情可见；重复发布 409 | PASS | `ActivityService.java:151-178` | 无 |
| ACT-04 | 取消已发布活动并验证可见性、状态、重复取消 | PUBLISHED→CANCELLED，学生不可见，重复取消 409 | 取消 200；学生详情 404、大厅隐藏；管理员仍可查；重复取消 409 | PASS | `ActivityService.java:184-219` | 无 |
| ACT-05 | 创建/编辑时间校验、非法状态和分页参数 | 不合法请求 HTTP 400 | 结束早于开始 400；错误日期格式 400；非法状态筛选 400；page size 超限 400 | PASS | `ActivityService.java:258-272` | 无 |
| ACT-06 | 浏览器真实表单完成创建草稿、编辑、发布、取消 | UI 与 API 状态同步，无控制台错误 | 21 项基础浏览器检查通过，活动完整状态链成功 | PASS | 本地 `e2e-visual.mjs` | 无 |
| ACT-07 | 浏览器报名/签到/仪表盘场景读取活动详情和容量 | 详情、剩余容量、报名人数正确 | 报名 23 项、签到 21 项、仪表盘/名单/日志 29 项均通过 | PASS | 本地 E2E 套件 | 无 |

## 7. 阶段 4：报名业务规则

| 编号 | 规则/实际测试 | 预期结果 | 实际结果 | 状态 | 代码位置 | 修复建议 |
|---|---|---|---|---|---|---|
| REG-01 | 报名时间条件：截止前且活动未开始 | 可报名 | 正常报名 200，状态 REGISTERED；剩余容量递减 | PASS | `RegistrationService.java:290-300` | 无 |
| REG-02 | 截止时间已过但活动未开始 | 409 | 409 `报名截止时间已过` | PASS | `RegistrationService.java:295-297` | 无 |
| REG-03 | 截止时间未过但活动已开始（本地受控夹具） | 409 | 409 `活动已开始，无法报名` | PASS | `RegistrationService.java:298-300` | 无 |
| REG-04 | 重复报名 | 409，数据库仍一条记录 | 连续报名第二次 409；Row count=1 | PASS | `RegistrationService.java:62-72` | 无 |
| REG-05 | 名额满后进入候补，微秒级排队顺序 | WAITLISTED；queue_at 严格递增 | 满额学生 WAITLISTED，未来尾时间仍能递增 1 微秒 | PASS | `RegistrationService.java:74-103`、`RegistrationMapper.java` | 无 |
| REG-06 | 正式报名者取消，自动递补第一名候补 | 仅递补队首 | 正式取消 200→CANCELLED；队首 WAITLISTED→REGISTERED；其余不变 | PASS | `RegistrationService.java:131-149`、`:327-339` | 无 |
| REG-07 | 候补者取消 | 不改变正式名额、不触发递补 | CANCELLED；正式人数保持 1、候补队列其余不变 | PASS | `RegistrationService.java:131-149` | 无 |
| REG-08 | 取消后重新报名 | 复用原行并进入队列尾部 | 200，registrationId 不变，新 queue_at 晚于旧队尾 | PASS | `RegistrationService.java:91-105` | 无 |
| REG-09 | 用户只能取消自己的记录；无报名记录取消 | 他人尝试 404；无记录 404 | 无法指定其他用户；传入他人 userId 仍 404；原用户仍 REGISTERED；本人无记录取消 404 | PASS | `RegistrationService.java:110-116` | 无 |
| REG-10 | 已签到用户取消 | 409，状态保持 CHECKED_IN | 活动中取消 409；将夹具调整为未开始后再取消，命中已签到分支仍 409，行保持 CHECKED_IN | PASS | `RegistrationService.java:123-125` | 无 |
| REG-11 | 活动开始后取消报名 | 409 | 409 `活动已开始，无法取消报名` | PASS | `RegistrationService.java:302-309` | 无 |
| REG-12 | DRAFT、CANCELLED、非 PUBLISHED 活动报名 | 409 | DRAFT 409；已取消 409；管理员取消后报名 409 | PASS | `RegistrationService.java:291-293` | 无 |
| REG-13 | 管理员取消活动时，同事务取消全部 REGISTERED/WAITLISTED | 活动、报名、签到会话、日志同事务 | 成功路径：活动 CANCELLED，2 条有效报名均 CANCELLED，开放签到关闭，审计日志 1 条 | PASS | `ActivityService.java:184-217`、`RegistrationService.java:254-263` | 无 |
| REG-14 | 管理员取消事务强制失败 | 所有前述更新整体回滚 | 注入本地触发器使 500；活动仍 PUBLISHED、签到仍 OPEN、报名仍 REGISTERED/WAITLISTED、取消日志 0 | PASS | `ActivityService.java:184` `@Transactional`、`MANDATORY` 子调用 | 无 |
| REG-15 | 10 个独立 HTTP 客户端并发抢 1 个名额 | 仅 1 个 REGISTERED，其余 9 个 WAITLISTED，队列时间唯一 | 1 正式、9 候补，数据库队列时间唯一且严格有序 | PASS | 活动行 `FOR UPDATE`、`RegistrationService.java:57` | 无 |
| REG-16 | 报名失败时回滚 | 不产生部分更新 | 强制候补递补失败后取消返回 500；原正式记录仍 REGISTERED、候补仍 WAITLISTED | PASS | `RegistrationService.java:130-149` `@Transactional` | 无 |

## 8. 阶段 5：签到业务测试

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 代码位置 | 修复建议 |
|---|---|---|---|---|---|---|
| CHK-01 | 管理员在活动开始前开启签到 | 409 | 409 `活动尚未开始，暂不能签到` | PASS | `CheckinService.java:61-82` | 无 |
| CHK-02 | 管理员在活动窗口开启签到，检查 QR | QR 为 PNG data URL；内容为前端 URL + 不透明 256-bit token；不含 activityId | QR PNG 360×360；内容仅含 `/check-in#t=` 与 43 字符 token | PASS | `CheckinService.java:84-108`、`QrCodeService.java` | 无 |
| CHK-03 | QR 内容解码 | 解码内容与生成内容一致，无活动 ID | 单测实际解码 ZXing PNG 并用原 token 校验，内容一致 | PASS | `CheckinSecurityPrimitivesTest.java` | 无 |
| CHK-04 | 数据库签到凭证存储 | 仅存 SHA-256 32 字节摘要，不存明文/二维码 | 表仅 `token_hash`，数据库值 32 字节；重开只保留一个 OPEN session | PASS | `database/day3-checkin.sql`、`CheckinService.java` | 无 |
| CHK-05 | 已报名学生正常签到 | 200；REGISTERED→CHECKED_IN；写入 checked_in_at | 200；状态 CHECKED_IN，时间落库，汇总/名单正确 | PASS | `CheckinService.java:130-177` | 无 |
| CHK-06 | 同一学生重复签到 | 409，不覆盖原签到时间 | 409；checked_in_at 前后完全相同 | PASS | `CheckinService.java:153-158` | 无 |
| CHK-07 | 格式错误、无效、重开后的旧 token、关闭/过期 token | 格式错误 400；无效状态/过期 409 | malformed 400；旧 token 409；closed token 409；expired token 409；状态无后台任务自动报告 CLOSED/EXPIRED | PASS | `CheckinService.java:130-146`、`:236-262` | 无 |
| CHK-08 | WAITLISTED、CANCELLED 用户持有效 QR 签到 | 409 | 两类用户均 409 | PASS | `CheckinService.java:153-165` | 无 |
| CHK-09 | 从未报名用户持有效 QR 签到 | 409，不产生报名记录 | 409 `您未正式报名该活动，不能签到`；数据库新增行 0 | PASS | `CheckinService.java:148-153` | 无 |
| CHK-10 | 已签到用户在 UI 与 API 取消 | UI 无取消按钮；API 409；状态 CHECKED_IN | 两处均符合 | PASS | `MyActivitiesView.vue`、`RegistrationService.java:123-125` | 无 |
| CHK-11 | 重开/关闭签到后的汇总与费率 | 旧会话关闭，费率分母仅 REGISTERED+CHECKED_IN | 重开后一个 OPEN；关闭后 CLOSED；1/2 为 50%，2/2 为 100% | PASS | `CheckinService.java:110-128`、`:188-231` | 无 |
| CHK-12 | 活动取消时关闭签到，再尝试旧 token | 同一次取消关闭 session；后续签到 409 | 活动 CANCELLED 后开放 session=0；旧 token 签到 409 | PASS | `ActivityService.java:205`、`CheckinService.java:179-187` | 无 |
| CHK-13 | 10 个并发请求使用同一学生、同一有效 token | 仅 1 次成功，其余 409，仅一条 CHECKED_IN | 1×200、9×409，数据库恰好一条 CHECKED_IN 带时间 | PASS | `RegistrationMapper.checkIn` 条件更新 | 无 |
| CHK-14 | 浏览器扫码链接流程、登录后签到、刷新管理页、移动端 | 地址栏 hash 清理；签到后 token 清理；移动端可用；控制台 0 错误 | 21/21 浏览器检查通过，SQL 数据清理成功 | PASS | 本地 `e2e-checkin.mjs` | 无 |

## 9. 数据库与业务逻辑测试结果

| 编号 | 检查内容 | 预期 | 实际结果 | 状态 | 说明 |
|---|---|---|---|---|---|
| DB-01 | 生产核心表引擎 | 核心表均 InnoDB | app_user、activity、registration、checkin_session、operation_log 共 5/5 InnoDB | PASS | 生产中只读查询 `information_schema.TABLES` |
| DB-02 | 生产关键索引 | 9 个关键索引存在 | 按表名+索引名去重计数 9/9 | PASS | 生产中只读查询 `information_schema.STATISTICS` |
| DB-03 | 生产核心约束 | PK/UNIQUE/FOREIGN KEY 存在 | 5 个核心表共 14 个相关约束 | PASS | 生产中只读查询 `information_schema.TABLE_CONSTRAINTS` |
| DB-04 | 候补队列时间精度 | `queue_at DATETIME(6)` | 生产 `DATETIME_PRECISION=6` 的 queue_at 列存在 | PASS | 支持微秒级唯一排序 |
| DB-05 | 本地质量脚本的索引/约束/字段 | 全部符合 `day5-quality-test.ps1` 清单 | 59/59 断言通过，覆盖唯一索引、外键、InnoDB、微秒精度、32 字节 token 摘要 | PASS | `scripts/day5-quality-test.ps1` |
| DB-06 | 报名行唯一与并发 | `(activity_id,user_id)` 唯一，事务锁避免超额 | 数据库质量检查和 10 客户端竞争均通过 | PASS | `database/init.sql:52-73`、`RegistrationMapper.java` |
| DB-07 | 管理员取消跨表原子性 | 活动、签到、报名、审计同提交或同回滚 | 正常提交与强制失败回滚均通过 | PASS | `ActivityService.cancel` `@Transactional`；子调用 `MANDATORY` |

## 10. 阶段 6：安全测试

| 编号 | 测试目标和实际方法 | 预期结果 | 实际结果 | 状态 | 严重程度/建议 |
|---|---|---|---|---|---|
| SEC-01 | 普通用户访问管理员 API、管理员调用学生 API | 403 | 生产匿名均 401；本地学生访问管理员/管理员调用报名、签到均 403 | PASS | 无 |
| SEC-02 | 用户取消他人报名 | 不可指定他人，原记录不变 | 本地传入他人 `userId` 仍 404；原记录保持 REGISTERED | PASS | 无 |
| SEC-03 | 非法、篡改、过期 JWT | 401 | 生产非法 JWT 401；本地篡改 401、已过期 401；账号禁用后旧 JWT 立即 401 | PASS | 无 |
| SEC-04 | 登录 SQL 注入基础探测 | 无法绕过；无 SQL/堆栈泄漏 | 生产注入字符串登录 HTTP 401，无 token、无 SQL 异常 | PASS | 参数化查询/认证流程有效 |
| SEC-05 | 错误登录 XSS 输入反射 | 不回显脚本；无成功令牌 | 生产 `<script>` 输入 HTTP 401，响应未反射脚本 | PASS | 无 |
| SEC-06 | 畸形 JSON 错误处理 | 400，无异常堆栈 | 生产 HTTP 400，无 `Exception`/stack | PASS | 无 |
| SEC-07 | 非白名单 Origin CORS 预检 | 403，无允许 Origin | 生产 HTTP 403，无 `Access-Control-Allow-Origin` | PASS | CORS 白名单有效 |
| SEC-08 | 安全响应头、Server 版本 | XCTO/XFO/Referrer/Permissions；不暴露 Nginx 版本 | 生产响应头齐全，`Server: nginx` 无版本 | PASS | 无 |
| SEC-09 | 敏感路径探测 `/.env`、`/.env.production`、`/application.yml`、`/actuator/env`、`/.git/config`、`/api/.env` | 不泄漏环境变量、配置、凭据、源码 | 未发现任何敏感模式；`/api/.env` 401；其余被 SPA fallback 返回应用 HTML | PASS | 建议低优先级为点文件/配置路径显式返回 404，减少扫描噪声 |
| SEC-10 | 默认演示账号与生产前端包 | 生产拒绝演示账号；构建产物无默认演示口令/入口 | 两个默认演示账号均 HTTP 401；JS 包不含演示口令；生产登录页演示入口=0 | PASS | 无 |
| SEC-11 | MySQL 3306 公网暴露 | 不可连接 | 外部 TCP 连接超时；Compose 仅 `expose`，没有 `ports` | PASS | 无 |
| SEC-12 | backend 8080 公网暴露 | 不可连接 | 外部 TCP 连接超时；仅容器网络暴露 | PASS | 无 |
| SEC-13 | 生产 HTTPS 传输 | HTTPS 可用，管理员凭证和 JWT 加密传输 | `https://122.51.165.99/` 超时，服务器 443 无监听；HTTP 明文可用 | **FAIL** | **高**：配置域名/证书、443、HTTP→HTTPS 重定向和验证后的 HSTS |
| SEC-14 | 生产认证后存储型 XSS/越权写入测试 | 需管理员/学生账号并进行受控写操作 | 无安全测试账号，且生产禁止写入 | BLOCKED | 上线 HTTPS 后使用专用测试账号执行 |

安全结论：未发现默认口令、配置泄漏、SQL 注入直接绕过、CORS 绕过、越权接口或公网数据库暴露；存在一个高严重度缺口：生产只提供明文 HTTP，没有 HTTPS。

## 11. 失败项与严重程度

| 编号 | 严重程度 | 失败项 | 证据 | 影响 | 修复建议 |
|---|---|---|---|---|---|
| F-01 | **高** | 生产未启用 HTTPS | `https://122.51.165.99` 超时；443 无监听；HTTP 80 正常 | 管理员登录密码、JWT 和业务数据可能通过公网明文传输；不符合正式生产上线安全基线 | 绑定域名和有效证书，启用 Nginx 443/TLS，HTTP 301 跳转 HTTPS；验证证书链、TLS 版本、安全头后启用 HSTS |

未发现已实际执行但失败的业务功能项。

## 12. 无法测试的项目及原因

| 编号 | 项目 | 状态 | 原因 |
|---|---|---|---|
| BLK-01 | 生产普通用户和管理员有效登录 | BLOCKED | 未提供可安全用于自动化的生产测试账号；管理员密码不得进入 Codex 或报告 |
| BLK-02 | 生产 JWT 刷新保持、退出、角色页面访问 | BLOCKED | 依赖 BLK-01；且当前无 HTTPS，不建议在生产明文通道输入真实凭证 |
| BLK-03 | 生产活动创建/编辑/发布/取消 | BLOCKED | 明确禁止修改真实生产活动；由本机隔离 E2E 完整覆盖 |
| BLK-04 | 生产报名、候补、取消、签到、二维码 | BLOCKED | 禁止对真实活动/用户执行写操作；由本机隔离 API/E2E 完整覆盖 |
| BLK-05 | 生产签名过期 JWT | BLOCKED | 不能为测试读取或使用生产 JWT Secret；本地已用测试密钥验证过期拒绝 |
| BLK-06 | 生产管理员/学生认证后的 XSS 与越权写入 | BLOCKED | 依赖安全测试账号和 HTTPS；仅完成未认证/XSS 输入基础探测 |
| SKIP-01 | `CreateAdminCliIntegrationTest` 8 项 | SKIPPED | Maven 未配置独立 `ADMIN_CLI_TEST_DB_URL`，JUnit 条件跳过；CLI 纯单元测试 6 项通过 |

## 13. 正式验收建议

**当前不建议给出正式验收通过结论（NO-GO）。**

原因：

1. 应用功能、数据库事务、权限隔离、并发控制、静态资源、健康检查和响应式界面在本机完整测试中全部通过，生产只读健康检查也正常。
2. 存在高严重度生产安全缺口：HTTPS 未启用，管理员凭证和 JWT 只能通过明文 HTTP 传输。
3. 受生产数据保护和安全输入限制，生产环境的有效登录及认证后业务闭环尚未人工验收。

建议按以下顺序完成后再复验：

1. **P0 / 高**：配置域名、有效 TLS 证书和 443 端口，强制 HTTP→HTTPS，验证后增加 HSTS。
2. **P0 / 高**：通过 HTTPS 由操作者使用专用验收账号完成生产登录、管理员页面、刷新保持、退出和角色隔离的人工验收；禁止在报告和聊天中传递密码。
3. **P1 / 中**：在获得明确授权后，用可识别的临时测试活动完成一次生产业务冒烟并在验收后清理；若继续坚持零生产写入，则需接受该部分仅由本地隔离测试覆盖。
4. **P2 / 低**：统一部署版本文档，明确 backend `v1.0.1` 与 frontend `v1.0.0` 的组合。
5. **P3 / 低**：为 `/.env`、`application.yml`、`/actuator/**` 等路径增加显式 404，减少 SPA fallback 造成的扫描噪声。
6. **P3 / 低**：处理 Vite 对大于 500 kB chunk 的性能警告，后续可通过路由拆包优化首屏加载。

完成 P0 项并重新执行生产 HTTPS、认证与只读复验后，可进入正式验收签核。
