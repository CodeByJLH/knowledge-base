# 1. 容器化核心实战

## 1.1 生产级三角关系：Image · Container · Volume

理解 Docker 的关键，在于厘清三个核心概念的**职责边界**，而非孤立记忆它们的定义。

```
┌─────────────────────────────────────────────────────────┐
│                    生产环境关系图                         │
│                                                         │
│   Registry (镜像仓库)                                    │
│       │  pull/push                                      │
│       ▼                                                 │
│   ┌─────────────┐        ┌─────────────────────┐       │
│   │    Image    │ run ──▶│    Container        │       │
│   │  不可变层叠  │        │    临时运行态         │       │
│   │  (只读快照)  │        │  (可写层 + 进程空间)  │       │
│   └─────────────┘        └──────────┬──────────┘       │
│                                     │ mount             │
│                           ┌─────────▼──────────┐       │
│                           │      Volume         │       │
│                           │   持久化数据解耦     │       │
│                           │  (宿主机独立存储)    │       │
│                           └────────────────────┘       │
└─────────────────────────────────────────────────────────┘
```

| 概念 | 本质 | 生命周期 | 生产建议 |
|------|------|----------|----------|
| **Image** | 只读的 UnionFS 层叠快照，每一层对应一条 Dockerfile 指令 | 构建后永久存在，直到显式删除 | 保持镜像最小化，区分 build/runtime 依赖 |
| **Container** | Image + 可写层 + 独立进程/网络/文件系统命名空间 | 进程退出即可销毁 | 视为**无状态**，配置外置，数据外挂 |
| **Volume** | 宿主机上独立于容器生命周期的持久存储 | 独立于容器，需显式删除 | 数据库、日志、上传文件**必须**使用 Volume |

> ⚠️ **关键认知：** Container 的可写层随容器删除而消失。在容器内部写入的任何数据（日志、数据库文件、用户上传）如果未挂载 Volume，都将**永久丢失**。这是生产事故的高发区。

---

## 1.2 Dockerfile 高效编写

### 1.2.1 多阶段构建（Multi-stage Builds）

多阶段构建是减小生产镜像体积的**最有效手段**，核心思路：将"构建环境"与"运行环境"彻底分离。

以一个 Go 服务为例，对比单阶段与多阶段构建：

```dockerfile
# ============================================================
# 示例：Go 应用多阶段构建
# 单阶段镜像大小约 800MB+，多阶段仅约 20MB
# ============================================================

# ── Stage 1: 构建阶段（Builder）──────────────────────────────
# 使用完整 SDK 镜像，包含所有编译工具
FROM golang:1.22-alpine AS builder

# 设置工作目录
WORKDIR /app

# 【关键优化】先复制依赖文件，利用层缓存
# 只要 go.mod/go.sum 不变，这一层就会命中缓存
COPY go.mod go.sum ./
RUN go mod download

# 再复制源码（源码变动频繁，放在后面避免使缓存失效）
COPY . .

# 编译：静态链接，禁用 CGO，减少运行时依赖
RUN CGO_ENABLED=0 GOOS=linux go build \
    -ldflags="-w -s" \   # -w 去除调试信息，-s 去除符号表
    -o /app/server .

# ── Stage 2: 运行阶段（Runner）──────────────────────────────
# 使用最小化基础镜像
# 选项 A: scratch（真正零依赖，仅适合完全静态二进制）
# 选项 B: alpine（~5MB，有 shell 方便调试）
# 选项 C: distroless（Google 出品，无 shell，安全性最高）
FROM gcr.io/distroless/static-debian12 AS runner

# 从构建阶段只拷贝编译产物
COPY --from=builder /app/server /server

# 声明端口（文档性质，不实际映射）
EXPOSE 8080

# 指定入口（distroless 不支持 shell form）
ENTRYPOINT ["/server"]
```

**Node.js 应用多阶段构建示例（含 `.dockerignore` 配合）：**

```dockerfile
# ── Stage 1: 安装依赖 ──────────────────────────────────────
FROM node:20-alpine AS deps
WORKDIR /app

# 复制包管理文件
COPY package.json package-lock.json ./

# 仅安装生产依赖（跳过 devDependencies）
RUN npm ci --omit=dev

# ── Stage 2: 构建（适用于 Next.js 等需要 build 的框架）──────
FROM node:20-alpine AS builder
WORKDIR /app

COPY --from=deps /app/node_modules ./node_modules
COPY . .

RUN npm run build

# ── Stage 3: 最终运行镜像 ──────────────────────────────────
FROM node:20-alpine AS runner
WORKDIR /app

# 安全：非 root 用户运行（见第三章详解）
RUN addgroup --system --gid 1001 nodejs \
    && adduser --system --uid 1001 nextjs

# 只复制运行所需文件
COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static

USER nextjs
EXPOSE 3000
CMD ["node", "server.js"]
```

### 1.2.2 镜像瘦身技巧汇总

**合并 RUN 指令，避免中间层残留：**

```dockerfile
# ❌ 错误写法：apt-get install 与 rm 在不同层，垃圾依然存在
RUN apt-get update
RUN apt-get install -y curl wget git
RUN rm -rf /var/lib/apt/lists/*

# ✅ 正确写法：同一层内安装并清理，最终层不含缓存
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        curl \
        wget \
    && rm -rf /var/lib/apt/lists/*
    # --no-install-recommends 避免安装推荐但非必要的包
```

**基础镜像选择决策树：**

```
需要什么能力？
├── 仅运行静态二进制 ──────▶ scratch (0MB)
├── 需要 CA 证书/时区 ─────▶ gcr.io/distroless/static (~2MB)
├── 需要基本 libc/Alpine ──▶ alpine:3.x (~5MB)
├── 需要 glibc 兼容 ───────▶ debian:slim / ubuntu:minimal
└── 开发调试用 ────────────▶ ubuntu / debian (完整版)
```

### 1.2.3 `.dockerignore` 的妙用

`.dockerignore` 控制哪些文件**不会**被发送到 Docker daemon 的构建上下文（Build Context）。它影响**构建速度**和**安全性**。

```gitignore
# ============================================================
# .dockerignore —— 生产级模板
# ============================================================

# 版本控制（.git 可能含有敏感历史记录，且体积大）
.git
.gitignore

# 依赖目录（在容器内重新安装，不从宿主机复制）
node_modules
vendor/
__pycache__/
*.pyc
*.pyo

# 构建产物（由 CI/CD 生成，不应编入镜像）
dist/
build/
.next/
target/

# 环境变量文件（绝对不能泄露！）
.env
.env.local
.env.*.local
*.pem
*.key
secrets/

# IDE 和操作系统文件
.idea/
.vscode/
.DS_Store
Thumbs.db

# 测试文件（运行时不需要）
**/*_test.go
**/*.test.ts
coverage/
.nyc_output/

# 文档（运行时不需要）
docs/
*.md
LICENSE

# Docker 自身文件（避免循环）
Dockerfile*
docker-compose*.yml
.dockerignore
```

> 💡 **安全警告：** 如果不使用 `.dockerignore`，`COPY . .` 会将整个项目目录打包进构建上下文，包括 `.env` 文件中的数据库密码、API 密钥等敏感信息。即使最终镜像层不包含这些文件，它们也会出现在 build context 的传输过程中，并可能因 Dockerfile 指令的误操作被编入镜像层。

---

## 1.3 Docker Compose 编排实战

以下是一个生产就绪的 **Web + Redis + PostgreSQL** 三层架构 `docker-compose.yaml`：

```yaml
# ============================================================
# docker-compose.yaml —— Web + Redis + PostgreSQL 生产模板
# ============================================================

version: "3.9"

# ── 网络定义 ─────────────────────────────────────────────────
networks:
  # 前端网络：Web 服务对外暴露
  frontend:
    driver: bridge
  # 后端网络：数据库服务隔离，不对外
  backend:
    driver: bridge
    # 开启 IPv6（按需）
    # enable_ipv6: true

# ── 数据卷定义 ───────────────────────────────────────────────
volumes:
  postgres_data:
    driver: local
  redis_data:
    driver: local

# ── 服务定义 ─────────────────────────────────────────────────
services:

  # ── PostgreSQL 数据库 ─────────────────────────────────────
  db:
    image: postgres:16-alpine
    container_name: app_db
    restart: unless-stopped
    
    # 环境变量：从 .env 文件注入，避免硬编码密码
    environment:
      POSTGRES_DB: ${DB_NAME:-appdb}
      POSTGRES_USER: ${DB_USER:-appuser}
      POSTGRES_PASSWORD: ${DB_PASSWORD:?DB_PASSWORD must be set}  # :? 语法：未设置则报错退出
      # 性能调优
      POSTGRES_INITDB_ARGS: "--encoding=UTF-8 --lc-collate=C"
    
    volumes:
      # 数据持久化
      - postgres_data:/var/lib/postgresql/data
      # 初始化脚本（仅首次启动执行）
      - ./scripts/db/init.sql:/docker-entrypoint-initdb.d/init.sql:ro
    
    networks:
      - backend
    
    # 健康检查：确保 DB 真正就绪后，web 服务才启动
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${DB_USER:-appuser} -d ${DB_NAME:-appdb}"]
      interval: 10s      # 每 10 秒检查一次
      timeout: 5s        # 超时时间
      retries: 5         # 失败 5 次后标记为 unhealthy
      start_period: 30s  # 容器启动后等待 30s 再开始检查（给 DB 初始化留时间）
    
    # 资源限制（防止单个容器耗尽宿主机资源）
    deploy:
      resources:
        limits:
          cpus: "2.0"
          memory: 2G
        reservations:
          memory: 512M

  # ── Redis 缓存 ────────────────────────────────────────────
  redis:
    image: redis:7-alpine
    container_name: app_redis
    restart: unless-stopped
    
    # 启用 AOF 持久化，设置内存上限和淘汰策略
    command: >
      redis-server
      --appendonly yes
      --maxmemory 256mb
      --maxmemory-policy allkeys-lru
      --requirepass ${REDIS_PASSWORD:?REDIS_PASSWORD must be set}
    
    volumes:
      - redis_data:/data
    
    networks:
      - backend
    
    healthcheck:
      test: ["CMD", "redis-cli", "-a", "${REDIS_PASSWORD}", "ping"]
      interval: 10s
      timeout: 3s
      retries: 3
      start_period: 10s
    
    deploy:
      resources:
        limits:
          memory: 512M

  # ── Web 应用服务 ──────────────────────────────────────────
  web:
    build:
      context: .
      dockerfile: Dockerfile
      # 多阶段构建的目标 stage
      target: runner
      # 构建参数（非敏感）
      args:
        NODE_ENV: production
        APP_VERSION: ${APP_VERSION:-latest}
    
    container_name: app_web
    restart: unless-stopped
    
    # 依赖顺序 + 健康状态检查
    # condition: service_healthy 确保依赖服务真正健康才启动
    depends_on:
      db:
        condition: service_healthy
      redis:
        condition: service_healthy
    
    environment:
      NODE_ENV: production
      # 使用服务名（容器名）作为主机名，Docker DNS 自动解析
      DATABASE_URL: postgresql://${DB_USER}:${DB_PASSWORD}@db:5432/${DB_NAME}
      REDIS_URL: redis://:${REDIS_PASSWORD}@redis:6379
      PORT: 3000
    
    # 端口：仅绑定到 localhost，通过 Nginx 反代对外
    # 格式：宿主机IP:宿主机端口:容器端口
    ports:
      - "127.0.0.1:3000:3000"
    
    networks:
      - frontend   # 与 Nginx 通信
      - backend    # 与 DB/Redis 通信
    
    # 使用 tmpfs 提升临时文件性能，同时不持久化敏感数据
    tmpfs:
      - /tmp
      - /app/tmp
    
    healthcheck:
      test: ["CMD", "wget", "--quiet", "--tries=1", "--spider", "http://localhost:3000/health"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 40s
    
    # 只读文件系统增强安全性
    read_only: true
    
    deploy:
      resources:
        limits:
          cpus: "1.0"
          memory: 512M
```

**对应的 `.env` 文件模板（`.env.example`，提交到 Git）：**

```bash
# .env.example —— 复制为 .env 并填写真实值，.env 加入 .gitignore

# 数据库配置
DB_NAME=appdb
DB_USER=appuser
DB_PASSWORD=CHANGE_ME_STRONG_PASSWORD

# Redis 配置
REDIS_PASSWORD=CHANGE_ME_REDIS_PASSWORD

# 应用版本（CI/CD 注入）
APP_VERSION=1.0.0
```

---

# 2. 网络架构全解析

## 2.1 内置网络驱动深度对比

### 底层架构图

```
┌──────────────────────────────────────────────────────────────┐
│                         宿主机内核                            │
│                                                              │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐         │
│  │  Container A│  │  Container B│  │  Container C│         │
│  │  eth0       │  │  eth0       │  │  (host mode)│         │
│  │  172.17.0.2 │  │  172.17.0.3 │  │  共享宿主机  │         │
│  └──────┬──────┘  └──────┬──────┘  │  网络命名空间│         │
│         │                │         └─────────────┘         │
│    veth pair        veth pair                               │
│         │                │                                  │
│  ┌──────▼────────────────▼──────┐                          │
│  │      docker0 (bridge)         │ 172.17.0.1/16           │
│  └──────────────┬───────────────┘                          │
│                 │                                           │
│  ┌──────────────▼───────────────┐                          │
│  │      iptables / nftables      │                          │
│  │  MASQUERADE (SNAT) + DNAT     │                          │
│  └──────────────┬───────────────┘                          │
│                 │                                           │
│  ┌──────────────▼───────────────┐                          │
│  │      eth0 (物理/虚拟网卡)     │  公网 IP                  │
│  └──────────────────────────────┘                          │
└──────────────────────────────────────────────────────────────┘
```

### 四种驱动横向对比

| 驱动 | 隔离性 | 性能 | 跨主机 | 适用场景 |
|------|--------|------|--------|----------|
| `bridge` | ✅ 容器间隔离 | 中（经过 bridge 转发） | ❌ | 单机多容器，推荐**自定义** bridge |
| `host` | ❌ 无隔离 | 🚀 最高（无 NAT） | ❌ | 极致性能需求，如 eBPF 程序、监控 Agent |
| `none` | ✅ 完全隔离 | N/A | ❌ | 安全敏感计算，无需网络的批处理任务 |
| `overlay` | ✅ | 中（VXLAN 封装） | ✅ | Docker Swarm / 跨主机多容器通信 |
| `macvlan` | ✅ | 🚀 高 | ✅ | 需要容器拥有独立 MAC/IP，对接物理网络 |

### 为什么生产环境必须用自定义 Bridge，而非默认 `docker0`？

```bash
# 查看默认网络与自定义网络的差异
docker network inspect bridge
```

| 特性 | 默认 bridge (`docker0`) | 自定义 bridge |
|------|------------------------|---------------|
| **服务发现（DNS）** | ❌ 不支持容器名解析，只能用 IP | ✅ 容器名自动注册为 DNS |
| **网络隔离** | ❌ 所有未指定网络的容器共享 | ✅ 不同 Compose 项目天然隔离 |
| **动态连接/断开** | ❌ 不支持运行时变更 | ✅ `docker network connect/disconnect` |
| **--link（遗留）** | 需要 `--link` 才能通信 | ✅ 无需 `--link` |
| **IP 范围控制** | ❌ 固定 172.17.0.0/16 | ✅ 可自定义子网，避免 IP 冲突 |

**创建自定义网络示例：**

```bash
# 创建自定义 bridge 网络，指定子网（避免与公司 VPN 冲突）
docker network create \
  --driver bridge \
  --subnet 192.168.100.0/24 \
  --gateway 192.168.100.1 \
  --opt com.docker.network.bridge.name=myapp_br0 \
  myapp_network
```

---

## 2.2 服务发现机制与内置 DNS

### Docker 内置 DNS 工作原理

```
┌─────────────────────────────────────────────────────────┐
│  自定义 bridge 网络内部                                   │
│                                                         │
│  Container: web (172.18.0.2)                            │
│  ┌───────────────────────────────────────────────────┐  │
│  │  $ curl http://db:5432                            │  │
│  │         │                                         │  │
│  │         ▼  DNS 查询: db ?                          │  │
│  │  /etc/resolv.conf → nameserver 127.0.0.11          │  │
│  │         │                                         │  │
│  │         ▼  Docker 内置 DNS 服务器 (127.0.0.11)     │  │
│  │         │  查询容器名注册表                          │  │
│  │         ▼  返回: db → 172.18.0.3                   │  │
│  │         │                                         │  │
│  │  TCP 连接到 172.18.0.3:5432                        │  │
│  └───────────────────────────────────────────────────┘  │
│                                                         │
│  Container: db (172.18.0.3)                             │
└─────────────────────────────────────────────────────────┘
```

```bash
# 验证 DNS 解析
docker exec -it app_web sh -c "nslookup db"
docker exec -it app_web sh -c "cat /etc/resolv.conf"
# 输出应包含: nameserver 127.0.0.11

# 演示容器名互访
docker network create demo_net

docker run -d --name mydb \
  --network demo_net \
  postgres:16-alpine

docker run --rm \
  --network demo_net \
  alpine sh -c "ping -c 3 mydb"
# mydb 会被 Docker DNS 解析为容器 IP，无需硬编码
```

> 💡 **最佳实践：** 在 `docker-compose.yaml` 中使用服务名（如 `db`、`redis`）作为连接主机名，这正是内置 DNS 的核心价值。容器 IP 是动态分配的，不要在代码中硬编码。

---

## 2.3 端口安全与 iptables 转发原理

### `-p` 背后的 iptables 规则

当你执行 `docker run -p 8080:80 nginx` 时，Docker 会自动修改宿主机的 iptables 规则：

```bash
# 查看 Docker 自动添加的 iptables 规则
iptables -t nat -L -n --line-numbers | grep DOCKER
iptables -t filter -L DOCKER -n

# 典型的 NAT 规则（Docker 添加）：
# -A DOCKER ! -i docker0 -p tcp --dport 8080 -j DNAT \
#   --to-destination 172.17.0.2:80
```

### **完整数据流路径：**

```
外部请求: curl http://宿主机IP:8080
     │
     ▼
宿主机 eth0 (PREROUTING chain)
     │
     ▼
iptables NAT PREROUTING
DNAT: 目标 IP 改为 172.17.0.2:80
     │
     ▼
内核路由 → docker0 bridge
     │
     ▼
Container eth0 (172.17.0.2:80)
     │  响应
     ▼
MASQUERADE (SNAT): 源 IP 改为宿主机 IP
     │
     ▼
返回给外部客户端
```

### 端口绑定安全配置

```bash
# ❌ 危险：监听所有网卡（0.0.0.0），数据库直接暴露公网
docker run -p 5432:5432 postgres

# ✅ 安全：仅监听 localhost，只允许本机访问
docker run -p 127.0.0.1:5432:5432 postgres

# ✅ 安全：只监听内网网卡（如 10.0.0.1）
docker run -p 10.0.0.1:5432:5432 postgres

# 验证监听地址
ss -tlnp | grep 5432
# 应显示 127.0.0.1:5432，而非 0.0.0.0:5432
```

**`docker-compose.yaml` 中的安全端口配置：**

```yaml
services:
  db:
    image: postgres:16
    ports:
      # 格式：宿主机绑定IP:宿主机端口:容器端口
      - "127.0.0.1:5432:5432"
      # 仅供参考：如需 IPv6 绑定
      # - "[::1]:5432:5432"
  
  redis:
    image: redis:7
    ports:
      - "127.0.0.1:6379:6379"
  
  web:
    image: nginx
    ports:
      # Web 服务才对外暴露
      - "0.0.0.0:80:80"
      - "0.0.0.0:443:443"
```

> ⚠️ **安全警告：** Docker 默认会绕过 `ufw`/`firewalld` 等防火墙！即使 `ufw deny 5432`，如果 Docker 监听 `0.0.0.0:5432`，外部仍可访问。根本解决方案是将 Docker 端口绑定到 `127.0.0.1`，而不是依赖防火墙拦截。

---

# 3. 生产安全与持久化

## 3.1 非 Root 运行

容器内默认以 root（UID 0）运行。若攻击者通过应用漏洞获得容器内代码执行权，等同于以 root 权限操作容器文件系统，并可能借助内核漏洞逃逸至宿主机。

### Dockerfile 中创建专用用户

```dockerfile
# ============================================================
# 非 root 用户运行示例（Node.js 应用）
# ============================================================
FROM node:20-alpine

WORKDIR /app

COPY package*.json ./
RUN npm ci --omit=dev

COPY . .

# ── 安全关键步骤 ──────────────────────────────────────────
# 方式 1：使用基础镜像预置用户（node 镜像默认包含 node:node 用户）
# 注意：必须在 COPY 之后、CMD 之前执行
# 如果 WORKDIR 已由 root 创建，需要 chown
RUN chown -R node:node /app

# 切换到非 root 用户
USER node

EXPOSE 3000

# CMD 中的进程将以 node 用户身份运行
CMD ["node", "server.js"]
```

```dockerfile
# ── 方式 2：自定义用户（适用于没有预置用户的基础镜像）
FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 创建系统用户（无 home 目录，无 shell，增加攻击成本）
RUN groupadd --system --gid 1001 appgroup && \
    useradd --system --uid 1001 --gid appgroup --no-create-home appuser

COPY --chown=appuser:appgroup . .

USER appuser

CMD ["python", "-m", "uvicorn", "main:app", "--host", "0.0.0.0", "--port", "8000"]
```

### 验证运行用户

```bash
# 验证容器内进程用户
docker exec app_web whoami
docker exec app_web id
# 应输出：uid=1001(appuser) gid=1001(appgroup)，而非 root

# 查看进程树
docker exec app_web ps aux
```

---

## 3.2 Volume vs Bind Mount 权限深析

### 类型对比

```
┌───────────────────────────────────────────────────────────┐
│  存储类型全景图                                             │
│                                                           │
│  ┌──────────────────────┐  ┌──────────────────────────┐  │
│  │    Named Volume       │  │       Bind Mount          │  │
│  │                      │  │                          │  │
│  │ /var/lib/docker/     │  │ /home/user/mydata        │  │
│  │   volumes/mydata/    │◄─┤    (宿主机任意路径)       │  │
│  │  (Docker 管理)        │  │                          │  │
│  │                      │  │                          │  │
│  │ ✅ 跨平台一致         │  │ ✅ 实时同步（开发热重载）  │  │
│  │ ✅ 备份/迁移方便       │  │ ✅ 直接访问宿主机文件     │  │
│  │ ✅ 权限隔离            │  │ ⚠️  权限问题多           │  │
│  │ ❌ 不能直接编辑        │  │ ❌ 路径强依赖宿主机       │  │
│  └──────────────────────┘  └──────────────────────────┘  │
│                                                           │
│  ┌──────────────────────┐                                │
│  │       tmpfs           │                                │
│  │  （内存文件系统）       │                                │
│  │ ✅ 极高 IO 性能        │                                │
│  │ ✅ 容器停止自动清除     │                                │
│  │ ❌ 数据不持久           │                                │
│  └──────────────────────┘                                │
└───────────────────────────────────────────────────────────┘
```

### 权限配置实战

```yaml
services:
  app:
    image: myapp:latest
    volumes:
      # Named Volume：生产数据库数据（推荐）
      - db_data:/var/lib/postgresql/data
      
      # Bind Mount + 只读（ro）：配置文件，防止容器篡改
      - ./config/nginx.conf:/etc/nginx/nginx.conf:ro
      
      # Bind Mount + 读写（rw，默认）：开发时代码热重载
      - ./src:/app/src:rw
      
      # tmpfs：临时文件，敏感数据不落盘
      - type: tmpfs
        target: /tmp
        tmpfs:
          size: 100m  # 限制 100MB

volumes:
  db_data:
    driver: local
```

### Linux vs Windows (WSL2) 权限差异

```bash
# ── Linux 环境 ────────────────────────────────────────────
# Bind Mount 时，容器内外 UID/GID 直接映射
# 如果宿主机文件属于 UID 1000，容器内用 UID 1000 的用户才能写入

# 查看宿主机文件 UID
ls -ln ./data
# drwxr-xr-x 2 1000 1000 4096 ...

# 容器内用户 UID 必须匹配
docker run --rm -v ./data:/data \
  --user 1000:1000 \
  alpine touch /data/test.txt  # ✅ 成功

# ── WSL2 / Windows 环境 ───────────────────────────────────
# Windows 文件系统（/mnt/c/...）挂载到 WSL2 时，
# 所有文件默认权限为 777，UID/GID 映射为 root (0)
# 这导致"在 Linux 上严格的权限控制在 Windows 上可能失效"

# 建议：将项目文件放在 WSL2 Linux 文件系统内（~/projects/...）
# 而非 Windows 路径（/mnt/c/Users/...）
# WSL2 Linux 文件系统的 Docker 性能也会更好（减少跨文件系统开销）
```

---

# 4. 高级专题

## 4.1 信号处理与 Tini（PID 1 问题）

### 问题根源

当 Docker 容器启动时，`CMD` 或 `ENTRYPOINT` 中的进程成为容器内的 **PID 1**。PID 1 在 Linux 内核中有特殊地位：

```
正常 Linux 系统：
PID 1 = systemd/init  → 负责接收信号并转发给子进程
                       → 负责"收割"僵尸进程

Docker 容器内：
PID 1 = 你的应用进程  → 大多数应用没有实现 init 职责！
```

**具体问题：**

1. **`docker stop` 无效：** `docker stop` 发送 `SIGTERM` 到 PID 1。如果你的应用（如 `python app.py`）没有正确处理 `SIGTERM`，10 秒后 Docker 会强制发送 `SIGKILL`，导致：
   - 数据库连接未优雅关闭
   - 缓存未写盘
   - 正在处理的请求被强制中断

2. **僵尸进程堆积：** PID 1 负责调用 `wait()` 来"收割"已死亡的子进程。普通应用不会这么做，导致僵尸进程（defunct）不断积累，最终耗尽进程表（最大 PID 耗尽），系统挂起。

### 解决方案：使用 Tini

```dockerfile
# ── 方式 1：使用 tini 作为 init 进程 ─────────────────────

FROM node:20-alpine

# Alpine 内置 tini（via apk），或直接安装
RUN apk add --no-cache tini

WORKDIR /app
COPY . .
RUN npm ci --omit=dev

# ENTRYPOINT 使用 tini，CMD 是实际应用
# tini 负责：1) 转发信号给子进程 2) 收割僵尸进程
ENTRYPOINT ["/sbin/tini", "--"]
CMD ["node", "server.js"]
```

```dockerfile
# ── 方式 2：Docker 内置 init（--init 标志）─────────────────
# 无需修改 Dockerfile，运行时添加 --init 即可
# Docker 会注入 /dev/init（实为 tini 的精简版）
```

```yaml
# docker-compose.yaml 中启用 init
services:
  web:
    image: myapp:latest
    init: true  # 等同于 docker run --init
```

```bash
# 方式 3：命令行
docker run --init myapp:latest
```

**验证 Tini 是否生效：**

```bash
# 进入容器查看进程树
docker exec app_web ps aux

# 使用 tini 后应该看到：
# PID 1: /sbin/tini -- node server.js
# PID 7: node server.js

# 测试优雅停止
time docker stop app_web
# 使用 tini：< 5s（优雅关闭）
# 不使用 tini：10s（等待超时后 SIGKILL）
```

---

## 4.2 僵尸进程防护

### 识别僵尸进程

```bash
# 在容器内查看僵尸进程（状态为 Z 的进程）
docker exec app_web ps aux | grep 'Z'
# zombie 进程显示为: PID  PPID  0   0 ?  Z  defunct

# 统计僵尸进程数量
docker exec app_web ps aux | awk '{print $8}' | grep -c Z
```

### 深层防护策略

```bash
# 1. 使用 tini（推荐，已在 4.1 详述）

# 2. 应用代码中处理子进程（Python 示例）
# 在 Python 中正确处理 SIGCHLD
import signal
import os

def sigchld_handler(signum, frame):
    """收割所有已完成的子进程"""
    while True:
        try:
            pid, status = os.waitpid(-1, os.WNOHANG)
            if pid == 0:
                break
        except ChildProcessError:
            break

signal.signal(signal.SIGCHLD, sigchld_handler)

# 3. 使用 dumb-init（另一个轻量 init 替代品）
# pip install dumb-init（Python 项目常用）
```

```dockerfile
# Python 项目使用 dumb-init
FROM python:3.12-slim

RUN pip install dumb-init

WORKDIR /app
COPY . .
RUN pip install -r requirements.txt

ENTRYPOINT ["dumb-init", "--"]
CMD ["python", "app.py"]
```

---

## 4.3 内核参数调优（`--sysctl`）

高并发网络场景下，容器默认内核参数往往是性能瓶颈。通过 `--sysctl` 可以在不影响宿主机的情况下，为特定容器调整内核网络参数。

```bash
# ── 高并发 Web 服务优化 ───────────────────────────────────
docker run -d \
  --name nginx_prod \
  # TCP 连接队列优化
  --sysctl net.core.somaxconn=65535 \
  # 半连接队列（防 SYN flood）
  --sysctl net.ipv4.tcp_syncookies=1 \
  --sysctl net.ipv4.tcp_max_syn_backlog=8192 \
  # TIME_WAIT 优化（允许复用处于 TIME_WAIT 的端口）
  --sysctl net.ipv4.tcp_tw_reuse=1 \
  # 本地端口范围扩展
  --sysctl net.ipv4.ip_local_port_range="1024 65535" \
  # 加快 FIN_WAIT2 超时（减少资源占用）
  --sysctl net.ipv4.tcp_fin_timeout=15 \
  # TCP keepalive 优化（检测死连接）
  --sysctl net.ipv4.tcp_keepalive_time=300 \
  --sysctl net.ipv4.tcp_keepalive_probes=5 \
  --sysctl net.ipv4.tcp_keepalive_intvl=15 \
  nginx:alpine
```

```yaml
# docker-compose.yaml 中配置 sysctl
services:
  nginx:
    image: nginx:alpine
    sysctls:
      net.core.somaxconn: 65535
      net.ipv4.tcp_syncookies: 1
      net.ipv4.tcp_max_syn_backlog: 8192
      net.ipv4.tcp_tw_reuse: 1
      net.ipv4.ip_local_port_range: "1024 65535"
      net.ipv4.tcp_fin_timeout: 15
```

**各参数说明：**

| sysctl 参数 | 默认值 | 推荐值 | 作用 |
|------------|--------|--------|------|
| `net.core.somaxconn` | 128 | 65535 | TCP accept 队列最大长度，低于此值时新连接被拒绝 |
| `net.ipv4.tcp_max_syn_backlog` | 512 | 8192 | SYN 半连接队列，防止 SYN flood 丢连接 |
| `net.ipv4.tcp_tw_reuse` | 0 | 1 | 允许 TIME_WAIT socket 复用，高并发场景必备 |
| `net.ipv4.tcp_fin_timeout` | 60 | 15 | FIN_WAIT2 超时时间(秒)，加速连接回收 |
| `net.ipv4.ip_local_port_range` | 32768-60999 | 1024-65535 | 扩大客户端可用端口范围 |

> ⚠️ **注意：** 某些 sysctl（如 `net.core.somaxconn`）需要 `--privileged` 或特定 capabilities 才能修改，具体取决于内核版本和 Docker 配置。

---

## 4.4 WSL2 特殊环境指南

### WSL2 内存回收问题

WSL2 使用 Hyper-V 虚拟机运行 Linux 内核。Docker Desktop for Windows 在 WSL2 内运行，存在一个著名问题：**WSL2 会持续占用分配给它的内存，但不会主动归还给 Windows**。

**症状：** 运行 Docker 构建或大量容器后，任务管理器显示 `Vmmem` 进程占用几 GB 内存，即使容器停止后也不释放。

**解决方案：配置 `.wslconfig`**

```ini
# 文件位置：C:\Users\<你的用户名>\.wslconfig
# 修改后需要重启 WSL2: wsl --shutdown

[wsl2]
# 限制 WSL2 最大内存（防止吃掉所有内存）
# 推荐设置为物理内存的 50%~75%
memory=8GB

# 限制 CPU 核心数
processors=4

# 限制 swap 大小（默认是 memory 的 25%）
swap=2GB

# 【关键】启用内存自动回收（WSL2 内核 5.15+ 支持）
# 告诉 WSL2 内核在内存压力下主动回收
kernelCommandLine = "sysctl.vm.swappiness=10"

# 限制 localhost 转发（某些情况下可以改善网络性能）
localhostForwarding=true

# 【WSL2 2.0+】启用稀疏 VHD（磁盘空间自动收缩）
[experimental]
autoMemoryReclaim=gradual   # 可选：dropcache / gradual
sparseVhd=true
```

**手动触发内存回收（临时方案）：**

```bash
# 在 WSL2 内执行，清理 page cache
sudo sh -c "echo 3 > /proc/sys/vm/drop_caches"

# 或者直接重启 WSL2（从 PowerShell 执行）
# wsl --shutdown
# 重新打开终端时 WSL2 会重新启动
```

### 容器访问 Windows 宿主机服务

这是 WSL2 环境中最常见的困惑点：**容器内的 `localhost` 指的是容器本身，不是 Windows 宿主机！**

```
┌────────────────────────────────────────────────────────┐
│  访问关系图（Docker Desktop + WSL2）                    │
│                                                        │
│  ┌──────────────────┐                                  │
│  │   Windows 宿主机  │  运行着 SQL Server:1433           │
│  │  (host machine)  │                                  │
│  └────────┬─────────┘                                  │
│           │  WSL2 网桥                                  │
│  ┌────────▼─────────┐                                  │
│  │  WSL2 Linux VM   │                                  │
│  │  (Docker Engine) │                                  │
│  └────────┬─────────┘                                  │
│           │  Docker bridge                              │
│  ┌────────▼─────────┐                                  │
│  │    Container      │                                  │
│  │  localhost →      │ 自身，不是 Windows!               │
│  │  host.docker.     │                                  │
│  │  internal →       │ Windows 宿主机 ✅                 │
│  └──────────────────┘                                  │
└────────────────────────────────────────────────────────┘
```

```bash
# 在容器内访问 Windows 宿主机上运行的服务
# host.docker.internal 是 Docker Desktop 自动提供的特殊 DNS 名称

# 示例：访问 Windows 上的 SQL Server
docker run --rm alpine sh -c \
  "wget -O- http://host.docker.internal:8080/"

# 示例：容器内的应用配置连接 Windows 宿主机数据库
# DATABASE_URL=sqlserver://host.docker.internal:1433/mydb
```

```yaml
# docker-compose.yaml 中使用 host.docker.internal
services:
  app:
    image: myapp:latest
    environment:
      # 连接 Windows 宿主机上的 SQL Server（开发环境）
      DB_HOST: host.docker.internal
      DB_PORT: "1433"
      
      # 连接 Windows 宿主机上的本地 Redis
      REDIS_HOST: host.docker.internal
    
    # 为 Linux 容器显式添加 hosts 记录（Linux 宿主机上需要此配置）
    # Docker Desktop for Windows 会自动添加，Linux 上需手动
    extra_hosts:
      - "host.docker.internal:host-gateway"
```

**在 Linux 宿主机上模拟 `host.docker.internal`：**

```bash
# Linux Docker 没有自动 host.docker.internal，使用 host-gateway
docker run --rm \
  --add-host host.docker.internal:host-gateway \
  alpine ping -c 3 host.docker.internal
```

### WSL2 性能最佳实践

```bash
# 1. 项目文件放在 WSL2 Linux 文件系统（性能差异极大）
# ✅ 好：~/projects/myapp（WSL2 ext4 文件系统）
# ❌ 差：/mnt/c/Users/me/projects（Windows NTFS，跨文件系统）

# 2. 验证文件系统位置
df -h .
# 如果显示 drvfs，说明在 Windows 分区，需迁移到 ~

# 3. Docker Desktop 设置
# Settings → Resources → WSL Integration
# 只启用需要使用 Docker 的 WSL2 发行版

# 4. 定期清理 Docker 资源
docker system prune -af --volumes
```

---

# 附件A：指令速查表

## 《Docker & Network 指令全能速查表》

### 镜像管理

```bash
# ── 构建 ──────────────────────────────────────────────────
docker build -t myapp:v1.0 .                    # 基础构建
docker build --no-cache -t myapp:v1.0 .          # 强制重新构建（跳过缓存）
docker build --target builder -t myapp:dev .     # 指定多阶段构建的目标 stage
docker build --build-arg NODE_ENV=prod .         # 传递构建参数
docker buildx build --platform linux/amd64,linux/arm64 . # 多平台构建

# ── 查看 ──────────────────────────────────────────────────
docker images                                    # 列出所有镜像
docker image ls -a                               # 包含中间层
docker image inspect myapp:v1.0                  # 查看镜像详情（JSON）
docker history myapp:v1.0                        # 查看镜像层历史

# ── 清理 ──────────────────────────────────────────────────
docker rmi myapp:v1.0                            # 删除指定镜像
docker image prune                               # 删除所有悬空镜像（dangling）
docker image prune -a                            # 删除所有未使用镜像

# ── 传输 ──────────────────────────────────────────────────
docker save myapp:v1.0 | gzip > myapp.tar.gz    # 导出镜像
docker load < myapp.tar.gz                       # 导入镜像
docker tag myapp:v1.0 registry.example.com/myapp:v1.0  # 打标签
docker push registry.example.com/myapp:v1.0     # 推送到仓库
```

### 容器生命周期

```bash
# ── 运行 ──────────────────────────────────────────────────
docker run -d --name web nginx:alpine            # 后台运行，命名容器
docker run -it --rm ubuntu bash                  # 交互式，退出自动删除
docker run -p 127.0.0.1:8080:80 nginx           # 安全端口映射（仅本机）
docker run -v mydata:/data nginx                 # 挂载 Named Volume
docker run -v $(pwd)/config:/etc/config:ro nginx # Bind Mount（只读）
docker run --init myapp                          # 启用 tini init
docker run --user 1001:1001 myapp               # 指定运行用户
docker run --read-only myapp                     # 只读文件系统
docker run --memory 512m --cpus 1.0 myapp       # 资源限制
docker run --sysctl net.core.somaxconn=65535 nginx # 内核参数
docker run --env-file .env myapp                 # 从文件加载环境变量
docker run --restart unless-stopped myapp        # 自动重启策略

# ── 状态管理 ──────────────────────────────────────────────
docker ps                                        # 运行中的容器
docker ps -a                                     # 所有容器（含停止）
docker ps --format "table {{.Names}}\t{{.Status}}\t{{.Ports}}"  # 格式化输出
docker stop web                                  # 优雅停止（SIGTERM → SIGKILL）
docker stop -t 30 web                            # 指定超时时间（秒）
docker kill web                                  # 强制停止（SIGKILL）
docker restart web                               # 重启
docker rm web                                    # 删除已停止容器
docker rm -f web                                 # 强制删除（即使运行中）

# ── 调试 ──────────────────────────────────────────────────
docker exec -it web bash                         # 进入运行中容器
docker exec -it web sh -c "env | sort"          # 查看环境变量
docker logs web                                  # 查看日志
docker logs -f web                               # 实时追踪日志
docker logs --tail 100 -f web                   # 最后100行实时追踪
docker logs --since 1h web                       # 最近1小时日志
docker inspect web                               # 查看容器详情
docker stats                                     # 实时资源监控
docker stats --no-stream                         # 单次快照
docker top web                                   # 容器内进程列表
docker diff web                                  # 查看文件系统变更
docker cp web:/app/log.txt ./log.txt            # 从容器复制文件
docker cp ./config.yaml web:/app/config.yaml    # 复制文件到容器

# ── 清理 ──────────────────────────────────────────────────
docker container prune                           # 删除所有已停止容器
docker system prune                              # 删除悬空镜像+停止容器+无用网络
docker system prune -af --volumes               # 核武器：彻底清理（慎用！）
docker system df                                 # 查看 Docker 磁盘使用
```

### 网络管理

```bash
# ── 查看 ──────────────────────────────────────────────────
docker network ls                                # 列出所有网络
docker network inspect mynet                     # 查看网络详情（含连接的容器）
docker network inspect bridge --format '{{json .IPAM.Config}}' # 查看 IP 配置

# ── 创建 ──────────────────────────────────────────────────
docker network create mynet                      # 创建 bridge 网络
docker network create \
  --driver bridge \
  --subnet 192.168.100.0/24 \
  --gateway 192.168.100.1 \
  mynet                                          # 自定义子网

docker network create \
  --driver overlay \
  --attachable \
  my_overlay                                     # 跨主机 overlay（Swarm）

# ── 连接/断开 ─────────────────────────────────────────────
docker network connect mynet web                 # 将运行中容器连接到网络
docker network disconnect mynet web              # 断开连接
docker network rm mynet                          # 删除网络
docker network prune                             # 删除所有未使用网络

# ── iptables 查看（需要宿主机执行）──────────────────────────
iptables -t nat -L -n --line-numbers | grep DOCKER  # 查看 Docker NAT 规则
iptables -L DOCKER -n                           # 查看 Docker filter 规则
```

### Volume 管理

```bash
# ── 基础操作 ──────────────────────────────────────────────
docker volume ls                                 # 列出所有 Volume
docker volume inspect mydata                     # 查看 Volume 详情
docker volume create mydata                      # 创建 Volume
docker volume rm mydata                          # 删除 Volume
docker volume prune                              # 删除所有未使用 Volume

# ── 备份与恢复 ────────────────────────────────────────────
# 备份：挂载 Volume，压缩到宿主机
docker run --rm \
  -v mydata:/source:ro \
  -v $(pwd)/backup:/backup \
  alpine tar czf /backup/mydata-$(date +%Y%m%d).tar.gz -C /source .

# 恢复：解压到新 Volume
docker run --rm \
  -v mydata_new:/target \
  -v $(pwd)/backup:/backup:ro \
  alpine tar xzf /backup/mydata-20240101.tar.gz -C /target
```

### Docker Compose

```bash
# ── 基础操作 ──────────────────────────────────────────────
docker compose up -d                             # 后台启动所有服务
docker compose up -d web                         # 只启动指定服务
docker compose down                              # 停止并删除容器、网络
docker compose down -v                           # 同时删除 Volume（⚠️ 数据丢失！）
docker compose restart web                       # 重启指定服务
docker compose pull                              # 拉取最新镜像

# ── 查看状态 ──────────────────────────────────────────────
docker compose ps                                # 查看所有服务状态
docker compose logs -f                           # 实时查看所有服务日志
docker compose logs -f web db                   # 查看指定服务日志
docker compose top                               # 查看进程

# ── 调试与执行 ────────────────────────────────────────────
docker compose exec web bash                     # 进入运行中的服务容器
docker compose run --rm web env                 # 临时运行命令（新容器）
docker compose config                            # 验证并查看最终配置（含变量替换）

# ── 构建 ──────────────────────────────────────────────────
docker compose build                             # 构建所有服务镜像
docker compose build --no-cache web             # 不使用缓存构建指定服务
docker compose up -d --build                    # 构建并启动
```

---

# 附件B：容器网络排障指南

## 《容器网络排障极简指南》

### 排障决策树

```
容器网络问题
├── 1. 容器无法启动？
│   └── docker logs <container>  →  查看错误原因
│
├── 2. 容器启动但无法对外提供服务？
│   ├── docker ps  →  检查端口映射是否正确
│   ├── ss -tlnp | grep <port>  →  确认宿主机监听地址
│   └── curl localhost:<port>  →  宿主机本地测试
│
├── 3. 容器间无法通信？
│   ├── docker network inspect <network>  →  确认同一网络
│   ├── docker exec <c1> ping <c2>  →  测试网络连通性
│   ├── docker exec <c1> nslookup <c2>  →  测试 DNS 解析
│   └── 检查防火墙规则
│
└── 4. 深层问题？
    ├── tcpdump 抓包
    └── nsenter 进入网络命名空间
```

### 基础网络排障命令

```bash
# ── 检查容器 IP 地址 ──────────────────────────────────────
docker inspect web --format '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}'
# 或更详细的信息
docker inspect web --format '{{json .NetworkSettings.Networks}}' | python3 -m json.tool

# ── 检查容器 DNS 配置 ─────────────────────────────────────
docker exec web cat /etc/resolv.conf
# 自定义网络应看到: nameserver 127.0.0.11

# ── 测试容器间连通性 ──────────────────────────────────────
docker exec web ping -c 3 db            # 用容器名 ping
docker exec web curl -v http://db:5432  # 测试端口连通性
docker exec web nc -zv db 5432          # netcat 端口扫描（更快）
docker exec web wget -qO- http://db/health  # HTTP 健康检查

# ── 检查端口监听（宿主机执行）────────────────────────────
ss -tlnp | grep docker                  # 查看 Docker 相关端口
ss -tlnp | grep :8080                   # 查看特定端口
netstat -tlnp | grep docker             # 备选命令

# ── 追踪 DNS 解析 ─────────────────────────────────────────
docker exec web nslookup db
docker exec web nslookup google.com     # 测试外网 DNS
docker exec web dig db                  # 如果容器内有 dig 命令
```

### 使用 `nsenter` 进入容器网络命名空间

`nsenter` 允许在宿主机上直接进入容器的网络命名空间执行命令，无需在镜像中预装工具。

```bash
# ── 获取容器 PID ──────────────────────────────────────────
CONTAINER_PID=$(docker inspect --format '{{.State.Pid}}' web)
echo "Container PID: $CONTAINER_PID"

# ── 进入容器网络命名空间（宿主机工具 + 容器网络）────────────
# -n: 进入 network 命名空间
sudo nsenter -t $CONTAINER_PID -n ip addr show
sudo nsenter -t $CONTAINER_PID -n ip route show
sudo nsenter -t $CONTAINER_PID -n ss -tlnp

# ── 在容器网络命名空间内执行 curl（使用宿主机的 curl 命令）
sudo nsenter -t $CONTAINER_PID -n curl http://db:5432

# ── 同时进入多个命名空间（完全模拟容器内环境）──────────────
# -n: net namespace  -p: pid namespace  -m: mount namespace
sudo nsenter -t $CONTAINER_PID -n -p -m -- bash
# 此时你在一个"几乎完整"的容器环境中，但可以使用宿主机工具

# ── 查看容器内路由表（对比容器外）────────────────────────
sudo nsenter -t $CONTAINER_PID -n ip route
# 输出示例：
# default via 172.18.0.1 dev eth0
# 172.18.0.0/16 dev eth0 proto kernel scope link src 172.18.0.2
```

### 使用 `tcpdump` 深度抓包

```bash
# ── 方法 1：在宿主机上抓容器流量（通过 docker0 bridge）──────
# 找出容器使用的 bridge 接口
docker network inspect myapp_network --format '{{.Options}}' | grep bridge.name
# 或查看 ifconfig/ip addr 找到对应的 br-xxx 接口

# 抓取 bridge 接口上的所有流量
sudo tcpdump -i docker0 -nn -w /tmp/docker_traffic.pcap

# 抓取特定容器的流量（通过 veth pair）
# 1. 找到容器的网卡 ifindex
IFINDEX=$(docker exec web cat /sys/class/net/eth0/iflink)
# 2. 在宿主机上找对应的 veth
ip link | grep "^$IFINDEX:"
# 3. 抓包
sudo tcpdump -i vethXXXXXX -nn

# ── 方法 2：在容器内直接抓包（需要容器内有 tcpdump）──────────
docker exec -it --cap-add NET_ADMIN web tcpdump -i eth0 -nn

# ── 方法 3：使用临时容器共享网络命名空间（推荐）───────────────
# 这是最优雅的方式：不修改目标容器，用工具容器共享其网络
docker run --rm -it \
  --net container:web \        # 共享 web 容器的网络命名空间
  nicolaka/netshoot \          # 包含所有网络工具的调试镜像
  tcpdump -i eth0 -nn -w /tmp/capture.pcap

# nicolaka/netshoot 还包含：
# tcpdump, nmap, netcat, curl, wget, dig, nslookup,
# iperf3, ss, ip, iptables, traceroute, mtr 等

# ── 方法 4：通过 nsenter 在宿主机工具 + 容器网络抓包 ─────────
CONTAINER_PID=$(docker inspect --format '{{.State.Pid}}' web)
sudo nsenter -t $CONTAINER_PID -n \
  tcpdump -i eth0 -nn -w /tmp/capture.pcap port 5432

# 过滤表达式示例：
# port 5432           → 只抓 PostgreSQL 流量
# host 172.18.0.3     → 只抓特定容器的流量
# tcp and not port 22 → 抓 TCP 流量，排除 SSH
```

### `netshoot` 工具箱（推荐添加到工作流）

```bash
# nicolaka/netshoot 是专为 Docker/K8s 网络调试设计的镜像
# 包含几十种网络工具，无需污染生产镜像

# 测试容器 DNS 解析
docker run --rm --net container:web nicolaka/netshoot nslookup db

# 测试网络延迟
docker run --rm --net container:web nicolaka/netshoot mtr db

# 端口扫描
docker run --rm --net container:web nicolaka/netshoot nmap -p 1-1000 db

# 带宽测试（需要在另一个容器上运行 iperf3 server）
docker run --rm --net container:web nicolaka/netshoot iperf3 -c db

# 查看所有网络连接
docker run --rm --net container:web nicolaka/netshoot ss -tlnp
```

### 常见问题与解决方案速查

| 问题现象 | 可能原因 | 排查命令 | 解决方案 |
|---------|---------|---------|---------|
| 容器无法访问外网 | DNS 配置错误/iptables 规则 | `docker exec c1 ping 8.8.8.8` | `docker run --dns 8.8.8.8 ...` |
| 容器名无法解析 | 不在同一自定义网络 | `docker network inspect` | 将两个容器加入同一自定义网络 |
| 宿主机无法访问容器端口 | 端口映射到 127.0.0.1 | `ss -tlnp \| grep port` | 改为 `0.0.0.0:port:port` |
| `docker stop` 需要 10s | PID 1 未处理 SIGTERM | `docker top <c>` 查看 PID | 添加 `--init` 或 Tini |
| 两个 Compose 项目容器无法通信 | 在不同默认网络 | `docker network ls` | 创建共享外部网络 |
| Windows 容器访问宿主机服务失败 | 使用了 localhost | 检查连接字符串 | 使用 `host.docker.internal` |
| 容器内文件权限拒绝 | Bind Mount UID 不匹配 | `ls -ln` 查看文件 UID | 用 `--user` 或 `chown` 匹配 UID |

---

> 📘 **延伸阅读**
> - [Docker 官方文档](https://docs.docker.com)
> - [Docker Networking Deep Dive](https://docs.docker.com/network/)
> - [Tini GitHub](https://github.com/krallin/tini)
> - [nickolaka/netshoot](https://github.com/nicolaka/netshoot)
> - [WSL2 配置文档](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)

---

*文档生成时间：2025 | 版本：v2.0 | 许可：MIT*
