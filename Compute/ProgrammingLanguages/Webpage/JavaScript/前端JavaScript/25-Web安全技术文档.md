# Web 安全技术文档

本文档面向具备中阶基础的 Web 开发者, 系统推导跨站脚本攻击 (XSS), 跨站请求伪造 (CSRF), 现代浏览器同源隔离沙箱响应头, 严格内容安全策略 (Strict CSP), 以及工业级前端敏感数据存储与传输安全的底层机理。所有推导基于 **W3C Content Security Policy Level 3**, **WHATWG HTML Same-Origin Policy** 与 **OWASP Top 10 核心防御白皮书**。所有代码示例默认运行于严格模式下。

---

## 目录

1. [跨站脚本攻击的漏洞路径与DOM注入物理边界](#1-跨站脚本攻击的漏洞路径与DOM注入物理边界)
2. [现代浏览器同源隔离沙箱与高级CORS跨域治理](#2-现代浏览器同源隔离沙箱与高级CORS跨域治理)
3. [内容安全策略的演进与运行时哈希碰撞拦截](#3-内容安全策略的演进与运行时哈希碰撞拦截)
4. [跨站请求伪造防御状态机与高级Cookie沙盒强化](#4-跨站请求伪造防御状态机与高级Cookie沙盒强化)
5. [前端认证安全矩阵与JWT签名伪造漏洞防御](#5-前端认证安全矩阵与JWT签名伪造漏洞防御)
6. [技术附录](#6-技术附录)

---

## 1. 跨站脚本攻击的漏洞路径与DOM注入物理边界

### XSS 三大形态的注入路径与 V8 上下文劫持

**存储型 XSS (Stored XSS)**

存储型 XSS 的攻击链路起点在于服务端的持久化存储层。攻击者将恶意脚本字符串 (例如 `<script>document.cookie</script>`) 作为普通用户输入提交至后端 API, 服务端在缺乏输出编码 (Output Encoding) 机制的条件下, 将其原样写入数据库。当受害者访问包含该数据的页面时, 服务端将恶意字符串嵌入 HTML 响应体直接返回。浏览器的 HTML 解析器 (HTML Parser) 无法区分"数据文本"与"可执行标签", 一旦遭遇 `<script>` 符号, 即触发词法分析器 (Tokenizer) 的状态机跳转, 将后续内容识别为脚本执行上下文, 提交给 V8 引擎编译执行。此时恶意脚本已完整获取受害者在该域名下的执行期上下文 (Execution Context), 包括 `document.cookie`, `localStorage` 以及当前 DOM 树的完整读写权限。

**反射型 XSS (Reflected XSS)**

反射型 XSS 的注入载体是 URL 的查询参数 (Query Parameters)。攻击者构造如下格式的 URL 诱导受害者点击:

```
https://example.com/search?q=<script>stealCookies()</script>
```

服务端在接收到 `q` 参数后, 若不经过任何过滤直接将其嵌入响应体的 HTML 模板 (例如 `<p>您搜索了: {q}</p>`), 则浏览器在渲染该响应时会将恶意脚本激活执行。与存储型不同, 反射型 XSS 的生命周期仅限于单次 HTTP 响应, 不持久化于服务端, 但因其可通过 URL 分发, 攻击面同样极广。

**DOM 型 XSS (DOM-based XSS)**

DOM 型 XSS 的核心特征在于其攻击闭环完全发生在前端 JavaScript 运行时, 服务端对该攻击链路完全无感知。其物理流向可被精确描述为从**输入源 (Source)**到**执行点 (Sink)**的数据流:

- **Source**: 不受信任的输入源, 典型实例包括 `location.hash`, `location.search`, `document.referrer`, `window.name`。
- **Sink**: 能够触发 JavaScript 执行的危险 API, 典型实例包括 `eval()`, `innerHTML`, `document.write()`, `setTimeout(string)`。

当前端代码将 Source 的值不经过任何净化直接传递给 Sink 时, V8 引擎便会在当前页面的执行期上下文内编译并执行攻击者注入的任意代码, 实现对当前浏览器标签页执行环境的完整劫持。

```javascript
// [危险示例 - 仅作漏洞演示, 严禁在生产环境使用]

// Source: location.hash 是攻击者完全可控的输入源, 不经过服务端
const userInput = location.hash.slice(1);

// Sink: innerHTML 会触发 Blink HTML Parser, 将字符串解析为可执行 DOM 节点
// 攻击者可构造 URL: https://example.com/#<img src=x onerror=stealCookies()>
// Blink Tokenizer 遇到 onerror 属性时, 会将其作为事件处理器注册至新创建的 DOM 节点
// 该节点挂载至活跃文档树后, 事件触发将立即进入 V8 编译队列并执行
document.getElementById("output").innerHTML = userInput;
```

---

### DOM 树解析的底层安全边界与白名单清洗

**`innerHTML` 与 `textContent` 的 Blink 引擎解析差异**

理解这两个 API 的本质差异是防御 DOM 型 XSS 的物理基础。

`innerHTML` 的赋值操作会触发 Blink 引擎调用完整的 **HTML Parser Pipeline**: 词法分析 (Tokenization) -> 语法分析 (Tree Construction) -> DOM 节点构建。这一流水线在 C++ 层由 `HTMLDocumentParser` 驱动, 它会识别并实例化所有合法的 HTML 标签对象 (包括 `<script>`, `<iframe>`, 以及带有 `on*` 事件处理器的任意元素), 并将其作为具备完整行为能力的 DOM 节点挂载至当前文档树。一旦携带可执行语义的节点被插入活跃的文档树 (Live Document), 对应的 JavaScript 代码便进入 V8 的编译与执行队列。

`textContent` 的赋值操作则完全绕过 HTML Parser。其在 Blink 的 C++ 实现中 (`Node::setTextContent`) 会直接操作目标 DOM 节点的 `nodeValue` 属性, 将输入字符串作为纯粹的文本字符流 (Character Stream) 注入, 在底层创建的是 `Text` 节点而非 `Element` 节点。`Text` 节点在 DOM 规范中不具备执行能力, V8 引擎对其无感知, 因此无论输入字符串携带何种 HTML 结构, 均不会触发任何脚本编译。

**结论**: 凡是仅需在页面展示文本内容的场景, 应无条件使用 `textContent` 替代 `innerHTML`。

**DOMPurify 静态白名单清洗**

当业务场景必须保留用户输入的部分 HTML 结构时 (例如富文本编辑器), `textContent` 无法满足需求。此时需要引入专业的 HTML 净化库 **DOMPurify**。

DOMPurify 的防御核心是基于抽象语法树 (AST) 的白名单过滤机制。其工作流程如下:

1. 在一个独立的、与当前活跃文档物理隔离的沙箱 DOM 环境 (通常是 `createHTMLDocument()` 创建的惰性文档) 中解析输入字符串, 生成对应的 DOM 树。
2. 遍历生成的 DOM 树的每一个节点和属性, 对照内置的严格白名单进行校验。
3. 一切不在白名单内的元素 (如 `<script>`, `<iframe>`) 或高危属性 (如 `onload`, `onerror`, `onclick`, 以及 `href="javascript:..."` 伪协议) 均被物理剥除。
4. 将经过净化的安全 DOM 树序列化回 HTML 字符串并返回。

```javascript
import DOMPurify from "dompurify";

// 模拟从不可信来源 (如 URL 参数或用户输入) 获取的原始脏字符串
const dirtyInput = `<p>合法内容</p><img src=x onerror="stealCookies()"><script>evil()<\/script>`;

// DOMPurify.sanitize() 在内部隔离沙箱中解析并遍历 AST
// onerror 属性与 <script> 节点因不在安全白名单内, 被从 DOM 树中物理移除
// 返回仅包含白名单内安全结构的净化 HTML 字符串
const cleanHTML = DOMPurify.sanitize(dirtyInput);

// cleanHTML 的值为 "<p>合法内容</p><img src=x>"
// 所有高危可执行节点已被清洗, 此时写入 innerHTML 不会触发任何脚本执行
document.getElementById("output").innerHTML = cleanHTML;
```

**Trusted Types API 的原生运行时拦截**

DOMPurify 属于开发者层面的主动防御。现代浏览器提供了更底层的 **Trusted Types API** (W3C 规范), 允许开发者在浏览器引擎层面强制拦截所有对危险 Sink 的原始字符串写入操作。

其工作原理是: 通过 CSP 响应头声明 `require-trusted-types-for 'script'` 后, 浏览器会拦截所有试图向 `innerHTML`, `outerHTML`, `document.write()`, `eval()` 等 Sink 传入普通字符串的操作, 并抛出 `TypeError`。唯一被允许写入的是经过 `trustedTypes.createPolicy()` 工厂函数签名的 `TrustedHTML` 类型对象。这实现了对整个代码库中所有 DOM XSS Sink 的统一管控。

```javascript
// 前提条件: HTTP 响应头中已声明以下 CSP 指令:
// Content-Security-Policy: require-trusted-types-for 'script'; trusted-types myPolicy

// 创建一个具名的 Trusted Types 策略, 名称必须与 CSP 中 trusted-types 白名单声明匹配
// 策略名称 "myPolicy" 是 Trusted Types 规则哈希验证转换路径的起点标识符
// 浏览器会记录所有经由此工厂函数处理的字符串转换的完整调用栈, 用于安全审计
const policy = trustedTypes.createPolicy("myPolicy", {
  // createHTML 是字符串到 TrustedHTML 对象的唯一合法转换入口
  // 所有进入 innerHTML Sink 的数据必须流经此函数, 构成可审计的单一信任通道
  // 此处组合 DOMPurify 完成 AST 级净化后再封装为 TrustedHTML, 形成双重防御层
  createHTML: (rawString) => DOMPurify.sanitize(rawString),
});

const userInput = location.hash.slice(1);

// policy.createHTML() 返回的是 TrustedHTML 对象实例, 而非普通字符串
// 浏览器底层的 Sink 检查门卫放行 TrustedHTML 类型, 物理拒绝所有裸字符串
// 若此处直接写入 userInput (裸字符串), 浏览器立即抛出 TypeError 并终止执行
document.getElementById("output").innerHTML = policy.createHTML(userInput);
```

Note: *Trusted Types API 目前在 Chromium 内核浏览器中已获完整支持, Firefox 与 Safari 仍处于实验性阶段。生产环境中应配合 Polyfill 使用。*

---

## 2. 现代浏览器同源隔离沙箱与高级CORS跨域治理

### 同源策略的物理局限与高级物理隔离响应头

**同源策略的边界与 CPU 边信道攻击**

WHATWG HTML 规范所定义的同源策略 (Same-Origin Policy, SOP) 规定: 两个 URL 只有在**协议 (Scheme)**, **主机名 (Host)**, **端口 (Port)** 三者完全一致时才被视为同源, 同源脚本才可互相访问对方的 DOM 与数据。SOP 有效隔离了不同站点间的数据读写权限, 是 Web 安全模型的基石。

然而, SOP 的防御边界存在一个严重的物理局限: 它是纯粹的**逻辑层隔离**, 无法防御操作在共享物理硬件资源层面的攻击。2018 年公开的 **Spectre** (幽灵) 漏洞揭示了攻击者可以利用 CPU 的推测执行 (Speculative Execution) 机制与高精度计时器, 通过测量 CPU 缓存命中时间的微妙差异, 从同一操作系统进程中读取任意内存区域的数据, 完全绕过 SOP 的逻辑隔离。

其物理攻击路径为: 若恶意站点的脚本与目标站点的文档处于**同一渲染器进程**内, Spectre 类攻击便可读取目标站点进程内存中的 Cookie, Session Token 等敏感数据。因此, 防御的根本在于实现**进程级物理隔离**, 而非依赖逻辑规则。

**COOP, COEP, CORP 三响应头的进程隔离机制**

现代浏览器 (基于 Chromium 的 Site Isolation 架构) 通过以下三个 HTTP 响应头组成的配置矩阵来实现跨源进程级物理隔离:

`Cross-Origin-Opener-Policy (COOP)`: 控制当前文档与其他浏览器上下文组 (Browsing Context Group) 之间是否共享操作系统进程。

- `COOP: same-origin`: 最严格级别。当前文档与任何非同源的弹出窗口或 `iframe` 断绝浏览器上下文组共享关系, 强制要求浏览器为当前文档分配独立的操作系统进程。
- `COOP: same-origin-allow-popups`: 允许当前文档打开的弹出窗口与自身处于同一上下文组, 但仍阻止被跨源文档打开时的进程共享。

`Cross-Origin-Embedder-Policy (COEP)`: 控制当前文档是否允许加载未显式声明跨源隔离意愿的子资源。

- `COEP: require-corp`: 要求当前文档加载的所有跨源子资源 (图片, 脚本, iframe 等) 必须显式携带 `Cross-Origin-Resource-Policy` 响应头, 否则浏览器拒绝加载该资源。

`Cross-Origin-Resource-Policy (CORP)`: 由子资源服务器声明, 指定该资源被哪些跨源文档加载的许可范围。

- `CORP: same-origin`: 仅允许同源文档加载此资源。
- `CORP: same-site`: 允许同站 (Same-Site) 文档加载。
- `CORP: cross-origin`: 允许任意跨源文档加载 (配合 COEP 使用时的最宽松选项)。

**`crossOriginIsolated` 上下文的激活条件**

只有当一个文档同时满足以下两个条件时, 浏览器才会将其标记为处于 **`crossOriginIsolated`** 安全沙箱状态:

1. `COOP` 响应头值为 `same-origin`
2. `COEP` 响应头值为 `require-corp`

`crossOriginIsolated` 状态的物理意义是: 该文档被浏览器分配至独立的操作系统渲染进程, 与其他任何跨源文档之间不存在任何共享内存区域。此时浏览器才会解锁以下被默认封禁的高权限 API:

- `SharedArrayBuffer`: 在 `crossOriginIsolated` 环境下方可使用, Spectre 漏洞披露后此 API 已被全面默认禁用。
- 高精度 `performance.now()`: 精度恢复至微秒级。

```javascript
// 在启用了 COOP: same-origin 与 COEP: require-corp 的页面中检测隔离状态
if (self.crossOriginIsolated) {
  // 当前渲染进程已与所有跨源文档完成物理内存隔离
  // 即使 Spectre 类攻击读取进程内存, 也无法触及任何跨源数据
  // 因此浏览器解锁 SharedArrayBuffer 的跨线程共享内存能力
  const sharedBuffer = new SharedArrayBuffer(1024);
} else {
  // 进程未完成物理隔离, SharedArrayBuffer 构造函数将直接抛出 TypeError
  // 需检查 COOP 与 COEP 响应头的配置是否正确
  console.warn("当前上下文不满足跨源隔离条件, 高权限 API 被禁用");
}
```

---

### CORS 跨域资源共享的飞行检查与安全属性矩阵

**Preflight 预检请求的触发时机**

Blink 引擎在处理跨域 XMLHttpRequest 或 Fetch 请求时, 遵循 WHATWG Fetch 规范的**简单请求 (Simple Request)**判定逻辑。只有同时满足以下全部条件的请求, 才被允许直接发送:

- 方法为 `GET`, `POST`, 或 `HEAD`
- `Content-Type` 仅为 `application/x-www-form-urlencoded`, `multipart/form-data`, 或 `text/plain`
- 不包含任何自定义请求头 (Custom Headers)

一旦请求不满足上述任一条件 (例如使用 `PUT` 方法, 或携带 `Authorization` 头, 或 `Content-Type` 为 `application/json`), Blink 引擎在发出实际请求之前, 会自动发起一个 **OPTIONS 预检请求 (Preflight Request)** 至目标 URL, 以探询服务端是否明确授权此次跨域访问。

**CORS 响应头的联动关系**

| 响应头 | 作用 | 冲突规则 |
|---|---|---|
| `Access-Control-Allow-Origin` | 声明允许访问此资源的源 | 值为 `*` 时不可与 `Allow-Credentials: true` 共存 |
| `Access-Control-Allow-Credentials` | 声明是否允许跨域请求携带 Cookie | 为 `true` 时, `Allow-Origin` 必须为具体的源, 不可为 `*` |
| `Access-Control-Allow-Headers` | 声明服务端允许的自定义请求头白名单 | 预检请求通过后, 实际请求才被允许携带对应头部 |
| `Access-Control-Allow-Methods` | 声明服务端允许的 HTTP 方法白名单 | 同上 |
| `Access-Control-Max-Age` | 声明预检结果的缓存时长 (秒) | 减少不必要的 Preflight 往返开销 |

**`crossorigin` 属性与 Canvas 污染防御**

HTML 标签 (如 `<img>`, `<script>`, `<video>`) 在不声明 `crossorigin` 属性时, 默认以 **`no-cors`** 模式加载跨源资源。`no-cors` 模式的物理含义是: 浏览器允许加载该资源并将其渲染在页面上, 但不允许 JavaScript 代码读取该资源的任何原始数据。

以 `<canvas>` 绘图为例, 当通过 `drawImage()` 将一张以 `no-cors` 模式加载的跨源图片绘制到 Canvas 上下文时, 该 Canvas 便会被标记为**已污染 (Tainted)**。此后任何试图读取 Canvas 像素数据的操作 (`getImageData()`, `toDataURL()`) 均会被浏览器抛出 `SecurityError`, 这是对跨源像素信息泄露的物理防护。

```html
<!-- 以 no-cors (默认) 模式加载: 图片可渲染, 但 canvas 读取像素时触发 SecurityError -->
<!-- 浏览器在网络层允许请求但对 JS 层物理锁死像素读取权限 -->
<img id="noCorsImg" src="https://cross-origin.com/photo.jpg" />

<!-- 以 anonymous 模式加载: 发送不携带 Cookie 的 CORS 请求 -->
<!-- 服务端响应 Access-Control-Allow-Origin: * 后, canvas 可安全读取像素数据 -->
<img id="corsImg" src="https://cross-origin.com/photo.jpg" crossorigin="anonymous" />

<!-- 以 use-credentials 模式加载: 发送携带 Cookie 的 CORS 请求 -->
<!-- 服务端需响应具体源的 Allow-Origin 且 Allow-Credentials: true 方可解锁像素读取 -->
<img id="credImg" src="https://cross-origin.com/photo.jpg" crossorigin="use-credentials" />
```

---

## 3. 内容安全策略的演进与运行时哈希碰撞拦截

### CSP Level 3 Strict 策略的运行期校验内幕

**早期域名白名单 CSP 的结构性缺陷**

早期 CSP 实践中, 开发者普遍采用基于域名白名单的策略, 例如:

```
Content-Security-Policy: script-src 'self' https://cdn.jsdelivr.net https://www.google-analytics.com
```

这种方案存在根本性的结构缺陷。白名单中列出的 CDN 域名往往托管了大量由不同用户上传的 JavaScript 文件。攻击者只需在被信任的 CDN 上找到或上传一个包含恶意代码的合法 JS 文件, 便可通过 `<script src="https://cdn.jsdelivr.net/attacker-controlled.js">` 的方式完全绕过 CSP 的白名单检查。CSP 仅验证了脚本的**来源域名**, 而无法验证该来源域名所返回内容的**具体内容安全性**。

W3C CSP Level 3 的 Strict 模式通过引入 **Nonce** 与 **Hash** 机制从根本上解决了这一问题: 将信任锚点从"域名"细化到"每个具体脚本的内容标识符"。

---

### 基于 Nonce 与 Hash 的严格安全过滤流

**Nonce 机制**

服务端在每次处理 HTTP 请求时, 生成一个**密码学安全的随机字符串 (Nonce)**, 并将其同时注入两个位置:

1. HTTP 响应头的 CSP 指令: `script-src 'nonce-{random_value}'`
2. 页面 HTML 中每个合法 `<script>` 标签的 `nonce` 属性

浏览器 (Blink 引擎的 HTML Parser) 在遇到每个 `<script>` 标签时, 会从中提取 `nonce` 属性值, 与 CSP 响应头中声明的 Nonce 进行比对。只有完全匹配时, 该脚本才被允许进入 V8 编译队列。由于 Nonce 在每次请求时重新生成, 攻击者即使注入了 `<script>` 标签, 也无法预测当前请求的有效 Nonce 值。

```
// HTTP 响应头示例 (服务端每次请求动态生成 r4nd0mV4lu3)
// strict-dynamic: 已通过 nonce 验证的脚本动态创建的子脚本自动继承信任状态
// object-src 'none': 禁止所有 <object>/<embed> 插件, 封堵经典插件注入向量
// base-uri 'none': 禁止 <base> 标签篡改文档基准 URL, 防止相对路径劫持
Content-Security-Policy: script-src 'nonce-r4nd0mV4lu3' 'strict-dynamic'; object-src 'none'; base-uri 'none'
```

```html
<!-- 服务端将同一 Nonce 注入合法 script 标签的 nonce 属性 -->
<!-- Blink Parser 提取 nonce 属性值与 CSP 头中的声明进行字节级比对, 匹配则放行 V8 编译申请 -->
<script nonce="r4nd0mV4lu3">
  initializeApp();
</script>

<!-- 攻击者注入的脚本: 无有效 nonce 属性, 或 nonce 值已在下次请求时轮换失效 -->
<!-- Blink Parser 检测到 nonce 不匹配, 物理熔断该脚本的 V8 编译申请 -->
<!-- 浏览器控制台输出 CSP 违规报告: "Refused to execute inline script because it violates CSP" -->
<script>stealCookies()</script>
```

**Hash 机制**

对于内容固定不变的内联脚本, 可采用 Hash 方法替代 Nonce。服务端提前计算内联脚本内容的 SHA-256 哈希值, 将其 Base64 编码后写入 CSP 头:

```
Content-Security-Policy: script-src 'sha256-RFWPLDbv2BY+rCkDzsE+0fr8ylGr2R2faWMhq4lfEQc='
```

Blink 引擎的 HTML Parser 在遇到内联脚本时, 会对其**原始字符内容**计算 SHA-256 哈希值, 并与 CSP 头中声明的哈希值进行字节级比对。哪怕脚本内容有一个字符不同 (包括空格或换行符), 哈希值便会完全不同, 导致比对失败并触发物理熔断, 强制拒绝该脚本的 V8 编译申请。

**`strict-dynamic` 指令的信任传递**

在实际工程中, 被信任的第一方脚本往往需要动态加载第三方脚本 (例如通过 `document.createElement("script")` 动态插入)。若 CSP 中未列出所有第三方域名, 这些动态加载的脚本将被拦截。

`'strict-dynamic'` 指令解决了这一问题。其工作原理为: 凡是由已通过 Nonce 或 Hash 验证的**受信任脚本**动态创建并插入的 `<script>` 节点, 将自动继承该信任状态, 无需再通过域名白名单或 Nonce 验证。

Note: *`'strict-dynamic'` 会自动使 CSP 中的域名白名单与 `'unsafe-inline'` 失效 (向后兼容设计)。在 Strict CSP 模式下, 域名白名单在 `'strict-dynamic'` 存在时实际上不生效。*

```javascript
// 此脚本块本身通过 nonce 验证, 被 Blink 引擎标记为受信任的根节点
// 其动态创建并插入的子脚本将通过 strict-dynamic 机制自动继承此信任标记
// 无需将 "https://trusted-third-party.com" 显式写入 CSP 域名白名单

const script = document.createElement("script");
script.src = "https://trusted-third-party.com/analytics.js";
// appendChild 触发 Blink 检查: 父节点 (当前脚本) 已被信任, 子节点继承信任状态
// 该脚本被放行进入 V8 编译队列, 不触发 CSP 违规
document.head.appendChild(script);
```

**CSP 违规上报机制**

生产环境中应配置 `report-uri` 或 `report-to` 指令, 将所有 CSP 违规事件实时上报至安全监控端点:

```
Content-Security-Policy: script-src 'nonce-r4nd0mV4lu3' 'strict-dynamic'; object-src 'none'; report-uri /csp-violation-report
```

浏览器自动生成并 POST 至上报端点的违规 JSON payload 格式如下:

```json
{
  "csp-report": {
    "document-uri": "https://example.com/page",
    "violated-directive": "script-src-elem",
    "effective-directive": "script-src-elem",
    "original-policy": "script-src 'nonce-r4nd0mV4lu3' 'strict-dynamic'; object-src 'none'",
    "blocked-uri": "inline",
    "status-code": 200
  }
}
```

Note: *`blocked-uri` 字段为 `"inline"` 表示被拦截的是内联脚本。`violated-directive` 字段是 CSP 运行时安全违规日志中定位触发规则的关键字段; `effective-directive` 是实际生效的子指令, 二者在 Level 3 规范中可能不同。*

---

## 4. 跨站请求伪造防御状态机与高级Cookie沙盒强化

### CSRF 的隐式网络堆栈漏洞与双写校验

**CSRF 攻击的核心机理**

CSRF (Cross-Site Request Forgery) 的漏洞根源在于 HTTP 协议的一项基础设计行为: 浏览器在向任意域名发起 HTTP 请求时, 会在**网络栈层级**自动将该域名下存储的所有符合作用域条件的 Cookie 附加至请求头, 而不论该 HTTP 请求是由用户主动触发, 还是由第三方恶意站点的脚本或 HTML 元素被动触发。

攻击者利用此行为构造攻击场景如下:

1. 受害者已在 `bank.com` 完成登录, 浏览器持有该域的认证 Cookie。
2. 受害者访问攻击者控制的 `evil.com`。
3. `evil.com` 的 HTML 中包含 `<img src="https://bank.com/transfer?to=attacker&amount=10000">` 或一个自动提交的跨域表单。
4. 受害者浏览器加载 `evil.com` 时, 向 `bank.com` 发起该请求, 并**自动**携带 `bank.com` 的认证 Cookie。
5. `bank.com` 服务器无法仅凭 Cookie 区分此请求是否来自合法的用户主动操作, 从而执行转账。

**CSRF Token 双写校验 (Double Submit Cookie)**

传统防御方案的核心思路是: 利用同源策略对跨域读取的限制。

服务端生成一个随机 CSRF Token, 通过两种方式同时传递给客户端:

1. 写入一个不带 `HttpOnly` 标记的 Cookie (使 JS 可读取)
2. 嵌入 HTML 表单的隐藏字段, 或通过服务端渲染注入页面变量

客户端在发起状态变更请求时, 需将此 Token 同时作为请求参数 (或自定义请求头如 `X-CSRF-Token`) 发送。服务端对比 Cookie 中的 Token 与请求参数中的 Token 是否一致。其防御有效性的基础在于: 攻击者虽可触发跨域请求, 但受**同源策略**限制, 无法从 `bank.com` 的 Cookie 或 DOM 中读取 CSRF Token 的具体值, 因此无法在伪造请求中携带匹配的 Token。

```javascript
// 客户端从可读取的 Cookie 中提取 CSRF Token
// SameSite=Lax 已作为第一道防线大幅降低 CSRF 攻击面
// CSRF Token 双写校验作为纵深防御的第二道防线叠加使用
const getCsrfToken = () => {
  return document.cookie
    .split("; ")
    // 遍历 Cookie 字符串数组, 定位 csrf_token 键名对应的键值对
    .find((row) => row.startsWith("csrf_token="))
    // 提取等号后的值; 若未找到则返回 undefined (服务端将拒绝该请求)
    ?.split("=")[1];
};

fetch("/api/transfer", {
  method: "POST",
  headers: {
    "Content-Type": "application/json",
    // 自定义请求头触发 CORS Preflight, 跨域请求无法通过预检
    // 服务端同时校验此头部的值与 Cookie 中 csrf_token 的值是否一致
    "X-CSRF-Token": getCsrfToken(),
  },
  body: JSON.stringify({ to: "friend", amount: 100 }),
});
```

---

### SameSite 机制对 CSRF 的根源消灭与 Cookie 安全前缀

**SameSite 属性的三种状态机**

现代浏览器通过 `SameSite` Cookie 属性在网络栈层级实现了对 CSRF 攻击的根源性封杀, 其本质是控制 Cookie 在**跨站请求 (Cross-Site Request)** 中是否被自动携带:

- `SameSite=Strict`: 最严格模式。Cookie 仅在请求的**发起方与目标方完全同站**时才被携带。即使用户点击站外链接跳转至受保护站点, 浏览器也不会携带 Cookie (直到用户在目标站点内发起的下一个导航)。适用于对安全要求极高的场景。

- `SameSite=Lax`: 宽松模式 (现代浏览器的默认值)。Cookie 在跨站的**顶级导航 GET 请求**中被携带 (如用户点击链接), 但在跨站的 POST 请求, 以及由 `<img>`, `<script>`, `fetch()` 等发起的跨站子资源请求中不被携带。这覆盖了绝大多数 CSRF 攻击向量, 同时保留了正常跨站链接跳转的 Cookie 携带行为。

- `SameSite=None; Secure`: 跨站请求中始终携带 Cookie, 且**强制要求**同时设置 `Secure` 属性。适用于明确需要跨站 Cookie 的场景, 如嵌入第三方 iframe 的认证流。

**Cookie 原生安全强化属性**

| 属性 | 防御机制 |
|---|---|
| `HttpOnly` | 向 JS 运行时屏蔽 `document.cookie` 对此 Cookie 的读取权限, 使 XSS 攻击无法通过 `document.cookie` API 窃取认证令牌 |
| `Secure` | 强制 Cookie 仅通过 HTTPS 加密通道传输, 在 HTTP 明文通道中物理屏蔽此 Cookie 的网络层可见性 |

**Cookie 安全前缀机制**

Cookie 安全前缀是浏览器对 Cookie 写入操作施加的额外强制性约束, 无需服务端逻辑配合:

`__Host-` 前缀: 满足此前缀的 Cookie 必须同时满足以下全部硬性条件, 否则浏览器拒绝写入:
1. 必须携带 `Secure` 属性 (强制 HTTPS 通道)
2. 必须由 HTTPS 响应写入 (不允许子域 HTTP 降级写入)
3. `Path` 属性必须为 `/` (绑定至顶级路径, 阻止路径劫持)
4. **不允许**声明 `Domain` 属性 (防止 Cookie 被扩散至子域, 阻断子域污染攻击向量)

`__Secure-` 前缀: 相对宽松, 仅要求携带 `Secure` 属性且由 HTTPS 响应写入, 允许声明 `Domain` 和自定义 `Path`。

```
// 最严格的会话 Cookie 配置示例 (HTTP Set-Cookie 响应头)

Set-Cookie: __Host-SessionToken=eyJhbGc...; Secure; HttpOnly; SameSite=Strict; Path=/

// __Host- 前缀的五重物理防护层:
// Secure      -> 对抗 MITM 明文嗅探: Cookie 在非 HTTPS 连接中对网络层不可见
// HttpOnly    -> 对抗 XSS 窃取: JS 运行时的 document.cookie 无法触及此 Cookie
// SameSite=Strict -> 对抗 CSRF: 跨站发起的任何请求均不携带此 Cookie
// Path=/      -> 对抗路径混淆: Cookie 作用域强绑根路径, 阻止子路径钓鱼注入
// 无 Domain   -> 对抗子域污染: 浏览器自动绑定至精确主机名, 子域名无法读取或覆写
```

---

## 5. 前端认证安全矩阵与JWT签名伪造漏洞防御

### 敏感令牌存储的最佳工程实践与博弈

**三种存储方案的技术分野**

| 存储方案 | XSS 暴露面 | CSRF 暴露面 | 适用场景 |
|---|---|---|---|
| `localStorage` / `sessionStorage` | **极高** (同源 JS 可无限制读取, 无任何内置访问控制) | 低 (需手动添加至请求头) | 不推荐存储认证令牌 |
| `HttpOnly` Cookie | **极低** (JS 运行时无法读取) | 中等 (需配合 SameSite 防御) | 推荐的认证令牌存储方案 |
| 主线程内存闭包 (Memory Closure) | 低 (需 XSS 且处于同一执行期内) | 极低 | 适用于 SPA 的短期令牌, 页面刷新后自动失效 |

**`localStorage` 的安全缺陷**

`localStorage` 中的数据对当前域名下的**所有 JS 脚本**完全可见, 没有任何内置的访问控制机制。若应用中存在任何 XSS 漏洞 (哪怕是通过第三方 SDK 引入的), 攻击者的注入脚本可通过 `localStorage.getItem("token")` 一行代码完整窃取认证令牌, 且整个过程无任何浏览器层级的拦截机制。

**主线程内存闭包的令牌生命周期管理**

将令牌存储于 JS 模块的闭包变量中, 可避免令牌被持久化写入任何可被外部扫描的存储 API。其防御优势在于: 令牌仅在当前页面的 JS 堆内存中存在, 页面关闭或刷新后随 JS 堆回收而立即失效。但同时也意味着: 一旦同源 XSS 发生, 处于同一执行期的恶意脚本同样可能通过闭包作用域链读取到令牌。

```javascript
// 主线程闭包令牌管理模块
// 令牌被封装在 IIFE 创建的私有作用域内, 不挂载于 window 或任何全局对象
// 外部代码无法通过任何 Web Storage API 扫描到此令牌的存在

const tokenStore = (() => {
  // accessToken 的生命周期与当前页面 JS 堆的生命周期严格绑定
  // 主线程闭包令牌生命周期判定: 页面 unload 事件触发时 JS 堆被 GC 回收, 令牌同步消亡
  let accessToken = null;

  return {
    // 令牌写入: 仅在成功完成身份验证后由认证模块调用
    set: (token) => { accessToken = token; },
    // 令牌读取: 从闭包内存中返回当前令牌, 从不写入任何持久化存储
    get: () => accessToken,
    // 令牌清除: 登出流程必须调用此方法, 将堆中的令牌引用立即置为 null 触发 GC
    clear: () => { accessToken = null; },
  };
})();
```

---

### JWT 基础结构剖析与签名置空攻击防御

**JWT 三段式结构**

JSON Web Token (RFC 7519) 由三段 Base64URL 编码的 JSON 对象通过 `.` 分隔组成:

1. **Header**: 声明令牌类型 (`typ: "JWT"`) 与签名算法 (`alg: "HS256"` 或 `"RS256"`)。
2. **Payload**: 存放声明数据 (Claims), 包括标准声明 (`iss`, `sub`, `exp`, `iat`) 与自定义业务声明。

   Note: *Payload 仅做 Base64URL 编码而**不加密**, 任何持有令牌的人均可解码读取其内容。严禁在 Payload 中存放密码, 身份证号, 完整银行卡号等不可公开的敏感个人信息。*

3. **Signature**: 服务端使用 Header 声明的算法对 `base64url(Header) + "." + base64url(Payload)` 的拼接字符串进行签名运算的结果, 用于验证令牌内容在传输过程中未被篡改。

**`alg: "none"` 签名置空攻击**

部分早期 JWT 解析库在验签逻辑中存在一个根本性缺陷: 它们会读取 Header 中 `alg` 字段声明的算法来决定如何验证签名。攻击者可通过以下步骤构造伪造令牌:

1. 解码一个合法的 JWT。
2. 修改 Payload 中的身份字段 (例如将 `userId: "user123"` 改为 `userId: "admin"`)。
3. 将 Header 中的 `alg` 字段值修改为 `"none"`。
4. 移除末尾的 Signature 字段 (或保留空字符串)。
5. 重新 Base64URL 编码 Header 与修改后的 Payload, 拼接为新令牌。

若服务端使用了存在此漏洞的解析库, 它会因 `alg: "none"` 的声明而跳过签名校验步骤, 接受任意伪造的令牌, 导致身份鉴权完全失效。

**服务端算法硬性锁定防御**

防御此攻击的核心原则是: 服务端在验签时**绝不信任**令牌 Header 中声明的 `alg` 字段, 而是使用**服务端配置中预先硬性锁定的算法**进行校验, 并显式拒绝 `none` 状态位。

```javascript
import jwt from "jsonwebtoken";

const SECRET_KEY = process.env.JWT_SECRET;

const verifyToken = (token) => {
  // algorithms 参数硬性锁定了服务端允许的签名算法白名单
  // jsonwebtoken 库在验签前将 token header 中的 alg 与此白名单进行比对
  // alg 值不在白名单内 (包括 "none") 时, 直接抛出 JsonWebTokenError
  // 攻击者对 Header 中 alg 字段的任何篡改能力在此层被完全剥夺
  // 此检查发生在任何 Payload 解码操作之前, 不存在验签前读取 Payload 的漏洞窗口
  return jwt.verify(token, SECRET_KEY, { algorithms: ["HS256"] });
};

// 模拟攻击者构造的 alg: "none" 令牌 (Header 中 alg 字段已被篡改为 "none")
const attackerToken = "eyJhbGciOiJub25lIiwidHlwIjoiSldUIn0.eyJ1c2VySWQiOiJhZG1pbiJ9.";

try {
  // jwt.verify() 在算法白名单检查阶段即抛出异常
  // 程序流永远不会到达 Payload 读取与业务鉴权步骤
  const decoded = verifyToken(attackerToken);
} catch (err) {
  // 错误类型: JsonWebTokenError: invalid algorithm
  // 所有 alg: "none" 攻击均在此层被物理拦截, 业务逻辑层对此攻击完全无感知
  console.error("令牌验签失败, 拒绝请求:", err.message);
}
```

Note: *对于高安全等级场景, 推荐使用非对称算法 `RS256` (RSA-SHA256): 服务端使用私钥签名, 客户端或资源服务器使用公钥验签。私钥永远不离开签发服务器, 即使公钥泄露也无法伪造签名。*

---

## 6. 技术附录

### Web 安全核心规范术语索引

| 术语 | 定义 | 触发时机 | 核心防御作用 |
|---|---|---|---|
| `Trusted Types` | W3C 规范定义的浏览器原生 API, 强制所有写入 DOM XSS Sink 的数据必须经过具名策略工厂函数的转换处理 | 页面 CSP 声明 `require-trusted-types-for 'script'` 后, 所有对 `innerHTML` 等危险 Sink 的裸字符串写入操作 | 在引擎层面统一封堵所有 DOM XSS 注入路径, 强制建立集中式的数据流转换与安全审计入口 |
| `Site Isolation` | Chromium 浏览器架构特性, 将不同站点的文档强制分配至独立的操作系统渲染进程 | 浏览器启动后默认对所有跨站导航生效 | 从物理内存层面隔离不同站点的数据, 根本性防御 Spectre 类 CPU 边信道攻击 |
| `Strict CSP` | 基于 Nonce 或 Hash 机制构建的 Content Security Policy, 不依赖域名白名单 | HTTP 响应头中配置了 `nonce-{value}` 或 `sha256-{hash}` 的 `script-src` 指令 | 将脚本执行权限的信任锚点从域名细化至每个脚本的唯一内容标识符, 从根源消灭 CDN 白名单绕过 |
| `SameSite Control` | Cookie 属性, 控制浏览器在跨站 HTTP 请求中是否自动携带 Cookie | 浏览器在网络栈层级处理跨站请求时检查目标 Cookie 的 SameSite 属性 | 在网络栈层级阻断 CSRF 攻击利用浏览器自动附加 Cookie 的隐式行为 |
| `Cookie Prefixes` | 浏览器对 `__Host-` 和 `__Secure-` 前缀 Cookie 施加的额外强制性写入约束 | Set-Cookie 响应头中 Cookie 名称携带对应前缀时 | 防止 Cookie 被降级至 HTTP, 被写入错误路径, 或被子域名污染篡改 |
| `Double Submit Cookie` | CSRF 防御模式: 将 CSRF Token 同时写入不带 `HttpOnly` 的 Cookie 与请求参数, 服务端校验二者一致性 | 服务端处理所有状态变更 (POST/PUT/DELETE) 请求时 | 利用同源策略对跨域读取的限制, 使攻击者无法获取并复现有效的 CSRF Token |

### HTTP 防御响应头与核心 API 常数索引

| 响应头 / API | 标准值示例 | 核心防御作用 |
|---|---|---|
| `Content-Security-Policy` | `script-src 'nonce-r4nd0mV4lu3' 'strict-dynamic'; object-src 'none'; base-uri 'none'` | 控制页面可执行脚本的来源与内容标识符, 防御 XSS 注入脚本执行 |
| `Cross-Origin-Opener-Policy` | `same-origin` | 断绝当前文档与跨源弹出窗口的浏览器上下文组共享, 强制进程隔离 |
| `Cross-Origin-Embedder-Policy` | `require-corp` | 要求所有跨源子资源显式声明 CORP 许可, 确保 `crossOriginIsolated` 上下文的完整性 |
| `Cross-Origin-Resource-Policy` | `same-origin` | 声明此资源仅允许同源文档加载, 阻止跨源进程读取资源内容 |
| `Access-Control-Allow-Origin` | `https://app.example.com` | 声明允许跨域访问此资源的具体源, 不可与 `Allow-Credentials: true` 同时使用通配符 `*` |
| `Access-Control-Allow-Credentials` | `true` | 声明服务端允许跨域请求携带 Cookie, 必须与具体的 `Allow-Origin` 源配合使用 |
| `Strict-Transport-Security` | `max-age=63072000; includeSubDomains; preload` | 强制浏览器在指定时长内对此域名及其所有子域名使用 HTTPS, 防御 SSL 剥离攻击 |
| `trustedTypes.createPolicy()` | `trustedTypes.createPolicy("policy-name", { createHTML: fn })` | 注册具名的 Trusted Types 策略, 该策略是 TrustedHTML 对象的唯一合法生产工厂 |
| `__Host-Token` Cookie | `__Host-SessionId=...; Secure; HttpOnly; SameSite=Strict; Path=/` | 最高级别的 Cookie 安全配置, 强绑 HTTPS, 禁止子域扩散, 绑定根路径, 阻断 JS 读取 |
| `X-Content-Type-Options` | `nosniff` | 禁止浏览器对响应内容进行 MIME 类型嗅探, 防御 MIME 混淆攻击 |
| `Referrer-Policy` | `strict-origin-when-cross-origin` | 控制跨域请求携带的 `Referer` 头的信息粒度, 防止敏感 URL 路径泄露至第三方 |
