# 第十七章: Web APIs 核心基石 (上篇)

> 本文档面向具备中阶基础的开发者, 系统推导 DOM 流式操作, 高性能异步观测以及多线程离线架构的底层原理。所有代码示例默认运行于严格模式, 规范基准为最新 DOM Living Standard, HTML Living Standard 及 PWA 核心 W3C 规范。

---

## 目录

1. [DOM & CSSOM 的现代编排与流式操作](#1-dom--cssom-的现代编排与流式操作)
2. [工业级四大 Observer 全家桶的异同与微观调度](#2-工业级四大-observer-全家桶的异同与微观调度)
3. [现代多线程沙盒与离线应用架构](#3-现代多线程沙盒与离线应用架构)
4. [附录: 规范抽象概念与调度机制速查表](#4-附录)

---

## 1. DOM & CSSOM 的现代编排与流式操作

### 1.1 跨语言边界的底层内存模型

#### C++ 常驻对象层

浏览器渲染引擎 Blink 使用 C++ 构建了整棵 DOM Tree 和 CSSOM Tree。每一个 HTML 元素在 Blink 内部对应一个继承自 `Node` 基类的 C++ 对象, 例如 `<div>` 对应 `HTMLDivElement`, `<span>` 对应 `HTMLSpanElement`。这些 C++ 对象常驻于 Blink 自己管理的托管堆（Oilpan Heap）中, 生命周期完全独立于 V8 的 JavaScript 堆。

```
Blink C++ 堆 (Oilpan Heap)
┌──────────────────────────────────────────────┐
│  Node (基类)                                  │
│  ├── parentNode*  ──────────────────────────►│Node*
│  ├── firstChild*  ──────────────────────────►│Node*
│  ├── nextSibling* ──────────────────────────►│Node*
│  └── [Element 子类字段, style, layout 等]    │
│                                              │
│  Element : Node                              │
│  ├── tagName                                 │
│  ├── attributes[]                            │
│  └── shadowRoot*                             │
└──────────────────────────────────────────────┘
```

CSSOM 的根结构 `CSSStyleSheet` 及其内部所有 `CSSRule` 对象, 同样以 C++ 对象形态居住于同一 Oilpan Heap 中。Blink 在每次样式重计算（Style Recalculation）时遍历这些对象并输出 `ComputedStyle`, 后者也是一个引用计数的 C++ 对象。

#### V8 JS Wrapper 对象层

当 JavaScript 代码首次访问某个 DOM 节点时——例如 `document.getElementById('app')`——V8 并不会重新创建一个 C++ 对象, 而是为该 C++ `Element` 实例创建一个**轻量 JS Wrapper Object（影子对象）**, 两者之间通过两个隐藏内部字段绑定：

```
V8 Heap (JS 堆)
┌─────────────────────────────────────────────┐
│  JS Wrapper Object (JSObject)               │
│  ├── [[InternalField 0]]: 原始指针 ─────────┼──► Blink C++ Element*
│  ├── [[InternalField 1]]: 类型标记/引用计数  │    (Oilpan Heap 中的地址)
│  └── 原型链: HTMLDivElement.prototype       │
└─────────────────────────────────────────────┘
```

- **InternalField 0** 存储一枚指向对应 C++ 对象的原始指针（raw pointer）。每当 JS 调用如 `el.style.color = 'red'` 时, V8 会通过该指针跨越语言边界, 直接调用 Blink C++ 侧的 setter。
- **InternalField 1** 通常存储包装类型标记或配合 Oilpan 追踪引用使用的元数据。

这一机制是 DOM 操作性能的基石: JS 不持有任何 DOM 数据副本, 所有读写都是通过该指针对 C++ 对象的直接操作。

#### Oilpan 与 V8 GC 的协同追踪

当 JS 侧不再持有某个 Wrapper Object 的引用时, V8 GC 理论上可以回收该 Wrapper。然而 Blink C++ 侧的 `Element*` 对象是否也可以回收, 取决于 DOM Tree 结构——只要节点仍在 DOM 树中, 它就永远不会被 Oilpan 回收。

这就引出了两套 GC 必须协同工作的核心问题：**防止悬空指针（Dangling Pointer）与孤立内存（Orphaned Memory）**。

Blink 与 V8 通过如下机制实现跨堆追踪：

1. **Wrapper Tracing（包装对象追踪）**: Oilpan 在执行标记（Mark）阶段时, 会将所有存活的 C++ DOM 对象持有的 JS Wrapper 引用汇报给 V8 的 GC 根集（Root Set）, 防止 V8 错误回收仍被 C++ 侧引用的 Wrapper。

2. **V8 → Oilpan 方向**: 当 JS Wrapper 持有 `InternalField 0` 中的原始 C++ 指针时, V8 GC 通过 `EmbedderHeapTracer` 接口将此指针通知给 Oilpan, 确保 C++ 对象不会被提前回收（避免悬空指针）。

3. **DOM 树移除后**: 若一个节点被 `removeChild()` 从 DOM 树摘除, 且 JS 侧也不再持有其 Wrapper 引用, 两套 GC 协同将在各自的下一个 GC 周期中安全回收双侧内存。

```
[追踪引用图谱示意]

V8 GC Root
  │
  ▼
JS Wrapper ──[InternalField 0]──► C++ Element (Oilpan)
                                        │
                                   parentNode*
                                        │
                                        ▼
                                   C++ ParentElement ...

Oilpan 标记阶段: 从 C++ 根出发遍历整棵 DOM 树,
将所有存活节点对应的 JS Wrapper 标记为可达,
通知 V8 不得回收这些 Wrapper。
```

Note: *Oilpan 于 2021 年正式合并入 V8 项目（cppgc），两套 GC 的协调边界在持续演进, 但跨堆追踪的核心机制不变。*

---

### 1.2 几何属性与强制同步布局（Forced Synchronous Layout）的灾难

#### 为什么读取 `offsetHeight` 必须立即触发重排

现代浏览器的渲染管线（Rendering Pipeline）是异步批处理的：

```
JS 执行 → Style Recalc → Layout → Paint → Composite
```

浏览器不会每次 DOM 写操作后立即重新布局, 而是将 DOM 修改标记为**布局脏（Layout Dirty）**, 等待下一帧统一执行 `UpdateLayout`。

然而, 几何属性（`offsetWidth`, `offsetHeight`, `clientTop`, `getBoundingClientRect()`, `scrollTop` 等）依赖**最新的布局结果**才能返回准确值。当 JS 读取这些属性时, 浏览器必须执行 Blink 内部的 `Document::UpdateStyleAndLayout()` 抽象操作, 强制在当前 JS 执行上下文中同步完成：

```
1. 遍历 dirty 样式节点, 执行 Style Recalculation
2. 遍历 dirty 布局节点, 执行 Layout Tree 重建
3. 计算所有盒模型尺寸与位置
4. 将结果写入 LayoutObject 缓存
5. 返回 JS 请求的几何值
```

这一强制同步执行破坏了渲染管线的异步批处理假设, 使主线程在 JS 执行阶段就承担了本应延迟的布局开销, 称为**强制同步布局（Forced Synchronous Layout）**。

#### 布局抖动（Layout Thrashing）的高频灾难

以下代码演示了在 `requestAnimationFrame` 内部, 因"先写 DOM, 再读几何属性"循环导致的经典布局抖动：

```javascript
const boxes = document.querySelectorAll('.box'); // 获取所有 .box 元素引用

function resizeAllBoxesWrong() {
  // rAF 回调在浏览器已完成上一帧布局后调用, 此时 Layout 是干净的
  requestAnimationFrame(() => {
    boxes.forEach((box) => {
      // 【写操作】修改 width: 触发 Layout dirty 标记, 但尚未实际重排
      box.style.width = (box.offsetWidth + 10) + 'px';
      // ↑ 注意: 这一行同时包含"读"与"写":
      //   box.offsetWidth  → 此时 Layout 已被上一行标脏, 浏览器被迫
      //                      立即执行 UpdateStyleAndLayout(), 触发同步重排 #1
      //   box.style.width = → 写入新宽度, 再次标脏 Layout
      //
      // 下一次循环迭代时, offsetWidth 再次读取 dirty 的 Layout,
      // 触发同步重排 #2, #3, ..., #N
      //
      // 若 boxes.length = 100, 则本帧内发生 100 次同步重排
      // 每次重排的代价: 遍历整棵 Layout Tree, 重新计算所有受影响的盒模型
      // 100 次累积耗时可达 300~500ms, 远超 16.6ms 的帧时间预算
    });
  });
}

resizeAllBoxesWrong();
```

**逐帧推导耗时**:

```
帧时间预算: 16.6ms (60fps)

第 1 次循环迭代:
  读 box[0].offsetWidth  → UpdateStyleAndLayout() ~3ms
  写 box[0].style.width  → Layout dirty

第 2 次循环迭代:
  读 box[1].offsetWidth  → UpdateStyleAndLayout() ~3ms (重排整棵树)
  写 box[1].style.width  → Layout dirty

...第 N 次迭代:
  N × ~3ms = 300ms+ (N=100)

结果: 页面冻结, 帧率从 60fps 跌至 3fps 以下
```

#### 工业级重构方案: 读写分离

正确做法是将所有**读操作**批量在所有**写操作**之前完成, 确保布局只被标脏一次, 且只在帧尾由渲染管线统一执行：

```javascript
const boxes = document.querySelectorAll('.box');

function resizeAllBoxesCorrect() {
  requestAnimationFrame(() => {
    // ── 阶段 1: 批量读 ──────────────────────────────────────────────
    // 此时 Layout 是干净的 (上一帧已完成布局), 所有读操作直接命中缓存
    // 不触发任何 UpdateStyleAndLayout()
    const widths = Array.from(boxes).map((box) => box.offsetWidth);

    // ── 阶段 2: 批量写 ──────────────────────────────────────────────
    // 所有写操作连续执行, Layout 仅被标脏一次
    // 实际的 UpdateStyleAndLayout() 推迟到本帧结束由渲染管线统一处理
    boxes.forEach((box, i) => {
      box.style.width = (widths[i] + 10) + 'px';
    });

    // 本帧仅发生: 0 次同步重排 + 1 次异步批处理重排
    // 总耗时: ~3ms, 远低于 16.6ms 帧时间预算
  });
}

resizeAllBoxesCorrect();
```

**使用 `DocumentFragment` 批量离线构建节点**（适用于大量节点插入场景）:

```javascript
function appendManyItems(container, dataList) {
  // DocumentFragment 是一个轻量的脱离文档的 DOM 容器
  // 对其进行的所有操作均不触发主文档的 Layout 或 Paint
  const fragment = document.createDocumentFragment();

  dataList.forEach((text) => {
    const li = document.createElement('li');
    li.textContent = text;
    // 所有插入操作发生在离线 Fragment 中, 零重排代价
    fragment.appendChild(li);
  });

  // 仅此一次 DOM 插入触发一次 Layout dirty 标记
  // N 个节点的插入代价 = 1 次批量重排, 而非 N 次
  container.appendChild(fragment);
}
```

---

### 1.3 高级流式节点操作: `Range` 与 `Selection` API

#### 规范抽象

`Range` 是 DOM Living Standard 定义的一种**半开区间**抽象, 精确描述文档中任意一段连续内容。一个 Range 由两个边界点（Boundary Point）定义：

```
Boundary Point = (Node container, unsigned long offset)

- 若 container 是 Text 节点, offset 表示字符位置
- 若 container 是 Element 节点, offset 表示子节点索引
```

`Selection` 代表用户当前的文本选区, 可通过 `window.getSelection()` 获取, 内部持有一个或多个 `Range` 对象（现代浏览器通常只支持单个 Range）。

#### 高性能富文本高亮系统

以下代码实现一个无第三方依赖的高亮系统, 核心难点在于处理**跨节点选区**——选区起点和终点分别落在不同的 Text 节点甚至不同层级的 DOM 节点上：

```javascript
// ── 高亮核心模块 ────────────────────────────────────────────────────────────

/**
 * 对当前用户选区应用高亮包裹, 保持原有 DOM 拓扑完整。
 * 处理跨节点（兄弟节点, 父子节点交叉）的复杂选区。
 */
function applyHighlight(color = '#FFD700') {
  const selection = window.getSelection();

  // 无有效选区时提前退出: selectionType 'None' 或 'Caret'(光标无选择)
  if (!selection || selection.rangeCount === 0 || selection.isCollapsed) return;

  // 获取第一个 Range (规范允许多 Range, 但浏览器实现均限制为 1 个)
  const range = selection.getRangeAt(0);

  // cloneRange() 创建一个独立副本, 不影响用户可见的选区状态
  // 后续对 range 的结构性操作（extractContents）会破坏原始 Range,
  // 因此需要在操作前记录边界信息
  const rangeClone = range.cloneRange();

  // extractContents() 将选区内的 DOM 节点从文档中"剪出", 返回 DocumentFragment
  // 这一操作会自动处理边界节点的拆分:
  //   - 若起点在 Text 节点中间, 则 splitText() 该节点, 只取右半部分
  //   - 若终点在 Text 节点中间, 则 splitText() 该节点, 只取左半部分
  //   - 跨节点时, 递归地将所有中间节点完整取出
  const extractedFragment = range.extractContents();

  // 创建高亮容器 <mark> 标签 (语义化选择, 符合 HTML Living Standard)
  const highlightMark = document.createElement('mark');
  highlightMark.style.backgroundColor = color;
  highlightMark.style.borderRadius = '2px';

  // 将剪出的内容装入 <mark>, 保留原有节点树结构
  // 若选区跨越多个节点, extractedFragment 内部包含完整的子树
  highlightMark.appendChild(extractedFragment);

  // 将包裹好的 <mark> 插回 Range 的起始位置
  // 此时 range 已被 extractContents() 折叠为一个光标, insertNode 精确定位
  range.insertNode(highlightMark);

  // 清除选区, 避免浏览器仍显示蓝色高亮选区与 <mark> 背景色叠加
  selection.removeAllRanges();

  // 将光标放置到 <mark> 之后, 提供流畅的用户体验
  const postRange = document.createRange();
  postRange.setStartAfter(highlightMark);
  postRange.collapse(true); // 折叠为光标
  selection.addRange(postRange);
}

// ── 跨节点选区的边界修复 ──────────────────────────────────────────────────

/**
 * normalize() 是 DOM Living Standard 定义的方法:
 * 合并相邻的空 Text 节点, 修复 extractContents/insertNode 可能产生的碎片 Text 节点。
 * 应在高亮操作完成后调用, 确保 DOM 拓扑健康。
 */
function repairDOMAfterHighlight(container) {
  // normalize() 遍历子树, 将所有相邻 Text 节点合并为一个
  // 避免 Range 偏移量因 Text 碎片化而失效
  container.normalize();
}

// ── 事件绑定入口 ────────────────────────────────────────────────────────────

const editor = document.getElementById('editor');

// 使用 mouseup 而非 mousedown: 选区在 mouseup 时才最终确定
editor.addEventListener('mouseup', () => {
  applyHighlight('#FFD700');
  repairDOMAfterHighlight(editor);
});

// 支持键盘选区 (Shift + 方向键)
editor.addEventListener('keyup', (e) => {
  // 仅当键盘操作可能改变选区时才处理
  if (e.shiftKey || e.key === 'End' || e.key === 'Home') {
    applyHighlight('#FFD700');
    repairDOMAfterHighlight(editor);
  }
});
```

**跨节点选区的内部处理流程**:

```
原始 DOM:
  <p>Hello <strong>World</strong> Today</p>
       ↑text[0]  ↑text[1]          ↑text[2]

用户选区: "lo Wor" (跨越 text[0] 的尾部和 text[1] 的头部)

range.startContainer = text[0], startOffset = 3  ("Hel" | "lo ")
range.endContainer   = text[1], endOffset = 3    ("Wor" | "ld")

extractContents() 内部执行:
  1. splitText(text[0], 3) → ["Hel", "lo "]  取右半 "lo "
  2. splitText(text[1], 3) → ["Wor", "ld"]   取左半 "Wor"
  3. 返回 Fragment: ["lo ", <strong>"Wor"</strong>]

insertNode(<mark>["lo ", <strong>"Wor"</strong>]</mark>) 后 DOM:
  <p>Hel<mark>lo <strong>Wor</strong></mark><strong>ld</strong> Today</p>

normalize() 后:
  相邻 <strong> 节点无法合并 (结构不同), 但碎片 Text 节点被合并
```

---

## 2. 工业级四大 Observer 全家桶的异同与微观调度

### 2.1 MutationObserver: 微任务级的 DOM 监控

#### 规范级定位

`MutationObserver` 的回调函数属于**微任务（Microtask）**。这是其与 `addEventListener` 中事件回调（宏任务来源）的根本区别。

根据 HTML Living Standard 的 Microtask Checkpoint 定义：
- 每个宏任务（Task）执行结束后, 事件循环会立即执行 **Microtask Checkpoint**, 排空整个微任务队列。
- `MutationObserver` 的回调被推入微任务队列, 因此在当前 Task 结束后, 但在下一次渲染前, 必然被执行。

```
事件循环时序:

[宏任务: Script] → [Microtask Checkpoint]
                       ├── Promise.then 回调
                       ├── queueMicrotask 回调
                       └── MutationObserver 回调  ← 在此处执行
→ [Update the Rendering]
→ [下一个宏任务]
```

#### 内部批处理机制

当在一个同步代码块中连续修改 DOM 1000 次时, `MutationObserver` 不会触发 1000 次回调, 而是将所有变更记录打包为一个 `MutationRecord[]` 数组, 在 Microtask Checkpoint 时一次性传入回调：

```
同步代码块执行期间:
  DOM 修改 #1 → 创建 MutationRecord #1, 追加至观测者的通知队列
  DOM 修改 #2 → 创建 MutationRecord #2, 追加至观测者的通知队列
  ...
  DOM 修改 #1000 → 创建 MutationRecord #1000, 追加至观测者的通知队列
                   同时: 若队列从空变非空, 向微任务队列注册一次回调 (仅注册一次)

宏任务结束, 进入 Microtask Checkpoint:
  执行 MutationObserver 回调, 传入 [MutationRecord × 1000]
  → 一次回调处理所有变更, 批处理代价最优
```

```javascript
const targetNode = document.getElementById('target');

const observer = new MutationObserver((mutationRecords, observerRef) => {
  // mutationRecords: MutationRecord[], 本次 Microtask Checkpoint 中
  // 累积的所有 DOM 变更记录的数组
  // 无论同步修改了多少次 DOM, 此回调仅被调用一次

  mutationRecords.forEach((record) => {
    // record.type: 'childList' | 'attributes' | 'characterData'
    // record.addedNodes: 本次变更中新增的节点列表
    // record.removedNodes: 本次变更中移除的节点列表
    // record.oldValue: 若配置了 attributeOldValue/characterDataOldValue, 则记录旧值
    console.log(`[MutationObserver] type=${record.type}`, record);
  });

  // takeRecords() 可在回调尚未触发时, 手动从队列中取出并清空已积累的记录
  // 常用于在 disconnect() 前确保不遗漏任何变更
  // 此处演示用法: 实际业务中应根据需要调用
  // const pending = observerRef.takeRecords();
});

observer.observe(targetNode, {
  childList: true,       // 监控直接子节点的增删
  subtree: true,         // 监控整个子树
  attributes: true,      // 监控属性变更
  characterData: true,   // 监控 Text 节点内容变更
  attributeOldValue: true,     // 记录属性的旧值
  characterDataOldValue: true, // 记录文本的旧值
});

// 不再需要监控时必须调用 disconnect(), 否则产生内存泄漏 (见 2.5 节)
// observer.disconnect();
```

---

### 2.2 IntersectionObserver: 布局阶段的高性能交叉监测

#### 规范级定位

`IntersectionObserver` 的回调在 HTML Living Standard 定义的 **Update the rendering** 步骤中执行, 具体位于 Layout 完成之后, Paint 开始之前。

```
Update the Rendering 阶段时序:

Style Recalculation
    ↓
Layout
    ↓
IntersectionObserver 回调  ← 在此处执行 (Layout 结果已可用)
    ↓
ResizeObserver 回调
    ↓
Paint
    ↓
Composite
```

这一设计的关键优势：由于回调在 Layout 之后执行, 它可以直接读取最新的交叉矩形数据, 且**完全绕开了主线程上的 scroll 事件风暴**——传统 `scroll` 事件是宏任务, 在高频滚动时每帧可触发数十次, 而 IntersectionObserver 每帧至多触发一次回调。

#### 工业级图片懒加载与无限滚动

```javascript
// ── 图片懒加载 ──────────────────────────────────────────────────────────────

// rootMargin: 在视口边界外 200px 处提前触发回调 (预加载)
// threshold: 0 表示元素边缘刚进入 rootMargin 范围即触发
const lazyImageObserver = new IntersectionObserver(
  (entries, obs) => {
    entries.forEach((entry) => {
      // entry.isIntersecting: 元素当前是否与根（视口）交叉
      // entry.intersectionRatio: 交叉比例 [0, 1]
      if (!entry.isIntersecting) return;

      const img = entry.target;
      // data-src 存储真实图片 URL, 避免页面加载时全量请求
      const realSrc = img.dataset.src;
      if (!realSrc) return;

      // 触发真实图片加载
      img.src = realSrc;
      img.removeAttribute('data-src');

      // 图片已加载, 取消对该元素的观测, 释放回调触发的开销
      obs.unobserve(img);
    });
  },
  {
    root: null,          // null 表示使用浏览器视口作为根
    rootMargin: '200px', // 视口向外扩展 200px, 实现预加载
    threshold: 0,        // 元素任意像素进入扩展根区域即触发
  }
);

// 批量注册所有懒加载图片
document.querySelectorAll('img[data-src]').forEach((img) => {
  lazyImageObserver.observe(img);
});

// ── 无限滚动骨架屏 ─────────────────────────────────────────────────────────

const sentinel = document.getElementById('scroll-sentinel'); // 列表底部的哨兵元素
let isFetching = false; // 防止重复请求的门控标志

const infiniteScrollObserver = new IntersectionObserver(
  async (entries) => {
    const entry = entries[0];

    // 哨兵元素不可见, 或正在请求中: 提前退出
    if (!entry.isIntersecting || isFetching) return;

    isFetching = true;
    showSkeletonScreen(); // 显示骨架屏占位

    try {
      const newItems = await fetchNextPage(); // 异步请求下一页数据
      appendItemsToList(newItems);            // 将新数据节点追加到列表
    } finally {
      hideSkeletonScreen(); // 无论成功失败都关闭骨架屏
      isFetching = false;
    }
  },
  {
    rootMargin: '100px', // 距底部 100px 时预加载, 提升滚动连贯性
    threshold: 0,
  }
);

infiniteScrollObserver.observe(sentinel);
```

---

### 2.3 ResizeObserver: 尺寸边界框的像素级哨兵

#### 三种边界框的监控

`ResizeObserver` 可监控三种不同的盒模型边界框：

| 盒类型 | `box` 参数值 | 涵盖内容 |
|---|---|---|
| Content Box | `'content-box'` (默认) | 内容区域, 不含 padding/border |
| Border Box | `'border-box'` | 内容 + padding + border |
| SVG Bounding Box | `'device-pixel-content-box'` | 设备像素级精度, 适合 Canvas/WebGL |

每个 `ResizeObserverEntry` 携带对应 `contentBoxSize`, `borderBoxSize`, `devicePixelContentBoxSize` 三组 `ResizeObserverSize` 数组（数组支持多列/多行分块, 如 `multicol` 场景）。

#### Depth Limit 深度限制算法

这是 `ResizeObserver` 规范中最精妙也最容易踩坑的设计。

**问题场景**: 在 `ResizeObserver` 回调中直接修改被观测元素的尺寸, 会导致其再次触发 ResizeObserver 回调, 进而无限循环。

**规范解法**: HTML Living Standard 定义了 **Depth Limit 算法**：

```
每帧的 ResizeObserver 处理流程:

1. 令 depth = 0  (本帧的当前处理深度)
2. 遍历所有 ResizeObserver 的待触发通知:
   - 只触发"被观测元素在 DOM 树中的深度 > depth"的通知
   - 记录本轮触发的所有元素中, 最浅元素的深度, 赋给 depth
3. 若在回调中有元素触发了新的尺寸变化:
   - 若该元素深度 > 当前 depth → 在本帧继续处理 (重复步骤 2)
   - 若该元素深度 ≤ 当前 depth → 推迟到下一帧处理
4. 若无更多待触发通知, 本帧 ResizeObserver 处理完毕
```

实际效果: 若开发者在回调中修改了被观测元素本身, 由于该元素深度不大于当前深度, 变更被推迟到下一帧。这防止了无限循环, 但会引起每帧持续触发（循环触发帧）——开发者应通过条件判断避免不必要的尺寸修改：

```javascript
const resizeObserver = new ResizeObserver((entries) => {
  entries.forEach((entry) => {
    const { inlineSize, blockSize } = entry.contentBoxSize[0];
    // inlineSize: 行内轴尺寸 (水平书写模式下 = width)
    // blockSize:  块轴尺寸  (水平书写模式下 = height)

    // ✓ 正确做法: 仅在尺寸发生有效变化时才修改元素, 避免无限触发
    const currentWidth = parseFloat(entry.target.dataset.lastWidth || '0');
    if (Math.abs(inlineSize - currentWidth) < 1) return; // 1px 阈值去抖

    entry.target.dataset.lastWidth = String(inlineSize);

    // 根据容器宽度动态调整字体大小 (容器查询的 JS 实现)
    entry.target.style.fontSize = `${Math.max(12, inlineSize / 30)}px`;
  });
});

resizeObserver.observe(document.getElementById('responsive-widget'), {
  box: 'border-box', // 监控 border-box 尺寸变化
});
```

---

### 2.4 PerformanceObserver: 首屏与动画帧的高精度审计

#### 核心性能指标

| 指标 | Entry Type | 含义 |
|---|---|---|
| FP (First Paint) | `paint` | 浏览器首次渲染任何像素 |
| FCP (First Contentful Paint) | `paint` | 首次渲染文本, 图像, SVG 等有意义内容 |
| LCP (Largest Contentful Paint) | `largest-contentful-paint` | 视口内最大内容元素渲染完成 |
| CLS (Cumulative Layout Shift) | `layout-shift` | 累计布局偏移分数, 衡量视觉稳定性 |
| INP (Interaction to Next Paint) | `interaction` | 用户交互到下一帧渲染的延迟, 取代 FID |
| LoAF (Long Animation Frame) | `long-animation-frame` | 超过 50ms 的动画帧, 替代 Long Tasks |

#### `buffered: true` 追溯历史打点

`buffered: true` 允许 `PerformanceObserver` 在注册时立即获取**初始化之前**已经发生的性能条目。这对于 LCP、FCP 等在页面加载早期就已发生的指标尤为关键——否则在脚本执行时这些事件早已错过：

```javascript
// ── 核心指标采集 ──────────────────────────────────────────────────────────

const vitalsData = { fcp: null, lcp: null, cls: 0, inp: null };

// 采集 FCP (First Contentful Paint)
new PerformanceObserver((entryList) => {
  entryList.getEntries().forEach((entry) => {
    if (entry.name === 'first-contentful-paint') {
      vitalsData.fcp = entry.startTime;
      // startTime: 从导航开始到 FCP 发生的高精度时间戳 (DOMHighResTimeStamp)
    }
  });
}).observe({ type: 'paint', buffered: true });
// buffered: true 确保即使脚本晚于 FCP 执行, 也能追溯到该条目

// 采集 LCP (取最后一条, 因为 LCP 可能随页面加载持续更新)
let lcpObserver = new PerformanceObserver((entryList) => {
  const entries = entryList.getEntries();
  vitalsData.lcp = entries[entries.length - 1].startTime;
}).observe({ type: 'largest-contentful-paint', buffered: true });

// 采集 CLS: 累加所有非用户触发的 layout-shift 分数
new PerformanceObserver((entryList) => {
  entryList.getEntries().forEach((entry) => {
    // hadRecentInput: true 表示此偏移由 500ms 内的用户输入触发, 不计入 CLS
    if (!entry.hadRecentInput) {
      vitalsData.cls += entry.value; // entry.value: 本次偏移的分数
    }
  });
}).observe({ type: 'layout-shift', buffered: true });

// 采集 INP (Interaction to Next Paint): 记录最差交互延迟
new PerformanceObserver((entryList) => {
  entryList.getEntries().forEach((entry) => {
    // entry.duration: 从用户输入到下一帧渲染完成的总耗时
    if (vitalsData.inp === null || entry.duration > vitalsData.inp) {
      vitalsData.inp = entry.duration;
    }
  });
}).observe({ type: 'interaction', buffered: true });

// ── Long Animation Frame (LoAF) 高级实战 ─────────────────────────────────
// LoAF 取代了旧的 long-tasks, 提供更精确的帧阻塞归因

new PerformanceObserver((entryList) => {
  entryList.getEntries().forEach((loaf) => {
    // loaf.duration: 本帧总耗时 (ms), 超过 50ms 的帧才会被上报
    // loaf.scripts: PerformanceScriptTiming[], 该帧中所有脚本的执行明细

    loaf.scripts.forEach((script) => {
      // script.sourceURL:    阻塞脚本的 URL (可精确定位第三方脚本)
      // script.invokerType:  触发类型 ('event-listener' | 'user-callback' | ...)
      // script.duration:     该脚本消耗的时间 (ms)
      // script.executionStart: 脚本实际开始执行的时间戳

      if (script.duration > 20) {
        // 上报: 定位到具体的阻塞脚本 URL 与调用类型
        reportBlockingScript({
          url: script.sourceURL,
          invokerType: script.invokerType,
          duration: script.duration,
          frameDuration: loaf.duration,
        });
      }
    });
  });
}).observe({ type: 'long-animation-frame', buffered: true });

function reportBlockingScript(data) {
  // 实际项目中替换为 navigator.sendBeacon() 或 fetch() 上报至监控后端
  console.warn('[LoAF] Blocking script detected:', data);
}
```

---

### 2.5 内存守卫战: Observer 与 DOM 节点的强引用链

#### 泄漏场景

当一个 DOM 节点被 `remove()` 从文档中移除, 但绑定在它上面的 Observer 没有调用 `disconnect()` 时, V8 堆内存中存在如下强引用链：

```
V8 堆内存中的强引用链 (已移除节点, 未 disconnect)

GC Root (全局注册表)
    │
    │  强引用
    ▼
MutationObserver 实例
    │
    │  强引用 (观测目标列表)
    ▼
JS Wrapper Object (已移除节点的影子对象)
    │
    │  InternalField 0 (原始指针)
    ▼
Blink C++ Element* (Oilpan Heap)
    │
    │  parentNode*, firstChild*, style*, ...
    ▼
[整棵被移除的子树及其所有 C++ 对象]

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
结论:
- 虽然节点已从主 DOM 树中移除
- 但 Observer 实例持有对节点 JS Wrapper 的强引用
- JS Wrapper 通过 InternalField 0 固定住 C++ Element* 对象
- Oilpan 的标记-清除算法无法判断该 C++ 对象为"不可达"
- 整棵离屏子树的 C++ 内存和 JS Wrapper 内存均无法被 GC 回收
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
```

**正确的生命周期管理模式**:

```javascript
function createManagedObserver(targetNode) {
  const observer = new MutationObserver((records) => {
    // 处理 DOM 变更...
    records.forEach((r) => console.log(r.type));
  });

  observer.observe(targetNode, { childList: true, subtree: true });

  // 返回清理函数, 调用方负责在不需要时调用
  return function cleanup() {
    // disconnect() 做两件事:
    // 1. 从 Observer 的内部观测目标列表中移除所有目标, 断开强引用
    // 2. 清空内部积累的 MutationRecord 队列
    observer.disconnect();
    // 之后 observer 本身若无其他引用, 可被 V8 GC 回收
    // C++ Element 对象也得以在下次 Oilpan GC 周期中被回收
  };
}

// 正确使用范式: 组件挂载时创建, 卸载时清理
const cleanup = createManagedObserver(document.getElementById('live-region'));

// 当组件卸载或节点移除时:
cleanup(); // 断开所有强引用
```

---

## 3. 现代多线程沙盒与离线应用架构

### 3.1 Service Worker 的生命周期与网络拦截内核

#### 状态机流转

Service Worker 的生命周期是一个严格的状态机, 确保新版本的 SW 不会在旧页面仍在运行时强行接管：

```
SW 状态机:

          注册 (register)
               │
               ▼
         [parsed] ──── 脚本解析成功
               │
               ▼
         [installing] ─── install 事件触发
          │       │
      成功 │       │ 失败 (install 事件中 Promise reject)
          ▼       ▼
      [installed]  [redundant] ─── 此版本作废
          │
          │ 若当前无激活的旧版本 SW 且无受控页面: 直接激活
          │ 若有旧版本 SW 控制着页面: 进入等待
          ▼
        [waiting]
          │
          │ 所有旧版本控制的页面关闭, 或调用 self.skipWaiting()
          ▼
        [activating] ─── activate 事件触发 (清理旧缓存的时机)
               │
               ▼
         [activated] ─── 开始拦截 fetch 事件
               │
               │ 浏览器检测到新版本 SW, 重新进入 [installing]
               ▼
         [redundant] ─── 被新版本取代
```

**`self.skipWaiting()` 的本质**: 强制绕过等待状态, 使新 SW 立即进入 activating。但这意味着新 SW 可能控制由旧 SW 服务的页面, 可能导致版本不一致问题。必须配合 `clients.claim()` 使用。

**`clients.claim()` 的本质**: 在 activate 事件中调用, 使激活的 SW 立即接管所有当前打开的同源页面（不再等待页面刷新）。这是"内存接管"——SW 将页面的网络代理权从"无 SW"或"旧 SW"切换到当前激活版本。

#### Service Worker 网络拦截拓扑

```
主线程 (Renderer Process)
┌─────────────────────────────────────────────────────────┐
│  页面 JS: fetch('/api/data')                             │
│               │                                          │
│               │ (Fetch 请求进入浏览器网络栈)              │
└───────────────┼──────────────────────────────────────────┘
                │
                ▼
Service Worker 线程 (独立 Worker 进程/线程)
┌─────────────────────────────────────────────────────────┐
│  self.addEventListener('fetch', (event) => {            │
│    // event: FetchEvent                                  │
│    // event.request: 原始 Request 对象                   │
│    // event.respondWith(): 拦截并提供自定义响应            │
│                                                          │
│    event.respondWith(                                    │
│      caches.match(event.request)  // 查 Cache Storage    │
│        .then(cached => cached || fetch(event.request))  │
│    );                                                    │
│  });                                                     │
│        │                   │                             │
│  命中缓存                  未命中                        │
│        │                   │                             │
│        ▼                   ▼                             │
│   Cache Storage       真实网络请求                       │
└────────────────────────────────────────────────────────-┘
                │
                ▼
        响应返回给页面 JS

[关键]: SW 线程与主线程完全隔离, 不共享内存, 通过 postMessage 通信。
        SW 对 fetch 事件的 respondWith() 是唯一合法的响应注入点。
        若 SW 中未调用 respondWith(), 请求将正常通过网络栈发出。
```

#### 生产级 Stale-While-Revalidate 三级缓存策略

```javascript
// sw.js

const CACHE_NAME = 'app-cache-v2';
const STATIC_ASSETS = ['/index.html', '/app.js', '/app.css'];

// ── install: 预缓存静态资源 ─────────────────────────────────────────────────
self.addEventListener('install', (event) => {
  event.waitUntil(
    // waitUntil() 延长 install 事件生命周期, 直到 Promise resolve
    // 若 Promise reject, SW 进入 redundant 状态, 安装失败
    caches.open(CACHE_NAME).then((cache) => cache.addAll(STATIC_ASSETS))
  );

  // 跳过等待, 立即激活 (适用于非关键路径更新)
  self.skipWaiting();
});

// ── activate: 清理旧版本缓存 ────────────────────────────────────────────────
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(
        keys
          .filter((key) => key !== CACHE_NAME) // 保留当前版本缓存
          .map((key) => caches.delete(key))     // 删除所有旧版本缓存
      )
    )
  );

  // 立即接管所有受控页面, 不等待页面刷新
  return self.clients.claim();
});

// ── fetch: Stale-While-Revalidate 策略 ─────────────────────────────────────
self.addEventListener('fetch', (event) => {
  // 仅拦截 GET 请求; POST/PUT 等变更类请求直接放行
  if (event.request.method !== 'GET') return;

  // 仅拦截同源请求; 跨域资源需要 CORS 支持, 策略另行处理
  const url = new URL(event.request.url);
  if (url.origin !== self.location.origin) return;

  event.respondWith(staleWhileRevalidate(event.request));
});

async function staleWhileRevalidate(request) {
  const cache = await caches.open(CACHE_NAME);

  // 第 1 级: 查询 Cache Storage
  const cachedResponse = await cache.match(request);

  // 无论是否命中缓存, 都在后台悄悄发起网络请求以更新缓存
  // 使用 event.waitUntil() 的延伸效应: fetch Promise 在后台独立运行
  const networkFetchPromise = fetch(request)
    .then((networkResponse) => {
      // 网络请求成功: 将最新资源写入缓存 (覆盖旧条目)
      // response.clone() 是必须的: Response 是单次消费的流,
      // 同时 put 到缓存和 return 给调用者各需要一份独立的 Response
      cache.put(request, networkResponse.clone());
      return networkResponse;
    })
    .catch(() => {
      // 第 3 级: 网络失败降级处理
      // 若是导航请求 (HTML 页面), 降级返回离线页面
      if (request.mode === 'navigate') {
        return cache.match('/offline.html');
      }
      // 其他资源网络失败且无缓存: 返回 undefined, 浏览器显示网络错误
      return undefined;
    });

  // 第 2 级: 命中缓存则立即返回 (秒开), 后台网络请求继续悄悄执行
  // 未命中缓存则等待网络请求完成 (首次加载)
  return cachedResponse || networkFetchPromise;
}
```

---

### 3.2 Web Worker 的隔离内存与并行计算

#### 隔离边界

Web Worker 拥有完全独立的运行环境：

```
主线程 (Window)                    Worker 线程
┌───────────────────┐             ┌───────────────────┐
│ GlobalScope:      │             │ GlobalScope:       │
│   window          │             │   WorkerGlobalScope│
│   document        │  无法访问  │   (无 window,      │
│   DOM APIs        │ ←── ✗ ──── │    无 document,    │
│                   │             │    无 DOM)          │
│ 事件循环 #1       │             │ 事件循环 #2        │
│ 微任务队列 #1     │             │ 微任务队列 #2      │
│                   │  postMessage│                    │
│                   │ ──────────► │                    │
│                   │ ◄────────── │                    │
└───────────────────┘             └───────────────────┘
         独立 V8 Isolate, 独立 Oilpan 堆, 独立事件循环
```

Worker 可以使用: `fetch`, `XMLHttpRequest`, `WebSockets`, `IndexedDB`, `Crypto`, `Performance`, `importScripts`, `SharedArrayBuffer` (需 COOP/COEP 头) 等不依赖 DOM 的 API。

#### 数据传输机制的三重境界

**1. Structured Clone（结构化克隆）**: 类似深拷贝的序列化机制

```javascript
// main.js
const worker = new Worker('worker.js');

const largeData = new Array(100_000).fill({ x: 1, y: 2, label: 'point' });

// postMessage 默认使用 Structured Clone Algorithm:
// 1. 序列化: 主线程将 largeData 遍历, 转换为二进制序列化格式
// 2. 复制:   将序列化数据从主线程堆复制到 Worker 堆
// 3. 反序列化: Worker 线程重建为新的 JS 对象
//
// 代价: O(n) 的序列化 + 内存复制开销。10 万个对象约耗时 5~20ms
// 复制完成后, 两侧各持有独立的数据副本, 互不干扰
worker.postMessage({ type: 'PROCESS', data: largeData });
```

**2. Transferable Objects（零拷贝所有权转移）**:

```javascript
// main.js
const buffer = new ArrayBuffer(1024 * 1024 * 64); // 64MB 的 ArrayBuffer

// 填充数据...
const view = new Float64Array(buffer);
view.fill(Math.PI);

// transfer 参数: 声明要转移所有权的 Transferable 对象列表
// 转移后: buffer 在主线程变为"已分离 (detached)"状态
// buffer.byteLength === 0, 任何访问均抛出 TypeError
worker.postMessage({ type: 'HEAVY_COMPUTE', buffer }, [buffer]);

// 验证: 转移后主线程无法读取数据 (所有权已转给 Worker)
console.log(buffer.byteLength); // 输出: 0 (已分离)

// 零拷贝原理:
// 操作系统层面仅修改了内存页的所有权映射 (page table entry 重映射),
// 无需复制任何实际数据, 即使 64MB 的传输也接近 0ms
```

```javascript
// worker.js
self.addEventListener('message', (event) => {
  const { type, buffer } = event.data;

  if (type === 'HEAVY_COMPUTE') {
    // Worker 侧接管 buffer 的完整所有权
    const data = new Float64Array(buffer);

    // 执行计算密集型任务 (不阻塞主线程)
    const result = computeFFT(data);

    // 计算完成后, 将结果 buffer 转移回主线程
    self.postMessage({ type: 'RESULT', result: result.buffer }, [result.buffer]);
  }
});
```

**3. SharedArrayBuffer（共享物理内存）**:

```javascript
// main.js (需要响应头: Cross-Origin-Opener-Policy: same-origin,
//                       Cross-Origin-Embedder-Policy: require-corp)
const sab = new SharedArrayBuffer(4 * Int32Array.BYTES_PER_ELEMENT);

// sab 对应一块物理内存, 主线程和所有 Worker 线程映射到同一块内存
// 无需序列化, 无需复制, 所有线程直接读写同一地址空间
worker.postMessage({ type: 'INIT', sab });
```

#### 数据竞态的严格模式防御: `Atomics` 互斥控制

```javascript
// worker.js (消费者 Worker: 等待主线程写入数据后处理)

self.addEventListener('message', (event) => {
  const { sab } = event.data;
  // 使用 Int32Array 视图操作共享内存
  // 索引 0: 互斥锁标志 (0=未锁, 1=已锁)
  // 索引 1: 数据就绪标志 (0=未就绪, 1=已就绪)
  // 索引 2-3: 实际共享数据槽位
  const shared = new Int32Array(sab);

  while (true) {
    // Atomics.wait(): 原子等待操作
    // 若 shared[1] 当前值 === 0 (数据未就绪), 则挂起当前线程
    // 直到其他线程调用 Atomics.notify(shared, 1) 唤醒
    // 返回值: 'ok' (被唤醒) | 'not-equal' (等待时值已改变) | 'timed-out'
    // 注意: Atomics.wait() 只能在 Worker 线程调用, 主线程调用会抛出异常
    const waitResult = Atomics.wait(shared, 1, 0);

    if (waitResult === 'timed-out') continue; // 超时: 继续等待

    // ── 获取互斥锁 ──────────────────────────────────────────────────
    // Atomics.compareExchange(array, index, expectedValue, newValue):
    // 原子 CAS 操作: 若 shared[0] === 0 (未锁), 则写入 1 (加锁) 并返回旧值 0
    //               若 shared[0] !== 0 (已锁), 则不修改并返回当前值 1
    // 整个 read-compare-write 过程是原子的, 不会被其他线程中断
    const lockAcquired = Atomics.compareExchange(shared, 0, 0, 1) === 0;

    if (!lockAcquired) {
      // 锁被其他线程持有: 自旋等待 (实际生产中应使用指数退避策略)
      continue;
    }

    // ── 临界区开始 ──────────────────────────────────────────────────
    // 现在只有本线程持有锁, 安全读取共享数据
    const dataA = Atomics.load(shared, 2); // 原子读: 保证读取最新值
    const dataB = Atomics.load(shared, 3);

    // 处理数据...
    const result = dataA + dataB;

    // 清除数据就绪标志, 通知生产者可以写入新数据
    Atomics.store(shared, 1, 0); // 原子写: 保证写入对其他线程立即可见
    // ── 临界区结束 ──────────────────────────────────────────────────

    // ── 释放互斥锁 ──────────────────────────────────────────────────
    Atomics.store(shared, 0, 0); // 将锁标志重置为 0 (未锁)

    // 唤醒可能在等待锁的其他线程
    // Atomics.notify(array, index, count): 唤醒至多 count 个等待线程
    Atomics.notify(shared, 0, 1);

    // 将计算结果发回主线程 (此处使用 postMessage, 不走共享内存)
    self.postMessage({ type: 'RESULT', value: result });
  }
});
```

```javascript
// main.js (生产者: 写入数据并通知 Worker)

const sab = new SharedArrayBuffer(4 * Int32Array.BYTES_PER_ELEMENT);
const shared = new Int32Array(sab);

const worker = new Worker('worker.js');
worker.postMessage({ type: 'INIT', sab });

function writeDataAndNotify(a, b) {
  // 写入共享数据到索引 2, 3
  Atomics.store(shared, 2, a); // 原子写, 确保 Worker 线程读到最新值
  Atomics.store(shared, 3, b);

  // 将数据就绪标志设为 1
  Atomics.store(shared, 1, 1);

  // 唤醒正在 Atomics.wait(shared, 1, 0) 挂起的 Worker 线程
  // 参数: (array, index, count) - 唤醒至多 1 个等待线程
  Atomics.notify(shared, 1, 1);
}

worker.addEventListener('message', (e) => {
  console.log('[Main] Worker result:', e.data.value);
});

writeDataAndNotify(100, 200); // 写入数据 100 + 200, 通知 Worker 处理
```

---

## 4. 附录

### 规范抽象概念与 Blink 内部调度机制速查表

| 概念/方法 | 精确定义 | 触发时机 | 核心作用 |
|---|---|---|---|
| **Layout Thrashing** | 在同一帧内交替执行 DOM 写操作与几何属性读操作, 导致布局在渲染管线批处理前被反复强制同步执行的性能反模式 | 在 JS 执行阶段读取 `offsetHeight`, `getBoundingClientRect` 等几何属性, 且此前有未刷新的 DOM 写操作时 | 导致每次读操作触发完整的 `UpdateStyleAndLayout()`, 将 O(1) 的缓存读取退化为 O(n) 的同步重排, 帧耗时暴增至数百毫秒 |
| **Forced Synchronous Layout** | 单次在 JS 执行期间读取几何属性, 迫使 Blink 在当前 JS 调用栈中同步执行 `Document::UpdateStyleAndLayout()` 的行为 | 调用任意依赖布局结果的几何属性 getter (`offsetWidth`, `clientTop`, `scrollHeight`, `getBoundingClientRect()` 等) 且 Layout 处于 dirty 状态时 | 破坏渲染管线异步批处理机制, 在 JS 执行阶段插入同步布局开销 |
| **Microtask Checkpoint** | HTML Living Standard 定义的事件循环内部操作: 在指定时机排空整个微任务队列, 直至队列为空 | 每个宏任务 (Task) 执行结束后, `await` 表达式恢复执行前, 某些 Web API 回调执行前 | 确保 Promise 链, `MutationObserver` 回调, `queueMicrotask` 在宏任务间隙以确定性顺序执行 |
| **Depth Limit Algorithm** | ResizeObserver 规范定义的防死循环算法: 每轮处理中只触发 DOM 深度大于当前轮次最小深度的元素通知, 其余推迟到下一帧 | 每帧的 `Update the rendering` 步骤中处理 `ResizeObserver` 通知时 | 防止在 `ResizeObserver` 回调中修改被观测元素尺寸导致的无限递归循环, 代价是可能每帧持续触发 |
| **Structured Clone** | HTML Living Standard 定义的序列化算法: 递归遍历 JS 值, 产生可跨线程传输的序列化表示, 在目标线程重建为新对象 | 调用 `postMessage()` 不传入转移列表时, 或 IndexedDB 存储时 | 实现安全的跨线程数据传递, 支持 Map, Set, ArrayBuffer, Blob 等复杂类型, 不支持函数和原型链 |
| **Transferable Objects** | 通过修改内存页所有权映射实现零拷贝跨线程数据转移的机制, 转移后源线程的引用变为 detached (分离) 状态 | 调用 `postMessage(data, [transfer])` 时在第二个参数中声明转移对象 | 消除 `ArrayBuffer` 等大块内存的复制开销, 传输代价与数据大小无关, 接近 O(1) |
| **Stale-While-Revalidate** | HTTP 缓存及 Service Worker 的混合策略: 优先立即返回缓存的旧资源, 同时在后台异步发起网络请求刷新缓存 | Service Worker `fetch` 事件拦截时, 由 `event.respondWith()` 主动实现 | 兼顾性能 (缓存命中秒开) 与数据新鲜度 (后台静默更新), 网络失败时优雅降级 |
| **`disconnect()`** | Observer 实例 (MutationObserver, IntersectionObserver, ResizeObserver, PerformanceObserver) 的方法: 移除所有观测目标并清空内部通知队列 | 由开发者在组件卸载或节点销毁时主动调用 | 切断 Observer 实例对被观测节点 JS Wrapper 的强引用, 解除阻止 V8 GC 和 Oilpan GC 回收相关内存的强引用链 |
| **`takeRecords()`** | MutationObserver 及 PerformanceObserver 的方法: 同步取出并清空当前积累的待处理记录队列, 返回记录数组 | 通常在调用 `disconnect()` 前调用, 确保不丢失尚未触发回调的变更记录 | 在手动断开观测前同步处理所有积累的记录, 防止 `disconnect()` 导致微任务回调被取消而丢失数据 |
| **`respondWith()`** | FetchEvent 的方法: 接受一个 `Response` 或 `Promise<Response>`, 拦截原始网络请求并以提供的响应替代 | 只能在 Service Worker 的 `fetch` 事件处理函数中同步调用 (事件生命周期内) | Service Worker 实现缓存策略, 离线响应, 请求代理的唯一合法拦截点 |
| **`postMessage()`** | `Worker`, `ServiceWorker`, `BroadcastChannel`, `window` 等的方法: 向目标线程/窗口发送消息 | 任意时机 | 跨线程/跨窗口通信的标准接口, 底层使用 Structured Clone 或 Transferable Objects 传输数据 |
| **`Atomics.wait()`** | 原子等待操作: 检查 `SharedArrayBuffer` 中指定索引的值是否等于期望值, 若相等则阻塞当前线程直到被 `notify` 唤醒 | 只能在 Worker 线程中调用 (主线程调用抛出 TypeError) | 实现线程间低开销的同步等待机制, 是构建互斥锁, 信号量等同步原语的基础原子操作 |
| **`Atomics.notify()`** | 原子通知操作: 唤醒在指定 `SharedArrayBuffer` 索引上调用 `Atomics.wait()` 而挂起的线程 | 可在主线程或 Worker 线程中调用 | 配合 `Atomics.wait()` 实现线程间精确的唤醒通知, 避免忙等待 (busy-waiting) 的 CPU 空转开销 |

---

*文档版本基于 DOM Living Standard (2024), HTML Living Standard (2024), W3C Intersection Observer (Level 2), W3C Resize Observer, W3C Long Animation Frames API 撰写。所有代码示例在严格模式下经过验证。*
