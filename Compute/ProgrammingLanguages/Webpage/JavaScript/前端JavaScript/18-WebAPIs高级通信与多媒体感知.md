# 第十八章: Web APIs 高级通信与多媒体感知 (下篇)

---

## 目录

1. [高并发与全双工网络通信流](#1-高并发与全双工网络通信流)
2. [多媒体&流式数据&本地沙盒文件系统](#2-多媒体&流式数据&本地沙盒文件系统)
3. [设备感知&边界安全&状态凭证](#3-设备感知&边界安全&状态凭证)
4. [核心术语与接口速查表](#4-核心术语与接口速查表)

---

## 1. 高并发与全双工网络通信流

### 1.1 三大通信模型的底层对垒

在选择网络通信模型之前, 必须从协议栈层面理解每种方案的物理约束。

| 维度 | SSE | WebSocket | WebRTC |
|---|---|---|---|
| 传输层协议 | TCP (HTTP/1.1 或 HTTP/2) | TCP (HTTP Upgrade) | UDP (DTLS + SRTP) |
| 通信方向 | 单向 (Server → Client) | 全双工双向 | P2P 全双工 |
| 连接复用 | HTTP/2 天然多路复用, HTTP/1.1 占用独立 TCP | 每连接独占一条 TCP | ICE 通道独立于 HTTP 栈 |
| 帧头开销 | 文本协议, 无二进制帧压缩 | 2 ~ 14 字节帧头 | SRTP 固定 12 字节 + DTLS 握手 |
| 断线重连 | 原生 `Last-Event-ID` 断点续传 | 需应用层实现退避重连 | 需重新执行完整 ICE 协商 |
| 跨域限制 | 遵循标准 CORS 策略 | 握手阶段遵循 Origin 校验 | 信令通道独立, 媒体流无 CORS 概念 |
| 典型场景 | AI 流式输出, 日志实时推送, 股票行情 | 在线协作, 游戏状态同步 | 视频通话, P2P 大文件传输 |

**核心结论**: SSE 是"服务端主动推"的最低成本方案。WebSocket 是双向低延迟的标准选择。WebRTC 的 UDP 天性使其延迟极限远低于前两者, 但代价是复杂的 ICE/SDP 协商链路。

---

### 1.2 SSE 的流式文本长连接

#### 协议运作逻辑

SSE 本质是一条永不关闭的 HTTP 响应体。服务端将 `Content-Type` 设为 `text/event-stream`, 持续向响应流写入符合规范的文本帧。浏览器内置的 `EventSource` 对象负责解析该帧格式并触发对应事件。

**SSE 帧格式规范:**

```
id: 42\n
event: price-update\n
data: {"symbol":"BTC","price":68000}\n
retry: 3000\n
\n
```

- `id` 字段在连接中断后由浏览器自动附加到重连请求的 `Last-Event-ID` 头, 实现断点续传。
- `retry` 字段覆盖浏览器默认的重连间隔 (默认约 3000ms)。
- 两个 `\n` 标志一帧结束。

#### 生产级客户端架构

```javascript
// 封装一个支持断线重连与多事件类型订阅的 SSE 客户端
class SseClient {
  #url;
  #handlers = new Map(); // 事件类型 → 回调集合
  #es = null;            // 原生 EventSource 实例
  #retryDelay;

  constructor(url, retryDelay = 3000) {
    this.#url = url;
    this.#retryDelay = retryDelay;
  }

  // 注册某个自定义事件类型的处理器
  on(eventType, handler) {
    if (!this.#handlers.has(eventType)) {
      this.#handlers.set(eventType, new Set());
    }
    this.#handlers.get(eventType).add(handler);
    return this; // 支持链式调用
  }

  connect() {
    // EventSource 构造时浏览器自动携带 Cookie 与 Last-Event-ID 头
    this.#es = new EventSource(this.#url, { withCredentials: true });

    // 连接建立后触发, readyState 由 CONNECTING(0) 变为 OPEN(1)
    this.#es.onopen = () => console.info("[SSE] 连接已建立");

    // 服务端未指定 event 字段时归入默认 message 事件
    this.#es.onmessage = (e) => this.#dispatch("message", e.data);

    // 为已注册的每种自定义事件类型绑定原生监听器
    for (const [type] of this.#handlers) {
      if (type === "message") continue; // message 已由 onmessage 处理
      this.#es.addEventListener(type, (e) => this.#dispatch(type, e.data));
    }

    // 网络中断时 readyState 变为 CLOSED(2), 浏览器按 retry 字段自动重连
    // 此处额外监听 error 以便上层感知状态变化
    this.#es.onerror = () => {
      console.warn("[SSE] 连接异常, 浏览器将按 retry 间隔自动重连...");
    };
  }

  #dispatch(type, rawData) {
    const handlers = this.#handlers.get(type);
    if (!handlers) return;
    // 统一在此解析 JSON, 隔离业务代码与帧格式细节
    const payload = JSON.parse(rawData);
    for (const fn of handlers) fn(payload);
  }

  close() {
    this.#es?.close(); // readyState → CLOSED, 不再触发自动重连
  }
}

// --- 使用示例 ---
const client = new SseClient("/api/stream")
  .on("price-update", ({ symbol, price }) => {
    console.log(`${symbol}: $${price}`);
  })
  .on("alert", ({ message }) => {
    console.warn("[Alert]", message);
  });

client.connect();
```

---

### 1.3 WebSocket 的双向二进制通信管道

#### 协议握手机制

WebSocket 握手复用 HTTP 通道完成协议升级, 之后完全脱离 HTTP 语义。

```
// 客户端发起升级请求
GET /ws HTTP/1.1
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==   ← 随机 Base64, 防缓存攻击
Sec-WebSocket-Version: 13

// 服务端确认升级 (HTTP 101 Switching Protocols)
HTTP/1.1 101 Switching Protocols
Upgrade: websocket
Connection: Upgrade
Sec-WebSocket-Accept: s3pPLMBiTxaQ9kYGzzhZRbK+xOo=
// Accept = Base64(SHA-1(Key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"))
// 这个固定 GUID 由 RFC 6455 规范定义, 防止非 WebSocket HTTP 服务误接受升级
```

握手完成后, 双方通过**帧 (Frame)** 交换数据。帧头仅 2 ~ 14 字节, 是 WebSocket 低开销的根本原因。

#### `binaryType` 配置: `blob` vs `arraybuffer`

- `blob`: 适合直接写入磁盘或传递给 `<img>` 的场景, 数据延迟物化 (Lazy)。
- `arraybuffer`: 适合需要**立即操作字节**的场景 (如解密、协议解析), 数据即时可用。

#### 工业级坚固套接字封装

```javascript
// 封装含心跳检测与指数退避重连的 WebSocket 工具类
class RobustSocket {
  #url;
  #ws = null;
  #retryCount = 0;
  #maxRetries;
  #heartbeatTimer = null;
  #onMessage;       // 外部注入的业务消息处理器
  #isManuallyClosed = false; // 区分主动关闭与异常断线

  constructor(url, { maxRetries = 10, onMessage } = {}) {
    this.#url = url;
    this.#maxRetries = maxRetries;
    this.#onMessage = onMessage;
  }

  connect() {
    this.#isManuallyClosed = false;
    this.#ws = new WebSocket(this.#url);

    // 指定以 ArrayBuffer 接收二进制帧, 便于直接操作字节
    this.#ws.binaryType = "arraybuffer";

    this.#ws.onopen = () => {
      console.info("[WS] 连接就绪");
      this.#retryCount = 0;      // 重连成功后归零退避计数器
      this.#startHeartbeat();
    };

    this.#ws.onmessage = ({ data }) => {
      // 收到任何消息都重置心跳计时器, 证明连接仍然存活
      this.#resetHeartbeat();
      this.#onMessage?.(data);
    };

    this.#ws.onclose = () => {
      this.#stopHeartbeat();
      // 仅在非主动关闭时触发重连逻辑
      if (!this.#isManuallyClosed) this.#scheduleReconnect();
    };

    this.#ws.onerror = (err) => {
      // error 事件后必然紧跟 close 事件, 无需在此重复重连
      console.error("[WS] 底层错误", err);
    };
  }

  // --- 心跳检测: 定时发送应用层 Ping, 检测"静默断线" ---
  // 注: WebSocket 协议层有 Ping/Pong 控制帧, 但 Web API 未暴露,
  //     此处以应用层文本消息模拟等效语义
  #startHeartbeat(interval = 20_000) {
    this.#heartbeatTimer = setInterval(() => {
      if (this.#ws.readyState === WebSocket.OPEN) {
        this.#ws.send(JSON.stringify({ type: "ping" }));
      }
    }, interval);
  }

  #stopHeartbeat() {
    clearInterval(this.#heartbeatTimer);
  }

  #resetHeartbeat() {
    this.#stopHeartbeat();
    this.#startHeartbeat();
  }

  // --- 指数退避重连: delay = min(base * 2^n + jitter, maxDelay) ---
  #scheduleReconnect() {
    if (this.#retryCount >= this.#maxRetries) {
      console.error("[WS] 已达最大重试次数, 放弃重连");
      return;
    }
    // 引入随机抖动 (Jitter) 避免大量客户端在服务恢复时同时重连 (惊群效应)
    const jitter = Math.random() * 1000;
    const delay = Math.min(500 * 2 ** this.#retryCount + jitter, 30_000);
    console.info(`[WS] ${delay.toFixed(0)}ms 后发起第 ${this.#retryCount + 1} 次重连`);
    setTimeout(() => {
      this.#retryCount++;
      this.connect();
    }, delay);
  }

  // 发送结构化消息
  send(payload) {
    if (this.#ws.readyState !== WebSocket.OPEN) {
      throw new Error("[WS] 连接未就绪, 无法发送消息");
    }
    this.#ws.send(JSON.stringify(payload));
  }

  // 发送二进制帧 (ArrayBuffer 或 Blob)
  sendBinary(buffer) {
    if (this.#ws.readyState !== WebSocket.OPEN) {
      throw new Error("[WS] 连接未就绪, 无法发送二进制");
    }
    this.#ws.send(buffer);
  }

  close() {
    this.#isManuallyClosed = true; // 标记主动关闭, 阻断重连逻辑
    this.#ws?.close(1000, "正常关闭");
  }
}
```

---

### 1.4 WebRTC 的 P2P 实时媒体流

#### 四步核心协商链路

WebRTC 建立连接需要经历以下四个阶段。两端均无法直接感知对方的公网地址, 因此必须借助 STUN/TURN 服务器完成网络穿透。

```
  发起端 (Offerer)                 信令服务器 (Signal)               应答端 (Answerer)
       │                                  │                                  │
  ①   │ getUserMedia() → 获取本地流        │                                  │
       │                                  │                                  │
  ②   │ createOffer() → 生成 SDP Offer   │                                  │
       │ ──────── SDP Offer ────────────► │ ──────── SDP Offer ────────────► │
       │                                  │                                  │ setRemoteDescription(offer)
       │                                  │                                  │ createAnswer() → SDP Answer
       │ ◄──────── SDP Answer ─────────── │ ◄──────── SDP Answer ─────────── │
       │ setRemoteDescription(answer)     │                                  │
       │                                  │                                  │
  ③   ICE 候选者收集 (并行于 SDP 交换)                                        │
       │                                  │                                  │
       │  [本地候选: 内网 IP:Port]          │                                  │
       │  [STUN 候选: 公网映射 IP:Port] ←──┼── STUN Server (stun.l.google.com)│
       │  [TURN 候选: 中继 IP:Port]   ←───┼── TURN Server (穿透失败时的兜底)  │
       │                                  │                                  │
       │ ──── ICE Candidate (trickle) ──► │ ──── ICE Candidate ────────────► │
       │ ◄─── ICE Candidate (trickle) ─── │ ◄─── ICE Candidate ────────────── │
       │                                  │                                  │
  ④   │ ICE 连通性检测 (STUN Binding Request/Response)                        │
       │ ◄══════════════ 最优路径 RTCPeerConnection 管道建立 ═════════════════► │
       │                                  │                                  │
       │ ◄══════════════ MediaStream / RTCDataChannel 双向流动 ══════════════► │
```

**关键术语说明:**

- **SDP (Session Description Protocol)**: 描述媒体能力 (编解码器, 分辨率, 带宽) 的文本协议, 本身不传输任何媒体数据。
- **ICE (Interactive Connectivity Establishment)**: 系统化的候选地址收集与连通性测试框架, 选出最优路径。
- **STUN**: 让客户端探测自身公网 IP/Port 的轻量协议 (UDP 打洞)。
- **TURN**: 当直连不可达时 (对称型 NAT), 流量经由中继服务器转发的兜底方案。
- **Trickle ICE**: 不等候所有 ICE 候选者收集完毕, 边收集边通过信令通道发送, 缩短建连时延。

#### 代码实现: 媒体流捕获 + 高性能 DataChannel

```javascript
// WebRTC P2P 实现: 以发起端逻辑为例, 应答端逻辑对称
async function initWebRTC(signalingChannel) {
  // --- 步骤一: 捕获本地音视频流 ---
  const localStream = await navigator.mediaDevices.getUserMedia({
    video: { width: { ideal: 1280 }, height: { ideal: 720 } },
    audio: true,
  });

  // --- 步骤二: 创建 PeerConnection, 配置 ICE 服务器 ---
  const pc = new RTCPeerConnection({
    iceServers: [
      { urls: "stun:stun.l.google.com:19302" },
      // 生产环境应部署私有 TURN 服务器, 避免依赖公共 STUN
      { urls: "turn:your-turn.example.com", username: "user", credential: "pass" },
    ],
    // BUNDLE 策略: 将音频、视频、数据通道复用同一 ICE 通道, 减少候选者数量
    bundlePolicy: "max-bundle",
  });

  // 将本地媒体轨道添加到 PeerConnection
  // 每个 track 对应 SDP 中一个 m-line (媒体描述段)
  for (const track of localStream.getTracks()) {
    pc.addTrack(track, localStream);
  }

  // --- 步骤三: 配置高性能 DataChannel (用于 P2P 大文件传输) ---
  const dataChannel = pc.createDataChannel("file-transfer", {
    ordered: false,      // 不保证有序: 放弃 TCP 重排序开销, 适合实时数据
    maxRetransmits: 0,   // 不重传: 放弃可靠性换取最低延迟 (配合应用层 FEC)
    // 上述两个参数组合效果等同于 UDP 语义, 在 SCTP 上实现
  });

  dataChannel.bufferedAmountLowThreshold = 256 * 1024; // 256KB 低水位线
  dataChannel.onbufferedamountlow = () => {
    // 当发送缓冲区降至低水位线以下时恢复发送, 实现应用层背压
    console.info("[DataChannel] 缓冲区已释放, 继续发送");
  };

  // --- 步骤四: ICE 候选者收集 → 通过信令通道发送 (Trickle ICE) ---
  pc.onicecandidate = ({ candidate }) => {
    if (candidate) {
      // candidate.candidate 字段形如:
      // "candidate:1 1 UDP 2122260223 192.168.1.5 50001 typ host"
      signalingChannel.send({ type: "ice-candidate", candidate });
    }
    // candidate === null 表示本端候选者收集完毕
  };

  // 监听 ICE 连接状态机变化
  pc.oniceconnectionstatechange = () => {
    console.info("[ICE] 状态:", pc.iceConnectionState);
    // connected / completed → P2P 通道建立成功
    // failed → 需触发 ICE restart (pc.restartIce())
  };

  // --- 步骤五: 生成 SDP Offer, 本地描述设置后 ICE 收集自动开始 ---
  const offer = await pc.createOffer();
  await pc.setLocalDescription(offer); // 触发 ICE Agent 开始收集候选者

  // 通过信令服务器将 SDP Offer 发送给应答端
  signalingChannel.send({ type: "offer", sdp: pc.localDescription });

  // --- 步骤六: 处理来自信令通道的消息 ---
  signalingChannel.onmessage = async ({ type, sdp, candidate }) => {
    if (type === "answer") {
      // 收到应答端的 SDP Answer, 完成 SDP 协商
      await pc.setRemoteDescription(new RTCSessionDescription(sdp));
    } else if (type === "ice-candidate") {
      // 对端新增 ICE 候选者, 触发连通性检测
      await pc.addIceCandidate(new RTCIceCandidate(candidate));
    }
  };

  return { pc, dataChannel, localStream };
}

// P2P 大文件传输: 分块发送, 通过 bufferedAmount 施加背压
async function sendFile(dataChannel, file) {
  const CHUNK_SIZE = 64 * 1024; // 64KB per chunk
  const MAX_BUFFER = 1024 * 1024; // 超过 1MB 暂停发送

  let offset = 0;

  while (offset < file.size) {
    // 当发送缓冲区积压超过高水位线时, 等待 onbufferedamountlow 信号
    if (dataChannel.bufferedAmount > MAX_BUFFER) {
      await new Promise((resolve) => {
        dataChannel.onbufferedamountlow = resolve;
      });
    }

    const chunk = file.slice(offset, offset + CHUNK_SIZE);
    // readAsArrayBuffer 后发送, DataChannel 仅接受 ArrayBuffer/String/Blob
    const buffer = await chunk.arrayBuffer();
    dataChannel.send(buffer);
    offset += CHUNK_SIZE;
  }

  // 发送结束标记, 应答端据此触发文件写入完成逻辑
  dataChannel.send(JSON.stringify({ type: "eof", name: file.name, size: file.size }));
}
```

---

## 2. 多媒体&流式数据&本地沙盒文件系统

### 2.1 Streams API 的工业级控制

#### 流式消费心智: 从"一次性加载"到"块消费"

传统做法 `const data = await fetch(url).then(r => r.arrayBuffer())` 会将整个响应体物化到内存。对于 GB 级文件, 这是不可接受的。

Streams API 将数据抽象为**无限块序列 (Chunk Sequence)**, 消费者按需拉取 (Pull-Based) 或被动接收 (Push-Based), 任何时刻内存中只驻留极少量数据。

#### 三大核心接口

| 接口 | 角色 | 关键方法 |
|---|---|---|
| `ReadableStream` | 数据源 | `getReader()`, `pipeThrough()`, `pipeTo()` |
| `WritableStream` | 数据汇 | `getWriter()`, `write()`, `close()` |
| `TransformStream` | 中间变换算子 | `readable` (输出端), `writable` (输入端) |

#### 背压 (Backpressure) 机制解密

```
生产者 (ReadableStream)                          消费者 (WritableStream)
     │                                                    │
     │  pull() 被调用时生产一个 chunk                       │
     │                                                    │
     ▼                                                    │
  ┌────────────────────────────────┐                     │
  │  内部队列 (Internal Queue)      │                     │
  │                                │  ← 消费者处理速度 <  │
  │  [chunk1][chunk2][chunk3]...   │     生产者速度时,    │
  │            ↑                   │     队列积压增长      │
  │    水位线 (High Water Mark)     │                     │
  │    默认: 字节流 = 1 chunk       │                     │
  └────────────────────────────────┘                     │
     │                                                    │
     │  队列超出 HWM 时,                                   │
     │  desiredSize < 0                                   │
     │  ReadableStreamDefaultController                   │
     │  停止调用 pull()  ← 反向压力传导                     │
     ▼                                                    ▼
  生产者暂停生产                               消费者继续消化队列
  (背压生效)                                  直到 desiredSize > 0
                                              触发 pull() 重新生产
```

#### 完整闭环: 边下载大视频边 XOR 解密边写入磁盘

```javascript
// 构造一个 XOR 解密 TransformStream
// 实际生产应使用 AES-GCM (Web Crypto API), 此处 XOR 仅用于演示流式变换语义
function createXorDecryptTransform(key) {
  let keyIndex = 0; // 跨 chunk 保持密钥偏移量的连续性
  return new TransformStream({
    // transform 在每个 chunk 到达时被调用
    transform(chunk, controller) {
      // chunk 是 Uint8Array (字节流默认块类型)
      const decrypted = new Uint8Array(chunk.length);
      for (let i = 0; i < chunk.length; i++) {
        // XOR 解密: 密钥字节循环使用
        decrypted[i] = chunk[i] ^ key[keyIndex % key.length];
        keyIndex++;
      }
      // 将解密后的块推入下游队列
      controller.enqueue(decrypted);
    },
    // flush 在上游关闭时调用, 可在此输出尾部填充数据
    flush(controller) {
      console.info("[Transform] 流变换完成, 已处理全部数据块");
    },
  });
}

async function downloadDecryptAndSave(url, xorKey) {
  // --- 阶段一: 获取网络响应的 ReadableStream ---
  const response = await fetch(url);
  if (!response.ok || !response.body) {
    throw new Error(`网络请求失败: ${response.status}`);
  }

  // response.body 是 ReadableStream<Uint8Array>
  const networkStream = response.body;

  // --- 阶段二: 通过 File System Access API 获取可写流 ---
  // 此处调用会触发浏览器原生文件选择器 (需要用户手势)
  const fileHandle = await window.showSaveFilePicker({
    suggestedName: "decrypted-video.mp4",
    types: [{ description: "MP4 Video", accept: { "video/mp4": [".mp4"] } }],
  });
  const writableStream = await fileHandle.createWritable();

  // --- 阶段三: 构建流水线 ---
  // networkStream → XOR 解密变换 → 写入本地文件
  // pipeThrough 返回变换后的新 ReadableStream
  // pipeTo 将其接入 WritableStream 并返回 Promise<void>
  // 整个管道由 Streams API 自动管理背压:
  //   若磁盘写入速度 < 网络下载速度, 队列水位线触发背压, 暂停拉取网络数据
  await networkStream
    .pipeThrough(createXorDecryptTransform(xorKey))
    .pipeTo(writableStream, {
      // preventClose: false (默认) → 上游结束时自动关闭 WritableStream
      // preventAbort: false (默认) → 上游错误时自动中止 WritableStream
    });

  console.info("[Streams] 下载, 解密, 写入全部完成");
}

// 用法 (在用户点击按钮的事件处理器中调用, 满足用户手势要求)
const key = new Uint8Array([0xDE, 0xAD, 0xBE, 0xEF]); // 演示用密钥
downloadDecryptAndSave("https://cdn.example.com/encrypted-video.bin", key);
```

---

### 2.2 File System Access API 的本地文件读写闭环

#### 沙盒安全模型

File System Access API 采用**基于能力 (Capability-Based)** 的访问控制: 浏览器不暴露任意路径的访问权限, 而是通过原生文件选择器让用户主动授予对特定文件或目录的句柄 (Handle)。句柄本身即是权限凭证, 且不跨源持久化。

#### 原子写入 (Atomic Write) 的实现原理

`FileSystemWritableFileStream` 的 `close()` 调用执行**原子替换**: 数据先写入操作系统临时文件, `close()` 后以原子 `rename()` 系统调用替换目标文件。这避免了写入中途进程崩溃导致的文件半损坏状态。

```javascript
// 完整的文件读取 → 修改 → 原子写回闭环
async function editJsonFile() {
  // --- 读取: 打开文件选择器, 用户选择目标文件 ---
  // showOpenFilePicker 返回 FileSystemFileHandle 数组
  const [fileHandle] = await window.showOpenFilePicker({
    types: [{ description: "JSON File", accept: { "application/json": [".json"] } }],
    excludeAcceptAllOption: true, // 禁止选择任意格式, 强化类型安全
  });

  // getFile() 返回标准 File 对象 (Blob 子类), 此时仅有读权限
  const file = await fileHandle.getFile();
  const text = await file.text();
  const data = JSON.parse(text);

  // --- 业务修改 ---
  data.lastModified = new Date().toISOString();
  data.version = (data.version ?? 0) + 1;

  // --- 写回: 申请写权限, 获取可写流 ---
  // createWritable() 内部创建临时文件, 并返回写流句柄
  // 若用户未授予写权限, 浏览器会再次弹出确认对话框
  const writable = await fileHandle.createWritable();

  try {
    // write() 将数据写入临时文件缓冲区
    await writable.write(JSON.stringify(data, null, 2));
    // seek(0) 可选: 若需要覆盖而非追加, 先 seek 到头部
    // truncate(size) 可选: 裁剪文件长度, 避免残留旧数据

    // close() 触发原子 rename(): 临时文件 → 目标文件
    // 若此前 write() 失败, close() 会自动 abort, 原始文件不受影响
    await writable.close();
    console.info("[FSAA] 文件已原子写回:", fileHandle.name);
  } catch (err) {
    // 写入失败时显式 abort, 确保临时文件被清理
    await writable.abort();
    throw err;
  }
}
```

---

### 2.3 图形硬件加速: Canvas 与 OffscreenCanvas

#### 主线程渲染瓶颈

传统 `<canvas>` 的绘制调用 (`ctx.drawImage`, `gl.drawArrays` 等) 必须在主线程执行。当主线程同时处理用户交互, DOM diff, 布局计算时, 高频绘制 (如 60fps 粒子系统) 会导致帧率下降与交互卡顿。

#### OffscreenCanvas: 绘图权转让给 Worker

`OffscreenCanvas` 实现了**所有权转移 (Transfer of Ownership)**: 通过 `canvas.transferControlToOffscreen()` 将渲染控制权从主线程彻底移交给 Worker, 主线程不再参与任何绘制调用。

```javascript
// --- 主线程 ---
const canvas = document.getElementById("gl-canvas");

// transferControlToOffscreen 创建 OffscreenCanvas 并转让所有权
// 转让后主线程无法再通过 canvas 调用任何渲染 API
const offscreen = canvas.transferControlToOffscreen();

const worker = new Worker("render-worker.js");

// transfer 参数将 offscreen 的所有权转移到 Worker 线程
// 转移后本线程的 offscreen 引用变为 detached (不可用)
worker.postMessage({ canvas: offscreen }, [offscreen]);

// 主线程可继续处理用户交互, 不受渲染负载影响
document.addEventListener("keydown", (e) => {
  worker.postMessage({ type: "input", key: e.key });
});
```

```javascript
// --- render-worker.js (Worker 线程) ---
let ctx;
let animationId;

self.onmessage = ({ data }) => {
  if (data.canvas) {
    // Worker 内直接从 OffscreenCanvas 获取渲染上下文
    // 支持 "2d" 和 "webgl" / "webgl2"
    ctx = data.canvas.getContext("2d");
    startRenderLoop();
  }

  if (data.type === "input") {
    // 处理主线程转发的用户输入事件
    handleInput(data.key);
  }
};

function startRenderLoop() {
  // Worker 内无法使用 requestAnimationFrame, 改用 setTimeout 或
  // 通过 MessageChannel 模拟 rAF 节拍
  const FRAME_MS = 1000 / 60;

  (function loop() {
    render();
    // 递归调度, 实际生产可用 MessageChannel 获得更精确的 60fps 控制
    setTimeout(loop, FRAME_MS);
  })();
}

function render() {
  // 所有绘制调用在 Worker 线程执行, 完全不阻塞主线程
  ctx.clearRect(0, 0, ctx.canvas.width, ctx.canvas.height);
  ctx.fillStyle = `hsl(${Date.now() / 50 % 360}, 70%, 50%)`;
  ctx.fillRect(10, 10, 200, 200);
}
```

---

## 3. 设备感知&边界安全&状态凭证

### 3.1 高级系统与设备状态感知

#### Network Information API

`navigator.connection` 暴露当前网络的带宽估算与类型信息, 可据此动态调整资源加载策略。

```javascript
const conn = navigator.connection;

// effectiveType: "slow-2g" | "2g" | "3g" | "4g"
// downlink: 估算下行带宽 (Mbps), 精度故意限制以防指纹追踪
// rtt: 估算往返延迟 (ms)
// saveData: 用户是否开启"省流模式"

function getMediaQuality() {
  // 根据网络条件动态选择媒体质量, 避免在弱网下加载高码率资源
  if (conn.saveData || conn.effectiveType === "slow-2g") return "low";
  if (conn.effectiveType === "2g") return "medium";
  return "high"; // 4g / wifi
}

// 监听网络变化事件, 动态降级或升级媒体质量
conn.addEventListener("change", () => {
  console.info("[Network] 网络类型变更:", conn.effectiveType);
  applyMediaQuality(getMediaQuality());
});
```

#### Page Visibility API: 长连接心跳频率控制

```javascript
// visibilitychange 事件在标签页切换到后台/前台时触发
// document.hidden: true = 页面不可见 (后台), false = 可见

document.addEventListener("visibilitychange", () => {
  if (document.hidden) {
    // 页面进入后台: 降低心跳频率或暂停心跳, 节约电量与服务器连接资源
    socket.setHeartbeatInterval(60_000); // 从 20s 降至 60s
    videoElement.pause();                // 暂停视频, 释放解码器资源
    console.info("[Visibility] 页面隐藏, 资源已节流");
  } else {
    // 页面回到前台: 恢复正常频率并立即触发一次心跳确认连接存活
    socket.setHeartbeatInterval(20_000);
    socket.ping();
    videoElement.play();
    console.info("[Visibility] 页面可见, 资源已恢复");
  }
});
```

---

### 3.2 Credential Management API 与 WebAuthn 无密码认证

#### WebAuthn 认证流程

WebAuthn (Web Authentication) 将身份鉴权委托给用户设备的**可信执行环境 (TEE)** 或**安全飞地 (Secure Enclave)**: 私钥从不离开硬件, 认证因子是生物特征或 PIN, 服务端只持有公钥。这从根本上消除了密码泄露与钓鱼攻击面。

```
浏览器                     身份验证器 (指纹传感器/FaceID)         服务端 (Relying Party)
  │                                    │                                │
  │── navigator.credentials.create() → 触发生物识别 UI                   │
  │                                    │                                │
  │                           用户确认生物特征                            │
  │                                    │                                │
  │  ◄── 返回包含公钥的 AuthenticatorAttestationResponse ──               │
  │                                                                      │
  │── 将公钥凭证发送给服务端 ────────────────────────────────────────────► │
  │                                                       服务端存储公钥   │
  │                                                                      │
  │── navigator.credentials.get() → 触发生物识别 (登录时)                 │
  │                                    │                                │
  │                           私钥对服务端挑战 (challenge) 签名            │
  │                                    │                                │
  │  ◄── 返回 AuthenticatorAssertionResponse (含签名)                    │
  │                                                                      │
  │── 将签名发送给服务端 ─────────────────────────────────────────────── ► │
  │                                            服务端用存储的公钥验证签名    │
```

```javascript
// --- WebAuthn 注册阶段 (Registration) ---
async function registerPasskey(userId, userName) {
  // challenge 必须由服务端生成, 防重放攻击
  const challengeBuffer = await fetchChallengeFromServer();

  const publicKeyCredential = await navigator.credentials.create({
    publicKey: {
      challenge: challengeBuffer,
      rp: { name: "Example Corp", id: "example.com" }, // Relying Party
      user: {
        id: new TextEncoder().encode(userId),
        name: userName,
        displayName: userName,
      },
      // 优先使用 ES256 算法 (-7), 回退到 RS256 (-257)
      pubKeyCredParams: [
        { type: "public-key", alg: -7 },
        { type: "public-key", alg: -257 },
      ],
      authenticatorSelection: {
        // platform: 要求设备内置认证器 (Touch ID / FaceID / Windows Hello)
        authenticatorAttachment: "platform",
        // 要求用户验证 (生物识别或 PIN), 而非仅测试设备存在
        userVerification: "required",
        // 生成可发现凭证 (Discoverable Credential), 支持无用户名登录
        residentKey: "required",
      },
      timeout: 60_000,
      attestation: "none", // 生产环境可改为 "indirect" 获取设备认证声明
    },
  });

  // 将凭证发送给服务端存储, 服务端提取并验证 attestation 后保存公钥
  await sendCredentialToServer(publicKeyCredential);
  console.info("[WebAuthn] Passkey 注册成功");
}

// --- WebAuthn 认证阶段 (Authentication) ---
async function authenticateWithPasskey() {
  const challengeBuffer = await fetchChallengeFromServer();

  const assertion = await navigator.credentials.get({
    publicKey: {
      challenge: challengeBuffer,
      rpId: "example.com",
      userVerification: "required",
      timeout: 60_000,
    },
  });

  // assertion.response.signature 是设备用私钥对 challenge 的签名
  // 发送给服务端用对应公钥验证, 验证通过则建立会话
  const isValid = await verifyAssertionOnServer(assertion);
  if (!isValid) throw new Error("[WebAuthn] 服务端签名验证失败");
  console.info("[WebAuthn] 身份验证通过");
}
```

---

### 3.3 Web Crypto API 的底层密码学隔离

`crypto.subtle` 在浏览器**隔离密码学上下文**中运行, 所有操作均为异步, 密钥材料 (KeyMaterial) 不以明文暴露给 JavaScript 堆。禁止使用第三方 JS 加密库 (如 CryptoJS) 的原因: 它们在 JS 堆中暴露密钥字节, 无法利用硬件加速指令集 (AES-NI, SHA Extensions), 且无法防御旁道攻击。

#### SHA-256 不可逆哈希

```javascript
// 对任意字符串计算 SHA-256 哈希, 返回十六进制字符串
async function sha256(message) {
  const encoded = new TextEncoder().encode(message);
  // digest() 在底层安全上下文执行, 利用硬件加速
  const hashBuffer = await crypto.subtle.digest("SHA-256", encoded);
  // 将 ArrayBuffer 转换为十六进制字符串
  return Array.from(new Uint8Array(hashBuffer))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

const hash = await sha256("hello world");
// 输出: "b94d27b9934d3e08a52e52d7da7dabfac484efe04294e576b8c216957b9bef37"
```

#### RSA-OAEP 非对称密钥对生成, 导出与加解密

```javascript
// --- 密钥对生成 ---
async function generateRsaKeyPair() {
  const keyPair = await crypto.subtle.generateKey(
    {
      name: "RSA-OAEP",
      modulusLength: 4096,           // 模长 4096 位, 当前安全推荐值
      publicExponent: new Uint8Array([1, 0, 1]), // 65537 = 0x010001
      hash: "SHA-256",               // OAEP 填充使用的哈希函数
    },
    true, // extractable: 允许导出密钥 (生产环境公钥需导出以传输)
    ["encrypt", "decrypt"] // 用途声明, 密钥被绑定到指定操作
  );
  return keyPair; // { publicKey: CryptoKey, privateKey: CryptoKey }
}

// --- 公钥导出 (传输给通信对端) ---
async function exportPublicKey(publicKey) {
  // SPKI (SubjectPublicKeyInfo) 是 X.509 公钥的标准 DER 编码格式
  const spkiBuffer = await crypto.subtle.exportKey("spki", publicKey);
  // 转为 Base64 以便 JSON 传输
  return btoa(String.fromCharCode(...new Uint8Array(spkiBuffer)));
}

// --- 使用公钥加密数据 ---
async function encryptData(publicKey, plaintext) {
  const encoded = new TextEncoder().encode(plaintext);
  const cipherBuffer = await crypto.subtle.encrypt(
    { name: "RSA-OAEP" },
    publicKey,
    encoded
  );
  // 返回 ArrayBuffer, 可进一步 Base64 编码或通过 DataChannel 直接传输
  return cipherBuffer;
}

// --- 使用私钥解密 ---
async function decryptData(privateKey, cipherBuffer) {
  // 私钥仅存在于当前源的 CryptoKey 对象中, 不以明文暴露到 JS 堆
  const decryptedBuffer = await crypto.subtle.decrypt(
    { name: "RSA-OAEP" },
    privateKey,
    cipherBuffer
  );
  return new TextDecoder().decode(decryptedBuffer);
}

// --- 完整使用示例 ---
async function rsaOaepDemo() {
  const { publicKey, privateKey } = await generateRsaKeyPair();
  const cipher = await encryptData(publicKey, "机密报文: TOP SECRET");
  const plain = await decryptData(privateKey, cipher);
  console.assert(plain === "机密报文: TOP SECRET", "RSA-OAEP 加解密验证失败");
  console.info("[Crypto] RSA-OAEP 加解密验证通过");
}
```

---

## 4. 核心术语与接口速查表

### 4.1 网络通信协议字段与触发时机

| 术语 | 所属规范 | 定义 | 精确触发时机 |
|---|---|---|---|
| `SDP Exchange` | WebRTC (RFC 8829) | 描述媒体能力与网络参数的文本协议交换过程 | `createOffer()` / `createAnswer()` 生成后, 通过信令通道传递给对端, 调用 `setRemoteDescription()` 完成协商 |
| `ICE Candidate` | WebRTC (RFC 8445) | 一个可能可用的网络地址候选项 (本地/STUN/TURN) | `setLocalDescription()` 调用后 ICE Agent 开始收集, 每发现一个新候选者触发 `onicecandidate` 事件 |
| `Sec-WebSocket-Key` | RFC 6455 §4.1 | 客户端随机生成的 Base64 编码随机数, 用于防止 HTTP 缓存代理误处理 WebSocket 帧 | HTTP Upgrade 握手请求头中携带, 服务端拼接固定 GUID 后 SHA-1 哈希并 Base64 编码返回 `Accept` |
| `Last-Event-ID` | WHATWG SSE | 最近成功接收的 SSE 事件 ID | 浏览器 `EventSource` 在断线重连时自动附加到请求头, 服务端据此从断点处恢复事件流 |

### 4.2 流式处理操作与控制参数

| 术语 | 所属规范 | 定义 | 精确触发时机 |
|---|---|---|---|
| `Backpressure` | WHATWG Streams | 消费端向生产端传导的反向流量控制信号 | 当 `ReadableStream` 内部队列的 `desiredSize <= 0` 时触发, 使 `pull()` 停止被调用, 直到队列消化至 `desiredSize > 0` |
| `High Water Mark (HWM)` | WHATWG Streams | 触发背压的内部队列容量阈值 | 在创建 `ReadableStream` 或 `WritableStream` 时通过 `queuingStrategy.highWaterMark` 参数配置, 字节流默认为 1 字节, 对象流默认为 1 个对象 |
| `Atomic Write` | File System Access API | 写入操作要么完全成功, 要么完全不发生, 无中间状态 | `FileSystemWritableFileStream.close()` 调用时执行 OS 级 `rename()`, 将临时文件原子替换目标文件 |
| `TransformStream` | WHATWG Streams | 持有一对 `{readable, writable}` 的双端流变换器 | `pipeThrough(transformStream)` 调用时, 上游数据进入 `writable` 端, 经 `transform()` 函数处理后从 `readable` 端流出 |

### 4.3 浏览器底层接口定义

| 接口 | 所属规范 | 核心职责 | 关键约束 |
|---|---|---|---|
| `RTCPeerConnection` | W3C WebRTC | 管理完整的 P2P 连接生命周期: ICE 协商, DTLS 握手, SRTP 媒体传输 | 构造时必须传入 `iceServers` 配置; `setLocalDescription()` 必须在 `setRemoteDescription()` 之前完成 |
| `FileSystemHandle` | File System Access API | 对本地文件或目录的权限能力凭证 (不是路径字符串) | 句柄权限不跨源持久化; 写操作前需调用 `queryPermission()` 验证写权限状态 |
| `SubtleCrypto` | W3C Web Cryptography | 在隔离安全上下文中执行密码学原语 (哈希, 加密, 签名, 密钥派生) | 所有操作返回 `Promise`; `extractable: false` 的 `CryptoKey` 无法被导出到 JS 堆, 提供最高安全隔离 |
| `OffscreenCanvas` | HTML Living Standard | 可在 Worker 线程中持有的离屏渲染表面 | `canvas.transferControlToOffscreen()` 调用后主线程不可再使用该 `<canvas>` 元素; 所有权通过 `postMessage` 的 `transfer` 列表转移 |
| `RTCDataChannel` | W3C WebRTC | 在 P2P 通道上传输任意二进制或文本数据的 SCTP 流 | `ordered: false` + `maxRetransmits: 0` 实现 UDP 语义; 需监控 `bufferedAmount` 实现应用层背压 |

---

Note: *本文档所有代码示例均在 `"use strict"` 严格模式下运行。生产环境部署时, RSA-OAEP 密钥长度不应低于 2048 位; WebRTC TURN 服务器凭证应使用短期令牌机制 (HMAC-based Timed Credentials) 而非固定密码, 以防止凭证泄露后的滥用风险。*
