# 第一章: JavaScript 启程

> **写在前面**: 本教程所有代码示例均默认运行于 `"use strict";` 严格模式环境下 (如 ES Module, Class Body 等), 除非示例本身需要显式声明。代码风格严格遵循 **ECMAScript 2025 (ES16)** 规范。

---

## 目录

1. [什么是 JavaScript?](#1-什么是 JavaScript?)
2. [JavaScript 的心脏: TC39 与 ECMAScript 2025](#2-JavaScript 的心脏: TC39 与 ECMAScript 2025)
3. [宿主环境 (Host Environment) 与引擎](#3-宿主环境 (Host Environment) 与引擎)
4. [严格模式 ("use strict"): 代码的护城河](4-严格模式 ("use strict"): 代码的护城河)
5. [第一个现代 JS 程序](5-第一个现代 JS 程序)
6. [附录: 权威资源与查询指南](#6-附录: 权威资源与查询指南)

---

## 1. 什么是 JavaScript?

如果你问一位 2010 年的开发者 "JavaScript 是什么", 他可能会说: "一门让网页按钮动起来的脚本语言。" 而在 2025 年, 这个答案已经严重过时了。

**JavaScript 今天的真实面貌是什么?**

把 JavaScript 想象成一座城市的基础设施网络。它最初只是一条连接浏览器与用户的小路, 但如今已扩展成覆盖整个数字世界的高速公路系统:

| 运行场景 | 技术代表 | 说明 |
|---|---|---|
| **浏览器前端** | React, Vue, Svelte | 构建用户界面的核心语言 |
| **服务器后端** | Node.js, Bun, Deno | 处理 API, 数据库, 文件系统 |
| **移动应用** | React Native, Expo | 跨平台原生 App |
| **桌面应用** | Electron, Tauri | VS Code 本身就是 JS 构建的 |
| **AI 集成** | Vercel AI SDK, LangChain.js | 调用 LLM, 构建 AI Agent |
| **边缘计算** | Cloudflare Workers | 在全球节点运行 JS 逻辑 |
| **WebAssembly 协作** | AssemblyScript, Emscripten | JS 作为 Wasm 的编排层 |

### 1.1 2025 年的生态地位

根据 Stack Overflow 开发者调查, JavaScript 已连续 **12 年以上**位居最流行编程语言榜首。更重要的是它的进化方向:

- **AI-Native 开发**: 现代 JS 运行时 (如 Bun) 内置对 AI 推理的原生支持, `fetch` API 已成为调用 LLM 的标准接口。
- **WebAssembly 的编排者**: 当计算密集型任务 (如图像处理, 物理引擎) 交给 Wasm 模块执行时, JavaScript 扮演着调度与通信的核心角色。
- **全栈同构**: 同一份 TypeScript/JavaScript 代码, 可在浏览器渲染 UI, 也可在服务器执行业务逻辑, 实现真正的代码复用。

> `Note`: *JavaScript 的核心魅力不仅是"到处能跑", 更是"一套思维模型贯穿全栈"。学好它, 你将拥有进入整个 Web 生态的万能钥匙。*

---

## 2. JavaScript 的心脏: TC39 与 ECMAScript 2025

### 2.1 语言与规范: ECMAScript 是什么?

很多初学者会混淆 "JavaScript" 和 "ECMAScript"。理解它们的关系至关重要:

- **ECMAScript (ES)**: 是由 [ECMA International](https://ecma-international.org/) 标准化组织发布的**语言规范书**。它定义了语法规则, 数据类型, 内置对象等核心语言特性。可以把它理解为 "语言的宪法"。
- **JavaScript**: 是各大厂商 (Google, Mozilla, Apple 等) **实现**这份规范的具体产物。就像不同国家依据同一部宪法制定本国法律一样, 各浏览器引擎基于 ECMAScript 规范实现了各自的 JavaScript 引擎。

```
ECMAScript 规范 (抽象定义)
        │
        ├──▶ V8 引擎 (Google Chrome / Node.js / Edge)
        ├──▶ SpiderMonkey (Mozilla Firefox)
        └──▶ JavaScriptCore (Apple Safari / Bun)
```

### 2.2 版本演进简史

| 版本 | 年份 | 里程碑意义 |
|---|---|---|
| ES3 | 1999 | 奠定了十余年的基础语法 |
| ES5 | 2009 | 引入严格模式, JSON 支持 |
| **ES6 / ES2015** | **2015** | **划时代革命**: `let/const`, 箭头函数, Class, Promise, Module |
| ES2017 | 2017 | `async/await` 异步编程的终极形态 |
| ES2020 | 2020 | 可选链 `?.`, 空值合并 `??`, BigInt |
| ES2022 | 2022 | 类字段, `at()`, `Object.hasOwn()` |
| ES2024 | 2024 | `Promise.withResolvers()`, `Object.groupBy()` |
| **ES2025 (ES16)** | **2025** | `Iterator Helpers`, `Import Attributes` 正式化, `Set` 集合运算 |

> `Note`: *从 ES2015 开始, ECMAScript 改为**每年发布一个版本**的节奏, 版本号即年份。这意味着 JavaScript 是一门持续进化且有明确路线图的现代语言。*

### 2.3 TC39: 语言的立法机构

**TC39** (Technical Committee 39) 是 ECMA International 下专门负责 ECMAScript 规范演进的技术委员会, 成员包括 Google, Mozilla, Apple, Microsoft, Meta 等顶级科技公司的工程师。

一个新语言特性从想法到正式标准, 必须经历严格的 **5 个阶段 (Stage 0 ~ 4)**:

```
  Stage 0 (Strawperson)  ──▶  初步想法, 非正式提案
        │
  Stage 1 (Proposal)     ──▶  委员会认可, 值得深入研究
        │
  Stage 2 (Draft)        ──▶  起草规范文本, API 基本稳定
        │
  Stage 3 (Candidate)    ──▶  规范完成, 等待实现者反馈 (浏览器开始实验性支持)
        │
  Stage 4 (Finished)     ──▶  两个主流引擎完成实现, 正式纳入下一版 ECMAScript
```

这套机制保证了 JavaScript 在**保持向后兼容**的同时进行自我革命。一旦某个特性进入 Stage 4, 它就将永远存在于语言中。这就是为什么你在 2025 年仍然可以运行 20 年前写的 JavaScript 代码。

> `Note`: *你可以在 [tc39/proposals](https://github.com/tc39/proposals) 仓库中实时追踪所有特性的演进状态, 这是了解语言未来走向的第一手资料。*

---

## 3. 宿主环境 (Host Environment) 与引擎

### 3.1 核心区分: 引擎 vs. 宿主环境

这是理解 JavaScript 运行机制最关键的一步。我们用一个类比来建立直觉:

> 把 **JavaScript 引擎**想象成一台**发动机**, 它只负责将 JS 代码"燃烧"成机器指令并执行。
> 把**宿主环境**想象成**整辆汽车**, 它为发动机提供燃油 (代码), 并决定发动机的能力边界 (可以调用哪些 API)。

**JavaScript 引擎 (Engine)**: 实现 ECMAScript 规范的核心运行时。它只"认识"语言本身定义的**原生对象 (Native Object)**, 例如 `Array`, `Promise`, `Map`, `Set`, `RegExp` 等。引擎对"浏览器"或"文件系统"一无所知。

**宿主环境 (Host Environment)**: 嵌入了 JS 引擎, 并在引擎之外额外提供了特定平台 API 的执行容器。这些额外提供的对象被称为**宿主对象 (Host Object)**, 例如浏览器提供的 `window`, `document`, `XMLHttpRequest`, Node.js 提供的 `fs`, `process`, `Buffer`。

```
┌──────────────────────────────────────────────────┐
│              宿主环境 (Host Environment)           │
│                                                  │
│   ┌─────────────────────────────────────────┐   │
│   │        JavaScript 引擎 (Engine)          │   │
│   │   (执行 ECMAScript 原生对象与语法规则)    │   │
│   │   Native: Array, Promise, Map, Set...   │   │
│   └─────────────────────────────────────────┘   │
│                                                  │
│   Host APIs: (宿主环境注入, 引擎本身不感知)        │
│   浏览器: window, document, fetch, DOM Events    │
│   Node.js: fs, http, process, crypto            │
│   Deno:    Deno.readFile, Deno.serve            │
└──────────────────────────────────────────────────┘
```

> `Note`: *`fetch` API 曾经是浏览器宿主对象, 但随着 Node.js v18+ 和 Deno 的推广, 它已成为多宿主环境的通用标准。这是语言生态成熟的体现。*

### 3.2 三大宿主环境生态

#### 浏览器端: 渲染引擎的三足鼎立

| 引擎 | 宿主浏览器 | 维护方 | 特点 |
|---|---|---|---|
| **V8** | Chrome, Edge, Opera | Google | 市占率最高, JIT 编译极致优化 |
| **SpiderMonkey** | Firefox | Mozilla | 最早的 JS 引擎, 对新规范支持激进 |
| **JavaScriptCore (JSC)** | Safari | Apple | WebKit 生态核心, 对 iOS 设备至关重要 |

#### 服务器/全栈端: 新旧势力的角逐

| 运行时 | 基于引擎 | 定位 | 核心优势 |
|---|---|---|---|
| **Node.js** | V8 | 工业级标准 | 生态最庞大 (npm), 企业级稳定性 |
| **Bun** | JavaScriptCore | 高性能挑战者 | 启动速度与执行效率远超 Node.js, 内置打包器与测试框架 |
| **Deno** | V8 | 安全优先 | 默认沙箱权限模型, 原生支持 TypeScript 与 Web 标准 API |

### 3.3 哲学: 一套语法, 多种 API

现在你可以理解 JavaScript 最深刻的设计哲学了:

**ECMAScript 规范定义了语言的"思维能力" (语法, 数据结构, 算法)。宿主环境决定了语言能"触达"的外部世界。**

- 在**浏览器**中, 宿主为 JS 注入了 DOM API, 于是它能操控页面元素。
- 在**Node.js**中, 宿主为 JS 注入了 `fs` 模块, 于是它能读写磁盘文件。
- 在**Cloudflare Workers**中, 宿主注入了 KV 存储 API, 于是 JS 代码能在全球边缘节点运行。

语言本身是统一的, 能力边界由宿主决定。这正是 "一套语言, 到处运行" 的核心实现机制。

---

## 4. 严格模式 ("use strict"): 代码的护城河

### 4.1 为什么严格模式在 2025 年是"基石"而非"选项"

JavaScript 在设计之初 (1995 年, 仅用 10 天完成) 为了追求易用性, 保留了大量"静默失败 (Silent Failure)" 的设计——当你写出错误的代码时, 引擎不会报错, 而是悄悄地用一种你意想不到的方式"帮你处理", 这会造成极难追踪的 Bug。

**ES5 (2009) 引入的 `"use strict"` 指令正是为了解决这个问题。** 它告诉引擎: "对我的代码进行严格检查, 禁止所有已知的危险行为, 并对任何违规立即抛出错误。"

在 2025 年, 严格模式不再需要你手动选择, 因为以下现代语法特性**默认启用严格模式**:

- **ES Modules (ESM)**: 所有使用 `import`/`export` 的模块文件。
- **Class**: 类体 (Class Body) 内部自动处于严格模式。
- **Bundler 工具链**: Vite, webpack, esbuild 等现代构建工具默认以严格模式处理代码。

> `Note`: *这意味着: 当你写现代 JavaScript 时, 你几乎无时无刻不在严格模式下。理解它不是学习负担, 而是理解现代 JS 代码为何工作的必要前提。*

### 4.2 一个关键演示: 静默失败 vs. 即时报错

下面的例子演示了严格模式最典型的保护场景——**意外创建全局变量**:

```javascript
// --- 场景一: 非严格模式 (危险!) ---
// 注意: 此代码块刻意展示旧模式的危险, 实际开发中永远不应出现此情况。

function calculateTotal() {
  // 错误: 忘记了使用 const 或 let 声明 total
  // 在非严格模式下, JS 引擎不会报错
  // 而是悄悄地在"全局作用域"上创建一个 total 变量
  total = 100;
}

calculateTotal();
// 预期: total 应该只存在于函数内部, 外部无法访问
// 实际结果: console.log(total) 会输出 100 ——它污染了全局命名空间!
// 在大型应用中, 这会导致极其隐蔽且难以复现的 Bug。
```

```javascript
// --- 场景二: 严格模式 (安全!) ---
"use strict"; // 显式开启严格模式 (在 ES Module 中这是自动的)

function calculateTotal() {
  // 同样的错误: 忘记声明 total
  total = 100; // 执行到此行时, 引擎立即抛出:
               // ReferenceError: total is not defined
               // 错误信息精准指向问题根源, 无处遁形。
}

calculateTotal();
// 结果: 程序立即崩溃并报错, 而不是带着 Bug 继续运行。
// 工程哲学: "快速失败 (Fail Fast)" 远优于"静默腐烂 (Fail Slowly)"。
```

### 4.3 为什么初学者应该直接跳过 `var`

`var` 是 ES5 之前声明变量的唯一方式, 它存在两个根本性缺陷:

| 特性 | `var` (旧) | `let` / `const` (现代) |
|---|---|---|
| **作用域** | 函数作用域 (Function Scope) | 块级作用域 (Block Scope) |
| **变量提升 (Hoisting)** | 声明被提升至函数顶部, 值为 `undefined`, 产生迷惑性行为 | 存在暂时性死区 (TDZ), 使用前访问会报错, 行为可预测 |
| **重复声明** | 同一作用域内允许重复声明, 静默覆盖 | 不允许重复声明, 严格报错 |
| **严格模式下** | 行为仍然怪异 | 完全符合直觉 |

> `Note`: *在现代代码库中, `var` 已被视为代码异味 (Code Smell)。ESLint 的 `no-var` 规则会直接标记其为错误。从第一天起就使用 `const` 和 `let`, 是对自己的尊重。*

### 4.4 严格模式如何辅助 V8 进行性能优化

严格模式不仅是"安全网", 它也为 JS 引擎的 **JIT (即时编译) 优化器**创造了有利条件:

1. **消除 `arguments` 对象的动态绑定**: 严格模式下 `arguments` 不再与形参动态关联, 引擎可对参数进行寄存器优化。
2. **禁止 `with` 语句**: `with` 会使作用域链在运行时动态变化, 导致 V8 无法在编译期确定变量的内存位置, 必须放弃所有优化。严格模式禁止了它。
3. **稳定的 `this` 语义**: 严格模式下, 普通函数调用的 `this` 为 `undefined` 而非全局对象, 引擎可以做出更精确的类型推断。

---

## 5. 第一个现代 JS 程序

下面这段代码是你与 JavaScript 的正式握手。它综合运用了本章讨论的所有核心理念, 并包含一个 **ES2024** 正式引入、**ES2025** 已全面普及的特性: `Object.groupBy()`。

```javascript
"use strict"; // 显式声明严格模式, 使此示例在非 Module 环境 (如直接嵌入 HTML) 下也安全运行

// --- 第一部分: 现代变量声明 ---

// const: 声明一个"不可重新绑定"的常量引用
// 规范: 对于不需要重新赋值的变量, 优先使用 const, 这是现代 JS 的最佳实践
const author = "TC39 Community";

// 模板字符串 (Template Literal): 使用反引号 ` 包裹, 支持内嵌表达式 ${...}
// 相比字符串拼接 ("Hello " + name), 模板字符串更直观, 可读性更高
const greeting = `Hello, World! Crafted by ${author} in ${new Date().getFullYear()}.`;
// 执行结果预测: greeting = "Hello, World! Crafted by TC39 Community in 2025."

console.log(greeting);
// 输出: Hello, World! Crafted by TC39 Community in 2025.


// --- 第二部分: ES2024/2025 特性演示 - Object.groupBy() ---

// 定义一个存储语言特性信息的数组, 元素为对象字面量
// const 在此保证 features 变量始终指向这个数组, 而非被意外替换
const features = [
  { name: "Iterator Helpers",    stage: "ES2025", type: "language"  },
  { name: "Set Methods",         stage: "ES2025", type: "language"  },
  { name: "Import Attributes",   stage: "ES2025", type: "module"    },
  { name: "Promise.withResolvers", stage: "ES2024", type: "async"  },
  { name: "Object.groupBy",      stage: "ES2024", type: "utility"   },
  { name: "Array.fromAsync",     stage: "ES2024", type: "async"     },
];

// Object.groupBy(iterable, callbackFn):
// 作用: 根据回调函数的返回值, 将可迭代对象的元素分组到一个对象中
// 参数 1: 要分组的可迭代对象 (此处为 features 数组)
// 参数 2: 一个回调函数, 接收每个元素 (feature), 返回该元素所属的分组键名
const groupedByStage = Object.groupBy(features, (feature) => feature.stage);
// 执行结果预测:
// groupedByStage = {
//   "ES2025": [ { name: "Iterator Helpers", ... }, { name: "Set Methods", ... }, ... ],
//   "ES2024": [ { name: "Promise.withResolvers", ... }, ... ]
// }

console.log("\n--- ECMAScript 特性按版本分组 ---");
// Object.entries() 将对象转为 [key, value] 键值对数组, 便于迭代
// for...of 是遍历可迭代对象的现代语法, 相比 for...in 更安全, 语义更清晰
for (const [version, items] of Object.entries(groupedByStage)) {
  // let: 声明块级作用域变量, 此处 names 仅在 for 循环的当前迭代块中存在
  // Array.prototype.map(): 将 items 数组转换为只含 name 字段的新数组
  // Array.prototype.join(): 将数组元素用 ", " 连接成字符串
  const names = items.map((item) => item.name).join(", ");
  console.log(`  ${version}: ${names}`);
  // 预期输出示例:
  //   ES2025: Iterator Helpers, Set Methods, Import Attributes
  //   ES2024: Promise.withResolvers, Object.groupBy, Array.fromAsync
}

console.log("\n现代 JavaScript: 一门为未来而生的语言。");
```

**输出结果预览:**

```
Hello, World! Crafted by TC39 Community in 2025.

--- ECMAScript 特性按版本分组 ---
  ES2025: Iterator Helpers, Set Methods, Import Attributes
  ES2024: Promise.withResolvers, Object.groupBy, Array.fromAsync

现代 JavaScript: 一门为未来而生的语言。
```

> `Note`: *这段代码涵盖了你在 99% 的现代 JS 项目中都会用到的核心模式: `const` 声明, 模板字符串, 数组方法链式调用, 以及 `for...of` 迭代。请确保你理解了每一行注释。*

---

## 6. 附录: 权威资源与查询指南

作为一名工程师, 知道去哪里寻找**第一手权威信息**与知道"会写代码"同等重要。以下资源是你 JavaScript 学习旅程的永久伴侣。

### A. 语言规范标准 (Source of Truth)

- **ECMA-262 官方规范**: [https://tc39.es/ecma262/](https://tc39.es/ecma262/)
  - 这是 ECMAScript 语言的**终极权威文档**, 精确定义了每一个操作符、内置方法的算法步骤。
  - 适合对象: 希望理解语言底层行为的进阶开发者。当你对某个行为有疑问时, 规范就是最终裁判。

### B. 开发者文档 (日常查阅首选)

- **MDN Web Docs**: [https://developer.mozilla.org](https://developer.mozilla.org)
  - 由 Mozilla 主导、多家科技公司共同维护, 是现代 Web 技术 (JavaScript, HTML, CSS, Web APIs) 的**事实标准文档**。
  - 每个 API 页面均包含: 语法说明, 参数详解, 浏览器兼容性表格, 以及可实时运行的代码示例。
  - **强烈建议**: 将其设置为浏览器主页或常用书签。

### C. 特性兼容性查询

当你想知道某个特性能否在目标浏览器或 Node.js 版本中使用时:

- **Can I Use**: [https://caniuse.com](https://caniuse.com)
  - 专注于 **Web 平台特性** (CSS, HTML5, Web APIs) 的浏览器支持情况。
  - 使用方法: 直接在搜索框输入特性名称 (如 `CSS Grid`, `WebP`), 即可看到精确到版本号的支持矩阵。

- **TC39 Proposals 仓库**: [https://github.com/tc39/proposals](https://github.com/tc39/proposals)
  - 追踪所有 ECMAScript 新特性的**完整提案列表**及其当前 Stage。
  - 使用方法: 在 `finished-proposals.md` 中查看已进入标准的特性; 在 `README.md` 中查看 Stage 1~3 的在途提案, 把握语言未来走向。

- **Node.js 兼容性表**: [https://node.green](https://node.green)
  - 专门追踪各版本 Node.js 对 ECMAScript 特性的支持情况。

> `Note`: *查阅 MDN 时, 注意页面顶部的 "Baseline" 标签。标记为 "Widely available" 的特性意味着它在所有主流浏览器中均已稳定支持, 可以放心在生产环境中使用。*
