# 第十三章: 浏览器环境概览 —— BOM 与 DOM 简介

> **本章目标**: 建立"浏览器运行时"的整体心智模型。理解 JavaScript 语言本身与浏览器提供的 API 之间的边界, 以及 BOM 与 DOM 各自的职责与协作方式。
>
> Note: *本章为概念性介绍, 不涉及具体的节点增删改查操作。所有代码示例仅用于展示对象的存在与结构。*

---

## 目录

1. [JavaScript 的舞台](#1-javascript的舞台)
2. [BOM浏览器的躯壳](#2-BOM浏览器的躯壳)
3. [DOM网页的灵魂](#3-DOM网页的灵魂)
4. [渲染流水线简介](#4-渲染流水线简介)
5. [BOM与DOM的协作关系](#5-BOM与DOM的协作关系)
6. [浏览器对象层级图](#6-浏览器对象层级图)

---

## 1. JavaScript的舞台

### 1.1 "房屋与管家"类比

想象一栋豪宅 (浏览器) 与它的管家 (JavaScript)。

| 角色 | 对应实体 | 职责 |
|------|----------|------|
| 豪宅本体 | **浏览器 (Chrome, Firefox...)** | 提供房间、电话、门窗等基础设施 |
| 管家的技能手册 | **ECMAScript 规范** | 管家天生具备的通用能力: 逻辑、计算、数据处理 |
| 房屋的服务系统 | **Web APIs (BOM + DOM)** | 豪宅专属设施: 地址门牌、房间布局、保险箱 |
| 总管家令牌 | **`window` 对象** | 管家进入一切房间的通行证 |

管家 (JavaScript) 在任何豪宅 (宿主环境) 中都带着同一本技能手册 (ECMAScript), 但只有在"浏览器豪宅"里才能使用 `window.location` 查看门牌号, 或通过 `window.document` 翻阅房屋蓝图。

### 1.2 ECMAScript vs. Web APIs: 语言与环境的边界

这是初学者最常混淆的边界。核心判断标准只有一个: **"这个能力是规范定义的语言特性, 还是运行环境挂载的服务？"**

| 分类 | 属于 ECMAScript (语言核心) | 属于 Web APIs (浏览器提供) |
|------|--------------------------|---------------------------|
| **数据结构** | `Array`, `Object`, `Map`, `Set` | ❌ 均不属于 |
| **异步原语** | `Promise`, `async/await` | ❌ 均不属于 |
| **网络通信** | ❌ 语言本身不涉及网络 | `fetch()`, `XMLHttpRequest` |
| **计时器** | ❌ 语言本身无计时概念 | `setTimeout`, `setInterval` |
| **页面操作** | ❌ 语言本身无"页面"概念 | `document`, `element.style` |
| **浏览器控制** | ❌ | `window.location`, `window.history` |
| **全局对象** | `globalThis` (规范定义的抽象概念) | `window` (浏览器中的具体实现) |

```javascript
// ─── ECMAScript 定义的能力: 在任何 JS 环境中均可运行 ───

const 数字列表 = [1, 2, 3];                      // Array 是语言核心
const 求和 = 数字列表.reduce((a, b) => a + b, 0); // Array.prototype.reduce 是语言核心
console.log(求和);                                // console 实际上也是宿主环境提供的, 但几乎所有环境都实现了它


// ─── 浏览器 Web APIs: 仅在浏览器环境中存在 ───

// 以下代码在 Node.js 中执行会报 ReferenceError, 因为没有浏览器宿主
const 当前地址 = window.location.href;           // location 是 BOM 的一部分, 由浏览器提供
const 页面标题 = window.document.title;          // document 是 DOM 的入口, 由浏览器提供
```

### 1.3 `window`: 全局大总管

`window` 是浏览器环境中最顶层的对象, 承担三重身份。

**身份一: ECMAScript `globalThis` 的浏览器实现**

ECMAScript 规范定义了一个抽象的"全局对象"概念, 并通过 `globalThis` 关键字来访问它。在浏览器中, 这个全局对象的具体实现就是 `window`。

```javascript
// 在浏览器控制台中验证 window 与 globalThis 的关系
console.log(window === globalThis); // 输出: true —— 它们是同一个对象

// 在顶层脚本 (非模块, 非严格模式) 中声明的变量会成为 window 的属性
// 但在模块模式 (type="module") 或严格模式下, 顶层 this 为 undefined, 不再指向 window
// 这是现代开发中的重要差异！
```

> Note: *在 `<script type="module">` 中, 模块顶层的 `this` 值为 `undefined`, 而非 `window`。这是 ES Modules 的隔离设计。若需访问全局对象, 应显式使用 `globalThis` 或 `window`, 而非依赖 `this`。*

**身份二: 所有 BOM 组件的挂载点**

```javascript
// BOM 的核心组件全部作为 window 的属性存在
// 访问 window.location 等价于直接访问 location (window 可省略)

console.log(window.location);   // 地址栏信息对象 —— BOM 组件
console.log(window.navigator);  // 浏览器信息对象 —— BOM 组件
console.log(window.history);    // 历史记录对象   —— BOM 组件
console.log(window.screen);     // 屏幕信息对象   —— BOM 组件
```

**身份三: DOM 入口 `document` 的持有者**

```javascript
// document 对象同样挂载在 window 之下, 是访问页面内容的唯一入口
console.log(window.document);          // 输出: #document —— DOM 树的根
console.log(window.document === document); // 输出: true —— window 可省略
```

---

## 2. BOM浏览器的躯壳

### 2.1 什么是 BOM？

**BOM (Browser Object Model, 浏览器对象模型)** 是一组由浏览器提供的 API, 用于控制和获取**与网页内容无关的浏览器本身的功能**, 例如: 地址栏、浏览历史、屏幕参数、浏览器版本信息。

> Note: *BOM 没有统一的 W3C 规范, 其核心功能 (如 `location`, `history`) 已由 HTML5 规范收录并标准化, 但不同浏览器在边缘行为上仍存在差异。*

以"豪宅"类比: 如果 DOM 是房屋内部的蓝图 (墙壁、房间、家具), 那么 BOM 就是房屋外部的基础设施 —— 门牌号 (`location`)、访客记录本 (`history`)、对讲机品牌信息 (`navigator`)、采光数据 (`screen`)。

### 2.2 核心组件详解

#### `window.location`: 地址栏的完整解析

`location` 对象持有当前页面 URL 的全部结构化信息, 将一个 URL 字符串拆解为各个语义分量。

以 URL `https://www.example.com:8080/path/page?id=42&lang=zh#section2` 为例: 

| 属性 | 对应值 | 说明 |
|------|--------|------|
| `location.href` | `"https://www.example.com:8080/path/page?id=42&lang=zh#section2"` | 完整 URL |
| `location.protocol` | `"https:"` | 协议 (含冒号) |
| `location.hostname` | `"www.example.com"` | 主机名 |
| `location.port` | `"8080"` | 端口号 |
| `location.pathname` | `"/path/page"` | 路径部分 |
| `location.search` | `"?id=42&lang=zh"` | 查询字符串 |
| `location.hash` | `"#section2"` | 锚点片段 |

```javascript
// 读取 location 各属性来理解 URL 结构 (只展示属性, 不做跳转操作)

const 当前协议 = window.location.protocol;  // 属性归属: window -> location -> protocol
const 当前域名 = window.location.hostname;  // 属性归属: window -> location -> hostname
const 查询参数 = window.location.search;    // 属性归属: window -> location -> search (含 "?" 前缀)
const 哈希片段 = window.location.hash;      // 属性归属: window -> location -> hash (含 "#" 前缀)

console.log(`协议: ${当前协议}`);            // 例如输出: "协议: https:"
console.log(`域名: ${当前域名}`);            // 例如输出: "域名: www.example.com"
```

#### `window.navigator`: 浏览器的"身份证"

`navigator` 对象提供浏览器自身的元信息, 常用于特性检测和在线状态监测。

```javascript
// 读取 navigator 的核心属性 (仅展示, 不做任何修改)

const 用户代理字符串 = window.navigator.userAgent;
// 属性归属: window -> navigator -> userAgent
// 作用: 包含浏览器类型、版本、操作系统等信息的完整字符串
// 示例值: "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36"

const 是否在线 = window.navigator.onLine;
// 属性归属: window -> navigator -> onLine
// 作用: 布尔值, 表示浏览器是否有网络连接
// 注意: 仅表示"有网卡连接", 不保证实际互联网访问成功

const 首选语言 = window.navigator.language;
// 属性归属: window -> navigator -> language
// 作用: 用户操作系统/浏览器设置的首选语言, 例如 "zh-CN" 或 "en-US"

console.log(`当前语言偏好: ${首选语言}`);
console.log(`网络连接状态: ${是否在线 ? "在线" : "离线"}`);
```

> Note: *`navigator.userAgent` 字符串历史上被大量用于"浏览器嗅探", 但这是不可靠的做法, 且该值可被用户或扩展程序篡改。现代开发推荐使用**特性检测** (Feature Detection) 代替浏览器嗅探。*

#### `window.history`: 会话历史的管理器

`history` 对象代表当前标签页的浏览会话历史, 可读取历史长度并(在应用逻辑中)控制前进与后退。

```javascript
// 读取 history 的结构信息 (仅展示属性, 不执行导航操作)

const 历史记录条数 = window.history.length;
// 属性归属: window -> history -> length
// 作用: 当前标签页会话历史中的记录条数 (包含当前页)
// 重要: 出于隐私保护, JS 无法读取具体的历史 URL 列表, 只能知道条数

console.log(`本次会话已访问 ${历史记录条数} 个页面`);

// history 提供的核心方法 (此处仅展示其存在, 本章不深入操作逻辑)
// history.back()     —— 等同于点击浏览器"后退"按钮
// history.forward()  —— 等同于点击浏览器"前进"按钮
// history.pushState() —— 现代 SPA (单页应用) 路由的核心 API
```

#### `window.screen`: 用户物理屏幕的信息

`screen` 对象反映用户显示器的物理参数, 与当前浏览器窗口大小无关。

```javascript
// 读取屏幕物理参数 (这些是只读属性)

const 屏幕总宽度 = window.screen.width;          // 属性归属: window -> screen -> width  (像素)
const 屏幕总高度 = window.screen.height;         // 属性归属: window -> screen -> height (像素)
const 可用宽度 = window.screen.availWidth;       // 属性归属: window -> screen -> availWidth  (减去任务栏后的可用宽度)
const 可用高度 = window.screen.availHeight;      // 属性归属: window -> screen -> availHeight (减去任务栏后的可用高度)
const 颜色深度 = window.screen.colorDepth;       // 属性归属: window -> screen -> colorDepth  (每像素位数, 通常为 24)

console.log(`显示器分辨率: ${屏幕总宽度} x ${屏幕总高度}`);
console.log(`颜色深度: ${颜色深度} 位`);
```

---

## 3. DOM网页的灵魂

### 3.1 什么是 DOM？

**DOM (Document Object Model, 文档对象模型)** 是浏览器将 HTML 文档解析后生成的**内存中的对象树结构**。它是 W3C DOM Living Standard 定义的规范, 使得 JavaScript 程序能够像操作 JavaScript 对象一样操作网页的结构、内容和样式。

继续"豪宅"类比: **DOM 是豪宅的建筑蓝图 (Blueprint)**, 而且这份蓝图是**活的** —— 你修改蓝图上的一扇门, 房屋的实体立刻发生变化 (浏览器重绘)。

**HTML 字符串 → DOM 对象树的转换过程: **

```
HTML 源码 (字符串)                  DOM 树 (内存中的对象)
──────────────────                  ──────────────────────────
<html>                              Document
  <head>                              └── html (HTMLHtmlElement)
    <title>示例</title>                    ├── head (HTMLHeadElement)
  </head>                                 │     └── title (HTMLTitleElement)
  <body>                                  │           └── "示例" (Text Node)
    <h1>你好</h1>                          └── body (HTMLBodyElement)
    <p>世界</p>                                  ├── h1 (HTMLHeadingElement)
  </body>                                        │     └── "你好" (Text Node)
</html>                                          └── p (HTMLParagraphElement)
                                                       └── "世界" (Text Node)
```

### 3.2 `window.document`: DOM 的唯一入口

`document` 是 `window` 对象下挂载的特殊属性, 它是 `Document` 节点的实例, 代表整个 HTML 文档, 是访问 DOM 树的唯一入口。

```javascript
// 探索 document 对象的基本属性 (只读访问, 展示对象结构)

const 文档标题 = window.document.title;
// 属性归属: window -> document -> title
// 对应 HTML 中 <title> 标签的文本内容

const 文档字符集 = window.document.characterSet;
// 属性归属: window -> document -> characterSet
// 通常为 "UTF-8", 由 <meta charset="UTF-8"> 声明

const 文档根元素 = window.document.documentElement;
// 属性归属: window -> document -> documentElement
// 指向 DOM 树的根元素, 即 <html> 对应的 HTMLHtmlElement 对象

const 文档体 = window.document.body;
// 属性归属: window -> document -> body
// 指向 <body> 对应的 HTMLBodyElement 对象

console.log(`页面标题: ${文档标题}`);
console.log(`根元素标签名: ${文档根元素.tagName}`); // 输出: "HTML"
```

### 3.3 DOM 树的节点类型

DOM 树中的每一个节点都是 `Node` 接口的子类。W3C 规范定义了多种节点类型, 由 `nodeType` 属性区分: 

| 节点类型 | 常量名 | `nodeType` 值 | 示例 |
|----------|--------|--------------|------|
| 元素节点 | `Node.ELEMENT_NODE` | `1` | `<div>`, `<p>`, `<h1>` |
| 属性节点 | `Node.ATTRIBUTE_NODE` | `2` | `class="container"` (已较少独立使用) |
| 文本节点 | `Node.TEXT_NODE` | `3` | 标签内的纯文本内容 |
| 注释节点 | `Node.COMMENT_NODE` | `8` | `<!-- 这是注释 -->` |
| 文档节点 | `Node.DOCUMENT_NODE` | `9` | `document` 对象本身 |

```javascript
// 通过 nodeType 常量来理解节点类型系统

// Document 节点: DOM 树的根, nodeType = 9
console.log(document.nodeType === Node.DOCUMENT_NODE);     // 输出: true

// documentElement 是元素节点: <html>, nodeType = 1
console.log(document.documentElement.nodeType === Node.ELEMENT_NODE); // 输出: true

// 查看 body 的第一个子节点 (通常是文本节点, 包含换行符)
const body的第一个子节点 = document.body.firstChild;
// firstChild 属性归属: Node 接口, 返回第一个子节点 (可能是文本节点)
if (body的第一个子节点) {
    console.log(`body 的第一个子节点类型: ${body的第一个子节点.nodeType}`);
    // 若 HTML 中 <body> 后紧跟换行, 此处输出 3 (文本节点)
}
```

### 3.4 节点继承链: `EventTarget ← Node ← Element ← HTMLElement`

DOM 的节点系统是一套严格的**原型继承链**。理解这条链是掌握 DOM 能力来源的关键。

```
EventTarget          ← 所有能监听事件的对象的基类
    └── Node         ← 所有 DOM 节点的基类 (提供 nodeType, parentNode, childNodes 等)
          ├── Document   ← document 对象的类型
          ├── Text       ← 文本节点的类型
          ├── Comment    ← 注释节点的类型
          └── Element    ← 所有 HTML/XML 元素的基类 (提供 tagName, attributes 等)
                └── HTMLElement   ← 所有 HTML 专属元素的基类 (提供 style, dataset 等)
                      ├── HTMLDivElement     ← <div> 对应的具体类
                      ├── HTMLInputElement   ← <input> 对应的具体类
                      ├── HTMLAnchorElement  ← <a> 对应的具体类
                      └── ... (每种 HTML 标签对应一个具体类)
```

```javascript
// 验证继承链关系: 以 <body> 元素为例
const body元素 = document.body;
// body 元素是 HTMLBodyElement 的实例

// 沿继承链向上检验 instanceof
console.log(body元素 instanceof HTMLBodyElement); // true —— 直接类型
console.log(body元素 instanceof HTMLElement);     // true —— 继承自 HTMLElement
console.log(body元素 instanceof Element);         // true —— 继承自 Element
console.log(body元素 instanceof Node);            // true —— 继承自 Node
console.log(body元素 instanceof EventTarget);     // true —— 继承自 EventTarget

// 这意味着 body 元素同时拥有以上所有类的属性和方法
// 例如: tagName (来自 Element), nodeType (来自 Node), addEventListener (来自 EventTarget)
```

### 3.5 DOM 的实时性: 改变即触发渲染

这是 DOM 与普通 JavaScript 对象最根本的区别: **对 DOM 对象属性的修改不是单纯的内存操作, 而是会触发浏览器的渲染引擎对页面进行视觉更新。**

浏览器渲染引擎的两种核心更新操作: 

| 操作类型 | 英文 | 触发条件 | 性能代价 |
|----------|------|----------|----------|
| **重绘** | Repaint | 元素外观改变, 但不影响布局 (如改变颜色、背景) | 较低 |
| **重排** (也称回流) | Reflow / Layout | 元素几何信息改变, 影响周围元素布局 (如改变宽高、位置) | **高**, 可能引发级联重排 |

```javascript
// 以下操作展示 DOM 修改与渲染代价的关系 (仅示意, 不涉及具体操作方法的使用)

// 修改样式颜色 → 触发重绘 (Repaint), 不影响布局
// document.body.style.backgroundColor = "lightblue"; // 只改外观

// 修改元素尺寸 → 触发重排 (Reflow), 浏览器需重新计算所有受影响元素的位置
// document.body.style.width = "80%"; // 改变几何属性, 代价更高

// 读取某些几何属性也会强制触发重排 (浏览器需保证返回最新值)
const 当前宽度 = document.body.offsetWidth;
// offsetWidth 属性归属: HTMLElement -> offsetWidth
// 读取此类属性会"刷新"渲染队列, 是性能优化时需要注意的关键点
console.log(`body 当前宽度: ${当前宽度}px`);
```

> Note: *频繁的重排是前端性能问题的常见根源。优化原则是**批量读写分离**: 先集中读取所有需要的几何属性, 再集中执行所有写操作, 避免读写交替导致浏览器反复刷新渲染队列。*

---

## 4. 渲染流水线简介

### 4.1 从 HTML 字符串到像素: 宏观流程

```
① 网络响应
   浏览器接收 HTML 字节流
        │
        ▼
② 解析 (Parsing)
   HTML Parser: 字节流 → 字符流 → Tokens → DOM 树
   CSS Parser:  CSS 文本 → CSSOM 树 (CSS Object Model)
        │
        ▼
③ 样式计算 (Style Calculation)
   DOM 树 + CSSOM 树 → Render Tree (带样式的可见节点树)
        │
        ▼
④ 布局 (Layout / Reflow)
   计算 Render Tree 中每个节点的确切位置和尺寸
        │
        ▼
⑤ 绘制 (Paint / Repaint)
   将节点的视觉指令记录到绘制列表
        │
        ▼
⑥ 合成 (Compositing)
   将各图层光栅化并合成为最终屏幕像素
```

### 4.2 JavaScript 在渲染流水线中的"阻塞"角色

JavaScript 的引入与执行会与 HTML 解析产生**竞争关系**, 理解这一点对页面加载性能至关重要。

**默认行为(阻塞模式)**

当解析器遇到 `<script src="...">` 时, 它会: 
1. **暂停** HTML 解析 (构建 DOM 树的工作停止)
2. **下载并执行** JavaScript 文件
3. 执行完毕后**恢复** HTML 解析

这意味着: 如果脚本被放在 `<head>` 中, 脚本执行时 DOM 树尚未构建完成, 脚本无法访问 `<body>` 内的任何元素。

```html
<!-- 展示脚本加载属性对渲染流水线的影响 (这是 HTML 结构示意, 非 JS 代码) -->

<!-- ❌ 阻塞模式: 脚本阻断 HTML 解析, 且执行时 DOM 未就绪 -->
<head>
  <script src="main.js"></script>
</head>

<!-- ✅ defer 模式: 脚本异步下载, 在 DOM 解析完成后、DOMContentLoaded 前顺序执行 -->
<head>
  <script src="main.js" defer></script>
</head>

<!-- ✅ async 模式: 脚本异步下载, 下载完立即执行, 不保证顺序, 适合无依赖的独立脚本 -->
<head>
  <script src="analytics.js" async></script>
</head>

<!-- ✅ 传统方案: 脚本放在 </body> 前, DOM 已解析完毕 -->
<body>
  <!-- ...页面内容... -->
  <script src="main.js"></script>
</body>
```

| 加载方式 | HTML 解析是否阻塞 | 脚本执行时机 | 是否保证顺序 |
|----------|-----------------|------------|------------|
| 默认 (无属性) | **是** | 下载完立即执行 | 是 |
| `defer` | **否** | DOM 解析完成后, `DOMContentLoaded` 前 | **是** |
| `async` | 下载不阻塞, 执行时阻塞 | 下载完立即执行 | **否** |
| 放在 `</body>` 前 | 已完成 | DOM 就绪后 | 是 |

> Note: *现代前端工程的最佳实践是在 `<head>` 中使用 `defer` 加载脚本。这兼顾了 DOM 就绪后执行的安全性和资源并行下载的性能优势。*

---

## 5. BOM与DOM的协作关系

### 5.1 协作模式演示: 从用户环境到页面呈现

以下伪代码演示了一个典型的 BOM + DOM 协作场景: 读取用户的浏览器语言偏好 (BOM), 并将对应的问候语显示在页面上 (DOM)。

```javascript
// ─── 第一步: 通过 BOM 获取用户环境信息 ───

const 用户首选语言 = window.navigator.language;
// 归属: window -> navigator -> language (BOM 层面的信息)
// 示例值: "zh-CN", "en-US", "ja-JP"

const 当前页面路径 = window.location.pathname;
// 归属: window -> location -> pathname (BOM 层面的信息)


// ─── 第二步: 根据 BOM 信息构建要显示的内容 ───

let 问候语;
if (用户首选语言.startsWith("zh")) {
    问候语 = "你好, 欢迎来到本站！";
} else if (用户首选语言.startsWith("ja")) {
    问候语 = "ようこそ！";
} else {
    问候语 = "Welcome!";
}


// ─── 第三步: 通过 DOM 将内容写入页面 ───
// (此处展示逻辑流程, 具体的 DOM 操作方法将在后续章节详述)

const 问候元素 = window.document.getElementById("greeting");
// 归属: window -> document -> getElementById (DOM 层面的操作)
// 本章聚焦于概念, getElementById 的细节将在第十二章展开

if (问候元素) {
    问候元素.textContent = 问候语;
    // textContent 属性归属: Node 接口, 设置元素的文本内容
    // 此操作会触发浏览器对该元素区域的重绘 (Repaint)
}

console.log(`[日志] 语言: ${用户首选语言}, 路径: ${当前页面路径}, 内容已更新。`);
```

**数据流向总结: **

```
BOM (window.navigator.language)    —— 读取用户环境
        │
        │ (业务逻辑处理)
        ▼
DOM (document.getElementById)     —— 定位页面元素
        │
        │ (写入内容)
        ▼
渲染引擎 (Repaint/Reflow)          —— 用户看到结果
```

### 5.2 跨域安全屏障: 为什么 A 网站不能读取 B 网站的内容？

这由**同源策略 (Same-Origin Policy)** 保障, 是浏览器安全模型的基石。

**"源" (Origin) 的定义: **

$$\text{Origin} = \text{Protocol} + \text{Hostname} + \text{Port}$$

只有当两个页面的**协议、域名、端口**三者完全相同时, 才被视为同源。

| URL A | URL B | 是否同源 | 原因 |
|-------|-------|---------|------|
| `https://a.com/page1` | `https://a.com/page2` | ✅ 同源 | 三者完全一致 |
| `https://a.com` | `http://a.com` | ❌ 跨源 | 协议不同 |
| `https://a.com` | `https://b.com` | ❌ 跨源 | 域名不同 |
| `https://a.com:443` | `https://a.com:8443` | ❌ 跨源 | 端口不同 |
| `https://sub.a.com` | `https://a.com` | ❌ 跨源 | 子域名不同 |

**安全屏障的实际效果: **

```javascript
// 假设当前页面是 https://evil.com/phish.html
// 通过 <iframe> 嵌入了 https://bank.com/dashboard

const 目标iframe = window.frames[0];
// window.frames 属性归属: window -> frames, 持有页面内所有 iframe 的引用

// ❌ 以下操作将被浏览器拦截并抛出 DOMException (SecurityError)
// 因为 evil.com 与 bank.com 不同源
try {
    const 银行账户信息 = 目标iframe.contentDocument.body.textContent;
    // contentDocument 属性归属: HTMLIFrameElement -> contentDocument
    // 跨源访问此属性会被同源策略阻断, 无法读取任何内容
} catch (安全错误) {
    console.error("同源策略阻断了跨域访问:", 安全错误.name); // DOMException: SecurityError
}
```

> Note: *同源策略是由**浏览器**执行的安全机制, 不是 JavaScript 语言本身的限制。这就是为什么服务器端的 Node.js 脚本可以自由请求任意 URL, 而浏览器中的 JS 需要遵守 CORS (跨源资源共享) 规则。*

---

## 6. 浏览器对象层级图

### 全局层级树

```
window (GlobalThis / 全局大总管)
│
├── ─── BOM 组件 ───────────────────────────────────────────────
│
├── location                      # URL 与地址栏控制
│     ├── .href                   # 完整 URL 字符串
│     ├── .protocol               # 协议 (如 "https:")
│     ├── .hostname               # 主机名
│     ├── .port                   # 端口号
│     ├── .pathname               # 路径部分
│     ├── .search                 # 查询字符串 (含 "?")
│     └── .hash                   # 锚点片段 (含 "#")
│
├── navigator                     # 浏览器自身信息
│     ├── .userAgent              # 浏览器标识字符串
│     ├── .language               # 用户首选语言
│     ├── .onLine                 # 网络连接状态 (布尔值)
│     └── .geolocation            # 地理位置 API (需用户授权)
│
├── history                       # 会话历史管理
│     ├── .length                 # 历史记录条数
│     ├── .pushState()            # 添加历史记录 (SPA 路由核心)
│     ├── .replaceState()         # 替换当前历史记录
│     ├── .back()                 # 后退
│     └── .forward()              # 前进
│
├── screen                        # 物理屏幕信息
│     ├── .width / .height        # 屏幕总分辨率
│     ├── .availWidth / .availHeight  # 扣除系统 UI 后的可用分辨率
│     └── .colorDepth             # 颜色深度 (位)
│
├── ─── 其他 BOM 组件 ──────────────────────────────────────────
│
├── setTimeout() / clearTimeout() # 延迟执行计时器 (宿主环境提供)
├── setInterval() / clearInterval() # 周期执行计时器
├── fetch()                       # 网络请求 API
├── localStorage / sessionStorage # 客户端持久化存储
├── console                       # 调试控制台对象
│
└── ─── DOM 入口 ────────────────────────────────────────────────
│
└── document (Document 节点, nodeType = 9)    # DOM 树的唯一入口
      │
      ├── .title                  # 页面 <title> 内容
      ├── .characterSet           # 文档字符集
      ├── .documentElement        # <html> 根元素 (HTMLHtmlElement)
      │     │
      │     ├── head (HTMLHeadElement)
      │     │     └── title (HTMLTitleElement)
      │     │           └── [Text Node: "页面标题"]
      │     │
      │     └── body (HTMLBodyElement)
      │           ├── [Element Nodes: h1, p, div, ...]
      │           │     └── [Text Nodes, Attribute Nodes, Comment Nodes...]
      │           └── ...
      │
      └── .body                   # <body> 元素的快捷引用 (HTMLBodyElement)
```

### 节点类型速查表

| 节点接口 | 继承链位置 | 主要职责 | 对应 HTML 示例 |
|----------|-----------|---------|--------------|
| `EventTarget` | 顶层基类 | 事件监听能力 | (所有 DOM 节点) |
| `Node` | `EventTarget` 的子类 | 树形结构操作 | (所有 DOM 节点) |
| `Document` | `Node` 的子类 | 代表整个文档 | `document` 对象 |
| `Element` | `Node` 的子类 | 代表 XML/HTML 元素 | `<div>`, `<span>` |
| `HTMLElement` | `Element` 的子类 | HTML 特有属性与行为 | 所有标准 HTML 标签 |
| `Text` | `Node` 的子类 | 文本内容节点 | 标签间的文字 |
| `Comment` | `Node` 的子类 | 注释节点 | `<!-- 注释 -->` |
| `Attr` | `Node` 的子类 | 元素属性 | `class="box"` |

---

## 本章小结

```
                    ┌──────────────────────────────────┐
                    │         浏览器 (宿主环境)          │
                    │                                  │
                    │   ┌──────────────────────────┐   │
                    │   │   window (全局大总管)      │   │
                    │   │                          │   │
                    │   │  BOM          DOM         │   │
                    │   │  ────         ───         │   │
                    │   │  location     document    │   │
                    │   │  navigator    └── <html>  │   │
                    │   │  history          └── ... │   │
                    │   │  screen                   │   │
                    │   └──────────────────────────┘   │
                    │                                  │
                    │   ┌──────────────────────────┐   │
                    │   │  ECMAScript (JS 语言核心)  │   │
                    │   │  Array, Object, Promise   │   │
                    │   │  (在所有宿主环境中通用)    │   │
                    │   └──────────────────────────┘   │
                    │                                  │
                    └──────────────────────────────────┘
```

| 概念 | 核心一句话 |
|------|-----------|
| **宿主环境** | 浏览器是 JavaScript 的"运行舞台", 提供 ECMAScript 规范之外的所有 Web 能力 |
| **`window`** | 浏览器中 `globalThis` 的具体实现, 是 BOM 和 DOM 的共同根节点 |
| **BOM** | 控制浏览器本身 (地址栏、历史、屏幕), 无统一 W3C 规范, 已部分纳入 HTML5 规范 |
| **DOM** | W3C 规范定义的文档对象树, 是 JavaScript 操控页面内容的标准接口 |
| **实时性** | DOM 修改直接驱动浏览器 Repaint/Reflow, 是性能优化的核心考量点 |
| **同源策略** | 浏览器的安全基石, 通过"协议 + 域名 + 端口"三要素隔离不同来源的页面脚本 |

*本章遵循 W3C DOM Living Standard 与 HTML5 规范。示例环境: 浏览器 + `"use strict"` 模式。*
