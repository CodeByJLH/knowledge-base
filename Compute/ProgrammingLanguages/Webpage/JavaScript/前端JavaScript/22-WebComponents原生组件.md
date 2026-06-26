# 第二十二章: Web Components 原生组件机制

---

## 目录

1. [自定义元素的双轨设计与生命周期状态机](#1-自定义元素的双轨设计与生命周期状态机)
2. [Shadow DOM 封装沙盒与物理拓扑隔离原理](#2-ShadowDOM封装沙盒与物理拓扑隔离原理)
3. [插槽内容投影模型与事件树重定向拦截](#3-插槽内容投影模型与事件树重定向拦截)
4. [HTML 模板离线常驻形态与高级表单边界穿透](#4-HTML模板离线常驻形态与高级表单边界穿透)
5. [原生实战演练与企业级高维选择边界对垒](#5-原生实战演练与企业级高维选择边界对垒)
6. [技术附录](#6-技术附录)

---

## 1. 自定义元素的双轨设计与生命周期状态机

### 1.1 CustomElementRegistry 的底层映射与双轨派生内核

当 JavaScript 调用 `customElements.define(name, constructor, options)` 时, Blink 引擎并非简单地维护一张键值对映射表. 其内部维护着一个 **CustomElementRegistry** 对象, 本质上是挂载在当前 `Window` 对象上的一个私有注册表单例. 每次调用 `define`, Blink 会执行以下物理操作序列:

1. **命名合法性校验**: 规范强制要求自定义元素名称必须包含至少一个连字符 (`-`), 且不能以连字符开头. 这一约束并非任意的工程决定, 而是 HTML Living Standard 中专门为实现**命名空间隔离**而设计的硬性边界. 所有原生内置 HTML 元素名称均不含连字符, 这保证了两套命名空间在词法层面永不冲突.

2. **注册表写入**: 通过合法性校验后, Blink 将 `{ name → constructor }` 的映射物理写入当前 `Window` 的 `CustomElementRegistry` 私有 Map 结构中. 与此同时, 若页面 DOM 中已存在同名但尚未升级的元素 (即解析 HTML 时先于 `define` 调用而存在的元素), Blink 会立即触发**元素升级 (Element Upgrade)** 流程, 将这些"未定义元素"原地升级为完整的自定义元素实例.

**双轨派生内核**是 Web Components 规范中最核心的架构分野:

**轨道一 — 自主自定义元素 (Autonomous Custom Elements)**

继承自 `HTMLElement`. 这类元素在 DOM 中以独立的新标签形式存在, 不借助任何原生语义. 注册时 `options` 参数为空.

```js
class MyCard extends HTMLElement {
  constructor() {
    // 必须首先调用 super(), 确保 HTMLElement 的内部 C++ 实例化完成
    // Blink 在此处将当前 JS 对象与底层 C++ HTMLElement 节点绑定
    super();
  }
}
customElements.define('my-card', MyCard);
```

**轨道二 — 自定义内置元素 (Customized Built-in Elements)**

继承自具体的原生 HTML 元素类 (如 `HTMLButtonElement`). 注册时必须通过 `extends` 选项声明其扩展的原生标签名. 在 HTML 中通过 `is` 属性进行语义化挂载.

```js
class FancyButton extends HTMLButtonElement {
  constructor() {
    // 继承链末端必须调用 super(), 以完成 HTMLButtonElement 的内部 C++ 状态初始化
    super();
  }
}
customElements.define('fancy-button', FancyButton, { extends: 'button' });
// HTML 中使用: <button is="fancy-button">Submit</button>
```

两轨在实例化路径上的本质差异在于: 自主自定义元素由浏览器为其创建一个全新的 C++ 节点对象, 而自定义内置元素则是在已有 `HTMLButtonElement` 等原生对象的 C++ 内存结构之上, 通过 `is` 属性标记触发构造函数的上层覆盖. 这意味着自定义内置元素天然继承了原生元素的全部可访问性语义 (ARIA 角色, 键盘行为等), 而自主自定义元素则须自行实现.

Note: *Safari 至今不支持自定义内置元素 (Customized Built-in Elements), 工程实践中使用该轨道需配合 polyfill.*

---

### 1.2 `customElements.whenDefined` 的异步 Promise 决议序列

`customElements.whenDefined(name)` 返回一个 Promise, 其决议逻辑如下:

- 若 `name` 对应的元素**已经注册**, Promise 立即以该元素的构造函数为值 resolve.
- 若尚未注册, Blink 内部将该 Promise 挂起, 存入一个以 `name` 为键的等待队列中. 当后续某次 `customElements.define(name, ...)` 调用完成注册时, Blink 同步地从等待队列中取出所有对应的 Promise 并逐一 resolve.

这一机制的核心价值在于解决**异步脚本加载场景下的元素升级竞态条件**. 在代码分割 (Code Splitting) 或懒加载场景中, HTML 解析往往先于组件定义脚本完成, `whenDefined` 提供了一个可靠的控制流同步点.

```js
// 在组件定义脚本异步加载完成之前, 安全地等待组件就绪
customElements.whenDefined('my-card').then((MyCardConstructor) => {
  // 此处 Promise resolve 时, 所有 <my-card> 元素均已完成升级
  // MyCardConstructor 即为注册时传入的类构造函数引用
  document.querySelectorAll('my-card').forEach(el => el.init());
});
```

---

### 1.3 生命周期钩子的执行时序演算

Web Components 规范定义了四个核心生命周期回调, 它们均由 Blink 引擎在特定 DOM 操作发生时**同步调用** (即在触发操作的 JS 调用栈中直接执行, 不经过微任务队列).

| 回调 | 精确触发时机 |
|---|---|
| `connectedCallback` | 元素节点被插入到**活动文档 (Active Document)** 的 DOM 树中时. 注意: 插入到离线 `DocumentFragment` 不触发此回调. |
| `disconnectedCallback` | 元素节点从其所在的 DOM 树中移除时. |
| `adoptedCallback` | 元素节点通过 `document.adoptNode()` 被从一个 `Document` (包括跨 iframe 的 `Document`) 转移到另一个 `Document` 时. |
| `attributeChangedCallback` | 被观测属性的值发生变化时 (见下文深度剖析). |

**`attributeChangedCallback` 的拦截物理链路**

此回调的触发存在一个关键的前置条件: 必须在类上声明一个**静态 getter `observedAttributes`**, 返回一个包含待观测属性名的字符串数组. 这一强制声明机制的底层原因在于性能优化: 若 Blink 对每一次 `setAttribute` 调用都无差别地触发回调, 在属性操作密集的场景下将造成极高的无效调用开销. 通过白名单机制, Blink 在内部构建了一张"受监控属性集合", 仅在命中时才执行回调路径.

更关键的是, `attributeChangedCallback` 的执行是**同步阻塞的**: 当 `element.setAttribute('name', 'Alice')` 在主线程上执行时, Blink 在完成 DOM 属性写入后, 立即在同一调用栈帧内挂起后续 JS 执行并调用该回调, 回调返回后才恢复 `setAttribute` 调用之后的代码执行.

```js
class UserCard extends HTMLElement {
  // 静态 getter: 向 Blink 注册受监控属性白名单
  // 只有此处声明的属性, 其变化才会触发 attributeChangedCallback
  static get observedAttributes() {
    return ['name', 'role'];
  }

  constructor() {
    super();
    // attachShadow 在构造函数中调用是规范推荐的唯一合法时机
    // 此处创建 open 模式的 Shadow Root, 并将引用挂载到 this.shadowRoot
    this.attachShadow({ mode: 'open' });
  }

  // Blink 在 setAttribute / removeAttribute / HTML 解析器写入属性时同步触发此回调
  // name: 发生变化的属性名 (必须在 observedAttributes 中声明)
  // oldValue: 变化前的属性字符串值, 若属性为新增则为 null
  // newValue: 变化后的属性字符串值, 若属性被移除则为 null
  attributeChangedCallback(name, oldValue, newValue) {
    if (name === 'name') {
      // 直接操作 Shadow DOM 内部节点, 实现属性到视图的单向同步
      this.shadowRoot.querySelector('.name').textContent = newValue;
    }
  }

  connectedCallback() {
    // 元素进入活动文档树的首次渲染入口
    // 在此处执行 DOM 构建而非构造函数中, 是因为构造函数执行时元素尚未进入文档
    this.shadowRoot.innerHTML = `<span class="name"></span>`;
    // 用当前 name 属性值完成初始渲染
    this.shadowRoot.querySelector('.name').textContent = this.getAttribute('name');
  }
}

customElements.define('user-card', UserCard);

const card = document.createElement('user-card');
document.body.appendChild(card); // 触发 connectedCallback
card.setAttribute('name', 'Alice'); // 同步触发 attributeChangedCallback
// setAttribute 返回后, shadowRoot 内的 .name 已完成更新, 无任何异步延迟
```

---

## 2. ShadowDOM封装沙盒与物理拓扑隔离原理

### 2.1 影子树的内存拓扑与样式隔离原理

Shadow DOM 的本质并非一棵普通的隐藏 DOM 子树. 它是一个以 `ShadowRoot` 为根节点, **物理附着 (Attached)** 在宿主元素 (Shadow Host) 上的独立封装沙盒. 这一附着关系存储在宿主元素的内部私有 Slot 中, 而非 `childNodes` 链表.

从 Blink 渲染树的角度看, `ShadowRoot` 拥有独立的 **StyleSheetList** — 即一套完全独立的样式表集合. Blink 的样式解析器在为文档中的元素匹配 CSS 规则时, 会严格遵守如下隔离契约:

- **外部样式不渗透**: 宿主文档的 CSS 选择器无法穿透 Shadow 边界匹配到 Shadow Tree 内部节点. Blink 的选择器匹配算法在遭遇 Shadow 边界时会物理终止匹配路径.
- **内部样式不溢出**: Shadow Tree 内部定义的 CSS 规则 (包括 `<style>` 块) 其作用域被严格限定在该 Shadow Tree 内, 不会影响外部 Light DOM 中的任何元素.
- **CSS 变量例外**: CSS 自定义属性 (Custom Properties, 即 CSS Variables) 会穿透 Shadow 边界继承, 这是规范有意设计的主题化 (Theming) 通信通道.

```js
class StyledBox extends HTMLElement {
  constructor() {
    super();
    const root = this.attachShadow({ mode: 'open' });
    // Shadow Root 内部的 <style> 其选择器作用域严格限定于此 ShadowRoot
    // 外部文档中的 p { color: red } 对此处的 <p> 完全无效
    root.innerHTML = `
      <style>
        p { color: blue; } /* 仅作用于此 Shadow Tree 内的 <p> */
      </style>
      <p>Shadow 内部段落</p>
    `;
  }
}
customElements.define('styled-box', StyledBox);
```

---

### 2.2 open 与 closed 模式的物理安全防线

`attachShadow` 的 `mode` 选项决定了 `ShadowRoot` 引用的可达性:

**`mode: 'open'`**: Blink 将 `ShadowRoot` 引用写入宿主元素的公开 JS 属性 `element.shadowRoot`. 外部脚本可直接通过该属性获取引用并操作 Shadow Tree 内部节点.

**`mode: 'closed'`**: Blink 将 `ShadowRoot` 引用存储在引擎内部的私有 Slot 中, **不写入** `element.shadowRoot`. `element.shadowRoot` 将返回 `null`. 这使得不受信任的外部 JS 无法通过公开 API 探测或操控组件内部状态.

需要严格指出的是, `closed` 模式并非绝对不可穿透. 其防护边界有以下已知突破路径:

1. 组件自身的构造函数可将 `attachShadow` 的返回值 (即 `ShadowRoot`) 存储在外部可访问的变量中, 若该变量泄漏则防护失效.
2. 某些浏览器扩展通过 DevTools 协议 (CDP) 的特权访问层可绕过此限制.

因此, `closed` 模式的定位是**防范不受信任的第三方脚本**, 而非提供密码学意义上的安全隔离.

```js
// 使用 WeakMap 安全保存 closed Shadow Root 引用, 防止内存泄漏
// WeakMap 的键为元素实例, 当元素被 GC 时对应的 shadowRoot 引用自动释放
const shadowRoots = new WeakMap();

class SecureWidget extends HTMLElement {
  constructor() {
    super();
    // closed 模式: attachShadow 返回值不挂载到 this.shadowRoot
    // Blink 将此 ShadowRoot 存入引擎私有 Slot, 外部无法通过 element.shadowRoot 访问
    const shadow = this.attachShadow({ mode: 'closed' });
    shadowRoots.set(this, shadow); // 在类内部安全保存引用
    shadow.innerHTML = `<p>封装内容</p>`;
  }
}
customElements.define('secure-widget', SecureWidget);

const widget = document.createElement('secure-widget');
document.body.appendChild(widget);
console.log(widget.shadowRoot); // null — Blink 未写入公开属性
```

---

## 3. 插槽内容投影模型与事件树重定向拦截

### 3.1 Slot 复合模型的组合机理

Slot 机制的核心心智模型必须清晰建立: **被分发元素 (Slotted Elements) 的物理 DOM 归属始终保留在外部 Light DOM 中**, 它们仅仅是在渲染阶段被"投影 (Projected)"到 Shadow DOM 内对应 `<slot>` 占位符的渲染位置处. 这一区别对于理解样式作用域和事件归属至关重要.

`slot.assignedNodes()` 和 `slot.assignedElements()` 方法允许组件内部实时查询当前被分发到该 slot 的节点集合. `slotchange` 事件则在分发内容发生增删变更时触发.

```js
class TabPanel extends HTMLElement {
  constructor() {
    super();
    const root = this.attachShadow({ mode: 'open' });
    root.innerHTML = `
      <div class="panel">
        <slot></slot>  <!-- 默认 slot, 接收未命名分发内容 -->
      </div>
    `;

    const slot = root.querySelector('slot');

    // slotchange 在外部 Light DOM 中被分发节点发生增删时由 Blink 同步触发
    // 此时 slot.assignedNodes() 已反映最新的分发节点集合
    slot.addEventListener('slotchange', () => {
      const nodes = slot.assignedNodes({ flatten: true });
      // flatten: true 递归展开嵌套 slot 的分发内容
      console.log('当前分发节点数量:', nodes.length);
    });
  }
}
customElements.define('tab-panel', TabPanel);
```

---

### 3.2 CSS 作用域伪类与选择器的匹配边界

Shadow DOM 规范提供了三个专用 CSS 伪类/伪元素以处理跨 Shadow 边界的样式控制:

**`:host`** — 匹配 Shadow Tree 的宿主元素自身. 选择器作用于 Shadow Tree 内部样式表中, 向外匹配宿主.

```css
/* Shadow Tree 内部 <style> */
:host {
  display: block;    /* 设置宿主元素的外部布局行为 */
  border: 1px solid #ccc;
}

:host([disabled]) {
  opacity: 0.5;      /* 当宿主带有 disabled 属性时应用 */
}
```

**`:host-context(selector)`** — 在宿主的祖先节点链中匹配 `selector`. 常用于主题响应 (如暗色模式).

```css
/* 当宿主的祖先存在 .dark-theme 类时应用 */
:host-context(.dark-theme) {
  background: #333;
  color: #fff;
}
```

**`::slotted(selector)`** — 在 Shadow Tree 内部匹配通过 slot 分发进来的外部 Light DOM 元素. 其选择器能力存在**深度限制**: `::slotted()` 只能匹配被直接分发的顶层元素, 无法穿透匹配该元素的子孙节点. 这一限制由 CSS Scoping 规范明确规定, 原因是被 slotted 元素的子节点在渲染树中的归属仍是 Light DOM, 允许 Shadow 内部样式控制其子孙节点将违反 Light DOM 与 Shadow DOM 的样式归属界定.

```css
/* 匹配通过 slot 分发进来的 <p> 元素顶层节点 */
::slotted(p) {
  color: navy;
}

/* 以下写法无效 — 规范禁止 ::slotted() 后接后代选择器 */
/* ::slotted(p) span { color: red; } */
```

---

### 3.3 事件重定向与冒泡路径拓扑分析

当 Shadow DOM 内部的某个深层节点 (如 `<button>`) 触发事件并向上冒泡时, 事件在穿越 Shadow 边界传播到外部 Light DOM 时会发生**事件重定向 (Event Retargeting)**. 外部监听器观察到的 `event.target` 不再是 Shadow Tree 内部的原始触发节点, 而是该 Shadow Tree 的宿主元素.

这一行为的目的是**保护组件内部封装**: 外部消费方只应感知组件作为整体的事件, 而非组件内部实现细节.

`event.composedPath()` 方法突破了重定向的遮蔽, 返回事件从触发节点到 `window` 的**完整物理传播路径数组**, 包含穿越 Shadow 边界的所有节点引用. 对于 `closed` 模式的 Shadow Tree, 外部调用 `composedPath()` 时, Shadow Tree 内部节点的引用会被**过滤掉** (以维护封装性), 而 `open` 模式则暴露完整路径.

```js
class EventDemo extends HTMLElement {
  constructor() {
    super();
    const root = this.attachShadow({ mode: 'open' });
    root.innerHTML = `<button id="inner">点击</button>`;

    root.querySelector('#inner').addEventListener('click', (e) => {
      // 在 Shadow Tree 内部监听: target 为真实的 <button> 节点
      console.log('内部 target:', e.target); // <button id="inner">
    });
  }
}
customElements.define('event-demo', EventDemo);

const demo = document.createElement('event-demo');
document.body.appendChild(demo);

document.body.addEventListener('click', (e) => {
  // 在外部 Light DOM 监听: Blink 已将 target 重定向为宿主元素
  console.log('外部 target:', e.target); // <event-demo>

  // composedPath() 返回穿越 Shadow 边界的完整物理节点路径
  // [button#inner, shadow-root, event-demo, body, html, document, window]
  console.log('完整路径:', e.composedPath());
});
```

**特殊事件的 Shadow 边界截断行为**

`mouseenter` 和 `mouseleave` 等不冒泡的鼠标过渡事件在穿越 Shadow 边界时会被浏览器**物理截断**, 不会传播到外部. 对于需要跨越 Shadow 边界传播的自定义事件, 须同时设置 `bubbles: true` 和 `composed: true`:

```js
// 在 Shadow Tree 内部派发一个可穿透 Shadow 边界的自定义事件
const crossBoundaryEvent = new CustomEvent('user-selected', {
  bubbles: true,   // 允许冒泡传播
  composed: true,  // 允许穿透 Shadow DOM 边界
  detail: { userId: 42 }
});
this.shadowRoot.querySelector('button').dispatchEvent(crossBoundaryEvent);
// 外部 Light DOM 中的监听器可接收到此事件, target 被重定向为宿主元素
```

---

## 4. HTML模板离线常驻形态与高级表单边界穿透

### 4.1 HTMLTemplateElement 的 DocumentFragment 深度克隆

`<template>` 元素是 HTML Living Standard 中专门为组件化设计的**离线 DOM 容器**. 其核心特性是: 模板内部的全部子节点均被解析为一棵**惰性 (Inert) 的 DocumentFragment 离线树**, 挂载在模板元素的 `.content` 属性上, 而非作为 `childNodes` 存在.

这棵离线树的"惰性"体现在以下几个关键方面:

- `<img src="...">` 不发起任何网络请求
- `<script>` 不执行
- `<video autoplay>` 不播放

这一行为由 Blink 解析器实现: 在解析 `<template>` 内部内容时, 解析器切换为**离线解析模式 (Inert Parsing Mode)**, 所有需要"激活"资源的行为均被禁用. 节点仅作为纯粹的数据结构存在于内存中, 直至被克隆并插入活动文档.

`template.content.cloneNode(true)` 执行**深度克隆 (Deep Clone)**, 递归复制 DocumentFragment 及其全部子孙节点, 生成一棵全新的独立子树. 每次克隆的性能开销与模板树的节点数量成线性关系, 对于大批量实例化场景应将模板节点数量控制在最低限度.

```js
// 在 HTML 中定义离线模板
// <template id="card-tpl">
//   <div class="card">
//     <h2 class="title"></h2>
//     <p class="body"></p>
//   </div>
// </template>

class InfoCard extends HTMLElement {
  constructor() {
    super();
    // 获取离线模板元素的引用 — 此时其内部节点未发起任何网络请求或脚本执行
    const tpl = document.getElementById('card-tpl');

    // cloneNode(true): 深度克隆 content DocumentFragment
    // 每次实例化均生成一棵独立的节点树副本, 互不干扰
    const fragment = tpl.content.cloneNode(true);

    this.attachShadow({ mode: 'open' }).appendChild(fragment);
    // 克隆完成后 fragment 已被移入 Shadow Root, 原 template.content 保持不变
    // 可继续用于后续实例的克隆, 无需重新查询 DOM
  }

  connectedCallback() {
    this.shadowRoot.querySelector('.title').textContent = this.getAttribute('title') ?? '';
    this.shadowRoot.querySelector('.body').textContent = this.getAttribute('body') ?? '';
  }
}
customElements.define('info-card', InfoCard);
```

---

### 4.2 ElementInternals 属性机制与原生表单关联

传统 Web Components 的一个重大局限是其无法深度参与 HTML `<form>` 的原生数据收集与约束验证机制. `ElementInternals` API 是 HTML Living Standard 为解决此问题而引入的表单关联接口.

启用表单关联须满足两个条件:

1. 在类上声明静态属性 `static formAssociated = true`, 通知 Blink 将此自定义元素注册为表单关联元素.
2. 在构造函数中调用 `this.attachInternals()`, 获取与该元素实例绑定的 `ElementInternals` 对象.

`ElementInternals` 提供以下核心能力:

- **`setFormValue(value)`**: 向关联表单报告该组件的当前提交值. 表单提交时, 此值将以组件的 `name` 属性为键被包含在表单数据中.
- **`setValidity(flags, message, anchor)`**: 设置组件的约束验证状态, 使其参与原生表单验证流程.
- **`states`** 与 CSS **`:state()`** 伪类: 允许组件暴露自定义内部状态供外部 CSS 匹配.
- **`::part()`**: Shadow Parts 接口, 允许外部 CSS 通过 `part` 属性暴露 Shadow Tree 内部特定节点, 进行受控的外部皮肤定制.

```js
class RatingInput extends HTMLElement {
  // 声明此元素为表单关联元素
  // Blink 据此为其分配表单参与所需的内部 C++ 接口槽
  static formAssociated = true;

  #internals; // 私有字段保存 ElementInternals 引用
  #value = 0;

  constructor() {
    super();
    // attachInternals() 返回与此实例绑定的 ElementInternals 对象
    // 须在构造函数中调用, 在元素关联表单之前完成初始化
    this.#internals = this.attachInternals();

    const root = this.attachShadow({ mode: 'open' });
    root.innerHTML = `
      <div part="container">
        <button part="star" data-val="1">★</button>
        <button part="star" data-val="2">★</button>
        <button part="star" data-val="3">★</button>
      </div>
    `;

    root.addEventListener('click', (e) => {
      const val = e.target.dataset.val;
      if (!val) return;
      this.#value = Number(val);
      // 向关联的父级 <form> 实时提报此组件的当前值
      // 表单提交时, 此值将以 this.getAttribute('name') 为键出现在 FormData 中
      this.#internals.setFormValue(String(this.#value));

      // 通过 ElementInternals.states 设置自定义内部状态
      // 外部 CSS 可使用 rating-input:state(rated) 选择器响应此状态
      this.#internals.states.add('rated');
    });
  }
}
customElements.define('rating-input', RatingInput);
```

```css
/* 外部 CSS 通过 ::part() 定制 Shadow Parts 暴露的内部节点 */
/* part="star" 节点被 Shadow Parts 接口暴露给外部选择器 */
rating-input::part(star) {
  font-size: 2rem;
  color: gold;
}

/* :state() 伪类响应 ElementInternals.states 中的自定义状态 */
rating-input:state(rated) {
  outline: 2px solid green;
}
```

---

## 5. 原生实战演练与企业级高维选择边界对垒

### 5.1 `<user-card>` 工业级原生组件的完整实现

以下代码整合了本文所有核心机制: 离线模板深度克隆, Shadow DOM 样式隔离, 属性观测与状态同步, `ElementInternals` 表单关联以及自定义事件安全上报.

```html
<!-- 离线模板定义: 解析器以惰性模式处理此节点, img 不发起请求 -->
<template id="user-card-tpl">
  <style>
    :host {
      display: inline-flex;
      align-items: center;
      gap: 12px;
      padding: 12px 16px;
      border-radius: 8px;
      border: 1px solid #e0e0e0;
      font-family: sans-serif;
    }
    :host([selected]) {
      border-color: #1a73e8;
      background: #e8f0fe;
    }
    .avatar {
      width: 40px;
      height: 40px;
      border-radius: 50%;
      object-fit: cover;
    }
    .info { display: flex; flex-direction: column; }
    .name { font-weight: 600; font-size: 0.95rem; }
    .role { font-size: 0.8rem; color: #666; }
    button[part="select-btn"] {
      margin-left: auto;
      padding: 4px 12px;
      border: none;
      border-radius: 4px;
      background: #1a73e8;
      color: #fff;
      cursor: pointer;
    }
  </style>
  <!-- part 属性将此 button 节点暴露给外部 ::part() CSS 选择器 -->
  <img class="avatar" alt="avatar" part="avatar">
  <div class="info">
    <span class="name"></span>
    <span class="role"></span>
  </div>
  <button part="select-btn">选择</button>
</template>
```

```js
class UserCard extends HTMLElement {
  static formAssociated = true;

  // 声明受监控属性白名单 — 只有此处列出的属性变化才会触发 attributeChangedCallback
  static get observedAttributes() {
    return ['name', 'role', 'avatar', 'selected'];
  }

  #internals;
  #root;

  constructor() {
    super();
    // 获取 ElementInternals — 在此绑定表单关联接口
    this.#internals = this.attachInternals();

    // 克隆离线模板 — 深度复制 DocumentFragment, 与原始模板树完全独立
    const tpl = document.getElementById('user-card-tpl');
    const fragment = tpl.content.cloneNode(true);

    // 创建 open Shadow Root 并挂载克隆节点
    this.#root = this.attachShadow({ mode: 'open' });
    this.#root.appendChild(fragment);

    // 内部 select 按钮的点击事件
    this.#root.querySelector('button').addEventListener('click', () => {
      this.toggleAttribute('selected');
    });
  }

  // Blink 在属性值变化时同步调用此回调 — 执行于 setAttribute 的调用栈中
  attributeChangedCallback(attrName, _oldVal, newVal) {
    switch (attrName) {
      case 'name':
        this.#root.querySelector('.name').textContent = newVal ?? '';
        // 将组件的 name 属性值同步为表单提交值
        this.#internals.setFormValue(newVal ?? '');
        break;
      case 'role':
        this.#root.querySelector('.role').textContent = newVal ?? '';
        break;
      case 'avatar':
        // 仅在 connectedCallback 之后 img 才会真正发起网络请求
        this.#root.querySelector('.avatar').src = newVal ?? '';
        break;
      case 'selected': {
        // 通过 ElementInternals.states 同步选中状态供外部 CSS :state() 使用
        const isSelected = newVal !== null;
        isSelected
          ? this.#internals.states.add('selected')
          : this.#internals.states.delete('selected');

        // 派发穿越 Shadow 边界的自定义事件, 通知外部消费方选中状态变化
        this.dispatchEvent(new CustomEvent('selection-change', {
          bubbles: true,
          composed: true,  // 允许穿透 Shadow 边界传播
          detail: { selected: isSelected, name: this.getAttribute('name') }
        }));
        break;
      }
    }
  }

  connectedCallback() {
    // 元素进入活动文档后, 用当前属性完成首次渲染
    // 此处调用 attributeChangedCallback 未覆盖的初始化逻辑
    const avatar = this.getAttribute('avatar');
    if (avatar) this.#root.querySelector('.avatar').src = avatar;
  }
}

customElements.define('user-card', UserCard);
```

**使用示例**:

```html
<form id="selection-form">
  <user-card name="Alice Chen" role="工程师" avatar="/avatars/alice.jpg"></user-card>
  <user-card name="Bob Liu"   role="设计师" avatar="/avatars/bob.jpg"></user-card>
</form>

<script>
  document.getElementById('selection-form').addEventListener('selection-change', (e) => {
    // event.target 已被 Blink 重定向为宿主 <user-card> 元素
    // e.detail 包含组件内部通过 CustomEvent detail 传递的状态数据
    console.log('选中用户:', e.detail.name, '状态:', e.detail.selected);
  });
</script>
```

---

### 5.2 Web Components 与 React 以及 Vue 的工程选择边界

两套技术栈的本质差异源于其解决的问题域不同, 而非孰优孰劣的简单判断. 以下从三个维度进行严格的架构级对垒分析.

**维度一 — 技术分野的根本成因**

Web Components 是 W3C 标准化的**浏览器原生能力**, 其运行不依赖任何 JavaScript 框架运行时. React 和 Vue 是**应用层框架**, 核心价值在于声明式数据驱动的 UI 状态管理, 需携带各自的运行时引擎 (React runtime, Vue reactivity system).

这一根本差异决定了两者面向的问题域:

- Web Components 解决的是**跨框架、跨版本的组件封装与分发**问题
- React/Vue 解决的是**复杂单页应用中的状态管理与声明式 UI 同步**问题

**维度二 — 应用场景对垒**

| 场景 | Web Components | React / Vue |
|---|---|---|
| 企业级跨框架通用 UI 组件库 | 首选 — 组件以标准 HTML 元素形式发布, 可在任意技术栈中无缝使用 | 不适合 — 输出物强绑定特定框架 |
| 微前端架构的子应用沙盒隔离 | 首选 — Shadow DOM 提供天然的 CSS 与 DOM 隔离边界 | 需额外机制实现隔离 |
| 无编译环境的零依赖热插拔挂载 | 首选 — 仅需浏览器原生支持 | 不适合 — 依赖打包/编译工具链 |
| 重度业务逻辑的复杂单页应用 | 不适合 — 缺乏成熟的响应式状态管理与数据流图谱 | 首选 — 成熟的生态与 DevTools 支撑 |
| 大规模团队协作的组件化开发 | 工程支持薄弱 | 首选 — 完善的 TypeScript 集成, 组件文档工具, 测试框架 |

**维度三 — 运行时性能消耗对垒**

Web Components 的 DOM 操作直接委托给 Blink 的 C++ 实现, 无额外 JS 层开销. 在高频 DOM 变更场景下, 其性能上限高于任何依赖 Virtual DOM Diff 的框架实现.

React 和 Vue 的 Virtual DOM Reconciliation 算法在绝大多数典型场景下提供了足够优秀的性能, 但其不可避免地引入了:

1. **算法计算开销**: 每次状态变更需执行新旧 Virtual DOM 树的 Diff 计算
2. **框架运行时体积**: React 运行时约 45KB gzipped, 对首屏加载性能存在不可忽视的影响

**架构选型结论**:

- 若目标是构建**设计系统底座**或**跨框架 UI 组件库**, Web Components 是当前唯一能实现真正框架无关的标准化方案.
- 若目标是构建**数据驱动的复杂业务应用**, React/Vue 提供了 Web Components 无法替代的状态管理能力与工程生态.
- 两者并非互斥关系. 成熟的企业级架构往往是**Web Components 作为跨框架底层原子组件**,**React/Vue 作为应用层业务组件**的协同组合.

---

## 6. 技术附录

### 规范术语、Blink 行为常数与底层对象映射速查表

| 术语 / API | 类型 | 定义 | 触发时机 / 可达路径 | 核心作用 |
|---|---|---|---|---|
| **Shadow Host** | 规范术语 | 承载 Shadow Tree 的宿主元素, 是 Light DOM 与 Shadow DOM 的物理边界节点 | 调用 `element.attachShadow()` 后, 该 element 即成为 Shadow Host | 作为 Shadow Tree 的挂载锚点, 事件重定向的外部可见目标 |
| **Shadow Root** | 规范术语 | Shadow Tree 的根节点, 继承自 `DocumentFragment`, 由 `attachShadow()` 创建并返回 | `element.attachShadow({ mode })` 的返回值; `open` 模式下亦可通过 `element.shadowRoot` 访问 | 封装沙盒的物理根容器, 持有独立的样式表集合与子节点树 |
| **Light DOM** | 规范术语 | Shadow Host 在宿主文档中的普通子节点集合, 与 Shadow Tree 相对. 这些节点可通过 `<slot>` 被投影到 Shadow Tree 中渲染 | 任意直接编写或 `appendChild` 到宿主元素的子节点 | slot 分发的内容来源, 其 DOM 归属与样式归属均属于宿主文档 |
| **Element Upgrade** | 规范术语 | 将已存在于 DOM 中的未定义元素 (Undefined Element) 原地升级为完整自定义元素实例的过程 | `customElements.define()` 调用时, Blink 自动对当前文档中已存在的同名元素触发 | 解决 HTML 解析先于 `define()` 调用时的元素初始化问题 |
| **Event Retargeting** | 规范术语 | 事件从 Shadow Tree 内部节点向上冒泡穿越 Shadow 边界时, 外部监听器看到的 `event.target` 被自动替换为 Shadow Host 的行为 | 任何在 Shadow Tree 内部触发并设置了 `bubbles: true` 的事件穿越边界时自动发生 | 保护 Shadow DOM 封装性, 防止外部代码依赖组件内部 DOM 结构 |
| **Form Associated** | 规范术语 | 通过 `static formAssociated = true` 与 `attachInternals()` 使自定义元素参与原生 `<form>` 数据收集与约束验证的机制 | 声明后, 组件实例化时 Blink 为其分配表单关联内部接口 | 打破 Web Components 与原生表单的隔离壁垒 |
| **`customElements.define`** | 底层方法 | 向当前 `Window` 的 `CustomElementRegistry` 注册自定义元素名称到构造函数的映射 | 任意时机主动调用; 注册完成后触发 Element Upgrade | 元素注册的唯一入口, 建立名称到类构造函数的 Blink 内部映射 |
| **`attachShadow()`** | 底层方法 | 在调用元素上创建并挂载一棵新的 Shadow Tree, 返回其 `ShadowRoot` | 规范推荐仅在构造函数中调用一次; 重复调用抛出 `DOMException` | 创建样式与 DOM 封装沙盒, `mode` 决定外部 JS 的引用可达性 |
| **`ElementInternals`** | 底层对象 | 通过 `this.attachInternals()` 获取的与元素实例绑定的接口对象, 提供表单关联、状态管理等原生表单能力 | `static formAssociated = true` 声明后, 在构造函数中调用 `this.attachInternals()` | 提供 `setFormValue()`, `setValidity()`, `states` 等原生表单参与接口 |
| **`composedPath()`** | 底层方法 | 返回事件从触发节点到 `window` 的完整物理传播路径节点数组, 包含穿越 Shadow 边界的所有节点 | 在任意事件监听回调中调用 `event.composedPath()` | 绕过 Event Retargeting 获取事件在 Shadow DOM 中的真实触发源 |
| **`::part()`** | CSS 伪元素 | Shadow Parts 外部皮肤定制接口. Shadow Tree 内部节点通过 `part="name"` 属性暴露自身, 外部 CSS 通过 `host-element::part(name)` 进行受控样式注入 | Shadow Tree 内部节点声明 `part` 属性后, 外部 CSS 即可使用 `::part()` 选择器匹配 | 在维护封装性的前提下提供受控的外部主题化定制通道 |
| **`slot.assignedNodes()`** | 底层方法 | 返回当前被分发到该 `<slot>` 占位符的 Light DOM 节点数组. `{ flatten: true }` 选项递归展开嵌套 slot | 在 `slotchange` 事件回调或任意时机主动查询 | 允许 Shadow Tree 内部感知并响应外部 Light DOM 内容的动态变化 |
| **`customElements.whenDefined`** | 底层方法 | 返回一个 Promise, 在指定名称的自定义元素完成注册后 resolve | 主动调用; Promise 决议时机为对应 `define()` 调用完成之时 | 异步脚本加载场景下, 为 Element Upgrade 提供可靠的流程同步点 |

---

*本文档基于 DOM Living Standard 及 HTML Living Standard 最新规范撰写, 代码示例默认运行于 ECMAScript 严格模式下.*
