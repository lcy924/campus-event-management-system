# 校园活动管理系统服务器部署检查清单

> 使用方式：每次部署在对应项后记录日期、执行人、命令输出或截图。没有证据的项保持未勾选。
>
> 本文件是部署与复验清单模板；最终已执行项目与限制以 `docs/PRODUCTION_ACCEPTANCE_REPORT.md` 为准。

## A. 本地交付与镜像

- [ ] `git status` 已人工复核，没有提交 `.env`、`.env.production`、私钥、证书、数据库备份或本地数据。
- [ ] 已生成并安全保存专用 SSH 密钥，私钥不在项目目录。
- [ ] 后端镜像已按 `linux/amd64` 构建并推送到受控仓库，标签不可变。
- [ ] 前端镜像已按 `linux/amd64` 且 `VITE_API_BASE_URL=/api` 构建并推送。
- [ ] `docker compose --env-file .env.production.example config --quiet` 返回 0。
- [ ] 已确认生产构建产物不含本地开发演示快捷入口或默认演示口令。
- [ ] 部署包只包含 `docker-compose.yml`、`.env.production.example`、`deploy/` 和 `database/`。

## B. 腾讯云与 DNS

- [ ] 系统已确认为 Ubuntu 24.04 LTS x86_64，规格为 2 核、2GB、50GB。
- [ ] 已绑定 SSH 公钥，普通 sudo 用户可登录；不依赖 root 密码。
- [ ] `DOMAIN` 的 A 记录指向 `<PUBLIC_IP>`，`getent ahostsv4 <DOMAIN>` 结果正确。
- [ ] 轻量防火墙仅允许：22（管理员固定 IP，尽量窄）、80、443。
- [ ] 腾讯云防火墙未开放 3306、8080、5173。

## C. Ubuntu 基础环境

- [ ] `sudo apt-get update` 与安全升级成功。
- [ ] 时区为 `Asia/Shanghai`。
- [ ] `free -h` 显示约 2GB Swap，`swapon --show` 显示 `/swapfile`。
- [ ] `/etc/fstab` 只有一条有效 `/swapfile` 挂载项。
- [ ] `vm.swappiness=10` 已持久化并生效。
- [ ] SSH 加固配置通过 `sudo sshd -t`。
- [ ] 保持原 SSH 会话时，新终端密钥登录成功；密码/root 登录已禁用。
- [ ] `docker version` 和 `docker compose version` 正常。
- [ ] `docker`、`containerd`、`cron` 均为 active。

## D. 项目目录、上传与环境文件

- [ ] `/opt/campus-events` 属主为 root，备份和证书目录为 `700`。
- [ ] 部署包 SHA256 在本地和服务器一致。
- [ ] `deploy/scripts/*.sh` 已设置执行权限。
- [ ] `.env.production` 存在，权限为 `600 root:root`，不在 Git 中。
- [ ] MySQL root、数据库应用账号、JWT 使用三个独立随机值。
- [ ] `BACKEND_IMAGE`、`FRONTEND_IMAGE` 是不可变版本标签。
- [ ] `DOMAIN`、`CERTBOT_EMAIL` 已替换为真实值。
- [ ] `APP_FRONTEND_URL` 是手机可访问的最终 `https://<DOMAIN>`。
- [ ] `APP_CORS_ALLOWED_ORIGINS` 只包含实际浏览器来源。
- [ ] Compose 配置解析成功，非敏感值复核正确。

## E. 数据库初始化

- [ ] 启动 MySQL 前确认目标是全新数据卷或已明确保留的现有卷。
- [ ] `mysql_data` 为 Compose 命名卷，未映射到临时目录。
- [ ] `docker compose ps mysql` 为 `healthy`。
- [ ] 初始化日志依次执行 01-05，无 SQL/shell 错误。
- [ ] 应用账号能执行 `SELECT`。
- [ ] 应用账号执行 `CREATE TABLE should_not_be_allowed` 被拒绝，未创建对象。
- [ ] `admin`、`student` 的 `enabled` 均为 0。
- [ ] 未执行 `docker compose down -v` 或任何删除数据卷的命令。

## F. 后端与基础前端

- [ ] 后端镜像从仓库拉取，未在生产服务器执行 `--build`。
- [ ] `docker compose ps backend` 为 `healthy`。
- [ ] 容器内 `/api/health` 返回 `UP/UP` 和 MySQL 5.7.37。
- [ ] 后端日志没有持续异常、认证失败或数据库连接错误。
- [ ] `docker stats` 中后端未接近或超过 704MB 上限。
- [ ] 基础 Nginx 容器为 `healthy`。
- [ ] 本机 `/healthz`、`/api/health`、`/`、`/activities` 均通过。
- [ ] 演示账号登录返回 `401`。
- [ ] 使用 `create-admin.sh` 创建了独立生产管理员，未把明文密码写入文件/命令历史。
- [ ] 生产管理员可登录，且生产登录页不显示演示快捷入口。
- [ ] 教师验收环境先执行 `init-demo-data.sh --dry-run`；演示密码由操作者交互设置并线下交付，不写入 Git 或文档。
- [ ] 教师演示账号、活动和报名变更前已生成并验证生产备份；受控迁移脚本仅在独立数据库验证后使用。

## G. Nginx、UFW 与 HTTPS

- [ ] `frontend nginx -t` 成功。
- [ ] `ss -lntp` 未发现 3306、8080、5173 对宿主机发布。
- [ ] UFW 已启用，规则为默认拒绝入站并放行 22/80/443。
- [ ] 已认识到 Docker 发布端口可能绕过 UFW，腾讯云防火墙规则已复核。
- [ ] Certbot 成功为真实域名签发证书，未使用示例域名。
- [ ] `certbot/conf/live/current/fullchain.pem` 与 `privkey.pem` 可读。
- [ ] HTTPS Compose 覆盖配置 `nginx -t` 成功。
- [ ] 本机 `--resolve` 方式访问 HTTPS `/healthz` 与 `/api/health` 成功。
- [ ] HTTP 请求返回 `301` 到正确 HTTPS 域名。
- [ ] 证书链、域名和有效期正确。
- [ ] `/etc/cron.d/campus-events-certbot` 已配置并权限正确。
- [ ] 已手动执行一次 `renew-cert.sh` 或确认下次续期日志无错误。

## H. 公网验收

- [ ] 外网 `https://<DOMAIN>` 可打开，证书受浏览器信任。
- [ ] 外网 `/api/health` 返回 `UP/UP`。
- [ ] 刷新 `/activities`、`/admin/dashboard` 等前端路由返回 SPA，不出现 404。
- [ ] 外网连接 3306、8080 均失败。
- [ ] 生产管理员登录、权限隔离（匿名 401、学生访问管理端 403）通过。
- [ ] 临时活动创建、发布、报名、候补、二维码签到、仪表盘与审计日志通过。
- [ ] 手机扫码链接使用 `https://<DOMAIN>`，不是 `localhost` 或内网地址。
- [ ] 重启 `frontend`、`backend` 后业务数据仍存在。
- [ ] `docker stats`、`free -h`、`df -h` 无异常，未观察到持续 Swap 抖动或 OOM。

## I. 备份与故障恢复

- [ ] `backup-db.sh` 成功生成 `.sql.gz`，权限仅 root 可读。
- [ ] `gzip -t <备份>` 成功。
- [ ] `verify-backup.sh` 在非生产环境或低峰维护窗口演练成功。
- [ ] 最近备份已复制到异地存储，并验证文件大小/校验值。
- [ ] 备份删除生产业务数据前已确认当前镜像标签、迁移脚本校验值与回滚步骤。
- [ ] `/etc/cron.d/campus-events-backup` 已配置并权限正确。
- [ ] `journalctl -t campus-events-backup` 能看到成功记录。
- [ ] 记录了旧镜像标签和回滚命令。
- [ ] 记录了实际恢复演练耗时、备份文件位置和负责人。
- [ ] 已确认恢复导入属于破坏性操作，必须经过确认和维护窗口。
- [ ] systemd journal 已限制为约 200MB，容器日志轮转为 10MB x 3。
- [ ] 已建立定期检查磁盘、证书、备份、容器健康和 OOM 的责任人/周期。

## J. 已知边界与遗留风险

- [ ] 已记录 MySQL 5.7.37 已停止官方安全维护，本次按约束不升级。
- [ ] 已记录本方案是单机部署，主机故障时依赖异地备份重建，不提供自动高可用。
- [ ] 未把 10 客户端业务测试等同于生产压力测试；上线后需根据 `docker stats` 实测调整。
- [ ] 公开演示用户已禁用，生产管理员密码由负责人妥善保管。
- [ ] 若未来执行数据库结构变更：先备份、人工审核 SQL、使用 root 在维护窗口执行；不依赖容器初始化脚本修改已有卷。
