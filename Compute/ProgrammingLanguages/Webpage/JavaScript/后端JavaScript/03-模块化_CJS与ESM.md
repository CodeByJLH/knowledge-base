# 第三章: 模块化与代码组织

> **《JavaScript 2025: 从零开始的现代指南》**
> 标准: ECMAScript 2025 (ES16) + Node.js CommonJS
> 严格模式: 所有代码示例默认运行于 `"use strict"` 环境。

---

## 目录

1. [模块化: 从脚本到工程](#1-模块化从脚本到工程)
2. [CommonJS (CJS): Node.js 的基石](#2-CommonJS(CJS)Node.js的基石)
3. [ES Modules (ESM): 现代标准的王道](#3-ESModules(ESM)现代标准的王道)
4. [模块的高级进阶 (ES2025)](#4-模块的高级进阶-es2025)
5. [双栖开发: CJS 与 ESM 的爱恨情仇](#5-CJS与ESM的爱恨情仇)
6. [代码风格与工程建议](#6-代码风格与工程建议)
7. [模块化全维度对比表](#7-模块化全维度对比表)

---

## 1. 模块化从脚本到工程

### 1.1 为什么要模块化

想象你正在构建一条现代化汽车流水线。如果所有工人、所有零件、所有工具都堆在同一个车间里, 结果会是什么？

**混乱。** JavaScript 的全局作用域污染问题, 与此如出一辙。

#### 灾难现场: 全局变量污染

```html
<!-- index.html -->
<!DOCTYPE html>
<html>
<head>
  <!-- 按顺序加载多个脚本, 它们共享同一个全局 window 对象 -->
  <script src="user.js"></script>
  <script src="payment.js"></script>
  <script src="analytics.js"></script>
</head>
<body></body>
</html>
```

```javascript
// user.js —— 负责用户模块
// 在全局作用域下定义变量, 挂载在 window 上
const API_BASE = "https://api.example.com/v1";   // 全局变量: API 基础地址
let currentUser = null;                            // 全局变量: 当前用户

function login(name) {
  currentUser = { name };
  console.log(`[user.js] 登录成功: ${currentUser.name}`);
}
```

```javascript
// payment.js —— 负责支付模块
// 噩梦开始: 这个模块的开发者不知道 user.js 已经定义了 API_BASE
const API_BASE = "https://payment.internal/v2";  // ❌ 意外覆盖了 user.js 的同名变量!
let currentUser = "anonymous";                    // ❌ 再次覆盖全局 currentUser!

function checkout(amount) {
  // 此时 window.currentUser 已经被改为字符串 "anonymous"
  // user.js 里的登录逻辑被静默破坏, 且不会抛出任何错误
  console.log(`[payment.js] 当前用户: ${currentUser}, 金额: ${amount}`);
}
```

```javascript
// analytics.js —— 负责埋点分析
// 尝试读取用户信息来上报日志
function track(event) {
  // 此时读到的 currentUser 是 "anonymous"(被 payment.js 污染), 
  // 而非 user.js 登录后的对象, 导致数据上报完全错误
  console.log(`[analytics.js] 上报事件: ${event}, 用户: ${currentUser}`);
}

// 假设用户已登录, 触发追踪
login("Alice");   // 登录成功: Alice
track("page_view"); // 实际输出: 上报事件: page_view, 用户: anonymous ← 数据错误!
```

这就是**全局变量污染**的真实危害: 变量被意外覆盖, 错误无声无息, 调试时间以天计。

#### 模块的解决方案: 独立作用域

模块系统的核心价值是: **每个文件都是一个独立的私有作用域**, 内部的变量、函数对外部完全不可见, 除非你主动 `export` (导出) 它们。

```
┌─────────────────────────────────────────────────────┐
│                    全局作用域 (Global)                 │
│                                                     │
│  ┌──────────────┐  ┌──────────────┐  ┌───────────┐  │
│  │   user.js    │  │ payment.js   │  │analytics  │  │
│  │  (模块作用域)  │  │  (模块作用域)  │  │  .js      │  │
│  │              │  │              │  │(模块作用域)│  │
│  │ API_BASE ✓   │  │ API_BASE ✓   │  │           │  │
│  │ currentUser✓ │  │ currentUser✓ │  │           │  │
│  │              │  │              │  │           │  │
│  └──────────────┘  └──────────────┘  └───────────┘  │
│       各自私有, 互不干扰, 通过 export/import 精确通信      │
└─────────────────────────────────────────────────────┘
```

---

### 1.2 模块化演进简史

| 时代 | 方案 | 核心问题 |
|---|---|---|
| **远古时代 (2000s)** | `<script>` 标签顺序加载 | 全局污染, 依赖顺序脆弱, 无法按需加载 |
| **过渡时代 (2010s)** | IIFE (立即执行函数) | 手动创建作用域, 不是真正的模块系统 |
| **Node.js 时代 (2009+)** | CommonJS (`require/module.exports`) | 同步加载, 为服务端设计, 不适合浏览器 |
| **浏览器异步时代** | AMD (`define/require`) | 异步加载, 语法繁琐, 已被历史淘汰 |
| **现代时代 (ES2015+)** | **ES Modules** (`import/export`) | 官方标准, 静态分析, 支持 Tree-shaking |

Note: *本章主要讲解 CommonJS 和 ES Modules 这两套在工程中真正存活下来的规范。*

---

## 2. CommonJS(CJS)Node.js的基石

### 2.1 认识 CommonJS

CommonJS 是 Node.js 诞生之初采纳的模块规范。它的设计哲学来自服务端: **同步加载**。当 `require()` 被调用时, 程序会**暂停执行**, 等文件被完整读取并执行完毕后, 才返回结果。

> Note: *CommonJS 主要存在于旧版 Node.js 项目、构建工具 (如 Webpack 4.x 的配置文件 `webpack.config.js`)、以及大量 npm 遗留包中。新项目应优先使用 ES Modules。*

---

### 2.2 导出机制: `module.exports` 与 `exports`

#### `module.exports`: 真正的导出对象

```javascript
// math-utils.js —— 角色: Provider (提供者)
// 这个文件是数学工具库, 负责向外暴露计算函数

// module 是一个特殊的内置对象, 代表当前模块本身
// module.exports 是该模块对外暴露的"出口", 初始值为 {}(空对象)

// 方式一: 逐个挂载属性(最常用、最清晰)
module.exports.add = function(a, b) {
  // 将 add 函数挂载到 module.exports 对象上
  return a + b;
};

module.exports.subtract = function(a, b) {
  // 将 subtract 函数挂载到 module.exports 对象上
  return a - b;
};

module.exports.PI = 3.14159265358979; // 挂载常量
```

```javascript
// math-class.js —— 角色: Provider (提供者)
// 演示方式二: 直接替换整个 module.exports

// 方式二: 直接将 module.exports 替换为一个新对象(适合导出单一类或对象)
module.exports = {
  // 使用对象字面量的简写方法语法
  multiply(a, b) {
    return a * b;
  },
  divide(a, b) {
    if (b === 0) throw new Error("除数不能为 0"); // 防御性编程
    return a / b;
  },
};
```

#### `exports`: `module.exports` 的快捷引用(有陷阱！)

```javascript
// exports-trap.js —— 角色: Provider (提供者)
// 演示 exports 变量的本质与陷阱

// exports 是 module.exports 的一个引用快捷方式, 等价于: 
// const exports = module.exports;
// 因此, 以下两种写法效果相同: 
exports.greet = function(name) {
  // ✅ 通过 exports 挂载属性, 有效。因为是修改同一个对象
  return `Hello, ${name}!`;
};

// ❌ 陷阱: 切勿对 exports 直接赋值！
// exports = { greet: ... };  ← 这会断开 exports 与 module.exports 的引用关系
// exports 变成一个局部变量, 模块实际导出的 module.exports 仍是空对象 {}
// 结果: Consumer 拿到的是 {}, 什么都没有

// ✅ 正确做法: 如需替换整个导出对象, 永远使用 module.exports
// module.exports = { greet: ... };
```

---

### 2.3 导入机制: `require()` 的同步加载

```javascript
// app.js —— 角色: Consumer (消费者)
// 这是应用入口, 负责消费其他模块提供的能力

// require() 是 Node.js 内置的同步加载函数
// 它会: 1) 找到目标文件, 2) 执行该文件, 3) 返回其 module.exports 对象
const mathUtils = require("./math-utils"); // 路径必须以 ./ 或 ../ 开头(相对路径)
const mathClass = require("./math-class"); // 加载 math-class.js

// 解构赋值: 直接从返回的对象中提取所需函数(更简洁)
const { add, subtract, PI } = require("./math-utils");

// 使用导入的函数
console.log(mathUtils.add(10, 5));      // 输出: 15(通过完整对象访问)
console.log(add(10, 5));               // 输出: 15(通过解构访问, 等效)
console.log(subtract(10, 5));          // 输出: 5
console.log(PI);                       // 输出: 3.14159265358979

console.log(mathClass.multiply(4, 3)); // 输出: 12
console.log(mathClass.divide(10, 2));  // 输出: 5

// require() 的缓存机制: 同一个文件被 require 多次, 只会执行一次
// Node.js 会将第一次的执行结果缓存, 后续 require 直接返回缓存
const mathUtils2 = require("./math-utils");
console.log(mathUtils === mathUtils2); // 输出: true(是同一个对象引用)
```

#### `require()` 的加载时序: 运行时动态加载

```javascript
// dynamic-require.js —— 角色: Consumer (消费者)
// 演示 CommonJS require() 可以在任意位置调用的特性

function loadModule(condition) {
  if (condition) {
    // require() 可以写在 if 块、函数内部——它是运行时才执行的普通函数调用
    // 这在 ESM 的静态 import 中是严格禁止的
    const utils = require("./math-utils");
    return utils.add(1, 2);
  }
  return null;
}

console.log(loadModule(true));  // 输出: 3
console.log(loadModule(false)); // 输出: null
```

---

## 3. ESModules(ESM)现代标准的王道

ES Modules 是 ECMAScript 官方模块系统, 从 ES2015 (ES6) 引入, 是**浏览器和现代 Node.js 的首选**。

ESM 的核心设计哲学: **编译时静态分析**。`import` 声明在代码执行前就被 JavaScript 引擎完整解析, 这是实现 Tree-shaking (摇树优化) 的前提。

> Note: *ESM 文件自动开启严格模式, 无需手动声明 `"use strict"`。*

---

### 3.1 具名导出 (Named Export)

具名导出允许一个模块导出**多个**有明确名字的绑定, 是工程中最推荐的方式。

#### 基础具名导出

```javascript
// string-utils.js —— 角色: Provider (提供者)
// 字符串工具库, 演示多种具名导出语法

// 语法一: 在声明前直接加 export 关键字(行内导出)
export const VERSION = "2.0.0"; // 导出一个常量

export function capitalize(str) {
  // 将字符串首字母大写, 其余小写
  if (typeof str !== "string") throw new TypeError("参数必须是字符串");
  return str.charAt(0).toUpperCase() + str.slice(1).toLowerCase();
}

export function truncate(str, maxLen = 50) {
  // 超出长度时截断并追加省略号
  return str.length > maxLen ? `${str.slice(0, maxLen)}...` : str;
}

// 语法二: 在文件末尾统一声明导出列表(推荐, 可读性强, 一眼看清模块的公开 API)
// 注意: 此处的 { } 不是对象字面量, 而是 export 语法中的"导出列表"
// export { capitalize, truncate, VERSION }; // 效果与上面行内导出等价
```

#### 使用 `as` 关键字重命名导出

```javascript
// format-utils.js —— 角色: Provider (提供者)
// 演示导出时使用 as 重命名, 用于解决命名冲突或提供更友好的公开 API 名称

function _internalFormat(value) {
  // 内部实现函数, 名称前缀 _ 表示"私有"惯例
  return String(value).padStart(10, " ");
}

function formatCurrency(amount, currency = "USD") {
  // 将数字格式化为货币字符串
  return new Intl.NumberFormat("en-US", { style: "currency", currency }).format(amount);
}

// 使用 as 重命名: 将内部的 _internalFormat 以更友好的名称 padValue 对外暴露
// 这样外部使用者看不到内部实现细节, 只知道公开 API 是 padValue
export { _internalFormat as padValue, formatCurrency };
```

```javascript
// main.js —— 角色: Consumer (消费者)
// 演示具名导入及导入时重命名

// 从 string-utils.js 导入具名绑定
import { capitalize, truncate, VERSION } from "./string-utils.js";
// Note: 浏览器和 Node.js (ESM 模式) 都要求写完整文件扩展名 .js

// 导入时使用 as 重命名: 避免与当前文件中的同名变量冲突
import { padValue as pad, formatCurrency } from "./format-utils.js";

console.log(VERSION);                        // 输出: 2.0.0
console.log(capitalize("hello world"));      // 输出: Hello world
console.log(truncate("这是一段很长的文字...", 10)); // 输出: 这是一段很长的文...
console.log(pad(42));                        // 输出: "        42"(10位宽右对齐)
console.log(formatCurrency(1234.5));         // 输出: $1,234.50
```

---

### 3.2 默认导出 (Default Export)

每个模块**只能有一个**默认导出, 通常用于导出模块的"主角"——一个类、一个函数或一个配置对象。

```javascript
// user-service.js —— 角色: Provider (提供者)
// 演示默认导出, 此模块的"主角"是 UserService 类

class UserService {
  // 构造函数初始化内部用户存储
  constructor() {
    this._users = new Map(); // 使用 Map 存储用户数据, key 为 id
  }

  // 创建新用户
  create(id, name) {
    if (this._users.has(id)) throw new Error(`用户 ${id} 已存在`);
    this._users.set(id, { id, name, createdAt: new Date() });
    return this._users.get(id);
  }

  // 根据 id 查找用户
  findById(id) {
    return this._users.get(id) ?? null; // 使用空值合并运算符, 未找到返回 null
  }
}

// export default 语法: 将 UserService 类设为本模块的默认导出
// 每个文件只能有一个 export default
export default UserService;
```

```javascript
// app.js —— 角色: Consumer (消费者)
// 演示默认导入语法

// 导入默认导出时, 花括号 {} 是不需要的
// 导入的名称可以自由命名(不必与原文件中的名称相同)
import UserService from "./user-service.js";
// 等效于(但不常见): 
// import MyUserService from "./user-service.js"; // 也可以, 名字由你决定

const service = new UserService(); // 实例化类
const alice = service.create("u001", "Alice");
console.log(alice);          // 输出: { id: 'u001', name: 'Alice', createdAt: ... }
console.log(service.findById("u001")); // 输出: { id: 'u001', ... }
console.log(service.findById("u999")); // 输出: null
```

---

### 3.3 整体导入 (`import * as Namespace`)

当你需要导入一个模块的**所有**具名导出, 并将它们统一放在一个命名空间对象下时, 使用整体导入。

```javascript
// validators.js —— 角色: Provider (提供者)
// 表单验证工具库, 导出多个验证函数

export function isEmail(value) {
  // 使用正则表达式验证电子邮件格式
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value);
}

export function isPhoneNumber(value) {
  // 验证中国大陆手机号格式(11位, 1开头)
  return /^1[3-9]\d{9}$/.test(value);
}

export function isNotEmpty(value) {
  // 验证字符串是否非空(去除首尾空格后)
  return typeof value === "string" && value.trim().length > 0;
}

export const RULES = {
  // 预设规则常量, 供外部使用
  MIN_PASSWORD_LENGTH: 8,
  MAX_USERNAME_LENGTH: 20,
};
```

```javascript
// form-handler.js —— 角色: Consumer (消费者)
// 演示整体导入: 将 validators.js 的所有导出聚合到一个命名空间

// import * as 语法: 将 validators.js 的所有具名导出
// 收集到一个名为 Validators 的对象(命名空间)中
import * as Validators from "./validators.js";

// 通过命名空间对象访问各个导出
console.log(Validators.isEmail("user@example.com"));  // 输出: true
console.log(Validators.isPhoneNumber("13800138000")); // 输出: true
console.log(Validators.isNotEmpty("  "));             // 输出: false
console.log(Validators.RULES.MIN_PASSWORD_LENGTH);    // 输出: 8

// 使用场景: 当一个模块导出大量方法, 且你需要全部使用时, 
// 命名空间方式可以避免大量的具名导入, 同时保持代码来源清晰
```

---

### 3.4 聚合导出 (`export ... from ...`): 构建"中转站"模块

在大型项目中, 我们通常用一个 `index.js` 作为模块的公开入口, 统一聚合子模块的导出, 这个模式称为**"桶文件" (Barrel File)**。

```
src/
├── utils/
│   ├── string-utils.js   ← 子模块
│   ├── math-utils.js     ← 子模块
│   ├── validators.js     ← 子模块
│   └── index.js          ← 中转站/桶文件(公开入口)
└── main.js
```

```javascript
// utils/index.js —— 角色: 中转站 (Aggregator)
// 这个文件是 utils 目录的"公开 API 清单"
// 它聚合所有子模块的导出, 为外部提供统一的导入入口

// 语法: export { 具名绑定 } from "来源模块"
// 这是 import + export 的简写, 当前文件本身无法访问这些绑定
export { capitalize, truncate, VERSION } from "./string-utils.js";
export { add, subtract, PI } from "./math-utils.js";   // 从 math-utils 聚合

// 重命名后再导出, 避免命名冲突或提供更明确的语义
export { isEmail as validateEmail } from "./validators.js";

// 导出默认导出: 使用特殊语法
// export { default as UserService } from "./user-service.js";
// 或者(将某个具名成员设为本聚合模块的默认导出)
// export { default } from "./user-service.js";

// 聚合整个模块的所有具名导出(谨慎使用, 可能引入不必要的导出)
export * from "./validators.js"; // 将 validators.js 的所有具名导出透传出去
```

```javascript
// main.js —— 角色: Consumer (消费者)
// 演示通过"中转站"进行简洁导入

// ✅ 使用中转站: 只需一条 import 语句, 无需关心内部文件结构
import { capitalize, add, validateEmail, isPhoneNumber } from "./utils/index.js";

// ❌ 如果没有中转站, 需要写多条繁琐的导入语句: 
// import { capitalize } from "./utils/string-utils.js";
// import { add } from "./utils/math-utils.js";
// import { isEmail as validateEmail } from "./utils/validators.js";

console.log(capitalize("hello")); // 输出: Hello
console.log(add(3, 4));          // 输出: 7
console.log(validateEmail("test@example.com")); // 输出: true
```

---

### 3.5 活绑定 (Live Bindings): 核心考点

这是 ESM 与 CommonJS **最根本的行为差异**, 也是面试高频考点。

**ESM 导出的是值的"引用" (Live Binding), 不是值的拷贝。**

当模块内部修改了一个导出变量, 所有导入了该变量的模块会**即时感知到变化**, 读取到最新的值。

```javascript
// counter.js —— 角色: Provider (提供者)
// 演示活绑定: 导出一个会随时间变化的值

// 导出 count 变量和一个修改它的函数
export let count = 0; // 具名导出一个可变变量

export function increment() {
  count += 1; // 直接修改模块内的 count 变量
  console.log(`[counter.js] count 内部更新为: ${count}`);
}

export function reset() {
  count = 0; // 重置 count
}
```

```javascript
// observer-a.js —— 角色: Consumer (消费者 A)
// 演示导入方(Consumer)如何感知到 Provider 的内部变化

import { count, increment } from "./counter.js";

// 在模块加载时读取 count(此时为 0)
console.log(`[A] 初始 count: ${count}`); // 输出: [A] 初始 count: 0

// 调用 increment 修改 counter.js 内部的 count
increment(); // [counter.js] count 内部更新为: 1

// 活绑定的神奇之处: count 在 observer-a.js 中不是一个被拷贝的 0
// 而是一个指向 counter.js 中 count 变量的"实时引用"
// 当 counter.js 内部修改后, 这里读到的也是最新值
console.log(`[A] increment 后 count: ${count}`); // 输出: [A] increment 后 count: 1
```

```javascript
// observer-b.js —— 角色: Consumer (消费者 B)
// 演示多个 Consumer 共享同一个活绑定

import { count, increment, reset } from "./counter.js";

increment(); // [counter.js] count 内部更新为: 2
increment(); // [counter.js] count 内部更新为: 3

console.log(`[B] 两次 increment 后 count: ${count}`); // 输出: 3

reset(); // 重置

console.log(`[B] reset 后 count: ${count}`); // 输出: 0
```

```javascript
// main.js —— 角色: 主程序 (Main Orchestrator)
// 演示活绑定的跨模块一致性

// 注意: observer-a.js 和 observer-b.js 都 import 了 counter.js
// 但 counter.js 只会被执行一次(模块缓存), 所有模块共享同一个 count 实例
import "./observer-a.js"; // 执行 observer-a.js(会调用一次 increment)
import "./observer-b.js"; // 执行 observer-b.js(会调用两次 increment, 再 reset)
import { count } from "./counter.js";

// main.js 读到的 count 也是最新的活绑定值
console.log(`[main] 最终 count: ${count}`); // 输出: 0(因为 observer-b 最后执行了 reset)
```

#### 与 CommonJS 的对比

```javascript
// cjs-counter.js —— CJS 版本对比
// CommonJS 导出的是值的拷贝, 而非实时引用

let count = 0;

function increment() {
  count += 1; // 修改的是模块内部变量
}

// module.exports 是在调用 require() 时生成的一个对象快照
// 其中 count: 0 是值的拷贝
module.exports = { count, increment };
```

```javascript
// cjs-main.js —— 演示 CJS 的值拷贝特性
const { count, increment } = require("./cjs-counter");

console.log(count); // 输出: 0
increment();        // 修改了 cjs-counter.js 内部的 count

// ❌ 此处 count 仍为 0！
// 因为解构赋值已经将 0 这个原始值拷贝给了本地变量 count
// 本地的 count 和 cjs-counter.js 内部的 count 已经断开联系
console.log(count); // 输出: 0(不是 1！这是 CJS 值拷贝的体现)
```

---

## 4. 模块的高级进阶 (ES2025)

### 4.1 动态导入 (`import()`): 按需加载

静态 `import` 语句必须写在模块顶层, 在编译时确定。而动态导入 `import()` 是一个**返回 Promise 的函数**, 可以在运行时的任意位置调用, 实现**按需加载 (Lazy Loading)**。

这是现代单页应用 (SPA) 实现**路由懒加载**的核心机制。

```javascript
// router.js —— 角色: SPA 路由器 (Route Manager)
// 演示如何用动态导入实现路由懒加载, 优化首屏加载性能

// 路由配置表: 将路由路径映射到模块加载函数
// 注意: 这里的 () => import(...) 是一个"工厂函数", 不会立即执行
// 只有当用户访问对应路由时, 对应的 import() 才会被调用
const routes = {
  "/":        () => import("./pages/home-page.js"),      // 首页
  "/about":   () => import("./pages/about-page.js"),     // 关于页
  "/profile": () => import("./pages/profile-page.js"),   // 个人中心(仅登录后需要)
  "/dashboard": () => import("./pages/dashboard-page.js"), // 仪表盘(数据密集型页面)
};

// 路由导航函数: 根据路径动态加载对应页面模块
async function navigateTo(path) {
  // 查找路由表中是否有对应的加载函数
  const loadPage = routes[path];

  if (!loadPage) {
    console.error(`[Router] 404 - 路由未找到: ${path}`);
    return;
  }

  console.log(`[Router] 开始加载路由: ${path}...`);

  // import() 返回一个 Promise, 解析为该模块的"模块命名空间对象"
  // 具名导出通过属性名访问, 默认导出通过 .default 访问
  const module = await loadPage();

  // 假设每个页面模块都有一个默认导出的 render 函数
  if (typeof module.default?.render === "function") {
    module.default.render(); // 调用页面渲染函数
  }

  console.log(`[Router] 路由 ${path} 加载并渲染完成`);
}

// 模拟用户点击导航链接
navigateTo("/");        // 立即加载首页
navigateTo("/dashboard"); // 仅在需要时才加载数据密集型的仪表盘模块
```

```javascript
// pages/home-page.js —— 角色: 懒加载页面模块 (Lazy Page)
// 这个文件只在用户访问 "/" 路由时才会被下载和执行

// 模块级别的初始化只在首次加载时执行一次
console.log("[HomePage] 模块已加载(首次访问时才执行此行)");

// 默认导出页面对象
export default {
  render() {
    console.log("[HomePage] 渲染首页内容");
    // 实际场景: 操作 DOM, 挂载 Vue/React 组件等
  },
};
```

#### 动态导入 + Promise.all(): 并行懒加载

```javascript
// parallel-loader.js —— 角色: 并行资源加载器
// 演示如何并行加载多个模块, 而非串行等待

async function loadAllDependencies() {
  console.log("[Loader] 开始并行加载所有依赖模块...");

  // Promise.all() 并行发起多个动态导入, 总等待时间 = 最慢的那个
  // 而非串行 await 的 时间相加
  const [mathModule, stringModule, validatorsModule] = await Promise.all([
    import("./utils/math-utils.js"),
    import("./utils/string-utils.js"),
    import("./validators.js"),
  ]);

  // 访问每个模块的具名导出
  console.log(mathModule.add(1, 2));          // 输出: 3
  console.log(stringModule.capitalize("hi")); // 输出: Hi
  console.log(validatorsModule.isEmail("a@b.com")); // 输出: true
}

loadAllDependencies();
```

---

### 4.2 顶层 Await (Top-Level Await)

ES2022 引入, 允许在 ESM 模块的**最顶层**直接使用 `await`, 无需将代码包裹在 `async` 函数中。

```javascript
// config-loader.js —— 角色: Provider (异步配置提供者)
// 演示顶层 await 的实际应用: 模块在导出前先完成异步初始化

// 在模块顶层直接 await 一个异步操作
// 当其他模块 import 这个文件时, 会等待这里的 await 完成后才继续
const response = await fetch("https://api.example.com/config"); // 异步获取远程配置

if (!response.ok) {
  // 如果请求失败, 抛出错误。这将导致依赖此模块的 import 也失败
  throw new Error(`[config-loader] 配置加载失败: ${response.status}`);
}

const config = await response.json(); // 将响应体解析为 JSON 对象

// 将已加载的配置作为具名导出暴露出去
// 外部模块拿到的 appConfig 是已经完全初始化好的值, 无需额外的加载状态判断
export const appConfig = config;
export const apiBaseUrl = config.apiBaseUrl ?? "https://default.api.com";
export const featureFlags = config.featureFlags ?? {};

console.log("[config-loader] 配置加载完成, 模块就绪");
```

```javascript
// app.js —— 角色: Consumer (消费者)
// 演示消费一个使用了顶层 await 的模块

// 当执行这条 import 时, JavaScript 引擎会等待 config-loader.js
// 中所有的顶层 await 全部完成后, 才继续执行 app.js 中的后续代码
import { appConfig, apiBaseUrl, featureFlags } from "./config-loader.js";

// 到达这里时, 可以保证 appConfig 已经是完整的配置对象, 而非 undefined 或 Promise
console.log(`[app.js] API 基础地址: ${apiBaseUrl}`);
console.log(`[app.js] 功能开关:`, featureFlags);
```

> Note: *顶层 await 会阻塞当前模块的依赖方加载, 应谨慎使用在关键路径上。不建议在被大量模块依赖的基础库中使用。*

---

### 4.3 模块元数据: `import.meta`

`import.meta` 是一个特殊对象, 包含当前模块自身的元信息。最常用的属性是 `import.meta.url`。

```javascript
// module-info.js —— 角色: 自我感知的模块
// 演示 import.meta.url 的实际应用场景

// import.meta.url 是一个字符串, 代表当前模块文件的完整 URL
// 在浏览器中形如: file:///Users/alice/project/src/module-info.js
// 在 Node.js ESM 中也同样可用
console.log(`[module-info] 当前模块 URL: ${import.meta.url}`);

// 实际应用场景一: 在 Node.js ESM 中重建 __dirname 和 __filename(CJS 中存在, ESM 中移除了)
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";

// 将 file:// URL 转换为文件系统路径
const __filename = fileURLToPath(import.meta.url);  // 当前文件的绝对路径
const __dirname = dirname(__filename);               // 当前文件所在目录的绝对路径

// 使用 __dirname 构建相对于当前文件的路径(避免硬编码绝对路径)
const dataFilePath = join(__dirname, "data", "config.json");
console.log(`[module-info] 数据文件路径: ${dataFilePath}`);

// 实际应用场景二: 检测模块是否是直接执行的入口文件(类似 Python 的 if __name__ == '__main__')
// process.argv[1] 是 Node.js 执行的入口文件路径
if (process.argv[1] === __filename) {
  console.log("[module-info] 当前文件作为主入口直接运行");
  // 在此处执行仅作为入口时才需要的初始化逻辑
}
```

---

## 5. CJS与ESM的爱恨情仇

### 5.1 深度对比

| 特性 | CommonJS (CJS) | ES Modules (ESM) |
|---|---|---|
| **加载时机** | 运行时 (Runtime), 按需同步加载 | 编译时 (Compile-time), 静态分析 |
| **加载方式** | 同步阻塞 | 异步(浏览器天然支持并行加载) |
| **导出值特性** | **值的拷贝** (快照) | **活绑定** (实时引用) |
| **`this` 指向(顶层)** | `module.exports` 对象 | `undefined` |
| **动态导入路径** | ✅ 支持 (`require(variable)`) | ❌ 静态导入不支持；需用 `import()` |
| **Tree-shaking** | ❌ 不支持(运行时无法静态分析) | ✅ 原生支持 |
| **严格模式** | ❌ 需显式声明 | ✅ 自动开启 |
| **Node.js 文件扩展名** | `.js` / `.cjs` | `.mjs` / `.js` (需配置) |
| **浏览器原生支持** | ❌ 不支持 | ✅ `<script type="module">` |
| **顶层 `__dirname`** | ✅ 内置可用 | ❌ 需用 `import.meta.url` 重建 |

---

### 5.2 互操作性: 在 Node.js 中共存

#### 方案一: 文件扩展名区分(最明确)

```
project/
├── legacy-module.cjs    ← 强制使用 CJS(无论 package.json 怎么配置)
├── modern-module.mjs    ← 强制使用 ESM(无论 package.json 怎么配置)
└── package.json
```

```javascript
// legacy-module.cjs —— 角色: CJS 遗留模块
// .cjs 扩展名明确告诉 Node.js: 始终将此文件作为 CommonJS 处理

const oldHelper = require("./another-legacy-util.cjs"); // CJS require

module.exports = {
  legacyFunction() {
    return "[legacy] 来自 CJS 的旧功能";
  },
};
```

```javascript
// modern-module.mjs —— 角色: ESM 现代模块
// .mjs 扩展名明确告诉 Node.js: 始终将此文件作为 ES Module 处理

export const modernFunction = () => "[modern] 来自 ESM 的新功能";
```

#### 方案二: `package.json` 的 `"type"` 字段(推荐新项目)

```json
// package.json —— 项目配置文件
{
  "name": "my-project",
  "version": "1.0.0",
  "type": "module",
  // "type": "module" 声明后: 
  // - 所有 .js 文件默认按 ESM 处理
  // - 需要 CJS 的文件必须显式使用 .cjs 扩展名

  // 对于同时发布 CJS 和 ESM 版本的 npm 包, 使用 exports 字段: 
  "exports": {
    ".": {
      "import": "./dist/index.mjs",   // ESM 消费者走这个文件
      "require": "./dist/index.cjs"   // CJS 消费者走这个文件
    }
  }
}
```

#### 在 ESM 中加载 CJS 模块

```javascript
// esm-loads-cjs.mjs —— 角色: Consumer (ESM 消费者)
// ESM 可以通过 import 加载 CJS 模块, 但有限制

// CJS 的整个 module.exports 对象会被当作 ESM 的"默认导出"来处理
import cjsModule from "./legacy-module.cjs";

// 只能获取默认导出(整个 module.exports 对象)
console.log(cjsModule.legacyFunction()); // ✅ 有效

// ❌ 无法像这样对 CJS 模块进行具名导入(存在限制, Node.js 版本相关)
// import { legacyFunction } from "./legacy-module.cjs"; // 可能报错
```

#### 在 CJS 中加载 ESM 模块

```javascript
// cjs-loads-esm.cjs —— 角色: Consumer (CJS 消费者)
// CJS 无法用 require() 同步加载 ESM 模块
// 因为 ESM 是异步加载的, 与 require() 的同步模型不兼容

// ❌ 这样写会抛出 ERR_REQUIRE_ESM 错误
// const { modernFunction } = require("./modern-module.mjs");

// ✅ 必须使用动态 import() 并在异步上下文中处理
async function loadESMModule() {
  // 动态 import() 返回 Promise, 在 CJS 中这是加载 ESM 的唯一途径
  const esmModule = await import("./modern-module.mjs");
  console.log(esmModule.modernFunction()); // 输出: [modern] 来自 ESM 的新功能
}

loadESMModule();
```

> Note: *Node.js 22+ 在某些场景下已支持 `require()` 加载 ESM, 但这仍是实验性功能, 生产环境中应使用动态 `import()` 作为正式方案。*

---

## 6. 代码风格与工程建议

### 6.1 文件命名规范

| 场景 | 推荐命名风格 | 示例 | 原因 |
|---|---|---|---|
| 工具函数模块 | `kebab-case` (小写连字符) | `string-utils.js`, `api-client.js` | 与 npm 包名风格统一, 跨操作系统兼容 |
| React/Vue 组件 | `PascalCase` (大写驼峰) | `UserProfile.jsx`, `AppHeader.vue` | 与组件类/函数名保持一致, 工具链(如 ESLint)依赖此约定 |
| 常量配置文件 | `kebab-case` | `app-config.js`, `api-endpoints.js` | 同工具函数模块 |
| 测试文件 | `[原文件名].test.js` 或 `[原文件名].spec.js` | `math-utils.test.js` | 测试框架(Jest, Vitest)的默认识别约定 |
| 中转站文件 | `index.js` | `utils/index.js` | 允许 `import from './utils'` 的简短导入路径 |

---

### 6.2 循环依赖: 危险的设计陷阱

**循环依赖**指模块 A 导入模块 B, 同时模块 B 也导入模块 A, 形成一个闭环。这会导致某些导入值在首次使用时为 `undefined`。

#### 问题复现

```javascript
// a.js —— 角色: 有循环依赖问题的模块 A
import { getB } from "./b.js"; // A 依赖 B

export function getA() {
  return "Value from A";
}

export function callB() {
  // 在模块初始化完成前, getB 可能是 undefined
  // 因为当 a.js 正在初始化时, b.js 开始加载, b.js 又 import a.js, 
  // 此时 a.js 的导出尚未完全建立
  const result = getB(); // ⚠️ 潜在的 undefined 错误
  console.log(`[a.js] 从 B 获取到: ${result}`);
}
```

```javascript
// b.js —— 角色: 有循环依赖问题的模块 B
import { getA } from "./a.js"; // B 依赖 A, 形成循环: A → B → A

export function getB() {
  return "Value from B";
}

export function callA() {
  // 同样的问题: getA 在某些加载顺序下可能为 undefined
  const result = getA(); // ⚠️ 潜在的 undefined 错误
  console.log(`[b.js] 从 A 获取到: ${result}`);
}
```

```javascript
// main.js —— 触发循环依赖的入口
import { callB } from "./a.js";
// 执行时可能得到 TypeError: getB is not a function
// 或者得到 undefined, 取决于模块的初始化顺序
callB();
```

#### 重构方案: 提取共享依赖到第三个模块

```
重构前(循环依赖):          重构后(依赖倒置):
                             
  A ←→ B (循环)               C (共享工具)
                              ↑         ↑
                              A         B (A, B 都依赖 C, 但 A 和 B 互不依赖)
```

```javascript
// shared-utils.js —— 角色: 新增的共享模块 (被依赖方)
// 将 A 和 B 共同需要的逻辑提取到这里, 打破循环

export function sharedHelper(source) {
  // 不依赖任何其他业务模块
  return `[shared] ${source} 的共享处理结果`;
}
```

```javascript
// a-refactored.js —— 角色: 重构后的模块 A
import { sharedHelper } from "./shared-utils.js"; // ✅ A 依赖 C(共享模块)

export function getA() {
  return "Value from A";
}

export function callHelper() {
  // 调用共享工具, 不再直接依赖 B
  return sharedHelper("A");
}
```

```javascript
// b-refactored.js —— 角色: 重构后的模块 B
import { sharedHelper } from "./shared-utils.js"; // ✅ B 依赖 C(共享模块)

export function getB() {
  return "Value from B";
}

export function callHelper() {
  // 调用共享工具, 不再直接依赖 A
  return sharedHelper("B");
}
```

> Note: *循环依赖的出现往往意味着模块的职责边界设计有问题。重构时应优先考虑将两个模块共同依赖的逻辑提取到独立的第三方模块中(依赖倒置原则)。*

---

### 安全/安全提示

1. **动态导入路径注入**: 切勿将不受信任的用户输入直接拼接进 `import()` 的路径中。攻击者可能通过路径遍历(如 `../../etc/passwd`)加载恶意模块。
   ```javascript
   // ❌ 危险: 用户输入控制模块路径
   const pageName = getUserInput(); // 可能是 "../../secret-module"
   const module = await import(`./pages/${pageName}.js`); // 路径遍历漏洞!
   
   // ✅ 安全: 使用白名单验证
   const ALLOWED_PAGES = new Set(["home", "about", "profile"]);
   if (!ALLOWED_PAGES.has(pageName)) throw new Error("非法页面名称");
   const module = await import(`./pages/${pageName}.js`);
   ```

2. **`import.meta.url` 保护**: 不要将 `import.meta.url` 的值暴露给客户端或日志, 它可能泄露服务器文件系统的目录结构。

3. **依赖完整性 (`package-lock.json` / `integrity` 字段)**: 生产环境始终提交锁文件, 配合 `npm ci` 使用, 防止供应链攻击(依赖包被篡改)。

---

## 7. 模块化全维度对比表

### 表一: 具名导出 vs 默认导出

| 维度 | 具名导出 (`export const foo = ...`) | 默认导出 (`export default ...`) |
|---|---|---|
| **每模块数量** | 无限制, 可导出多个 | 唯一, 每个文件仅一个 |
| **导入时重命名** | 需显式使用 `as`: `import { foo as f }` | 直接自由命名: `import anything` |
| **重构友好度** | ✅ 极高: 重命名导出名称时, IDE 可全局追踪引用 | ⚠️ 低: 导入名由使用方自定义, 无法统一追踪 |
| **编辑器自动补全** | ✅ 原生支持: 输入 `import {` 后自动提示 | ⚠️ 依赖工具: 需要工具猜测默认导出的名称 |
| **Tree-shaking 效果** | ✅ 精准: 未使用的具名导出会被移除 | ✅ 支持: 但整个默认导出的内容作为整体分析 |
| **适用场景** | 工具函数库、常量集合、多功能模块 | 单一类、单一组件(如 React 组件文件) |
| **工程建议** | ⭐ **优先推荐**(尤其是库开发) | 谨慎使用, 适合"一文件一主角"的组件模式 |

---

### 表二: CommonJS vs ESM (具名) vs ESM (默认) 综合对比

| 维度 | CommonJS | ESM 具名导出 | ESM 默认导出 |
|---|---|---|---|
| **标准来源** | Node.js 社区规范 | ECMAScript 官方标准 | ECMAScript 官方标准 |
| **加载机制** | 同步, 运行时 | 异步, 编译时静态分析 | 异步, 编译时静态分析 |
| **导出值特性** | 值的拷贝 (快照) | 活绑定 (实时引用) | 活绑定 (实时引用) |
| **Tree-shaking** | ❌ 不支持 | ✅ 原生支持, 最优 | ✅ 支持(粒度较粗) |
| **性能(首屏)** | ⚠️ 全量同步加载 | ✅ 支持并行加载 + 懒加载 | ✅ 支持并行加载 + 懒加载 |
| **编辑器自动补全** | ⚠️ 有限支持 | ✅ 最佳 | ⚠️ 依赖工具 |
| **语法灵活性** | 高(可在任意位置 require) | 低(顶层静态声明)| 低(顶层静态声明) |
| **严格模式** | 手动声明 | 自动开启 | 自动开启 |
| **浏览器原生运行** | ❌ | ✅ | ✅ |
| **推荐使用场景** | 维护旧项目、工具链配置文件 | 新项目首选, 库开发 | 单组件文件, 单类文件 |
