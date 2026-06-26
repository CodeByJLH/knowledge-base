# 第十四章: Node.js 网络通信内核与 HTTP 有限状态机解构

> 基于 Node.js LTS `http` 核心源码, llhttp 解析器行为, RFC 9110 / 9112 标准规范的严密技术推导文档.
> 默认所有示例代码均在 `"use strict"` 严格模式下运行.

---

## 目录

1. [物理套接字字节流与有限状态机内核](#1-物理套接字字节流与有限状态机内核)
2. [可读流向可写流的流式数据控制对垒](#2-可读流向可写流的流式数据控制对垒)
3. [请求元数据高效率解析与内存分配](#3-请求元数据高效率解析与内存分配)
4. [报文体字节流级联拼接与反序列化熔断防御](#4-报文体字节流级联拼接与反序列化熔断防御)
5. [综合实战演练](#5-综合实战演练)
6. [技术附录](#6-技术附录)

---

## 1. 物理套接字字节流与有限状态机内核

### 1.1 libuv 网络套接字句柄向 JavaScript 作用域的数据递交

当一个外部 TCP 数据包到达服务器网卡时, 内核执行如下因果链路:

1. **硬中断 (Hard IRQ)**: 网卡 DMA 控制器将以太网帧写入内核 Ring Buffer, 触发硬中断通知 CPU.
2. **软中断 (SoftIRQ / NAPI)**: 内核调度 `NET_RX_SOFTIRQ`, 驱动调用 `netif_receive_skb()` 将 `sk_buff` 向上递交给 TCP/IP 协议栈.
3. **TCP 协议栈处理**: 内核完成序列号校验、ACK 应答、滑动窗口更新, 将有序载荷写入对应 `struct sock` 的**接收缓冲区** (`sk_receive_queue`).
4. **libuv 轮询捕捉**: libuv 在事件循环的 **Poll 阶段**通过 `epoll_wait()` (Linux) 监听该套接字文件描述符的 `EPOLLIN` 可读信号. 一旦触发, libuv 激活对应的 `uv_tcp_t` 句柄, 调用底层 `uv__read()`, 执行系统调用 `read(fd, buf, len)` 将内核接收缓冲区数据拷贝至 libuv 管理的用户态 Buffer.
5. **C++ 边界跨越**: libuv 将原始二进制字节流 (Raw Byte Stream) 通过 V8 的 `ArrayBuffer` 包装, 经 Node.js C++ 绑定层 (`tcp_wrap.cc`) 向上抛给 JavaScript 事件循环.

```
网卡 DMA -> sk_buff -> TCP 接收缓冲区
    -> epoll_wait (libuv Poll 阶段)
    -> uv_tcp_t.read_cb
    -> ArrayBuffer (C++ 层)
    -> Node.js stream._read()
```

`Note`: *`uv_tcp_t` 句柄在 libuv 事件循环的 Poll 阶段处于 "活跃 (active)" 状态. 只要该句柄存活, 事件循环就不会退出. 这是 `server.close()` 后进程仍需等待所有连接关闭的根本原因.*

---

### 1.2 llhttp 有限状态机对 HTTP 报文的微观拆解与回调跨界转移

Node.js 自 v12.0 起将旧版 `http_parser` 替换为 **llhttp** (Low-Level HTTP Parser), 其本质是一个由 TypeScript DSL 生成的 C 语言有限状态机 (FSM), 具备比前代快约 156% 的吞吐速率.

**状态机核心状态转移图:**

```
s_start_req
    -> s_req_method      (识别 GET/POST/PUT 等方法字节序列)
    -> s_req_url         (遇到第一个 SP 0x20 后切换)
    -> s_req_http_start  (识别 "HTTP/" 字面量前缀)
    -> s_req_http_major  (解析主版本号数字)
    -> s_req_http_minor  (解析次版本号数字)
    -> s_req_line_almost_done  (捕获 CR 0x0D)
    -> s_header_field_start    (捕获 LF 0x0A 后激活)
    -> s_header_field          (逐字节扫描头部键名)
    -> s_header_value_start    (遇到 ':' + SP 后切换)
    -> s_header_value          (逐字节扫描头部值)
    -> s_header_almost_done    (捕获 CR 0x0D)
    -> s_headers_almost_done   (捕获空行 CRLF 后激活)
    -> s_body_identity         (按 Content-Length 读取定长 Body)
    -> s_message_done
```

**关键 CRLF 切断时序与回调激活:**

当 llhttp 扫描到特定**特征分界符**时, 它并非简单截断字符串, 而是按精确的字节偏移量激活 C++ 层的函数指针回调:

| 扫描位置 | 触发回调 | 回调职责 |
|---|---|---|
| 报文首字节 | `on_message_begin` | 初始化解析上下文, 清空状态寄存器 |
| Header 键名字节序列 | `on_header_field` | 记录字段名指针起始偏移量与长度 |
| Header 值字节序列 | `on_header_value` | 将键值对写入 `IncomingMessage.headers` 对象 |
| 空行 CRLF (`\r\n\r\n`) | `on_headers_complete` | 标记 Header 解析完成, 准备 Body 消费 |
| Body 数据块 | `on_body` | 将 Body 字节切片推入可读流内部缓冲区 |
| 报文末尾 | `on_message_complete` | 触发 `IncomingMessage` 的 `'end'` 事件 |

`Note`: *llhttp 以零拷贝 (Zero-Copy) 方式操作指针偏移量, 而非在 C 层分配新内存复制字节. 字符串对象的实际分配发生在 C++ 向 JS 层绑定传递时, 这是 Header 解析存在字符串分配 (String Allocation) 开销的根本位置.*

---

### 1.3 http.createServer 实例化内核

```js
const http = require('node:http');

// http.createServer 内部等价于:
// const server = new http.Server(callback);
// http.Server 继承自 net.Server, net.Server 继承自 EventEmitter
const server = http.createServer((req, res) => {
  // 此回调被绑定为 'request' 事件的监听器
  // 它不是在 TCP 连接建立时触发, 而是在 llhttp 完成
  // on_headers_complete 回调后才由 C++ 层 emit 到 JS 层
  res.end('ok');
});

server.listen(3000);
```

**实例化内核的因果链路:**

```
http.createServer(cb)
  -> new http.Server()          继承 net.Server
  -> net.Server.listen(3000)
  -> libuv: uv_tcp_bind() + uv_listen()
  -> 内核: bind(fd) + listen(fd, backlog)

[新 TCP 连接到达]
  -> libuv: 接受连接, 创建新 uv_tcp_t 客户端句柄
  -> net.Socket 实例化          包装客户端句柄
  -> net.Server emit 'connection'(socket)
  -> http.Server 内部监听 'connection'
  -> 为该 socket 绑定新的 llhttp 解析器实例
  -> llhttp 完成 Headers 解析
  -> C++ 层构造 IncomingMessage + ServerResponse 对象
  -> http.Server emit 'request'(req, res)  <- 用户回调触发点
```

`Note`: *每一个 TCP 连接对应一个独立的 llhttp 解析器实例. HTTP/1.1 Keep-Alive 长连接下, 同一个 `net.Socket` 上的多个 HTTP 请求会被同一个解析器实例顺序处理, 这是 llhttp 必须维护 `s_message_done -> s_start_req` 状态重置逻辑的原因.*

---

## 2. 可读流向可写流的流式数据控制对垒

### 2.1 IncomingMessage 的可读流本质与报头延迟解析开销

**继承拓扑:**

```
http.IncomingMessage
  -> stream.Readable
    -> stream.Stream
      -> events.EventEmitter
```

`req` 绝非普通配置对象. 它是一个处于**暂停模式 (Paused Mode)** 的可读流. 其内部缓冲区 (`ReadableState.buffer`) 存储着 llhttp `on_body` 回调写入的原始 Body `Buffer` 块.

**`req.headers` 的字符串分配开销:**

```js
// llhttp 的 on_header_field / on_header_value 回调在 C++ 层执行时,
// 会调用 v8::String::NewFromUtf8() 将字节序列转化为 V8 堆上的 String 对象.
// 这意味着每一个 Header 字段名与字段值都触发了一次 V8 堆内存分配.
// 对于携带 20+ 个 Header 的请求, 这是 40+ 次 V8 字符串堆分配操作.
console.log(req.headers['content-type']); // 读取已分配完毕的字符串引用
```

**Body 数据必须通过流事件消费, 不可直接读取:**

```js
// 错误心智: req.body 不存在, req 没有同步可用的 Body 属性
// 正确方式 1: 'data' 事件驱动
req.on('data', (chunk) => {
  // chunk 是 Buffer 实例, 由 llhttp on_body 回调推入内部队列
  // 此时 libuv 已将内核缓冲区数据读入用户态, 等待 JS 层消费
});

req.on('end', () => {
  // llhttp on_message_complete 触发后, 流进入 EOF 状态
});

// 正确方式 2: 异步迭代器 (等价于上方, 但可用 await 展平)
for await (const chunk of req) {
  // 每次 await 挂起当前协程, 让出主线程给事件循环
  // libuv Poll 阶段继续读取新数据块后恢复协程
}
```

---

### 2.2 ServerResponse 封装底层 TCP 可写通道的背压时序

**继承拓扑:**

```
http.ServerResponse
  -> http.OutgoingMessage
    -> stream.Writable
      -> stream.Stream
        -> events.EventEmitter
```

**`res.writeHead` / `res.write` / `res.end` 的底层执行脉络:**

```js
// res.writeHead 调用时序:
// 1. 组装 HTTP 响应行: "HTTP/1.1 200 OK\r\n"
// 2. 遍历 headers 对象, 序列化为 "Key: Value\r\n" 字节序列
// 3. 追加空行 "\r\n" 标记 Header 结束
// 4. 将上述字节通过底层 net.Socket._write() 写入
//    libuv uv_tcp_t 发送缓冲区, 触发 uv_write() 系统调用
res.writeHead(200, { 'Content-Type': 'application/json' });

// res.write(chunk) 调用时序:
// 1. 将 chunk 编码为 Buffer
// 2. 调用底层 socket.write(buffer)
// 3. libuv 尝试将 buffer 写入内核 TCP 发送缓冲区 (sk_send_queue)
// 4. 若内核缓冲区未满, uv_write() 立即返回, res.write() 返回 true
// 5. 若内核缓冲区已满 (客户端慢速消费导致滑动窗口收缩至 0),
//    uv_write() 请求被加入 libuv 挂起队列, res.write() 返回 false
const canContinue = res.write(largeBuffer);

// res.end() 调用时序:
// 1. 写入最后一个数据块 (若有)
// 2. 发送 FIN 包, 触发 TCP 四次挥手的第一步
// 3. 底层 socket 进入 half-closed 状态
res.end();
```

**背压 (Backpressure) 防护机制:**

```js
const http = require('node:http');
const fs = require('node:fs');

http.createServer((req, res) => {
  const readable = fs.createReadStream('/path/to/large-file');

  readable.on('data', (chunk) => {
    // res.write 返回 false 表示下游 TCP 发送缓冲区已满
    // 此时若继续写入, chunk 会积压在 OutgoingMessage 内部队列
    // 导致 V8 堆内存持续膨胀直至 OOM
    const ok = res.write(chunk);

    if (!ok) {
      // 暂停上游可读流, 阻止 libuv 继续从磁盘读取数据块
      // 这是背压阀门关闭的精确时序点
      readable.pause();
    }
  });

  // 当下游 TCP 缓冲区重新可写时, 'drain' 事件触发
  // 重新开启上游可读流的数据抽取
  res.on('drain', () => readable.resume());

  readable.on('end', () => res.end());

  // 等价简写: pipe 内部已封装上述背压逻辑
  // readable.pipe(res);
}).listen(3000);
```

`Note`: *在严格模式下, 对 `req.headers` 或 `req.method` 等只读属性执行赋值操作 (如 `req.headers = {}`) 会触发 V8 抛出 `TypeError: Cannot assign to read only property` 运行时异常. 这些属性由 C++ 层通过 `v8::PropertyDescriptor` 标记为 `writable: false`.*

---

## 3. 请求元数据高效率解析与内存分配

### 3.1 WHATWG URL 与旧版 url.parse 的时序与空间断层

**旧版 `url.parse` (已弃用):**

旧版方案是一个纯 JavaScript 实现的正则 + 字符串切分状态机. 其核心逻辑通过 `RegExp.exec()` 对 URL 字符串进行单次扫描, 将协议、主机名、路径、查询字符串等组件逐一切割为普通 JS 字符串属性.

**缺陷:**
- 每次调用都在 V8 堆上分配一个新的纯 JS 对象及其所有字符串属性.
- 不符合 WHATWG URL Living Standard 规范, 对 Unicode 域名、IPv6 地址等边缘情况处理存在偏差.
- 高频热点路径 (Hot Path) 下, 大量短生命周期对象触发 V8 Minor GC (Scavenge), 增加 GC 停顿压力.

**现代 WHATWG `new URL()`:**

```js
// new URL() 的 C++ 核心 (ada-url 库) 在 V8 外部内存执行解析
// 解析结果被写入一个预分配的 C++ 结构体
// JS 层访问 url.pathname 等属性时才按需触发 C++ -> JS 的字符串转化
// 这是一种惰性求值 (Lazy Evaluation) 策略, 降低了无用属性的分配开销

const url = new URL(req.url, 'http://localhost');

// url.pathname: C++ 层直接返回路径组件的字符串切片, 无正则开销
console.log(url.pathname); // e.g. '/api/v1/users'

// url.searchParams: 返回 URLSearchParams 实例, 按需解析查询字符串
// 若从不访问此属性, 查询字符串解析开销为零
console.log(url.searchParams.get('page'));
```

| 维度 | `url.parse` | `new URL()` |
|---|---|---|
| 实现层 | 纯 JavaScript | C++ (ada-url) |
| 规范标准 | 自定义 | WHATWG URL Living Standard |
| 内存分配时机 | 调用即全量分配 | 惰性按需分配 |
| Unicode / IDN 支持 | 不完整 | 完整 |
| 维护状态 | 已弃用 (Deprecated) | 现行标准 |

---

### 3.2 querystring 与 URLSearchParams 的字符串反序列化内核

**`querystring.parse()` 的状态机遍历:**

旧版 `querystring.parse()` 采用单次线性扫描: 以 `&` 为键值对分隔符, 以 `=` 为键值分隔符, 逐字符向前推进指针, 将 `%XX` 编码序列通过查表解码为 Unicode 字符, 最终构建一个扁平的 JS 纯对象.

**恶意畸形 Query 字符串的 CPU 风险:**

```js
// 攻击示例: 构造数万个重复键名的查询字符串
// querystring.parse 会为每个键创建数组并反复执行字符串比较
// 在单核主线程上造成毫秒级甚至秒级的同步阻塞
const qs = require('node:querystring');
const malicious = Array(10000).fill('a=1').join('&');
qs.parse(malicious); // 主线程同步阻塞, 期间所有请求无法响应
```

**`URLSearchParams` 的防御优势:**

```js
// URLSearchParams 由 C++ 层实现, 解析速度更快
// 通过 url.searchParams 访问时与 URL 解析共享同一次扫描上下文
const params = new URL(req.url, 'http://localhost').searchParams;
const page = params.get('page'); // O(1) 键名查找
```

`Note`: *对来自外部的查询字符串参数, 必须在业务层进行长度上限校验. 建议在路由处理前检查 `req.url.length`, 超过安全阈值 (如 2048 字节) 时直接返回 `414 URI Too Long`.*

---

## 4. 报文体字节流级联拼接与反序列化熔断防御

### 4.1 POST 请求体 Buffer 二进制流式级联拼接

**严禁字符串加和拼接的物理原因:**

```js
// 反模式: 绝对禁止
let body = '';
req.on('data', (chunk) => {
  // chunk 是 Buffer 实例 (V8 堆外内存, C++ 层分配)
  // 执行 body += chunk 时, V8 强制将 Buffer 隐式转换为 UTF-8 字符串
  // 转换过程:
  //   1. 在 V8 堆上分配新 String 对象 (HeapString)
  //   2. 将 Buffer 字节序列按 UTF-8 解码写入新 String
  //   3. 将旧 body 字符串与新字符串拼接, 再次分配第三个 String 对象
  // 每次 'data' 事件触发都产生 2-3 次 V8 堆内存分配 + 字节拷贝
  // 高频大体积 Body 场景下产生大量短生命周期字符串, 触发 Minor GC 风暴
  body += chunk; // 高频隐式转码 + 内存碎片化
});
```

**标准工业级防御方案:**

```js
// 正确模式: Buffer 数组缓存 + 一次性合并
const chunks = []; // 纯数组, 存储原始 Buffer 引用, 零字节拷贝

req.on('data', (chunk) => {
  // chunk 是 llhttp on_body 回调推入的原始二进制 Buffer 块
  // 此处仅压入引用, 不触发任何字节拷贝或字符串转换
  // libuv uv_tcp_t 句柄的 read_cb 已将内核数据拷贝至 ArrayBuffer
  // 这是整个请求生命周期中唯一的必要内存拷贝操作
  chunks.push(chunk);
});

req.on('end', () => {
  // Buffer.concat 在 V8 堆外内存 (C++ 层) 一次性分配连续物理地址空间
  // 将所有 chunk 按序拷贝至新的连续内存区域
  // 相比多次字符串拼接, 仅发生一次堆外内存分配 + 一次完整字节拷贝
  const body = Buffer.concat(chunks);

  // body.toString('utf8') 此时才执行唯一一次 UTF-8 解码
  const text = body.toString('utf8');
});
```

---

### 4.2 内存过载强杀与 JSON.parse 投毒防御熔断机制

**OOM 攻击因果链推导:**

```
攻击者建立 TCP 长连接
  -> 持续发送 Body 数据, 从不关闭连接
  -> 'data' 事件持续触发, chunks 数组无限增长
  -> V8 老生代 (Old Generation) 堆外内存持续膨胀
  -> 突破 --max-old-space-size 限制
  -> V8 触发 OOM, 进程崩溃退出
  -> 所有在线用户的请求全部中断 (DoS 攻击成功)
```

**字节计数限制器 + Socket 强杀防御:**

```js
function readBody(req, maxBytes) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0; // 字节计数器, 追踪已接收的累计字节数

    req.on('data', (chunk) => {
      totalBytes += chunk.length; // 每次 on_body 回调累加实际字节数

      // 熔断判断: 累计字节数超越安全阈值
      if (totalBytes > maxBytes) {
        // 立即销毁底层 socket, 触发 TCP RST 强制中断连接
        // 这会使 libuv 中对应的 uv_tcp_t 句柄进入关闭状态
        // 阻止内核继续向 sk_receive_queue 写入新数据
        req.socket.destroy();

        // 清空已积累的 chunks 数组, 释放堆外内存引用
        chunks.length = 0;

        reject(new Error('PAYLOAD_TOO_LARGE'));
        return;
      }

      chunks.push(chunk);
    });

    req.on('end', () => {
      resolve(Buffer.concat(chunks));
    });

    req.on('error', reject);
  });
}
```

**JSON.parse 投毒防御:**

```js
function safeParseJSON(buffer) {
  // 将堆外 Buffer 转换为 V8 堆上 String 对象
  // 此步骤发生一次 UTF-8 解码 + V8 堆字符串分配
  const text = buffer.toString('utf8');

  // JSON.parse 是同步操作, 在主线程上执行
  // 恶意构造的畸形 JSON (如超深嵌套 [[[[...]]]] 或极长键名)
  // 会导致 JSON.parse 抛出 SyntaxError
  // 若不捕获, SyntaxError 作为 Unhandled Exception 传播至顶层
  // 在没有 uncaughtException 监听器的情况下进程直接退出
  try {
    return { ok: true, data: JSON.parse(text) };
  } catch {
    // 捕获 SyntaxError, 阻止其传播至主线程顶层
    // 返回结构化错误供调用方处理
    return { ok: false, data: null };
  }
}
```

`Note`: *`JSON.parse` 对超大字符串的解析是同步 CPU 密集型操作. 建议在字节计数熔断的基础上, 额外限制单个字段的字符串长度. 对于极端高性能场景, 可考虑使用 `Worker Threads` 将 JSON 解析移至独立线程, 避免阻塞事件循环.*

---

## 5. 综合实战演练

### 高性能 JSON API 服务器

综合运用以上全部底层机制, 构建一个零第三方依赖、具备完整熔断防御的企业级 JSON API 服务:

```js
const http = require('node:http');

const PORT = 3000;
const MAX_BODY_BYTES = 1 * 1024 * 1024; // 1MB 熔断阈值

// --- Body 读取器: Buffer 级联拼接 + OOM 熔断 ---
function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0;

    // 优先校验 Content-Length 声明值
    // llhttp on_headers_complete 阶段已将其解析为整数写入 req 对象
    const declared = parseInt(req.headers['content-length'] ?? '0', 10);
    if (declared > MAX_BODY_BYTES) {
      // Content-Length 声明超限, 无需等待 Body 传输即可快速拒绝
      // 立即销毁 socket, libuv uv_tcp_t 句柄随即进入关闭序列
      req.socket.destroy();
      reject(new Error('PAYLOAD_TOO_LARGE'));
      return;
    }

    req.on('data', (chunk) => {
      // chunk 是 llhttp on_body 激活后由 C++ 层推入可读流队列的 Buffer 块
      totalBytes += chunk.length;

      if (totalBytes > MAX_BODY_BYTES) {
        // 实际传输字节数超限 (防止 Content-Length 伪造的绕过攻击)
        // req.socket.destroy() 触发底层 TCP RST, 强制中断传输
        req.socket.destroy();
        chunks.length = 0;
        reject(new Error('PAYLOAD_TOO_LARGE'));
        return;
      }

      // 仅压入 Buffer 引用, 零字节拷贝操作
      chunks.push(chunk);
    });

    req.on('end', () => {
      // llhttp on_message_complete 触发, 可读流进入 EOF 状态
      // Buffer.concat 在 C++ 层执行一次性物理地址连续的堆外内存合并
      resolve(Buffer.concat(chunks));
    });

    req.on('error', reject);
  });
}

// --- JSON 安全解析器: 防止畸形 JSON 击穿主线程 ---
function safeParseJSON(buffer) {
  try {
    // buffer.toString() 触发唯一一次 UTF-8 解码 + V8 堆字符串分配
    return { ok: true, data: JSON.parse(buffer.toString('utf8')) };
  } catch {
    return { ok: false, data: null };
  }
}

// --- 响应工具函数: 封装 writeHead + end 全链路 ---
function sendJSON(res, statusCode, payload) {
  // res.writeHead 调用瞬间, C++ OutgoingMessage 状态机组装响应行与响应头
  // 并通过底层 uv_tcp_t 优先发送至内核 TCP 发送缓冲区
  const body = JSON.stringify(payload);
  res.writeHead(statusCode, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body), // 精确字节长度, 避免分块传输
  });
  // res.end() 写入最终 Body 并发送 FIN, 启动 TCP 四次挥手
  res.end(body);
}

// --- HTTP 服务器主体 ---
const server = http.createServer(async (req, res) => {
  // WHATWG URL 解析: C++ ada-url 核心执行, 惰性分配各组件字符串
  const url = new URL(req.url, `http://localhost`);

  // 路由匹配: 仅处理 POST /api/v1/users
  if (req.method !== 'POST' || url.pathname !== '/api/v1/users') {
    sendJSON(res, 404, { error: 'Not Found' });
    return;
  }

  // Content-Type 校验: 拒绝非 JSON 格式的请求体
  const contentType = req.headers['content-type'] ?? '';
  if (!contentType.includes('application/json')) {
    sendJSON(res, 400, { error: 'Content-Type must be application/json' });
    return;
  }

  let rawBuffer;
  try {
    // 启动 Body 读取: 内部监听 'data' / 'end' 事件
    // libuv Poll 阶段持续从内核 TCP 缓冲区抽取字节块直至 EOF
    rawBuffer = await readBody(req);
  } catch (err) {
    if (err.message === 'PAYLOAD_TOO_LARGE') {
      // 熔断已触发, socket 已销毁, 此处响应实际上无法送达
      // 仍调用 sendJSON 保持代码结构一致性, 但 res.end 会静默失败
      sendJSON(res, 413, { error: 'Payload Too Large' });
    } else {
      sendJSON(res, 500, { error: 'Stream Error' });
    }
    return;
  }

  // JSON 反序列化: try-catch 包裹防止 SyntaxError 传播至顶层
  const { ok, data } = safeParseJSON(rawBuffer);
  if (!ok) {
    sendJSON(res, 400, { error: 'Invalid JSON' });
    return;
  }

  // 业务校验: 确保必填字段存在
  if (typeof data.name !== 'string' || !data.name.trim()) {
    sendJSON(res, 400, { error: 'Field "name" is required' });
    return;
  }

  // 成功路径: 返回 201 Created
  // res.writeHead 此刻组装并发射 HTTP 响应头字节流
  sendJSON(res, 201, { id: Date.now(), name: data.name.trim() });
});

server.listen(PORT, () => {
  console.log(`Server listening on port ${PORT}`);
});
```

**验证命令:**

```bash
# 正常请求
curl -X POST http://localhost:3000/api/v1/users \
  -H "Content-Type: application/json" \
  -d '{"name":"Alice"}'
# 预期: {"id":...,"name":"Alice"}  HTTP 201

# 超限请求 (生成 2MB Body)
dd if=/dev/urandom bs=2M count=1 | curl -X POST http://localhost:3000/api/v1/users \
  -H "Content-Type: application/json" \
  -H "Content-Length: 2097152" \
  --data-binary @-
# 预期: HTTP 413 或连接被强制中断
```

---

## 6. 技术附录

### A. http 核心基类与继承关系

| 类名 | 继承链 | 核心职责 |
|---|---|---|
| `http.Server` | `net.Server -> EventEmitter` | 管理 TCP 监听套接字, 触发 `'request'` 事件 |
| `http.IncomingMessage` | `stream.Readable -> EventEmitter` | 封装请求头与 Body 可读流 |
| `http.ServerResponse` | `http.OutgoingMessage -> stream.Writable -> EventEmitter` | 封装响应头写入与 Body 可写流 |
| `net.Socket` | `stream.Duplex -> EventEmitter` | 封装双向 TCP 字节流通道 |

---

### B. llhttp 有限状态机关键回调

| 回调名称 | 触发时机 | C++ 层操作 | JS 层可见效果 |
|---|---|---|---|
| `on_message_begin` | 报文首字节到达 | 重置解析上下文结构体 | 无直接暴露 |
| `on_url` | 扫描请求行 URL 组件 | 记录 URL 字节偏移量 | `req.url` 字符串分配 |
| `on_header_field` | 扫描 Header 键名字节序列 | 记录字段名起始指针 | 键名字符串待分配 |
| `on_header_value` | 扫描 Header 值字节序列 | 执行键值对写入 | `req.headers[key] = value` |
| `on_headers_complete` | 扫描到空行 CRLF | 构造 IncomingMessage 对象 | `'request'` 事件触发 |
| `on_body` | 扫描 Body 字节块 | 推入可读流内部缓冲队列 | `req` 的 `'data'` 事件触发 |
| `on_message_complete` | 报文末尾 | 标记流 EOF | `req` 的 `'end'` 事件触发 |

---

### C. 核心概念与术语速查

| 术语 | 定义 | 触发时机 | 核心作用 |
|---|---|---|---|
| `llhttp State Machine` | 由 TypeScript DSL 生成的 C 语言有限状态机, 逐字节解析 HTTP 字节流 | 新 TCP 连接建立后, 每个到达的字节块 | 将原始字节流转化为结构化 HTTP 对象 |
| `Buffer Array Caching` | 将 `on_body` 回调产生的 Buffer 块压入数组, 延迟至 `'end'` 事件后一次性 `concat` | POST Body 接收阶段 | 消除高频字符串拼接的 V8 堆碎片化损耗 |
| `OOM Memory Melting` | V8 老生代堆外内存超过上限导致进程崩溃 | 恶意超大 Body 攻击时 chunks 数组无限膨胀 | 触发 DoS 攻击, 导致服务不可用 |
| `WHATWG URL Context` | 基于 C++ ada-url 库实现的 URL 解析规范, 支持惰性组件分配 | 调用 `new URL()` 时 | 高性能 URL 解析与查询参数提取 |
| `Backpressure Valve` | 可写流 `write()` 返回 `false` 时通知上游暂停数据生产的流量控制机制 | 下游 TCP 发送缓冲区满载时 | 防止内存积压导致 V8 堆暴涨 |

---

### D. 底层方法与属性速查

| API | 所属模块 | 触发/执行时机 | 核心行为 |
|---|---|---|---|
| `http.createServer(cb)` | `node:http` | 调用即实例化 `http.Server`, 绑定 `'request'` 监听器 | 创建 HTTP 服务器实例 |
| `Buffer.concat(list)` | `node:buffer` | `'end'` 事件触发后调用 | 在 C++ 层一次性分配连续堆外内存并合并所有 Buffer 块 |
| `req.headers` | `http.IncomingMessage` | llhttp `on_header_value` 回调后即可访问 | 返回包含全部请求头键值对的冻结对象 |
| `res.writeHead(code, headers)` | `http.ServerResponse` | 调用瞬间 C++ 层组装并发送 HTTP 响应行与响应头字节流 | 写入 HTTP 状态行与响应头 |
| `URLSearchParams` | WHATWG URL API | 通过 `url.searchParams` 按需初始化 | 提供 `get/set/has` 等类型安全的查询参数操作接口 |
| `req.socket.destroy()` | `net.Socket` | 熔断触发时主动调用 | 发送 TCP RST, 强制中断连接, 销毁 libuv `uv_tcp_t` 句柄 |

---

### E. HTTP 状态码与场景映射

| 状态码 | 语义 | 本文触发场景 |
|---|---|---|
| `201 Created` | 资源创建成功 | POST Body 解析成功, 业务校验通过 |
| `400 Bad Request` | 请求格式错误 | JSON 解析失败, Content-Type 不符, 必填字段缺失 |
| `404 Not Found` | 路由不存在 | 请求路径不匹配任何已注册路由 |
| `413 Payload Too Large` | 请求体超出上限 | Content-Length 声明值或实际传输字节数超过 `MAX_BODY_BYTES` |
| `414 URI Too Long` | URI 超出长度限制 | `req.url.length` 超过安全阈值 (建议 2048 字节) |
| `500 Internal Server Error` | 服务器内部错误 | 流读取过程中发生非预期异常 |
