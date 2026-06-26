# 第十一章: Node.js 流式数据控制内核与四大原生流拓扑

> 基于 Node.js LTS `stream` 核心源码架构与 V8 引擎内存分配约束规范。
> 默认运行于严格模式。在严格模式下, 向已销毁 (`stream.destroyed === true`) 或已关闭的流执行非法写操作时,
> Node.js 运行时将同步抛出 `ERR_STREAM_DESTROYED` 或 `ERR_STREAM_WRITE_AFTER_END` 类型的 `Error` 实例,
> 异常判定发生在 `Writable.prototype.write()` 的入口守卫处, 属于 JavaScript 层运行时异常, 不涉及 C++ 层捕获。

---

## 目录

1. [原生流式架构的原型链级联与事件驱动底座](#1-原生流式架构的原型链级联与事件驱动底座)
2. [可读流底层的三角驱动内核与高精度内存水位的物理边界](#2-可读流底层的三角驱动内核与高精度内存水位的物理边界)
3. [流动模式与暂停模式的双轨刚性切换机制](#3-流动模式与暂停模式的双轨刚性切换机制)
4. [现代化异步迭代器消费内幕与对象模式内存分裂](#4-现代化异步迭代器消费内幕与对象模式内存分裂)
5. [基于四大基础流的工业级自组装二进制加工沙盒](#5-基于四大基础流的工业级自组装二进制加工沙盒)
6. [技术附录](#6-技术附录)

---

## 1. 原生流式架构的原型链级联与事件驱动底座

### 1.1 EventEmitter 到 Stream 的级联进化逻辑

Node.js 的流体系并非平地起楼。每一个具体流实例的背后, 都存在一条严格的 JavaScript 原型链继承路径:

```
stream.Readable -> stream.Stream -> events.EventEmitter -> Object
```

`stream.Stream` 本身几乎是一个空壳基类, 其物理价值在于将 `events.EventEmitter` 的完整原型带入流的继承体系。这意味着任何 `stream.Readable` 或 `stream.Writable` 实例, 本质上都是一个增强型 `EventEmitter` 对象, 其原型链上完整地保留了 `on()`, `emit()`, `removeListener()` 等事件分发机制的函数指针。

**为何流吞吐必须构建在 EventEmitter 之上?**

流式 I/O 的核心特征是状态的异步跃迁。数据到达、缓冲区耗尽、传输完成、异常中断, 这些状态变更在时间轴上是不可预测的。EventEmitter 的同步函数指针数组遍历机制 (`listeners` 数组的线性 `for` 遍历) 恰好提供了一种零拷贝的状态广播通道:

| 事件信号 | 物理语义 | 触发方向 |
|---|---|---|
| `data` | 有数据块可供消费 | Readable -> 消费者 |
| `end` | 源端数据已全部推送完毕 | Readable -> 消费者 |
| `error` | 流内部发生不可恢复的异常 | 任意流 -> 消费者 |
| `drain` | Writable 缓冲区已抽干, 可继续写入 | Writable -> 生产者 |
| `finish` | Writable 所有数据已落盘/完成 | Writable -> 生产者 |

`emit('data', chunk)` 的执行路径如下: Node.js 从 `EventEmitter` 实例的内部 `_events` 对象中查找 `data` 键对应的函数指针 (或函数指针数组), 随后在**当前调用栈**上同步遍历执行所有已注册的监听器。这意味着 `data` 事件的传递是**同步**的, 不涉及任何 Promise 或 `setImmediate` 的插入。

### 1.2 面向对象流基类的抽象契约设计

`stream.Readable`, `stream.Writable`, `stream.Duplex`, `stream.Transform` 这四大基类是高度抽象的。它们内部实现了完整的状态机调度逻辑 (缓冲区管理、背压控制、事件触发时机), 但刻意将**数据的物理来源与物理去向**留白为抽象钩子函数 (Hooks)。

具体而言, 子类实现者必须履行以下物理契约:

- `Readable` 子类必须重写 `_read(size)`: 声明"当框架需要数据时, 如何向物理介质发起 I/O 请求"。
- `Writable` 子类必须重写 `_write(chunk, encoding, callback)`: 声明"当框架有数据需要落盘时, 如何向物理介质执行写操作"。
- `Transform` 子类必须重写 `_transform(chunk, encoding, callback)`: 声明"如何将输入字节序列转化为输出字节序列"。

这些钩子函数由 Node.js 内部 C++ 绑定层 (`stream_wrap.cc`, `tcp_wrap.cc` 等) 在具体场景下提供实现, 也可由纯 JavaScript 层的子类覆盖。未实现钩子而直接实例化基类, 将在运行时抛出 `ERR_METHOD_NOT_IMPLEMENTED`。

---

## 2. 可读流底层的三角驱动内核与高精度内存水位的物理边界

### 2.1 read(), push(), _read() 的状态机循环三角关系

这是 Node.js 流机制最容易产生认知偏差的核心区域。三者的职责边界必须被精确区分:

**第一角: `stream.read(size)` -- 面向用户/框架的公有消费接口**

`read(size)` 是消费者 (或 `pipe()` 内部框架) 调用的公有方法。其执行路径如下:

1. 检查内部缓冲区链表 (`readableState.buffer`) 中是否已积累足够 `size` 字节的数据。
2. 若缓冲区中数据充足, 直接从链表头部切割并返回一个 `Buffer` 实例。
3. 若缓冲区数据不足 (`readableState.length < size` 或缓冲区为空), 且流尚未结束, 则**自动触发**私有钩子 `_read()`, 请求底层补充数据, 本次 `read()` 调用返回 `null`。

**第二角: `stream._read(size)` -- 面向底层物理介质的私有抽象钩子**

`_read(size)` 永远不应被业务代码直接调用。它是流框架内部状态机在判断"需要补充数据"时, 向子类发出的请求信号。子类在 `_read()` 内部发起真实的异步 I/O (如 `fs.read()`, socket 读取等), 待数据就绪后, 必须主动调用 `this.push(chunk)` 将数据上报给框架。

**第三角: `stream.push(chunk)` -- 面向内部缓冲区链表的灌注接口**

`push(chunk)` 的物理本质不是将数据直接交付给消费者, 而是将 `Buffer` 或字符串同步写入流内部的缓冲区链表 (`readableState.buffer`)。框架随后根据当前模式决定是触发 `data` 事件 (流动模式) 还是静止等待消费者主动 `read()` (暂停模式)。

`push(null)` 是流结束信号, 触发后流将在消费完剩余缓冲区数据后发出 `end` 事件。

`push()` 的返回值至关重要: 若返回 `false`, 代表内部缓冲区字节数已达到或超过 `highWaterMark`, 底层实现**应当**立即停止继续调用 `push()`, 直到收到 `readable` 事件或 `read()` 被再次调用。

```
消费者 read(size)
       |
       v
  缓冲区是否充足?
    否 -> 触发 _read() -> 底层 I/O -> push(chunk) -> 写入缓冲区
    是 -> 直接返回 Buffer
                                             |
                                    push() 返回 false?
                                      是 -> 停止 _read() 循环
                                      否 -> 继续 _read()
```

下面的代码演示了三角驱动的最小实现:

```js
const { Readable } = require('stream');

class CounterSource extends Readable {
  constructor(limit) {
    // highWaterMark 设为 1 字节, 强制每次 read() 都触发 _read()
    // 这使三角驱动循环在最小粒度上可观测
    super({ highWaterMark: 1 });
    this._limit = limit;
    this._current = 0;
  }

  // _read() 是框架钩子, 永远不由业务层直接调用
  // 每次框架需要数据时, 此方法被激活一次
  _read() {
    if (this._current >= this._limit) {
      // push(null) 写入 EOF 信号到缓冲区链表尾部
      // V8 堆上的 null 引用被框架识别为流终止标记
      this.push(null);
      return;
    }
    // push() 将 Buffer 灌入内部 readableState.buffer 链表
    // 返回值 false 意味着缓冲区水位已达 highWaterMark, 应暂停推送
    const shouldContinue = this.push(Buffer.from([this._current++]));
    // 若 push() 返回 false, 遵守背压信号, 不继续推送
    // 框架将在缓冲区被消费后自动重新激活 _read()
    if (!shouldContinue) return;
  }
}
```

### 2.2 highWaterMark 在 Readable 侧的物理防御水位线定义

`highWaterMark` 是可读流缓冲区的**软性阀门**, 默认值为 `16 * 1024` (16 KB)。对其物理语义存在一个极为常见的误解, 必须在此纠正:

**错误理解**: `highWaterMark` 是流缓冲区能容纳的最大内存上限, 超过后写入会被拒绝。

**正确理解**: `highWaterMark` 是"是否应继续向底层物理介质索取数据"的阀门开关。流的内部缓冲区**可以在技术层面突破此限制继续累积数据** (若消费速度持续低于生产速度), 但 `push()` 方法在检测到 `readableState.length >= highWaterMark` 时, 会将返回值从 `true` 切换为 `false`, 以此向 `_read()` 实现者发出"停止继续推送"的信号。

其控制流的完整因果链如下:

1. `readableState.length` 累积到 `>= highWaterMark`
2. `push(chunk)` 返回 `false`
3. 规范的 `_read()` 实现检测到 `false` 后停止继续发起 I/O
4. 物理数据源的生产行为在源头被暂停 (背压传导到上游)
5. 消费者调用 `read()` 消费数据, `readableState.length` 下降
6. 框架检测到水位下降, 自动再次调用 `_read()`, 恢复数据供给

这就是 Node.js 流背压机制 (Backpressure) 的物理基础。

---

## 3. 流动模式与暂停模式的双轨刚性切换机制

### 3.1 readableState.flowing 的三值状态位

可读流的内部私有状态对象 `readableState` 持有一个关键属性 `flowing`, 其类型为 `boolean | null`, 物理上只能取三个值:

| 值 | 物理语义 |
|---|---|
| `null` | 初始状态, 流刚创建, 尚未建立消费关系 |
| `true` | 流动模式, 数据持续自动触发 `data` 事件推送至消费者 |
| `false` | 暂停模式, 数据静止积压在 `readableState.buffer` 链表中, 等待显式 `read()` |

### 3.2 流动模式的激活与三轨触发路径

一旦流进入流动模式 (`readableState.flowing === true`), 内部调度器将绕过缓冲区积压机制, 在 `push(chunk)` 完成后立即触发 `emit('data', chunk)`, 将数据直接喷射到 `data` 事件监听器。三种将流切换为流动模式的路径:

1. **监听 `data` 事件**: `stream.on('data', handler)` 被调用时, 内部 `readableState.flowing` 从 `null` 被置为 `true`。这是最常见的隐式激活路径。
2. **显式调用 `resume()`**: 直接将 `readableState.flowing` 置为 `true`, 并触发内部调度循环。
3. **通过 `pipe()` 绑定下游**: `pipe()` 内部会调用 `resume()`, 同时注册背压监控逻辑。

### 3.3 暂停模式的回归与显式控制

流回归暂停模式 (`readableState.flowing === false`) 的路径:

1. **移除所有 `data` 监听器**: `stream.removeAllListeners('data')` 后, 若无其他激活路径, 流滑落回暂停模式。
2. **显式调用 `pause()`**: 立即将 `readableState.flowing` 置为 `false`, 停止 `data` 事件的自动触发。
3. **下游背压拦截**: `pipe()` 监测到下游 Writable 的 `write()` 返回 `false` 时, 自动对上游调用 `pause()`, 切断数据流, 等待下游 `drain` 事件后再调用 `resume()`。

在暂停模式下, 数据完全静止于 `readableState.buffer` 链表。消费者必须显式、循环地调用 `stream.read()` 才能逐步抽干缓冲区:

```js
const { Readable } = require('stream');

const src = new Readable({ read() {} });
src.push('alpha');
src.push('beta');
src.push(null);

// 暂停模式下, 必须显式调用 read() 才能取出数据
// 此时 readableState.flowing === null (未激活流动模式)
src.on('readable', () => {
  let chunk;
  // 循环调用 read() 直到返回 null (缓冲区已空)
  // 每次 read() 从 readableState.buffer 链表头部弹出一个节点
  while ((chunk = src.read()) !== null) {
    process.stdout.write(chunk);
  }
});
```

---

## 4. 现代化异步迭代器消费内幕与对象模式内存分裂

### 4.1 for await...of 消费可读流的底层 Promise 状态机映射

`for await...of` 是 ES2018 引入的异步迭代协议, Node.js 流在 v10+ 中实现了 `Symbol.asyncIterator` 接口, 使可读流可以直接作为异步迭代目标。

V8 执行 `for await...of stream` 时的底层行为链路:

1. 调用 `stream[Symbol.asyncIterator]()` 获取异步迭代器对象。
2. 迭代器内部**强制将流切换为暂停模式** (`pause()`), 接管流的消费控制权。
3. 每次循环迭代时, 迭代器隐式调用 `stream.read()`:
   - 若 `read()` 返回非 `null` 的 `Buffer` 数据块, 将其包装为 `{ value: chunk, done: false }` 并立即 resolve, 继续下一次迭代。
   - 若 `read()` 返回 `null` (缓冲区暂时为空但流未结束), 迭代器在内部创建一个 **Promise**, 挂起当前微任务检查点, 等待流的 `readable` 事件 (代表新数据已被 `push()` 灌入缓冲区) 或 `end` 事件触发后 resolve 该 Promise。
4. 收到 `end` 事件时, 迭代器返回 `{ value: undefined, done: true }`, 循环终止。

这使得开发者可以用完全同步的线性代码结构消费异步二进制流, 无需手动管理事件监听器的注册与注销:

```js
const { Readable } = require('stream');

// 构造一个模拟异步数据源的可读流
const asyncSrc = new Readable({ highWaterMark: 16, read() {} });

// 模拟异步推送: 在下一个 I/O 事件循环轮次推送数据
// setImmediate 确保 push() 发生在消费者建立 for await 监听之后
setImmediate(() => {
  asyncSrc.push(Buffer.from('hello'));
  asyncSrc.push(Buffer.from('world'));
  // push(null) 通知迭代器流已结束, 触发 { done: true }
  asyncSrc.push(null);
});

(async () => {
  // for await...of 内部持有 readableState.flowing === false
  // 每次迭代隐式调用 read(), 缓冲区空时挂起 Promise 等待 readable 事件
  for await (const chunk of asyncSrc) {
    // chunk 是从 readableState.buffer 链表中弹出的 Buffer 实例
    // 其底层数据存储在 V8 堆外 (Off-Heap) ArrayBuffer 内存区域
    process.stdout.write(chunk + '\n');
  }
})();
```

### 4.2 ObjectMode 对象模式下的 V8 堆内存开销雪崩机制

在实例化流时传入 `{ objectMode: true }`, 流将从二进制字节处理模式切换为 JavaScript 对象传输模式。此模式下流可以 `push()` 任意 JavaScript 值 (对象, 数组, 数字等)。

**highWaterMark 度量常数的物理扭转**:

| 模式 | highWaterMark 单位 | 默认值 |
|---|---|---|
| 二进制模式 (默认) | 字节数 (Bytes) | 16384 (16 KB) |
| 对象模式 (`objectMode: true`) | 对象个数 (Count) | 16 |

这一切换意味着: 在对象模式下, 默认的 `highWaterMark: 16` 允许缓冲区中积压 16 个 JavaScript 对象, **无论每个对象在 V8 堆上占据多少字节**。

**高并发场景下的内存开销分析**:

若流水线中每个对象是一个包含深层嵌套引用的复杂业务实体 (如数据库查询结果行), 则 16 个对象可能在 V8 堆上占据数 MB 甚至数十 MB 的堆内存。更危险的是, 这些对象全部位于 V8 托管堆 (Managed Heap) 上, 受 GC 管辖:

1. 大量活跃对象引用导致 V8 Old Generation 堆持续膨胀。
2. 触发 Major GC (Mark-Compact) 时, V8 执行 Stop-The-World 全局暂停, 阻塞整个 Node.js 事件循环。
3. 在高吞吐后端流水线中, GC 停顿可直接导致请求处理帧率雪崩。

对比之下, 二进制模式的 `Buffer` 数据存储在 **V8 堆外** (Off-Heap) 的 `ArrayBuffer` 内存区域, 由 Node.js 内部的 `allocUnsafe` 池管理, GC 压力远低于等量的 JavaScript 对象。

```js
const { Readable } = require('stream');

// objectMode 流: highWaterMark 单位变为"对象个数"
// 默认 16 个对象即触发背压, 与对象体积无关
const objStream = new Readable({
  objectMode: true,
  // 显式设为 2, 强制在积压 2 个对象后即触发背压信号
  // 用于控制大型对象在 V8 托管堆上的并发存活数量
  highWaterMark: 2,
  read() {}
});

// 每次 push() 将一个 JS 对象引用写入 readableState.buffer 链表
// 对象本体驻留 V8 托管堆 Old Generation, 受 Mark-Compact GC 管辖
objStream.push({ id: 1, payload: 'data-a' });
objStream.push({ id: 2, payload: 'data-b' });
// 此处 push() 将返回 false: 缓冲区中对象数已达 highWaterMark (2 个)
const backpressured = objStream.push({ id: 3, payload: 'data-c' });
console.log('背压触发:', !backpressured); // true

objStream.push(null);

(async () => {
  for await (const obj of objStream) {
    // 每次迭代消费一个对象引用, readableState.length 计数器递减 1
    // 消费后该对象的 GC 根引用计数归零, 进入 GC 回收候选区
    console.log('消费对象:', obj.id);
  }
})();
```

---

## 5. 基于四大基础流的工业级自组装二进制加工沙盒

以下代码在严格模式下, 零第三方依赖, 综合演示原型链继承、三角驱动内核、背压控制、以及 `for await...of` 异步迭代消费的完整工业级控制链路。

```js
const { Readable, Transform, Writable } = require('stream');
const { promisify } = require('util');
const setImmediateAsync = promisify(setImmediate);

// ─────────────────────────────────────────
// 第一层: 自定义 Readable -- 二进制数据源
// 原型链: BinarySource -> Readable -> Stream -> EventEmitter -> Object
// ─────────────────────────────────────────
class BinarySource extends Readable {
  constructor(totalBytes, chunkSize) {
    super({
      // highWaterMark 单位为字节, 设为 chunkSize 的 4 倍
      // 允许最多 4 个 chunk 在 readableState.buffer 链表中积压
      // 超过后 push() 返回 false, 触发背压, _read() 应停止
      highWaterMark: chunkSize * 4,
    });
    this._totalBytes = totalBytes;   // 总共需要生产的字节数
    this._sent = 0;                  // 已灌入缓冲区的字节数计数器
    this._chunkSize = chunkSize;     // 每次 _read() 推送的字节块大小
  }

  // _read() 是框架钩子, 由 read() 或流动模式调度器在需要数据时激活
  // 禁止在业务层直接调用此方法
  async _read() {
    if (this._sent >= this._totalBytes) {
      // push(null): 向 readableState.buffer 链表尾部写入 EOF 哨兵
      // 框架检测到 null 后, 在缓冲区消耗完毕时触发 'end' 事件
      this.push(null);
      return;
    }

    // 模拟真实 I/O 的异步延迟 (如 fs.read(), socket 读取)
    // setImmediate 将执行推迟到当前 I/O 事件循环轮次结束后
    // 这是防止同步 push() 循环占满主线程调用栈的标准工业实践
    await setImmediateAsync();

    const remaining = this._totalBytes - this._sent;
    const size = Math.min(this._chunkSize, remaining);

    // Buffer.allocUnsafe() 在 V8 堆外 (Off-Heap) ArrayBuffer 池中分配物理内存
    // 相比 Buffer.alloc() 省略了归零操作, 性能更高
    // 此处用随机字节模拟真实二进制数据块
    const chunk = Buffer.allocUnsafe(size);
    for (let i = 0; i < size; i++) {
      chunk[i] = (this._sent + i) % 256;  // 填充可预测的字节序列
    }

    this._sent += size;

    // push(chunk) 将 Buffer 实例追加到 readableState.buffer 链表尾部
    // 返回值: true 表示水位低于 highWaterMark, 可继续推送
    //         false 表示水位达到或超过 highWaterMark, 应停止推送
    const shouldContinue = this.push(chunk);

    // 背压响应: 若 push() 返回 false, 立即退出 _read()
    // 框架将在缓冲区被消费到低水位后自动重新触发 _read()
    if (!shouldContinue) return;
  }
}

// ─────────────────────────────────────────
// 第二层: 自定义 Transform -- 二进制 XOR 加工器
// Transform 同时实现 Readable 与 Writable 两套接口
// 输入极性: Writable 端接收上游 chunk
// 输出极性: Readable 端向下游推送处理后的 chunk
// ─────────────────────────────────────────
class XorTransform extends Transform {
  constructor(key) {
    super({
      // Writable 端 highWaterMark: 控制 Transform 内部写缓冲区积压上限
      // Readable 端 highWaterMark 默认继承同一值
      highWaterMark: 64,
    });
    this._key = key & 0xff; // 确保 key 在单字节范围内 (0-255)
  }

  // _transform() 是 Transform 框架钩子
  // 每当 Writable 端从上游接收到一个完整的 chunk, 此方法被激活
  // 极性转移责任: 必须在完成转化后调用 callback(), 通知框架 Writable 端可继续接收
  _transform(chunk, encoding, callback) {
    // 对 chunk 中每个字节执行 XOR 运算
    // Buffer 操作直接修改 V8 堆外 ArrayBuffer 的物理字节
    // 避免额外分配新 Buffer, 减少 Off-Heap 内存分配次数
    for (let i = 0; i < chunk.length; i++) {
      chunk[i] ^= this._key;
    }

    // this.push(chunk) 将处理结果灌入 Transform 的 Readable 端缓冲区链表
    // 向下游传递转化后的字节流
    this.push(chunk);

    // callback() 必须被调用, 否则 Transform 的 Writable 端将永久阻塞
    // 此处不传 Error, 表示本次转化成功
    callback();
  }

  // _flush() 在上游 push(null) 后、'finish' 事件前被框架调用一次
  // 用于冲刷 Transform 内部可能残留的尾部数据
  _flush(callback) {
    // 本 Transform 无内部状态残留, 直接通知框架冲刷完成
    callback();
  }
}

// ─────────────────────────────────────────
// 第三层: 自定义 Writable -- 字节统计落盘器
// ─────────────────────────────────────────
class ByteCounter extends Writable {
  constructor() {
    super({
      // Writable 侧 highWaterMark: 当内部写缓冲区积压超过此值时
      // write() 返回 false, 向上游 pipe() 发出背压信号
      highWaterMark: 64,
    });
    this._total = 0; // 已写入的总字节数, 驻留 V8 托管堆 Small Integer 快速路径
  }

  // _write() 是 Writable 框架钩子
  // 每当框架从写缓冲区取出一个 chunk 准备落盘时, 此方法被激活
  _write(chunk, encoding, callback) {
    // chunk 是 V8 堆外 ArrayBuffer 区域的 Buffer 视图
    // .length 属性读取的是 C++ 层记录的字节长度, 无 GC 压力
    this._total += chunk.length;
    // callback() 通知框架本次 _write() 已完成, 可以处理队列中的下一个 chunk
    callback();
  }

  get total() { return this._total; }
}

// ─────────────────────────────────────────
// 主流水线: 使用 for await...of 驱动完整数据通路
// ─────────────────────────────────────────
(async () => {
  const TOTAL = 1024; // 总字节数
  const CHUNK = 64;   // 每次 _read() 推送的块大小
  const XOR_KEY = 0xab;

  const source = new BinarySource(TOTAL, CHUNK);
  const xor = new XorTransform(XOR_KEY);
  const sink = new ByteCounter();

  // source.pipe(xor): 将 source 的 Readable 端与 xor 的 Writable 端绑定
  // pipe() 内部自动管理背压: xor 写满时调用 source.pause(), drain 后调用 source.resume()
  source.pipe(xor);

  // for await...of 消费 xor 的 Readable 端输出
  // 迭代器内部将 xor 切换为暂停模式, 接管 xor 输出侧的消费控制权
  for await (const processed of xor) {
    // sink.write() 将 chunk 写入 ByteCounter 的内部写缓冲区
    // 若 write() 返回 false (背压), 需等待 'drain' 事件再继续
    // 此处流量由 for await 迭代步长自然调节, 简化了背压处理
    const canContinue = sink.write(processed);
    if (!canContinue) {
      // 等待 'drain' 事件, 防止 ByteCounter 内部缓冲区溢出
      // promisify 将事件转为 Promise, 保持 async/await 线性代码结构
      await new Promise(resolve => sink.once('drain', resolve));
    }
  }

  // 显式关闭 sink 的 Writable 端, 触发 'finish' 事件
  await new Promise(resolve => sink.end(resolve));

  console.log(`流水线完成, 总处理字节数: ${sink.total} / ${TOTAL}`);
})();
```

---

## 6. 技术附录

### A. stream 模块核心基类速查

| 基类 | 继承链 | 必须实现的钩子 | 核心用途 |
|---|---|---|---|
| `stream.Readable` | `Readable -> Stream -> EventEmitter` | `_read(size)` | 数据生产源, 向下游提供数据 |
| `stream.Writable` | `Writable -> Stream -> EventEmitter` | `_write(chunk, enc, cb)` | 数据消费终点, 接收并处理数据 |
| `stream.Duplex` | `Duplex -> Readable + Writable` | `_read()`, `_write()` | 独立的双向通信通道 (如 TCP Socket) |
| `stream.Transform` | `Transform -> Duplex` | `_transform(chunk, enc, cb)`, `_flush(cb)` | 输入输出极性转移加工器 (如压缩, 加密) |

### B. 核心状态常数与内部属性速查

| 属性/常数 | 所属对象 | 类型 | 物理语义 |
|---|---|---|---|
| `readableState.flowing` | Readable 内部状态 | `null / true / false` | 流的当前运行模式状态位 |
| `readableState.length` | Readable 内部状态 | `number` | 当前缓冲区链表中积压的字节总数 (二进制模式) 或对象总数 (对象模式) |
| `readableState.buffer` | Readable 内部状态 | `BufferList` | 内部数据缓冲区链表, 存储所有已 `push()` 但未被 `read()` 消费的数据块 |
| `writableState.length` | Writable 内部状态 | `number` | 写缓冲区中等待 `_write()` 处理的积压字节数 |
| `writableState.needDrain` | Writable 内部状态 | `boolean` | 标记是否需要触发 `drain` 事件以解除上游背压 |

### C. 规范术语定义表

| 术语 | 定义 | 触发时机 | 核心作用 |
|---|---|---|---|
| `read / push / _read Triangle` | 可读流的三层驱动循环: 公有消费接口 -> 私有 I/O 钩子 -> 缓冲区灌注接口 | 每次消费者调用 `read()` 且缓冲区不足时触发一次完整循环 | 将异步 I/O 与同步缓冲区消费解耦 |
| `readableState.flowing` | 可读流运行模式的三值状态位 | 由 `on('data')`, `resume()`, `pipe()`, `pause()` 等操作触发状态跃迁 | 控制数据是自动推送还是手动拉取 |
| `highWaterMark Defenses` | 缓冲区软性水位阀门, 控制是否继续向底层索取数据 | `push()` 在检测到 `readableState.length >= highWaterMark` 时返回 `false` | 在数据源头实施背压, 防止内存无限积压 |
| `ObjectMode Split` | 对象模式下 `highWaterMark` 单位从字节数扭转为对象个数 | 实例化时传入 `{ objectMode: true }` | 允许流传输任意 JS 对象, 但将 GC 压力引入关键路径 |
| `Async Iterable Pipeline` | 通过 `Symbol.asyncIterator` 将可读流暴露为异步迭代目标 | `for await...of stream` 语法触发 | 用线性同步代码结构消费异步二进制流, 消除手动事件管理 |

### D. 底层钩子函数参数速查

| 钩子 | 所属基类 | 参数签名 | 调用方 | 完成通知方式 |
|---|---|---|---|---|
| `_read(size)` | `Readable` | `size: number` (建议读取字节数, 非强制) | 框架在需要数据时自动调用 | 调用 `this.push(chunk)` 或 `this.push(null)` |
| `_write(chunk, encoding, callback)` | `Writable` | `chunk: Buffer`, `encoding: string`, `callback: Function` | 框架从写缓冲区取出 chunk 时调用 | 调用 `callback()` 或 `callback(err)` |
| `_writev(chunks, callback)` | `Writable` | `chunks: Array<{chunk, encoding}>`, `callback: Function` | 框架在批量写入优化时调用 (可选实现) | 调用 `callback()` 或 `callback(err)` |
| `_transform(chunk, encoding, callback)` | `Transform` | `chunk: Buffer`, `encoding: string`, `callback: Function` | 框架从 Writable 端缓冲区取出 chunk 时调用 | 调用 `callback()`, 可选先调用 `this.push()` |
| `_flush(callback)` | `Transform` | `callback: Function` | 上游 `push(null)` 后, 框架在发出 `finish` 前调用一次 | 调用 `callback()`, 可选先调用 `this.push()` 冲刷尾部数据 |

### E. highWaterMark 参数配置参考

| 场景 | 建议 highWaterMark | 理由 |
|---|---|---|
| 文件系统读取 (Readable) | `64 * 1024` (64 KB) | 匹配操作系统页缓存粒度, 减少系统调用次数 |
| 网络流 (TCP Socket) | `16 * 1024` (16 KB, 默认) | 平衡延迟与吞吐, 避免单帧过大 |
| 对象模式流水线 (低吞吐) | `16` (默认, 16 个对象) | 适用于小批量业务对象传输 |
| 对象模式流水线 (高吞吐大对象) | `1` 或 `2` | 严格限制 V8 托管堆上并发存活的大型对象数量, 降低 GC 停顿频率 |
| Transform 加工器 | 与上下游对齐或略小 | 避免 Transform 内部成为瓶颈缓冲点 |
