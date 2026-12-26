# 校园活动报名与签到管理系统

第 1 天可运行版本：完成前后端初始化、MySQL 连接、登录与 JWT 鉴权、学生/管理员角色、活动创建与编辑、发布与取消、分页列表、活动详情和前后端联调。

> 当前范围严格限定在第 1 天。报名、候补、签到和数据分析均未实现。

## 技术栈

| 层级 | 技术 |
| --- | --- |
| 前端 | Vue 3、TypeScript、Vite、Element Plus、Pinia、Vue Router、Axios、Lucide |
| 后端 | Java 17、Spring Boot 3.3.5、Spring Security 6、JWT（JJWT 0.12.6）、MyBatis-Plus 3.5.7、Spring Validation |
| 数据库 | 本机 MySQL 5.7.37（按用户确认使用现有安装，SQL 与 MySQL 8 兼容） |

## 目录结构

```text
.
├─ backend/                 Spring Boot 后端
├─ frontend/                Vue 3 前端
├─ database/init.sql        建库、建表、种子用户与示例活动
├─ scripts/                 数据库、前后端启动和测试脚本
├─ .env.example             本地密钥与数据库配置模板（真实 .env 不提交）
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

## 演示账号

| 角色 | 用户名 | 密码 | 登录后入口 |
| --- | --- | --- | --- |
| 学生 | `student` | 公开课程演示密码 | 活动大厅 |
| 管理员 | `admin` | 公开课程演示密码 | 活动管理 |

数据库只保存 BCrypt 哈希。这两个固定演示账号仅用于本地课程演示，不属于真实用户凭据；正式部署前应替换或移除。登录页的“演示账号”按钮仅用于本地课程演示。

## 第 1 天功能

- 用户登录、JWT 签发与校验、`/api/auth/me`。
- 后端基于角色限制管理接口，学生携带有效 JWT 访问管理接口也会返回 `403`。
- 管理员创建草稿、编辑草稿、发布、取消活动。
- 活动状态：`DRAFT` → `PUBLISHED` → `CANCELLED`；草稿也可直接取消。
- 学生活动大厅：仅显示 `PUBLISHED` 且尚未结束的活动，支持关键词、分类和分页。
- 活动详情：学生仅可查看已发布活动，管理员可查看任意状态。
- 管理端列表：支持状态、关键词筛选、分页和全流程操作。
- 管理操作写入 `operation_log` 表。
- 统一响应格式、全局异常处理和参数校验。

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

## 数据库

数据库结构与种子数据脚本：[database/init.sql](database/init.sql)。应用数据库账号由 `scripts/db.ps1` 根据本地 `.env` 创建并授权，脚本本身不保存数据库密码。

| 表 | 用途 |
| --- | --- |
| `app_user` | 用户、BCrypt 密码哈希、角色、启用状态 |
| `activity` | 活动基础信息、容量、时间、状态和发布/取消时间 |
| `operation_log` | 管理端活动操作审计 |

活动日期字段使用 `DATETIME`，接口格式固定为 `yyyy-MM-dd HH:mm:ss`。时间先后关系、容量范围、状态迁移和角色权限均由后端校验；MySQL 5.7 不执行 `CHECK` 约束，因此数据库脚本不依赖 `CHECK` 保证业务规则。

## 配置

后端配置在 [application.yml](backend/src/main/resources/application.yml)。`scripts/backend.ps1` 会自动读取根目录的本地 `.env`，也可以直接使用同名环境变量覆盖：

| 环境变量 | 说明 |
| --- | --- |
| `MYSQL_PORT` | 项目本地 MySQL 端口，默认 `3307` |
| `MYSQL_ROOT_PASSWORD` | 必填，项目本地 MySQL root 密码，只保存在 `.env` |
| `DB_USERNAME` | 必填，应用数据库用户名，模板值 `campus_app` |
| `DB_PASSWORD` | 必填，应用数据库密码，只保存在 `.env` |
| `APP_JWT_SECRET` | 必填，至少 32 字节的 JWT 签名密钥，只保存在 `.env` |
| `APP_JWT_EXPIRATION_MINUTES` | JWT 有效分钟数，默认 `480` |
| `SERVER_PORT` | 后端端口，默认 `8080` |
| `DB_URL` | JDBC 地址，默认指向 `127.0.0.1:3307/campus_events` |
| `APP_CORS_ALLOWED_ORIGINS` | 前端跨域来源，默认 `http://localhost:5173,http://127.0.0.1:5173` |

前端开发服务器通过 Vite 将 `/api` 代理到 `http://127.0.0.1:8080`。生产构建可通过 `VITE_API_BASE_URL` 指定 API 根地址。

仓库不包含 `.env`、本地数据库文件、JWT 密钥、数据库密码、构建产物或日志。公开演示账号的固定密码只用于课程演示，不应当作真实账号使用。

## 验证

```powershell
# 后端单元测试
cd backend
mvn test

# 真实数据库接口联调（需先启动数据库与后端）
cd ..
.\scripts\smoke-test.ps1

# 前端类型检查与生产构建
cd frontend
npm run build

# 浏览器端到端与视觉回归（需先启动前后端和数据库）
npm run test:e2e
```

接口脚本和浏览器脚本会在数据库中创建并取消一条带时间戳的测试活动；验证结果、环境偏差与遗留事项以 [PROJECT_LOG.md](PROJECT_LOG.md) 为准。

## 素材说明

登录页校园人物照片来自 Pexels 图片 `1438072`，已下载为本地资源 `frontend/src/assets/login-campus.jpg`，页面运行不依赖外部图片地址。
