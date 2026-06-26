# 第二十一章: 浏览器模块化与 ES Modules 实战

> Note: *本文档基于 HTML Living Standard (Scripting 章节) 与 ECMAScript 规范 Modules 语义进行推导。`<script type="module">` 内部, JS 引擎强制开启严格模式, 所有示例代码均运行于严格模式下, 代码块内不显式书写 `"use strict"`。*

---

## 目录

1. [浏览器脚本加载机制的演进拓扑](#1-浏览器脚本加载机制的演进拓扑)
2. [V8引擎视角的ESM生命周期与静态分析图谱](#2-V8引擎视角的ESM生命周期与静态分析图谱)
3. [ImportMaps依赖重定向与高性能模块预加载](#3-ImportMaps依赖重定向与高性能模块预加载)
4. [动态Import异步切片与元数据上下文](#4-动态Import异步切片与元数据上下文)
5. [客户端浏览器向后兼容性与加载故障防御](#5-客户端浏览器向后兼容性与加载故障防御)
6. [技术附录](#6-技术附录)

---

## 1. 浏览器脚本加载机制的演进拓扑

### 1.1 传统加载模式的性能瓶颈

HTML 解析器按文档顺序扫描标签流。一旦遭遇 `<script>` 标签, 其对主线程渲染管线 (Update the rendering) 的影响可从三个物理维度加以区分: **网络请求时序**、**V8 编译阶段**、**主线程阻塞深度**。

```
┌──────────────────────────────────────────────────────────────────────┐
│                  主线程时序对比 (Gantt 示意)                          │
├──────────────┬────────────┬──────────────────────────────────────────┤
│  加载模式    │  HTML 解析 │  网络 + V8 Parse/Compile + 执行           │
├──────────────┼────────────┼──────────────────────────────────────────┤
│ <script>     │  阻塞暂停  │  [网络下载]──[Parse]──[Compile]──[Exec]  │
│ <script      │  继续解析  │  [网络下载]────────────── (等 DOMConten-  │
│   defer>     │            │  tLoaded 前) ──[Parse]──[Compile]──[Exec]│
│ <script      │  继续解析  │  [网络下载完即执行, 顺序不保证]           │
│   async>     │            │                                          │
└──────────────┴────────────┴──────────────────────────────────────────┘
```

**普通 `<script>`**: HTML 解析器在标签处完全暂停, 等待网络下载完毕后, V8 同步执行 Parse → Compile → Execute 全流程, 期间主线程被独占, 渲染管线挂起。

**`<script defer>`**: 下载阶段与 HTML 解析并行, 但执行被推迟至文档解析完成、`DOMContentLoaded` 事件触发之前。多个 `defer` 脚本保证按文档顺序执行, 执行期间主线程仍被独占。

**`<script async>`**: 下载与 HTML 解析并行。下载完成后立即中断 HTML 解析并执行, 执行顺序与文档顺序无关。适合无依赖的第三方统计脚本, 不适合有模块间依赖关系的业务代码。

这三种模式的共同局限在于: **所有模块依赖的追踪与加载顺序管理, 完全由开发者手工维护**。随着依赖图的深化, 人工维护成本趋向不可控。

---

### 1.2 现代原生模块化的宿主契约

#### 1.2.1 `<script type="module">` 的默认行为

`type="module"` 在宿主层面 (HTML 规范 Scripting 章节) 赋予脚本三项物理保证:

1. **隐式 defer 语义**: 模块脚本的网络下载与 HTML 解析并行进行, 执行推迟至文档完全解析后, 行为等价于 `defer`。
2. **严格模式自动强制**: V8 在解析模块脚本时, 不检查源码中是否存在 `"use strict"` 字面量, 直接按严格模式语义构建 AST。
3. **模块作用域隔离**: 顶层 `var` 声明不挂载到全局 `window` 对象, 顶层 `this` 为 `undefined`。

#### 1.2.2 CORS 与 MIME 类型物理锁

原生 ESM 的网络层存在两道硬性拦截机制:

**CORS 跨域检查**: 浏览器对所有跨域模块资源强制执行 CORS 协议。若目标服务器的响应头缺少 `Access-Control-Allow-Origin`, Blink/Gecko 的网络层会在 Module Map 写入阶段直接将该 URL 的状态标记为 `fetch failed`, 并向控制台抛出 CORS 策略违规错误, 后续的 Instantiation 与 Evaluation 阶段不会启动。

**`file://` 协议禁用**: 本地 `file://` 路径无法提供合法的 HTTP 响应头, 因此浏览器 CORS 检查天然失败。所有 ESM 开发环境必须通过 HTTP/HTTPS 协议 (如 `vite dev`、`python -m http.server`) 提供服务。

**MIME 类型硬性校验**: HTML Living Standard 明确规定, 模块脚本的 HTTP 响应头 `Content-Type` 必须是合法的 JavaScript 媒体类型 (如 `text/javascript`, `application/javascript`)。若服务器返回 `text/plain`、`application/octet-stream` 等非 JS MIME 类型, 浏览器在 Construction 阶段的 Fetch 步骤中会直接中止, 抛出形如 `Failed to load module script: The server responded with a non-JavaScript MIME type` 的网络异常, 该异常属于 Script Load Error, 无法被 `try/catch` 捕获, 只能通过全局错误监听器拦截。

---

## 2. V8引擎视角的ESM生命周期与静态分析图谱

ECMAScript 规范将模块从源码到可执行状态的流程拆解为三个离散阶段: **Construction (构建)**、**Instantiation (实例化)**、**Evaluation (求值)**。V8 对这三个阶段的实现是**异步且非线性**的: Construction 阶段可能同时并发处理多个模块的网络请求, 而 Instantiation 与 Evaluation 必须在整个模块图构建完毕后才能顺序推进。

---

### 2.1 阶段一: Construction 构建与下载阶段

#### 2.1.1 静态 AST 扫描与模块标识符提取

Construction 阶段的核心任务是**将源码文本转化为模块记录 (Module Record)**, 并递归发现全部依赖。其流程如下:

1. **入口解析**: 浏览器从 `<script type="module" src="main.js">` 给出的 URL 开始, 发起网络请求获取源码文本。
2. **AST 静态扫描**: V8 对源码执行词法分析与语法分析, 构建抽象语法树 (AST)。此时**不执行任何 JS 代码**。V8 专门扫描 AST 中所有顶层与静态 `import` 声明节点, 提取其 `ModuleSpecifier` 字符串。
3. **递归下载**: 对每个提取到的模块标识符, 浏览器解析其绝对 URL 并并发发起网络请求, 重复上述流程直至整个依赖图无新节点产生。

```
main.js  ──import──>  utils.js  ──import──>  math.js
          └──import──>  logger.js

Construction 阶段并发下载示意:
  t=0: 下载 main.js (Entry)
  t=1: 扫描 main.js AST, 发现 utils.js + logger.js, 并发请求
  t=2: 扫描 utils.js AST, 发现 math.js, 并发请求
  t=3: 所有叶节点下载完毕, Construction 阶段结束
```

#### 2.1.2 路径解析的硬性规则

浏览器的 ESM 路径解析器与 Node.js 的 CommonJS 解析器存在本质差异:

| 标识符形式 | 浏览器原生 ESM | 含义 |
|---|---|---|
| `'./utils.js'` | 支持 | 相对于当前模块 URL 的同级路径 |
| `'../lib/math.js'` | 支持 | 相对于当前模块 URL 的父级路径 |
| `'/src/config.js'` | 支持 | 相对于域名根路径的绝对路径 |
| `'https://cdn.example.com/lib.js'` | 支持 | 完整绝对 URL |
| `'lodash'` | **不支持** | 裸模块标识符 (Bare Specifier), 直接抛出 TypeError |
| `'react'` | **不支持** | 同上, 需通过 Import Maps 重定向 |

裸模块标识符在浏览器原生 ESM 中是非法的: 规范要求模块标识符必须是合法的 URL 或 URL-like 的相对路径。浏览器在 Construction 阶段解析到裸标识符时, 会立即抛出 `TypeError: Failed to resolve module specifier "lodash"`, 阻断整个模块图构建。

#### 2.1.3 Module Map 缓存机制与模块单例保证

浏览器为每个浏览上下文 (Browsing Context) 维护一张全局的**模块记录映射表 (Module Map)**。其数据结构可抽象为:

```
Module Map: Map<规范化绝对URL, Module Record | "fetching" | "failed">
```

**Key**: 经过 URL 规范化处理的绝对 URL 字符串 (含协议、域名、路径、查询参数)。
**Value**: 模块记录对象、正在下载中的占位符 `"fetching"`, 或加载失败标记 `"failed"`。

Module Map 的核心作用是**防止同一模块被重复下载与重复执行**。当 Construction 阶段准备下载某个模块时, 浏览器首先查询 Module Map:

- 若 Key 不存在: 写入 `"fetching"` 占位符, 发起网络请求。
- 若 Key 已存在 (命中缓存): 直接复用已有 Module Record, 跳过网络请求。

这一机制在物理层面确保了**模块单例 (Singleton)**: 无论模块图中有多少个文件 `import` 了同一个 URL 的模块, 该模块的代码只会被下载一次、执行一次, 其导出的内存状态在所有导入方之间共享。

```javascript
// a.js 与 b.js 均 import './store.js'
// store.js 只被 V8 执行一次, 其内部状态在 a.js 与 b.js 间共享
// 这是 Module Map 的物理单例保证, 非语言层面约定
```

---

### 2.2 阶段二: Instantiation 实例化阶段与活绑定内核

Instantiation 阶段在**不执行任何 JS 用户代码**的前提下完成两件事: 为每个模块分配独立的**模块环境记录 (Module Environment Record)**, 并在各模块的环境记录之间建立**活绑定 (Live Bindings)** 指针链接。

#### 2.2.1 指针绑定而非值复制

CommonJS 的 `require()` 在执行时对模块导出对象执行**值复制 (Value Copy)**: 导入方拿到的是导出值在 `require()` 调用时刻的快照。若导出模块后续修改了该值, 导入方持有的副本不会同步更新。

原生 ESM 的 Instantiation 在 V8 层面建立的是**内存地址指针绑定**: 导出模块的 Module Environment Record 中的某个变量槽位 (Slot), 与导入模块的 Module Environment Record 中对应的绑定槽位, 指向**同一块内存地址**。当导出模块在 Evaluation 阶段或运行时修改该变量时, 导入方通过指针直接读取到最新值, 无任何延迟或副本。

```javascript
// --- counter.js ---

export let count = 0;   // V8 在 Module Environment Record 中为 count 分配内存槽位 @addr_0x1A

export function increment() {
  count++;              // 修改 @addr_0x1A 处的值, 所有持有该绑定的导入方立即可见
}
```

```javascript
// --- main.js ---

import { count, increment } from './counter.js';
// Instantiation 阶段: main.js 的 count 绑定指针 -> @addr_0x1A (与 counter.js 共享)
// 此处的 count 是活绑定, 不是 count 当前值的副本

console.log(count);    // 0  -> 读取 @addr_0x1A, 值为 0

increment();           // counter.js 将 @addr_0x1A 的值改为 1

console.log(count);    // 1  -> 同一指针, 读取到更新后的值, 非 CommonJS 的旧副本
```

> Note: *导入方对活绑定变量是**只读**的: 在 `main.js` 中直接执行 `count = 5` 会抛出 `TypeError: Assignment to constant variable`, 因为 ESM 规范禁止导入方通过绑定直接修改导出模块的内部状态。修改必须通过导出模块暴露的函数接口完成。*

#### 2.2.2 循环依赖的容错表现

ESM 的活绑定机制使其在处理**循环依赖 (Circular Dependencies)** 时具备 CommonJS 无法比拟的健壮性。

```javascript
// --- a.js ---

import { b } from './b.js';
// Instantiation 阶段: a.js 的 b 绑定指针已指向 b.js 的 b 槽位
// 即使此时 b.js 尚未执行 (b 槽位值为 undefined), 指针本身已建立

export const a = 'module-a';

export function callB() {
  // 运行时调用: b.js 的 Evaluation 已完成, @b_slot 已被填充
  return b();
}
```

```javascript
// --- b.js ---

import { a } from './a.js';
// Instantiation 阶段: b.js 的 a 绑定指针已指向 a.js 的 a 槽位

export const b = () => `b called, a = ${a}`;
// Evaluation 阶段: a.js 先于 b.js 执行 (后序遍历), a 槽位已填充 'module-a'
```

在 CommonJS 中, 循环 `require()` 会因为执行到一半的模块导出一个不完整的对象快照而引发难以追踪的 `undefined` 错误。ESM 的 Instantiation 阶段**提前建立了全部指针**, Evaluation 阶段按后序遍历顺序填充各槽位的真实值, 只要在真正读取绑定值时对应模块已执行完毕, 循环依赖就是安全的。

---

### 2.3 阶段三: Evaluation 求值与执行阶段

Evaluation 阶段是 V8 首次执行模块 JS 字节码的阶段。规范规定其遍历顺序为**深度优先、后序遍历 (Depth-First Post-Order Traversal)**:

```
依赖树:            后序遍历执行顺序:
  main.js            1. math.js
  ├── utils.js       2. utils.js
  │   └── math.js    3. logger.js
  └── logger.js      4. main.js
```

**后序遍历的物理含义**: 任何模块在执行时, 其所有直接与间接依赖均已执行完毕, 对应的 Module Environment Record 中的导出槽位已被填充真实值。这是 ESM 模块系统能够保证"导入值可用"的底层依据。

**每个模块有且仅执行一次**: V8 为每个 Module Record 维护一个执行状态字段 (`[[Status]]`), 值域为 `unlinked → linking → linked → evaluating → evaluated`。一旦状态到达 `evaluated`, Module Map 中的 Module Record 不会再被执行, 后续任何导入操作均直接复用其 Module Environment Record 中已有的绑定指针。

```javascript
// --- side-effect.js ---

// 此模块有副作用: 修改全局计数器
// 无论有多少模块 import 了它, 这段代码只执行一次
// [[Status]] = "evaluated" 后, Module Map 阻止重复求值

let initialized = false;
if (!initialized) {
  initialized = true;
  console.log('side-effect.js 初始化, 仅执行一次');
}

export const value = 42;
```

---

## 3. ImportMaps依赖重定向与高性能模块预加载

### 3.1 Import Maps 映射机制

Import Maps 是 HTML Living Standard 引入的浏览器原生机制, 允许开发者在不依赖任何构建工具的前提下, 向浏览器声明裸模块标识符与真实 URL 之间的映射关系。其本质是在 Construction 阶段的 URL 解析步骤中插入一层重定向表。

```html
<!DOCTYPE html>
<html lang="zh">
<head>
  <meta charset="UTF-8">

  <!--
    Import Maps 声明必须出现在页面中任何 module 脚本之前
    浏览器在解析到第一个 <script type="module"> 之前必须完整读取此映射表
    否则 Construction 阶段的裸标识符解析将因映射表缺失而直接抛出 TypeError
  -->
  <script type="importmap">
  {
    "imports": {
      "react":     "https://esm.sh/react@18.3.1",
      "react-dom": "https://esm.sh/react-dom@18.3.1",
      "lodash":    "https://cdn.jsdelivr.net/npm/lodash-es@4.17.21/lodash.js",
      "utils/":    "./src/utils/"
    },
    "scopes": {
      "/legacy-app/": {
        "react": "https://esm.sh/react@17.0.2"
      }
    }
  }
  </script>

  <!--
    modulepreload 指令: 见 3.2 节
    在 Import Maps 声明之后、模块脚本执行之前发起预加载
  -->
  <link rel="modulepreload" href="./src/main.js">
  <link rel="modulepreload" href="./src/utils/dom.js">
</head>
<body>
  <script type="module">
    /*
      此处 'react' 是裸模块标识符
      浏览器 Construction 阶段在 Module Map 查询前先查 Import Maps 重定向表
      'react' -> 'https://esm.sh/react@18.3.1'
      随后以绝对 URL 作为 Module Map 的 Key 执行标准缓存查询流程
    */
    import React from 'react';

    /*
      'utils/dom.js' 匹配 Import Maps 中的 'utils/' 前缀规则
      重定向为 './src/utils/dom.js'
      前缀映射必须以 '/' 结尾, 以区分精确匹配与前缀匹配
    */
    import { querySelector } from 'utils/dom.js';

    console.log(React.version);
  </script>

  <!--
    /legacy-app/ 路径下的脚本通过 scopes 拦截:
    'react' 在此作用域内被重定向至 React 17, 不影响全局的 React 18 映射
    scopes 实现了多版本共存的精确作用域控制
  -->
  <script type="module" src="/legacy-app/entry.js"></script>
</body>
</html>
```

**`scopes` 拦截控制流的解析逻辑**: 浏览器在解析某个模块内的 `import` 语句时, 首先检查当前模块的 URL 是否匹配任一 `scopes` Key (按最长前缀匹配)。若匹配, 优先使用 scope 内的映射; 若 scope 内无对应条目, 回退到顶层 `imports` 映射。这使得同一页面内不同路径的模块可以依赖同一裸标识符的不同版本, 无需任何运行时版本管理工具。

---

### 3.2 Modulepreload 消除网络瀑布流的精确时机

原生 ESM 的 Construction 阶段是**串行发现、并发下载**: 必须先下载并解析父模块的 AST, 才能发现子模块的 URL 并发起请求。这种串行发现机制在深度依赖图中产生**网络瀑布流 (Network Waterfall)**:

```
无 modulepreload 时的时序:

  t=0ms:   下载 main.js (3 RTT)
  t=150ms: 解析 main.js, 发现 components.js + router.js
  t=150ms: 并发下载 components.js + router.js
  t=300ms: 解析 components.js, 发现 button.js + input.js
  t=300ms: 并发下载 button.js + input.js
  t=450ms: 全部下载完毕, 进入 Instantiation

  总延迟: 450ms (3 层串行 RTT)
```

`<link rel="modulepreload">` 允许开发者在 HTML 解析阶段提前声明完整的依赖图, 让 Blink 引擎在主模块脚本执行前**并行**完成所有模块的网络请求、源码解析与字节码编译, 并将结果静默缓存入 Module Map:

```html
<!--
  浏览器 HTML 解析阶段即发起所有 modulepreload 请求
  无需等待 Construction 阶段的逐层 AST 扫描
  所有资源并行下载, 编译结果预存入 Module Map

  精确时机: Blink 的预加载扫描器 (Preload Scanner) 在 HTML 流式解析中
  识别 rel="modulepreload", 立即发起 Fetch 并对响应进行 V8 编译
  当 <script type="module"> 的 Construction 阶段查询 Module Map 时
  直接命中缓存 (status: "evaluated" 前为编译就绪态), 跳过网络请求
-->
<link rel="modulepreload" href="./src/main.js">
<link rel="modulepreload" href="./src/components.js">
<link rel="modulepreload" href="./src/router.js">
<link rel="modulepreload" href="./src/components/button.js">
<link rel="modulepreload" href="./src/components/input.js">
```

```
有 modulepreload 时的时序:

  t=0ms:   HTML 解析器遭遇所有 <link rel="modulepreload">
           并行发起 5 个网络请求
  t=150ms: 所有模块下载完毕并完成 V8 预编译
           Module Map 已缓存全部 URL
  t=150ms: <script type="module"> 的 Construction 阶段
           全部 Module Map 命中, 零网络请求
  t=150ms: 直接进入 Instantiation -> Evaluation

  总延迟: 150ms (1 层并行 RTT, 减少 67%)
```

> Note: *`modulepreload` 的 `href` 路径必须与模块内 `import` 语句解析后的绝对 URL 完全一致 (包括 Import Maps 重定向后的结果), 否则 Module Map 无法命中缓存, 预加载资源被浪费为无效的重复下载。*

---

## 4. 动态Import异步切片与元数据上下文

### 4.1 动态 `import()` 的异步代码分割原理

静态 `import` 声明是 ECMAScript 规范中的**句法关键字 (Syntactic Keyword)**, 而非函数调用。V8 在 Construction 阶段扫描 AST 时无条件处理所有静态 `import`, 无法根据运行时条件跳过。

动态 `import(specifier)` 是一个**特殊的语法结构 (Syntax Form)**, 其语义是: 在当前 JavaScript 执行上下文中, 触发一轮**全新的、完整的 ESM 生命周期 (Construction → Instantiation → Evaluation)**, 并返回一个 `Promise`, 该 Promise 在新模块图的 Evaluation 阶段完成后 resolve 为模块命名空间对象 (Module Namespace Object)。

```javascript
// --- main.js ---

/*
  条件加载: 只有用户触发特定操作时才加载 chart.js 模块
  静态 import 无法实现此模式: AST 扫描阶段即无条件触发下载
  动态 import() 将加载决策推迟至运行时
*/
document.getElementById('show-chart').addEventListener('click', async () => {
  /*
    动态 import() 在此处触发一轮新的 Construction 阶段:
    1. 浏览器解析 './chart.js' 相对于 main.js 的 import.meta.url 得到绝对 URL
    2. 查询 Module Map: 若未命中, 发起网络请求 (异步, 不阻塞主线程)
    3. Construction -> Instantiation -> Evaluation 完整执行
    4. Promise resolve 为 chart.js 的 Module Namespace Object
  */
  const { renderChart } = await import('./chart.js');

  /*
    此时 chart.js 及其所有依赖已完成 Evaluation
    renderChart 是活绑定导出的直接引用 (非值副本)
  */
  renderChart(document.getElementById('canvas'));
});
```

```javascript
// --- router.js ---

/*
  基于路由的代码分割:
  每个路由对应的页面组件仅在用户导航到该路由时才被下载
  将单页应用的初始 JS 体积从 N 个模块缩减至仅加载当前路由所需模块
*/
const routes = {
  '/dashboard': () => import('./pages/dashboard.js'),
  '/settings':  () => import('./pages/settings.js'),
  '/profile':   () => import('./pages/profile.js'),
};

async function navigate(path) {
  const loader = routes[path];
  if (!loader) return;

  /*
    import() 返回的 Promise 状态转换:
    pending  -> 网络下载 + Construction + Instantiation + Evaluation 进行中
    fulfilled -> Evaluation 完成, value = Module Namespace Object
    rejected  -> 任意阶段失败 (网络错误/MIME 错误/SyntaxError)
  */
  const module = await loader();
  module.default.render();
}
```

---

### 4.2 `import.meta` 运行时元数据上下文

`import.meta` 是 ECMAScript 规范定义的**模块元数据对象**, 仅在模块作用域内有效 (非模块脚本中访问 `import.meta` 会抛出 `SyntaxError`)。其具体属性由宿主环境 (浏览器/Node.js) 扩展。

#### 4.2.1 `import.meta.url`

```javascript
// --- src/utils/asset-loader.js ---

/*
  import.meta.url 是当前模块在浏览器中的绝对 URL
  由 Evaluation 阶段开始时 V8 从 Module Record 的 [[URL]] 字段注入
  值示例: 'https://example.com/src/utils/asset-loader.js'
*/
const moduleURL = new URL(import.meta.url);

/*
  构建相对于当前模块文件位置的资源路径
  无论模块被从何处 import, 此路径始终相对于 asset-loader.js 自身
  解决了传统脚本中 document.location 因页面 URL 不同而路径错误的问题
*/
export function getAssetURL(relativePath) {
  return new URL(relativePath, import.meta.url).href;
  // 若 relativePath = '../assets/logo.png'
  // 返回: 'https://example.com/src/assets/logo.png'
}
```

#### 4.2.2 `import.meta.resolve()`

```javascript
// --- main.js ---

/*
  import.meta.resolve() 仅执行 URL 解析逻辑 (查询 Import Maps + 相对路径计算)
  不触发网络请求, 不执行 Construction/Instantiation/Evaluation 任何阶段
  返回值为字符串 (目标模块在当前环境下的绝对物理 URL)
  适用场景: 构建 Web Worker URL, 传递模块路径给第三方 API
*/
const workerModuleURL = import.meta.resolve('./workers/compute.js');
// 结果示例: 'https://example.com/workers/compute.js'
// Import Maps 中声明的裸标识符同样可被正确解析

/*
  利用解析后的绝对 URL 构建 Module Worker
  Worker 的模块脚本仍享有独立的 Module Map 与 ESM 生命周期
*/
const worker = new Worker(workerModuleURL, { type: 'module' });
```

---

### 4.3 Import Attributes 资源加载锁

Import Attributes (TC39 Stage 4, Chrome 123+ 支持) 通过 `with { type: "..." }` 语法为 `import` 语句附加**资源类型断言 (Resource Type Assertion)**。其安全模型基于以下威胁场景:

**MIME 劫持攻击**: 攻击者通过服务器配置错误或 CDN 投毒, 将合法 JSON/CSS 资源的 `Content-Type` 替换为 `text/javascript`, 诱使浏览器将数据文件当作脚本执行, 实现反射型 XSS 注入。

Import Attributes 在 Fetch 阶段即锁定期望的资源类型, 浏览器强制校验响应头与声明类型的一致性:

```javascript
// --- config-loader.js ---

/*
  with { type: "json" } 向浏览器声明: 此资源必须是 JSON 类型
  浏览器在 Construction 阶段 Fetch 完成后校验 Content-Type:
  若响应头为 'application/json' -> 解析为 JSON 对象, 导出为 default
  若响应头为 'text/javascript' -> 抛出 TypeError, 拒绝执行
  
  攻击者即使劫持 CDN 将 config.json 的 MIME 改为 JS 类型
  浏览器也会因类型断言不匹配而中止加载, XSS payload 无法执行
*/
import config from './config.json' with { type: 'json' };

/*
  JSON 模块的 default 导出即为解析后的 JS 对象
  无需 fetch() + .json() 的异步两步操作
*/
console.log(config.apiEndpoint);
```

```javascript
// --- styles-loader.js ---

/*
  with { type: "css" } 将 CSS 文件加载为 CSSStyleSheet 对象
  可通过 document.adoptedStyleSheets 动态应用于文档
  同样受 MIME 类型断言保护
*/
import sheet from './theme.css' with { type: 'css' };

document.adoptedStyleSheets = [...document.adoptedStyleSheets, sheet];
```

---

## 5. 客户端浏览器向后兼容性与加载故障防御

### 5.1 `script nomodule` 降级工程落地范式

`type="module"` 与 `nomodule` 属性形成一对**互斥的浏览器嗅探机制**, 其底层实现基于浏览器对未知 `type` 属性值的处理规则:

**现代浏览器 (支持 ESM)**: 识别并执行 `type="module"` 脚本, 同时**静默忽略** `nomodule` 属性的脚本 (规范明确规定支持模块的浏览器跳过 `nomodule` 脚本的 Fetch 与 Evaluate 阶段)。

**旧版浏览器 (不支持 ESM, 如 IE 11)**: 遭遇 `type="module"` 时, 将其视为未知 MIME 类型而跳过执行; 遭遇 `nomodule` 属性时, 由于不识别该属性 (当作普通属性忽略), 照常执行普通脚本。

```html
<!DOCTYPE html>
<html lang="zh">
<head>
  <meta charset="UTF-8">
  <script type="importmap">
  {
    "imports": {
      "app": "./src/main.js"
    }
  }
  </script>

  <!--
    现代浏览器执行此脚本 (ESM 模式, 自动严格模式)
    旧版浏览器跳过 (不识别 type="module")
  -->
  <script type="module" src="./dist/app.modern.js"></script>

  <!--
    旧版浏览器执行此脚本 (降级的 IIFE/UMD bundle, 含 polyfill)
    现代浏览器静默跳过 (识别 nomodule 指令)
    
    两者不存在重复执行: 物理上互斥
  -->
  <script nomodule src="./dist/app.legacy.js"></script>
</head>
<body>
  <div id="app"></div>
</body>
</html>
```

这一双轨部署模式允许构建工具 (Vite/Rollup) 为现代浏览器输出原生 ESM 格式的轻量包 (无需转译箭头函数、async/await 等), 同时为旧版浏览器输出含全量 polyfill 的传统包, 在不牺牲旧浏览器兼容性的前提下最大化现代浏览器的性能。

---

### 5.2 原生 ESM 加载故障捕捉控制流

模块脚本的加载错误 (网络失败、MIME 校验失败、SyntaxError) 在浏览器中以 `ErrorEvent` 的形式在捕获阶段 (Capture Phase) 触发, **不会冒泡至 `window` 的冒泡阶段**, 且无法被 `try/catch` 拦截。正确的监听方式是在 `window` 上注册**捕获阶段**监听器, 并精确筛选模块脚本产生的错误:

```javascript
// --- error-monitor.js ---

/*
  window 捕获阶段监听器:
  ErrorEvent 在 DOM 树根节点即被拦截, 早于任何冒泡阶段处理器
  第三个参数 true 表示注册在捕获阶段
*/
window.addEventListener('error', (event) => {
  /*
    筛选目标: event.target 为 HTMLScriptElement
    且具备 src 属性 (说明是外部脚本, 而非内联脚本的运行时错误)
    
    内联脚本运行时错误的 event.target 为 window 对象本身
    需与模块加载错误区分, 避免误报
  */
  const target = event.target;
  const isModuleScript = (
    target instanceof HTMLScriptElement &&
    target.type === 'module'
  );

  if (!isModuleScript) return; // 非模块脚本错误, 交由其他处理器处理

  /*
    event.message: 错误描述 (如 MIME 类型错误/网络错误)
    event.filename: 触发错误的模块 URL
    event.preventDefault(): 阻止浏览器在控制台输出默认错误信息
  */
  event.preventDefault();

  const failedURL = target.src;
  console.error(`[ESM Loader] 模块加载失败: ${failedURL}`, event.message);

  handleModuleLoadFailure(failedURL);
}, true); // 必须为 true (捕获阶段), 模块加载错误不冒泡


let retryCount = 0;
const MAX_RETRY = 2;

function handleModuleLoadFailure(failedURL) {
  if (retryCount < MAX_RETRY) {
    retryCount++;
    /*
      自动重试: 动态注入新的 <script type="module"> 标签
      触发全新的 Construction 阶段, Module Map 中失败的条目
      会被新请求的结果覆盖 (规范允许对 "failed" 状态条目重新 fetch)
    */
    const retryScript = document.createElement('script');
    retryScript.type = 'module';
    retryScript.src = `${failedURL}?retry=${retryCount}&t=${Date.now()}`;
    document.head.appendChild(retryScript);
    console.log(`[ESM Loader] 重试 ${retryCount}/${MAX_RETRY}: ${retryScript.src}`);
  } else {
    /*
      超出重试次数: 灾难降级
      动态注入 nomodule 降级脚本, 确保用户功能可用性
    */
    console.error('[ESM Loader] 超出重试次数, 切换至降级模式');
    const fallbackScript = document.createElement('script');
    fallbackScript.src = './dist/app.legacy.js';
    document.head.appendChild(fallbackScript);
  }
}
```

---

## 6. 技术附录

### 6.1 规范术语、浏览器行为常数与核心抽象状态速查表

| 术语 / 属性 | 定义 | 触发时机 | 核心作用 |
|---|---|---|---|
| **Module Map** | 浏览器维护的全局 `Map<绝对URL, ModuleRecord \| "fetching" \| "failed">` 结构, 每个 Browsing Context 独立持有一张 | Construction 阶段 Fetch 前查询, Fetch 完成后写入 | 防止同一模块重复下载与重复执行, 保证模块单例 (Singleton) |
| **Live Bindings** | V8 在 Module Environment Record 间建立的内存地址指针链接, 导入方与导出方共享同一内存槽位 | Instantiation 阶段, 不执行任何 JS 用户代码时建立 | 使导入方实时读取导出变量的最新值, 根本区别于 CommonJS 的值复制快照 |
| **Import Maps** | HTML Living Standard 定义的 `<script type="importmap">` JSON 声明, 向浏览器注册裸标识符到 URL 的映射表及 `scopes` 作用域拦截规则 | HTML 解析阶段读取, 在任何 module 脚本的 Construction 阶段 URL 解析前生效 | 消除对构建工具路径转译的依赖, 支持裸模块标识符与多版本共存 |
| **Modulepreload** | `<link rel="modulepreload" href="...">` 指令, 指示 Blink 预加载扫描器提前并行 Fetch + 预编译目标模块及其依赖 | HTML 预加载扫描器 (Preload Scanner) 流式解析 HTML 时即触发 | 将串行 Network Waterfall 转化为并行 Fetch, 结果预存入 Module Map 供后续 Construction 阶段零延迟命中 |
| **Import Attributes** | `import ... with { type: "json" \| "css" }` 语法, 声明期望的资源 MIME 类型断言 | Construction 阶段 Fetch 完成、响应头校验时生效 | 防御服务器端 MIME 劫持引发的反射型 XSS, 强制非脚本资源以正确类型解析 |
| **`import.meta.resolve()`** | Module Environment Record 上下文提供的同步/异步 URL 解析方法, 仅执行 Import Maps 查询与相对路径计算 | 运行时调用, 不触发网络请求或 ESM 生命周期的任何阶段 | 在不加载模块的前提下获取目标模块的绝对物理 URL, 用于构建 Worker/传递路径 |
| **Module Environment Record** | ECMAScript 规范定义的模块作用域环境抽象, 存储该模块所有 `export` 变量的内存槽位与 `import` 活绑定指针 | Instantiation 阶段分配与链接, Evaluation 阶段填充真实值 | 是 Live Bindings 的物理载体, 也是模块作用域变量查找的终点 |
| **`instantiating`** | `[[Status]]` 字段的中间状态值, 表示模块正处于 Instantiation 阶段 (V8 正在递归建立 Module Environment Record 与活绑定指针) | Instantiation 阶段入口处由规范设置 | 用于检测循环依赖: 若 Construction 遇到状态为 `instantiating` 的模块, 说明存在循环, V8 不重复处理, 依赖已提前建立的指针框架 |
| **`evaluating`** | `[[Status]]` 字段的中间状态值, 表示模块正处于 Evaluation 阶段 (V8 正在执行字节码并填充槽位) | Evaluation 阶段入口处由规范设置 | 防止循环依赖导致的无限递归执行; 遇到 `evaluating` 状态模块时直接返回, 依赖运行时对活绑定的延迟读取 |

### 6.2 `<script>` 加载模式物理行为对比速查表

| 属性组合 | 下载阶段 | 执行时机 | 顺序保证 | 严格模式 | 模块作用域 |
|---|---|---|---|---|---|
| `<script>` (裸) | 阻塞 HTML 解析 | 立即 (下载完) | 文档顺序 | 否 | 否 |
| `<script defer>` | 并行 (非阻塞) | DOMContentLoaded 前 | 文档顺序 | 否 | 否 |
| `<script async>` | 并行 (非阻塞) | 下载完立即 | 无保证 | 否 | 否 |
| `<script type="module">` | 并行 (隐式 defer) | DOMContentLoaded 前 | 文档顺序 | **自动强制** | 是 |
| `<script type="module" async>` | 并行 (非阻塞) | 模块图就绪后立即 | 无保证 | **自动强制** | 是 |

### 6.3 ESM 错误类型与触发阶段速查表

| 错误类型 | 触发阶段 | 典型原因 | 捕获方式 |
|---|---|---|---|
| `TypeError: Failed to resolve module specifier` | Construction (URL 解析) | 裸模块标识符缺少 Import Maps 映射 | 捕获阶段 `error` 事件 |
| `TypeError: Failed to fetch dynamically imported module` | Construction (Fetch) | 网络断开 / 跨域 CORS 失败 | 捕获阶段 `error` 事件 / `import().catch()` |
| `TypeError: ... non-JavaScript MIME type` | Construction (Fetch 校验) | 服务器返回非 JS `Content-Type` | 捕获阶段 `error` 事件 |
| `SyntaxError` | Construction (Parse) | 模块源码语法错误 | 捕获阶段 `error` 事件 |
| `TypeError` (Import Attributes 不匹配) | Construction (Fetch 校验) | 响应 MIME 与 `with { type }` 声明不符 | 捕获阶段 `error` 事件 / `import().catch()` |
| `TypeError: Assignment to constant variable` | Evaluation (运行时) | 导入方尝试直接赋值活绑定变量 | `try/catch` |
