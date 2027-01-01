# CampusFlow 教师验收演示数据本地验证报告

- 验证日期：2026-12-31（Asia/Shanghai）
- 验证范围：独立本地 MySQL 5.7.37、临时本地后端、自动化 API 流程
- 生产环境操作：无
- 生产数据写入：无
- 自动提交或推送：无
- 总结：**29/29 检查通过**

## 1. 交付文件

| 文件 | 用途 |
|---|---|
| `deploy/scripts/init-demo-data.sh` | 创建演示管理员前置检查、学生账号、三个活动及基线报名；可 `--dry-run`；重复执行不覆盖已有状态 |
| `deploy/scripts/cleanup-teacher-demo-data.sh` | 默认 dry-run；执行前校验账号、活动、报名、签到、日志的唯一标识和关联关系 |
| `deploy/scripts/lib/teacher-demo-common.sh` | 公共常量、时区检查、容器内 MySQL 调用、无回显密码输入和 BCrypt cost 12 生成 |
| `docs/TEACHER_ACCEPTANCE_GUIDE.md` | 教师可直接照做的验收操作说明 |
| `docs/TEACHER_DEMO_DATA_VALIDATION_REPORT.md` | 本验证报告 |

没有修改业务代码、数据库结构、生产 Compose、Nginx、服务器配置或生产数据。

## 2. 独立数据库环境

- 镜像：`mysql:5.7.37`
- 数据库：临时 `campus_events`
- 时区：`Asia/Shanghai`，会话偏移 `+08:00`
- 初始化 SQL：项目正式 `init.sql`、`day3-checkin.sql`、`day5-quality.sql`
- 管理员：通过官方 `CreateAdminCli`，而不是手工 SQL 创建
- 测试密码：每次运行时随机生成，仅在内存和 stdin 管道中使用
- 临时容器和临时后端进程：测试完成后已删除/停止

## 3. 验证结果

| 编号 | 检查项 | 结果 | 实际结果 |
|---|---|---|---|
| ENV-01 | 独立 MySQL 5.7.37 启动 | PASS | 仅监听随机本地端口 |
| ENV-02 | 数据库版本 | PASS | `5.7.37` |
| ENV-03 | 数据库时区 | PASS | session=`+08:00`，UTC 偏移 8 小时 |
| ADMIN-01 | 官方 CreateAdminCli 创建 `teacher_demo_admin` | PASS | 退出码 0；输出无密码、无 BCrypt 散列 |
| INIT-01 | 初始化 `--dry-run` | PASS | 只输出计划，不请求密码、不写数据 |
| INIT-02 | dry-run 无写入 | PASS | 保持 3 用户、6 活动、0 报名 |
| INIT-03 | 第一次初始化 | PASS | 创建 2 学生、3 活动、3 基线报名；输出无密码或散列 |
| INIT-04 | 首次初始化记录数 | PASS | 5 用户、9 活动、3 报名 |
| INIT-05 | 管理员不被初始化覆盖 | PASS | `teacher_demo_admin` 的 ID、角色、启用状态和密码散列摘要前后相同；初始化 SQL 仅对缺失目标执行条件 `INSERT`，无 `UPDATE/DELETE` |
| INIT-06 | 第二次初始化幂等 | PASS | `new_students=0`、`new_activities=0` |
| INIT-07 | 重复初始化无重复或密码覆盖 | PASS | 仍为 5 用户、9 活动、3 报名；学生密码摘要不变 |
| INIT-08 | 已开始的签到活动初始化状态 | PASS | `status=PUBLISHED`、`IN_WINDOW`、`START_PAST` |
| API-00 | 临时后端连接独立数据库 | PASS | `/api/health` 就绪 |
| AUTH-01 | 管理员、学生 A、学生 B 登录 | PASS | 三角色均 HTTP 200，角色为 ADMIN/STUDENT |
| AUTH-02 | 学生访问管理员接口 | PASS | HTTP 403 |
| ACT-01 | 管理员查看三个演示活动 | PASS | 正常、候补、签到活动全部找到 |
| REG-01 | 正常报名、重复报名、取消、重新报名 | PASS | 200 / 409 / 200 / 200 |
| WAIT-01 | 候补活动初始状态 | PASS | 学生 A=REGISTERED，学生 B=WAITLISTED |
| WAIT-02 | 管理员查看正式与候补名单 | PASS | 名单状态与基线一致 |
| WAIT-03 | 学生 A 取消后自动递补 | PASS | A=CANCELLED，B 自动变为 REGISTERED |
| CHECKIN-01 | 初始化写入的 PUBLISHED 且已开始活动开启签到并签到 | PASS | 开启 200、学生签到 200、重复签到 409、管理员 checkedIn=1 |
| STUDENT-01 | 学生查看自己的报名和签到状态 | PASS | 学生 B 显示 REGISTERED；学生 A 显示 CHECKED_IN |
| ACT-02 | 管理员创建、发布、取消现场验收活动 | PASS | 200 / 200 / 200，使用 `教师现场验收-` 前缀 |
| IDEMP-01 | 老师修改后重复初始化不覆盖活动/报名/签到状态 | PASS | A 取消、B 递补、A 已签到状态均保持 |
| IDEMP-02 | 演示活动过期提示 | PASS | 输出 `WARNING` 和 `state=EXPIRED`；原时间、状态和报名未被重置 |
| CLEANUP-01 | 清理发现外部非演示学生关联 | PASS | 立即退出 1，未部分删除任何演示账号或活动 |
| CLEANUP-02 | 清理 dry-run | PASS | 所有账号、活动、报名、签到、日志关系校验通过 |
| CLEANUP-03 | 执行清理 | PASS | 3 演示账号、4 活动及关联记录全部删除；既有 2 种子用户、6 种子活动保持 |
| CLEANUP-04 | 清理重复执行 | PASS | 识别无可清理目标并安全退出 0 |

## 4. 关键要求对应证据

### 4.1 已开始的签到活动

- 初始化直接写入：`status=PUBLISHED`、`start_time=NOW()-5min`、`end_time=NOW()+7d`。
- 后端真实接口开启签到返回 HTTP 200、PNG QR data URL、43 字符不透明 token。
- 学生 A 使用真实 token 签到返回 HTTP 200，状态变为 `CHECKED_IN`。
- 重复签到返回 HTTP 409。
- 管理员签到汇总 `checkedInCount=1`。

### 4.2 幂等和禁止覆盖

- 第二次初始化不请求密码、不新增账号/活动/报名。
- 老师修改后的状态：正常报名活动学生 A 保持 REGISTERED；候补活动 A 保持 CANCELLED、B 保持 REGISTERED；签到活动 A 保持 CHECKED_IN。
- 将签到活动 `end_time` 改为过去后再次初始化，脚本明确输出过期警告，时间、状态、报名和签到记录均未被重置。

### 4.3 清理安全

- 默认 dry-run，实际删除必须同时提供 `--execute --confirm-campus-teacher-demo`。
- 若演示活动被非演示学生关联，清理脚本在任何删除前中止。
- 演示管理员若操作过非演示活动，或演示活动被非演示管理员操作，日志关系校验会中止清理。
- 成功后验证账号、活动、报名、签到会话和操作日志均无残留。

### 4.4 账号冲突与密码保护

- 官方 `CreateAdminCli` 创建的管理员在初始化后 ID、角色、启用状态和密码散列摘要保持不变。
- 初始化脚本不包含更新或删除既有账号的语句；清理后既有 `admin`、`student` 仍为 2 条，6 个既有活动均保留。
- 官方 `CreateAdminCli` 固定将新管理员显示名称写为“系统管理员”；为避免覆盖账号字段，初始化脚本不修改该值，教师指南按实际显示名称说明。
- 学生密码通过双次无回显 stdin 输入，使用 Python `bcrypt` 生成 `$2a$12$` 散列。
- 脚本输出、文档和报告中均不包含明文密码、密码散列、数据库密码或 JWT 密钥。

## 5. 生产执行前仍待确认

本轮没有连接生产数据库执行写操作，也没有向生产服务器同步脚本或文档。获得下一阶段明确授权后，才可执行：

1. 在生产服务器创建 `teacher_demo_admin`。
2. 同步初始化/清理脚本及教师指南。
3. 先运行 `init-demo-data.sh --dry-run`。
4. 确认计划无异常后再执行初始化。
