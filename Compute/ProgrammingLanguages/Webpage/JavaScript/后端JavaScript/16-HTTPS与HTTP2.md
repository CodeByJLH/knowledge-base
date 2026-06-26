# 第十六章: Node.js 安全通信与 HTTP/2 多路复用内核

> 基于 Node.js LTS `https` / `http2` 核心源码架构, RFC 7540 (HTTP/2), RFC 8446 (TLS 1.3) 严密推导。
> 默认运行环境为严格模式 (Strict Mode), 所有代码示例均省略 `"use strict"` 字样。

---

## 目录

1. [加密传输底座与多域名证书动态分发内核](#1-加密传输底座与多域名证书动态分发内核)
2. [HTTP/1.1 与 HTTP/2 连接模型物理拓扑分野](#2-HTTP/1.1与HTTP/2连接模型物理拓扑分野)
3. [HTTP/2 高级传输优化与头部压缩内存拓扑](#3-HTTP/2高级传输优化与头部压缩内存拓扑)
4. [综合实战演练 — 纯手工构建高性能安全 HTTP/2 服务器与主动推送沙盒](#4-纯手工构建高性能安全 HTTP/2 服务器与主动推送沙盒)
5. [技术附录](#5-技术附录)

---

## 1. 加密传输底座与多域名证书动态分发内核

### 1.1 `https.createServer` 与 TLS 握手安全上下文实例化

#### 继承链推导

Node.js `https` 模块暴露的 `createServer` 工厂函数实例化的并非一个孤立对象, 其原型继承链在 C++ / JavaScript 边界处呈现出严格的层级结构：

```
https.Server
  └─ tls.Server          (lib/tls.js)
       └─ net.Server     (lib/net.js)
            └─ EventEmitter
```

`https.Server` 在 JavaScript 层通过 `util.inherits(Server, tls.Server)` 完成原型委托, 而 `tls.Server` 本身亦通过相同机制委托至 `net.Server`。这意味着 `https.Server` 实例完整继承了 `net.Server` 的 `listen()`, `close()`, `address()` 等套接字管理方法, 同时在其上层叠加了 TLS 握手状态机的全部控制接口。

#### `options` 的 C++ 层安全上下文封装

调用 `https.createServer(options, callback)` 时, `options` 中的 `key` 与 `cert` 字段在 JavaScript 层被透传至 `tls.createSecureContext(options)`。该函数最终调用 Node.js C++ 绑定层 `crypto/crypto_context.cc` 中的 `SecureContext::Init()`。

在 C++ 层面, `SecureContext` 本质上是对 OpenSSL `SSL_CTX` 结构的封装。其关键执行路径如下：

1. `SSL_CTX_new(TLS_method())` — 分配并初始化一个支持所有 TLS 版本的上下文对象。
2. `SSL_CTX_use_PrivateKey()` — 将 PEM 格式私钥 (`key` 字段) 解析并注册进上下文。
3. `SSL_CTX_use_certificate_chain_file()` / `SSL_CTX_use_certificate()` — 将证书链 (`cert` 字段) 注册进上下文, 包含终端实体证书及全部中间 CA 证书。
4. `SSL_CTX_check_private_key()` — 校验私钥与证书公钥的数学匹配性 (模数一致性验证)。

#### 自签名证书与 `DEPTH_ZERO_SELF_SIGNED_CERT` 阻断机制

标准 TLS 握手中客户端对服务端证书执行链式信任校验, 其本质是一条 X.509 证书链的回溯验证。对于自签名证书：

- 证书的 `Issuer` 字段与 `Subject` 字段完全相同, 意味着它不由任何上级 CA 颁发。
- 客户端操作系统 / 浏览器的受信任根证书存储 (Root CA Store) 中不存在该证书的颁发者条目。
- OpenSSL 在调用 `X509_verify_cert()` 时, 遍历到证书链末端仍无法找到可信锚点 (Trust Anchor), 因此将验证结果标记为 `X509_V_ERR_DEPTH_ZERO_SELF_SIGNED_CERT` (错误码 18)。
- Node.js 将该 OpenSSL 错误码映射为 JavaScript 错误对象, 其 `code` 属性值为字符串 `'DEPTH_ZERO_SELF_SIGNED_CERT'`, 并在客户端连接事件中触发 `'error'` 事件, 物理阻断 TLS 握手后续握手报文的发送。

`Note`: *在开发环境中客户端可通过 `rejectUnauthorized: false` 选项强制跳过证书链校验, 但此举在生产环境中会彻底摧毁 TLS 的认证语义, 绝对不可用于生产部署。*

---

### 1.2 SNI 机制对多域名虚拟主机的套接字解包偏转

#### 物理问题定义

在单 IP 多域名的服务器拓扑中 (例如 IP `203.0.113.1` 同时承载 `alpha.example.com` 与 `beta.example.com`), 服务端在 TCP 层只能感知到目标 IP 和端口 (443), 无法区分请求的目标域名。

然而, TLS 握手必须在 HTTP 报文传输之前完成, 且握手阶段需要服务端提供证书。在 HTTP 报头中携带 `Host` 字段的时机已经晚于证书协商阶段, 因此服务端陷入经典的先有鸡还是先有蛋的困境 —— 不知道目标域名, 就无法选择正确的证书；不完成握手, 就无法读取 HTTP 报头中的域名。

#### SNI 的 RFC 规范级解法

RFC 6066 §3 定义了 TLS 扩展 `server_name` (Extension Type `0x0000`), 即 Server Name Indication。

其核心机制是在 TLS 握手的第一个客户端报文 `ClientHello` 中, 以**明文**形式携带目标主机名。由于 `ClientHello` 在任何加密协商完成之前即被发送, 服务端可以在握手早期阶段读取该扩展字段。

TLS 1.3 (RFC 8446) 中 `ClientHello` 报文的简化字节结构如下：

```
Handshake {
  HandshakeType: client_hello (1)
  ProtocolVersion: TLS 1.3 (0x0303)
  Random: [32 bytes]
  SessionID: [0-32 bytes]
  CipherSuites: [list]
  Extensions: [
    ...
    Extension {
      ExtensionType: server_name (0x0000)
      ServerNameList {
        NameType: host_name (0)
        HostName: "alpha.example.com"  // 明文字符串
      }
    }
    ...
  ]
}
```

#### Node.js `tls` 内核的 SNI 状态机捕获路径

Node.js TLS 内核 (`lib/tls.js`, C++ 层 `crypto/crypto_tls.cc`) 在底层通过 OpenSSL 的 SSL info callback 机制注册了一个 `SSL_CTX_set_tlsext_servername_callback()` 钩子。

当 OpenSSL 状态机解析 `ClientHello` 并发现 `server_name` 扩展时, 该 C++ 回调被触发。Node.js 将其桥接至 JavaScript 层的 `SNICallback(serverName, callback)` 用户钩子。

完整的控制流路径如下：

```
[客户端] TCP 连接建立
    ↓
[客户端] 发送 ClientHello (含 SNI 扩展, 明文 hostname)
    ↓
[服务端 OpenSSL] SSL_CTX_set_tlsext_servername_callback 触发
    ↓
[Node.js C++ 层] TLSWrap::SelectSNIContextCallback()
    ↓
[Node.js JS 层] options.SNICallback(hostname, cb) 用户钩子被调用
    ↓
[用户代码] 根据 hostname 查找对应 SecureContext
    ↓
[用户代码] cb(null, matchedSecureContext) 回调
    ↓
[Node.js C++ 层] 将新的 SecureContext 挂载至当前 SSL 会话
    ↓
[服务端] 使用匹配域名的证书继续完成握手
```

这一机制实现了在单个物理端口 (443) 上, 对不同域名请求动态注入不同 `SecureContext` 的内存级证书热切换, 无需任何额外的 TCP 连接分配开销。

---

## 2. HTTP/1.1与HTTP/2连接模型物理拓扑分野

### 2.1 HTTP/1.1 管道化阻塞模型

HTTP/1.1 在传输层基于单条 TCP 连接的串行请求/响应模型。即便启用了 `Connection: keep-alive` 维持长连接, 也必须严格遵循以下时序约束：

```
TCP 连接 (单条物理通道)
│
├─ [时间槽 T1] → 请求 A 发送 → 等待响应 A
│                               响应 A 到达
├─ [时间槽 T2] → 请求 B 发送 → 等待响应 B
│                               响应 B 到达
├─ [时间槽 T3] → 请求 C 发送 → ...
│
```

**应用层队头阻塞 (Head-of-Line Blocking) 的成因**：

若请求 B 对应一个涉及磁盘 I/O 的慢接口, 则即便请求 C 对应的是一个内存级的极速响应, C 也必须在应用层排队等待 B 的响应完成。这种阻塞发生在 HTTP 语义层, 与 TCP 层无关。

浏览器通过对同一域名并发维持 6 条 TCP 连接来规避此问题, 但这会带来额外的操作系统 TCP 连接资源开销与多次 TLS 握手的延迟成本。

---

### 2.2 HTTP/2 二进制分帧复用模型

HTTP/2 (RFC 7540) 在 TCP 之上引入了一个新的**二进制分帧层 (Binary Framing Layer)**。其核心数据单元从文本行变为固定结构的二进制帧。

#### HTTP/2 帧的通用结构 (RFC 7540 §4.1)

```
+-----------------------------------------------+
|                 Length (24 bits)              |
+---------------+---------------+---------------+
|   Type (8)    |   Flags (8)   |
+-+-------------+---------------+-------------------------------+
|R|                 Stream Identifier (31 bits)                 |
+=+=============================================================+
|                   Frame Payload (0...2^24-1 bytes)           |
+---------------------------------------------------------------+
```

- `Length`: 帧载荷字节数 (不含帧头的 9 字节)。
- `Type`: 帧类型, 如 `0x1` (HEADERS), `0x0` (DATA), `0x5` (PUSH_PROMISE)。
- `Flags`: 类型相关标志位, 如 `END_STREAM (0x1)`, `END_HEADERS (0x4)`。
- `Stream Identifier`: 31 位无符号整数, 标识该帧所属的逻辑虚拟流。**`0` 表示连接级控制帧, 奇数由客户端发起, 偶数由服务端发起 (Server Push)**。

#### 多路复用的物理本质

多条逻辑流的帧在同一物理 TCP 通道中**交错传输 (Interleaving)**：

```
物理 TCP 字节流 (单条连接)
│
├── [Stream 1: HEADERS] → 请求 A 的头部
├── [Stream 3: HEADERS] → 请求 B 的头部
├── [Stream 5: HEADERS] → 请求 C 的头部
├── [Stream 1: DATA]    → 请求 A 的响应数据片段
├── [Stream 3: DATA]    → 请求 B 的响应数据片段
├── [Stream 5: DATA]    → 请求 C 的响应数据片段
├── [Stream 1: DATA, END_STREAM] → 请求 A 完成
│   ...
```

服务端 HTTP/2 状态机根据每个帧头中的 `Stream Identifier` 将帧路由到对应的逻辑流处理器。每个流维护独立的状态机 (idle → open → half-closed → closed), 流之间的读写操作在应用层完全不阻塞。

---

### 2.3 多路复用的 TCP 层反噬机制

这是 HTTP/2 最重要的系统级认知卡点。

HTTP/2 消灭了**应用层**的队头阻塞, 但将自身暴露于更危险的**TCP 层队头阻塞**之下。

**雪崩推导链如下**：

1. HTTP/2 将所有并发请求压缩至单条 TCP 连接。
2. 网络路径上出现丢包。
3. Linux 内核 TCP 协议栈的滑动窗口 (Sliding Window) 重传机制被触发, 内核强制停止对该 TCP 套接字的 `read()` 系统调用派发, 直至丢失的 TCP 段被重传并按序到达。
4. libuv 的 I/O 事件循环对该套接字的 `uv__read()` 回调停止触发。
5. 该物理连接上承载的**所有** HTTP/2 Stream 的数据接收在**同一物理瞬间**全部挂起。

对比 HTTP/1.1 的丢包影响域：HTTP/1.1 客户端并发 6 条 TCP 连接, 丢包仅影响命中丢包网络路径的那 1 条连接上的 1 个请求；HTTP/2 单连接丢包则令当前所有并发请求全部假死。

`Note`: *Google 的 QUIC 协议 (HTTP/3 的底层传输层) 通过将多路复用下沉至 UDP + 独立连接 ID 层来从根本上消灭 TCP 层队头阻塞, 每条逻辑流拥有独立的丢包恢复状态机。*

---

## 3. HTTP/2高级传输优化与头部压缩内存拓扑

### 3.1 `http2.createSecureServer` 与 ALPN 协商

HTTP/2 需要客户端与服务端在 TLS 握手期间就协议版本达成一致。这通过 TLS 扩展 **ALPN (Application-Layer Protocol Negotiation, RFC 7301)** 实现。

ALPN 的握手位置在 TLS `ClientHello` / `ServerHello` 扩展中：

```
ClientHello.Extensions:
  application_layer_protocol_negotiation (0x0010):
    ProtocolNameList: ["h2", "http/1.1"]   // 客户端支持列表, 按优先级排序

ServerHello.Extensions:
  application_layer_protocol_negotiation (0x0010):
    ProtocolName: "h2"                      // 服务端选定的协议
```

Node.js `http2.createSecureServer` 在内部调用 `tls.createSecureContext` 时自动向 `SSL_CTX` 注册 ALPN 回调 (`SSL_CTX_set_alpn_select_cb`), 并将 `['h2', 'http/1.1']` 作为服务端支持的协议列表注入。

TLS 握手完成后, Node.js 通过 `SSL_get0_alpn_selected()` 读取协商结果。若结果为 `"h2"`, 则激活 HTTP/2 分帧层的流控接管；若结果为 `"http/1.1"`, 则回退至 HTTP/1.1 处理路径。

---

### 3.2 HPACK 头部压缩的双表维系内存开销

HTTP/1.1 每个请求均以完整文本形式携带所有头部 (如 `User-Agent`, `Accept-Encoding` 等), 在高并发场景下造成大量冗余字节传输。HTTP/2 通过 **HPACK (RFC 7541)** 算法解决此问题。

#### 静态表 (Static Table)

RFC 7541 附录 A 预定义了 61 个最高频 HTTP 头部条目的静态表, 索引范围为 `[1, 61]`。

| 索引 | 头部名称 | 头部值 |
|------|----------|--------|
| 1 | `:authority` | |
| 2 | `:method` | `GET` |
| 3 | `:method` | `POST` |
| 4 | `:path` | `/` |
| ... | ... | ... |
| 61 | `www-authenticate` | |

发送 `GET /` 请求时, HPACK 编码器可将 `:method: GET` 编码为单字节索引 `0x82` (即 `10000010`, 最高位 `1` 表示已索引表示), `:path: /` 编码为 `0x84`。极端情况下, 一个高频请求的全部头部可被压缩至数字节。

#### 动态表 (Dynamic Table)

首次出现的非静态表头部 (如 `authorization: Bearer <token>`) 在传输后被追加至动态表, 动态表索引从 `62` 开始递增。后续相同头部只需发送其动态表索引。

动态表具有**连接作用域** —— 同一 HTTP/2 连接的客户端与服务端各维护一份互为镜像的动态表副本, 编码器修改动态表时对端解码器必须执行相同的操作以维持同步。

**动态表的内存攻击向量**：

恶意客户端可持续发送包含海量唯一随机值 HTTP 头部的请求 (如 `x-random-{uuid}: {random_value}`), 强制服务端动态表不断追加新条目。由于动态表大小受 `SETTINGS_HEADER_TABLE_SIZE` 参数约束 (默认 4096 字节), 超出限制时旧条目按照 LRU 策略被逐出。

在 Node.js V8 堆内存层面, 频繁的 LRU 逐出意味着大量短生命周期 JavaScript 字符串对象的分配与释放, 加剧 V8 新生代 (Young Generation) 的 Scavenge GC 压力, 并可能在 Old Space 产生内存碎片 —— 这是 HPACK Bomb 的软性攻击路径。

#### 霍夫曼编码层 (Huffman Coding)

HPACK 支持对头部字符串值进行霍夫曼编码 (RFC 7541 附录 B 定义了针对 HTTP 头部优化的符号频率统计霍夫曼码表)。例如字符 `e` 的霍夫曼码为 `00101` (5 bits), 而 ASCII 编码为 8 bits。霍夫曼编码使头部字符串平均压缩至原始长度的约 30%。

---

### 3.3 Server Push 虚拟流生命周期流线

Server Push 允许服务端在客户端尚未发出请求的前提下, 主动向客户端推送关联资源。

#### 帧级别控制流

当服务端决定推送资源时, 触发以下帧序列：

```
服务端 → 客户端:
  PUSH_PROMISE (Stream ID = 主请求 Stream ID, Promised Stream ID = 偶数 N)
    └─ 包含被推送资源的 HEADERS (路径, 方法等)

服务端 → 客户端:
  HEADERS (Stream ID = N)       // 推送响应的头部
  DATA   (Stream ID = N)        // 推送响应的数据
  DATA   (Stream ID = N, END_STREAM) // 流结束
```

关键约束：

- `PUSH_PROMISE` 帧中的 `Promised Stream ID` 必须为**偶数**, 由服务端分配。
- `PUSH_PROMISE` 帧必须在对应主请求的响应完成之前 (即主请求流 `half-closed` 状态之前) 发送。
- 客户端可在任意时刻发送 `RST_STREAM` 帧拒绝被推送的资源流。

#### 被 `RST_STREAM` 重置后的写操作异常

当客户端发送 `RST_STREAM` 帧主动取消一个 Push Stream 时, 服务端的对应 `Http2Stream` 对象状态迁移为 `destroyed`。

在严格模式下, 此后若服务端代码仍对该流执行 `stream.write()` / `stream.end()` 等写操作：

- libuv 层面, 套接字的写队列将检测到流已被标记为无效, 触发回调链式错误传播。
- Node.js `Http2Stream` 的内部 `_write()` 方法检测 `this.destroyed === true`, 抛出 `ERR_HTTP2_INVALID_STREAM` 错误。
- 在严格模式下, 该错误若未被 `try-catch` 或 `stream.on('error', ...)` 捕获, 将沿 `uncaughtException` 链冒泡并终止进程。

`Note`: *安全防御的最小代价是在每次写操作前检查 `stream.destroyed` 布尔值, 并在 `stream` 上注册 `'error'` 事件监听器。*

---

## 4. 纯手工构建高性能安全 HTTP/2 服务器与主动推送沙盒

本节将前述全部机制整合为一个零第三方依赖的完整系统。

### 4.1 目录结构与自签名证书生成

```bash
# 生成私钥与自签名证书 (仅用于本地开发沙盒)
# subjectAltName 使测试域名在本地 DNS 解析下可工作
openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout server.key \
  -out server.cert \
  -days 365 \
  -subj "/CN=localhost" \
  -addext "subjectAltName=DNS:localhost,DNS:alpha.test,DNS:beta.test"
```

### 4.2 完整服务端实现

```javascript
const http2 = require('http2');
const fs    = require('fs');
const path  = require('path');

// --- 安全上下文预加载 ---
// 主证书用于默认 TLS 握手 (当 SNICallback 未命中时的兜底)
// fs.readFileSync 同步读取磁盘, 服务启动阶段可接受阻塞
const defaultSecureContext = http2.createSecureContext({
  key:  fs.readFileSync(path.join(__dirname, 'server.key')),  // OpenSSL SSL_CTX_use_PrivateKey 的 PEM 原料
  cert: fs.readFileSync(path.join(__dirname, 'server.cert')), // OpenSSL SSL_CTX_use_certificate_chain_file 的证书链原料
});

// alpha.test 与 beta.test 的独立 SecureContext
// 在真实生产环境中此处替换为各自域名的 CA 颁发证书
const alphaContext = http2.createSecureContext({
  key:  fs.readFileSync(path.join(__dirname, 'server.key')),
  cert: fs.readFileSync(path.join(__dirname, 'server.cert')),
});

const betaContext = http2.createSecureContext({
  key:  fs.readFileSync(path.join(__dirname, 'server.key')),
  cert: fs.readFileSync(path.join(__dirname, 'server.cert')),
});

// SNI 域名到 SecureContext 的内存映射表
// 查找时间复杂度 O(1), 避免在 TLS 握手热路径上引入线性扫描开销
const SNI_CONTEXT_MAP = new Map([
  ['alpha.test', alphaContext],
  ['beta.test',  betaContext],
]);

// --- SNICallback 实现 ---
// 此函数由 OpenSSL C++ 层在 ClientHello 解析后同步回调
// serverName: 客户端 TLS 扩展 server_name 字段携带的明文主机名
// cb: Node.js 内部 (err, ctx) 回调, 完成后 OpenSSL 将用 ctx 替换当前 SSL 会话的安全上下文
function SNICallback(serverName, cb) {
  // 从内存映射表精确命中目标 SecureContext
  // 若无匹配条目则回退至 defaultSecureContext (null 表示继续使用服务器默认上下文)
  const ctx = SNI_CONTEXT_MAP.get(serverName) || null;
  cb(null, ctx); // 将选定的 SecureContext 注入当前 TLS 握手会话
}

// --- HTTP/2 安全服务器实例化 ---
// http2.createSecureServer 内部自动向 SSL_CTX 注册 ALPN 扩展
// 在 TLS ServerHello 中广播 'h2' 协议支持, 完成 ALPN 协商
const server = http2.createSecureServer({
  key:         fs.readFileSync(path.join(__dirname, 'server.key')),
  cert:        fs.readFileSync(path.join(__dirname, 'server.cert')),
  SNICallback, // 钩入 OpenSSL TLS 扩展 server_name 回调链
  allowHTTP1:  true, // ALPN 协商失败时允许回退至 HTTP/1.1 处理路径
});

// --- HTTP/2 Stream 事件监听 ---
// 'stream' 事件由 HTTP/2 分帧层触发, 当一个完整的 HEADERS 帧集合
// (可能跨多个 CONTINUATION 帧) 被解析为逻辑流时触发
// stream: Http2ServerRequest 的底层 Http2Stream 对象
// headers: HPACK 解压后的头部键值对对象
server.on('stream', (stream, headers) => {
  // :path 伪头部由 HPACK 静态表索引 4 (GET /) 或 5 (POST /) 解压还原
  const requestPath = headers[':path'] || '/';

  // 注册流级别错误捕获器, 防止 RST_STREAM 重置后写操作引发进程崩溃
  // ERR_HTTP2_INVALID_STREAM 与 ERR_HTTP2_STREAM_CANCEL 均在此捕获
  stream.on('error', (err) => {
    // 流错误是 HTTP/2 多路复用的正常运行态, 不应升级为全局异常
    // 仅记录日志, 不做任何重试或重连逻辑
    console.error(`[Stream ${stream.id} Error]`, err.code);
  });

  // 处理首页请求, 触发 Server Push 预推送逻辑
  if (requestPath === '/') {
    handleRoot(stream);
    return;
  }

  // 其余路径返回简单的 200 响应
  if (!stream.destroyed) {
    // respond() 方法触发 HEADERS 帧的 HPACK 编码与发送
    // 'content-type' 将首先在 HPACK 动态表中查找, 若无则追加新条目
    stream.respond({
      ':status':      200,
      'content-type': 'text/plain; charset=utf-8',
    });
    stream.end(`Path: ${requestPath}`); // 触发携带 END_STREAM 标志的 DATA 帧
  }
});

// --- 首页处理器与 Server Push 实现 ---
function handleRoot(stream) {
  // Server Push 的触发顺序必须在主响应 HEADERS 发送之前
  // 即 PUSH_PROMISE 帧必须在主请求流进入 half-closed(local) 状态之前发出

  // pushStream 发起一个偶数 Stream ID 的虚拟推送流
  // Node.js HTTP/2 内核自动分配下一个可用偶数 Stream ID
  stream.pushStream(
    { ':path': '/style.css' }, // PUSH_PROMISE 帧中的被推送资源头部
    (pushErr, pushStream) => {
      // pushErr 在以下情况非 null:
      //   - 客户端通过 SETTINGS { ENABLE_PUSH: 0 } 禁用了 Server Push
      //   - 连接在 pushStream 建立前已被关闭
      if (pushErr) {
        // PUSH_PROMISE 被对端拒绝属于协议层正常行为, 仅记录不抛出
        console.warn('[Server Push Rejected]', pushErr.code);
        respondMain(stream); // 推送失败不影响主响应
        return;
      }

      // 注册推送流的错误监听器
      // 客户端随时可通过 RST_STREAM 取消推送, 必须在此捕获
      pushStream.on('error', (err) => {
        console.warn(`[Push Stream ${pushStream.id} Error]`, err.code);
      });

      // 检查推送流是否已被客户端 RST_STREAM 取消
      // destroyed 标志由 libuv 套接字层在收到 RST_STREAM 帧后同步置位
      if (pushStream.destroyed) {
        respondMain(stream);
        return;
      }

      // 向推送流发送 HEADERS 帧 (响应状态与内容类型)
      pushStream.respond({
        ':status':      200,
        'content-type': 'text/css',
      });

      // 将预压缩的静态 CSS 内容以 Buffer 形式写入推送流
      // Buffer.from 直接操作 V8 堆外内存 (ArrayBuffer), 规避字符串编码开销
      const cssBuffer = Buffer.from('body { margin: 0; font-family: sans-serif; }', 'utf8');

      // 二次销毁检查: pushStream.respond() 是异步的, 在其完成前连接可能已断开
      if (!pushStream.destroyed) {
        // end() 触发携带 END_STREAM 标志位的最后一个 DATA 帧
        // 通知客户端该推送流的虚拟通道已关闭
        pushStream.end(cssBuffer, () => {
          // DATA 帧成功写入 libuv 发送缓冲区后触发此回调
          // 此时不代表客户端已收到, 仅代表已移交操作系统内核 TCP 发送队列
          respondMain(stream);
        });
      } else {
        respondMain(stream);
      }
    }
  );
}

// --- 主响应发送器 ---
function respondMain(stream) {
  // 主流销毁性检查: 在异步推送回调完成后, 主流可能已因客户端断开而销毁
  if (stream.destroyed) return;

  // 发送主响应 HEADERS 帧
  stream.respond({
    ':status':      200,
    'content-type': 'text/html; charset=utf-8',
  });

  const html = `<!DOCTYPE html>
<html>
  <head><link rel="stylesheet" href="/style.css"></head>
  <body><h1>HTTP/2 Server Push Demo</h1></body>
</html>`;

  // 发送携带 END_STREAM 标志的 DATA 帧, 主请求流生命周期结束
  stream.end(html);
}

// --- 服务器级错误处理 ---
// 'error' 事件由 TLS 层或 HTTP/2 会话级别错误触发
// 连接级错误 (如 GOAWAY 帧) 不应导致进程退出
server.on('error', (err) => {
  console.error('[Server Error]', err.message);
});

// 监听端口, 开始接受 TCP 连接
// TLS 握手与 ALPN 协商将在每条新 TCP 连接上自动触发
server.listen(8443, () => {
  console.log('HTTP/2 secure server listening on https://localhost:8443');
  console.log('Test with: curl -k --http2 https://localhost:8443/');
});
```

### 4.3 运行与验证

```bash
# 使用 curl 发送 HTTP/2 请求并查看帧级别详情
# --http2 强制协商 h2; -k 跳过自签名证书校验; -v 显示 TLS 与帧协商过程
curl -k --http2 -v https://localhost:8443/

# 预期输出中应包含:
# * ALPN, offering h2
# * ALPN, server accepted to use h2
# * Using HTTP2, server supports multiplexing
# < HTTP/2 200
```

---

## 5. 技术附录

### 附录 A — HTTP/2 核心帧类型参考矩阵

| 帧类型 | 类型码 | 触发时机 | 核心作用 |
|--------|--------|----------|----------|
| `DATA` | `0x0` | 发送请求体或响应体时 | 承载应用层原始字节负载, `END_STREAM` 标志置位时关闭流的发送方向 |
| `HEADERS` | `0x1` | 发送请求头或响应头时 | 承载经 HPACK 压缩的头部块片段, `END_HEADERS` 标志表示头部块结束 |
| `PRIORITY` | `0x2` | 客户端声明流优先级时 | 携带依赖流 ID 与权重值, 指导服务端分配帧发送时间片 |
| `RST_STREAM` | `0x3` | 任意端异常终止单个流时 | 携带 32 位错误码, 单向销毁指定 Stream ID 的流状态机 |
| `SETTINGS` | `0x4` | 连接建立后双方交换配置时 | 同步 `HEADER_TABLE_SIZE`, `MAX_CONCURRENT_STREAMS`, `INITIAL_WINDOW_SIZE` 等参数 |
| `PUSH_PROMISE` | `0x5` | 服务端发起主动推送时 | 预声明即将推送资源的 Promised Stream ID 及其 HPACK 压缩头部 |
| `PING` | `0x6` | 心跳检测或 RTT 测量时 | 携带 8 字节 opaque 数据, 接收方必须以 `ACK` 标志回射相同载荷 |
| `GOAWAY` | `0x7` | 连接优雅关闭时 | 携带最后处理的 Stream ID 与错误码, 通知对端停止创建新流 |
| `WINDOW_UPDATE` | `0x8` | 接收方释放流控窗口时 | 携带 31 位窗口增量值, 允许发送方继续发送被流控阻塞的数据 |
| `CONTINUATION` | `0x9` | 头部块跨越单帧大小限制时 | 延续 `HEADERS` / `PUSH_PROMISE` 帧的头部块片段 |

---

### 附录 B — TLS 握手状态常数与错误码参考

| 常数 / 错误码 | 层级 | 触发条件 | 处理建议 |
|---|---|---|---|
| `DEPTH_ZERO_SELF_SIGNED_CERT` | OpenSSL X.509 | 服务端证书无 CA 链背书 | 生产环境使用 CA 颁发证书；开发环境可用 `rejectUnauthorized: false` |
| `CERT_HAS_EXPIRED` | OpenSSL X.509 | 证书 `notAfter` 字段早于当前时间 | 部署证书自动续期 (如 ACME / Let's Encrypt) |
| `ERR_SSL_TLSV1_ALERT_NO_RENEGOTIATION` | OpenSSL TLS | 客户端请求 TLS 重协商但服务端禁止 | TLS 1.3 已移除重协商机制, 升级至 TLS 1.3 |
| `ALPN negotiation failed` | TLS 扩展层 | 客户端与服务端支持的协议列表无交集 | 确认 `http2.createSecureServer` 已正确初始化 ALPN 扩展 |
| `ERR_HTTP2_INVALID_STREAM` | Node.js HTTP/2 | 向已销毁流执行写操作 | 写操作前检查 `stream.destroyed`, 注册 `stream.on('error')` |
| `ERR_HTTP2_STREAM_CANCEL` | Node.js HTTP/2 | 流在数据发送完成前被 `RST_STREAM` 取消 | 同上, 属于正常协议行为 |
| `ERR_HTTP2_GOAWAY_SESSION` | Node.js HTTP/2 | 连接收到 `GOAWAY` 帧后仍尝试创建新流 | 监听 `session.on('goaway')` 事件, 停止新流创建 |

---

### 附录 C — 连接模型性能矩阵

| 维度 | HTTP/1.1 Keep-Alive | HTTP/1.1 Pipeline | HTTP/2 多路复用 | HTTP/3 (QUIC) |
|---|---|---|---|---|
| 单连接并发流数 | 1 | 受队头阻塞限制 | 理论无上限 (受 `MAX_CONCURRENT_STREAMS` 约束) | 理论无上限 |
| 应用层队头阻塞 | 存在 | 存在 | 消除 | 消除 |
| TCP 层队头阻塞 | 单连接影响 1 请求 | 单连接影响 1 请求 | 单连接影响全部并发流 | 消除 (UDP 独立流) |
| 头部压缩 | 无 | 无 | HPACK (静态表 + 动态表 + 霍夫曼) | QPACK (HPACK 的 QUIC 适配版) |
| 多域名证书支持 | 依赖 `Host` 头 (明文后) | 同左 | SNI + ALPN 在握手期解决 | 同 HTTP/2 |
| Server Push | 不支持 | 不支持 | 支持 (PUSH_PROMISE 帧) | RFC 9297 支持但默认禁用 |
| TLS 握手轮次 | 2-RTT (TLS 1.2) / 1-RTT (TLS 1.3) | 同左 | 1-RTT (TLS 1.3) | 0-RTT (QUIC 集成 TLS 1.3) |

---

### 附录 D — 核心术语速查表

| 术语 | 定义 | 核心作用 |
|---|---|---|
| `Binary Framing Layer` | HTTP/2 在 TCP 之上引入的二进制帧封装层, 位于 TLS 记录层之上 | 将 HTTP 语义分解为类型化的二进制帧, 实现流级别的交错传输 |
| `Application-Layer Protocol Negotiation (ALPN)` | RFC 7301 定义的 TLS 扩展, 在握手期协商应用层协议 | 在 TLS `ClientHello` / `ServerHello` 中完成 `h2` vs `http/1.1` 的无歧义协商 |
| `HPACK Huffman Encoding` | RFC 7541 定义的 HTTP/2 头部压缩算法的字符串压缩子模块 | 利用 HTTP 头部字符频率统计霍夫曼树, 将头部字符串压缩约 30% |
| `Server Name Indication (SNI)` | RFC 6066 定义的 TLS 扩展, 在 `ClientHello` 中明文携带目标主机名 | 使单 IP 服务器在 TLS 握手阶段按域名动态选择 `SecureContext` |
| `TCP Window HOL Blocking` | TCP 滑动窗口机制在丢包后挂起整条连接的 `read()` 派发 | HTTP/2 多路复用的系统级瓶颈, 丢包时影响连接上所有并发 HTTP/2 流 |
| `http2.createSecureServer` | Node.js `http2` 模块工厂函数 | 创建集成 TLS + ALPN + HTTP/2 分帧层的完整安全 HTTP/2 服务器实例 |
| `SNICallback(hostname, cb)` | Node.js `tls` 模块的 SNI 解析用户钩子 | 在 TLS 握手热路径上按域名动态分发 `SecureContext`, 实现多域名证书路由 |
| `HEADERS Frame` | HTTP/2 帧类型 `0x1` | 承载 HPACK 压缩头部块, 携带请求/响应的元数据 |
| `DATA Frame` | HTTP/2 帧类型 `0x0` | 承载请求体或响应体的原始字节负载 |
| `PUSH_PROMISE Frame` | HTTP/2 帧类型 `0x5` | 服务端预声明 Server Push 资源, 锁定偶数 Stream ID 的推送通道 |
