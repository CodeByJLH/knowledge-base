# 第八章: 异步编程 — 当程序学会"等待"

> **本章目标**: 彻底理解 JavaScript 非阻塞模型的底层逻辑, 掌握从 Callback → Promise → Async/Await 的完整进化路径, 并能运用 ES2024/2025 现代工具处理真实的并发场景。

---

## 目录

1. [异步启蒙: 当程序学会"等待"](#1-异步启蒙: 当程序学会"等待")
2. [从回调地狱到 Promise 的进化](#2-从回调地狱到 Promise 的进化)
3. [Promise: 给未来的一个承诺](#3-Promise: 给未来的一个承诺)
4. [宏任务 (Macrotasks) 与微任务 (Microtasks)](#4-宏任务 (Macrotasks) 与微任务 (Microtasks))
5. [Async 与 Await: 像写同步代码一样写异步](#5-Async 与 Await: 像写同步代码一样写异步)
6. [现代异步新工具 (ES2024/2025)](#6-现代异步新工具 (ES2024/2025))
7. [异步控制流优化](#7-异步控制流优化)
8. [现代 API 补完: Promise.withResolvers()深度应用](#8-现代 API 补完: `Promise.withResolvers()` 深度应用)
9. [附录: 异步术语手册](#9-附录: 异步术语手册)

---

## 1. 异步启蒙: 当程序学会"等待"

### 1.1 同步的代价 — 浏览器为何会"卡死"

在理解异步之前, 先来看一个现实类比: 

| 场景 | 同步模式 | 异步模式 |
|------|----------|----------|
| 餐厅点餐 | 你站在窗口等待厨师做完才离开 | 你拿到取餐号码, 坐下做别的事, 号码响了再去取 |
| 下载文件 | 程序冻结, 等文件下载完才能继续 | 发起下载后继续执行其他代码, 下载完成时收到通知 |
| 数据库查询 | 每条查询都让整个服务器等待 | 查询挂起到后台, 主线程继续处理其他请求 |

**同步阻塞演示** — 观察下面的代码如何让浏览器"冻结": 

```javascript
// ============================================================
// 示例 8-1: 同步阻塞 — 耗时循环让浏览器卡死
// ============================================================

console.log("1. 程序开始执行");          // 第 1 步: 立即打印

// 模拟一个需要大量计算的耗时操作 (约 3 秒)
// 注意: 这段循环执行期间, 浏览器的 UI 线程被完全占用
// 用户无法点击按钮、无法滚动页面、页面彻底失去响应
const startTime = Date.now();            // 记录开始时间戳 (毫秒)
while (Date.now() - startTime < 3000) { // 持续循环直到 3 秒后
  // 这里什么都不做, 只是空转 CPU 消耗时间
  // JavaScript 是单线程的, 此刻整个事件循环被完全阻塞
}

console.log("2. 耗时操作完成");          // 第 2 步: 3 秒后才打印
console.log("3. 程序继续执行");          // 第 3 步: 紧接着打印

// 输出顺序 (按时间轴):
// [0ms]    → "1. 程序开始执行"
// [3000ms] → "2. 耗时操作完成"
// [3000ms] → "3. 程序继续执行"
```

> Note: *上面的 `while` 循环是"忙等待 (Busy Waiting)", 是实际开发中的大忌。它与 `setTimeout` 的本质区别是: `setTimeout` 会把回调"挂起"并释放线程, 而 `while` 会死死占住线程。*

---

### 1.2 基础定时器: `setTimeout` 与 `setInterval`

#### `setTimeout` — 延迟执行一次

```javascript
// ============================================================
// 示例 8-2: setTimeout 基础语法
// ============================================================

// 语法: setTimeout(回调函数, 延迟毫秒数, ...传给回调的参数)
// 返回值: 一个数字类型的"定时器 ID", 可用于取消

// --- 用法一: 匿名箭头函数 ---
const timerId = setTimeout(() => {
  // 这里的代码不会立即执行
  // 它被放入"宏任务队列 (Macrotask Queue)", 等待至少 1000ms 后再执行
  console.log("1 秒后, 我才出现");
}, 1000); // 延迟 1000 毫秒 = 1 秒

// --- 用法二: 具名函数 + 传参 ---
function greet(name, greeting) {
  console.log(`${greeting}, ${name}!`); // 使用传入的参数
}

setTimeout(greet, 2000, "Alice", "你好"); // 2 秒后调用 greet("Alice", "你好")

// --- 取消定时器 ---
const cancelableTimer = setTimeout(() => {
  console.log("这段话永远不会打印");
}, 5000);

clearTimeout(cancelableTimer); // 在 5 秒前取消, 回调永远不会执行

console.log("我在 setTimeout 之后, 但我先执行"); // 同步代码, 立即执行

// 输出顺序:
// [立即] → "我在 setTimeout 之后, 但我先执行"
// [1000ms] → "1 秒后, 我才出现"
// [2000ms] → "你好, Alice!"
// (cancelableTimer 的回调永远不会打印)
```

#### `setInterval` — 周期性重复执行

```javascript
// ============================================================
// 示例 8-3: setInterval 基础语法与停止逻辑
// ============================================================

let count = 0; // 计数器, 记录已执行次数

// setInterval 每隔指定时间重复执行回调
// 返回值同样是一个数字 ID
const intervalId = setInterval(() => {
  count++;                             // 每次执行, 计数加一
  console.log(`第 ${count} 次执行`);  // 打印当前次数

  // 当执行到第 3 次时, 主动停止定时器
  if (count >= 3) {
    clearInterval(intervalId); // 清除定时器, 阻止后续执行
    console.log("定时器已停止");
  }
}, 1000); // 每 1000ms 执行一次

// 输出顺序:
// [1000ms] → "第 1 次执行"
// [2000ms] → "第 2 次执行"
// [3000ms] → "第 3 次执行"
// [3000ms] → "定时器已停止"
```

#### ⚡ 经典困惑: 延迟设为 `0` 为何不"立即"执行？

```javascript
// ============================================================
// 示例 8-4: setTimeout(fn, 0) 的执行队列原理
// ============================================================

console.log("A: 同步代码 — 第 1 行");  // 第 1 步: 直接进入调用栈执行

// 即使延迟设为 0, 回调函数也不会立即执行!
// 原因: setTimeout 会将回调放入"宏任务队列", 必须等当前
// 调用栈 (Call Stack) 完全清空后, 事件循环才会取出并执行它。
setTimeout(() => {
  console.log("C: setTimeout(0) — 虽然延迟为 0, 但我最后执行");
}, 0);

console.log("B: 同步代码 — 第 3 行");  // 第 2 步: 继续同步执行

// 输出顺序:
// "A: 同步代码 — 第 1 行"  ← 调用栈执行
// "B: 同步代码 — 第 3 行"  ← 调用栈执行
// "C: setTimeout(0) ..."   ← 调用栈清空后, 从宏任务队列取出执行
//
// 核心规律: "宏任务队列" 中的回调, 永远在当前同步代码全部执行完后才开始。
```

---

## 2. 从回调地狱到 Promise 的进化

### 2.1 回调函数 (Callback) — 异步的最初形态

```javascript
// ============================================================
// 示例 8-5: 回调函数处理异步操作
// ============================================================

// 用 setTimeout 模拟一个"需要等待的异步操作"(如网络请求)
function fetchUser(userId, callback) {
  console.log(`正在查询用户 ${userId} 的数据...`); // 立即打印, 表示已发起请求
  setTimeout(() => {
    // 1500ms 后, 模拟数据返回
    const user = { id: userId, name: "Alice", age: 28 };
    callback(null, user); // Node.js 约定: 第一个参数是错误, 第二个是数据
  }, 1500);
}

// 调用函数, 并传入一个"当数据回来时该做什么"的回调
fetchUser(42, (err, user) => {
  if (err) {
    console.error("查询失败:", err); // 处理错误情况
    return;
  }
  // 数据成功返回后, 在这里处理
  console.log("查询成功:", user.name); // 输出: "查询成功: Alice"
});

console.log("发起请求后, 程序继续向下执行 — 不阻塞!"); // 这行先于回调执行

// 输出顺序:
// [立即] → "正在查询用户 42 的数据..."
// [立即] → "发起请求后, 程序继续向下执行 — 不阻塞!"
// [1500ms] → "查询成功: Alice"
```

#### 回调地狱 (Callback Hell) — 嵌套带来的维护灾难

```javascript
// ============================================================
// 示例 8-6: 回调地狱 — 三层嵌套演示
// ============================================================

// 场景: 先获取用户信息 → 再获取该用户的订单 → 再获取订单详情
// 每一步都依赖上一步的结果, 导致代码不断向右缩进

function getUser(id, cb) {
  setTimeout(() => cb(null, { id, name: "Bob" }), 500);
}

function getOrders(userId, cb) {
  setTimeout(() => cb(null, [{ orderId: 101 }, { orderId: 102 }]), 500);
}

function getOrderDetail(orderId, cb) {
  setTimeout(() => cb(null, { orderId, item: "键盘", price: 299 }), 500);
}

// ❌ 回调地狱: 代码呈"金字塔"形状向右倾斜, 极难阅读和维护
getUser(1, (err1, user) => {
  if (err1) return console.error(err1);
  console.log("获取用户:", user.name);            // 第 1 层

  getOrders(user.id, (err2, orders) => {
    if (err2) return console.error(err2);
    console.log("获取订单:", orders.length, "条"); // 第 2 层

    getOrderDetail(orders[0].orderId, (err3, detail) => {
      if (err3) return console.error(err3);
      console.log("订单详情:", detail.item);       // 第 3 层 — 已经很难看了
      // 如果还有第 4 层、第 5 层...代码将彻底失控
    });
  });
});

// 回调地狱的三大痛点:
// 1. 可读性: 代码逻辑被割裂到各个嵌套层中, 无法线性阅读
// 2. 错误处理: 每一层都要手动检查 err, 极易遗漏
// 3. 复用性: 嵌套代码几乎无法被提取为可复用的独立函数
```

---

## 3. Promise: 给未来的一个承诺

### 3.1 状态机原理

Promise 是一个代表"未来值"的对象, 它有且仅有三种状态: 

```
                    resolve(value)
  ┌──────────┐  ─────────────────────►  ┌─────────────┐
  │ pending  │                          │  fulfilled  │
  │ (进行中) │  ◄─────────────────────  └─────────────┘
  └──────────┘      reject(reason)
        │      ─────────────────────►  ┌─────────────┐
        │                              │  rejected   │
        └──────────────────────────►   └─────────────┘
```

- **pending (进行中)**: 初始状态, 结果尚未确定。
- **fulfilled (已兑现)**: 操作成功完成, 携带一个结果值。
- **rejected (已拒绝)**: 操作失败, 携带一个失败原因。

> Note: *状态一旦从 `pending` 转变为 `fulfilled` 或 `rejected`, 就**永远无法再改变**。这种特性称为"不可逆性 (Immutability)"。*

### 3.2 创建 Promise

```javascript
// ============================================================
// 示例 8-7: new Promise() 基础语法
// ============================================================

// Promise 构造函数接收一个"执行器函数 (Executor)"
// 执行器函数在 new Promise() 时立即、同步地执行
const myPromise = new Promise((resolve, reject) => {
  // resolve 和 reject 是两个函数, 由 JavaScript 引擎提供
  // 调用 resolve(value) → Promise 状态变为 fulfilled
  // 调用 reject(reason) → Promise 状态变为 rejected

  console.log("执行器函数立即执行 (同步)"); // 这行同步打印

  const success = true; // 模拟操作结果

  if (success) {
    resolve("操作成功的结果数据"); // Promise 进入 fulfilled 状态
  } else {
    reject(new Error("操作失败的原因")); // Promise 进入 rejected 状态
  }
});

console.log("new Promise() 之后的同步代码"); // 同步, 在执行器之后立即执行

// 输出顺序:
// "执行器函数立即执行 (同步)"
// "new Promise() 之后的同步代码"
```

#### 不可逆性演示 — 只有第一次调用有效

```javascript
// ============================================================
// 示例 8-8: Promise 状态的不可逆性
// ============================================================

const irreversible = new Promise((resolve, reject) => {
  resolve("第一次 resolve — 这个有效");   // ✅ Promise 状态变为 fulfilled

  resolve("第二次 resolve — 这个无效");   // ❌ 状态已定型, 此调用被静默忽略
  reject(new Error("reject — 也无效"));   // ❌ 同样被忽略
});

irreversible.then((value) => {
  console.log("收到值:", value); // 输出: "收到值: 第一次 resolve — 这个有效"
  // 永远不会收到第二次 resolve 或 reject 的值
});
```

---

### 3.3 链式流: `.then()`, `.catch()`, `.finally()`

```javascript
// ============================================================
// 示例 8-9: Promise 链式调用完整演示
// ============================================================

// 创建一个模拟异步操作的工具函数
function delay(ms, value) {
  // 返回一个 Promise, 在 ms 毫秒后 resolve 指定的 value
  return new Promise((resolve) => setTimeout(() => resolve(value), ms));
}

// --- .then() 链式调用 ---
// 每个 .then() 接收上一个 Promise 的 resolve 值
// 每个 .then() 的返回值会被包装为新的 Promise, 供下一个 .then() 接收
delay(500, 10)                         // 第 1 步: 500ms 后得到数字 10
  .then((num) => {
    console.log("第 1 个 then:", num);  // 输出: 10
    return num * 2;                    // 返回 20, 传给下一个 then
  })
  .then((num) => {
    console.log("第 2 个 then:", num);  // 输出: 20
    return delay(300, num + 5);        // 返回一个新 Promise (300ms 后 resolve 25)
  })
  .then((num) => {
    console.log("第 3 个 then:", num);  // 输出: 25 (等待了 300ms 才执行)
  });
```

#### 错误穿透 — `.catch()` 捕获链中任意一环的错误

```javascript
// ============================================================
// 示例 8-10: Promise 错误穿透机制
// ============================================================

// 错误穿透: 链中任何一个 .then() 内抛出错误或返回 rejected Promise,
// 错误都会"跳过"后续所有 .then(), 直接被最近的 .catch() 捕获

Promise.resolve(1)
  .then((val) => {
    console.log("Step 1:", val);    // 输出: 1
    return val + 1;                 // 传递 2 给下一步
  })
  .then((val) => {
    console.log("Step 2:", val);    // 输出: 2
    // 模拟一个运行时错误: 抛出异常
    throw new Error("Step 2 发生了错误!"); // ← 错误从这里产生
  })
  .then((val) => {
    // ⚠️ 这个 .then() 会被完全跳过!
    // 因为上一步抛出了错误, 链的状态已变为 rejected
    console.log("Step 3:", val);    // 永远不会执行
  })
  .catch((err) => {
    // ✅ 错误"穿透"了 Step 3 的 .then(), 直接来到这里
    console.error("捕获到错误:", err.message); // 输出: "捕获到错误: Step 2 发生了错误!"
  })
  .then(() => {
    // .catch() 之后可以继续链式调用
    // 如果 .catch() 没有重新抛出错误, 链会恢复为 fulfilled 状态
    console.log("错误已处理, 链继续执行"); // 正常执行
  });
```

#### `.finally()` — 无论成功失败都执行的清理工作

```javascript
// ============================================================
// 示例 8-11: .finally() 执行清理逻辑
// ============================================================

function fetchData(shouldFail) {
  return new Promise((resolve, reject) => {
    setTimeout(() => {
      if (shouldFail) {
        reject(new Error("网络请求失败"));
      } else {
        resolve({ data: "成功的响应数据" });
      }
    }, 1000);
  });
}

// 模拟"显示加载中 → 请求 → 隐藏加载中"的完整流程
console.log("显示 Loading 动画");  // 请求前显示加载状态

fetchData(false)                   // 传入 false = 模拟成功
  .then((result) => {
    console.log("请求成功:", result.data); // 成功时打印数据
  })
  .catch((err) => {
    console.error("请求失败:", err.message); // 失败时打印错误
  })
  .finally(() => {
    // .finally() 无论成功还是失败都会执行
    // 它不接收任何参数 (无法知道是成功还是失败)
    // 专门用于"无论结果如何都要做的事", 如关闭加载动画、释放资源
    console.log("隐藏 Loading 动画"); // 总是执行
  });
```

---

### 3.4 静态方法矩阵

#### `Promise.all()` — 全部成功才成功

```javascript
// ============================================================
// 示例 8-12: Promise.all() — "全都要"
// ============================================================

const p1 = delay(300, "用户信息");  // 300ms 后 fulfilled
const p2 = delay(500, "订单列表");  // 500ms 后 fulfilled
const p3 = delay(200, "商品库存");  // 200ms 后 fulfilled

// Promise.all() 并发执行所有 Promise
// 等待: 最慢的那个完成 (这里是 p2, 500ms)
// 成功: 返回所有结果组成的数组, 顺序与传入顺序一致 (非完成顺序)
// 失败: 任何一个 rejected, 立即 reject (其他的会继续执行但结果被忽略)
Promise.all([p1, p2, p3]).then((results) => {
  console.log("全部完成:", results);
  // 输出: ["用户信息", "订单列表", "商品库存"]
  // 注意: 结果顺序是 [p1结果, p2结果, p3结果], 而非 [p3, p1, p2]
});

// 演示失败情况:
Promise.all([
  Promise.resolve("成功 A"),
  Promise.reject(new Error("B 失败了")), // ← 这个失败
  Promise.resolve("成功 C"),
]).catch((err) => {
  console.error("Promise.all 失败:", err.message); // 输出: "B 失败了"
  // 注意: "成功 A" 和 "成功 C" 的结果永远拿不到了
});
```

#### `Promise.allSettled()` — 等待全部落定, 不管成败

```javascript
// ============================================================
// 示例 8-13: Promise.allSettled() — 不抛弃任何结果
// ============================================================

Promise.allSettled([
  Promise.resolve("数据 A"),             // fulfilled
  Promise.reject(new Error("B 挂了")),   // rejected
  delay(100, "数据 C"),                  // fulfilled (100ms 后)
]).then((results) => {
  // results 是一个数组, 每个元素都是一个"结果对象"
  // fulfilled 的格式: { status: "fulfilled", value: ... }
  // rejected 的格式:  { status: "rejected", reason: ... }
  results.forEach((result, index) => {
    if (result.status === "fulfilled") {
      console.log(`Promise ${index} 成功:`, result.value);
    } else {
      console.log(`Promise ${index} 失败:`, result.reason.message);
    }
  });
  // 输出:
  // "Promise 0 成功: 数据 A"
  // "Promise 1 失败: B 挂了"
  // "Promise 2 成功: 数据 C"
});
```

#### `Promise.race()` — 第一个完成的说了算

```javascript
// ============================================================
// 示例 8-14: Promise.race() — "谁快听谁的"
// ============================================================

// 经典应用场景: 为请求设置超时限制
function withTimeout(promise, ms) {
  // 创建一个超时 Promise, 在指定时间后 reject
  const timeout = new Promise((_, reject) => {
    setTimeout(() => reject(new Error(`请求超时 (${ms}ms)`)), ms);
  });

  // race: 原始请求和超时 Promise 谁先完成, 就用谁的结果
  return Promise.race([promise, timeout]);
}

// 模拟一个需要 2 秒的慢请求
const slowRequest = delay(2000, "慢请求的数据");

// 设置 1 秒超时 — 超时先于请求完成, 所以会 reject
withTimeout(slowRequest, 1000)
  .then((data) => console.log("请求成功:", data))
  .catch((err) => console.error("错误:", err.message)); // 输出: "请求超时 (1000ms)"
```

#### `Promise.any()` — 第一个成功的说了算 (忽略失败)

```javascript
// ============================================================
// 示例 8-15: Promise.any() — 只需一个成功即可
// ============================================================

// 应用场景: 同时请求多个 CDN, 谁最快返回就用谁
Promise.any([
  Promise.reject(new Error("CDN 1 挂了")),  // 失败, 被忽略
  delay(800, "CDN 2 的数据"),               // 成功, 等待 800ms
  delay(300, "CDN 3 的数据"),               // 成功, 300ms — 最快
]).then((result) => {
  console.log("最快的成功:", result); // 输出: "CDN 3 的数据"
});

// 所有都失败时, 抛出 AggregateError
Promise.any([
  Promise.reject(new Error("全都失败了 1")),
  Promise.reject(new Error("全都失败了 2")),
]).catch((err) => {
  console.log(err instanceof AggregateError); // true
  console.log(err.errors);                    // [Error, Error] 包含所有失败原因
});
```

---

## 4. 宏任务 (Macrotasks) 与微任务 (Microtasks)

### 4.1 事件循环的底层原理

JavaScript 的执行模型基于一个称为**事件循环 (Event Loop)** 的机制: 

```
  ┌──────────────────────────────────────┐
  │           调用栈 (Call Stack)         │  ← 同步代码在这里执行
  └──────────────────────────────────────┘
              ↑ 清空后依次取任务
  ┌──────────────────────────────────────┐
  │       微任务队列 (Microtask Queue)    │  ← 优先级高: Promise.then / queueMicrotask
  │  [task1] [task2] [task3] ...         │
  └──────────────────────────────────────┘
              ↑ 微任务队列清空后才取
  ┌──────────────────────────────────────┐
  │       宏任务队列 (Macrotask Queue)    │  ← 优先级低: setTimeout / setInterval
  │  [task1] [task2] [task3] ...         │
  └──────────────────────────────────────┘
```

**执行规则**:

1. 执行调用栈中所有同步代码。
2. 调用栈清空后, **清空整个微任务队列** (期间新加入的微任务也要清空)。
3. 微任务队列空了, 才从宏任务队列取出**一个**任务执行。
4. 执行完该宏任务后, 再次清空微任务队列。
5. 循环往复。

| 类型 | 来源 | 执行时机 |
|------|------|----------|
| **微任务 (Microtask)** | `Promise.then/catch/finally`, `queueMicrotask`, `MutationObserver` | 当前调用栈清空后, **立即**执行 |
| **宏任务 (Macrotask)** | `setTimeout`, `setInterval`, `MessageChannel`, I/O 回调 | 微任务队列清空后, 每次取**一个** |

### 4.2 执行顺序演练

```javascript
// ============================================================
// 示例 8-16: 宏任务 vs 微任务 执行顺序完整演示
// ============================================================

console.log("【同步 1】script 开始");  // ① 调用栈执行

// 注册一个宏任务 (进入宏任务队列, 等待至少 0ms)
setTimeout(() => {
  console.log("【宏任务】setTimeout 回调"); // ⑥ 最后执行
}, 0);

// 注册一个微任务 (Promise.then 进入微任务队列)
Promise.resolve("承诺的值")
  .then((val) => {
    console.log("【微任务 1】Promise.then:", val); // ④ 调用栈清空后立即执行
    return "链式传递";
  })
  .then((val) => {
    console.log("【微任务 2】链式 then:", val);   // ⑤ 上一个微任务完成后继续
  });

// 注册另一个宏任务
setTimeout(() => {
  console.log("【宏任务 2】第二个 setTimeout");  // ⑦ 最后执行
  Promise.resolve().then(() => {
    // 宏任务执行时, 如果产生了微任务, 该微任务会在下一个宏任务前被清空
    console.log("【宏任务内的微任务】"); // ⑧ 在【宏任务 2】之后, 但在【宏任务 3】之前
  });
}, 0);

console.log("【同步 2】script 结束");  // ② 调用栈继续执行

// ===================== 完整输出预测 =====================
// ① "【同步 1】script 开始"
// ② "【同步 2】script 结束"
//    --- 调用栈清空 → 开始清空微任务队列 ---
// ③ "【微任务 1】Promise.then: 承诺的值"
// ④ "【微任务 2】链式 then: 链式传递"
//    --- 微任务队列清空 → 取第一个宏任务 ---
// ⑤ "【宏任务】setTimeout 回调"
//    --- 执行完宏任务, 再次清空微任务队列 (此时为空) ---
// ⑥ "【宏任务 2】第二个 setTimeout"
//    --- 宏任务内产生了微任务, 清空微任务队列 ---
// ⑦ "【宏任务内的微任务】"
// =====================================================
```

---

## 5. Async 与 Await: 像写同步代码一样写异步

### 5.1 语法糖本质

```javascript
// ============================================================
// 示例 8-17: async 函数的本质 — 返回 Promise
// ============================================================

// async 函数无论 return 什么, 都会被包装为 Promise
async function getNumber() {
  return 42; // 等同于 return Promise.resolve(42)
}

// 调用 async 函数得到的是一个 Promise
const result = getNumber();
console.log(result instanceof Promise); // true

// 用 .then() 获取值
result.then((val) => console.log("async 函数的返回值:", val)); // 42

// ============================================================
// await 的本质: 在 async 函数内"暂停执行", 等待 Promise 解决
// ============================================================
async function demonstrate() {
  console.log("1. await 之前 (同步执行)");

  // await 暂停 demonstrate 函数的执行, 但不阻塞主线程!
  // 底层: await 相当于把 await 之后的代码放入 .then() 回调
  const value = await Promise.resolve("等待的结果"); // 暂停, 等 Promise resolve

  // 这行代码等价于放在 .then(value => { ... }) 里
  console.log("3. await 之后:", value); // Promise resolve 后继续

  return "函数执行完毕";
}

console.log("0. 调用 demonstrate() 之前");
demonstrate().then((v) => console.log("4.", v));
console.log("2. 调用 demonstrate() 之后 (demonstrate 内部在等待)");

// 输出顺序:
// "0. 调用 demonstrate() 之前"
// "1. await 之前 (同步执行)"
// "2. 调用 demonstrate() 之后 (demonstrate 内部在等待)"
// "3. await 之后: 等待的结果"
// "4. 函数执行完毕"
```

### 5.2 基础用法: 等待异步操作

```javascript
// ============================================================
// 示例 8-18: async/await 改写回调地狱
// ============================================================

// 复用之前的模拟函数, 将其改为返回 Promise 的版本
function getUserAsync(id) {
  return new Promise((resolve) => {
    setTimeout(() => resolve({ id, name: "Bob" }), 500);
  });
}

function getOrdersAsync(userId) {
  return new Promise((resolve) => {
    setTimeout(() => resolve([{ orderId: 101 }, { orderId: 102 }]), 500);
  });
}

function getOrderDetailAsync(orderId) {
  return new Promise((resolve) => {
    setTimeout(() => resolve({ orderId, item: "键盘", price: 299 }), 500);
  });
}

// ✅ async/await 版本: 代码如同同步, 线性从上到下阅读
async function fetchUserOrder() {
  // await 1: 等待用户信息
  const user = await getUserAsync(1);
  console.log("获取用户:", user.name);            // "Bob"

  // await 2: 等待订单列表 (依赖 user.id, 必须串行)
  const orders = await getOrdersAsync(user.id);
  console.log("获取订单:", orders.length, "条");  // "2 条"

  // await 3: 等待第一个订单详情
  const detail = await getOrderDetailAsync(orders[0].orderId);
  console.log("订单详情:", detail.item);          // "键盘"

  return detail; // 返回值被包装为 Promise
}

fetchUserOrder();
// 总耗时约 1500ms (3 次串行操作, 每次 500ms)
```

### 5.3 错误处理: `try...catch`

```javascript
// ============================================================
// 示例 8-19: try...catch 处理 async 错误
// ============================================================

function riskyOperation(shouldFail) {
  return new Promise((resolve, reject) => {
    setTimeout(() => {
      if (shouldFail) {
        reject(new Error("操作失败: 服务器无响应"));
      } else {
        resolve("操作成功的数据");
      }
    }, 500);
  });
}

// ✅ async/await + try...catch 的标准错误处理模式
async function handleWithTryCatch() {
  try {
    // try 块: 包含可能失败的异步操作
    const result = await riskyOperation(true); // 传入 true = 模拟失败
    console.log("成功:", result); // 失败时这行不会执行

  } catch (err) {
    // catch 块: 捕获 rejected Promise 抛出的错误
    // 等价于 .catch(err => ...) 但语法更直观
    console.error("捕获到错误:", err.message); // "操作失败: 服务器无响应"

  } finally {
    // finally 块: 无论成功还是失败都执行 (可选)
    console.log("清理工作, 无论如何都执行");
  }
}

handleWithTryCatch();

// 对比: Promise 链式写法 (功能相同, 但不如 try...catch 直观)
riskyOperation(true)
  .then((result) => console.log("成功:", result))
  .catch((err) => console.error("捕获:", err.message))
  .finally(() => console.log("清理工作"));
```

### 5.4 串行 vs 并行 — 性能的关键差异

```javascript
// ============================================================
// 示例 8-20: 串行 await vs Promise.all 并行执行的时间对比
// ============================================================

function fetchAPI(name, ms) {
  // 模拟网络请求, name 是接口名称, ms 是响应时间
  return new Promise((resolve) => {
    setTimeout(() => resolve(`${name} 的数据`), ms);
  });
}

// ❌ 低效版本: 串行 await — 总时间 = 所有请求时间之和
async function serial() {
  const start = Date.now();

  const a = await fetchAPI("接口A", 1000); // 等待 1000ms
  const b = await fetchAPI("接口B", 1000); // 等待 1000ms (A 完成后才开始)
  const c = await fetchAPI("接口C", 1000); // 等待 1000ms (B 完成后才开始)

  const duration = Date.now() - start;
  console.log(`串行总耗时: ${duration}ms`); // 约 3000ms
  console.log([a, b, c]);
}

// ✅ 高效版本: Promise.all 并行 — 总时间 = 最慢请求的时间
async function parallel() {
  const start = Date.now();

  // 同时发起三个请求 (不加 await, 让它们并发执行)
  const promiseA = fetchAPI("接口A", 1000);
  const promiseB = fetchAPI("接口B", 1000);
  const promiseC = fetchAPI("接口C", 1000);

  // 等待所有请求同时完成
  const [a, b, c] = await Promise.all([promiseA, promiseB, promiseC]);

  const duration = Date.now() - start;
  console.log(`并行总耗时: ${duration}ms`); // 约 1000ms (快了 3 倍!)
  console.log([a, b, c]);
}

serial();   // 约 3000ms
parallel(); // 约 1000ms

// ⚠️ 重要原则:
// 当多个异步操作彼此独立 (不需要前者的结果) → 一定要并行!
// 当后一步依赖前一步的结果 → 才需要串行。
```

### 5.5 `Promise.allSettled()` 容错并发

```javascript
// ============================================================
// 示例 8-21: 即使部分失败也要获取所有结果
// ============================================================

async function robustFetch() {
  const apis = [
    fetchAPI("主接口", 500),
    Promise.reject(new Error("备用接口挂了")), // 模拟失败
    fetchAPI("统计接口", 300),
  ];

  // allSettled 不会因为某个失败而短路, 等待全部落定
  const results = await Promise.allSettled(apis);

  // 过滤出成功的结果
  const successes = results
    .filter((r) => r.status === "fulfilled")
    .map((r) => r.value);

  // 过滤出失败的原因
  const failures = results
    .filter((r) => r.status === "rejected")
    .map((r) => r.reason.message);

  console.log("成功的数据:", successes); // ["主接口 的数据", "统计接口 的数据"]
  console.log("失败的接口:", failures);  // ["备用接口挂了"]
}

robustFetch();
```

---

## 6. 现代异步新工具 (ES2024/2025)

### 6.1 `fetch` — 内置网络请求 API

```javascript
// ============================================================
// 示例 8-22: fetch + async/await 获取网络数据
// ============================================================

async function loadPosts() {
  try {
    // fetch() 返回一个 Promise, resolve 为 Response 对象
    // 第一个 await: 等待服务器响应头返回
    const response = await fetch("https://jsonplaceholder.typicode.com/posts/1");

    // 检查 HTTP 状态码 (fetch 不会因 4xx/5xx 自动 reject)
    // 必须手动检查 response.ok (状态码 200-299 时为 true)
    if (!response.ok) {
      throw new Error(`HTTP 错误: 状态码 ${response.status}`);
    }

    // 第二个 await: 等待响应体被完整读取并解析为 JSON
    // response.json() 返回另一个 Promise
    const post = await response.json();

    console.log("标题:", post.title);
    console.log("内容:", post.body);

    return post;

  } catch (err) {
    // 捕获网络错误 (断网) 或上面手动抛出的 HTTP 错误
    console.error("请求失败:", err.message);
  }
}

loadPosts();

// Security Note: *生产环境中, 对所有 fetch 响应的数据做类型校验和消毒处理,*
// *防止 XSS 攻击。同时为 fetch 添加超时逻辑 (见 8.7 节 AbortController)。*
```

### 6.2 Top-Level Await — 模块顶层直接使用 `await`

```javascript
// ============================================================
// 示例 8-23: Top-Level Await (ES2022+, 仅在 ES Module 中有效)
// ============================================================

// 此文件必须以 <script type="module"> 方式加载, 或文件扩展名为 .mjs
// 在模块顶层, 可以直接使用 await, 无需包裹在 async 函数中

// 传统写法 (模块顶层不能用 await, 必须包装):
// (async () => { const data = await fetch(...); })();

// ✅ 现代写法 (Top-Level Await):
// const response = await fetch("https://api.example.com/config");
// const config = await response.json();
// console.log("配置已加载:", config);
// export { config }; // 其他模块 import 时会等待此模块初始化完成

// Note: *Top-Level Await 会让导入此模块的其他模块也"等待"它初始化完成,*
// *滥用可能导致模块加载链变慢。只在真正需要在模块加载时就完成异步初始化时使用。*

// 演示 (可在支持的环境中运行):
async function demonstrateTopLevelConcept() {
  // 模拟 Top-Level Await 的概念: 模块加载时就初始化数据
  const config = await Promise.resolve({ theme: "dark", lang: "zh-CN" });
  console.log("模块初始化配置:", config);
  return config;
}

demonstrateTopLevelConcept();
```

### 6.3 异步迭代: `for await...of`

```javascript
// ============================================================
// 示例 8-24: for await...of 处理异步数据流
// ============================================================

// 场景: 处理一组需要逐个异步获取的数据 (如分页加载, 数据流)

// 创建一个异步生成器函数 (async generator)
async function* generatePages(totalPages) {
  for (let page = 1; page <= totalPages; page++) {
    // 模拟每页数据需要 300ms 加载
    await delay(300, null); // 等待 300ms
    // yield 产出数据, 暂停生成器, 等待消费方调用 .next()
    yield { page, items: [`第${page}页数据A`, `第${page}页数据B`] };
  }
}

async function processPages() {
  // for await...of 逐个"消费"异步生成器产出的值
  // 每次循环: 等待生成器 yield 一个值 → 处理该值 → 继续下一次
  for await (const pageData of generatePages(3)) {
    console.log(`处理第 ${pageData.page} 页:`, pageData.items);
    // 输出 (每隔 300ms 一条):
    // "处理第 1 页: ['第1页数据A', '第1页数据B']"
    // "处理第 2 页: ['第2页数据A', '第2页数据B']"
    // "处理第 3 页: ['第3页数据A', '第3页数据B']"
  }
  console.log("全部页面处理完毕");
}

processPages();
```

### 6.4 `Promise.withResolvers()` — ES2024 新 API

```javascript
// ============================================================
// 示例 8-25: Promise.withResolvers() — 解耦 Promise 控制权
// ============================================================

// 传统问题: resolve/reject 只能在 Promise 构造函数内部使用
// 如果需要在外部控制 Promise 状态, 代码很繁琐:

// ❌ 传统的"暴露 resolve/reject"写法
let oldResolve, oldReject;
const oldPromise = new Promise((res, rej) => {
  oldResolve = res; // 将 resolve 暴露到外部作用域
  oldReject = rej;
});
// 后来可以调用 oldResolve("值") 来 resolve

// ✅ ES2024 新写法: Promise.withResolvers()
// 一次性返回 { promise, resolve, reject } 三件套
const { promise, resolve, reject } = Promise.withResolvers();

// resolve 和 reject 现在是独立的函数, 可以传给任意地方
// 例如: 传给事件监听器
setTimeout(() => {
  resolve("3 秒后由外部控制 resolve"); // 在外部调用 resolve
}, 3000);

// 消费方只需要持有 promise 即可
promise.then((value) => {
  console.log("收到:", value); // "收到: 3 秒后由外部控制 resolve"
});

console.log("promise 对象:", promise); // Promise { <pending> }
```

---

## 7. 异步控制流优化

### 7.1 AbortController — 取消正在进行的请求

```javascript
// ============================================================
// 示例 8-26: AbortController 取消 fetch 请求
// ============================================================

// 场景: 用户在搜索框连续输入, 旧的请求应该被取消

async function searchWithCancel(query) {
  // 创建一个控制器, 每次新搜索时都要创建新的
  const controller = new AbortController();

  // signal 是一个"信号对象", 传给 fetch 表示"如果我通知你, 就取消"
  const { signal } = controller;

  // 模拟: 用户在 500ms 后改变主意, 取消请求
  setTimeout(() => {
    controller.abort(); // 发出取消信号
    console.log(`搜索 "${query}" 已被用户取消`);
  }, 500);

  try {
    // 将 signal 传入 fetch 的 options
    const response = await fetch(
      `https://jsonplaceholder.typicode.com/posts?q=${query}`,
      { signal } // fetch 监听 signal, 一旦 abort() 被调用就立即取消
    );
    const data = await response.json();
    console.log(`搜索结果数量: ${data.length}`);

  } catch (err) {
    // 取消会抛出 AbortError, 与网络错误区分处理
    if (err.name === "AbortError") {
      console.log("请求已取消 (AbortError), 不需要处理");
    } else {
      console.error("真实的网络错误:", err.message); // 其他错误才报告
    }
  }
}

searchWithCancel("javascript");
```

#### 用 AbortController 取消自定义 Promise

```javascript
// ============================================================
// 示例 8-27: AbortController 取消自定义异步操作
// ============================================================

function cancellableDelay(ms, signal) {
  return new Promise((resolve, reject) => {
    // 如果 signal 已经被 abort, 立即 reject
    if (signal.aborted) {
      reject(new DOMException("操作在开始前就被取消了", "AbortError"));
      return;
    }

    const timer = setTimeout(() => resolve(`延迟 ${ms}ms 后完成`), ms);

    // 监听 abort 事件: 一旦控制器调用 abort(), 立即清理并 reject
    signal.addEventListener("abort", () => {
      clearTimeout(timer);            // 清除定时器, 防止回调在取消后仍执行
      reject(new DOMException("操作被取消", "AbortError")); // 拒绝 Promise
    }, { once: true }); // once: true 表示监听器只触发一次后自动移除
  });
}

const ctrl = new AbortController();
const longTask = cancellableDelay(5000, ctrl.signal); // 5 秒的任务

setTimeout(() => ctrl.abort(), 1000); // 1 秒后取消

longTask
  .then((result) => console.log("完成:", result))
  .catch((err) => {
    if (err.name === "AbortError") {
      console.log("任务被取消:", err.message); // 输出: "任务被取消: 操作被取消"
    }
  });
```

### 7.2 竞态条件 (Race Conditions) — 用请求 ID 规避

```javascript
// ============================================================
// 示例 8-28: 竞态条件的产生与规避
// ============================================================

// 场景: 用户快速切换标签页, 多个请求同时进行
// 如果旧请求后于新请求返回, 旧数据会覆盖新数据 → 竞态条件

// ❌ 有竞态问题的版本
let currentData = null;

async function loadTabBad(tabId) {
  const data = await delay(Math.random() * 1000, `标签 ${tabId} 的数据`);
  currentData = data; // 危险: 后发先至的请求会覆盖最新结果
  console.log("显示数据:", currentData);
}

// ✅ 使用"请求序列号"规避竞态
let latestRequestId = 0; // 全局计数器, 记录最新请求的 ID

async function loadTabGood(tabId) {
  const requestId = ++latestRequestId; // 每次请求, 序列号递增

  console.log(`发起请求 #${requestId} (标签: ${tabId})`);

  // 模拟不同标签的响应时间不同 (可能后发先至)
  const data = await delay(Math.random() * 1000, `标签 ${tabId} 的数据`);

  // 关键检查: 如果当前请求不是最新的, 就丢弃结果
  if (requestId !== latestRequestId) {
    console.log(`请求 #${requestId} 已过期, 丢弃结果`);
    return; // 早于最新请求发出的旧结果, 直接丢弃
  }

  // 只有最新请求的结果才更新 UI
  currentData = data;
  console.log(`✅ 显示最新数据 (来自请求 #${requestId}):`, currentData);
}

// 模拟用户快速切换: 依次点击标签 1, 2, 3
loadTabGood(1); // 请求 #1
loadTabGood(2); // 请求 #2
loadTabGood(3); // 请求 #3 — 这是最新的, 只有它的结果会被显示
```

---

## 8. 现代 API 补完: `Promise.withResolvers()` 深度应用

```javascript
// ============================================================
// 示例 8-29: withResolvers() 优雅管理事件监听器中的异步状态
// ============================================================

// 场景: 等待用户点击某个按钮 (DOM 事件 → Promise 化)
// 这是一个典型的"非 Promise 回调环境"

function waitForClick(buttonElement) {
  // 使用 withResolvers() 创建可外部控制的 Promise
  const { promise, resolve } = Promise.withResolvers();

  // 将 resolve 函数直接传给事件监听器
  // 用户点击按钮时, resolve 被调用, Promise 状态变为 fulfilled
  buttonElement.addEventListener("click", resolve, { once: true });
  // { once: true }: 点击一次后监听器自动移除, 防止内存泄漏

  return promise; // 返回 Promise, 调用方可以 await 它
}

// 使用示例 (需要浏览器环境):
async function waitForUserConfirmation() {
  const button = document.querySelector("#confirm-btn");

  if (button) {
    console.log("等待用户点击确认...");
    const clickEvent = await waitForClick(button); // 暂停, 直到用户点击
    console.log("用户已确认!", clickEvent.type);   // "用户已确认! click"
  }
}

// 另一个应用: 等待 WebSocket 连接建立
function waitForOpen(socket) {
  const { promise, resolve, reject } = Promise.withResolvers();

  socket.addEventListener("open", resolve, { once: true });
  socket.addEventListener("error", (err) => reject(err), { once: true });

  return promise;
}
```

---

## 9. 附录: 异步术语手册

### 核心术语定义

| 术语 | 英文 | 通俗定义 |
|------|------|----------|
| **任务** | Task / Macrotask | 被放入宏任务队列的工作单元, 如 `setTimeout` 的回调。每次事件循环只取一个。 |
| **微任务** | Microtask | 优先级高于宏任务的小任务, 如 `Promise.then` 的回调。当前任务结束后立即全部清空。 |
| **解决** | Resolve | 调用 `resolve(value)`, 将 Promise 状态从 pending 改为 fulfilled, 携带成功值。 |
| **拒绝** | Reject | 调用 `reject(reason)`, 将 Promise 状态从 pending 改为 rejected, 携带失败原因。 |
| **已定型** | Settled | Promise 已离开 pending 状态, 无论是 fulfilled 还是 rejected, 统称为 settled。 |
| **事件循环** | Event Loop | JavaScript 的调度机制: 持续检查调用栈和任务队列, 协调同步/异步代码的执行顺序。 |
| **调用栈** | Call Stack | 跟踪函数执行顺序的数据结构, 后进先出 (LIFO)。同步代码在此执行。 |
| **回调地狱** | Callback Hell | 多层嵌套回调函数形成的"金字塔"代码结构, 难以阅读和维护。 |
| **竞态条件** | Race Condition | 多个异步操作的完成顺序不确定, 导致程序出现错误的状态依赖。 |
| **忙等待** | Busy Waiting | 用同步循环消耗时间的等待方式 (如 `while(Date.now() < t){}`)。阻塞线程, 应避免。 |

---

### 三种异步范式横向对比

| 维度 | Callbacks (回调) | Promises (承诺) | Async/Await |
|------|-----------------|-----------------|-------------|
| **可读性** | ❌ 嵌套越深越难读 | ✅ 链式调用, 可线性阅读 | ✅✅ 最接近同步代码, 最直观 |
| **错误处理** | ❌ 每层手动检查 `err` | ✅ `.catch()` 统一捕获, 支持错误穿透 | ✅✅ `try...catch` 原生语法, 与同步代码一致 |
| **调试体验** | ❌ 堆栈追踪困难, 回调函数匿名 | ⚠️ 部分工具支持良好 | ✅✅ 堆栈追踪清晰, 断点调试友好 |
| **逻辑复杂度** | ❌ 高: 流程控制完全手动 | ⚠️ 中: 需要理解链式和状态 | ✅ 低: 语法隐藏了大量复杂性 |
| **并发控制** | ❌ 需手动实现计数器 | ✅ `Promise.all / race / any` 原生支持 | ✅ `await Promise.all(...)` 简洁 |
| **适用场景** | 简单单次异步, 或与旧 API 对接 | 多步异步流程, 库 API 设计 | 绝大多数现代业务逻辑首选 |
| **引入版本** | ES5 | ES6 (ES2015) | ES8 (ES2017) |

---

> **本章小结**: 异步编程的核心思想是"发起任务, 不等待, 结果来了再处理"。JavaScript 通过事件循环实现了单线程下的非阻塞并发。在实际开发中, 优先使用 `async/await` 编写业务逻辑, 使用 `Promise.all/allSettled` 优化并发性能, 使用 `AbortController` 管理请求生命周期, 使用序列号或 `AbortController` 规避竞态条件。
