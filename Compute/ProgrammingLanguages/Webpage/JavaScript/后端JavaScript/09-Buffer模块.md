# 第九章: Node.js Buffer 模块完全教程

> **WARNING:** Buffer 直接操作物理内存, 任何越界写入、未初始化内存暴露或编码误判均可能引发数据损坏、敏感信息泄露乃至远程代码执行风险。生产环境中务必严格校验所有外部输入的 `size` 参数与字节偏移量。

---

## 目录

1. [什么是 Buffer](#1-什么是Buffer)

2. [现代创建 Buffer 实例的三大基础 API](#2-现代创建Buffer实例的三大基础 API)

3. [字符编码转换与字节长度陷阱](#3-字符编码转换与字节长度陷阱)
4. [基础读写语法与数值溢出机制](#4-基础读写语法与数值溢出机制)
5. [高频核心操作方法](#5-高频核心操作方法)
6. [真实开发场景具体使用演示](#6-真实开发场景具体使用演示)
7. [附录](#7-附录)

---

## 1. 什么是Buffer

### 1.1 通俗理解: 蓄水池与流水线暂存区

想象一条城市供水管道。水厂 (数据源) 以恒定速率向外泵水, 但用户家中的水龙头 (数据消费者) 时开时关、速率不均。为了协调两端速率差, 水厂在管道中段建造了一个**蓄水池**, 先把水暂存起来, 再按需供给。

Node.js 中的 `Buffer` 正是这个角色: 

- **数据源**: 磁盘文件、网络 socket、摄像头帧、音频采样。
- **蓄水池 (Buffer)**: 操作系统内核将原始字节流暂存于此固定内存区域。
- **消费者**: 业务逻辑代码按需读取。

### 1.2 为什么传统 JavaScript 字符串不够用?

传统 JavaScript 字符串底层以 **UTF-16** 编码存储在 V8 堆内存 (heap) 中, 每个字符固定占用 2 字节或 4 字节 (代理对)。这套机制处理文本极为高效, 但面对以下场景时完全无力: 

| 场景 | 问题 |
|------|------|
| 网络 TCP 原始数据包 | 字节序列无法与字符一一对应 |
| 图片/音频二进制文件 | 强制转字符串会引发编码错误与数据损坏 |
| 加密/哈希算法 | 必须精确操作单个字节的位模式 |
| 与 C/C++ 原生模块通信 | 需要与 `uint8_t*` 指针指向的内存直接交互 |

`Buffer` 专门为二进制数据而生, 它提供了一个**按字节随机寻址**的内存视图。

### 1.3 关键内存特性: V8 堆外固定内存

```
┌─────────────────────────────────────────┐
│           V8 引擎托管堆 (Heap)           │
│   { JS 对象, 字符串, 闭包, 数组... }     │
│                                         │
│   Buffer 对象元数据 (指针 + 长度)  ──────┼──┐
└─────────────────────────────────────────┘  │
                                             │ 指针指向
┌─────────────────────────────────────────┐  │
│      V8 堆外物理内存 (Off-Heap)          │◄─┘
│  [ 0x61, 0x62, 0x00, 0xFF, ... ]        │
│   ^ 固定大小, 创建后不可扩容/缩容        │
└─────────────────────────────────────────┘
```

- Buffer 在 **V8 堆外**向操作系统申请物理内存 (通过 `malloc` 或 `mmap` 系统调用)。
- V8 的垃圾回收器 (GC) **无法直接管理**这块内存, 其释放依赖 Node.js 内部的 `ArrayBuffer` 引用计数机制。
- 大小**一旦确定不可更改** (固定长度)。若需要更大空间, 必须创建新 Buffer 并复制数据。

Note: *Buffer 类继承自 `Uint8Array`, 因此它是合法的 TypedArray。底层 `ArrayBuffer` 是实际持有内存所有权的对象。*

---

## 2. 现代创建Buffer实例的三大基础 API

> **WARNING:** 严禁在任何现代 Node.js 代码中使用已废弃的 `new Buffer()` 构造函数。它不执行参数类型校验, 且存在安全漏洞——`new Buffer(10)` 与 `new Buffer([10])` 行为截然不同, 极易引发混淆与未初始化内存暴露。从 Node.js v6 起该 API 已被标记为废弃 (Deprecated)。

### 2.1 Buffer.alloc(size[, fill[, encoding]]) — 安全清零创建

**底层机制**: 调用 `calloc()` 系统调用 (或 `malloc()` + `memset()`), 分配内存后立即将每一个字节置为 `0x00`。相当于新建一间空教室——每张桌子都被擦干净, 不含任何上一届学生遗留的痕迹。

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `size` | `integer` | 是 | 申请的字节数。必须为整数且 `0 <= size <= buffer.constants.MAX_LENGTH` (约 4GB on 64-bit)。非整数触发 `TypeError`, 负数或超限触发 `RangeError` |
| `fill` | `string \| Buffer \| Uint8Array \| integer` | 否 | 初始填充值。默认为 `0`。若为字符串则按 `encoding` 编码后循环填充整块内存 |
| `encoding` | `string` | 否 | 当 `fill` 为字符串时生效的编码方案。默认 `'utf8'` |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 示例: Buffer.alloc 安全清零创建
// ─────────────────────────────────────────────────────────────────────────────

// 步骤 1: 向操作系统申请 10 字节的连续物理内存块
// 底层: Node.js 调用 uv_os_allocmem() -> malloc(10) + memset(ptr, 0, 10)
// 内存状态: [ 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00 ]
const safeBuf = Buffer.alloc(10);
console.log(safeBuf);
// 输出: <Buffer 00 00 00 00 00 00 00 00 00 00>
// 每个字节均为 0x00, 证明内存已完全清零, 无历史脏数据

// 步骤 2: 申请 10 字节并用单个字节值 0x61 (ASCII 'a') 填充
// 底层: 先 malloc(10), 再 memset(ptr, 0x61, 10), 每个字节均被写入 0x61
// 内存状态: [ 0x61, 0x61, 0x61, 0x61, 0x61, 0x61, 0x61, 0x61, 0x61, 0x61 ]
const filledBuf = Buffer.alloc(10, 0x61);
console.log(filledBuf);
// 输出: <Buffer 61 61 61 61 61 61 61 61 61 61>
console.log(filledBuf.toString());
// 输出: 'aaaaaaaaaa'(0x61 = 97 = 'a' 的 ASCII 码)

// 步骤 3: 申请 10 字节并用字符串 'ab' 按 utf8 循环填充
// 底层: 'ab' 编码为 [ 0x61, 0x62 ], 然后在 10 字节内存中循环写入: 
//        [ 0x61, 0x62, 0x61, 0x62, 0x61, 0x62, 0x61, 0x62, 0x61, 0x62 ]
const strFilledBuf = Buffer.alloc(10, 'ab', 'utf8');
console.log(strFilledBuf);
// 输出: <Buffer 61 62 61 62 61 62 61 62 61 62>
```

### 2.2 Buffer.allocUnsafe(size) — 高性能非清零创建

**底层机制**: 直接调用 `malloc(size)`, 跳过 `memset` 清零步骤。返回的内存块指向操作系统分配的原始物理页帧——该页帧可能曾被其他进程或本进程的历史数据占用, 其中仍残留任意位模式 (即"脏数据")。

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `size` | `integer` | 是 | 申请的字节数。参数校验规则与 `Buffer.alloc` 完全相同, 但不执行 `memset` |

> **WARNING:** `Buffer.allocUnsafe` 返回的内存区域包含任意历史残留数据。若在未完全覆写之前将其内容传输给客户端、写入日志或序列化输出, 将直接导致**敏感内存信息泄露** (如历史密钥、用户 token、数据库查询结果片段等)。仅在确保创建后立即被完整覆写 (如 `fs.read()` 直接填充) 的场景下使用。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 示例: Buffer.allocUnsafe 脏数据演示(安全风险直观展示)
// ─────────────────────────────────────────────────────────────────────────────

// 步骤 1: 申请 10 字节内存, 不清零
// 底层: malloc(10) 直接返回物理内存地址, 该地址对应的页帧内容未被擦除
// 注意: 每次运行输出内容不同, 取决于操作系统内存分配器的当前状态
const unsafeBuf = Buffer.allocUnsafe(10);
console.log(unsafeBuf);
// 可能输出(示例, 实际值随机): <Buffer 00 00 00 00 00 00 00 00 00 00>
// 也可能输出: <Buffer a8 3f 00 00 01 00 00 00 b0 3f>(历史残留字节)
// 这些非零字节是真实的"脏数据", 可能是本次进程或内核历史写入的任意内容

// 步骤 2: 与 Buffer.alloc 的性能差异原因分析
// alloc     底层: malloc(N) + memset(ptr, 0, N)  → O(N) 时间复杂度写入
// allocUnsafe 底层: malloc(N) 仅此一步           → O(1) 分配, 无写操作
// 当 N 极大(如处理 MB 级音视频帧)时, 省略 memset 的性能提升非常显著

// 步骤 3: 正确的使用姿势——创建后立即完整覆写
const correctUsage = Buffer.allocUnsafe(4);
// 紧随其后完整填充, 使旧数据被完全覆盖, 此后安全
correctUsage.writeUInt32BE(0xdeadbeef, 0);
// 内存状态: [ 0xde, 0xad, 0xbe, 0xef ]——由我们写入的数据完整占据
console.log(correctUsage);
// 输出: <Buffer de ad be ef>
```

### 2.3 Buffer.from(source[, ...]) — 从已有数据创建

此方法存在多个重载签名, 根据第一个参数的类型触发不同的底层行为。

#### 重载 A: Buffer.from(array)

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `array` | `integer[]` | 是 | 包含字节值 (0-255) 的数组。每个元素取低 8 位 (即 `value & 0xFF`), 超出范围的值会被截断而非报错 |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 重载 A: 从字节数组创建
// ─────────────────────────────────────────────────────────────────────────────

// 将数组 [0x41, 0x42, 0x43] 的每个元素写入新申请的 3 字节内存
// 底层: malloc(3) + 逐元素赋值 ptr[i] = array[i] & 0xFF
// 内存状态: [ 0x41, 0x42, 0x43 ]
const fromArray = Buffer.from([0x41, 0x42, 0x43]);
console.log(fromArray.toString());
// 输出: 'ABC'(0x41='A', 0x42='B', 0x43='C')

// 超出 255 的值会被截断: 300 的二进制是 0b100101100, 取低 8 位 = 0b00101100 = 44
const overflowArray = Buffer.from([300, 256, -1]);
console.log(overflowArray);
// 300 & 0xFF = 44 (0x2C), 256 & 0xFF = 0 (0x00), (-1) & 0xFF = 255 (0xFF)
// 输出: <Buffer 2c 00 ff>
```

#### 重载 B: Buffer.from(string[, encoding])

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `string` | `string` | 是 | 待编码的源字符串 |
| `encoding` | `string` | 否 | 编码方案。默认 `'utf8'`。有效值包括 `'utf8'`, `'utf16le'`, `'latin1'`, `'base64'`, `'base64url'`, `'hex'`, `'ascii'`, `'binary'` |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 重载 B: 从字符串创建(编码转换核心)
// ─────────────────────────────────────────────────────────────────────────────

// 将字符串 'Hello' 按 UTF-8 编码写入 Buffer
// 'H'=0x48, 'e'=0x65, 'l'=0x6C, 'l'=0x6C, 'o'=0x6F
// 底层: V8 将 JS 字符串 UTF-16 内部表示转换为 UTF-8 字节序列, 写入新申请的内存
const fromStr = Buffer.from('Hello', 'utf8');
console.log(fromStr);
// 输出: <Buffer 48 65 6c 6c 6f>

// 默认编码就是 utf8, 省略第二参数等价
const defaultEnc = Buffer.from('Hello');
console.log(defaultEnc.equals(fromStr));
// 输出: true——字节内容完全一致

// Base64 编码模式: 将 base64 字符串解码为原始字节
// 'SGVsbG8=' 是 'Hello' 的 base64 编码
// 底层: 按 base64 字母表将每 4 个字符映射为 3 个字节
const fromBase64 = Buffer.from('SGVsbG8=', 'base64');
console.log(fromBase64.toString('utf8'));
// 输出: 'Hello'
```

#### 重载 C: Buffer.from(arrayBuffer[, byteOffset[, length]]) — 共享内存视图

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `arrayBuffer` | `ArrayBuffer \| SharedArrayBuffer` | 是 | 已存在的底层内存持有者。**不复制数据**, 创建的 Buffer 与传入的 arrayBuffer 共享同一物理内存地址 |
| `byteOffset` | `integer` | 否 | 视图起始字节偏移量 (相对于 arrayBuffer 起点)。默认 `0` |
| `length` | `integer` | 否 | 视图覆盖的字节数。默认至 arrayBuffer 末尾 |

> **WARNING:** `Buffer.from(arrayBuffer)` 创建的是**共享内存视图**, 修改返回的 Buffer 会直接写入同一物理内存, 反之亦然。这在多线程 (`worker_threads`) + `SharedArrayBuffer` 场景下若无同步原语保护, 将导致数据竞争 (data race) 与不确定行为。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 重载 C: 共享 ArrayBuffer 内存视图(关键陷阱演示)
// ─────────────────────────────────────────────────────────────────────────────

// 创建一个底层 ArrayBuffer(8 字节原始内存, 由 JS 引擎持有所有权)
// 底层: 在 V8 堆外调用 malloc(8), ArrayBuffer 对象保存该指针
const ab = new ArrayBuffer(8);

// 创建 Buffer 视图: 不复制, 直接让 Buffer 的内部指针指向 ab 的同一块内存
// 底层: Buffer 对象的 [ptr, length] = [ab.ptr, 8], 两者共享地址空间
const sharedBuf = Buffer.from(ab);
console.log(sharedBuf);
// 输出: <Buffer 00 00 00 00 00 00 00 00>

// 通过 Uint32Array 修改 ArrayBuffer 的原始内存
// 底层: 将 ab 内存地址 offset=0 处写入 4 字节整数 0xDEADBEEF (大端)
const uint32View = new Uint32Array(ab);
uint32View[0] = 0xDEADBEEF;

// sharedBuf 与 ab 共享内存, 所以它立即反映了上方的写入
// 内存已被改变: [ 0xEF, 0xBE, 0xAD, 0xDE, 0x00, 0x00, 0x00, 0x00 ](x86 小端序)
console.log(sharedBuf);
// 输出: <Buffer ef be ad de 00 00 00 00>——证实共享内存被同步修改

// 创建部分视图: 仅映射 ab 的第 2~5 字节(byteOffset=2, length=4)
const partialView = Buffer.from(ab, 2, 4);
// 该 Buffer 的内部指针 = ab.ptr + 2, 长度 = 4
console.log(partialView);
// 输出: <Buffer ad de 00 00>——仅显示 ab 从第 2 字节起的 4 字节
```

---

## 3. 字符编码转换与字节长度陷阱

### 3.1 常见编码方案速览

| 编码名称 | 适用场景 | 字节/字符比 | 说明 |
|----------|----------|-------------|------|
| `utf8` | 通用文本(默认) | 1-4 字节/字符 | ASCII 字符 1 字节, 中文 3 字节, emoji 4 字节 |
| `utf16le` | Windows 内部、BOM 文件 | 2-4 字节/字符 | Node.js 的 `ucs2` 是其别名 |
| `latin1` / `binary` | 传统 ISO-8859-1 文本 | 1 字节/字符 | 只支持 0-255 码点 |
| `base64` | HTTP 传输、Data URL | 约 1.33 字节/原始字节 | 每 3 原始字节编码为 4 ASCII 字符 |
| `base64url` | URL 安全的 base64 | 同上, 无 `+/` 字符 | 用 `-_` 替换 `+/`, 省略 `=` 补位 |
| `hex` | 调试、加密 | 2 字符/字节 | 每字节以两位十六进制表示 |

### 3.2 编码转换示例

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 编码转换: toString 与 Buffer.from 的编码参数配合
// ─────────────────────────────────────────────────────────────────────────────

const original = Buffer.from('Node.js', 'utf8');
// 内存: [ 0x4E, 0x6F, 0x64, 0x65, 0x2E, 0x6A, 0x73 ](7 字节)

// 转为 hex 字符串: 每字节变为两位十六进制字符
// 底层: 遍历每个字节 b, 输出 sprintf("%02x", b) 的拼接结果
console.log(original.toString('hex'));
// 输出: '4e6f64652e6a73'(14 个字符 = 7 字节 × 2)

// 转为 base64 字符串: 每 3 字节编码为 4 个 ASCII 字符
// [0x4E, 0x6F, 0x64] -> 'Tm9k', [0x65, 0x2E, 0x6A] -> 'ZS5q', [0x73] -> 'cw=='
console.log(original.toString('base64'));
// 输出: 'Tm9kZS5qcw=='
```

### 3.3 字节长度陷阱: .length vs 字节数

> **WARNING:** 直接使用 `string.length` 计算分配缓冲区大小是危险的。对于包含多字节字符(中文、日文、emoji 等)的字符串, `.length` 返回的是**字符数(UTF-16 码元数)**, 而非 UTF-8 编码所需的**字节数**。按此值分配 Buffer 将导致内容截断。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 字节长度陷阱: 中文字符的 .length 欺骗性
// ─────────────────────────────────────────────────────────────────────────────

const chineseStr = '你好';

// 陷阱: JS 字符串 .length 返回 UTF-16 码元数, 每个汉字恰好是 1 个码元
// 因此 .length = 2(字符数)——这不代表字节数！
console.log(chineseStr.length);
// 输出: 2(仅表示有 2 个字符)

// 事实: UTF-8 编码中, 每个汉字(U+4E00~U+9FFF 范围)占用 3 个字节
// '你' -> UTF-8 -> 0xE4 0xBD 0xA0
// '好' -> UTF-8 -> 0xE5 0xA5 0xBD
// 底层: Node.js 调用 V8 的字符串编码器将 UTF-16 内部表示转换为 UTF-8 字节序列
const chineseBuf = Buffer.from(chineseStr, 'utf8');
console.log(chineseBuf.length);
// 输出: 6(3 字节/汉字 × 2 汉字 = 6 字节)

// 对比: emoji 在 JS 中占 2 个 UTF-16 码元(代理对), 在 UTF-8 中占 4 字节
const emoji = '😀';
console.log(emoji.length);     // 输出: 2(代理对占 2 个 UTF-16 码元)
console.log(Buffer.from(emoji).length); // 输出: 4(UTF-8 编码 4 字节)
```

### 3.4 Buffer.byteLength(string[, encoding]) — 精确预计算字节数

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `string` | `string \| Buffer \| TypedArray \| DataView \| ArrayBuffer \| SharedArrayBuffer` | 是 | 待计算长度的数据。若传入 Buffer 或 TypedArray, 直接返回其 `.byteLength` |
| `encoding` | `string` | 否 | 仅当 `string` 为字符串类型时生效的编码方案。默认 `'utf8'` |

**返回值**: `integer` 类型, 即该字符串在指定编码下转换后的字节数。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// Buffer.byteLength: 在不创建 Buffer 实例的情况下预知字节长度
// ─────────────────────────────────────────────────────────────────────────────

// 正确做法: 先用 byteLength 精确计算所需字节数, 再用该值分配 Buffer
// 底层: 内部执行一次纯计数的编码遍历, 不分配任何堆外内存
const text = '你好, Node.js!';

const byteCount = Buffer.byteLength(text, 'utf8');
console.log(byteCount);
// '你'=3, '好'=3, ','=1, ' '=1, 'N'=1...'!'=1 → 共 14 字节
// 输出: 14

// 正确分配场景: 按精确字节数分配, 不浪费内存, 不截断内容
const exactBuf = Buffer.alloc(byteCount);
exactBuf.write(text, 0, byteCount, 'utf8');
console.log(exactBuf.toString('utf8'));
// 输出: '你好, Node.js!'——完整无截断

// 与 base64 编码的字节数比较
console.log(Buffer.byteLength('SGVsbG8=', 'base64'));
// 'Hello' 的 base64, 解码后实际字节数
// 输出: 5(base64 解码后 5 字节)
```

---

## 4. 基础读写语法与数值溢出机制

### 4.1 按索引读写单个字节

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 按索引操作: buf[index] 直接寻址读写
// ─────────────────────────────────────────────────────────────────────────────

// 创建一个 5 字节已清零 Buffer
// 内存: [ 0x00, 0x00, 0x00, 0x00, 0x00 ]
const rwBuf = Buffer.alloc(5);

// 读取索引 0 处的字节值
// 底层: 直接取 *(ptr + 0) 处的 uint8 值并返回
console.log(rwBuf[0]);
// 输出: 0(初始为 0x00)

// 写入索引 2 处值为 0xFF(十进制 255)
// 底层: *(ptr + 2) = 0xFF——单次内存写入操作
rwBuf[2] = 0xFF;
console.log(rwBuf);
// 输出: <Buffer 00 00 ff 00 00>
// 索引 2 的字节已由 0x00 变为 0xFF

// 读取刚写入的值
console.log(rwBuf[2]);
// 输出: 255(0xFF 的十进制表示)
```

### 4.2 数值溢出与截断机制(位操作详解)

> **WARNING:** 向 `buf[index]` 写入超出 `[0, 255]` 范围的值时, Node.js **不会抛出异常**, 而是静默地执行位截断。这意味着业务逻辑中的计算错误会被无声吞咽, 导致极难排查的数据损坏 bug。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 数值溢出: 底层位截断机制演示
// ─────────────────────────────────────────────────────────────────────────────

const overflowBuf = Buffer.alloc(4);

// ── 案例 1: 写入 256(恰好比 0xFF 多 1)──────────────────────────────────────
// 256 的二进制: 0b_0000_0001_0000_0000(9 位)
// 底层截断规则: 仅保留低 8 位(相当于 value & 0xFF 或 value % 256)
// 256 & 0xFF = 0b_0000_0000 = 0x00 = 0("进位"被丢弃)
overflowBuf[0] = 256;
console.log(overflowBuf[0]);
// 输出: 0(进位丢失, 值回卷至 0)

// ── 案例 2: 写入 257 ──────────────────────────────────────────────────────────
// 257 的二进制: 0b_0000_0001_0000_0001
// 257 & 0xFF = 0b_0000_0001 = 0x01 = 1
overflowBuf[1] = 257;
console.log(overflowBuf[1]);
// 输出: 1

// ── 案例 3: 写入负数 -1 ──────────────────────────────────────────────────────
// -1 在 JavaScript 中以 IEEE 754 双精度浮点或补码整数表示
// 底层截断: -1 转为 32 位补码 = 0xFFFFFFFF, 取低 8 位 = 0xFF = 255
// 等价: (-1 % 256 + 256) % 256 = 255
overflowBuf[2] = -1;
console.log(overflowBuf[2]);
// 输出: 255(-1 的低 8 位即 0xFF)

// ── 案例 4: 写入 -256 ────────────────────────────────────────────────────────
// -256 的 32 位补码 = 0xFFFFFF00, 取低 8 位 = 0x00 = 0
overflowBuf[3] = -256;
console.log(overflowBuf[3]);
// 输出: 0

console.log(overflowBuf);
// 输出: <Buffer 00 01 ff 00>——四个截断后的结果排列在内存中
```

### 4.3 buf.write(string[, offset[, length]][, encoding]) — 字符串写入

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `string` | `string` | 是 | 待写入的字符串内容 |
| `offset` | `integer` | 否 | 从 Buffer 的第几个字节开始写入。默认 `0`。范围 `[0, buf.length)` |
| `length` | `integer` | 否 | 最多写入的字节数。默认 `buf.length - offset`。超出此限制时截断而非报错 |
| `encoding` | `string` | 否 | 字符串编码方案。默认 `'utf8'` |

**返回值**: `integer` 类型, 表示实际写入的字节数(可能因空间不足而小于字符串编码后的总字节数)。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// buf.write: 带偏移量写入与截断演示
// ─────────────────────────────────────────────────────────────────────────────

// 创建 10 字节缓冲区(全零)
// 内存: [ 0x00 × 10 ]
const writeBuf = Buffer.alloc(10);

// 从 offset=0 写入 'Hello'(5 字节 UTF-8)
// 底层: 将 'Hello' 编码为 [0x48, 0x65, 0x6C, 0x6C, 0x6F],
//        依次写入 ptr+0 到 ptr+4 共 5 个内存地址
const bytesWritten1 = writeBuf.write('Hello', 0, 10, 'utf8');
console.log(bytesWritten1);
// 输出: 5(实际写入 5 字节)
console.log(writeBuf);
// 输出: <Buffer 48 65 6c 6c 6f 00 00 00 00 00>

// 从 offset=5 再写入 'World'(5 字节)
// 底层: 将 [0x57, 0x6F, 0x72, 0x6C, 0x64] 写入 ptr+5 到 ptr+9
const bytesWritten2 = writeBuf.write('World', 5, 5, 'utf8');
console.log(bytesWritten2);
// 输出: 5
console.log(writeBuf.toString());
// 输出: 'HelloWorld'——两次写入拼接在连续内存中

// 截断演示: Buffer 剩余空间不足以容纳完整字符串
const shortBuf = Buffer.alloc(3);
// 尝试写入 'Hello'(需要 5 字节), 但 Buffer 只有 3 字节
// 底层: 当编码到第 3 字节时检测到 offset + written >= buf.length, 停止写入
const truncated = shortBuf.write('Hello');
console.log(truncated);
// 输出: 3(只写入了 3 字节)
console.log(shortBuf.toString());
// 输出: 'Hel'——'lo' 被截断('H'=0x48, 'e'=0x65, 'l'=0x6C)

// 多字节字符截断的危险性: 中文字符需要 3 字节, 若空间只剩 1 或 2 字节
const dangerBuf = Buffer.alloc(4);
// '你' 需要 3 字节, '好' 也需要 3 字节, 共 6 字节, 但 Buffer 只有 4 字节
// 底层: '你' 的 3 字节 [0xE4, 0xBD, 0xA0] 成功写入, 余 1 字节无法容纳 '好' 的完整 3 字节
const chineseWrite = dangerBuf.write('你好');
console.log(chineseWrite);
// 输出: 3(只写入了 '你' 的完整 3 字节, '好' 被完全跳过)
console.log(dangerBuf.toString('utf8'));
// 输出: '你'——'好' 因空间不足而被完整省略(不写入不完整的字节序列)
```

---

## 5. 高频核心操作方法

### 5.1 Buffer.concat(list[, totalLength]) — 合并多个 Buffer

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `list` | `(Buffer \| Uint8Array)[]` | 是 | 待合并的 Buffer 或 Uint8Array 数组。传入空数组返回长度为 0 的新 Buffer |
| `totalLength` | `integer` | 否 | 合并结果的总字节数上限。若省略, 则内部先遍历数组累加各元素 `.length` 以确定总长(额外 O(N) 开销)。若指定值小于实际总长, 结果将被截断 |

**返回值**: 全新分配的 `Buffer`, 数据从所有源 Buffer 按顺序复制而来(深拷贝)。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// Buffer.concat: 合并多段网络数据包(TCP 分片场景模拟)
// ─────────────────────────────────────────────────────────────────────────────

// 模拟 TCP 接收到的三个数据分片
// chunk1 内存: [ 0x48, 0x65, 0x6C, 0x6C, 0x6F ]('Hello')
const chunk1 = Buffer.from('Hello');
// chunk2 内存: [ 0x2C, 0x20 ](', ')
const chunk2 = Buffer.from(', ');
// chunk3 内存: [ 0x57, 0x6F, 0x72, 0x6C, 0x64 ]('World')
const chunk3 = Buffer.from('World');

// 合并: 先计算总长度(3 次求和), 再 malloc(12), 再依次 memcpy 三段数据
// 底层等价于: 
//   ptr = malloc(chunk1.length + chunk2.length + chunk3.length)
//   memcpy(ptr, chunk1.ptr, 5)
//   memcpy(ptr+5, chunk2.ptr, 2)
//   memcpy(ptr+7, chunk3.ptr, 5)
const merged = Buffer.concat([chunk1, chunk2, chunk3]);
console.log(merged.toString());
// 输出: 'Hello, World'

// 性能优化: 预先提供 totalLength, 避免内部的累加遍历
// 适用于已知总长度的高频合并场景(如流处理的批量收包)
const mergedFast = Buffer.concat([chunk1, chunk2, chunk3], 12);
console.log(mergedFast.equals(merged));
// 输出: true——内容完全一致

// totalLength 截断演示: 指定值小于实际总长
const truncatedMerge = Buffer.concat([chunk1, chunk2, chunk3], 7);
console.log(truncatedMerge.toString());
// 输出: 'Hello, '(仅前 7 字节, chunk3 的内容被完全丢弃)
```

### 5.2 buf.copy(target[, targetStart[, sourceStart[, sourceEnd]]]) — 精确内存复制

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `target` | `Buffer \| Uint8Array` | 是 | 数据写入的目标缓冲区。可以是 `buf` 自身(用于内部数据移位) |
| `targetStart` | `integer` | 否 | 在 `target` 中开始写入的字节索引。默认 `0` |
| `sourceStart` | `integer` | 否 | 从 `buf` 中开始读取的字节索引。默认 `0` |
| `sourceEnd` | `integer` | 否 | 从 `buf` 中结束读取的字节索引(不含该索引处的字节)。默认 `buf.length` |

**返回值**: `integer` 类型, 表示实际复制的字节数。

**底层**: 调用 `memmove(target.ptr + targetStart, buf.ptr + sourceStart, length)`, 支持源与目标内存重叠的安全复制。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// buf.copy: 精确四参数控制内存块复制
// ─────────────────────────────────────────────────────────────────────────────

// 源 Buffer A: 存储 'ABCDE'
// 内存 A: [ 0x41, 0x42, 0x43, 0x44, 0x45 ](索引 0-4)
const sourceA = Buffer.from('ABCDE');

// 目标 Buffer B: 全零, 10 字节
// 内存 B: [ 0x00 × 10 ](索引 0-9)
const targetB = Buffer.alloc(10);

// 操作: 将 A 的索引 1 到 3(即 'B', 'C')复制到 B 的索引 3 开始处
// sourceStart=1: 从 A 的第 1 字节(0x42='B')开始读取
// sourceEnd=3: 读取到 A 的第 2 字节(0x43='C')为止(不含索引 3)
// targetStart=3: 写入到 B 的第 3 字节位置
// 复制字节数 = sourceEnd - sourceStart = 3 - 1 = 2
// 底层: memmove(B.ptr+3, A.ptr+1, 2) 将 [0x42, 0x43] 写入 B 的 ptr+3 和 ptr+4
const bytesCopied = sourceA.copy(targetB, 3, 1, 3);
console.log(bytesCopied);
// 输出: 2(成功复制 2 字节)

console.log(targetB);
// 内存 B 状态: [ 0x00, 0x00, 0x00, 0x42, 0x43, 0x00, 0x00, 0x00, 0x00, 0x00 ]
// 输出: <Buffer 00 00 00 42 43 00 00 00 00 00>
console.log(targetB.toString('utf8', 3, 5));
// 输出: 'BC'——验证目标位置 3-4 确实写入了 'B' 和 'C'
```

### 5.3 buf.subarray([start[, end]]) — 共享内存切片

> **WARNING:** `buf.subarray()` 返回的新 Buffer **与原 Buffer 共享同一物理内存地址区间**, 对切片的任何写入都会同步修改原 Buffer。这与 JavaScript 数组的 `.slice()` (产生独立副本) 行为截然不同, 是导致生产环境数据污染的高频来源。

| 参数名 | 数据类型 | 是否必填 | 底层行为描述 |
|--------|----------|----------|--------------|
| `start` | `integer` | 否 | 切片起始字节索引 (含)。支持负数索引, `-N` 等价于 `buf.length - N`。默认 `0` |
| `end` | `integer` | 否 | 切片结束字节索引 (不含)。支持负数索引。默认 `buf.length` |

**返回值**: 新的 `Buffer` 对象, 其内部指针 `= original.ptr + start`, 长度 `= end - start`。无内存分配, 无数据复制, 时间复杂度 O(1)。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// buf.subarray: 共享内存切片陷阱与深拷贝解法
// ─────────────────────────────────────────────────────────────────────────────

// 原始 Buffer: 内存 [ 0x41, 0x42, 0x43, 0x44, 0x45 ]('ABCDE')
const original = Buffer.from('ABCDE');

// subarray 切片: 返回视图指向 original.ptr+1, 长度 3
// 底层: 新 Buffer 对象 { ptr: original.ptr + 1, length: 3 }
// 未发生任何内存分配或数据复制——O(1) 操作
const slice = original.subarray(1, 4);
console.log(slice.toString());
// 输出: 'BCD'(索引 1-3 的内容)

// ── 陷阱演示: 修改切片, 原 Buffer 同步变化 ──────────────────────────────────
// 将切片的第 0 字节(对应 original 的第 1 字节)写入 0x58('X')
// 底层: *(slice.ptr + 0) = 0x58, 即 *(original.ptr + 1) = 0x58
slice[0] = 0x58;
console.log(original.toString());
// 输出: 'AXCDE'——原 Buffer 的 'B' 已被修改为 'X'!

// ── 负数索引演示 ─────────────────────────────────────────────────────────────
const resetBuf = Buffer.from('ABCDE');
// start=-3 等价于 5-3=2, end=-1 等价于 5-1=4
// 即 subarray(2, 4), 返回索引 2-3 的内容
const negSlice = resetBuf.subarray(-3, -1);
console.log(negSlice.toString());
// 输出: 'CD'

// ── 解决方案 A: Buffer.from(slice) 深拷贝 ───────────────────────────────────
const freshBuf = Buffer.from('ABCDE');
const sharedSlice = freshBuf.subarray(1, 4);
// Buffer.from 传入 Buffer 时, 会 malloc 新内存并 memcpy 数据——真正的副本
const deepCopy = Buffer.from(sharedSlice);
deepCopy[0] = 0x58;
console.log(freshBuf.toString());
// 输出: 'ABCDE'——原 Buffer 未受影响, 深拷贝隔离成功

// ── 解决方案 B: buf.copy 到新分配的 Buffer ───────────────────────────────────
const srcBuf = Buffer.from('ABCDE');
const isolated = Buffer.alloc(3);
// 将 srcBuf 的索引 1-3('BCD')复制到新 Buffer
srcBuf.copy(isolated, 0, 1, 4);
isolated[0] = 0x58;
console.log(srcBuf.toString());
// 输出: 'ABCDE'——原 Buffer 同样未受影响
```

---

## 6. 真实开发场景具体使用演示

### 案例 A: 图片文件与 Base64 字符串互转

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 案例 A: 图片 <-> Base64 互转(前端 Data URL 生成)
// ─────────────────────────────────────────────────────────────────────────────

// Node.js 内置模块, 无需额外安装
const fs = require('fs');
const path = require('path');

// ── 阶段 1: 图片文件 -> Base64 字符串 ──────────────────────────────────────

// fs.readFileSync 发起 open() + read() 系统调用, 将文件内容读入 V8 堆外 Buffer
// 返回类型: Buffer(包含图片的完整原始字节序列)
// 底层: libuv 调用 uv_fs_open -> uv_fs_read -> 将文件描述符内容写入 Buffer 内存
const imageBuffer = fs.readFileSync(path.join(__dirname, 'sample.png'));
// imageBuffer 此时是 PNG 文件的完整字节序列, 例如: 
// [ 0x89, 0x50, 0x4E, 0x47, ... ](PNG 魔数头 + 数据块)

// 将原始字节序列转换为 Base64 字符串
// 底层: 每 3 个连续字节取 24 位, 按 6 位一组映射到 Base64 字母表的 4 个字符
// 最终字符串长度约为 ceil(imageBuffer.length / 3) * 4
const base64String = imageBuffer.toString('base64');

// 拼接 HTML <img> 标签所需的 Data URL 格式
// 浏览器解析 src="data:image/png;base64,<base64String>" 时直接解码并渲染, 无需 HTTP 请求
const dataUrl = `data:image/png;base64,${base64String}`;
console.log(dataUrl.substring(0, 60) + '...');
// 输出: 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAA...'(截断显示)

// ── 阶段 2: Base64 字符串 -> 图片文件(还原保存) ──────────────────────────

// 将 Base64 字符串重新解码为原始字节 Buffer
// 底层: 按 Base64 字母表逆映射, 每 4 个字符还原为 3 字节
const restoredBuffer = Buffer.from(base64String, 'base64');

// 验证还原数据与原始数据完全一致(字节级比较)
console.log(restoredBuffer.equals(imageBuffer));
// 输出: true——字节完全一致

// 将还原的 Buffer 写回磁盘
// fs.writeFileSync 发起 open() + write() 系统调用, 将 Buffer 内存内容写入文件
fs.writeFileSync(path.join(__dirname, 'restored.png'), restoredBuffer);
console.log('图片已还原至 restored.png');
```

### 案例 B: 流式读取中文防止乱码

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 案例 B: string_decoder 防止多字节字符跨包乱码
// ─────────────────────────────────────────────────────────────────────────────

// Node.js 内置的 string_decoder 模块, 专门处理跨 Buffer 的多字节字符边界问题
const { StringDecoder } = require('string_decoder');

// 创建解码器, 声明目标编码为 utf8
// 内部维护一个 4 字节的"不完整序列暂存区"(incomplete char buffer)
const decoder = new StringDecoder('utf8');

// ── 场景模拟: 中文字符被 TCP 分片切断 ──────────────────────────────────────

// 目标字符串: '你好' = [ 0xE4, 0xBD, 0xA0, 0xE5, 0xA5, 0xBD ](6 字节)
// 模拟网络分片: 第一个数据包只收到前 4 字节, 第二个数据包收到剩余 2 字节
// '你' = [ 0xE4, 0xBD, 0xA0 ](完整)
// '好' = [ 0xE5, 0xA5, 0xBD ](完整)
// 切割点: packetA = [0xE4, 0xBD, 0xA0, 0xE5]('你' 完整 + '好' 的前 1 字节)
//          packetB = [0xA5, 0xBD]('好' 的后 2 字节)

// 模拟接收到的两个网络数据包
const packetA = Buffer.from([0xE4, 0xBD, 0xA0, 0xE5]);
// 0xE4, 0xBD, 0xA0 -> '你' 完整 3 字节 UTF-8 序列
// 0xE5 -> '好' 的第 1 字节(UTF-8 三字节序列的首字节, 表示后续还有 2 字节)

const packetB = Buffer.from([0xA5, 0xBD]);
// 0xA5, 0xBD -> '好' 的第 2、3 字节(UTF-8 连续字节, 以 10xxxxxx 开头)

// ── 错误做法: 直接 toString 导致乱码 ────────────────────────────────────────
console.log('--- 错误做法(直接 toString)---');
// packetA 末尾的 0xE5 是不完整的 UTF-8 序列首字节, 无法独立解码为有效字符
// Node.js 用 U+FFFD(替换字符 '?')填充无效字节位置
console.log(packetA.toString('utf8'));
// 输出: '你?' 或 '你\uFFFD'——'好' 的首字节 0xE5 被错误识别为无效序列

console.log(packetB.toString('utf8'));
// 输出: 乱码或 '?'——0xA5, 0xBD 脱离上下文后无法被合法解码

// ── 正确做法: 使用 StringDecoder 跨包解码 ────────────────────────────────────
console.log('\n--- 正确做法(StringDecoder)---');

// decoder.write(packetA): 
// 底层逻辑: 
//   1. 扫描 packetA, 发现前 3 字节 [0xE4, 0xBD, 0xA0] 构成完整的 '你'(输出)
//   2. 扫描到第 4 字节 0xE5, 检测为三字节序列的首字节(通过 0xE5 & 0xF0 = 0xE0 判断)
//   3. 将 0xE5 暂存至内部"incomplete buffer", 不输出任何内容(等待后续字节补全)
const result1 = decoder.write(packetA);
console.log(result1);
// 输出: '你'——'好' 的不完整部分被智能暂留, 未触发乱码

// decoder.write(packetB): 
// 底层逻辑: 
//   1. 取出暂存的 0xE5, 与 packetB 的 [0xA5, 0xBD] 拼接为完整三字节序列
//   2. [0xE5, 0xA5, 0xBD] 合法解码为 '好'(U+597D)
//   3. 清空内部暂存区, 返回完整字符
const result2 = decoder.write(packetB);
console.log(result2);
// 输出: '好'——跨包的字符被无缝重组

// 拼接最终结果
console.log(result1 + result2);
// 输出: '你好'——完整正确, 无任何乱码
```

---

## 7. 附录

### 附录一: Buffer 常用 API 快速查阅表

| 方法/属性 | 参数签名 | 返回值类型 | 底层行为说明 |
|-----------|----------|------------|--------------|
| `Buffer.isBuffer(obj)` | `obj: any` | `boolean` | 检查 `obj` 是否为 Buffer 实例。底层: 检查 `obj instanceof Buffer` 或内部类型标记 |
| `Buffer.compare(buf1, buf2)` | `buf1: Buffer, buf2: Buffer` | `integer` (-1/0/1) | 字典序字节比较。底层: 调用 `memcmp(buf1.ptr, buf2.ptr, min(len1, len2))`。`buf1 < buf2` 返回 `-1`, 相等返回 `0`, `buf1 > buf2` 返回 `1` |
| `buf.equals(otherBuffer)` | `otherBuffer: Buffer \| Uint8Array` | `boolean` | 逐字节比较两个 Buffer 是否完全一致。等价于 `Buffer.compare(buf, other) === 0`。长度不等直接返回 `false` |
| `buf.fill(value[, offset[, end]][, encoding])` | `value: string \| Buffer \| Uint8Array \| integer`, `offset: integer = 0`, `end: integer = buf.length`, `encoding: string = 'utf8'` | `Buffer` (this) | 用 `value` 循环填充 `[offset, end)` 范围的字节。底层: 单字节 value 触发 `memset`, 多字节 value 触发循环 `memcpy`。返回 `buf` 自身支持链式调用 |
| `buf.indexOf(value[, byteOffset[, encoding]])` | `value: string \| Buffer \| Uint8Array \| integer`, `byteOffset: integer = 0` | `integer` (-1 或索引) | 在 Buffer 中正向搜索 `value` 第一次出现的字节索引。底层: 基于 Boyer-Moore-Horspool 算法实现高效字节模式匹配 |
| `buf.includes(value[, byteOffset[, encoding]])` | 同 `indexOf` | `boolean` | 等价于 `buf.indexOf(value) !== -1` |
| `buf.length` | - | `integer` | 只读属性。返回此 Buffer 的字节数(即底层内存块大小)。注意: 不是字符数 |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 附录一: 高频 API 综合演示
// ─────────────────────────────────────────────────────────────────────────────

const bufA = Buffer.from([1, 2, 3]);
const bufB = Buffer.from([1, 2, 3]);
const bufC = Buffer.from([1, 2, 4]);

// isBuffer: 类型检查
console.log(Buffer.isBuffer(bufA));    // 输出: true
console.log(Buffer.isBuffer('hello')); // 输出: false

// compare: 字典序比较
// bufA 与 bufB 完全相同 -> 0, bufA 与 bufC 在第 2 字节处 3 < 4 -> -1
console.log(Buffer.compare(bufA, bufB)); // 输出: 0
console.log(Buffer.compare(bufA, bufC)); // 输出: -1

// equals: 等值检测(底层同 compare, 但短路优化更明显)
console.log(bufA.equals(bufB)); // 输出: true
console.log(bufA.equals(bufC)); // 输出: false

// fill: 范围填充并链式调用
// 将索引 1-2(不含 3)的字节填充为 0xFF
const fillTarget = Buffer.alloc(5).fill(0xFF, 1, 3);
console.log(fillTarget);
// 输出: <Buffer 00 ff ff 00 00>
```

### 附录二: Buffer 与前端 Uint8Array 的血缘关系

`Buffer` 是 `Uint8Array` 的子类。Node.js 在 `Uint8Array` 的原型链上额外挂载了大量服务端友好的方法(如 `toString`, `write`, `copy` 等)。两者共用同一套底层 `ArrayBuffer` 内存模型。

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 附录二: Buffer <-> Uint8Array <-> ArrayBuffer 互转
// ─────────────────────────────────────────────────────────────────────────────

// 1. 验证继承关系: Buffer 是 Uint8Array 的子类
const buf = Buffer.from([1, 2, 3]);
console.log(buf instanceof Uint8Array); // 输出: true
console.log(buf instanceof Buffer);     // 输出: true

// 2. Buffer -> Uint8Array(零拷贝视图, 共享内存)
// 底层: 新 Uint8Array 对象的 ptr 和 length 与 buf 完全相同
const uint8 = new Uint8Array(buf.buffer, buf.byteOffset, buf.byteLength);
uint8[0] = 99;
console.log(buf[0]); // 输出: 99——共享内存, buf 同步变化

// 3. Uint8Array -> Buffer(共享内存视图)
// Buffer.from(uint8Array) 特殊情况: 实际创建的是共享视图(非深拷贝！)
const originalUint8 = new Uint8Array([10, 20, 30]);
const bufFromUint8 = Buffer.from(originalUint8.buffer);
// 注意: 此处传入的是 .buffer(ArrayBuffer), 创建共享视图
bufFromUint8[0] = 99;
console.log(originalUint8[0]); // 输出: 99——共享内存!

// 4. 深拷贝的正确方式: 先转为普通数组再创建 Buffer
const safeBufFromUint8 = Buffer.from(Array.from(originalUint8));
// 或等价: Buffer.from([...originalUint8])
// 底层: Array.from 将 Uint8Array 展开为普通数组, Buffer.from(array) 触发逐元素复制
safeBufFromUint8[0] = 0;
console.log(originalUint8[0]); // 输出: 99——原始数据未受影响

// 5. Buffer -> ArrayBuffer(获取底层持有者)
const rawAB = buf.buffer;
console.log(rawAB instanceof ArrayBuffer); // 输出: true
// 注意: buf.buffer 返回的是整个底层 ArrayBuffer(可能比 buf 本身更大)
// 若 buf 是通过 subarray 创建的切片, 需结合 buf.byteOffset 和 buf.byteLength 使用
```

### 附录三: 新手常见报错防御手册

#### 错误类型 1: RangeError [ERR_OUT_OF_RANGE]

| 触发场景 | 示例代码 | 错误信息 |
|----------|----------|----------|
| `Buffer.alloc` 传入负数 | `Buffer.alloc(-1)` | `The value of "size" is out of range.` |
| `Buffer.alloc` 传入超大值 | `Buffer.alloc(Infinity)` | `The value of "size" is out of range.` |
| `buf.write` 的 `offset` 超界 | `buf.write('a', 100)` (buf 仅 5 字节) | `The value of "offset" is out of range.` |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 附录三: 防御性写法——RangeError 预防
// ─────────────────────────────────────────────────────────────────────────────

// 安全的 Buffer 分配函数: 校验 size 的合法性后再分配
function safeAlloc(size) {
  // Number.isInteger: 确保 size 是整数(排除浮点数、NaN、Infinity)
  // 底层: 检查 typeof size === 'number' && Math.floor(size) === size
  if (!Number.isInteger(size) || size < 0) {
    // 提前抛出语义明确的错误, 优于让底层抛出晦涩的 ERR_OUT_OF_RANGE
    throw new RangeError(`size 必须为非负整数, 收到: ${size}`);
  }

  // 防止意外申请超大内存导致进程 OOM(推荐上限视业务而定, 此处示例为 64MB)
  const MAX_SAFE_SIZE = 64 * 1024 * 1024;
  if (size > MAX_SAFE_SIZE) {
    throw new RangeError(`size ${size} 超出最大允许值 ${MAX_SAFE_SIZE}`);
  }

  // 通过所有校验后安全分配
  return Buffer.alloc(size);
}

console.log(safeAlloc(10).length);  // 输出: 10
// safeAlloc(-1)   -> 抛出 RangeError: size 必须为非负整数, 收到: -1
// safeAlloc(1.5)  -> 抛出 RangeError: size 必须为非负整数, 收到: 1.5
```

#### 错误类型 2: TypeError [ERR_INVALID_ARG_TYPE]

| 触发场景 | 示例代码 | 错误信息 |
|----------|----------|----------|
| `Buffer.alloc` 传入字符串 | `Buffer.alloc('10')` | `The "size" argument must be of type number.` |
| `Buffer.from` 传入数字 | `Buffer.from(123)` | `The first argument must be... string, Buffer...` |
| `buf.copy` 目标非 Buffer | `buf.copy({})` | `The "target" argument must be an instance of Buffer or Uint8Array.` |

```javascript
// ─────────────────────────────────────────────────────────────────────────────
// 附录三: 防御性写法——TypeError 预防
// ─────────────────────────────────────────────────────────────────────────────

// 安全的从外部数据创建 Buffer 函数(防御用户输入或网络来源的非法参数)
function safeBufferFrom(input) {
  // 仅允许 string、Buffer、Uint8Array 类型的输入
  if (typeof input === 'string') {
    return Buffer.from(input, 'utf8');
  }

  if (Buffer.isBuffer(input)) {
    // 传入已有 Buffer 时做深拷贝, 避免无意的共享内存副作用
    return Buffer.from(input);
  }

  if (input instanceof Uint8Array) {
    // 通过 Array.from 展开为纯整数数组, 再走 Buffer.from(array) 路径深拷贝
    return Buffer.from(Array.from(input));
  }

  // 其他类型(number, null, object 等)一律拒绝, 提前给出明确提示
  throw new TypeError(
    `safeBufferFrom 仅接受 string / Buffer / Uint8Array, 收到: ${typeof input}`
  );
}

console.log(safeBufferFrom('hello').toString()); // 输出: 'hello'
// safeBufferFrom(123)  -> 抛出 TypeError: safeBufferFrom 仅接受 string / Buffer / Uint8Array, 收到: number
// safeBufferFrom(null) -> 抛出 TypeError: safeBufferFrom 仅接受 string / Buffer / Uint8Array, 收到: object
```

Note: *Node.js v22+ 中 `Buffer.constants.MAX_LENGTH` 在 64 位系统上约为 `4,294,967,296` 字节 (4GB)。在 32 位系统上约为 `1,073,741,823` 字节 (1GB - 1)。生产代码中推荐通过 `require('buffer').constants.MAX_LENGTH` 动态读取该值而非硬编码。*

---

*文档版本: Node.js v22 LTS 适用。所有 API 均为非废弃 (Non-Deprecated) 现代接口。*
