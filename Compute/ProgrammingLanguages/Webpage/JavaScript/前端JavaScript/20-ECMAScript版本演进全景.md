# 第二十章: ECMAScript 版本演进全景: ES6 至 ES2026

> 基于 ECMA-262 规范最新演进标准. 面向中阶开发者的深度技术剖析.
> 所有示例代码默认运行于严格模式 (`"use strict"`), 代码块内不显式书写该声明.

---

## 目录

1. [语言核心运行时重构与元编程底座 (ES6)](#1-语言核心运行时重构与元编程底座-es6)
2. [现代异步控制流的阶梯式演进序列 (ES2017 - ES2024)](#2-现代异步控制流的阶梯式演进序列-es2017---es2024)
3. [语言健壮性改造与新型内置类型 (ES2020 - ES2022)](#3-语言健壮性改造与新型内置类型-es2020---es2022)
4. [高级内存管理、高维类型与并发调度 (ES2024 - ES2026+)](#4-高级内存管理高维类型与并发调度-es2024---es2026)
5. [工程落地: 特性探测、Babel 编译与构建 Target 的映射闭环](#5-工程落地-特性探测babel-编译与构建-target-的映射闭环)
6. [技术附录](#6-技术附录)

---

## 1. 语言核心运行时重构与元编程底座 (ES6)

### 1.1 词法环境的物理重构

ES5 的作用域模型完全依赖函数边界. 每个执行上下文 (Execution Context) 只持有单一的 `VariableEnvironment`, 所有变量——无论声明在函数顶部还是 `if` 块内部——均被提升 (Hoist) 至函数顶层并立即初始化为 `undefined`. 这一机制在 V8 内部体现为: 进入函数时一次性扫描所有 `var` 声明并在 `VariableEnvironment` 的 Environment Record 中完成绑定, 时间点早于任何代码行的实际执行.

ES6 对执行上下文的内部结构进行了物理拆分. 同一个执行上下文现在同时持有两条独立的环境链:

| 槽位 | 类型 | 存放目标 | 初始化时机 |
|---|---|---|---|
| `VariableEnvironment` | `FunctionEnvironmentRecord` | `var`, 函数声明 | 进入执行上下文时立即初始化为 `undefined` |
| `LexicalEnvironment` | `DeclarativeEnvironmentRecord` | `let`, `const`, `class`, `catch` 绑定 | 进入**块**时创建绑定, 但标记为 `uninitialized`, 直到求值语句执行才完成初始化 |

当 V8 遇到一个新的块 `{ }` 时, 会为该块创建一个新的 `DeclarativeEnvironmentRecord`, 将其 `[[OuterEnv]]` 指针指向外层 `LexicalEnvironment`, 并将当前执行上下文的 `LexicalEnvironment` 指针切换到新记录. 块退出时指针回退. `VariableEnvironment` 在整个函数生命周期内始终不变, 它的存在保证了 `var` 声明的函数级语义不受块结构影响.

### 1.2 暂时性死区 (TDZ) 的规范级推导

TDZ (Temporal Dead Zone) 的本质是**执行时间线上的状态区间**, 而不是代码的空间位置区间. 以下代码演示了三层嵌套块中 TDZ 与解构赋值交织产生的边界行为:

```javascript
const outer = "outer-value";

{
  // 进入此块时, V8 为当前块创建新的 DeclarativeEnvironmentRecord.
  // 引擎扫描块内所有 let/const 声明:
  //   - outer (shadowing), inner, destructured 均被创建为绑定,
  //     但其内部状态被标记为 [[InitializationStatus]]: uninitialized.
  // 此刻 TDZ 正式开始.

  console.log(outer); // ReferenceError: 访问到的是当前块内 shadowing 的 outer 绑定,
                      // 而非外层 const outer. 因为词法查找首先命中当前块的 uninitialized 绑定.

  const [destructured] = [inner]; // ReferenceError: inner 仍为 uninitialized,
                                  // 解构赋值的右侧求值不跳过 TDZ 检查.

  let inner = "inner-value";  // 此行执行后, inner 的 [[InitializationStatus]] 变为 initialized,
                               // [[Value]] 写入 "inner-value". TDZ 对 inner 结束.

  const outer = "shadow";     // outer 的 shadowing 绑定在此完成初始化.
}
```

规范层面, `GetBindingValue(name, strict)` 抽象操作在访问任何 `DeclarativeEnvironmentRecord` 中的绑定之前, 必须检查其 `[[InitializationStatus]]`. 若为 `uninitialized`, 无论是否处于严格模式, 均直接抛出 `ReferenceError`. 这一检查发生在运行时的每一次标识符求值, 与该标识符在源码中的物理位置无关.

**核心结论**: TDZ 的起点是进入包含该声明的块的物理时刻, 终点是声明语句被执行求值的物理时刻. 中间的所有代码行——即便在源码上位于声明"之后"——若通过时间上更早的路径（如函数回调、循环体）访问该变量, 仍会命中 TDZ.

```javascript
let callbacks = [];

for (let i = 0; i < 3; i++) {
  // 每次循环迭代, V8 为 let i 创建全新的绑定实例.
  // 这是 let 与 var 在循环场景下的根本差异:
  // var 的 i 全程共享同一个 VariableEnvironment 绑定.
  callbacks.push(() => i); // 每个闭包捕获独立的 i 绑定快照.
}

console.log(callbacks.map(fn => fn())); // [0, 1, 2] -- 而非 var 场景的 [3, 3, 3]
```

### 1.3 Proxy 异质对象与 Reflect 的 receiver 传递

`Proxy` 在 ECMA-262 规范中被定义为**异质对象 (Exotic Object)**, 与普通对象 (Ordinary Object) 的根本区别在于: 普通对象的内部方法 (Internal Methods, 如 `[[Get]]`, `[[Set]]`, `[[HasProperty]]`) 直接实现于引擎内部; 而 Proxy 对象的每一个内部方法都被路由到对应的**捕获器函数 (Trap)**, 若 Trap 未定义则透传到目标对象.

13 个内置捕获器覆盖的操作映射:

| Trap | 拦截的内部方法 | 典型触发场景 |
|---|---|---|
| `get` | `[[Get]]` | 属性读取, 原型链查找 |
| `set` | `[[Set]]` | 属性写入 |
| `has` | `[[HasProperty]]` | `in` 操作符 |
| `deleteProperty` | `[[Delete]]` | `delete` 操作符 |
| `apply` | `[[Call]]` | 函数调用 |
| `construct` | `[[Construct]]` | `new` 表达式 |
| `defineProperty` | `[[DefineOwnProperty]]` | `Object.defineProperty` |
| `getOwnPropertyDescriptor` | `[[GetOwnProperty]]` | `Object.getOwnPropertyDescriptor` |
| `getPrototypeOf` | `[[GetPrototypeOf]]` | `Object.getPrototypeOf` |
| `setPrototypeOf` | `[[SetPrototypeOf]]` | `Object.setPrototypeOf` |
| `isExtensible` | `[[IsExtensible]]` | `Object.isExtensible` |
| `preventExtensions` | `[[PreventExtensions]]` | `Object.preventExtensions` |
| `ownKeys` | `[[OwnPropertyKeys]]` | `Object.keys`, `for...in` |

**`Reflect` 与 `receiver` 的必要性**: 当一个对象从带有 Proxy 的原型链继承属性时, `get` 捕获器接收到三个参数: `target` (被代理的原始对象), `prop` (属性名), `receiver` (实际触发访问的对象, 即继承者本身). 若在 Trap 内部直接写 `return target[prop]`, 则 `this` 语义将丢失, 原型链上的 getter 函数会以错误的 `this` 执行. `Reflect.get(target, prop, receiver)` 将 `receiver` 显式传入内部方法调用链, 保证 getter 中的 `this` 始终指向触发访问的实际对象.

```javascript
const base = {
  get info() {
    // this 应指向调用者, 而非原型对象.
    return this._value;
  }
};

const handler = {
  get(target, prop, receiver) {
    // 错误方式: return target[prop]
    //   target[prop] 触发 base.info 的 getter, 此时 this === target (base),
    //   而非继承者 child, 导致访问的是 base._value.

    // 正确方式: 透传 receiver 保证 this 语义正确.
    return Reflect.get(target, prop, receiver);
  }
};

const proto = new Proxy(base, handler);
const child = Object.create(proto);
child._value = 42;

console.log(child.info); // 42 -- Reflect 保证 this === child
```

### 1.4 基本类型与语意扩展

**箭头函数的词法 `this`**: 箭头函数不创建独立的执行上下文, 因此没有自己的 `[[ThisValue]]` 内部槽位. 当引擎在箭头函数体内解析 `this` 标识符时, 走的是词法作用域链查找路径, 直接读取外层最近的普通函数（或全局）执行上下文的 `[[ThisValue]]`. 这一语义在 V8 层面通过编译期将箭头函数的 `this` 引用替换为对外层上下文的闭包捕获实现.

**标签模板函数 (Tagged Templates)**: 标签函数在编译期对模板字符串进行静态切割, 将字面量部分收集为一个带有 `raw` 属性的冻结数组 (通过 `Object.freeze` 处理), 插值部分按顺序作为后续参数传入. 该数组在同一代码位置的多次调用间被缓存复用, 避免重复分配.

```javascript
function highlight(strings, ...values) {
  // strings: 冻结数组, strings.raw 保留原始反斜杠字面量.
  // values: 每个插值表达式的求值结果.
  return strings.reduce((acc, str, i) =>
    acc + str + (values[i] !== undefined ? `[${values[i]}]` : ""), "");
}

const lang = "ES6";
highlight`Language: ${lang} is powerful`; // "Language: [ES6] is powerful"
```

**Class 内部构造器契约**: `class` 是语法糖, 但并非完全等价于 ES5 的构造函数模式. 关键差异在于: Class 声明不会被提升（其绑定进入 TDZ）, 且 Class 定义的方法被以不可枚举 (non-enumerable) 的方式写入 `prototype`, 而非像 ES5 中的可枚举赋值.

---

## 2. 现代异步控制流的阶梯式演进序列 (ES2017 - ES2024)

### 2.1 Promise 状态机与 async/await 的语法转译

一个 Promise 实例在规范中持有三个核心内部槽位:

| 槽位 | 类型 | 初始值 | 变更规则 |
|---|---|---|---|
| `[[PromiseState]]` | `"pending"` \| `"fulfilled"` \| `"rejected"` | `"pending"` | 单向不可逆: 一旦迁移到 fulfilled/rejected 即永久锁定 |
| `[[PromiseResult]]` | Any | `undefined` | 仅在状态迁移时写入一次 |
| `[[PromiseReactions]]` | `PromiseReaction` 记录列表 | `[]` | pending 期间积累; 决议时触发 `TriggerPromiseReactions` 清空 |

`TriggerPromiseReactions` 抽象操作遍历 `[[PromiseReactions]]` 列表, 为每条记录创建一个 `PromiseReactionJob`, 并将其入队到微任务队列 (Microtask Queue). 微任务的执行时机是当前宏任务结束、下一个宏任务开始之前, 引擎会持续清空微任务队列直至为空.

**async/await 的等价状态流转模型**:

```javascript
// 原始 async 函数
async function fetchData(url) {
  const response = await fetch(url);  // <-- await 表达式
  return response.json();
}

// 引擎隐式转译为等价的 Promise 链 (简化示意):
function fetchData(url) {
  return new Promise((resolve, reject) => {
    // EvaluateBody 执行函数体直到第一个 await.

    const awaitTarget = fetch(url);
    // await expr 等价于: Promise.resolve(awaitTarget).then(onFulfilled)
    // 将 onFulfilled 注册为微任务回调, 当前函数执行权立即交还调用栈.

    Promise.resolve(awaitTarget).then(
      (response) => {
        // 控制权从微任务队列恢复到此处, 执行 await 后的剩余函数体.
        resolve(response.json()); // 将 async 函数的隐式外层 Promise 决议为 fulfilled.
      },
      (err) => {
        reject(err); // 将隐式外层 Promise 决议为 rejected.
      }
    );
  });
}
```

每次 `await` 的执行流:

1. 对 `await` 右侧表达式求值, 得到值 `v`.
2. 调用 `Promise.resolve(v)`, 确保 `v` 被包装为 Promise (若已是 Promise 则直接返回).
3. 为该 Promise 注册 `.then(resumeCallback)`, 此时当前 async 函数的后续执行体被封装进 `resumeCallback` 并以 `PromiseReactionJob` 形式入队微任务队列.
4. 当前执行栈帧弹出, 控制权交还调用方.
5. 微任务队列在合适时机执行 `resumeCallback`, `async` 函数从 `await` 后的语句继续执行.

### 2.2 并发控制与增强型编排

四个并发组合子的断路算法对比:

```javascript
const p1 = Promise.resolve(1);
const p2 = new Promise((_, reject) => setTimeout(() => reject(new Error("p2 fail")), 100));
const p3 = new Promise(resolve => setTimeout(() => resolve(3), 200));

// Promise.all: 任意一个 reject 立即以该 reason 短路整体 reject.
// 内部: 对每个输入 Promise 注册 onRejected, 第一个触发时调用外层 reject(reason).
// 剩余 Promise 仍在运行, 其结果被静默忽略.
Promise.all([p1, p2, p3]).catch(err => console.log("all:", err.message)); // "p2 fail"

// Promise.race: 第一个决议（无论 fulfill 还是 reject）立即决议整体.
// 内部: 对每个输入 Promise 同时注册 onFulfilled/onRejected, 先触发者胜出.
Promise.race([p1, p2, p3]).then(v => console.log("race:", v)); // 1 (p1 同步 resolve)

// Promise.allSettled (ES2020): 等待所有 Promise 完成, 永不 reject.
// 内部: 无短路逻辑, 每个 Promise 决议时将 {status, value/reason} 写入结果数组.
Promise.allSettled([p1, p2, p3]).then(results => {
  // results[0]: { status: "fulfilled", value: 1 }
  // results[1]: { status: "rejected",  reason: Error("p2 fail") }
  // results[2]: { status: "fulfilled", value: 3 }
});

// Promise.any (ES2021): 任意一个 fulfill 立即以该 value 短路整体 fulfill.
// 若全部 reject, 以 AggregateError 包装所有 reason 抛出.
// AggregateError.errors 数组按原始顺序存储, 与决议先后顺序无关.
Promise.any([p2, p3]).then(v => console.log("any:", v)); // 3
Promise.any([p2]).catch(err => {
  console.log(err instanceof AggregateError); // true
  console.log(err.errors);                   // [Error("p2 fail")]
});
```

**Promise.withResolvers (ES2024)**:

```javascript
// 传统模式需要从构造函数内部"泄露"控制句柄:
let externalResolve, externalReject;
const p = new Promise((res, rej) => {
  externalResolve = res; // 将控制权暴露到外部作用域.
  externalReject  = rej;
});

// Promise.withResolvers 将此模式标准化为原子操作:
const { promise, resolve, reject } = Promise.withResolvers();
// promise, resolve, reject 三元组共享同一个内部状态机,
// 无需依赖构造函数副作用泄露.
```

### 2.3 异步迭代器与模块依赖拓扑

**同步迭代器 vs 异步迭代器**:

| 特征 | 同步迭代器 | 异步迭代器 |
|---|---|---|
| 协议方法 | `[Symbol.iterator]()` | `[Symbol.asyncIterator]()` |
| `next()` 返回值 | `{ done, value }` | `Promise<{ done, value }>` |
| 消费语法 | `for...of` | `for await...of` |
| 控制权交接 | 同步, 不让出事件循环 | 每次迭代插入 `await`, 允许让出 |

```javascript
async function* generatePages(urls) {
  for (const url of urls) {
    // yield 前 await 确保每次迭代让出执行权, 不阻塞事件循环.
    const data = await fetch(url).then(r => r.json());
    yield data; // 将控制权和 data 打包为 Promise<{done:false, value:data}> 返回给消费者.
  }
}

for await (const page of generatePages(["url1", "url2"])) {
  // 每次循环隐式调用 asyncIterator.next(), 等待其返回的 Promise 决议后继续.
  console.log(page);
}
```

**Top-Level Await 对模块依赖图的影响**:

ES Modules 的加载分为三阶段: Parse (构建依赖图), Instantiate (建立绑定), Evaluate (执行模块体). 引入 Top-Level Await 之前, Evaluate 阶段是同步的, 模块图 (Module Graph) 的初始化顺序是确定的深度优先后序 (post-order).

Top-Level Await 将包含它的模块的 Evaluate 阶段变为异步. 规范通过以下机制维护模块图一致性:

1. 含有 TLA 的模块 `M` 在 Evaluate 时返回一个 Promise `P_M`.
2. 所有依赖 `M` 的父模块在实例化时感知到 `P_M` 的存在, 自身的 Evaluate 被延迟, 形成链式挂起.
3. 当 `P_M` 决议 (fulfilled) 后, 父模块的 Evaluate 重新入队并继续.
4. 若 `P_M` reject, 整条依赖链均以同一错误失败, 防止部分初始化的模块暴露给外部.

```javascript
// moduleA.js -- 含有 Top-Level Await
const config = await fetch("/config.json").then(r => r.json());
// 此模块的 Evaluate 返回 Promise, 阻塞所有 import 了 moduleA 的模块继续执行.
export const API_URL = config.apiUrl;

// moduleB.js
import { API_URL } from "./moduleA.js";
// moduleB 的 Evaluate 被挂起, 直至 moduleA 的 TLA Promise 决议.
console.log(API_URL); // 保证此时 API_URL 已被赋值.
```

动态 `import()` 返回一个 Promise, 它不影响当前模块的依赖图, 而是在运行时动态触发目标模块的完整加载-实例化-求值序列. `import.meta` 则提供宿主环境注入的当前模块元信息 (如 `import.meta.url`), 其值在模块实例化阶段由宿主写入, 对外只读.

---

## 3. 语言健壮性改造与新型内置类型 (ES2020 - ES2022)

### 3.1 空值防护与逻辑短路操作符

**`?.` 的规范内部操作**: `obj?.prop` 并非简单等价于三元表达式 `obj ? obj.prop : undefined`. 其差异在于:

- 三元版本对 `obj` 进行 ToBoolean 转换, 导致 `0`, `""`, `false` 等假值也会被短路为 `undefined`.
- `?.` 执行的是 ECMA-262 规范中的 `IsNullOrUndefined(obj)` 抽象操作: 严格检查 `obj === null || obj === undefined`, 对其余所有值 (包括 `0`, `""`, `false`) 继续求值.

```javascript
const data = { count: 0, name: "" };

// 错误的等价理解: data.count ? data.count.toString() : undefined
// 结果: undefined (因为 0 是 falsy, 但并非 null/undefined)

data?.count.toString(); // "0" -- 正确: IsNullOrUndefined(0) === false, 继续执行

// 可选链的短路范围: 一旦链中某环节为 null/undefined,
// 整个链表达式立即返回 undefined, 其右侧的所有操作不被求值.
data?.missing?.nested?.deep; // undefined, 且不会抛 TypeError
```

**逻辑赋值操作符的短路语义**:

```javascript
let a = null;
let b = 0;
let c = 1;

// ??= : 仅当左侧为 null 或 undefined 时赋值. 右侧表达式有短路.
a ??= "default"; // a === "default" (null 触发赋值)
b ??= "default"; // b === 0       (0 不是 null/undefined, 不赋值, 右侧不求值)

// ||= : 仅当左侧 ToBoolean 为 false 时赋值.
b ||= 99;  // b === 99  (0 是 falsy, 触发赋值)
c ||= 99;  // c === 1   (1 是 truthy, 短路)

// &&= : 仅当左侧 ToBoolean 为 true 时赋值.
c &&= 100; // c === 100 (1 是 truthy, 触发赋值)
b &&= 100; // b === 99  (99 是 truthy, 赋值 100)
```

### 3.2 BigInt 内存结构与 globalThis 统一代理

**BigInt 的内存模型**: `Number` 类型使用 IEEE 754 双精度浮点, 固定占用 64 位, 有效整数精度上限为 2^53 - 1. `BigInt` 在 V8 内部以变长大整数数组 (digit array) 存储, 每个 digit 为 32 位或 64 位无符号整数, 数组长度随数值规模动态伸缩. 这意味着 `BigInt` 的内存占用不固定, 且其运算路径完全独立于 FPU (浮点运算单元).

`BigInt` 与 `Number` 之间禁止隐式混合运算, 原因在于两者的精度语义不兼容: 将 `BigInt` 隐式截断为 IEEE 754 会静默丢失高精度位, 规范选择抛出 `TypeError` 作为强制保护.

```javascript
const big = 9007199254740993n; // 超出 Number 安全整数范围
const num = 1;

big + num; // TypeError: Cannot mix BigInt and other types
BigInt(num) + big; // 9007199254740994n -- 显式转换后正确相加

// 数字分隔符: 编译期静态消除, 对运行时无开销.
const million = 1_000_000; // 等价于 1000000, _ 在 AST 构建阶段即被去除
```

**`globalThis` 的引擎内置代理机制**: 不同宿主环境对全局对象的暴露方式各异:

| 环境 | 全局对象访问方式 |
|---|---|
| 浏览器主线程 | `window`, `self`, `frames` |
| Web Worker | `self` |
| Node.js | `global` |
| 严格模式函数中的 `this` | `undefined` |

`globalThis` 通过规范级的 `[[GlobalThisValue]]` 内部槽位统一抽象, 各宿主引擎在初始化 Realm 时将该槽位指向自身的全局代理对象 (Global Proxy Object). 在浏览器中, 真正的全局对象 `window` 被包装在一层 Proxy 之后, `globalThis` 指向的是这个代理而非裸 `window` 对象, 这一设计保留了宿主对全局属性访问的拦截能力.

### 3.3 健壮性方法扩展

```javascript
// Object.fromEntries (ES2019): Object.entries 的逆操作.
// 接受任意 [key, value] 可迭代对象, 构建新 Object.
const entries = [["a", 1], ["b", 2]];
const obj = Object.fromEntries(entries); // { a: 1, b: 2 }

// 典型用例: Map 到 Object 的无损转换.
const map = new Map([["x", 10], ["y", 20]]);
Object.fromEntries(map); // { x: 10, y: 20 }

// String.prototype.replaceAll (ES2021): 替换所有匹配, 无需 /g 正则.
// 内部迭代逻辑等价于全局正则替换, 但对字面量字符串参数更安全
// (不会因特殊字符触发正则语法错误).
"a.b.c".replaceAll(".", "-"); // "a-b-c"

// Array.prototype.at (ES2022): 支持负索引的安全访问.
// at(n) 内部计算: n >= 0 ? arr[n] : arr[arr.length + n]
// 边界外返回 undefined, 不抛 TypeError.
[1, 2, 3].at(-1);  // 3
[1, 2, 3].at(-10); // undefined

// Array.prototype.findLast / findLastIndex (ES2023): 从尾部向头部线性搜索.
[1, 2, 3, 4].findLast(x => x % 2 === 0); // 4 (从末尾第一个偶数)
```

### 3.4 私有字段的 Private Name Description Space 实现

ES6 的 `Symbol` 提供弱私有性: Symbol 作为属性键可通过 `Object.getOwnPropertySymbols()` 枚举, 无法实现真正的访问隔离. ES2022 的 `#privateField` 在 V8 内部采用完全不同的机制:

每个 `class` 定义在编译期生成一个**私有名称 (Private Name)**, 它是一个内部标识符, 无法通过任何反射 API (包括 `Reflect.ownKeys`, `Object.getOwnPropertyNames`, `Object.getOwnPropertySymbols`) 枚举或访问. 类的每个实例在创建时, 其内部持有一个独立的**私有字段映射表 (Private Field Map)**, 该映射表以私有名称为键存储对应值, 且对外部代码完全不透明.

```javascript
class BankAccount {
  #balance = 0; // 编译期生成唯一 Private Name, 绑定到类定义.
                // 实例化时, 每个 BankAccount 实例获得独立的私有字段映射表条目.

  deposit(amount) {
    this.#balance += amount; // 引擎通过 Private Name 直接访问映射表, 绕过正常属性查找.
  }

  get balance() {
    return this.#balance;
  }
}

const account = new BankAccount();
account.deposit(100);
account.balance; // 100

// 所有外部探测均失败:
Object.keys(account);                    // []
Object.getOwnPropertyNames(account);     // []
Object.getOwnPropertySymbols(account);   // []
Reflect.ownKeys(account);                // []

// 越界访问在严格模式下直接抛出 TypeError:
// account.#balance; // SyntaxError: Private field must be declared in an enclosing class

// in 操作符可用于检测私有字段存在性 (Brand Check, ES2022):
#balance in account; // true  -- 用于确认实例属于特定类, 不暴露值.
```

**私有方法**: 私有方法同样基于 Private Name 机制, 但其值存储在类级别的单一方法对象上 (而非每个实例), 实例的私有字段映射表中存储的是对该共享方法对象的引用, 避免了每实例重复分配函数对象的内存开销.

---

## 4. 高级内存管理、高维类型与并发调度 (ES2024 - ES2026+)

### 4.1 WeakRef 与 FinalizationRegistry 的 GC 感知设计

传统的 `Map` 或对象属性对值持有**强引用 (Strong Reference)**, 只要 Map 存在, 其所有值均不可被 GC 回收, 在大型对象缓存场景下会导致内存持续增长直至 OOM.

`WeakRef` 持有对目标对象的**弱引用 (Weak Reference)**: 弱引用本身不阻止 GC 回收目标. 当 GC 决定回收目标时 (不确定时机), `weakRef.deref()` 将返回 `undefined`.

`FinalizationRegistry` 允许在对象被 GC 回收后异步接收通知:

```javascript
// 场景: 大型图片对象缓存池, 避免未使用的图片常驻内存.
const cache = new Map(); // key -> WeakRef<ImageData>
const registry = new FinalizationRegistry((key) => {
  // 此回调由 GC 在对象回收后异步触发, 执行于微任务或宏任务队列.
  // 注意: 不保证回调的精确执行时机, 也不保证一定执行 (进程退出时不触发).
  // 此处仅执行轻量的缓存清理, 不能依赖此回调做关键业务逻辑.
  cache.delete(key);
  console.log(`Image ${key} has been GC'd, cache entry removed.`);
});

function loadImage(key, imageData) {
  const ref = new WeakRef(imageData); // 弱引用: imageData 仍可被 GC 回收.
  cache.set(key, ref);
  registry.register(imageData, key, ref); // 注册 GC 回调, 第三参数为 unregister token.
}

function getImage(key) {
  const ref = cache.get(key);
  if (!ref) return null;
  const image = ref.deref(); // 尝试解引用. 若已被 GC, 返回 undefined.
  if (!image) {
    cache.delete(key); // 主动清理失效条目.
    return null;
  }
  return image;
}
```

`Note`: *WeakRef 的 `deref()` 在单次代码执行序列内的稳定性: 规范保证在同一个微任务检查点 (Microtask Checkpoint) 之前, `deref()` 的返回值不会从非 undefined 变为 undefined. 但跨越异步边界后需要重新检查.*

### 4.2 ArrayBuffer 就地伸缩与 Atomics.waitAsync 非阻塞调度

**`ArrayBuffer.prototype.resize` (ES2024)**: 传统的 `ArrayBuffer` 固定大小. 可调整大小的 `ArrayBuffer` 在创建时通过 `maxByteLength` 选项预留地址空间上限, 但仅 commit 初始大小的物理页. `resize()` 在预留的地址空间内动态调整 committed 大小, 无需重新分配底层内存块, 亦无拷贝开销.

```javascript
// 创建 1KB 初始大小, 最大 4KB 的可调整 ArrayBuffer.
const buf = new ArrayBuffer(1024, { maxByteLength: 4096 });
console.log(buf.byteLength);    // 1024
console.log(buf.resizable);     // true

buf.resize(2048); // 就地扩展到 2KB, 不重新分配, 不拷贝数据.
console.log(buf.byteLength);    // 2048

buf.resize(512);  // 就地收缩到 512B, 超出部分数据不可访问但地址空间保留.
```

**`SharedArrayBuffer.prototype.grow`**: 与 `resize` 类似但只能增长, 不允许缩小 (因 `SharedArrayBuffer` 可能被多个 Worker 线程持有引用, 缩小会导致其他线程的现有 `TypedArray` 视图失效产生竞态).

**`Atomics.waitAsync` 非阻塞调度 (ES2024)**:

传统 `Atomics.wait(typedArray, index, value)` 会**同步阻塞**当前线程直到条件满足, 这在主线程 (UI 线程) 上被禁止使用 (会冻结 UI). `Atomics.waitAsync` 提供主线程可用的非阻塞等待:

```javascript
// Worker 线程: 生产者
// const sharedBuffer = new SharedArrayBuffer(4);
// const sharedArray = new Int32Array(sharedBuffer);
// ... 在某个时刻:
// Atomics.store(sharedArray, 0, 1); // 写入信号值
// Atomics.notify(sharedArray, 0);   // 唤醒等待者

// 主线程: 消费者 (waitAsync 返回 Promise, 不阻塞 UI)
const sharedBuffer = new SharedArrayBuffer(4);
const sharedArray  = new Int32Array(sharedBuffer);

const result = Atomics.waitAsync(sharedArray, 0, 0); // 当前值为 0, 等待其变化.
// result.async === true 表示进入等待状态 (而非立即超时/不匹配).
// result.value 是一个 Promise, 在 Atomics.notify 被调用后决议.

result.value.then(outcome => {
  // outcome === "ok"      : 被 Atomics.notify 正常唤醒.
  // outcome === "timed-out": 等待超时 (如传入第四参数 timeout ms).
  if (outcome === "ok") {
    console.log("Signal received, value:", Atomics.load(sharedArray, 0));
  }
});
// 主线程继续运行, 不阻塞.
```

内部机制: `Atomics.waitAsync` 在引擎内部维护一个等待列表 (Wait List). 当 `Atomics.notify` 被调用时, 引擎将对应等待项的 Promise 决议操作入队为微任务, 主线程事件循环正常运行并在合适时机执行该微任务.

### 4.3 Temporal API、Records & Tuples 与 Map/Set 集合操作

**Temporal API (Stage 3 终期)**:

传统 `Date` 对象的根本性缺陷:

- **易变性 (Mutability)**: `Date` 实例通过 `setFullYear()` 等方法原地修改, 极易引发意外副作用.
- **时区混乱**: 内部始终以 UTC 存储, 本地时区转换依赖宿主环境, 跨时区计算不可靠.
- **缺乏日历系统**: 无法处理非格里高利历 (如农历, 希伯来历等).

Temporal 以不可变 (Immutable) 对象为核心设计, 提供明确分离的类型体系:

| 类型 | 含义 | 示例 |
|---|---|---|
| `Temporal.PlainDate` | 无时区纯日期 | `2024-03-15` |
| `Temporal.PlainTime` | 无时区纯时间 | `14:30:00` |
| `Temporal.PlainDateTime` | 无时区日期时间 | `2024-03-15T14:30:00` |
| `Temporal.ZonedDateTime` | 带时区完整时刻 | `2024-03-15T14:30:00+08:00[Asia/Shanghai]` |
| `Temporal.Instant` | UTC 绝对时刻 | 纳秒精度 Unix 时间戳 |
| `Temporal.Duration` | 时间段 | `P1Y2M3DT4H` |

```javascript
// 所有 Temporal 操作返回新实例, 原实例不变.
const date = Temporal.PlainDate.from("2024-03-15");
const nextMonth = date.add({ months: 1 }); // 新实例: 2024-04-15
// date 不变: 2024-03-15

// 时区安全的时差计算:
const now = Temporal.Now.zonedDateTimeISO("Asia/Shanghai");
const meeting = Temporal.ZonedDateTime.from("2024-03-20T09:00:00[America/New_York]");
// until() 自动处理夏令时边界, 返回 Duration.
const duration = now.until(meeting, { largestUnit: "hours" });
```

**Records & Tuples (Stage 2+, 前瞻提案)**:

Records (`#{ }`) 和 Tuples (`#[ ]`) 是深度不可变的原始值类型. 其核心创新在于**基于值的 `===` 比对**:

```javascript
// 普通对象的引用比对:
{ a: 1 } === { a: 1 }; // false -- 两个不同的堆内存地址

// Record 的值比对 (提案语法):
#{ a: 1 } === #{ a: 1 }; // true -- V8 对结构和内容进行深度哈希比对
#[1, 2, 3] === #[1, 2, 3]; // true

// Records & Tuples 只能包含原始类型或其他 Records/Tuples.
// 包含对象会抛出 TypeError: 保证深度不可变性.
// #{ fn: () => {} }; // TypeError
```

V8 内部实现策略: 基于内容哈希 (Content Hash) 构建规范化的内存表示. 相同结构和内容的 Record/Tuple 在引擎内部可共享同一内存块 (Flyweight 模式), `===` 比对等价于比较规范化哈希值.

**Map/Set 集合操作方法 (ES2024)**:

```javascript
const setA = new Set([1, 2, 3, 4]);
const setB = new Set([3, 4, 5, 6]);

setA.intersection(setB);         // Set {3, 4}           -- 交集
setA.union(setB);                // Set {1, 2, 3, 4, 5, 6} -- 并集
setA.difference(setB);           // Set {1, 2}           -- 差集 (A 中有, B 中无)
setA.symmetricDifference(setB);  // Set {1, 2, 5, 6}     -- 对称差集

// 所有方法返回新 Set 实例, 原集合不变 (符合不可变操作惯例).
// isSubsetOf / isSupersetOf / isDisjointFrom: 关系判断方法.
setA.isSubsetOf(new Set([1, 2, 3, 4, 5])); // true
```

---

## 5. 工程落地: 特性探测、Babel 编译与构建 Target 的映射闭环

### 5.1 运行时特性探测范式

在裸运行环境 (无构建工具) 中进行特性探测时, 必须区分两类错误:

- **语法错误 (SyntaxError)**: 发生在 Parse 阶段, `try...catch` 无法捕获. 若当前引擎不支持某新语法 (如箭头函数, 可选链), 整个脚本文件在执行前即报错.
- **运行时错误 (ReferenceError/TypeError)**: 发生在 Evaluate 阶段, 可被 `try...catch` 捕获.

因此, 探测**新语法**必须使用动态 `eval` 或独立 `<script type="module">` 隔离; 探测**新全局对象/方法**可以直接用 `typeof` 或条件访问:

```javascript
// 探测 BigInt (全局构造函数, 非语法):
const hasBigInt = typeof BigInt !== "undefined";

// 探测 Promise.allSettled (实例方法):
const hasAllSettled = typeof Promise.allSettled === "function";

// 探测 Array.prototype.at (原型方法):
const hasAt = typeof Array.prototype.at === "function";

// 探测新语法 (可选链): 必须用 try...catch 包裹 eval,
// 防止老引擎在 parse 阶段将整个脚本炸毁.
let hasOptionalChaining = false;
try {
  // eval 在严格模式下有作用域隔离, 不污染外部变量.
  eval("({})?.x");
  hasOptionalChaining = true;
} catch (e) {
  // SyntaxError: 引擎不支持 ?. 语法.
}

// 渐进降级策略:
if (hasOptionalChaining) {
  loadModernBundle(); // 加载未转译的 ES2020+ 包
} else {
  loadLegacyBundle(); // 加载 Babel 转译后的 ES5 包
}
```

### 5.2 caniuse, Babel 与 tsconfig target 的底层映射矩阵

**TypeScript `target` 的 AST 降级**:

`tsconfig.json` 中的 `target` 字段指示 TypeScript 编译器将 AST 中高版本语法节点降级为目标版本等价实现:

| `target` | 典型 AST 降级操作 |
|---|---|
| `"ES5"` | 箭头函数 → function 表达式 + 变量捕获 `this`; Class → 构造函数 + prototype 赋值; `let`/`const` → `var`; 模板字符串 → 字符串拼接 |
| `"ES2015"` | 保留 Class, `let`/`const`, 箭头函数; 降级 async/await → generator + 状态机 |
| `"ES2017"` | 保留 async/await; 降级可选链, 空值合并 |
| `"ES2022"` | 保留私有字段; 降级极少数新语法 |
| `"ESNext"` | 不降级, 原样输出 |

`Note`: *`target` 只控制语法转译. 对于运行时 API (如 `Promise`, `Map`, `Array.prototype.at`), TypeScript 不注入 Polyfill. `lib` 字段仅控制类型检查时可用的内置类型声明, 不影响运行时行为.*

**Babel 语法转译 vs. core-js 运行时垫片的解耦**:

```
新 JS 特性
    |
    ├─── 新语法 (Syntax)
    │       |
    │       └── @babel/plugin-transform-* 在 AST 层面重写
    │           (箭头函数, Class, 可选链, 装饰器...)
    │           输出: 等价的旧语法代码
    │
    └─── 新全局/原型 (Runtime API)
            |
            └── Babel 无能为力, 必须依赖 Polyfill
                core-js 3: 通过 prototype 链注入/全局对象挂载
                (Promise, Map, Set, Array.prototype.at,
                 String.prototype.replaceAll, Object.fromEntries...)
                
                注入方式:
                  - 全局污染模式: 直接修改 Array.prototype (不推荐库开发)
                  - entry 模式:   在入口文件一次性 import 全部所需 polyfill
                  - usage 模式:   babel-plugin-transform-runtime 按需检测代码中
                                  使用的 API, 自动插入局部 polyfill 引用 (推荐)
```

```javascript
// 可选链: 纯语法糖, Babel 可完整转译.
// 源码:
const x = obj?.a?.b;

// Babel 输出 (target: ES5):
var _obj, _obj$a;
var x = (_obj = obj) === null || _obj === void 0
  ? void 0
  : (_obj$a = _obj.a) === null || _obj$a === void 0
  ? void 0
  : _obj$a.b;
// 注意: Babel 使用 void 0 代替 undefined 以防止 undefined 被重定义 (ES5 中可能).

// Array.prototype.at: 运行时 API, Babel 不处理.
// 需要 core-js polyfill 在运行时向 Array.prototype 注入 at 方法.
[1, 2, 3].at(-1); // 在不支持 at 的旧引擎上, 若无 polyfill, 直接 TypeError.
```

**Browserslist 与 `@babel/preset-env` 的自动化协同**:

```json
// .browserslistrc 或 package.json 中的 browserslist 字段
// 定义目标浏览器范围, 驱动 Babel 按需决定启用哪些 transform 插件.
{
  "browserslist": [
    "> 1%",          // 市场份额超过 1% 的浏览器
    "last 2 versions", // 每款浏览器的最近 2 个版本
    "not dead"       // 排除官方停止支持的浏览器
  ]
}
```

```javascript
// babel.config.json
{
  "presets": [
    ["@babel/preset-env", {
      "useBuiltIns": "usage", // 按需注入 polyfill, 而非全量引入
      "corejs": 3,
      "targets": "defaults"   // 读取 browserslist 配置
    }]
  ]
}
// @babel/preset-env 查询 browserslist → 确定目标引擎范围
// → 对照 compat-table 数据库确定每个特性的支持边界
// → 仅对目标范围内不支持的特性启用对应 transform/polyfill
// → 最小化输出包体积
```

---

## 6. 技术附录

### 6.1 ES6 至 ES2026 核心特性速查表

| ES 版本 | 核心特性 | 规范章节 (ECMA-262) | 核心抽象操作 | V8 内部标识 |
|---|---|---|---|---|
| ES2015 (ES6) | `let` / `const` / 块级作用域 | §8.1 (Lexical Environments) | `GetBindingValue`, `InitializeBinding`, `CreateMutableBinding` | `DeclarativeEnvironmentRecord` |
| ES2015 | 暂时性死区 (TDZ) | §8.1.1.1 | `GetBindingValue` (uninitialized 检查) | `[[InitializationStatus]]` |
| ES2015 | 箭头函数 | §14.2 | `OrdinaryFunctionCreate` (thisMode: lexical) | `JSArrowFunction` |
| ES2015 | Class 语法 | §14.6 | `ClassDefinitionEvaluation`, `MakeConstructor` | `JSFunction` (constructor) |
| ES2015 | Proxy / Reflect | §10.5, §28 | `ProxyCreate`, 13 Internal Methods | `JSProxy`, `JSReflect` |
| ES2015 | Template Literals | §13.2.8 | `GetTemplateObject` (缓存冻结数组) | `TemplateObjectMap` |
| ES2015 | Promise | §27.2 | `PerformPromiseThen`, `TriggerPromiseReactions` | `JSPromise`, `PromiseReactionJobTask` |
| ES2015 | Symbol | §20.4 | `SymbolDescriptiveString` | `Symbol` (primitive) |
| ES2015 | Map / Set / WeakMap / WeakSet | §24 | `MapInitialize`, `SetInitialize` | `JSMap`, `JSSet` |
| ES2015 | Generator | §27.3 | `GeneratorStart`, `GeneratorResume` | `JSGeneratorObject` |
| ES2015 | for...of / 迭代协议 | §14.7.5.6 | `GetIterator`, `IteratorNext` | `[[Symbol.iterator]]` |
| ES2016 | `Array.prototype.includes` | §23.1.3.14 | `SameValueZero` | — |
| ES2016 | 幂运算符 `**` | §13.6.1 | `ApplyStringOrNumericBinaryOperator` | — |
| ES2017 | `async` / `await` | §15.8 | `EvaluateBody`, `Await` (PromiseResolve + enqueue) | `JSAsyncFunction` |
| ES2017 | `Object.values` / `entries` | §20.1.2 | `EnumerableOwnProperties` | — |
| ES2018 | `Promise.finally` | §27.2.5.3 | `PerformPromiseThen` | — |
| ES2018 | 异步迭代器 `for await...of` | §27.4 | `GetIterator` (async), `AsyncIteratorNext` | `[[Symbol.asyncIterator]]` |
| ES2018 | 对象展开 / rest | §13.2.5 | `CopyDataProperties` | — |
| ES2019 | `Optional Catch Binding` | §15.15 | — | — |
| ES2019 | `Array.prototype.flat` / `flatMap` | §23.1.3.11 | `FlattenIntoArray` | — |
| ES2019 | `Object.fromEntries` | §20.1.2.4 | `AddEntriesFromIterable` | — |
| ES2020 | `BigInt` | §21.2 | `BigIntAdd`, `NumberToBigInt` | `BigInt` (heap object) |
| ES2020 | `globalThis` | §19.1 | `[[GlobalThisValue]]` Realm 槽位 | `GlobalProxy` |
| ES2020 | 可选链 `?.` | §13.5.6 | `ChainEvaluation`, `IsNullOrUndefined` | — |
| ES2020 | 空值合并 `??` | §13.13 | `IsNullOrUndefined` 短路 | — |
| ES2020 | `Promise.allSettled` | §27.2.4.5 | `PerformPromiseAllSettled` | — |
| ES2020 | 动态 `import()` | §16.2.2 | `HostLoadImportedModule`, `EvaluateModule` | `ModuleRecord` |
| ES2020 | `import.meta` | §16.2.3 | `HostGetImportMetaProperties` | — |
| ES2021 | `Promise.any` / `AggregateError` | §27.2.4.6 | `PerformPromiseAny` | `JSAggregateError` |
| ES2021 | `String.prototype.replaceAll` | §22.1.3.18 | `StringIndexOf` 迭代 | — |
| ES2021 | 逻辑赋值 `&&=` `\|\|=` `??=` | §13.15 | 复合短路求值 | — |
| ES2021 | 数字分隔符 `_` | §12.9.3 | 词法层编译期消除 | — |
| ES2021 | `WeakRef` / `FinalizationRegistry` | §26.1 / §26.2 | `WeakRefDeref`, `CleanupFinalizationRegistry` | `WeakRef`, `FinalizationRegistry` |
| ES2022 | 顶层 `await` (Top-Level Await) | §16.2.1.1 | `ExecuteAsyncModule`, `TopLevelAwaitUnblockQueue` | `AsyncModuleRecord` |
| ES2022 | 私有字段 `#field` | §15.7.1 | `PrivateFieldAdd`, `PrivateGet`, `PrivateSet` | `Private Name Description Space` |
| ES2022 | `Array.prototype.at` | §23.1.3.2 | 负索引规范化 | — |
| ES2022 | `Object.hasOwn` | §20.1.2.7 | `HasOwnProperty` | — |
| ES2022 | `.cause` Error chaining | §20.5.2 | `InstallErrorCause` | — |
| ES2022 | Class Static Blocks | §15.7.2 | `ClassStaticBlockDefinitionEvaluation` | — |
| ES2023 | `Array.prototype.findLast` / `findLastIndex` | §23.1.3.13 | 逆向线性搜索 | — |
| ES2023 | `Array.prototype.toSorted` / `toReversed` / `with` | §23.1.3 | 不可变数组操作 (返回新数组) | — |
| ES2024 | `Promise.withResolvers` | §27.2.4.8 | `NewPromiseCapability` | — |
| ES2024 | `ArrayBuffer.prototype.resize` | §25.1.5 | `ResizableArrayBufferByteLength`, `BackingStore Resize` | `BackingStore` |
| ES2024 | `SharedArrayBuffer.prototype.grow` | §25.2.5 | `GrowSharedArrayBuffer` | `BackingStore` |
| ES2024 | `Atomics.waitAsync` | §25.4.11 | `DoWait` (async mode), `WaiterList` | `WaiterList`, `PromiseReactionJob` |
| ES2024 | Set 集合操作 (intersection 等) | §24.2.3 | `Set.prototype.intersection` 等 7 个方法 | — |
| ES2024 | `Object.groupBy` / `Map.groupBy` | §20.1.2 | `AddValueToKeyedGroup` | — |
| ES2025 | `RegExp.escape` | (Stage 4) | 元字符转义规范化 | — |
| ES2025 | `Iterator.prototype.*` (迭代器辅助方法) | (Stage 4) | `map`, `filter`, `take`, `drop`, `flatMap`, `reduce`, `toArray`, `forEach`, `some`, `every`, `find` | `IteratorHelper` |
| ES2026 | `Temporal` API | (Stage 3 终期) | `CreateTemporalDate`, `CalendarDateAdd`, `TimeZoneGetOffsetNanosecondsFor` | `JSTemporalPlainDate`, `JSTemporalZonedDateTime` |
| ES2026 | `Float16Array` | (Stage 4) | IEEE 754 half-precision 视图 | `Float16Array` TypedArray |

### 6.2 核心规范词条速查

| 规范词条 | 所属规范节 | 语义描述 |
|---|---|---|
| `Temporal Dead Zone` | §8.1.1.1.4 | `let`/`const` 绑定从块进入到初始化语句执行之间的 `uninitialized` 状态区间 |
| `Top-level await` | §16.2.1.1 | 模块顶层的 `await` 表达式, 使模块 Evaluate 返回 Promise, 阻塞依赖图中父模块的执行 |
| `Private Name Map` | §15.7.1 | 类实例内部持有的私有字段映射表, 以 Private Name 为键, 对外部反射 API 完全不透明 |
| `Atomics.waitAsync` | §25.4.11 | 在主线程以非阻塞方式等待 `SharedArrayBuffer` 条件变量, 返回 Promise |
| `Feature Detection` | — (工程模式) | 运行时探测特定 API 或语法是否可用, 区分 Parse 阶段 SyntaxError 与 Evaluate 阶段错误 |
| `BackingStore Resize` | §25.1.5 | `ArrayBuffer.resize()` 的底层操作: 在预留地址空间内就地调整 committed 物理页范围 |
| `EvaluateBody` | §15.2.3 | 函数/模块体的求值入口抽象操作 |
| `PromiseReactionJob` | §9.5.2 | 微任务队列中的 Promise 回调执行单元, 由 `TriggerPromiseReactions` 创建并入队 |
| `GetBindingValue` | §8.1.1.1.5 | 从 Environment Record 读取标识符绑定值, 含 `uninitialized` 检查 |
| `TriggerPromiseReactions` | §27.2.1.4 | 遍历 `[[PromiseReactions]]` 列表, 为每条记录创建 `PromiseReactionJob` 并入队微任务 |
| `IsNullOrUndefined` | §7.2.4 | 可选链 `?.` 和空值合并 `??` 使用的内部判断, 严格区别于 ToBoolean |
| `PrivateFieldAdd` | §7.3.28 | 构造时向实例的 Private Name Map 写入初始值 |
| `AsyncModuleRecord` | §16.2.1 | 含 Top-Level Await 的模块记录类型, Evaluate 返回 Promise |
| `WaiterList` | §25.4 | 引擎维护的 `SharedArrayBuffer` 等待者链表, 供 `Atomics.notify` 唤醒 |
| `ChainEvaluation` | §13.5.6 | 可选链 `?.` 的链式求值内部操作, 遇 `null`/`undefined` 立即短路返回 `undefined` |
| `CreateTemporalDate` | Temporal 规范 | 创建不可变 `Temporal.PlainDate` 实例的内部工厂操作 |
| `GrowSharedArrayBuffer` | §25.2.5 | `SharedArrayBuffer.grow()` 的底层扩容操作, 只增不减 |
| `CleanupFinalizationRegistry` | §26.2.3 | GC 回收注册对象后, 将清理回调入队的内部操作 |
| `HostGetImportMetaProperties` | §16.2.3 | 宿主环境注入 `import.meta` 属性的钩子操作 |

---

*文档基于 ECMA-262 规范及各 TC39 提案的公开文本编写. Temporal API 规范细节以 `tc39/proposal-temporal` 为准. Records & Tuples 以 `tc39/proposal-record-tuple` 为准. 规范版本截止 ES2026 确定特性及 Stage 3+ 前瞻提案.*
