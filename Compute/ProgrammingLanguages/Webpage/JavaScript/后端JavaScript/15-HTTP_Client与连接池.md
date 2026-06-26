# 第十五章: Node.js 高性能 HTTP 客户端与并发连接池优化内核

---

## 目录

1. [代理连接池核心数据结构与套接字复用内核](#1-代理连接池核心数据结构与套接字复用内核)
2. [核心控制常数对系统级文件描述符的动态挤压](#2-核心控制常数对系统级文件描述符的动态挤压)
3. [高并发微服务场景下的超时熔断防御矩阵](#3-高并发微服务场景下的超时熔断防御矩阵)
4. [具有高精度连接池审计与三态超时熔断的客户端代理系统](#4-具有高精度连接池审计与三态超时熔断的客户端代理系统)
5. [技术附录](#5-技术附录)

---

## 1. 代理连接池核心数据结构与套接字复用内核

### 1.1 freeSockets 与 requests 的双向链表微观物理拓扑

`http.Agent` 并非简单的连接池封装, 而是一台内嵌完整 TCP 会话生命周期管理的有限状态机. 其核心由三张哈希映射表驱动, 每张表以 `"${host}:${port}:${localAddress}:${family}"` 为复合键 (Key), 对应值为一个动态伸缩的 `net.Socket` 实例数组. 理解这三张表的物理语义, 是穿透 Agent 全部行为的先决条件.

**`agent.freeSockets` — 空闲套接字哈希链表**

该映射表挂载的是所有已完成一轮 HTTP 事务 (响应体已被完整消费) 且当前处于活跃空闲 (Idle) 状态的 `net.Socket` 实例. 这些套接字在物理层面对应 Linux 内核中状态为 `ESTABLISHED` 的 TCP 连接 — 它们的 TCP 状态不会因 HTTP 层事务结束而迁移, 内核依然维持着双向全双工通信通道. Agent 通过监听套接字的 `free` 事件将其捕获, 并按以下操作序列处理:

1. 从 `agent.sockets[key]` 数组中移除该套接字引用.
2. 检查 `agent.freeSockets[key]` 数组的当前长度是否小于 `agent.maxFreeSockets`.
3. 若满足条件, 将套接字推入 `agent.freeSockets[key]` 数组末尾, 并注册一次性的 `error` 与 `close` 事件监听器, 防止僵尸套接字污染空闲池.
4. 若超出阈值, 立即对该套接字调用 `.destroy()`, 主动发起 TCP 四次挥手, 该连接在内核中将进入 `TIME_WAIT` 状态.

**`agent.sockets` — 在途活跃套接字链表**

该映射表追踪当前正在执行 HTTP 请求读写事务的全部套接字. 每个条目对应的套接字, 其底层文件描述符 (FD) 已由 libuv 向 Linux 内核申请分配, 并已注册进 epoll 的事件监听集合. Agent 通过该表的长度与 `maxSockets` 进行实时比对, 决定是否允许创建新的物理连接.

**`agent.requests` — 等待请求队列**

该映射表是 Agent 的背压 (Backpressure) 缓冲区, 存储的不是 `net.Socket` 实例, 而是被挂起的 `http.ClientRequest` 实例. 当 `agent.sockets[key].length >= agent.maxSockets` 时, 新到来的 `ClientRequest` 被强制压入 `agent.requests[key]` 队列. 这些请求对象此刻仅存在于 V8 堆内存中, 尚未触发任何 libuv 层面的 I/O 操作, **因此其超时计时器同样不会被 libuv event loop 的 timer phase 所激活** — 这是第 3 节中排队死锁灾难的物理根源.

以下是对 Agent 内部三张核心表在运行时的结构示意:

```
agent (http.Agent 实例, V8 堆内存)
│
├── freeSockets (Object / HashMap)
│   └── "api.svc.com:443::" → [ Socket#3, Socket#7 ]  ← ESTABLISHED, IDLE
│                                 (LIFO 顺序弹出)
│
├── sockets (Object / HashMap)
│   └── "api.svc.com:443::" → [ Socket#1, Socket#2, Socket#4 ]  ← ESTABLISHED, 读写中
│
└── requests (Object / HashMap)
    └── "api.svc.com:443::" → [ ClientRequest#9, ClientRequest#10 ]  ← 纯 V8 堆内存挂起
                                  (FIFO 顺序出列, 等待 Socket 释放)
```

### 1.2 物理 Socket 的重新捕获与未决连接排队时序

当 `http.request(options)` 被调用时, Agent 状态机的决策因果链按以下严格顺序执行.

**阶段 1 — freeSockets 命中检索 (零握手复用路径)**

Agent 首先以当前请求的复合键检索 `freeSockets` 映射表. 若存在可用的空闲套接字:

- 将该套接字从 `freeSockets[key]` 数组末尾弹出 (LIFO 顺序, 优先复用最近活跃的套接字, 以降低 Linux 内核将其回收至 `CLOSE_WAIT` 的概率).
- 将其追加进 `sockets[key]` 数组.
- 直接将该套接字分配给新的 `ClientRequest`. **全程无需向 Linux 内核发起 `connect()` 系统调用**, 三路握手的 RTT 开销被完全旁路.

**阶段 2 — 新建物理连接路径 (libuv 异步握手)**

若 `freeSockets` 中无可用套接字, 且 `sockets[key].length < maxSockets`:

- Agent 调用 `net.createConnection()`, 向 libuv 提交一个 `TCP_CONNECT` 异步 I/O 请求.
- libuv 向 Linux 内核发起 `socket()` 系统调用, 内核为该进程分配一个新的文件描述符 (FD), 将其加入 epoll 实例的监控集合.
- 三路握手完成后, libuv 将 `connect` 事件回调压入 Node.js event loop 的 I/O callbacks phase, 套接字正式进入活跃状态.

**阶段 3 — 请求排队挂起路径 (V8 堆内存滞留)**

若 `sockets[key].length >= maxSockets`:

- 该 `ClientRequest` 实例被追加进 `requests[key]` 数组, 出让主线程执行权.
- 当任意一个属于同一 `key` 的活跃套接字完成其 HTTP 事务并触发 `free` 事件时, Agent 从 `requests[key]` 数组头部 (FIFO) 取出一个挂起请求, 将释放的套接字分配给它, 重新激活该请求的 I/O 生命周期.

```
http.request() 调用
       │
       ▼
[查询 freeSockets[key]]
       │
  ┌────┴────────────────────────────────┐
  │ 命中空闲 Socket                      │ 未命中
  ▼                                     ▼
LIFO 弹出 Socket              [检查 sockets[key].length]
移入 sockets[key]                        │
直接分配给 ClientRequest        ┌─────────┴─────────┐
(零握手开销)                    │ < maxSockets       │ >= maxSockets
                               ▼                    ▼
                          libuv socket()       ClientRequest 压入
                          FD 分配             requests[key] 队列
                          epoll 注册          (纯 V8 堆, 无 FD 分配)
                          三路握手             等待 free 事件驱动出列
```

---

## 2. 核心控制常数对系统级文件描述符的动态挤压

### 2.1 maxSockets 的物理防御闸门与句柄耗尽灾难

`agent.maxSockets` 的默认值为 `Infinity`. 这个看似宽松的默认值在高并发场景下是一柄精准的双面刃.

**`Infinity` 默认值的崩溃路径推导**

设系统在 T0 时刻接受一个每秒 10000 次的请求洪峰 (对下游同一微服务). 由于 `maxSockets = Infinity`, Agent 不会将任何请求压入 `requests` 队列, 而是对每一个请求立即尝试新建物理连接. 这意味着:

- 在 T0 ~ T0+1ms 的时间窗口内, Node.js 主线程将向 libuv 批量提交数千个 `TCP_CONNECT` I/O 请求.
- libuv 将同步地向 Linux 内核发起等量的 `socket()` 系统调用.
- Linux 内核的 FD 分配依赖于进程的 `rlimit` 资源限制. 标准 Linux 发行版的默认值为 `ulimit -n = 1024`. 即使经过调优的生产服务器通常也设置为 `65535`.
- 当分配的 FD 总数 (含 stdin/stdout/stderr 及所有其他文件句柄) 触碰上限时, 内核拒绝后续的 `socket()` 调用, libuv 收到 `EMFILE` 错误码.
- Node.js 进程将抛出 **`Error: EMFILE, too many open files`** 并硬崩溃, 整个服务实例下线.

**工业级 `maxSockets` 安全边界推导**

安全上限的计算公式如下:

```
maxSockets_safe = (ulimit_n - fd_reserved) / downstream_host_count

fd_reserved = 512   // 为日志文件, 配置文件, 数据库连接等预留句柄
```

对于 `ulimit -n = 65535`, 单一下游宿主的推荐上限约为 `(65535 - 512) / 1 ≈ 500 ~ 1000`. 工业实践中通常将其锁定为 **`100 ~ 256`** 以留出充足的安全边际, 并结合请求队列 (`requests`) 的背压机制来平滑洪峰.

```javascript
const http = require("http");

// 以 200 为工业级安全上限, 为单一下游宿主配置 Agent
// 此值由 ulimit -n 减去预留句柄后除以下游宿主数量得出
// 超过此值的并发请求将进入 requests 队列, 而非触发内核 EMFILE
const agent = new http.Agent({
  keepAlive: true,
  maxSockets: 200,      // Linux 内核 FD 防御闸门
  maxFreeSockets: 50,   // 潮汐退潮后的空闲保留水位
});
```

### 2.2 maxFreeSockets 引发的 TIME_WAIT 内存投毒与僵尸连接

`maxFreeSockets` 的默认值为 `256`. 对该参数的错误配置会通过 TCP 协议栈的 `TIME_WAIT` 状态向系统注入一种隐性的端口耗尽毒素.

**`TIME_WAIT` 状态迁移的物理机制**

TCP 规范 (RFC 793) 规定, 主动发起关闭的一方在发送最后的 `FIN` 包并收到对端的 `ACK` 后, 不会立即释放该四元组 (src_ip, src_port, dst_ip, dst_port), 而是进入 `TIME_WAIT` 状态, 持续时间为 **2 × MSL (Maximum Segment Lifetime)**, 在 Linux 内核中该值通常为 **60 秒** (`net.ipv4.tcp_fin_timeout`).

`TIME_WAIT` 状态的存在意义在于防止旧连接的延迟数据包污染新连接. 但其副作用是: 在 `TIME_WAIT` 期间, 该本地临时端口 (Ephemeral Port) 被内核持续占用, 无法被重新分配.

**`maxFreeSockets` 配置过低时的端口耗尽推导**

设并发请求洪峰达到峰值时, `agent.sockets` 中同时存在 500 个活跃套接字. 当洪峰在 T1 时刻骤然退去, 这 500 个套接字几乎同时触发 `free` 事件. Agent 尝试将它们转移至 `freeSockets`, 但由于 `maxFreeSockets = 50`, 只有前 50 个能被保留, **剩余 450 个将被 Agent 主动调用 `.destroy()` 强制关闭**.

这 450 个被主动关闭的连接将在 Linux 内核中产生 450 个处于 `TIME_WAIT` 状态的四元组. 在接下来的 60 秒内, 这 450 个本地临时端口被内核持续锁定. Linux 内核的临时端口范围默认为 `32768 ~ 60999` (共约 28000 个端口). 若业务流量持续高位运行, 新一轮洪峰产生的 `.destroy()` 调用将持续消耗临时端口池, 最终导致后续新建连接时内核无端口可分配, 抛出 **`EADDRNOTAVAIL: address not available`** 错误, 完成对系统连接能力的反向投毒.

```
高并发洪峰退去
       │
       ▼
500 个 Socket 触发 free 事件
       │
       ▼
Agent 检查 freeSockets[key].length < maxFreeSockets (50)?
       │
  ┌────┴──────────────────────────────────────────┐
  │ 前 50 个: 满足条件                              │ 后 450 个: 超出阈值
  ▼                                               ▼
保留进 freeSockets[key]                       socket.destroy()
(ESTABLISHED, IDLE)                          TCP 四次挥手
                                             Linux 内核 → TIME_WAIT
                                             临时端口被锁定 60s
                                                   │
                                                   ▼
                                          端口池耗尽 → EADDRNOTAVAIL
```

**`maxFreeSockets` 的工业级配置策略**

`maxFreeSockets` 的合理值应与 `maxSockets` 保持协调. 推荐将其设置为 `maxSockets` 的 **25% ~ 50%**, 以在长连接复用收益与 `TIME_WAIT` 端口压力之间取得平衡:

```javascript
// maxFreeSockets 设为 maxSockets 的 25%, 防止潮汐退潮时的端口耗尽
// 该比例确保即使 maxSockets 活跃连接全部转为空闲, TIME_WAIT 产生量也在可控范围内
const agent = new http.Agent({
  keepAlive: true,
  maxSockets: 200,
  maxFreeSockets: 50,  // 200 × 25% = 50
  keepAliveMsecs: 15000,  // keepAlive 心跳间隔, 防止空闲连接被中间代理静默关闭
});
```

---

## 3. 高并发微服务场景下的超时熔断防御矩阵

### 3.1 从 Socket 超时到连接超时的时序分野

Node.js HTTP 客户端涉及三个在物理时间维度上完全不同的超时概念, 混淆三者是引发生产级超时防线失效的最常见根源.

**超时类型 1 — 握手超时 `options.timeout`**

`http.request()` 的 `options` 对象接受一个 `timeout` 毫秒数. 其物理语义为: 从 libuv 向内核发起 `connect()` 系统调用起, 到内核收到对端的 `SYN-ACK` 并完成三路握手的最大容忍时限.

此超时的防御对象是**下游服务器宕机或网络链路不通**导致的 `connect()` 永久挂起. 超时触发后, Node.js 将在套接字上触发 `timeout` 事件, **但不会自动销毁套接字** — 调用方必须在 `timeout` 事件回调中手动调用 `request.destroy()`, 否则套接字依然保持挂起.

**超时类型 2 — 套接字读写空闲超时 `socket.setTimeout()`**

`socket.setTimeout(ms)` 设置的是**两次连续 TCP 数据段 (Segments) 到达之间的最大空闲时间间隔**. 其底层实现依赖 libuv 的 `uv_tcp_keepalive` 或用户空间定时器: 每当套接字接收到任何数据时, 该计时器被重置.

此处存在一个高频认知误区: 在传输大文件或流式响应时, 只要数据包持续到达 (哪怕极其缓慢), `socket.setTimeout()` 就会被不断重置, **永远无法触发超时**. 因此, 该超时无法作为整个 HTTP 请求总时长的上界防线.

**超时类型 3 — 请求总时长超时 `request.setTimeout()`**

`request.setTimeout(ms, callback)` 从**套接字被分配给该 `ClientRequest` 的时刻**起开始计时, 到响应体流完全结束 (`res.on('end')` 触发) 为止. 这是唯一能够对整个 HTTP 事务的端到端时长施加硬性上界的机制.

Note: *`request.setTimeout()` 的计时起点是 socket 分配完成的时刻, 而不是 `http.request()` 被调用的时刻. 若请求在 `agent.requests` 队列中等待 socket 分配的阶段, 该计时器尚未启动 — 这意味着排队等待时间不被计入请求超时, 见 3.2 节的深度推导.*

| 超时类型 | 计时起点 | 计时终点 | 防御目标 | 可否防御慢响应 |
|---|---|---|---|---|
| `options.timeout` | `connect()` 发起 | 三路握手完成 (`SYN-ACK`) | 下游宕机/不可达 | 否 |
| `socket.setTimeout()` | 上次数据包到达 | 当前时刻无数据 | 空闲连接死锁 | 否 (持续传输时不断重置) |
| `request.setTimeout()` | socket 分配完成 | `res.on('end')` 触发 | HTTP 事务总时长 | 是 |

### 3.2 排队死锁导致的事件循环挂起与双向熔断闭环

**排队死锁的物理因果链**

考虑以下场景: `maxSockets = 10`, 下游服务响应时间从正常的 50ms 恶化至 5000ms (上游响应变慢). 此时:

1. 10 个活跃 socket 全部被慢响应长期占用, `agent.sockets[key].length = 10`.
2. 新到来的请求不断被压入 `agent.requests[key]` 队列. 设积压量为 500.
3. 这 500 个 `ClientRequest` 实例仅存在于 V8 堆内存中, **没有任何一个 FD 被分配, 没有任何 libuv I/O 操作处于活跃状态**.
4. 调用方为每个请求设置了 `socket.setTimeout(3000)`. 但由于这些请求从未获得 socket, 该超时计时器从未被 libuv 创建和注册, 永远不会触发.
5. 结果是: 500 个 `ClientRequest` 闭包永久悬挂在 V8 堆内存中, 其关联的回调函数、捕获的外部变量全部无法被 GC 回收. 随着积压持续增长, Node.js 进程内存持续上涨, 最终触发 V8 堆内存 OOM 崩溃, 或因 event loop 被大量闭包处理任务占满而产生假死.

**主动队列超时清除 (Queue Timeout Eviction) 的必要性**

上述灾难的根本原因在于: **socket 超时防线的触发前提是请求已被分配到物理 socket**, 而排队挂起的请求根本未触达该前提. 因此, 必须在 `http.request()` 调用后立即启动一个**独立的用户空间定时器**, 该定时器不依赖 socket 分配状态, 纯粹由时钟驱动. 若在设定时限内请求仍未获得 socket 并完成响应, 则主动调用 `request.destroy()` 将其从 `requests` 队列中移除, 并强制释放其占用的 V8 堆内存闭包链.

```
下游响应变慢 (5000ms)
       │
       ▼
10 个活跃 Socket 全部长期占用
       │
       ▼
新请求持续压入 requests[key] 队列
       │
       ▼
socket.setTimeout() 永远无法触发 (无 socket 分配)
       │
       ▼
500 个 ClientRequest 闭包永久悬挂于 V8 堆
       │
       ▼
内存持续增长 → OOM / 事件循环假死
       │
       ▼ (防御路径)
在 http.request() 调用后立即启动独立用户空间定时器
超时后调用 request.destroy()
强制从 requests[key] 队列移除
释放 V8 堆内存闭包链 → Fail-Fast
```

---

## 4. 具有高精度连接池审计与三态超时熔断的客户端代理系统

以下代码综合了前三节的全部底层机制, 构建一个零第三方依赖的企业级高性能 HTTP 客户端请求代理调度系统. 所有代码在严格模式下运行 (全局隐式启用, 代码块内不显式声明).

```javascript
const http = require("http");

// ─────────────────────────────────────────────────────────────────────────────
// Agent 配置区
// ─────────────────────────────────────────────────────────────────────────────

const agent = new http.Agent({
  keepAlive: true,          // 启用 HTTP/1.1 长连接, 触发 freeSockets 复用路径
  maxSockets: 64,           // 单宿主最大并发 FD 上限, 超出请求强制进入 requests 队列
                            // [FD 分配状态预测] 64 个 FD 被 epoll 持续监控
  maxFreeSockets: 16,       // 保留的 ESTABLISHED+IDLE 套接字数, 取 maxSockets 的 25%
                            // [TCP 状态机端口占用极性转换判定] 超出此值的套接字将触发
                            // .destroy() 使内核进入 TIME_WAIT, 占用临时端口 60s
  keepAliveMsecs: 15000,    // TCP keepalive 探针间隔 15s, 防止中间代理静默关闭空闲连接
  timeout: 3000,            // 三路握手超时 3s, 防御下游宕机导致的 connect() 永久挂起
                            // [libuv 异步 I/O 定时器检查点活跃状态追踪] 此定时器在
                            // libuv 的 timers phase 注册, connect() 完成即自动解除
});

// ─────────────────────────────────────────────────────────────────────────────
// 连接池状态高精度审计定时器
// ─────────────────────────────────────────────────────────────────────────────

// [V8 堆内存请求队列链表指针移位追踪] 每 500ms 采样一次 agent 内部三张映射表
// 以 host:port 键聚合打印当前活跃套接字数 (FD 已分配) 与排队挂起数 (纯 V8 堆)
const auditTimer = setInterval(() => {
  const activeSockets = Object.entries(agent.sockets).reduce(
    (sum, [, list]) => sum + list.length,
    0
  );
  // [Linux 内核文件描述符 FD 分配状态预测] activeSockets 直接等于当前被 epoll
  // 监控的 FD 数量, 接近 maxSockets 时说明 FD 分配压力趋于饱和
  const queuedRequests = Object.entries(agent.requests).reduce(
    (sum, [, list]) => sum + list.length,
    0
  );
  // [V8 堆内存请求队列链表指针移位追踪] queuedRequests 大于 0 说明存在纯 V8 堆
  // 挂起的 ClientRequest 实例, socket 超时防线对其无效, 必须依赖队列超时清除机制
  const idleSockets = Object.entries(agent.freeSockets).reduce(
    (sum, [, list]) => sum + list.length,
    0
  );

  process.stdout.write(
    `[Agent Audit] active=${activeSockets}/${agent.maxSockets}` +
    ` | queued=${queuedRequests} | idle=${idleSockets}/${agent.maxFreeSockets}\n`
  );
}, 500);

// 审计定时器不阻止进程退出
auditTimer.unref();

// ─────────────────────────────────────────────────────────────────────────────
// 三态超时熔断包装函数
// ─────────────────────────────────────────────────────────────────────────────

/**
 * dispatchRequest — 工业级 HTTP 请求代理调度函数
 *
 * 同时对抗三种超时灾难:
 *   T1: 物理建连超时 (options.timeout, 由 Agent 配置层处理)
 *   T2: 套接字读写空闲超时 (socket.setTimeout)
 *   T3: JS 内部队列排队挂起超时 (Queue Timeout Eviction, 本函数核心创新点)
 *
 * @param {object} reqOptions  - http.request() 兼容选项对象
 * @param {number} socketIdleTimeout  - T2 超时阈值 (ms), 空闲无数据最大容忍时限
 * @param {number} totalRequestTimeout - T3+T2 超时阈值 (ms), 从调用本函数起的绝对时限
 * @returns {Promise<{statusCode, headers, body}>}
 */
function dispatchRequest(reqOptions, socketIdleTimeout = 5000, totalRequestTimeout = 10000) {
  return new Promise((resolve, reject) => {

    // [libuv 异步 I/O 定时器检查点活跃状态追踪]
    // T3 队列挂起超时定时器: 在 http.request() 调用前立即启动
    // 此定时器与 socket 分配状态完全解耦, 在 libuv timers phase 独立计时
    // 无论请求是否获得 socket, 到期后均强制执行 Fail-Fast
    let destroyed = false;

    const totalTimer = setTimeout(() => {
      // [V8 堆内存请求队列链表指针移位追踪]
      // request.destroy() 将触发 Agent 内部的 cleanup 逻辑:
      // 若请求仍在 requests[key] 队列中 (未获得 socket), Agent 会将其从队列移除,
      // 释放该 ClientRequest 实例持有的全部 V8 堆内存闭包引用
      // 若请求已获得 socket, Agent 会将该 socket 从 sockets[key] 移除并调用
      // socket.destroy(), 使内核发起 TCP RST, 绕过四次挥手直接回收 FD
      if (!destroyed) {
        destroyed = true;
        req.destroy(new Error(`Request total timeout after ${totalRequestTimeout}ms`));
      }
    }, totalRequestTimeout);

    const req = http.request(
      { ...reqOptions, agent },
      (res) => {
        const chunks = [];

        // [libuv 异步 I/O 定时器检查点活跃状态追踪]
        // T2 套接字读写空闲超时: socket 分配后立即设置, 依赖 libuv 内部的
        // uv__io_check_timeouts 机制, 每个 event loop tick 检查是否超过阈值
        // 注意: 每次 data 事件触发时 libuv 自动重置此计时器
        res.socket.setTimeout(socketIdleTimeout, () => {
          if (!destroyed) {
            destroyed = true;
            // [TCP 状态机端口占用极性转换判定]
            // 此处调用 req.destroy() 而非 res.destroy(), 确保 Agent 能正确执行
            // sockets[key] 的引用清理, 防止活跃套接字计数泄漏导致 FD 永久占用
            req.destroy(new Error(`Socket idle timeout after ${socketIdleTimeout}ms`));
          }
        });

        res.on("data", (chunk) => chunks.push(chunk));

        res.on("end", () => {
          if (destroyed) return;
          clearTimeout(totalTimer);
          resolve({
            statusCode: res.statusCode,
            headers: res.headers,
            body: Buffer.concat(chunks).toString("utf8"),
          });
        });
      }
    );

    // T1 物理建连超时: 由 Agent 的 options.timeout = 3000 配置统一处理
    // 此处仅需在 timeout 事件中调用 destroy() 完成清理, 否则套接字持续挂起
    req.on("timeout", () => {
      // [Linux 内核文件描述符 FD 分配状态预测]
      // req.destroy() 触发后, 若 socket() 系统调用已完成但 connect() 仍挂起,
      // libuv 将向内核发送 TCP RST, 内核立即回收 FD, 不经历 TIME_WAIT
      if (!destroyed) {
        destroyed = true;
        req.destroy(new Error("TCP connect timeout after 3000ms"));
      }
    });

    req.on("error", (err) => {
      clearTimeout(totalTimer);
      // [V8 堆内存请求队列链表指针移位追踪]
      // 在严格模式下, 若此 Agent 已被销毁 (agent.destroy() 已调用),
      // 向其追加新请求将导致 V8 抛出 TypeError: Cannot read properties of undefined
      // 因为 Agent.prototype.addRequest() 尝试读取已被清空的 freeSockets/sockets 对象
      // 该异常边界在严格模式下不可被静默抑制, 必须通过 error 事件在此处捕获
      if (!destroyed) {
        reject(err);
      }
    });

    req.end();
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 并发压测沙盒
// ─────────────────────────────────────────────────────────────────────────────

// 模拟 80 个并发请求同时发出, 超过 maxSockets=64 的部分 (16 个) 将进入 requests 队列
// 触发 Queue Timeout Eviction 防线的实际验证场景
async function runStressTest() {
  const reqOptions = {
    hostname: "httpbin.org",
    port: 80,
    path: "/delay/2",  // 模拟下游 2s 延迟响应
    method: "GET",
  };

  const tasks = Array.from({ length: 80 }, (_, i) =>
    dispatchRequest(reqOptions, 4000, 8000)
      .then((res) => `[OK #${i}] status=${res.statusCode}`)
      .catch((err) => `[ERR #${i}] ${err.message}`)
  );

  const results = await Promise.allSettled(tasks);
  results.forEach((r) => console.log(r.value ?? r.reason));

  // 测试结束后显式销毁 Agent, 释放全部 ESTABLISHED 套接字持有的 FD
  // [Linux 内核文件描述符 FD 分配状态预测]
  // agent.destroy() 将遍历 freeSockets 和 sockets 两张表, 对每个套接字调用
  // socket.destroy(), 触发 TCP FIN/RST, 内核回收全部关联 FD, epoll 监控集合清空
  agent.destroy();
  clearInterval(auditTimer);
}

runStressTest().catch(console.error);
```

---

## 5. 技术附录

### 5.1 `http.Agent` 核心控制属性速查表

| 属性 / 方法 | 类型 | 默认值 | 物理语义 | 触发时机 |
|---|---|---|---|---|
| `agent.maxSockets` | `number` | `Infinity` | 单宿主最大并发活跃 FD 数上限. 超出后新请求进入 `requests` 队列, 不再向内核申请 `socket()` 系统调用. | `addRequest()` 调用时实时比对 `sockets[key].length` |
| `agent.maxFreeSockets` | `number` | `256` | 空闲 `freeSockets` 池的最大保留容量. 超出后多余的空闲套接字被 `.destroy()`, 迫使内核进入 `TIME_WAIT`. | 套接字触发 `free` 事件被移入 `freeSockets` 时 |
| `agent.keepAliveMsecs` | `number` | `1000` | TCP keepalive 探针发送间隔 (ms). 防止中间代理或防火墙静默关闭空闲长连接. | 套接字加入 `freeSockets` 池时由 libuv 设置 |
| `agent.sockets` | `object` | `{}` | 当前所有在途活跃套接字的哈希映射. 值数组长度 = 已分配的 FD 数量. | 实时动态, 可直接读取用于审计 |
| `agent.freeSockets` | `object` | `{}` | 当前所有空闲待复用套接字的哈希映射. 键为宿主复合键, 值为 `net.Socket` 数组 (LIFO). | 实时动态, 可直接读取用于审计 |
| `agent.requests` | `object` | `{}` | 等待 socket 分配的挂起 `ClientRequest` 实例队列 (FIFO). 队列中的请求无 FD, 无 libuv I/O. | 实时动态, 可直接读取用于排队压力审计 |
| `socket.setTimeout(ms)` | `method` | — | 设置套接字的读写空闲超时. 两次 TCP 数据段到达间隔超过 `ms` 时触发 `timeout` 事件. 每次收到数据自动重置计时器. | 套接字存在且处于活跃状态时生效 |
| `clientRequest.destroy(err)` | `method` | — | 强制销毁请求及其关联套接字. 若请求仍在 `requests` 队列中则从队列移除; 若已有 socket 则触发 TCP RST. 严格模式下对已销毁 Agent 的请求实例调用此方法会抛出运行时异常. | 主动调用, 通常在超时回调或熔断逻辑中触发 |

### 5.2 Linux TCP 状态与 Agent 行为映射表

| TCP 状态 | Agent 行为触发原因 | 持续时长 | 资源占用影响 |
|---|---|---|---|
| `ESTABLISHED` (IDLE) | 套接字完成 HTTP 事务, 进入 `freeSockets` 池 | 由 `keepAliveMsecs` 与中间代理决定 | 占用 1 个 FD, 1 个 epoll watch |
| `ESTABLISHED` (Active) | 套接字处于 `sockets` 活跃链表, 正在传输数据 | HTTP 事务持续时间 | 占用 1 个 FD, 1 个 epoll watch, 内核发送/接收缓冲区 |
| `TIME_WAIT` | `maxFreeSockets` 超限触发 `.destroy()`, Agent 主动关闭连接 | 默认 60s (`2 × MSL`) | 不占用 FD, 但锁定临时端口 (Ephemeral Port) |
| `CLOSE_WAIT` | 对端服务器主动关闭连接, 本端 (Node.js) 尚未调用 `close()` | 取决于应用层处理速度, 可能永久 | 占用 FD, 需及时检测并调用 `.destroy()` |
| `SYN_SENT` | `net.createConnection()` 发起, 等待对端 `SYN-ACK` | 最长受 `options.timeout` 限制 | 占用 FD, 处于 libuv connect 等待队列 |

### 5.3 核心术语定义与触发条件速查表

| 术语 | 定义 | 触发条件 | 防御措施 |
|---|---|---|---|
| **Ephemeral Port Exhaustion** | Linux 内核临时端口池 (默认 `32768~60999`) 耗尽, 导致新建 TCP 连接时 `bind()` 失败, 内核返回 `EADDRNOTAVAIL`. | `maxFreeSockets` 配置过低, 大量套接字被 `.destroy()` 进入 `TIME_WAIT` 锁定端口 | 调高 `maxFreeSockets`, 降低 `maxSockets`, 或调整内核 `net.ipv4.ip_local_port_range` |
| **TIME_WAIT Traps** | TCP 主动关闭方在完成四次挥手后进入 `TIME_WAIT` 状态 60s, 期间本地端口被锁定, 无法重用. | Agent 在 `freeSockets` 超限时主动调用 `socket.destroy()` | 合理配置 `maxFreeSockets` 与 `keepAlive`, 减少主动关闭频率 |
| **Queue Timeout Eviction** | 在请求进入 `agent.requests` 队列的同时启动独立用户空间定时器, 超时后主动调用 `request.destroy()` 将其从队列移除. | `sockets[key].length >= maxSockets` 且下游响应持续缓慢导致 socket 长期不释放 | 在每次 `http.request()` 调用后立即启动 `totalRequestTimeout` 定时器 |
| **File Descriptor Squeezing** | Node.js 进程持有的 FD 数量逼近内核 `ulimit -n` 上限, 后续 `socket()` 系统调用失败, 内核返回 `EMFILE`. | `maxSockets = Infinity` 下遭遇请求洪峰, Agent 无限制地向内核申请新 FD | 将 `maxSockets` 锁定为 `(ulimit_n - fd_reserved) / host_count` 的安全边界 |
| **Fail-Fast Topology** | 在超时或错误条件下立即中止请求并释放全部资源 (FD, V8 堆闭包), 不进行重试或等待, 防止级联故障扩散. | 任意超时防线触发 (T1/T2/T3) | 在超时回调中调用 `request.destroy(err)`, 配合 Promise rejection 通知调用方 |

### 5.4 三态超时防线触发矩阵

| 故障场景 | T1 (握手超时) 触发? | T2 (空闲超时) 触发? | T3 (队列超时) 触发? | 最终生效防线 |
|---|---|---|---|---|
| 下游服务器完全宕机 | ✅ (connect 永久挂起) | ✗ (未获得 socket) | ✅ (totalTimer 先到) | T1 或 T3 (竞速) |
| 下游服务器响应缓慢但持续传输数据 | ✗ (握手已完成) | ✗ (持续有数据, 计时器不断重置) | ✅ (totalTimer 到期) | T3 |
| 下游服务器响应后中途停止传输 | ✗ | ✅ (数据包间隔超过阈值) | ✅ (totalTimer 到期) | T2 (通常先到) |
| `maxSockets` 耗尽, 请求在队列挂起 | ✗ (未发起 connect) | ✗ (无 socket) | ✅ (totalTimer 先到) | **仅 T3 有效** |
| 正常请求, 在超时前完成 | ✗ | ✗ | ✗ (被 `clearTimeout` 清除) | 无触发, 正常 resolve |
