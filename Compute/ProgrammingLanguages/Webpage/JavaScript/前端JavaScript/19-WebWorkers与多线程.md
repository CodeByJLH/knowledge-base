# 第十九章: JavaScript Web Workers 与多线程并发模型

---

## 目录

1. [宿主环境的多线程架构与V8堆内存物理隔离](#1-宿主环境的多线程架构与V8堆内存物理隔离)
2. [线程通信机制与底层指针转移内核](#2-线程通信机制与底层指针转移内核)
3. [共享内存模型&数据竞态&Atomics原子操作](#3-共享内存模型&数据竞态&Atomics原子操作)
4. [离线沙盒与生命周期管理的三大Worker矩阵对比](#4-离线沙盒与生命周期管理的三大Worker矩阵对比)
5. [并发模型核心术语速查表](#5-并发模型核心术语速查表)

---

## 1. 宿主环境的多线程架构与V8堆内存物理隔离

### 1.1 语言规范与宿主边界

ECMAScript (ECMA-262) 规范本身仅定义了单线程控制流模型: 一个执行上下文栈 (Execution Context Stack), 一个微任务队列 (Microtask Queue), 以及一个事件循环 (Event Loop)。规范层面对"线程"没有任何概念。

多线程能力完全由 **宿主环境 (Host Environment)** 提供。在浏览器中, 宿主为 Blink/Chromium。Blink 通过操作系统线程调度原语 (pthread / Windows Thread) 为 JS 运行时注入多线程能力, 并将该能力以 Web Worker API 的形式暴露给开发者。这一边界由 **HTML Living Standard** 的 Web Workers 章节规范化。

```
┌───────────────────────────────────────────────────────┐
│                    ECMA-262 规范层                      │
│  单线程控制流 / ECS / Microtask Queue / Event Loop      │
└───────────────────────────────────────────────────────┘
              ▲ JS 引擎实现 (V8)
┌───────────────────────────────────────────────────────┐
│                 HTML Living Standard                   │
│         Web Workers / MessageChannel / SAB             │
└───────────────────────────────────────────────────────┘
              ▲ 宿主环境实现 (Blink/Chromium)
┌───────────────────────────────────────────────────────┐
│               OS Thread Scheduler (内核层)              │
│           pthread_create / POSIX Threads               │
└───────────────────────────────────────────────────────┘
```

### 1.2 V8 Isolate 内存模型深度解构

V8 用 **Isolate** 表示一个完全自治的 JavaScript 引擎实例。主线程持有一个 Isolate, 每个 Dedicated Worker 线程同样持有一个 **独立且完全隔离** 的 Isolate。

每个 Isolate 内部包含:

| 内存/执行单元 | 说明 |
|---|---|
| Heap Space (堆内存) | 分为新生代 (Young Generation)、老生代 (Old Generation)、大对象空间 (Large Object Space) |
| Execution Context Stack | 函数调用栈, 维护当前执行上下文 |
| Microtask Queue | `Promise` 回调等微任务的独立队列 |
| Garbage Collector | 每个 Isolate 独立运行 Minor GC / Major GC |
| Built-in Objects | `Array`, `Object`, `Promise` 等内置对象的独立副本 |

```
┌─────────────────────────────────────────────────────────────────┐
│  主线程 (Main Thread)           Worker 线程 (Worker Thread)       │
│  ┌─────────────────────┐       ┌─────────────────────┐          │
│  │   V8 Isolate #0     │       │   V8 Isolate #1     │          │
│  │ ┌─────────────────┐ │       │ ┌─────────────────┐ │          │
│  │ │  Young Gen Heap │ │       │ │  Young Gen Heap │ │          │
│  │ │  Old Gen Heap   │ │  ✗   │ │  Old Gen Heap   │ │          │
│  │ │  LO Space       │ │ (无法 │ │  LO Space       │ │          │
│  │ │  ECS            │ │ 跨越) │ │  ECS            │ │          │
│  │ │  Microtask Q    │ │       │ │  Microtask Q    │ │          │
│  │ │  GC             │ │       │ │  GC             │ │          │
│  │ └─────────────────┘ │       │ └─────────────────┘ │          │
│  │  window / document  │       │  self (WorkerGlobal) │          │
│  └─────────────────────┘       └─────────────────────┘          │
└─────────────────────────────────────────────────────────────────┘
```

**为什么 Worker 无法访问 `window` 和 DOM?**

`window` 对象是主线程 Isolate #0 堆内存中的一个 C++ Wrapper 对象, 其内部持有指向 Blink `LocalFrame` C++ 对象的裸指针。Worker 的 Isolate #1 与 Isolate #0 的堆内存在物理地址空间上完全隔离, 不存在任何共享的 C++ 对象指针。在 Worker 内部执行 `window` 时, 该标识符在 Isolate #1 的全局作用域中根本不存在绑定, 直接抛出 `ReferenceError`。这不是运行时的访问限制, 而是物理内存层面的隔离边界。

---

## 2. 线程通信机制与底层指针转移内核

### 2.1 结构化克隆 (Structured Clone) - 内存代价分析

调用 `postMessage(data)` 时, Blink 启动结构化克隆算法。完整流程如下:

```
主线程 Isolate #0                          Worker Isolate #1
┌──────────────────────────────┐           ┌──────────────────────────┐
│  JS Object (Old Gen Heap)    │           │                          │
│  { id: 1, buf: [1,2,...n] }  │           │                          │
│           │                  │           │                          │
│           ▼                  │           │                          │
│  V8ScriptValueSerializer     │           │                          │
│  深度遍历对象图               │           │                          │
│           │                  │           │                          │
│           ▼                  │           │                          │
│  Serialized Data Buffer      │           │                          │
│  [二进制中间缓冲区]            │──────────▶│  V8ScriptValueDeserializer│
│  (临时内存分配 Alloc Spike)   │  IPC/管道  │  反序列化                 │
│           │                  │           │           │              │
│           ▼                  │           │           ▼              │
│  原对象继续存活于主线程堆      │           │  新 JS Object (新分配堆)  │
│  (双份内存占用)               │           │  { id: 1, buf: [1,2,...n]}│
└──────────────────────────────┘           └──────────────────────────┘

时间线:
T0: 主线程序列化开始 → 主线程 CPU 被占用 (阻断渲染帧)
T1: 中间缓冲区分配 → 内存峰值出现 (原数据 + 序列化缓冲区同时存在)
T2: IPC 传输
T3: Worker 端反序列化 → 再次分配与原数据等量的新内存
T4: 中间缓冲区 GC 回收 → 触发 GC Pause
```

对于 MB 级别的大对象, 序列化过程在主线程同步执行, 直接占用主线程 CPU 时间片, 导致帧率下降。同时, 序列化中间缓冲区和目标堆对象同时存活, 内存峰值为原数据的 **3 倍** (原对象 + 序列化缓冲区 + Worker 端新对象)。

```javascript
// 结构化克隆示例 - 注意大数据量时的主线程阻断成本
const worker = new Worker('worker.js');

const largeData = new Array(1_000_000).fill(0).map((_, i) => ({ id: i }));

// 此调用在主线程同步序列化 largeData, CPU 密集型操作
worker.postMessage(largeData);
```

### 2.2 转移所有权 (Transferable Objects) - 零拷贝控制

转移机制允许将 `ArrayBuffer` 或 `MessagePort` 的 **所有权** 从一个 Isolate 转移到另一个, 而非复制数据。

**零拷贝的 C++ 内核机制:**

Blink 中, 每个 `ArrayBuffer` 的 JS Wrapper 对象持有一个指向 `v8::BackingStore` 的智能指针。`BackingStore` 封装了操作系统分配的实际物理内存块的裸指针。

```
转移前:
┌─────────────────────────────────────────────────────────┐
│ 主线程 Isolate #0                                        │
│  ArrayBuffer (JS Wrapper)                               │
│  └──▶ v8::BackingStore ──▶ [物理内存块 0x7f3a00000000]  │
└─────────────────────────────────────────────────────────┘

调用 postMessage(buffer, [buffer]) 后:

┌─────────────────────────────────────────────────────────┐
│ 主线程 Isolate #0                                        │
│  ArrayBuffer (JS Wrapper) → Detached State              │
│  └──▶ BackingStore 指针 = null (切断)                   │
│  byteLength = 0                                         │
└─────────────────────────────────────────────────────────┘

┌─────────────────────────────────────────────────────────┐
│ Worker Isolate #1                                        │
│  ArrayBuffer (新 JS Wrapper, 影子对象)                  │
│  └──▶ v8::BackingStore ──▶ [物理内存块 0x7f3a00000000]  │
│                              (同一物理地址, 零拷贝)       │
└─────────────────────────────────────────────────────────┘
```

```javascript
// main.js
const worker = new Worker('worker.js');

// 分配 64MB 的 ArrayBuffer
const buffer = new ArrayBuffer(64 * 1024 * 1024);
const view = new Int32Array(buffer);
view[0] = 42;

// 将 buffer 放入转移列表, BackingStore 指针将被切断并移交
worker.postMessage({ data: buffer }, [buffer]);

// 转移后: buffer 进入 Detached 状态, 访问将抛出 TypeError
console.log(buffer.byteLength); // 0
```

```javascript
// worker.js
self.onmessage = (e) => {
    // Worker 端接收到与原 BackingStore 同一物理地址绑定的新 ArrayBuffer
    const received = new Int32Array(e.data.data);
    console.log(received[0]); // 42 - 无任何拷贝开销
};
```

### 2.3 MessageChannel - 动态拓扑解耦与 P2P 通信

`MessageChannel` 创建一对互联的 `MessagePort`, 两端通过底层管道直接通信。通过将 Port 以 Transferable 方式传递给不同 Worker, 可以建立 **绕过主线程的 P2P 直连通道**, 消除主线程的中转调度开销。

```
传统架构 (主线程中转):
Worker A ──▶ 主线程 ──▶ Worker B   (主线程参与每次消息转发)

MessageChannel P2P 架构:
Worker A ◀──────────────▶ Worker B  (直连, 主线程不参与)
```

```javascript
// main.js - 建立两个 Worker 之间的 P2P 直连通道
const workerA = new Worker('workerA.js');
const workerB = new Worker('workerB.js');

const { port1, port2 } = new MessageChannel();

// port1 的所有权转移给 workerA
workerA.postMessage({ port: port1 }, [port1]);

// port2 的所有权转移给 workerB
workerB.postMessage({ port: port2 }, [port2]);

// 此后 workerA 与 workerB 通过各自持有的 Port 直接通信
// 主线程不再参与消息传递
```

```javascript
// workerA.js
self.onmessage = (e) => {
    const port = e.data.port;
    // 通过 P2P 端口直接向 workerB 发送消息
    port.postMessage({ result: 'hello from A' });

    port.onmessage = (msg) => {
        console.log('A received:', msg.data);
    };
};
```

```javascript
// workerB.js
self.onmessage = (e) => {
    const port = e.data.port;

    port.onmessage = (msg) => {
        console.log('B received:', msg.data); // 'hello from A'
        // 直接回复 workerA, 无需经过主线程
        port.postMessage({ result: 'hello from B' });
    };
};
```

---

## 3. 共享内存模型&数据竞态&Atomics原子操作

### 3.1 SharedArrayBuffer 的多 Isolate 共享拓扑

`SharedArrayBuffer` (SAB) 与普通 `ArrayBuffer` 的根本区别在于其底层使用 `v8::SharedBackingStore`。多个 V8 Isolate 的虚拟地址空间可以同时映射到 **同一块 C++ 物理内存**, 实现无拷贝的实时多线程读写。

```
┌──────────────────────┐    ┌──────────────────────┐    ┌──────────────────────┐
│  主线程 Isolate #0    │    │  Worker Isolate #1   │    │  Worker Isolate #2   │
│                      │    │                      │    │                      │
│  SAB JS Wrapper      │    │  SAB JS Wrapper      │    │  SAB JS Wrapper      │
│  └──▶ SharedBacking  │    │  └──▶ SharedBacking  │    │  └──▶ SharedBacking  │
│        Store ─────────────────────Store ──────────────────────Store          │
│                      │    │          │           │    │                      │
└──────────────────────┘    └──────────│───────────┘    └──────────────────────┘
                                       ▼
                         ┌─────────────────────────┐
                         │  物理内存块 (RAM)          │
                         │  0x7f3a00000000          │
                         │  [共享数据区]              │
                         └─────────────────────────┘
```

### 3.2 跨源隔离安全性限制 (COOP/COEP)

**历史根源 - Spectre 幽灵漏洞:**

2018 年 Spectre 硬件侧信道漏洞被披露。攻击者可以利用高精度定时器 (如 `SharedArrayBuffer` + 自旋等待构成的纳秒级计时器) 测量 CPU 推测执行的缓存命中时序差异, 从而读取同一进程内跨源 iframe 的内存数据。各大浏览器随即全面禁用 `SharedArrayBuffer`。

**现代浏览器的解锁条件:**

启用 `SharedArrayBuffer` 必须满足 **跨源隔离 (Cross-Origin Isolation)** 状态, 要求服务器端配置以下 HTTP 响应头:

```http
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: require-corp
```

`COOP: same-origin` 将页面放入独立的浏览器进程, 切断与跨源页面的 `window` 引用链。`COEP: require-corp` 要求所有子资源必须携带 `Cross-Origin-Resource-Policy` 头或为同源资源。两者配合使该页面进程成为物理隔离的沙盒, 彻底消除 Spectre 的跨进程内存探测攻击面。

验证方式:

```javascript
// 检测当前页面是否处于跨源隔离状态
console.log(self.crossOriginIsolated); // true 时才可安全使用 SharedArrayBuffer
```

### 3.3 数据竞态 (Data Race) 的并发故障模拟

以下代码演示了两个 Worker 对共享内存中同一 `Int32` 地址执行 `counter++` 的竞态场景:

```javascript
// main.js - 数据竞态演示 (反例)
const sab = new SharedArrayBuffer(4);
const sharedArr = new Int32Array(sab);

const workerA = new Worker('race-worker.js');
const workerB = new Worker('race-worker.js');

workerA.postMessage({ sab, iterations: 100_000 });
workerB.postMessage({ sab, iterations: 100_000 });

// 预期结果: 200000
// 实际结果: 小于 200000 的随机值 (数据丢失)
```

```javascript
// race-worker.js
self.onmessage = ({ data: { sab, iterations } }) => {
    const arr = new Int32Array(sab);
    for (let i = 0; i < iterations; i++) {
        // counter++ 在 CPU 层面分解为三条非原子指令:
        // 1. LOAD:  将内存地址的值读入 CPU 寄存器 (e.g. REG = 5)
        // 2. ADD:   在寄存器中执行加法       (e.g. REG = REG + 1 = 6)
        // 3. STORE: 将寄存器值写回内存地址   (e.g. MEM[addr] = 6)
        arr[0]++;
    }
};
```

**MESI 协议下的数据踩踏推导:**

```
时间轴 (两核心并发, MEM[addr] 初始值 = 5):

CPU Core 0 (Worker A)          CPU Core 1 (Worker B)
│                              │
├─ LOAD: 读取 MEM[addr]=5     │
│  Cache Line 进入 Exclusive   │
│                              ├─ LOAD: 读取 MEM[addr]=5
│                              │  发出 Bus Read, Core 0 响应
│                              │  两个 Cache Line 均变为 Shared
├─ ADD: REG0 = 5+1 = 6        │
│                              ├─ ADD: REG1 = 5+1 = 6
├─ STORE: MEM[addr] = 6       │
│  发出 BusUpgr 无效化其他核    │
│                              ├─ STORE: MEM[addr] = 6
│                              │  (Core 1 的 Cache 已被标记 Invalid,
│                              │   但 REG1 中的 6 已经是脏数据)
│                              │  最终写入 6, 而非正确的 7
▼                              ▼

结果: MEM[addr] = 6 (期望 7, 丢失一次写入)
      100000 次迭代中此类冲突大量发生, 最终值严重偏低
```

### 3.4 Atomics 原子操作内核与互斥锁实现

`Atomics` 对象的每个方法直接映射到 CPU 的原子汇编指令, 以 `Atomics.compareExchange()` 为例, 其在 x86 架构下映射为 `LOCK CMPXCHG` 指令。`LOCK` 前缀在多核系统中触发缓存锁 (Cache Lock) 或总线锁 (Bus Lock), 确保"读-比较-写"三步操作对所有 CPU 核心呈现为不可分割的原子操作。

下面实现一个完整的多线程互斥锁 (Mutex) 与任务队列消费模式:

```javascript
// main.js - 主线程: 初始化共享内存结构并分发任务

// 共享内存布局:
// Index 0: Mutex 锁状态 (0=未锁, 1=已锁)
// Index 1: 任务队列写指针 (生产者游标)
// Index 2: 任务队列读指针 (消费者游标)
// Index 3~N: 任务数据区
const QUEUE_SIZE = 64;
const sab = new SharedArrayBuffer((QUEUE_SIZE + 3) * 4);
const ctrl = new Int32Array(sab);

const MUTEX_IDX  = 0;
const WRITE_IDX  = 1;
const READ_IDX   = 2;
const DATA_START = 3;

// 初始化控制区: 锁未持有, 读写指针均为 0
Atomics.store(ctrl, MUTEX_IDX, 0);
Atomics.store(ctrl, WRITE_IDX, 0);
Atomics.store(ctrl, READ_IDX,  0);

const workerA = new Worker('consumer.js');
const workerB = new Worker('consumer.js');

workerA.postMessage({ sab });
workerB.postMessage({ sab });

// 生产者: 向共享队列写入 20 个任务
for (let i = 1; i <= 20; i++) {
    let written = false;
    while (!written) {
        // CAS 尝试获取互斥锁: 期望旧值 0 (未锁), 写入新值 1 (加锁)
        // LOCK CMPXCHG 指令确保此操作原子完成, 阻止并发写入
        const prev = Atomics.compareExchange(ctrl, MUTEX_IDX, 0, 1);
        if (prev === 0) {
            // 成功持有锁, 读取当前写指针
            const wp = Atomics.load(ctrl, WRITE_IDX);
            // 将任务 ID 写入队列数据区
            Atomics.store(ctrl, DATA_START + (wp % QUEUE_SIZE), i);
            // 推进写指针, store 确保数据写入对其他核可见后再更新指针
            Atomics.store(ctrl, WRITE_IDX, wp + 1);
            // 释放互斥锁: 写入 0 解锁
            Atomics.store(ctrl, MUTEX_IDX, 0);
            // 唤醒最多 1 个正在 wait 的 Worker 线程来消费新任务
            Atomics.notify(ctrl, MUTEX_IDX, 1);
            written = true;
        }
        // prev === 1 说明锁被其他线程持有, 自旋重试 (busy-wait)
    }
}
```

```javascript
// consumer.js - Worker 线程: 加锁消费共享任务队列

const MUTEX_IDX  = 0;
const WRITE_IDX  = 1;
const READ_IDX   = 2;
const DATA_START = 3;
const QUEUE_SIZE = 64;

let ctrl;

self.onmessage = ({ data: { sab } }) => {
    ctrl = new Int32Array(sab);
    consumeLoop();
};

function consumeLoop() {
    while (true) {
        // Atomics.wait(): 若 ctrl[MUTEX_IDX] 的当前值 === 0,
        // 则将本线程挂起到操作系统等待队列中 (futex_wait), 释放 CPU
        // 直到主线程调用 Atomics.notify() 才被唤醒
        // 注意: wait 的第三个参数为期望值, 若不匹配则立即返回 'not-equal'
        Atomics.wait(ctrl, MUTEX_IDX, 1);

        // 被唤醒后, 尝试 CAS 获取互斥锁
        const acquired = Atomics.compareExchange(ctrl, MUTEX_IDX, 0, 1);
        if (acquired !== 0) {
            // 锁被其他 Worker 抢先获取, 放弃本次竞争, 重新进入等待
            continue;
        }

        // 成功持锁后, 读取读写指针判断队列是否有任务
        const rp = Atomics.load(ctrl, READ_IDX);
        const wp = Atomics.load(ctrl, WRITE_IDX);

        if (rp >= wp) {
            // 队列为空, 释放锁后重新等待
            Atomics.store(ctrl, MUTEX_IDX, 0);
            continue;
        }

        // 读取任务数据
        const taskId = Atomics.load(ctrl, DATA_START + (rp % QUEUE_SIZE));
        // 推进读指针
        Atomics.store(ctrl, READ_IDX, rp + 1);
        // 释放互斥锁, 允许其他 Worker 或主线程获取
        Atomics.store(ctrl, MUTEX_IDX, 0);

        // 在锁外执行实际计算任务, 避免长时间持锁阻塞其他线程
        processTask(taskId);
    }
}

function processTask(id) {
    // 模拟 CPU 密集型计算
    let result = 0;
    for (let i = 0; i < 1_000_000; i++) result += i;
    console.log(`Worker processed task #${id}, result: ${result}`);
}
```

---

## 4. 离线沙盒与生命周期管理的三大Worker矩阵对比

### 4.1 多线程控制矩阵

| 维度 | Dedicated Worker | Shared Worker | Service Worker |
|---|---|---|---|
| **独立性** | 与单一创建者一对一绑定 | 可被同源多个页面/Worker 共享 | 独立于所有页面, 注册于 Origin 级别 |
| **生命周期** | 随创建者页面关闭而终止 | 所有持有者关闭后终止 | 持久注册, 浏览器控制激活/停用 |
| **通信范围** | 仅限创建者与 Worker 之间 | 所有连接的浏览上下文 | 拦截该 Origin 下所有 fetch 请求 |
| **是否常驻** | 否 | 否 (引用归零后终止) | 是 (可离线拦截, 推送通知) |
| **全局对象** | `DedicatedWorkerGlobalScope` | `SharedWorkerGlobalScope` | `ServiceWorkerGlobalScope` |
| **典型用途** | CPU 密集型计算卸载 | 多标签页状态同步 | 离线缓存, 网络代理, 推送通知 |
| **系统线程开销** | 每实例一个 OS 线程 | 每实例一个 OS 线程 | 独立进程/线程, 浏览器管理 |

### 4.2 系统级线程开销与优雅销毁机制

在 Chromium 架构中, 每个 Dedicated Worker 实例通过 `WebWorkerFetchContext` 对应一个底层系统级物理线程 (POSIX pthread 或 Windows Thread)。OS 线程的创建成本为微秒到毫秒级, 并占用独立的线程栈内存 (通常 1~8 MB)。**严禁将 Worker 视为低成本对象**, 如替代普通函数闭包来执行简短逻辑。

正确的生命周期管理模式:

```javascript
// main.js - 主线程侧: 计算完毕后立即回收 Worker 持有的 OS 线程资源
const worker = new Worker('compute.js');

worker.onmessage = ({ data }) => {
    console.log('计算结果:', data.result);

    // terminate() 向 OS 发送线程终止信号, 回收:
    // 1. 底层 pthread 句柄
    // 2. Worker 的 V8 Isolate 堆内存
    // 3. Blink 侧的 WebWorkerFetchContext
    // 防止物理线程常驻导致 Renderer 进程句柄泄漏
    worker.terminate();
};

worker.postMessage({ input: [1, 2, 3, 4, 5] });
```

```javascript
// compute.js - Worker 内部侧: 任务完成后主动关闭自身
self.onmessage = ({ data }) => {
    const result = data.input.reduce((acc, v) => acc + v, 0);

    self.postMessage({ result });

    // self.close() 是 Worker 内部的自销毁入口:
    // 清空事件队列, 停止接受新消息, 通知 Blink 启动线程回收流程
    // 与主线程 terminate() 互为补充, 覆盖"Worker 主动结束"的场景
    self.close();
};
```

---

## 5. 并发模型核心术语速查表

| 术语 | 定义 | 精确触发时机 | 核心作用 |
|---|---|---|---|
| **V8 Isolate** | V8 引擎的完全自治实例, 包含独立堆内存, ECS, GC | 主线程启动时创建 #0; 每个 Worker 创建时生成新 Isolate | 实现多线程间的内存物理隔离边界 |
| **BackingStore** | `ArrayBuffer` 底层封装的 C++ 物理内存块描述符 | `new ArrayBuffer(n)` 时由 V8 分配并创建 | 持有指向实际 RAM 的裸指针, 是零拷贝转移的操作对象 |
| **Detached State** | `ArrayBuffer` 在转移后进入的失效状态 | 调用 `postMessage(buf, [buf])` 完成后立即触发 | BackingStore 指针被切断, `byteLength` 归零, 防止悬空指针访问 |
| **Data Race** | 多线程在无同步保护下并发读写同一内存地址的并发故障 | 多 Worker 对同一 SAB 地址执行非原子读-改-写时 | 导致运算结果不确定, 数据丢失 |
| **CAS (Compare-And-Swap)** | 原子性地比较内存值与期望值, 相等则写入新值的硬件原语 | 调用 `Atomics.compareExchange()` 时 | 实现无锁算法与自旋锁的基础指令, 映射 x86 `LOCK CMPXCHG` |
| **Cross-Origin Isolation** | 通过 COOP+COEP 使页面进程物理隔离的浏览器安全状态 | 服务器响应头同时携带 `COOP: same-origin` 和 `COEP: require-corp` 时 | 是启用 `SharedArrayBuffer` 的必要前提条件 |
| **`Atomics.load()`** | 以原子方式读取 SAB 指定索引的值 | 需要保证读取操作的内存可见性时调用 | 防止 CPU 乱序执行导致读取到过期的缓存值 |
| **`Atomics.store()`** | 以原子方式向 SAB 指定索引写入值 | 需要保证写入操作对其他线程立即可见时调用 | 触发缓存一致性协议, 确保写入结果跨核可见 |
| **`Atomics.wait()`** | 检查 SAB 指定索引的值, 若匹配则将线程挂起到 OS 等待队列 | Worker 线程发现无任务可消费时主动调用 | 释放 CPU 时间片 (futex_wait), 避免忙等待空转 |
| **`Atomics.notify()`** | 唤醒在指定 SAB 索引上等待的一个或多个线程 | 生产者向队列写入新任务后调用 | 触发 OS 调度器将挂起的 Worker 线程移入就绪队列 |
| **`Atomics.compareExchange()`** | CAS 原子操作: 若旧值匹配则写入新值, 返回旧值 | 实现自旋锁加锁逻辑时调用 | 映射 `LOCK CMPXCHG`, 保证加锁操作的原子性, 防止多线程同时持锁 |

Note: *`Atomics.wait()` 不能在主线程中调用, 因为阻塞主线程将冻结 UI 渲染。仅可在 Worker 线程中使用。主线程应使用 `Atomics.waitAsync()` (返回 Promise 的非阻塞变体)。*
