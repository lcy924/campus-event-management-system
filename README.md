# CampusFlow 校园活动报名与签到管理系统

CampusFlow 是面向高校活动报名、候补递补和现场二维码签到的前后端分离系统。最终交付版本在 Day 1 至 Day 5 业务与质量加固基础上，补充了生产镜像、管理员 CLI、教师验收演示数据、生产备份与隔离恢复、自动化验收及受控数据迁移脚本。

> 本地开发、Docker 生产部署、教师演示初始化和验收测试均已建立独立流程。当前生产演示环境为 `http://122.51.165.99/`，仍使用 HTTP；生产验收报告已将 HTTPS 列为高优先级遗留项，正式公网长期运行前应完成域名和 TLS 配置。

截至 2027-01-01，生产镜像、教师演示账号与活动、备份恢复和活动时间迁移均已完成，用户已确认生产浏览器验收完成。项目已具备课程提交和答辩交付条件。

## 技术栈

| 层级 | 技术 |
| --- | --- |
| 前端 | Vue 3、TypeScript、Vite、Element Plus、Pinia、Vue Router、Axios、Lucide、ECharts |
| 后端 | Java 17、Spring Boot 3.3.5、Spring Security 6、JWT（JJWT 0.12.6）、MyBatis-Plus 3.5.7、Spring Validation |
| 数据库 | 本机 MySQL 5.7.37（SQL 与 MySQL 8 兼容）；容器部署使用 MySQL 5.7.37 |
| 部署 | Docker 多阶段构建、Docker Compose、Nginx 静态资源与 API 反向代理 |

系统以 Nginx 作为唯一公网入口：Vue SPA 静态资源和 `/api/` 反向代理由 frontend 容器提供；Spring Boot 后端和 MySQL 5.7.37 仅位于 Compose 内部网络。认证采用无状态 JWT，角色权限在 Spring Security 全局规则和 Controller `@PreAuthorize` 两层执行。

## 目录结构

```text
.
├─ backend/                 Spring Boot 后端
├─ frontend/                Vue 3 前端
├─ database/init.sql        建库、建表、种子用户与示例活动
├─ database/day*.sql        可重复执行的增量迁移脚本
├─ deploy/README.md         生产部署、环境变量与故障排查说明
├─ deploy/scripts/          管理员、备份恢复、教师演示初始化与受控迁移脚本
├─ docs/                    教师验收指南、演示数据验证与生产验收报告
├─ docker-compose.yml       MySQL、后端、Nginx 前端编排
├─ scripts/                 数据库、前后端启动和测试脚本
├─ .env.example             本地密钥与数据库配置模板（真实 .env 不提交）
├─ .env.production.example  Docker 生产环境变量模板（真实生产文件不提交）
├─ PROJECT_LOG.md           每日开发与验证记录
└─ README.md
```

## 快速启动

环境要求：Java 17、Maven 3.9+、Node.js 20+、npm，以及安装在默认目录的 MySQL 5.7。

```powershell
# 首次运行：复制模板并填写本地数据库密码与 JWT 密钥
Copy-Item .env.example .env

# 一次启动数据库、后端和前端
.\scripts\start-dev.ps1
```

`.env` 已被 `.gitignore` 忽略。请至少替换其中的 `MYSQL_ROOT_PASSWORD`、`DB_PASSWORD` 和 `APP_JWT_SECRET`（至少 32 字节）；不要将真实 `.env` 提交到 Git。

启动后访问：

- 前端：<http://127.0.0.1:5173>
- 后端健康检查：<http://127.0.0.1:8080/api/health>
- 项目数据库：`127.0.0.1:3307/campus_events`

也可以分模块启动或停止：

```powershell
.\scripts\db.ps1 start
.\scripts\backend.ps1 start
.\scripts\frontend.ps1 start

.\scripts\stop-dev.ps1
```

`db.ps1` 从 `.env` 读取本地凭据，使用本机已安装的 MySQL 5.7 程序，在 `%LOCALAPPDATA%\CampusEvents\mysql-data` 初始化独立数据目录并监听 `3307`。它不会修改或停止原有的 `MySQL57` 服务（`3306`）。首次运行会执行 `database/init.sql`，并根据 `.env` 创建或更新应用数据库账号。

本地脚本固定以 `dev` profile 启动后端；生产容器使用 `prod` profile。两套配置共享业务代码，但数据源、前端地址、连接池和 CORS 分开配置。

## Docker 生产部署

生产部署仅对外暴露 Nginx，后端和 MySQL 留在 Compose 内部网络。数据库密码与 JWT 密钥全部来自未提交的环境文件，镜像和 Compose 文件不包含真实凭据。

```powershell
Copy-Item .env.production.example .env.production
# 编辑 .env.production，生成并填写数据库密码、JWT 密钥、公开访问地址和预构建镜像
# 前后端镜像在外部构建机以 linux/amd64 构建并推送，不在 2GB 生产服务器上构建
docker compose --env-file .env.production pull
docker compose --env-file .env.production up -d
```

生产 Compose 为 MySQL、后端和 Nginx 设置了 2GB 主机的内存/CPU 上限、Tomcat 线程上限、日志轮转及低内存参数。全新生产数据卷会禁用公开演示账号并收紧应用数据库账号权限，生产前端构建也会移除演示账号快捷入口。完整服务器步骤、HTTPS、备份恢复与故障排查见 [LINUX_DEPLOYMENT.md](LINUX_DEPLOYMENT.md)，逐项验收见 [SERVER_DEPLOYMENT_CHECKLIST.md](SERVER_DEPLOYMENT_CHECKLIST.md)，配置速查见 [deploy/README.md](deploy/README.md)。

## 演示账号

### 本地开发账号

| 角色 | 用户名 | 密码 | 登录后入口 |
| --- | --- | --- | --- |
| 学生 | `student` | 本地公开课程演示凭证，不写入文档 | 活动大厅 |
| 管理员 | `admin` | 本地公开课程演示凭证，不写入文档 | 活动管理 |

数据库只保存 BCrypt 哈希。这两个固定演示账号仅用于本地课程演示，不属于真实用户凭据。登录页快捷入口只在 Vite 开发模式存在；Docker 生产构建不包含该入口，全新生产数据卷还会禁用这两个演示账号，部署时必须创建独立的生产管理员。

### 生产教师验收账号

| 角色 | 用户名 | 密码交付方式 |
| --- | --- | --- |
| 管理员 | `teacher_demo_admin` | 操作者执行 `create-admin.sh` 时双次无回显输入，线下交付 |
| 学生甲 | `teacher_demo_a` | 操作者执行 `init-demo-data.sh` 时双次无回显输入，线下交付 |
| 学生乙 | `teacher_demo_b` | 同上 |

教师演示密码不会写入 Git、说明文档、命令参数、环境变量、临时文件或日志。初始化脚本通过 Python `bcrypt` 在内存中生成 cost 12 散列，使用条件插入保证重复执行不覆盖已有数据。教师操作步骤见 [docs/TEACHER_ACCEPTANCE_GUIDE.md](docs/TEACHER_ACCEPTANCE_GUIDE.md)。

当前生产演示活动：

- `1007` 教师验收演示｜正常报名活动：截止 `2027-01-14 23:59`，开始 `2027-01-15 09:00`，结束 `2027-01-15 11:00`
- `1008` 教师验收演示｜名额候补活动：截止 `2027-01-14 23:59`，开始 `2027-01-16 09:00`，结束 `2027-01-16 11:00`
- `1009` 教师验收演示｜现场签到活动：用于管理员开启二维码和学生扫码签到

## 已完成功能

### Day 1

- 用户登录、JWT 签发与校验、`/api/auth/me`。
- 后端基于角色限制管理接口，学生携带有效 JWT 访问管理接口也会返回 `403`。
- 管理员创建草稿、编辑草稿、发布、取消活动。
- 活动状态：`DRAFT` → `PUBLISHED` → `CANCELLED`；草稿也可直接取消。
- 学生活动大厅：仅显示 `PUBLISHED` 且尚未结束的活动，支持关键词、分类和分页。
- 活动详情：学生仅可查看已发布活动，管理员可查看任意状态。
- 管理端列表：支持状态、关键词筛选、分页和全流程操作。
- 管理操作写入 `operation_log` 表。
- 统一响应格式、全局异常处理和参数校验。

### Day 2

- 学生报名活动，容量未满进入 `REGISTERED`，满员进入 `WAITLISTED`。
- 报名、取消和自动递补以活动记录的 `SELECT ... FOR UPDATE` 为统一串行入口，并在单个事务中完成。
- 候补顺序为 `queue_at ASC, id ASC`；候补时间使用数据库 `NOW(6)` 与当前队尾 `+1 微秒` 的较大值，保证严格递增。
- 学生取消正式报名后自动递补第一位候补；取消候补不触发递补。
- 取消后重新报名复用原 `registration` 记录；满员时重新进入候补队尾。
- 学生“我的活动”支持分页及 `REGISTERED`、`WAITLISTED`、`CANCELLED` 状态筛选。
- 管理员可按状态分页查看正式报名、候补和已取消名单，并展示学生、状态与相关时间。
- 管理员取消活动时，在同一事务中取消该活动全部有效报名和候补记录。

### Day 3

- 管理员可在活动进行期间开启、关闭或重新生成签到二维码；重新生成会使旧二维码立即失效。
- 后端使用 `SecureRandom` 生成 256 位随机凭证，并使用 ZXing 生成 PNG 二维码。
- 二维码只携带随机凭证，不包含可伪造的业务参数；数据库只保存 SHA-256 摘要。
- 学生扫码后必须先登录，后端只从 JWT 获取学生身份，并只接受 `REGISTERED` 用户。
- `WAITLISTED`、`CANCELLED`、未报名用户、过期或已关闭二维码均会被后端拒绝。
- 签到在同一数据库事务中以活动行锁串行，使用状态条件更新防止重复签到，并记录 `checked_in_at`。
- 管理员可查看实时签到率、正式应到人数、尚未签到人数和已签到名单；签到率按 `CHECKED_IN / (REGISTERED + CHECKED_IN)` 计算。
- 签到状态为终态，学生不可在签到后取消报名；活动取消时关闭当前签到场次并保留已经签到的历史记录。

### Day 4

- 新增管理员数据仪表盘，集中展示活动数量、正式报名人数、候补人数、签到人数、报名率和签到率。
- 报名率口径为 `已发布活动正式报名人数 / 已发布活动总容量`；签到率口径为 `已签到人数 / 正式报名人数`，其中正式报名包含 `REGISTERED` 与 `CHECKED_IN`。
- 仪表盘聚合限定当前已发布活动，已取消活动保留的历史 `CHECKED_IN` 记录不会再次计入总览指标，避免报名率或签到率失真。
- 新增活动分类统计与热门活动排行接口；分类容量先按活动聚合再汇总，避免多条报名记录重复放大容量。
- 使用 ECharts 绘制分类统计柱状图、活动状态环形图和热门活动横向排行图，图表按需注册并随仪表盘路由异步加载。
- 新增管理员独立“报名名单”“候补名单”“签到管理”入口，采用自定义名单行与移动端卡片布局，并展示后端返回的状态人数、候补顺位和签到进度。
- 新增操作日志分页查询、操作类型筛选和关键词搜索页面，采用审计时间线展示，不修改既有日志写入逻辑。
- 学生活动大厅增加真实校园图片欢迎区与统一筛选视觉；活动详情页增加报名、候补、签到三段状态进度条，并强化候补状态展示。
- 仪表盘、名单、候补、签到入口、操作日志、活动大厅和活动详情均处理加载态、空状态、错误态，并适配桌面与 390px 移动端。

### Day 5

- 修复账号禁用后既有 JWT 仍可通过认证的问题；现在过滤器会在每次请求时拒绝已禁用账号。
- 报名截止、活动发布、活动取消、活动大厅时间过滤等关键判断改用数据库时钟，减少应用与数据库时区不一致造成的边界错误。
- 为“我的活动”默认排序、操作日志时间线和操作类型筛选补充联合索引，并提供可重复执行的 `database/day5-quality.sql`。
- 后端拆分 `application.yml` 公共配置、`application-dev.yml` 本地配置与 `application-prod.yml` 生产配置。
- 新增前后端 Dockerfile、`.dockerignore`、`docker-compose.yml`、Nginx 配置和 `.env.production.example`。
- Nginx 提供 Vue SPA 路由回退、静态资源缓存、Gzip、安全响应头和 `/api/` 反向代理。
- 新增 Day 5 权限隔离、禁用账号、数据归属、索引与约束质量检查脚本 `scripts/day5-quality-test.ps1`。

### Day 6：生产交付与验收

- 新增后端镜像内管理员创建 CLI `CreateAdminCli`：交互式双次无回显输入、BCrypt cost 12、PreparedStatement、单事务写入；重复用户名安全失败且不覆盖原账号。
- `create-admin.sh` 在入口立即执行 `set +x`，避免 `bash -x` 跟踪密码读取、比较或标准输入管道。
- 生产后端使用 `v1.0.1-20261231` 镜像，前端使用 `v1.0.0-20261231`；前后端镜像均为 `linux/amd64`，MySQL 保持 `5.7.37`。
- 新增幂等教师演示工具：
  - `init-demo-data.sh`：初始化 1 个演示管理员前置检查、2 个学生账号、3 个演示活动及 3 条基线报名。
  - `cleanup-teacher-demo-data.sh`：默认 dry-run，执行前验证账号、活动、报名、签到和操作日志关系。
  - `migrate-teacher-demo-times.sh`：经隔离验证的受控时间迁移，显式保留 `updated_at`，校验失败 ROLLBACK 并返回非零退出码。
- 新增生产备份与恢复脚本：`mysqldump --single-transaction`、gzip 完整性校验、14 天保留、无网络临时 MySQL 恢复验证。
- 教师验收数据在独立 MySQL 5.7.37 完成重复初始化、报名、候补递补、取消、二维码签到、事务回滚与过期提示测试。
- 生产备份通过隔离恢复核验；两个教师演示活动的报名截止和活动时间已通过受控事务迁移，报名、候补顺序、历史签到 session 与其他业务数据保持不变。
- 用户已确认生产浏览器验收完成；由于没有逐项截图/结构化留档，具体操作项在验收报告中按“用户反馈测试完成，缺少逐项留档”记录，不擅自扩写为逐项生产 PASS。
- 生产 HTTPS 仍未启用，属于验收报告中明确记录的高优先级遗留安全项。

## 接口概览

统一响应：

```json
{
  "code": 0,
  "message": "success",
  "data": {},
  "timestamp": "2026-12-26T14:40:00Z"
}
```

失败时 `code` 使用对应 HTTP 状态码，`data` 为空。

| 方法 | 路径 | 权限 | 说明 |
| --- | --- | --- | --- |
| `GET` | `/api/health` | 公开 | 检查服务与数据库连接 |
| `POST` | `/api/auth/login` | 公开 | 用户名密码登录并签发 JWT |
| `GET` | `/api/auth/me` | 已登录 | 获取当前用户 |
| `GET` | `/api/activities` | 已登录 | 已发布活动分页列表；支持 `page`、`size`、`keyword`、`category` |
| `GET` | `/api/activities/{id}` | 已登录 | 已发布活动详情 |
| `GET` | `/api/admin/activities` | 管理员 | 管理端分页列表；支持 `page`、`size`、`keyword`、`status` |
| `GET` | `/api/admin/activities/{id}` | 管理员 | 管理端活动详情 |
| `POST` | `/api/admin/activities` | 管理员 | 创建草稿 |
| `PUT` | `/api/admin/activities/{id}` | 管理员 | 编辑草稿 |
| `POST` | `/api/admin/activities/{id}/publish` | 管理员 | 发布草稿 |
| `POST` | `/api/admin/activities/{id}/cancel` | 管理员 | 取消草稿或已发布活动 |
| `GET` | `/api/admin/activities/{id}/check-in` | 管理员 | 查看签到状态、有效期、应到人数、已签到人数与签到率 |
| `POST` | `/api/admin/activities/{id}/check-in/open` | 管理员 | 开启签到或重新生成二维码，旧二维码立即失效 |
| `POST` | `/api/admin/activities/{id}/check-in/close` | 管理员 | 关闭当前签到 |
| `POST` | `/api/activities/{id}/registrations` | 学生 | 报名或进入候补 |
| `GET` | `/api/activities/{id}/registrations/me` | 学生 | 当前用户报名状态与名额汇总 |
| `DELETE` | `/api/activities/{id}/registrations/me` | 学生 | 取消报名或退出候补 |
| `GET` | `/api/registrations/me` | 学生 | 我的活动分页列表；支持 `page`、`size`、`status` |
| `GET` | `/api/admin/activities/{id}/registrations` | 管理员 | 报名名单分页；支持 `page`、`size`、`status` |
| `GET` | `/api/admin/dashboard` | 管理员 | 仪表盘核心指标、活动分类统计和热门活动排行 |
| `GET` | `/api/admin/operation-logs` | 管理员 | 操作日志分页；支持 `page`、`size`、`action`、`keyword` |
| `POST` | `/api/check-ins` | 学生 | 提交二维码随机凭证，完成本人活动签到 |

## 数据库

数据库结构与种子数据脚本：[database/init.sql](database/init.sql)。应用数据库账号由 `scripts/db.ps1` 根据本地 `.env` 创建并授权，脚本本身不保存数据库密码。

| 表 | 用途 |
| --- | --- |
| `app_user` | 用户、BCrypt 密码哈希、角色、启用状态 |
| `activity` | 活动基础信息、容量、时间、状态和发布/取消时间 |
| `registration` | 报名记录、状态、候补时间、报名/取消时间 |
| `checkin_session` | 签到随机凭证摘要、有效期、关闭时间和管理员信息 |
| `operation_log` | 管理端活动操作审计 |

活动日期字段使用 `DATETIME`，接口格式固定为 `yyyy-MM-dd HH:mm:ss`。时间先后关系、容量范围、状态迁移和角色权限均由后端校验；MySQL 5.7 不执行 `CHECK` 约束，因此数据库脚本不依赖 `CHECK` 保证业务规则。

`registration` 使用 `(activity_id, user_id)` 唯一索引保证同一活动同一用户只有一条记录，使用 `(activity_id, status, queue_at, id)` 支持候补排序，并对 `activity_id`、`user_id` 建立外键。`queue_at` 使用 `DATETIME(6)` 保存微秒级严格候补顺序。Day 5 查询索引及 `operation_log` 时间线索引由 `database/day5-quality.sql` 幂等补齐，`scripts/db.ps1` 每次启动数据库时都会执行。

Day 3 为 `registration` 增加 `checked_in_at` 和 `CHECKED_IN` 状态，并新增 `checkin_session`。二维码携带 32 字节 `SecureRandom` 随机凭证，数据库中的 `token_hash` 只保存 SHA-256 摘要；二维码图片和明文凭证不落库，因此管理员刷新页面后必须重新生成二维码。`database/day3-checkin.sql` 是可重复执行的 MySQL 5.7 兼容迁移，`scripts/db.ps1` 在初始化后自动执行。

## 配置

后端公共配置在 [application.yml](backend/src/main/resources/application.yml)，本地与生产差异分别在 `application-dev.yml`、`application-prod.yml`。`scripts/backend.ps1` 会自动读取根目录的本地 `.env` 并以 `dev` profile 启动，也可以直接使用同名环境变量覆盖：

| 环境变量 | 说明 |
| --- | --- |
| `MYSQL_PORT` | 项目本地 MySQL 端口，默认 `3307` |
| `MYSQL_ROOT_PASSWORD` | 必填，项目本地 MySQL root 密码，只保存在 `.env` |
| `DB_USERNAME` | 必填，应用数据库用户名，模板值 `campus_app` |
| `DB_PASSWORD` | 必填，应用数据库密码，只保存在 `.env` |
| `APP_JWT_SECRET` | 必填，至少 32 字节的 JWT 签名密钥，只保存在 `.env` |
| `APP_JWT_EXPIRATION_MINUTES` | JWT 有效分钟数，默认 `480` |
| `APP_CHECKIN_VALIDITY_MINUTES` | 签到二维码有效分钟数，默认 `10`，且不会超过活动结束时间 |
| `APP_FRONTEND_URL` | 写入二维码的前端公开地址，默认 `http://127.0.0.1:5173` |
| `SERVER_PORT` | 后端端口，默认 `8080` |
| `DB_URL` | JDBC 地址，默认指向 `127.0.0.1:3307/campus_events` |
| `APP_CORS_ALLOWED_ORIGINS` | 前端跨域来源，默认 `http://localhost:5173,http://127.0.0.1:5173` |

前端开发服务器通过 Vite 将 `/api` 代理到 `http://127.0.0.1:8080`。生产构建默认使用同源相对路径 `/api`，由 Nginx 代理到后端；前端 Dockerfile 接受 `VITE_API_BASE_URL` 构建参数，只有 API 独立部署到其他域名时才需要修改。生产 Compose 另外读取 `BACKEND_IMAGE`、`FRONTEND_IMAGE`、`DB_POOL_MAX_SIZE`、`DB_POOL_MIN_IDLE` 和 `VITE_API_BASE_URL`，具体说明见部署手册。

仓库不包含 `.env`、本地数据库文件、JWT 密钥、数据库密码、构建产物或日志。公开演示账号的固定密码只用于课程演示，不应当作真实账号使用。

## 验证

```powershell
# 后端单元测试
cd backend
mvn test

# 真实数据库接口联调（需先启动数据库与后端）
cd ..
.\scripts\smoke-test.ps1
.\scripts\registration-api-test.ps1
.\scripts\checkin-api-test.ps1
.\scripts\day4-api-test.ps1
.\scripts\day5-quality-test.ps1

# 前端类型检查与生产构建
cd frontend
npm run build

# Day 1 浏览器端到端与视觉回归（需先启动前后端和数据库）
npm run test:e2e

# Day 2 报名、候补与管理员名单浏览器验证
npm run test:registration-e2e

# Day 3 二维码生成、扫码登录衔接、签到和管理员统计浏览器验证
npm run test:checkin-e2e

# Day 4 仪表盘、ECharts、报名/候补/签到工作区、操作日志与展示页浏览器验证
npm run test:day4-e2e
```

上述真实接口脚本只应连接本机开发数据库，会创建合成测试账号或活动；多数脚本会自动清理数据，`smoke-test.ps1` 与视觉回归脚本会在本地开发库保留少量已取消的联调活动。`day5-quality-test.ps1` 重点核对匿名/角色越权、学生数据归属、禁用账号令牌失效、关键索引、外键/唯一约束与 InnoDB 存储引擎。

最终交付前实际执行结果：

| 检查 | 实际结果 |
| --- | --- |
| Maven 单元测试 | 21 项：13 通过、8 项集成测试因未配置独立测试库跳过、0 失败 |
| 前端类型检查与生产构建 | 通过，Vite 提示部分异步 chunk 超过 500 kB |
| 本地 API 回归 | 基础/活动 64、报名 77、签到 50、仪表盘/日志 60、质量约束 59，共 310 项断言通过 |
| 本地 Playwright E2E | 视觉 21、报名 23、签到 21、仪表盘/工作区 29，共 94 项通过 |
| Shell 安全回归 | 管理员脚本 7/7 通过 |
| 教师演示数据隔离验证 | 29/29 检查通过 |
| 修复后迁移脚本隔离验证 | 成功提交、篡改 queue_at 回滚、非 PUBLISHED 回滚均通过，5/5 |
| 生产只读健康与安全检查 | 26/27 通过；唯一失败为 HTTPS 443 未启用 |
| 生产备份与隔离恢复 | 通过；恢复出 5 张表和与生产一致的核心表计数 |
| 生产浏览器验收 | 用户确认完成；缺少逐项截图和结构化留档 |
| 生产时间迁移 | 首次失败安全回滚；修复后隔离验证 5/5、生产成功 COMMIT |

详细记录见：

- [生产验收报告](docs/PRODUCTION_ACCEPTANCE_REPORT.md)
- [教师验收操作指南](docs/TEACHER_ACCEPTANCE_GUIDE.md)
- [教师演示数据本地验证报告](docs/TEACHER_DEMO_DATA_VALIDATION_REPORT.md)
- [开发与验证日志](PROJECT_LOG.md)

生产验收报告严格区分本地测试、隔离数据库测试、生产只读核验、生产数据库迁移和用户确认的浏览器验收，未将本地测试冒充生产逐项留档。当前公网仍为 HTTP，正式公网长期运行前应完成 HTTPS。

## 素材说明

登录页校园人物照片来自 Pexels 图片 `1438072`，已下载为本地资源 `frontend/src/assets/login-campus.jpg`，页面运行不依赖外部图片地址。
