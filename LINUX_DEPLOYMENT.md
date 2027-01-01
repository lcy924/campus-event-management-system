# 校园活动管理系统 Linux 部署手册

> 目标服务器：腾讯云轻量应用服务器，Ubuntu 24.04 LTS x86_64，2 核 CPU、2GB 内存、50GB 系统盘。
>
> 当前状态：本手册和仓库中的部署配置已完成本地准备与静态校验；编写时未连接、未登录、未操作任何远程服务器，也未执行真实部署。

## 0. 部署审查结论

### 0.1 实际技术栈

| 层级 | 技术 | 生产运行方式 |
| --- | --- | --- |
| 前端 | Vue 3、TypeScript、Vite、Element Plus、Pinia、Vue Router、Axios、ECharts | 在外部构建机生成静态文件，由 `nginx:1.27-alpine` 托管 |
| 后端 | Java 17、Spring Boot 3.3.5、Spring Security、JWT、MyBatis-Plus | `eclipse-temurin:17-jre-jammy` 中运行可执行 JAR，UID `10001` 非 root |
| 数据库 | MySQL 5.7.37、InnoDB | `mysql:5.7.37`，仅 Compose 内网可见 |
| 入口 | Nginx | 托管 SPA、`/healthz`、ACME 校验目录，并将 `/api/` 代理到 `backend:8080` |
| 编排 | Docker Engine、Docker Compose | 宿主机只发布 Nginx 的 80/443，MySQL 3306 与后端 8080 不发布 |

### 0.2 部署审查结果

- 三个生产 Dockerfile/Compose 服务均使用 Linux 命令、LF 换行和 `linux/amd64` 平台，不依赖 PowerShell、盘符或 `%LOCALAPPDATA%`。
- `scripts/*.ps1`、浏览器 E2E 脚本和本地 MySQL 路径不进入生产镜像，也不在服务器执行。
- MySQL 数据保存在命名卷 `mysql_data`；`docker compose down`、`restart`、`up -d` 和镜像更新不会删除该卷。
- MySQL 与后端只在 Compose 默认网络内通过 `expose` 暴露，没有宿主机 `ports` 映射。
- `.env.production`、证书私钥、备份、本地 `.env` 和 SSH 私钥均被 `.gitignore` 排除；生产模板只包含占位符。
- Vite 仅在开发模式启用演示账号面板和快捷凭据；生产构建不包含该分支。生产数据卷首次初始化时还会禁用 `admin`、`student` 两个公开演示账号。
- 现有 MySQL 版本是已经停止官方安全维护的 5.7.37。本次遵守“不升级数据库”的约束，只通过内网隔离、最小权限和日志轮转降低风险；后续应单独评估升级到受支持版本。

### 0.3 2 核 2GB 资源预算

| 服务 | 内存硬上限 | CPU 上限 | PID 上限 | 主要参数 |
| --- | ---: | ---: | ---: | --- |
| MySQL | 640MB | 1.25 核 | 128 | Buffer Pool 256MB、关闭 Performance Schema、最大连接 50、小查询缓冲区 |
| Spring Boot | 704MB | 1.0 核 | 256 | 堆 96-320MB、Metaspace 160MB、CodeCache 64MB、Direct 48MB、Tomcat 最大 40 线程 |
| Nginx | 64MB | 0.25 核 | 64 | 静态资源、TLS、同源 `/api` 代理 |
| 合计上限 | 1408MB | 2.5 核 | 448 | 为系统、Docker Engine、页缓存预留约 592MB，另配置 2GB Swap 缓冲 |

CPU 上限之和略高于 2 核，是为了允许某一服务短时突发；空闲服务不会预留 CPU。内存上限是硬上限，Swap 只能吸收短时峰值，不能代替内存容量。部署后必须用 `docker stats` 观察实际占用，不要在没有证据时继续压低 JVM 或 MySQL 参数。

## 0.4 约定变量

后续命令中的占位符需要替换：

```text
<SSH_USER>        腾讯云 Ubuntu 登录用户，通常为 ubuntu 或运维创建的 sudo 用户
<PUBLIC_IP>       轻量服务器公网 IPv4
<DOMAIN>          A 记录已指向服务器的域名，例如 events.example.edu.cn
<CERTBOT_EMAIL>   接收证书通知的邮箱
<TCR_REGISTRY>    腾讯云容器镜像服务或其他镜像仓库地址
<IMAGE_TAG>       明确版本标签，例如 20261230-gitabc123，不使用 latest
```

本项目在服务器上的固定目录为 `/opt/campus-events`。

## 0.5 在外部构建机准备镜像

目标服务器只有 2GB 内存，不在服务器执行 Maven、npm 或 Docker 镜像构建。先在本地或 CI 登录镜像仓库，再构建并推送 `linux/amd64` 镜像：

```bash
docker login <TCR_REGISTRY>

docker buildx build --platform linux/amd64 \
  -t <TCR_REGISTRY>/<NAMESPACE>/campus-events-backend:<IMAGE_TAG> \
  --push ./backend

docker buildx build --platform linux/amd64 \
  --build-arg VITE_API_BASE_URL=/api \
  -t <TCR_REGISTRY>/<NAMESPACE>/campus-events-frontend:<IMAGE_TAG> \
  --push ./frontend
```

预期结果：两个镜像均推送成功，目标平台为 `linux/amd64`。可用 `docker buildx imagetools inspect <镜像>` 核对。

常见错误：

- 拉取 Docker Hub 超时：在构建机配置可用镜像加速，或把基础镜像同步到 TCR；不要在生产 Compose 中改为来路不明的镜像。
- `exec format error`：镜像不是 `linux/amd64`，重新使用 `--platform linux/amd64` 构建。
- 前端 API 地址错误：同源 Nginx 部署必须使用构建参数 `VITE_API_BASE_URL=/api`。

## 1. SSH 连接服务器

先在本地 PowerShell 生成专用 ED25519 密钥（已有可用密钥时跳过）：

```powershell
ssh-keygen -t ed25519 -f "$env:USERPROFILE\.ssh\campus_events_ed25519" -C "campus-events-server"
```

优先在腾讯云控制台把公钥绑定到服务器。若已能用初始密码登录，也可以追加公钥：

```powershell
Get-Content -Raw "$env:USERPROFILE\.ssh\campus_events_ed25519.pub" |
  ssh <SSH_USER>@<PUBLIC_IP> "mkdir -p ~/.ssh && chmod 700 ~/.ssh && cat >> ~/.ssh/authorized_keys && chmod 600 ~/.ssh/authorized_keys"
```

使用密钥连接并确认系统信息：

```powershell
ssh -i "$env:USERPROFILE\.ssh\campus_events_ed25519" <SSH_USER>@<PUBLIC_IP>
```

登录后在服务器执行：

```bash
id
lsb_release -ds
uname -m
```

预期结果：以预期 sudo 用户登录；系统为 Ubuntu 24.04 LTS，架构为 `x86_64`。

常见错误：

- `Permission denied (publickey)`：核对用户名、腾讯云绑定的公钥、私钥权限和 SSH 端口。
- `REMOTE HOST IDENTIFICATION HAS CHANGED`：仅在确认服务器确实重装且新指纹可信后，使用 `ssh-keygen -R <PUBLIC_IP>` 清理旧记录。
- 仍使用 root 密码登录：先确认普通 sudo 用户密钥可登录，再执行下一步的 SSH 加固。

## 2. 更新 Ubuntu 并配置基础资源

### 2.1 更新软件包

```bash
sudo apt-get update
sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
sudo apt-get install -y ca-certificates curl gnupg openssl cron
sudo systemctl enable --now cron
```

若存在 `/var/run/reboot-required`，安排重启并重新连接：

```bash
if [ -f /var/run/reboot-required ]; then echo "REBOOT_REQUIRED"; fi
sudo reboot
```

### 2.2 设置时区与 2GB Swap

```bash
sudo timedatectl set-timezone Asia/Shanghai

if ! swapon --show=NAME --noheadings | grep -qx '/swapfile'; then
  sudo fallocate -l 2G /swapfile
  sudo chmod 600 /swapfile
  sudo mkswap /swapfile
  sudo swapon /swapfile
fi

grep -q '^/swapfile ' /etc/fstab || \
  echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

echo 'vm.swappiness=10' | sudo tee /etc/sysctl.d/99-campus-events.conf
sudo sysctl --system
```

如果 `fallocate` 报文件系统不支持，改用：

```bash
sudo dd if=/dev/zero of=/swapfile bs=1M count=2048 status=progress
```

之后继续执行 `chmod`、`mkswap`、`swapon` 和 `fstab` 命令。

预期结果：`free -h` 显示约 2GB Swap；`swapon --show` 显示 `/swapfile`；`date` 显示 `CST` 或 `Asia/Shanghai`。

### 2.3 SSH 加固

以下操作只能在“当前会话保持在线，并已用新终端验证密钥登录成功”后执行。若当前登录用户是 root，先创建并验证普通 sudo 用户。

```bash
sudo tee /etc/ssh/sshd_config.d/00-campus-hardening.conf >/dev/null <<'EOF'
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitEmptyPasswords no
MaxAuthTries 4
LoginGraceTime 30
X11Forwarding no
EOF

sudo sshd -t
sudo systemctl reload ssh
```

保持当前 SSH 会话，另开一个本地终端再次使用密钥登录。确认成功后再关闭旧会话。

常见错误：

- `sshd -t` 报错：不要 reload，检查 `/etc/ssh/sshd_config.d/` 中重复或拼写错误。
- 新终端无法登录：通过腾讯云控制台 VNC 登录，删除 `00-campus-hardening.conf` 后执行 `sudo sshd -t && sudo systemctl reload ssh`。
- 如果同时禁用密码和 root，却未提前验证 sudo 用户密钥，可能被锁在服务器外。

## 3. 安装 Docker Engine

使用 Docker 官方 Ubuntu 仓库：

```bash
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}") stable" |
  sudo tee /etc/apt/sources.list.d/docker.list >/dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo systemctl enable --now docker
```

如果 `download.docker.com` 在当前网络不可达，可把 GPG 地址和软件源域名替换为腾讯云镜像 `https://mirrors.cloud.tencent.com/docker-ce/linux/ubuntu`，再执行相同安装命令。

验证：

```bash
sudo docker version
sudo systemctl is-active docker
```

预期结果：Client 与 Server 均显示版本，`docker` 服务为 `active`。

常见错误：

- `curl: (28)` 或 GPG 下载失败：检查出站 443 和 DNS，必要时使用腾讯云镜像源。
- `Cannot connect to the Docker daemon`：执行 `sudo systemctl status docker --no-pager` 查看服务日志。

## 4. 验证并启用 Docker Compose 插件

Compose 插件已由上一节安装。验证：

```bash
sudo docker compose version
sudo systemctl enable --now containerd docker
```

预期结果：显示 Docker Compose version v2 或更新版本，两个 systemd 服务均为 `active`。

本手册统一使用 `sudo docker`，不要求把普通用户加入 `docker` 组。`docker` 组等价于 root 权限，是否加入应由服务器管理员单独决定。

常见错误：

- `unknown shorthand flag: 'f'` 或找不到 `compose`：安装包不完整，重新安装 `docker-compose-plugin`。
- `permission denied ... docker.sock`：命令前加 `sudo`，不要通过放宽 socket 权限解决。

## 5. 配置项目目录

```bash
sudo install -d -m 0750 -o root -g root /opt/campus-events
sudo install -d -m 0755 -o root -g root /opt/campus-events/deploy /opt/campus-events/deploy/scripts
sudo install -d -m 0755 -o root -g root /opt/campus-events/database
sudo install -d -m 0700 -o root -g root /opt/campus-events/deploy/backups
sudo install -d -m 0700 -o root -g root /opt/campus-events/deploy/certbot/conf
sudo install -d -m 0755 -o root -g root /opt/campus-events/deploy/certbot/www
```

预期结果：`/opt/campus-events` 由 root 拥有，备份与证书目录不可被普通用户读取。

## 6. 上传项目部署文件

只上传运行所需文件，不上传 `.env`、`.git`、源代码构建目录、本地数据库、证书、日志或已有备份。以下命令在本地项目根目录的 PowerShell 执行：

```powershell
$archive = Join-Path $env:TEMP "campus-events-deploy.tar.gz"
tar.exe -czf $archive `
  --exclude=deploy/backups `
  --exclude=deploy/certbot `
  docker-compose.yml .env.production.example deploy database

(Get-FileHash $archive -Algorithm SHA256).Hash
scp -i "$env:USERPROFILE\.ssh\campus_events_ed25519" $archive <SSH_USER>@<PUBLIC_IP>:/tmp/campus-events-deploy.tar.gz
```

在服务器执行（把 `<本地SHA256>` 替换为上一条命令输出）：

```bash
sha256sum /tmp/campus-events-deploy.tar.gz
sudo tar -xzf /tmp/campus-events-deploy.tar.gz -C /opt/campus-events
sudo chown -R root:root /opt/campus-events
sudo chmod +x /opt/campus-events/deploy/scripts/*.sh
rm /tmp/campus-events-deploy.tar.gz
```

预期结果：SHA256 一致；`/opt/campus-events` 包含 `docker-compose.yml`、`.env.production.example`、`deploy/` 和 `database/`。

常见错误：

- 上传了本地 `.env` 或证书：立即停止公开服务，轮换相关密码/密钥，并从部署包移除敏感文件。
- 本地 `frontend/dist` 残留旧构建文件：不要把本地 `dist` 上传或挂载到服务器；`frontend/.dockerignore` 会排除它，生产镜像内也会先清理构建目录再重新构建。
- 脚本没有执行权限：重新执行 `sudo chmod +x /opt/campus-events/deploy/scripts/*.sh`。
- 数据库 SQL 出现语法错误：确认上传的是仓库中的 LF 文本文件，不要用 Windows 编辑器另存为带 BOM 或 CRLF 的版本。

## 7. 配置生产环境变量

```bash
cd /opt/campus-events
sudo cp .env.production.example .env.production
sudo chmod 600 .env.production
```

生成三个互不复用的随机值：

```bash
openssl rand -hex 32   # MYSQL_ROOT_PASSWORD
openssl rand -hex 32   # DB_PASSWORD
openssl rand -hex 48   # APP_JWT_SECRET
```

编辑文件：

```bash
sudoedit /opt/campus-events/.env.production
```

必须替换的项目：

- `MYSQL_ROOT_PASSWORD`、`DB_PASSWORD`：分别粘贴不同的 64 位十六进制随机值。十六进制可避免 Compose 对 `$` 的意外插值。
- `APP_JWT_SECRET`：粘贴 96 位十六进制随机值，明显超过 32 字节最低要求。
- `BACKEND_IMAGE`、`FRONTEND_IMAGE`：填写已推送的不可变版本镜像。
- `DOMAIN`、`CERTBOT_EMAIL`：填写真实域名和运维邮箱。
- `APP_FRONTEND_URL`、`APP_CORS_ALLOWED_ORIGINS`：填写最终 `https://<DOMAIN>`，不要保留示例域名或 `localhost`。
- `DB_USERNAME`：保留 `campus_app`，或使用不超过 16 位且仅含字母、数字、下划线的专用非 root 用户名。
- `WEB_PORT=80`、`HTTPS_PORT=443`、`VITE_API_BASE_URL=/api`：保持同源 Nginx 架构。

校验配置并只查看非敏感项：

```bash
sudo docker compose --env-file .env.production config --quiet
sudo grep -E '^(DOMAIN|BACKEND_IMAGE|FRONTEND_IMAGE|APP_FRONTEND_URL|APP_CORS_ALLOWED_ORIGINS|WEB_PORT|HTTPS_PORT)=' .env.production
sudo stat -c '%a %U:%G %n' .env.production
```

预期结果：`config --quiet` 返回 0；权限为 `600 root:root`；URL 与域名均为最终 HTTPS 地址。

常见错误：

- `required variable ... is missing`：某个必填变量未设置或变量名拼写错误。
- JWT 启动报 `must contain at least 32 bytes`：密钥过短或含有非 ASCII 字符导致字节数变化，改用 `openssl rand -hex`。
- 数据库首次启动后才修改密码：MySQL 官方镜像不会在已有数据卷上重新应用 `MYSQL_PASSWORD`。必须先在 MySQL 内改账号密码，再同步环境文件。

## 8. 启动并验证数据库

生产初始化脚本只会在 `mysql_data` 卷为空时按顺序执行：

1. `01-init.sql`：表、索引、外键和种子数据。
2. `02-day3-checkin.sql`：签到结构与索引。
3. `03-day5-quality.sql`：查询索引。
4. `04-production-disable-demo-users.sql`：禁用公开演示账号，不删除行。
5. `05-production-least-privilege.sh`：应用账号只保留 `SELECT/INSERT/UPDATE/DELETE`，建表和迁移继续使用 root。

执行：

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production pull mysql
sudo docker compose --env-file .env.production up -d --no-deps mysql
sudo docker compose --env-file .env.production ps mysql
```

等待状态变为 `healthy`。随后确认应用账号可查询且无 DDL 权限：

```bash
sudo docker compose --env-file .env.production exec -T mysql \
  sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" mysql -h127.0.0.1 -u"$MYSQL_USER" -Nse "SELECT COUNT(*) FROM campus_events.app_user"'

sudo docker compose --env-file .env.production exec -T mysql \
  sh -c 'MYSQL_PWD="$MYSQL_PASSWORD" mysql -h127.0.0.1 -u"$MYSQL_USER" campus_events -e "CREATE TABLE should_not_be_allowed(id INT)"'
```

预期结果：第一条返回用户数量；第二条被拒绝并提示 `CREATE command denied`。该失败是安全配置生效的预期结果，不会创建表。

检查演示账号已禁用：

```bash
sudo docker compose --env-file .env.production exec -T mysql \
  sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot --batch --skip-column-names' <<'SQL'
SELECT username, enabled
FROM campus_events.app_user
WHERE username IN ('admin', 'student')
ORDER BY username;
SQL
```

预期结果：`admin` 与 `student` 均为 `0`。

禁止执行 `docker compose down -v`、`docker volume rm` 或手工删除 `/var/lib/docker/volumes`。初始化失败时先查看 `docker compose logs mysql`，不要在未确认数据状态前删除卷。

常见错误：

- 容器反复重启：查看日志中是否有 `MYSQL_USER may contain...`、权限 SQL 错误或密码为空。
- 中文乱码：确认使用的是包含 `SET NAMES utf8mb4` 和 `--character-set-server=utf8mb4` 的当前配置，并查看初始化日志是否完整执行。
- 已有数据卷但表或账号配置不符合预期：初始化脚本不会重跑，使用 root 在维护窗口人工核对/迁移，不要重建卷。

## 9. 启动并验证后端

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production pull backend
sudo docker compose --env-file .env.production up -d --no-deps backend
sudo docker compose --env-file .env.production ps backend
```

等待后端变为 `healthy`，在容器内检查健康接口：

```bash
sudo docker compose --env-file .env.production exec -T backend \
  curl -fsS http://127.0.0.1:8080/api/health
```

预期结果：JSON 中 `code` 为 `0`，数据包含 `status: "UP"`、`database: "UP"`、`databaseVersion: "5.7.37"`。

检查日志与资源：

```bash
sudo docker compose --env-file .env.production logs --tail=100 backend
sudo docker stats --no-stream
```

预期结果：没有持续异常堆栈；后端内存上限为 `704MiB`，空载 RSS 通常明显低于上限。

常见错误：

- 后端 `unhealthy` 或重启：查看日志是否连接 MySQL 失败、账号密码不一致、JWT 密钥不合法。
- `OOMKilled`：用 `sudo docker inspect --format '{{.State.OOMKilled}}' <容器名>` 和 `sudo dmesg -T | tail` 确认。先检查是否误在服务器构建或修改了 JVM 参数，不要直接取消内存上限。
- MySQL 重启后后端没有恢复：查看 Hikari 连接日志；`restart: unless-stopped` 会重启崩溃的后端，连接池也会重建连接。

## 10. 启动并验证前端 HTTP 服务

先启动基础 HTTP 入口，用于本机验证和 ACME 证书签发：

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production pull frontend
sudo docker compose --env-file .env.production up -d --no-deps frontend
sudo docker compose --env-file .env.production ps
```

验证本机入口：

```bash
curl -fsS http://127.0.0.1/healthz
curl -fsS http://127.0.0.1/api/health
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1/
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1/activities
```

预期结果：`ok`、后端健康 JSON、两个 `200`。

使用本地课程演示凭证验证公开演示账号已经无法登录（本文不记录具体口令）。预期管理员和学生请求均返回 `401`。

创建独立的生产管理员：

```bash
cd /opt/campus-events
sudo bash deploy/scripts/create-admin.sh
```

脚本要求 3-50 位安全用户名和 12-72 字节密码，通过两次无回显输入确认，再以标准输入传给后端镜像中的 `CreateAdminCli`。密码使用 BCrypt cost 12 散列并通过 PreparedStatement 写入，不会进入命令行参数、文件或日志。管理员显示名称由官方 CLI 固定为“系统管理员”。

如需准备教师验收环境，应先用上述脚本创建 `teacher_demo_admin`，再运行教师演示初始化脚本：

```bash
cd /opt/campus-events
./deploy/scripts/init-demo-data.sh --dry-run
./deploy/scripts/init-demo-data.sh
```

初始化会前置检查演示管理员，并为 `teacher_demo_a`、`teacher_demo_b` 交互式收集密码，创建三个虚构演示活动和三条基线报名。密码由操作者线下交付；不要写入 Git 或公开文档。操作说明见 [docs/TEACHER_ACCEPTANCE_GUIDE.md](docs/TEACHER_ACCEPTANCE_GUIDE.md)，本地隔离验证见 [docs/TEACHER_DEMO_DATA_VALIDATION_REPORT.md](docs/TEACHER_DEMO_DATA_VALIDATION_REPORT.md)。

常见错误：

- 前端 502：后端未 healthy 或后端服务未启动，执行 `docker compose logs backend frontend`。
- 静态页面正常但 `/api/health` 失败：检查 Nginx `/api/` 代理和后端健康状态，不要绕过 Nginx 公开 8080。
- 创建管理员时提示用户名已存在：脚本只创建新账号且不会覆盖旧账号，应改用新的管理员用户名。
- 创建管理员时提示密码长度或确认不一致：重新执行并按提示输入 12-72 UTF-8 字节密码两次。
- 管理员 CLI 类缺失：确认生产后端镜像为包含 `CreateAdminCli` 的 `v1.0.1-20261231` 或更新兼容版本。

## 11. 配置 Nginx、域名与防火墙

本项目的 Nginx 反向代理运行在 `frontend` 容器内，不需要在宿主机再安装 Nginx。基础配置在 `frontend/nginx.conf`，HTTPS 覆盖配置在 `deploy/nginx.https.conf`。基础配置已预留 `/.well-known/acme-challenge/`，用于 Let's Encrypt HTTP-01 校验。

先在域名服务商创建 A 记录：`<DOMAIN> -> <PUBLIC_IP>`。等待解析生效后验证：

```bash
getent ahostsv4 <DOMAIN>
```

配置腾讯云轻量防火墙：

| 协议/端口 | 来源 | 用途 |
| --- | --- | --- |
| TCP 22 | 管理员固定 IP，越窄越好 | SSH |
| TCP 80 | 公网 | HTTP 跳转与 ACME 校验 |
| TCP 443 | 公网 | HTTPS |
| TCP 3306、8080、5173 | 不开放 | 不应从公网访问 |

在服务器配置 UFW 作为第二层防护：

```bash
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw allow 22/tcp comment 'SSH'
sudo ufw allow 80/tcp comment 'HTTP'
sudo ufw allow 443/tcp comment 'HTTPS'
sudo ufw --force enable
sudo ufw status verbose
```

注意：Docker 发布的端口可能绕过部分 UFW 规则，因此腾讯云防火墙仍是主要边界。当前 Compose 只发布 Nginx 的 80/443；不要添加 MySQL 或后端端口映射。

验证 Nginx 配置：

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production exec -T frontend nginx -t
sudo ss -lntp | grep -E ':(22|80|3306|443|8080|5173)\b' || true
```

预期结果：`nginx -t` 成功；宿主机监听列表中有 22 以及 Docker 转发的 80/443，没有 3306、8080、5173。

## 12. 配置 HTTPS

确认 `<DOMAIN>` 的 A 记录已经指向当前公网 IP，且 80 端口可从公网进入。读取环境文件中的域名和邮箱，不把整个 `.env.production` source 到 shell：

```bash
cd /opt/campus-events
DOMAIN="$(sudo sed -n 's/^DOMAIN=//p' .env.production)"
CERTBOT_EMAIL="$(sudo sed -n 's/^CERTBOT_EMAIL=//p' .env.production)"
test -n "$DOMAIN" && test -n "$CERTBOT_EMAIL"
printf 'Domain: %s\nEmail: %s\n' "$DOMAIN" "$CERTBOT_EMAIL"
```

确认输出不是 `events.example.edu.cn` 或 `admin@example.edu.cn`。签发证书：

```bash
sudo docker run --rm \
  -v /opt/campus-events/deploy/certbot/conf:/etc/letsencrypt \
  -v /opt/campus-events/deploy/certbot/www:/var/www/certbot \
  certbot/certbot:latest certonly \
  --webroot -w /var/www/certbot \
  --non-interactive --agree-tos --no-eff-email \
  --domain "$DOMAIN" --email "$CERTBOT_EMAIL"
```

创建稳定软链接，使 Nginx 不需要把域名写死在镜像中：

```bash
sudo ln -sfn "$DOMAIN" /opt/campus-events/deploy/certbot/conf/live/current
sudo test -r /opt/campus-events/deploy/certbot/conf/live/current/fullchain.pem
sudo test -r /opt/campus-events/deploy/certbot/conf/live/current/privkey.pem
```

启用 443 和 TLS 配置：

```bash
cd /opt/campus-events
sudo docker compose \
  -f docker-compose.yml \
  -f deploy/docker-compose.https.yml \
  --env-file .env.production \
  up -d --no-build
```

这会同时保留 80（ACME 与跳转）并新增 443。验证容器配置和本机 TLS：

```bash
cd /opt/campus-events
sudo docker compose -f docker-compose.yml -f deploy/docker-compose.https.yml \
  --env-file .env.production exec -T frontend nginx -t

curl -fsS --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/healthz"
curl -fsS --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/api/health"
curl -sSI -H "Host: $DOMAIN" http://127.0.0.1/ | head -n 1
echo | openssl s_client -connect 127.0.0.1:443 -servername "$DOMAIN" 2>/dev/null |
  openssl x509 -noout -dates
```

预期结果：`nginx -t` 成功；HTTPS 健康检查正常；HTTP 返回 `301` 并跳转到 HTTPS；证书主题/日期有效。

配置自动续期（每天检查两次，成功后热重载 Nginx）：

```bash
sudo tee /etc/cron.d/campus-events-certbot >/dev/null <<'EOF'
17 3,15 * * * root /usr/bin/flock -n /run/lock/campus-events-certbot.lock /opt/campus-events/deploy/scripts/renew-cert.sh 2>&1 | /usr/bin/logger -t campus-events-certbot
EOF
sudo chmod 644 /etc/cron.d/campus-events-certbot
sudo chown root:root /etc/cron.d/campus-events-certbot
```

常见错误：

- `Timeout during connect`：域名未解析到本机、腾讯云/UFW 未开放 80，或 Nginx 没有启动。
- 证书签发成功但 443 启动失败：`fullchain.pem`/`privkey.pem` 路径或 `current` 软链接错误，查看 `docker compose logs frontend`。
- 续期后浏览器仍看到旧证书：确认挂载的是整个 `/etc/letsencrypt` 目录而不是单个证书文件，并手动执行一次 `sudo bash deploy/scripts/renew-cert.sh` 后查看 `nginx -t`。
- Let's Encrypt 频率限制：先用 `--dry-run` 排查配置；不要反复强制重签。

## 13. 验证公网访问

在本地 PowerShell 执行：

```powershell
Resolve-DnsName <DOMAIN>
Test-NetConnection <DOMAIN> -Port 443
curl.exe -I http://<DOMAIN>
curl.exe -fsS https://<DOMAIN>/healthz
curl.exe -fsS https://<DOMAIN>/api/health
curl.exe -s -o NUL -w "%{http_code}`n" https://<DOMAIN>/activities
```

预期结果：

- DNS 指向服务器公网 IP，443 可连接。
- HTTP 返回 `301`，`Location` 为 `https://<DOMAIN>/...`。
- `/healthz` 返回 `ok`，`/api/health` 返回 `UP/UP` 和 MySQL 5.7.37。
- SPA 首次访问与 `/activities` 刷新均返回 `200`。

在服务器继续核对资源：

```bash
cd /opt/campus-events
sudo docker compose -f docker-compose.yml -f deploy/docker-compose.https.yml \
  --env-file .env.production ps
sudo docker stats --no-stream
free -h
df -h
```

浏览器验收：

1. 访问 `https://<DOMAIN>`，确认证书受信任且登录页没有演示账号快捷入口。
2. 使用 `create-admin.sh` 创建的生产管理员登录，确认可进入管理端。
3. 确认演示账号登录返回 401。
4. 创建一条临时测试活动并发布，验证学生账户、报名、签到二维码和统计；测试结束后按测试标识清理。
5. 手机扫描签到二维码，确认链接使用 `APP_FRONTEND_URL` 的 HTTPS 域名。

公网端口隔离验证：从外网分别测试 `3306` 和 `8080`，预期均失败。不要临时开放这两个端口做调试。

## 14. 配置备份、监控与故障恢复

### 14.1 手工备份和定时备份

执行一致性逻辑备份：

```bash
cd /opt/campus-events
sudo bash deploy/scripts/backup-db.sh
sudo ls -lh deploy/backups
```

预期结果：生成 `deploy/backups/campus_events_<UTC时间>.sql.gz`，权限仅 root 可读；脚本默认保留 14 天。备份内容是逻辑 SQL，不包含 Docker 卷的物理文件，也不包含 MySQL 系统库。

配置每日 02:15 自动备份：

```bash
sudo tee /etc/cron.d/campus-events-backup >/dev/null <<'EOF'
15 2 * * * root /usr/bin/flock -n /run/lock/campus-events-backup.lock /opt/campus-events/deploy/scripts/backup-db.sh 2>&1 | /usr/bin/logger -t campus-events-backup
EOF
sudo chmod 644 /etc/cron.d/campus-events-backup
sudo chown root:root /etc/cron.d/campus-events-backup
```

查看执行日志：

```bash
sudo journalctl -t campus-events-backup --since today --no-pager
sudo journalctl -t campus-events-certbot --since today --no-pager
```

必须把备份复制到腾讯云 COS、另一台主机或其他异地存储。示例（先自行安装并配置 `rclone`）：

```bash
rclone copy /opt/campus-events/deploy/backups \
  <REMOTE>:campus-events-backups \
  --include 'campus_events_*.sql.gz'
```

异地副本应单独设置保留策略和访问权限。备份包含账号哈希和业务数据，建议启用存储端加密或在上传前用 `age`/GPG 加密。

### 14.2 恢复演练

在任何真实恢复前，先在非生产主机或本地 Docker 上执行演练：

```bash
sudo bash /opt/campus-events/deploy/scripts/verify-backup.sh \
  /opt/campus-events/deploy/backups/campus_events_<UTC时间>.sql.gz
```

脚本会启动一个无网络、无生产卷挂载、内存上限 256MB 的临时 MySQL，导入备份并核对至少 5 张表和用户表可查询，随后只清理它自己创建的匿名临时卷。为减少 2GB 主机的并发内存压力，完整恢复演练优先在外部机器执行。

预期结果：输出 `Restore check passed`。

### 14.3 故障恢复

- **单个容器退出**：`docker compose ps -a`、`docker compose logs --tail=200 <服务>`、`docker inspect` 查看退出码和 `OOMKilled`。`restart: unless-stopped` 会自动重启；持续重启时先停止排障，不要反复重启掩盖原因。
- **误发布坏镜像**：修改 `.env.production` 中对应镜像标签为旧版本，执行 `pull` 和 `up -d --no-build`。数据库迁移不随镜像自动回滚。
- **数据库数据损坏或误删**：先停止 `frontend` 与 `backend`，保留现有 `mysql_data` 卷不要删除；在确认备份可恢复且获得操作确认后，用 root 导入逻辑备份。导入会覆盖 `campus_events` 中的表，属于破坏性恢复操作，必须先另存当前可读数据并安排维护窗口。
- **服务器整体故障**：新建 Ubuntu 24.04 实例，按第 1-10 步恢复环境与镜像，再启动全新 MySQL 数据卷并导入最近备份，最后配置 HTTPS 和 DNS。
- **磁盘空间不足**：先执行 `df -h`、`docker system df`、`sudo du -sh /opt/campus-events/deploy/backups /var/lib/docker`。可清理已退出且不再需要的旧镜像，但禁止 `docker system prune --volumes`、`docker compose down -v` 或删除 MySQL 卷。

逻辑备份导入到现有数据库的参考命令（仅在明确确认要覆盖恢复后执行）：

```bash
cd /opt/campus-events
sudo docker compose --env-file .env.production stop frontend backend
gzip -cd /opt/campus-events/deploy/backups/<backup>.sql.gz |
  sudo docker compose --env-file .env.production exec -T mysql \
  sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot --default-character-set=utf8mb4'
sudo docker compose --env-file .env.production start backend frontend
```

### 14.4 日志与磁盘控制

Compose 已限制每个容器的 `json-file` 日志为单文件 10MB、最多 3 个。再限制 systemd journal：

```bash
sudo install -d -m 0755 /etc/systemd/journald.conf.d
sudo tee /etc/systemd/journald.conf.d/99-campus-events.conf >/dev/null <<'EOF'
[Journal]
SystemMaxUse=200M
SystemKeepFree=1G
MaxRetentionSec=14day
EOF
sudo systemctl restart systemd-journald
```

定期检查：

```bash
df -h
sudo du -sh /opt/campus-events/deploy/backups /var/lib/docker
sudo docker stats --no-stream
sudo docker compose -f docker-compose.yml -f deploy/docker-compose.https.yml \
  --env-file .env.production ps
```

不要执行 `docker compose down -v`、`docker volume prune`、`docker system prune --volumes` 或删除 `mysql_data`。这些命令会破坏本项目的数据库持久化边界。
