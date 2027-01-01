# 生产部署文件说明

完整的 Ubuntu 24.04 服务器操作、验收和故障恢复步骤见根目录 [LINUX_DEPLOYMENT.md](../LINUX_DEPLOYMENT.md)，逐项执行记录见 [SERVER_DEPLOYMENT_CHECKLIST.md](../SERVER_DEPLOYMENT_CHECKLIST.md)。

## 目录内容

| 文件 | 用途 |
| --- | --- |
| `docker-compose.yml` | 生产编排入口，包含资源限制、日志轮转、健康检查和 MySQL 命名卷 |
| `deploy/docker-compose.https.yml` | 在基础编排上启用 443 和 Let's Encrypt 证书目录挂载 |
| `deploy/nginx.https.conf` | TLS、HTTP 到 HTTPS 跳转、ACME 校验、SPA 与 API 代理 |
| `deploy/scripts/create-admin.sh` | 双次无回显输入，仅新建独立生产管理员；重复用户名安全失败且不覆盖原账号 |
| `deploy/scripts/init-demo-data.sh` | 幂等初始化教师验收学生、三个演示活动和基线报名；`--dry-run` 只读检查 |
| `deploy/scripts/cleanup-teacher-demo-data.sh` | 默认 dry-run；严格校验后清理教师演示账号、活动和关联记录 |
| `deploy/scripts/migrate-teacher-demo-times.sh` | 已隔离验证的演示活动时间迁移；显式保留 `updated_at`，失败回滚并返回非零 |
| `deploy/scripts/lib/teacher-demo-common.sh` | 教师演示脚本公共常量、时区检查、MySQL 调用和无回显 BCrypt 生成 |
| `deploy/scripts/backup-db.sh` | 一致性逻辑备份并自动清理过期备份 |
| `deploy/scripts/verify-backup.sh` | 在隔离临时 MySQL 中验证备份可恢复 |
| `deploy/scripts/renew-cert.sh` | 续期证书并热重载 Nginx |
| `deploy/backups/` | 服务器本地备份目录，已被 Git 忽略 |
| `deploy/certbot/conf/`、`deploy/certbot/www/` | 服务器证书与 ACME 目录，已被 Git 忽略 |

## 服务结构

```text
Internet
  |
  v
frontend (Nginx, 宿主 80/443)
  |-- /, /activities, ... -> Vue SPA
  |-- /.well-known/acme-challenge/ -> 证书校验目录
  |-- /api/* -> backend:8080
  |
  v
backend (Spring Boot, 仅 Compose 内网)
  |
  v
mysql (MySQL 5.7.37, 仅 Compose 内网)
  |
  v
mysql_data (Docker 命名卷)
```

MySQL 3306 和后端 8080 不发布宿主机端口。前端镜像由 Nginx 托管，同时承担反向代理。

## 资源上限

| 服务 | 内存 | CPU | PID | 说明 |
| --- | ---: | ---: | ---: | --- |
| MySQL | 640MB | 1.25 核 | 128 | Buffer Pool 256MB，关闭 Performance Schema，最大连接 50 |
| 后端 | 704MB | 1.0 核 | 256 | JVM 堆最大 320MB，Direct 最大 48MB，Tomcat 最大 40 线程 |
| Nginx | 64MB | 0.25 核 | 64 | 静态资源、TLS 与代理 |

合计内存上限 1408MB，为 Ubuntu、Docker Engine 和页缓存保留约 592MB。服务器另配置 2GB Swap 作为峰值缓冲，部署后以 `docker stats` 的实际观测为准。

## 关键约束

- 前后端镜像必须在外部机器或 CI 以 `linux/amd64` 构建并推送到镜像仓库，不在 2GB 服务器构建。
- 服务器只上传 `docker-compose.yml`、`.env.production.example`、`deploy/` 和 `database/`。
- `.env.production` 只保存在服务器，权限 `600`；数据库密码和 JWT 密钥不能提交到 Git。
- 禁止 `docker compose down -v`、`docker volume prune`、`docker system prune --volumes`。
- 初始化 SQL 只在全新 `mysql_data` 卷执行；已有卷的结构或权限变更必须备份、审核后由 root 单独执行。
- MySQL 5.7.37 已停止官方安全维护。本次不升级数据库，只做网络隔离、最小权限和资源约束，后续应单独立项评估升级。

## 常用命令

基础 HTTP 启动：

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production pull
sudo docker compose --env-file .env.production up -d --no-build
```

启用 HTTPS 后，后续状态和运维命令都要带覆盖文件：

```bash
cd /opt/campus-events
sudo docker compose \
  -f docker-compose.yml \
  -f deploy/docker-compose.https.yml \
  --env-file .env.production ps
```

创建管理员、备份和恢复演练：

```bash
sudo bash /opt/campus-events/deploy/scripts/create-admin.sh
sudo bash /opt/campus-events/deploy/scripts/backup-db.sh
sudo bash /opt/campus-events/deploy/scripts/verify-backup.sh \
  /opt/campus-events/deploy/backups/<backup>.sql.gz
```

教师验收演示初始化与清理：

```bash
cd /opt/campus-events
./deploy/scripts/init-demo-data.sh --dry-run
./deploy/scripts/init-demo-data.sh
./deploy/scripts/cleanup-teacher-demo-data.sh
```

创建管理员依赖后端镜像内已有的 BCrypt 与 MySQL JDBC 依赖，不要求宿主机安装 `htpasswd` 或 JDK；使用新版脚本前须先构建并部署包含 `CreateAdminCli` 的后端镜像。教师验收说明和验证报告分别位于 `docs/TEACHER_ACCEPTANCE_GUIDE.md` 与 `docs/TEACHER_DEMO_DATA_VALIDATION_REPORT.md`。
