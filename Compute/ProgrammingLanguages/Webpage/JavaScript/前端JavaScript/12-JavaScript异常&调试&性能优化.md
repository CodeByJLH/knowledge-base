# 第十二章: 异常处理、调试与性能优化

> **本章目标**: 将你的代码从"能跑就行"升级为"生产级健壮"。掌握异常防火墙、专业调试体系、内存治理与极致性能调优。

---

## 目录

1. [异常处理: 构建健壮的代码防火墙](#1-异常处理: 构建健壮的代码防火墙)
2. [专业调试体系: 告别盲目猜想](#2-专业调试体系: 告别盲目猜想)
3. [内存管理: 让应用轻快运行](#3-内存管理: 让应用轻快运行)
4. [性能优化: 极致的响应速度](#4-性能优化: 极致的响应速度)
5. [防御式编程与安全防护](#5-防御式编程与安全防护)
6. [附录: 异常与性能速查矩阵](#6-附录: 异常与性能速查矩阵)

---

## 前置知识说明

本章所有代码均默认运行于 `"use strict"` 严格模式。严格模式的核心价值在于: **将原本"静默失败"的操作转变为显式的 `TypeError` 抛出**, 让错误在源头暴露而非扩散。

```javascript
// ── 严格模式下"静默失败"变为显式报错的典型案例 ──

const frozenConfig = Object.freeze({ timeout: 3000 });

// 非严格模式: 赋值操作被静默忽略, 无任何提示, 是极难追踪的 Bug 来源
// 严格模式: 立即抛出 TypeError: Cannot assign to read only property 'timeout'
frozenConfig.timeout = 5000;

// ── 删除不可配置属性同理 ──
// 严格模式: TypeError: Cannot delete property 'timeout' of #<Object>
delete frozenConfig.timeout;
```

`Note`: *严格模式是现代 ES Module 的默认行为。若你在 `.mjs` 文件或带有 `type="module"` 的 `<script>` 标签中工作, 无需任何额外声明。*

---

## 1. 异常处理: 构建健壮的代码防火墙

> 类比"医生诊断": 一名优秀的医生不会因为病人发烧就束手无策。他会识别症状 (错误类型), 查阅病历 (错误堆栈), 然后对症下药 (分类处理)。盲目捕获并吞掉异常, 等同于给病人吃止痛药后宣布"痊愈"。

### 1.1 错误类型全解析

JavaScript 内置了 7 种原生错误类型。识别它们是调试的第一步。

| 错误类型 | 触发场景 | 典型报错信息 |
|---|---|---|
| `ReferenceError` | 访问未声明的变量 | `x is not defined` |
| `TypeError` | 对非预期类型执行操作 | `Cannot read properties of null` |
| `SyntaxError` | 代码解析阶段语法非法 | `Unexpected token '}'` |
| `RangeError` | 数值超出允许范围 | `Maximum call stack size exceeded` |
| `URIError` | `decodeURI()` 接收非法字符 | `URI malformed` |
| `EvalError` | `eval()` 相关错误 (现代代码极少见) | — |
| `AggregateError` | `Promise.any()` 全部拒绝时 | `All promises were rejected` |

#### 如何阅读错误堆栈 (Stack Trace)

```javascript
// ── 故意触发一个深层嵌套调用的错误, 用于演示如何逐层阅读堆栈 ──

function parseUserAge(input) {
  // 当 input 为 null 时, .trim() 调用将抛出:
  // TypeError: Cannot read properties of null (reading 'trim')
  // 这是最常见的"空指针"类错误, 根因是未在函数入口处校验参数
  return parseInt(input.trim(), 10);
}

function validateUser(user) {
  // validateUser 调用 parseUserAge, 错误从这里向上冒泡
  const age = parseUserAge(user.age);
  return age >= 18;
}

function processSignup(formData) {
  // processSignup 调用 validateUser, 是调用链的顶端
  return validateUser(formData);
}

// 触发错误:
processSignup({ age: null });

/*
  ── 实际控制台输出的堆栈分析 ──

  TypeError: Cannot read properties of null (reading 'trim')
    at parseUserAge  (ch10.js:5)    <-- ① 错误实际发生地 (从此行开始读)
    at validateUser  (ch10.js:12)   <-- ② 谁调用了 parseUserAge
    at processSignup (ch10.js:18)   <-- ③ 谁调用了 validateUser
    at <anonymous>   (ch10.js:22)   <-- ④ 最初的调用点 (入口)

  读法: 从上往下 = 从"案发现场"到"调用入口"。
  修法: 定位到 ① 行, 向上追溯 ④ -> ③ -> ② 的数据流, 找到 null 的来源。
*/
```

---

### 1.2 `try...catch...finally` 进阶

#### 基础结构与执行流

```javascript
// ── try...catch...finally 三块的执行流分析 ──

function riskyDatabaseQuery(id) {
  // 模拟一个可能失败的数据库操作
  if (typeof id !== 'number') {
    throw new TypeError(`ID 必须是数字, 实际收到: ${typeof id}`);
  }
  return { id, name: 'Alice' };
}

function getUserProfile(id) {
  let connection = null; // 资源句柄, 必须确保被释放

  try {
    // ① try 块: 执行可能出错的代码
    connection = openDatabaseConnection(); // 假设此函数存在
    const user = riskyDatabaseQuery(id);
    return user; // 若此处 return, finally 仍然会执行!
  } catch (error) {
    // ② catch 块: 仅在 try 中抛出错误时执行
    // 正确做法: 记录日志 + 向上重新抛出 (或返回降级数据), 绝不能静默吞掉!
    console.error(`[getUserProfile] 查询失败, 原因: ${error.message}`);
    // 将错误向上传递, 让调用方决定如何处理, 而非在此处"假装成功"
    throw error;
  } finally {
    // ③ finally 块: 无论 try 成功、catch 触发、甚至 return 执行, 此块必定运行
    // 经典用途: 资源释放 (关闭连接、解锁文件、隐藏 Loading 状态)
    if (connection) {
      connection.close();
      console.log('[finally] 数据库连接已安全释放');
    }
  }
}
```

#### 异步异常捕获: `async/await` 与 Promise 链

```javascript
// ── 反模式: 未捕获的异步错误会导致 UnhandledPromiseRejection ──

// 错误示范 (不要这样写):
// async function badFetch() {
//   const data = await fetch('/api/nonexistent'); // 404 不会自动 throw
//   const json = await data.json();               // 若 data 非 JSON, 此处崩溃
//   return json;                                  // 整个 Promise 链没有 .catch()
// }

// ── 正确模式 1: try/catch 包裹 await ──
async function fetchUserData(userId) {
  try {
    // await 会"解包" Promise, 若 Promise 被拒绝 (reject), 则在此处抛出错误
    // 效果等同于同步代码中的 throw
    const response = await fetch(`/api/users/${userId}`);

    // 注意: fetch 本身不会因 4xx/5xx 而 reject, 需手动检查 ok 状态
    if (!response.ok) {
      // 手动将 HTTP 错误转化为 JS 异常, 纳入统一的错误处理流
      throw new Error(`HTTP 错误: ${response.status} ${response.statusText}`);
    }

    const data = await response.json();
    return data;
  } catch (error) {
    // 此处可捕获: 网络错误 (fetch reject) + 手动 throw + JSON 解析错误
    console.error(`[fetchUserData] 请求失败:`, error);
    // 返回 null 作为降级值, 让调用方使用 ?. 安全访问
    return null;
  }
}

// ── 正确模式 2: Promise 链中 .catch() 的必要性 ──
function fetchWithChain(url) {
  return fetch(url)
    .then(response => {
      // 同上, 手动处理 HTTP 层面的错误
      if (!response.ok) throw new Error(`HTTP ${response.status}`);
      return response.json();
    })
    .then(data => {
      // 数据处理逻辑
      return data;
    })
    .catch(error => {
      // 捕获链中任意位置的错误, 等同于 async/await 的 try/catch
      console.error('[fetchWithChain] 链式捕获:', error.message);
      return null; // 返回降级值, 防止链式调用的调用方收到 undefined
    });
}
```

#### ES2019+ 可选 catch 绑定 (Optional Catch Binding)

```javascript
// ── 场景: 仅需知道"是否出错", 不需要 error 对象的具体内容 ──

function isValidJSON(str) {
  try {
    JSON.parse(str);
    // 解析成功, 执行到此行, 返回 true
    return true;
  } catch {
    // ES2019 之前必须写: catch (error) { ... }, 即便 error 从未被使用
    // ES2019+ 可省略 (error) 绑定, 代码更简洁, 也消除了 lint 工具的"变量未使用"警告
    return false;
  }
}

console.log(isValidJSON('{"name":"Alice"}')); // true
console.log(isValidJSON('not json'));          // false
```

---

### 1.3 自定义错误类: 构建业务语义化的异常体系

```javascript
// ── 基础自定义错误: 继承内置 Error 类 ──

class AppError extends Error {
  // AppError 是所有业务错误的基类
  constructor(message, code) {
    super(message); // 必须调用 super(), 以正确初始化 message 和 stack 属性

    // 修正 instanceof 在某些转译环境 (Babel/TypeScript) 下的问题
    Object.setPrototypeOf(this, new.target.prototype);

    this.name = this.constructor.name; // 使 error.name 显示为 "AppError" 而非 "Error"
    this.code = code;                  // 附加业务错误码, 便于前端 UI 做分类提示
  }
}

// ── 具体业务错误: 继承 AppError, 形成层级体系 ──

class ValidationError extends AppError {
  // 用途: 用户输入校验失败
  constructor(message, field) {
    super(message, 'VALIDATION_FAILED');
    this.field = field; // 记录是哪个字段校验失败, 便于 UI 高亮对应表单项
  }
}

class NetworkError extends AppError {
  // 用途: 网络请求失败
  constructor(message, statusCode) {
    super(message, 'NETWORK_ERROR');
    this.statusCode = statusCode;
  }
}

class AuthorizationError extends AppError {
  // 用途: 权限不足
  constructor(message) {
    super(message, 'UNAUTHORIZED');
  }
}

// ── 使用 instanceof 进行分类处理: 如同医生根据症状分诊 ──

function handleApiError(error) {
  // instanceof 检查遵循原型链, 因此 ValidationError 同时也是 AppError 的实例
  if (error instanceof ValidationError) {
    // 校验错误: 展示在对应表单字段旁, 不需要上报到日志系统
    console.warn(`[UI] 字段 "${error.field}" 校验失败: ${error.message}`);
    highlightFormField(error.field); // 假设此函数存在
  } else if (error instanceof AuthorizationError) {
    // 权限错误: 跳转登录页
    console.warn('[Auth] 会话已过期, 重定向到登录页');
    redirectToLogin();
  } else if (error instanceof NetworkError) {
    // 网络错误: 展示重试 UI
    console.error(`[Network] 状态码 ${error.statusCode}: ${error.message}`);
    showRetryButton();
  } else if (error instanceof AppError) {
    // 其他已知业务错误: 通用提示
    console.error(`[App] 业务错误 [${error.code}]: ${error.message}`);
  } else {
    // 未知错误: 必须上报! 这是代码中真正的 Bug
    console.error('[FATAL] 未预期的错误, 已上报:', error);
    reportToMonitoring(error); // 上报到 Sentry / Datadog 等监控系统
  }
}
```

---

### 1.4 抛出自定义错误: 防御式函数设计

```javascript
// ── 在函数入口处进行参数校验, 阻止错误向深层传播 ──

/**
 * 创建用户账号
 * @param {Object} userInput - 来自表单的原始数据
 * @throws {ValidationError} 当任意字段不符合规则时
 */
function createUser(userInput) {
  // 防御 1: 空对象检查
  if (!userInput || typeof userInput !== 'object') {
    throw new ValidationError('用户数据不能为空', 'userInput');
  }

  // 防御 2: 用户名格式校验
  const { username, email, age } = userInput;
  if (!username || username.trim().length < 3) {
    // 精准抛出: 调用方无需猜测是哪个字段出了问题
    throw new ValidationError('用户名至少需要 3 个字符', 'username');
  }

  // 防御 3: 邮箱格式校验 (简化版正则)
  const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
  if (!email || !emailRegex.test(email)) {
    throw new ValidationError('邮箱格式不正确', 'email');
  }

  // 防御 4: 年龄范围校验
  if (typeof age !== 'number' || age < 18 || age > 120) {
    throw new ValidationError('年龄必须在 18 到 120 之间', 'age');
  }

  // 所有校验通过后, 执行核心业务逻辑
  console.log(`[createUser] 用户 "${username}" 创建成功`);
  return { id: Date.now(), username, email, age };
}

// ── 调用示例 ──
try {
  const user = createUser({ username: 'Al', email: 'not-an-email', age: 25 });
} catch (error) {
  if (error instanceof ValidationError) {
    // 能够精确知道是 username 字段出了问题, 而非盲目的 "something went wrong"
    console.error(`字段 [${error.field}] 错误: ${error.message}`);
    // 输出: 字段 [username] 错误: 用户名至少需要 3 个字符
  }
}
```

---

## 2. 专业调试体系: 告别盲目猜想

> 类比"医生诊断": `console.log` 是体温计, 只能告诉你"有没有发烧"。断点调试是 CT 扫描, 让你在程序运行的任意时刻"冻结时间"并全面检查内部状态。

### 2.1 `debugger` 语句: 精准控制执行流中断

```javascript
// ── debugger 语句: 当 DevTools 打开时, 执行到此处将自动暂停 ──

function calculateDiscount(price, userType) {
  // 第一步: 在你"怀疑有问题"的位置插入 debugger
  // 打开 Chrome DevTools (F12) -> Sources 面板, 刷新页面
  // 程序将在此处暂停, 你可以在右侧 "Scope" 面板查看所有局部变量的实时值
  debugger;

  const discountMap = {
    vip: 0.7,
    member: 0.9,
    guest: 1.0,
  };

  // 此时你可以: 
  //   - 按 F10 (Step Over) 逐行执行, 观察 discountRate 被赋值的过程
  //   - 按 F11 (Step Into) 进入 discountMap 内部
  //   - 在 Console 面板直接输入 `price * discountMap[userType]` 进行实时计算验证
  const discountRate = discountMap[userType] ?? 1.0;
  return price * discountRate;
}

calculateDiscount(100, 'vip'); // 应返回 70

// Note: *生产环境部署前, 务必移除所有 debugger 语句。可配置 ESLint 规则 `no-debugger` 进行自动检测。*
```

### 2.2 浏览器断点进阶: 条件断点与日志点

```
── 在 Chrome DevTools Sources 面板设置高级断点 ──

① 条件断点 (Conditional Breakpoint):
   - 操作: 在代码行号处右键 -> "Add conditional breakpoint"
   - 输入条件表达式: items.length > 100
   - 效果: 仅当 items 数组长度超过 100 时才暂停, 避免在正常情况下反复打断
   - 适用场景: 调试"仅在特定数据量下才出现"的性能问题或 Bug

② 日志点 (Logpoint):
   - 操作: 右键行号 -> "Add logpoint"
   - 输入模板: Processing item: {item.id}, price: {item.price}
   - 效果: 在该行执行时将表达式值打印到 Console, 且不中断程序执行
   - 优势: 等同于"无侵入式的 console.log", 无需修改源代码, 刷新后自动生效
   - 适用场景: 在高频循环中监控特定变量, 修改源码成本高时
```

### 2.3 工程化日志控制: `console` 进阶 API

```javascript
// ── console.table(): 将数组/对象渲染为可排序的表格, 远优于 console.log ──

const users = [
  { id: 1, name: 'Alice', role: 'admin',  lastLogin: '2025-01-10' },
  { id: 2, name: 'Bob',   role: 'member', lastLogin: '2025-01-08' },
  { id: 3, name: 'Carol', role: 'guest',  lastLogin: '2025-01-12' },
];

// console.log(users) 输出的是折叠的对象列表, 难以比较
// console.table(users) 输出整洁的表格, 支持点击列头排序, 调试数据结构时效率提升 5x
console.table(users);

// 第二个参数可以只显示指定列:
console.table(users, ['name', 'role']); // 仅展示 name 和 role 两列


// ── console.time() / console.timeEnd(): 毫秒级函数耗时测量 ──

function processLargeArray(arr) {
  // 使用具名计时器, 支持同时运行多个不同名称的计时器
  console.time('processLargeArray'); // 启动计时, 参数是计时器的唯一标识符

  const result = arr
    .filter(n => n % 2 === 0)   // 过滤偶数
    .map(n => n * n)             // 平方
    .reduce((sum, n) => sum + n, 0); // 求和

  // 输出: processLargeArray: 3.142ms (耗时将因数据量而异)
  console.timeEnd('processLargeArray'); // 停止计时并打印结果

  return result;
}

processLargeArray(Array.from({ length: 100000 }, (_, i) => i));


// ── console.trace(): 打印当前位置的完整调用堆栈 ──

function moduleA() {
  moduleB();
}

function moduleB() {
  moduleC();
}

function moduleC() {
  // 场景: 你看到某个函数被调用了, 但不清楚是从哪条代码路径触发的
  // console.trace() 会打印出完整的调用链: moduleC -> moduleB -> moduleA -> ...
  console.trace('moduleC 被调用, 追踪调用路径:');
}

moduleA();
/*
  输出:
  console.trace: moduleC 被调用, 追踪调用路径:
    at moduleC (ch10.js:XX)
    at moduleB (ch10.js:XX)
    at moduleA (ch10.js:XX)
    at <anonymous> (ch10.js:XX)
*/


// ── 工程化技巧: 生产环境自动静默日志 ──

// 在应用的入口文件 (如 main.js) 添加以下代码:
// 通过环境变量判断, 在生产构建中将 console.log/debug/trace 替换为空函数
// 保留 console.error/warn, 确保真实错误仍能被监控系统捕获
if (process.env.NODE_ENV === 'production') {
  console.log   = () => {};
  console.debug = () => {};
  console.trace = () => {};
  // console.error 和 console.warn 刻意保留
}
```

---

## 3. 内存管理: 让应用轻快运行

### 3.1 垃圾回收 (GC) 原理

JavaScript 引擎 (V8) 使用**标记-清除 (Mark-and-Sweep)** 算法作为主要 GC 策略。

**执行流程:**

```
① [标记阶段] GC 从"根对象" (Root) 出发, 根对象包括:
   - 全局变量 (window / globalThis)
   - 当前执行调用栈中的所有局部变量
   
② 从根对象开始, 沿引用链递归遍历, 将所有"可达"的对象标记为存活

③ [清除阶段] 遍历堆内存中所有对象, 回收所有未被标记 (不可达) 的对象

核心结论: 内存泄漏 = 一个对象在"业务上已无用", 但仍被某个根对象引用,
          导致 GC 永远无法将其标记为"不可达"并回收。
```

**早期"引用计数"算法的致命缺陷 (循环引用):**

```javascript
// ── 引用计数算法无法处理循环引用 (现代引擎已淘汰此算法, 但理解原理很重要) ──

function createCycle() {
  const objectA = {};
  const objectB = {};

  objectA.ref = objectB; // A 引用 B -> B 的计数 = 1
  objectB.ref = objectA; // B 引用 A -> A 的计数 = 1

  // 函数执行完毕, objectA 和 objectB 的局部变量引用消失
  // 但彼此的 .ref 属性仍然持有对方的引用
  // 引用计数算法: A 的计数 = 1 (来自 B.ref), B 的计数 = 1 (来自 A.ref)
  // 由于计数 != 0, 两个对象都不会被回收 -> 内存泄漏!
  
  // 标记-清除算法: 函数结束后, objectA/B 从根对象不可达, 直接被回收 -> 安全!
}
```

### 3.2 内存泄漏的三大高频场景与修复

#### 场景一: 未解绑的事件监听器

```javascript
// ── 泄漏示范: 每次调用 setupModal() 都新增一个监听器, 但从未移除 ──

// 错误示范 (不要这样写):
// function setupModal() {
//   const modal = document.getElementById('my-modal');
//   // 每次调用此函数, 就会增加一个 'click' 监听器
//   // 如果 setupModal 被调用 10 次, 点击一次按钮就会触发 10 次处理函数!
//   // 同时, handleClose 函数持有对 modal 的引用, 阻止 GC 回收 modal DOM 节点
//   document.getElementById('close-btn').addEventListener('click', function handleClose() {
//     modal.style.display = 'none';
//   });
// }

// ── 正确做法: 使用具名函数 + removeEventListener, 或使用 AbortController ──

function setupModal() {
  const modal = document.getElementById('my-modal');
  const closeBtn = document.getElementById('close-btn');

  // 方案 A: 具名函数引用, 便于精确移除
  function handleClose() {
    modal.style.display = 'none';
    // 自身处理完毕后, 立即解绑, 防止累积
    closeBtn.removeEventListener('click', handleClose);
  }
  closeBtn.addEventListener('click', handleClose);

  // 方案 B (推荐): AbortController - 可同时取消多个监听器, 代码更简洁
  const controller = new AbortController();
  closeBtn.addEventListener('click', () => {
    modal.style.display = 'none';
    // 通过 signal 中止与此 controller 关联的所有监听器
    controller.abort();
  }, { signal: controller.signal });
  
  // 也可以在组件卸载时统一调用: controller.abort()
}
```

#### 场景二: 遗忘的定时器

```javascript
// ── 泄漏示范: setInterval 持有对外部变量的闭包引用, 阻止 GC ──

// 错误示范 (不要这样写):
// function startPolling() {
//   // heavyData 是一个大型对象, 理论上应在 startPolling 结束后被回收
//   const heavyData = new Array(1000000).fill('*');
//   
//   setInterval(() => {
//     // 此闭包持有对 heavyData 的引用
//     // 只要 interval 存在, heavyData 永远不会被回收, 即便你认为已经"用完了"
//     console.log(heavyData.length);
//   }, 1000);
//   // 函数返回后, 没有任何地方持有 intervalId, 无法清除!
// }

// ── 正确做法: 保存 ID, 在适当时机清除 ──

class DataPoller {
  constructor() {
    this.intervalId = null; // 用于存储 interval ID, 以便后续清除
    this.data = new Array(1000).fill('payload');
  }

  start() {
    // 确保不会意外启动多个 interval
    if (this.intervalId !== null) return;

    this.intervalId = setInterval(() => {
      this.fetchLatestData();
    }, 5000);
    
    console.log('[Poller] 轮询已启动');
  }

  stop() {
    // 当组件卸载、页面切换或用户操作时, 必须调用此方法
    if (this.intervalId !== null) {
      clearInterval(this.intervalId); // 清除定时器, 解除闭包引用
      this.intervalId = null;
      console.log('[Poller] 轮询已停止, 内存已释放');
    }
  }

  fetchLatestData() {
    console.log(`[Poller] 拉取数据, 当前数据量: ${this.data.length}`);
  }
}
```

#### 场景三: 意外产生的全局变量

```javascript
// ── 严格模式在此场景下的保护作用 ──

function processOrder(order) {
  // 非严格模式下, 若手误将 `const` 拼写遗漏:
  // totalPrice = order.price * order.qty;
  // JavaScript 会静默地在 globalThis 上创建 `totalPrice` 属性!
  // 这个全局变量会在整个应用的生命周期内占用内存, 并可能引发难以发现的状态污染

  // 严格模式: 立即抛出 ReferenceError: totalPrice is not defined
  // 强迫开发者用 const/let 显式声明变量作用域

  const totalPrice = order.price * order.qty; // 正确: 作用域限定于函数内
  return { ...order, totalPrice };
}
```

### 3.3 `WeakMap` / `WeakSet`: 不阻止垃圾回收的关联存储

```javascript
// ── 场景: 为 DOM 节点附加私有元数据, 且不阻止节点被 GC 回收 ──

// 错误示范: 使用普通 Map 存储 DOM 节点引用
// const nodeMetaMap = new Map();
// nodeMetaMap.set(domNode, { clickCount: 0 });
// 问题: 即使 domNode 从 DOM 树中移除, Map 仍然持有强引用
//       节点无法被 GC 回收, 造成内存泄漏


// WeakMap 的核心特性:
//   - 键 (Key) 必须是对象
//   - 对键的引用是"弱引用" (Weak Reference)
//   - 当键对象在其他地方没有强引用时, GC 可以回收键, 对应的 WeakMap 条目自动消失

const nodeMeta = new WeakMap(); // 创建 WeakMap, 而非 Map

function trackButtonClicks(buttonElement) {
  // 以 DOM 元素为键, 存储点击统计数据
  if (!nodeMeta.has(buttonElement)) {
    nodeMeta.set(buttonElement, { clickCount: 0, firstClickTime: null });
  }

  buttonElement.addEventListener('click', () => {
    const meta = nodeMeta.get(buttonElement);
    meta.clickCount++;
    if (!meta.firstClickTime) {
      meta.firstClickTime = Date.now();
    }
    console.log(`点击次数: ${meta.clickCount}`);
  });
}

// 当 buttonElement 从 DOM 中移除, 且没有其他 JS 代码引用它时:
// nodeMeta 中的对应条目会被 GC 自动清理
// 无需手动调用 nodeMeta.delete(buttonElement)!


// ── WeakSet: 用于标记对象"是否已处理过", 不阻止 GC 回收 ──

const processedRequests = new WeakSet();

function handleRequest(requestObject) {
  // 防止同一个请求对象被处理两次
  if (processedRequests.has(requestObject)) {
    console.warn('[handleRequest] 该请求已处理, 跳过重复执行');
    return;
  }

  processedRequests.add(requestObject); // 标记为已处理
  
  // 执行核心处理逻辑...
  console.log('[handleRequest] 处理请求:', requestObject.id);
  
  // 当 requestObject 在其他地方释放后, WeakSet 中的条目也会自动消失
  // 无需担心 processedRequests 无限增长
}
```

---

## 4. 性能优化: 极致的响应速度

> 类比"交通导流": 高峰期的城市道路如同主线程。过多的任务就像每辆车都要求立即通行, 必然拥堵。防抖是"红绿灯", 节流是"限速牌", `requestIdleCallback` 是"夜间错峰行驶"。

### 4.1 防抖 (Debounce) 与节流 (Throttle)

#### 防抖 (Debounce): 冷静一段时间后再执行

```javascript
// ── 场景: 搜索框实时搜索 - 用户每次击键都发送请求会导致请求风暴 ──
// 防抖策略: "等用户停止输入 300ms 后, 再发送一次请求"

/**
 * 防抖函数工厂
 * @param {Function} fn - 需要被防抖的原始函数
 * @param {number} delay - 静默等待时间 (毫秒)
 * @returns {Function} 防抖包装后的新函数
 */
function debounce(fn, delay) {
  let timerId = null; // 通过闭包持有定时器 ID

  return function (...args) {
    // 每次调用时, 取消上一次尚未执行的定时器
    // 效果: 只要持续在调用, 定时器就会不断被重置, fn 永远不会执行
    clearTimeout(timerId);

    // 重新设置一个新的定时器
    // 只有当 delay 毫秒内没有新的调用, 定时器才会真正触发
    timerId = setTimeout(() => {
      // this 绑定和 arguments 通过闭包正确传递
      fn.apply(this, args);
      timerId = null; // 执行完毕后重置 ID
    }, delay);
  };
}

// ── 实际应用 ──

async function searchProducts(keyword) {
  // 模拟一次 API 调用, 实际场景中这里是 fetch()
  console.log(`[API] 正在搜索: "${keyword}" (${new Date().toLocaleTimeString()})`);
  // const results = await fetch(`/api/search?q=${keyword}`);
}

// 创建防抖版本: 用户停止输入 300ms 后才真正触发搜索
const debouncedSearch = debounce(searchProducts, 300);

// 模拟用户快速连续输入 "iphone"
// 实际场景: 这些调用来自 input 事件的 event.target.value
debouncedSearch('i');
debouncedSearch('ip');
debouncedSearch('iph');
debouncedSearch('ipho');
debouncedSearch('iphon');
debouncedSearch('iphone');
// 只有最后一次 "iphone" 会在 300ms 后真正触发, 节省了 5 次无效请求

// DOM 绑定示例:
// document.getElementById('search-input').addEventListener('input', (e) => {
//   debouncedSearch(e.target.value);
// });
```

#### 节流 (Throttle): 固定频率执行

```javascript
// ── 场景: 滚动事件/窗口缩放 - 每秒可能触发数十次, 每次都执行复杂计算会卡顿 ──
// 节流策略: "无论触发多么频繁, 每 200ms 最多执行一次"

/**
 * 节流函数工厂
 * @param {Function} fn - 需要被节流的原始函数
 * @param {number} interval - 最小执行间隔 (毫秒)
 * @returns {Function} 节流包装后的新函数
 */
function throttle(fn, interval) {
  let lastExecutionTime = 0; // 记录上次真正执行的时间戳

  return function (...args) {
    const now = Date.now();

    // 计算距离上次执行过了多少毫秒
    if (now - lastExecutionTime >= interval) {
      // 时间间隔已满足, 允许执行
      lastExecutionTime = now;
      fn.apply(this, args);
    }
    // 否则: 本次调用被丢弃, 不做任何事情
  };
}

// ── 实际应用: 监控页面滚动进度 ──

function updateScrollProgress() {
  const scrollTop = document.documentElement.scrollTop;
  const docHeight = document.documentElement.scrollHeight - window.innerHeight;
  const progress = Math.round((scrollTop / docHeight) * 100);
  
  // 更新进度条 UI
  // document.getElementById('progress-bar').style.width = `${progress}%`;
  console.log(`[Scroll] 阅读进度: ${progress}%`);
}

// 节流版本: 无论 scroll 事件多密集, 每 200ms 最多更新一次进度条
// 对比: 未节流时, 快速滚动可能触发 50+ 次/秒 的 DOM 更新
const throttledScrollHandler = throttle(updateScrollProgress, 200);

window.addEventListener('scroll', throttledScrollHandler);
window.addEventListener('resize', throttle(() => {
  // resize 事件同理: 节流处理, 避免响应式布局重算过于频繁
  console.log(`[Resize] 窗口尺寸: ${window.innerWidth}x${window.innerHeight}`);
}, 250));
```

---

### 4.2 性能度量: `performance.now()`

```javascript
// ── performance.now(): 高精度计时器, 精度可达微秒级 ──
// 对比 Date.now(): 只有毫秒精度, 且受系统时钟调整影响

/**
 * 性能度量工具函数
 * @param {string} label - 任务标签
 * @param {Function} taskFn - 被测量的任务函数
 * @returns {*} 任务函数的返回值
 */
function measurePerformance(label, taskFn) {
  const startTime = performance.now(); // 记录高精度开始时间

  const result = taskFn(); // 执行被测任务

  const endTime = performance.now();   // 记录高精度结束时间
  const duration = endTime - startTime;

  // 输出格式: [perf] 排序 100000 个元素: 47.832ms
  console.log(`[perf] ${label}: ${duration.toFixed(3)}ms`);

  return result; // 透明传递原始返回值, 不影响调用方
}

// ── 对比两种排序算法的性能 ──

const testArray = Array.from({ length: 100000 }, () => Math.random());
const arrayCopy1 = [...testArray];
const arrayCopy2 = [...testArray];

// 测量原生 sort() 的耗时
measurePerformance('原生 Array.sort()', () => {
  arrayCopy1.sort((a, b) => a - b);
});

// 测量手写冒泡排序的耗时 (预期会慢很多, 用于对比)
measurePerformance('手写冒泡排序', () => {
  for (let i = 0; i < arrayCopy2.length; i++) {
    for (let j = 0; j < arrayCopy2.length - 1 - i; j++) {
      if (arrayCopy2[j] > arrayCopy2[j + 1]) {
        [arrayCopy2[j], arrayCopy2[j + 1]] = [arrayCopy2[j + 1], arrayCopy2[j]];
      }
    }
  }
});
// 典型输出: 原生 Array.sort(): ~15ms vs 手写冒泡排序: ~8000ms
// 直观展示了算法选择对性能的量级影响


// ── 使用 Performance API 标记长流程 ──

performance.mark('userFlow:start');
// ... 执行一系列用户操作 ...
performance.mark('userFlow:end');

// 计算两个 mark 之间的持续时间, 并存储到 Performance Timeline
performance.measure('用户操作流程总耗时', 'userFlow:start', 'userFlow:end');

// 可在 DevTools -> Performance 面板的 User Timings 轨道中可视化查看
const measures = performance.getEntriesByName('用户操作流程总耗时');
console.log(`流程耗时: ${measures[0]?.duration.toFixed(2)}ms`);
```

---

### 4.3 主线程避让策略: 长任务拆分

```javascript
// ── 问题: 长任务 (Long Task > 50ms) 会阻塞主线程, 导致页面无响应 ──
// 表现: 用户点击按钮无反应, 页面滚动卡顿, 动画掉帧

// 错误示范: 同步处理大量数据, 主线程被完全占用
// function processAllItems(items) {
//   const results = [];
//   for (const item of items) {
//     results.push(heavyCompute(item)); // 10000 次计算, 主线程冻结约 500ms
//   }
//   return results;
// }


// ── requestIdleCallback: 在浏览器"空闲时间"执行非紧急任务 ──
// 类比: 城市在凌晨 2 点进行道路施工, 而不是早高峰

/**
 * 将大型任务拆分为多个微批次, 利用空闲时间逐步处理
 * @param {Array} items - 待处理的数据列表
 * @param {Function} processFn - 处理单个数据项的函数
 * @param {number} batchSize - 每次空闲时处理的数量
 * @returns {Promise<Array>} 所有处理结果
 */
function processInIdleTime(items, processFn, batchSize = 50) {
  return new Promise((resolve) => {
    const results = [];
    let index = 0; // 当前处理进度指针

    function processChunk(deadline) {
      // deadline.timeRemaining(): 当前空闲时段剩余的毫秒数
      // 只要还有时间 且 还有数据未处理, 就继续工作
      while (deadline.timeRemaining() > 1 && index < items.length) {
        // 处理一个数据项, 消耗当前空闲时间
        results.push(processFn(items[index]));
        index++;
      }

      if (index < items.length) {
        // 任务未完成, 但本次空闲时间已用完
        // 向浏览器申请下一个空闲时间片, 继续处理
        // 主线程在下次申请之前, 可以自由处理用户事件、渲染帧等
        requestIdleCallback(processChunk);
      } else {
        // 所有数据处理完毕, 通知调用方
        console.log(`[IdleProcess] 全部 ${results.length} 个任务已处理完毕`);
        resolve(results);
      }
    }

    // 发起第一次空闲时间请求
    // { timeout: 2000 } 表示: 如果 2 秒内没有空闲时间, 强制执行 (防止任务永远不执行)
    requestIdleCallback(processChunk, { timeout: 2000 });
  });
}

// ── 使用示例 ──
const dataItems = Array.from({ length: 5000 }, (_, i) => ({ id: i, value: Math.random() }));

processInIdleTime(
  dataItems,
  (item) => ({ ...item, processed: item.value * 100 }), // 处理函数
  100 // 每批处理 100 个
).then(results => {
  console.log(`处理完成, 共 ${results.length} 条结果`);
});

// Note: *`requestIdleCallback` 目前不在 Safari 中支持 (截至 2025 年)。生产环境需使用 `setTimeout(fn, 0)` 作为 Polyfill, 或引入 `scheduler` 包。*


// ── 识别长任务: 使用 PerformanceObserver ──

const longTaskObserver = new PerformanceObserver((list) => {
  for (const entry of list.getEntries()) {
    // 当浏览器检测到超过 50ms 的主线程任务时, 此回调触发
    // 在 DevTools -> Performance 面板中, 这类任务会被标记为红色
    console.warn(
      `[LongTask] 检测到长任务! 耗时: ${entry.duration.toFixed(1)}ms, ` +
      `开始时间: ${entry.startTime.toFixed(1)}ms`
    );
  }
});

// 'longtask' 类型需要浏览器支持, 在 DevTools 性能分析时启用此观察者
longTaskObserver.observe({ entryTypes: ['longtask'] });
```

---

## 5. 防御式编程与安全防护

### 5.1 空值安全: 可选链 `?.` 与空值合并 `??`

```javascript
// ── 场景: 处理来自 API 的深层嵌套对象, 任意一层都可能为 null/undefined ──

// 错误示范: 不做任何防御, 极易在运行时崩溃
// function displayUserCity(apiResponse) {
//   // 若 apiResponse.data 为 null, 此行抛出 TypeError
//   // 错误信息: Cannot read properties of null (reading 'user')
//   return apiResponse.data.user.address.city;
// }

// 传统防御写法 (繁琐):
// function displayUserCity(apiResponse) {
//   if (apiResponse &&
//       apiResponse.data &&
//       apiResponse.data.user &&
//       apiResponse.data.user.address) {
//     return apiResponse.data.user.address.city;
//   }
//   return '未知城市';
// }


// ── 现代写法: 可选链 ?. + 空值合并 ?? ──

function displayUserCity(apiResponse) {
  // ?. 操作符: 若左侧为 null 或 undefined, 立即短路返回 undefined, 不抛出错误
  // 等效于: (apiResponse?.data?.user?.address) ? ...city : undefined
  const city = apiResponse?.data?.user?.address?.city;

  // ?? 空值合并: 仅当左侧为 null 或 undefined 时, 才使用右侧的默认值
  // 注意: 与 || 的区别在于, 0, '', false 不会触发 ?? 的右侧 (它们不是"空值")
  return city ?? '未知城市';
}

// 测试各种边界情况
console.log(displayUserCity(null));                                    // "未知城市"
console.log(displayUserCity({ data: null }));                          // "未知城市"
console.log(displayUserCity({ data: { user: { address: null } } }));   // "未知城市"
console.log(displayUserCity({ data: { user: { address: { city: '北京' } } } })); // "北京"


// ── ?. 用于方法调用和数组访问 ──

const config = null;

// 调用可能不存在的方法
config?.initialize(); // 安全: config 为 null, 直接跳过, 不抛错

// 访问可能不存在的数组元素
const firstItem = config?.items?.[0]?.name ?? '默认名称';
console.log(firstItem); // "默认名称"


// ── ?? vs || 的关键区别 ──

const userScore = 0; // 合法的分数值: 0 分

// 错误: || 将 0 (falsy) 视为"无值", 错误地替换为默认值
console.log(userScore || 100);  // 输出: 100 (错误! 0 分被替换了)

// 正确: ?? 只将 null/undefined 视为"无值", 0 被正确保留
console.log(userScore ?? 100);  // 输出: 0 (正确)
```

### 5.2 数据验证: 在函数入口处构建护城河

```javascript
// ── 防御式编程: 验证逻辑尽早执行, 防止错误在系统深处扩散 ──
// 原则: "让非法数据在大门口就被拦截, 而不是在核心业务逻辑里爆炸"

/**
 * 统一参数验证工具
 */
const Guard = {
  /**
   * 断言条件为真, 否则抛出自定义错误
   * @param {boolean} condition - 需要为 true 的条件
   * @param {string} message - 错误信息
   * @param {string} [field] - 关联的字段名 (可选)
   */
  assert(condition, message, field) {
    if (!condition) {
      throw new ValidationError(message, field); // 使用前文定义的 ValidationError
    }
  },

  isString(value, fieldName) {
    this.assert(
      typeof value === 'string' && value.trim().length > 0,
      `${fieldName} 必须是非空字符串`,
      fieldName
    );
  },

  isPositiveNumber(value, fieldName) {
    this.assert(
      typeof value === 'number' && isFinite(value) && value > 0,
      `${fieldName} 必须是正数`,
      fieldName
    );
  },

  isInRange(value, min, max, fieldName) {
    this.assert(
      typeof value === 'number' && value >= min && value <= max,
      `${fieldName} 必须在 ${min} 到 ${max} 之间`,
      fieldName
    );
  },
};


// ── 应用验证 ──

/**
 * 创建商品订单
 * @param {Object} params
 * @param {string} params.productName - 商品名称
 * @param {number} params.quantity    - 购买数量
 * @param {number} params.unitPrice   - 单价 (元)
 */
function createOrder({ productName, quantity, unitPrice } = {}) {
  // ── 入口验证区: 所有参数在此处统一校验 ──
  // 这相当于在工厂入口处检查原材料质量, 而不是等到生产环节才发现问题
  Guard.isString(productName, 'productName');
  Guard.isPositiveNumber(quantity, 'quantity');
  Guard.isPositiveNumber(unitPrice, 'unitPrice');
  Guard.isInRange(quantity, 1, 99, 'quantity');

  // ── 验证通过后: 核心业务逻辑区 (干净、无防御代码) ──
  const totalAmount = quantity * unitPrice;
  const orderId = `ORD-${Date.now()}`;

  console.log(`[createOrder] 订单创建成功: ${orderId}`);
  return {
    orderId,
    productName,
    quantity,
    unitPrice,
    totalAmount,
    createdAt: new Date().toISOString(),
  };
}

// 测试:
try {
  createOrder({ productName: '机械键盘', quantity: 200, unitPrice: 499 });
} catch (error) {
  if (error instanceof ValidationError) {
    // 输出: 字段 [quantity] 错误: quantity 必须在 1 到 99 之间
    console.error(`字段 [${error.field}] 错误: ${error.message}`);
  }
}


// ── Security Note ──
// Note: *永远不要仅依赖前端验证。前端验证的目的是"提升用户体验"和"提前发现低级错误"。*
// Note: *恶意用户可以绕过所有前端检查直接发送 HTTP 请求。服务端必须独立进行完整的数据验证。*
```

---

## 6. 附录: 异常与性能速查矩阵

### A.1 常见运行时错误速查表

| 错误类型 | 典型触发代码 | 根本原因 | 修复方向 |
|---|---|---|---|
| `TypeError: Cannot read properties of null` | `null.name` | 未检查 null/undefined | 使用 `?.` 或前置 guard |
| `TypeError: X is not a function` | `obj.method()` 但 `method` 不存在 | 方法名拼写错误或对象结构变更 | 使用 `typeof` 前置检查 |
| `ReferenceError: X is not defined` | 使用了未声明的变量 | 拼写错误或 import 遗漏 | 检查 import 语句和变量声明 |
| `RangeError: Maximum call stack exceeded` | 无终止条件的递归 | 递归缺少 base case | 添加递归终止条件 |
| `SyntaxError: Unexpected token` | JSON 格式错误字符串 | 数据格式非法 | 使用 `try/catch` 包裹 `JSON.parse()` |
| `UnhandledPromiseRejection` | Promise 链缺少 `.catch()` | 异步错误未捕获 | 补充 `.catch()` 或 `try/await/catch` |
| `AggregateError` | `Promise.any()` 全部 reject | 所有并发请求均失败 | 检查 `error.errors` 数组获取各原因 |

---

### A.2 Chrome DevTools 调试快捷键

| 操作 | Mac 快捷键 | Windows / Linux 快捷键 |
|---|---|---|
| 打开 DevTools | `Cmd + Option + I` | `F12` / `Ctrl + Shift + I` |
| 打开 Console 面板 | `Cmd + Option + J` | `Ctrl + Shift + J` |
| 继续执行 (Resume) | `F8` | `F8` |
| 单步跳过 (Step Over) | `F10` | `F10` |
| 单步进入 (Step Into) | `F11` | `F11` |
| 单步跳出 (Step Out) | `Shift + F11` | `Shift + F11` |
| 禁用所有断点 | `Cmd + F8` | `Ctrl + F8` |
| 搜索文件 | `Cmd + P` | `Ctrl + P` |
| 全局搜索代码 | `Cmd + Shift + F` | `Ctrl + Shift + F` |

---

### A.3 调试与测量 API 矩阵

| API | 用途 | 输出位置 | 适用场景 |
|---|---|---|---|
| `console.log()` | 基础值输出 | Console | 快速查看变量 |
| `console.table()` | 数组/对象表格化 | Console | 比较多条结构化数据 |
| `console.time() / timeEnd()` | 代码块耗时 | Console | 粗粒度性能测量 |
| `console.trace()` | 调用堆栈打印 | Console | 追踪函数调用来源 |
| `console.group() / groupEnd()` | 日志分组折叠 | Console | 组织复杂的嵌套日志 |
| `debugger` | 断点暂停 | Sources 面板 | 精确检查运行时状态 |
| `performance.now()` | 高精度计时 | 变量 | 微秒级性能测量 |
| `performance.mark() / measure()` | 用户自定义时间线 | Performance 面板 | 可视化流程耗时 |
| `PerformanceObserver` | 监控性能指标 | 回调 / Performance 面板 | 自动检测长任务 / LCP / FID |

---

### A.4 性能瓶颈检查清单

```
✅ 高频事件处理
   □ scroll / resize / input / mousemove 是否已添加防抖或节流?
   □ 事件监听器是否在组件卸载时移除?

✅ 主线程占用
   □ DevTools Performance 面板中是否有红色 "Long Task" (>50ms)?
   □ 大量数据处理是否使用了 requestIdleCallback 或 Web Worker 分流?

✅ 内存管理
   □ setInterval / setTimeout 是否在适当时机调用了 clearInterval / clearTimeout?
   □ 是否使用 WeakMap / WeakSet 存储与 DOM 节点关联的元数据?
   □ DevTools Memory 面板 Heap Snapshot 是否随操作持续增长 (泄漏信号)?

✅ 错误处理完整性
   □ 所有 async 函数是否有 try/catch 或调用方的 .catch()?
   □ fetch 请求是否检查了 response.ok?
   □ catch 块是否至少做了 console.error 记录 (无静默吞咽)?
   □ 生产环境是否接入了错误监控 (Sentry / Datadog)?

✅ 代码健壮性
   □ 函数入口是否对外部输入进行了参数类型和范围校验?
   □ 深层对象访问是否使用了 ?. 运算符?
   □ 默认值是否使用 ?? 而非 || (避免 0 / '' / false 被错误替换)?
```
