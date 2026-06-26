# 第二章: JavaScript 数据类型 — 程序如何存储数据

> **本章目标**: 理解 JavaScript 的内存模型, 掌握所有数据类型的本质, 学会精确地鉴定与转换类型, 并建立符合 2025 年工程标准的代码风格意识。
>
> **运行环境**: 本章所有代码默认运行于 `"use strict"` 严格模式下。

---

## 目录

1. [变量与常量: 容器的声明](1-变量与常量: 容器的声明)
2. [数据类型:JavaScript的原子构建块](#2-数据类型: JavaScript 的原子构建块)
3. [类型鉴定: 从初级到专家](#3-类型鉴定: 从初级到专家)
4. [数据类型转换: 手动与自动的博弈](#4-数据类型转换: 手动与自动的博弈)
5. [数据存储: 栈 (Stack) 与 堆 (Heap)](5-数据存储: 栈 (Stack) 与 堆 (Heap))
6. [代码风格规范 (Style Guide 2025)](#6-代码风格规范 (Style Guide 2025))
7. [本章小结](7-本章小结)

---

## 1. 变量与常量: 容器的声明

### 1.1 核心概念: 声明、初始化与赋值的三重区分

在深入 `let` 与 `const` 之前, 必须精确区分三个经常被混淆的术语:

| 术语 | 英文 | 含义 | 示例 |
|------|------|------|------|
| **声明** | Declaration | 在内存中登记一个变量名, 尚未绑定值 | `let age;` |
| **初始化** | Initialization | 首次为已声明的变量绑定一个值 | `age = 18;` (首次) |
| **赋值** | Assignment | 之后对变量重新绑定新值 | `age = 19;` (再次) |

```javascript
// --- 声明、初始化、赋值 的完整演示 ---

let score;          // [声明] 在栈内存中登记标识符 score, 值为 undefined
score = 100;        // [初始化] 首次绑定值 100 到标识符 score
score = 200;        // [赋值] 将 score 重新绑定到新值 200

console.log(score); // 输出: 200
```

---

### 1.2 彻底摒弃 `var` — 使用 `let` 与 `const`

`var` 是 JavaScript 早期设计的遗产, 存在致命缺陷: **函数作用域** (而非块级作用域) 以及**变量提升 (Hoisting)** 会导致难以追踪的 Bug。ES6 (2015) 引入的 `let` 和 `const` 从根源上解决了这些问题。

#### `let` — 可重新赋值的变量

```javascript
// --- let: 块级作用域变量 ---

let userAge = 25;       // [声明 + 初始化] userAge 绑定到值 25
userAge = 26;           // [赋值] 合法, let 允许重新赋值
console.log(userAge);   // 输出: 26

// 块级作用域演示
{
    let blockVar = "我只在花括号内存在"; // 在此块的栈帧中声明
    console.log(blockVar);              // 输出: 我只在花括号内存在
} // 块结束, blockVar 的生命周期终止, 内存释放

// console.log(blockVar); // 若取消注释, 将抛出 ReferenceError: blockVar is not defined
```

#### `const` — 不可重新绑定的常量

```javascript
// --- const: 不可重新绑定的标识符 ---

const PI = 3.14159;     // [声明 + 初始化] PI 永久绑定到值 3.14159
// PI = 3.14;           // 若取消注释, 将抛出 TypeError: Assignment to constant variable.

// 关键理解: const 禁止的是"重新绑定" (Rebinding), 而非"内部修改" (Mutation)
const userProfile = { name: "Alice", age: 25 }; // userProfile 绑定到堆中某个对象的引用地址

userProfile.age = 26;           // 合法! 修改的是堆中对象的属性, 栈中的引用地址未变
console.log(userProfile.age);   // 输出: 26

// userProfile = { name: "Bob" }; // 若取消注释, 将抛出 TypeError, 因为试图重新绑定引用地址
```

`Note`: *`const` 确保的是标识符与值 (或引用地址) 的绑定关系不变, 而非值本身不可变。对于对象和数组, `const` 无法阻止其内部属性的修改。若需真正的深度不可变, 需使用 `Object.freeze()`。*

---

### 1.3 暂时性死区 (Temporal Dead Zone, TDZ)

**为什么先声明后使用是底线?**

`let` 和 `const` 声明的变量确实也存在"提升"行为 (引擎会在解析阶段扫描并登记变量名), 但与 `var` 不同的是, 它们在正式声明语句执行之前, 处于一种**未初始化 (Uninitialized)** 的状态。这段从作用域顶部到声明语句之间的区域, 就称为**暂时性死区 (TDZ)**。

在 TDZ 内访问变量, 引擎不会返回 `undefined`, 而是直接抛出 `ReferenceError`。

```javascript
// --- 暂时性死区 (TDZ) 演示 ---

// [TDZ 开始]: 此处到 let message 声明之间, message 处于 TDZ 内
// console.log(message); // 若取消注释, 将抛出 ReferenceError: Cannot access 'message' before initialization
// 注意: 错误类型是 ReferenceError, 而非 "is not defined", 这证明引擎已感知到 message, 但拒绝访问

let message = "Hello, TDZ!"; // [TDZ 结束]: 变量正式初始化, 此后可安全访问
// [TDZ 结束后]

console.log(message); // 输出: Hello, TDZ!
```

**TDZ 内存示意图:**

```
作用域顶部
    |
    |  ← TDZ 区域 (message 已被引擎登记, 但状态为 Uninitialized)
    |     → 任何读写操作均触发 ReferenceError
    |
let message = "Hello, TDZ!";  ← 初始化点, TDZ 结束
    |
    |  ← 安全区域 (message 状态为 Initialized, 值为 "Hello, TDZ!")
    |
作用域底部
```

---

### 1.4 命名规范: 语义化是代码的第一文档

```javascript
// --- 命名规范演示 ---

// ✅ 推荐: 小驼峰 camelCase, 语义清晰
let userLoginCount = 0;         // 一眼明白: 用户登录次数
const maxRetryAttempts = 3;     // 一眼明白: 最大重试次数
let isUserLoggedIn = false;     // Boolean 变量以 is/has/can 开头, 语义更清晰

// ✅ 推荐: 模块级或全局常量使用 SCREAMING_SNAKE_CASE
const API_BASE_URL = "https://api.example.com";
const MAX_UPLOAD_SIZE_MB = 10;

// ❌ 反面示例: 无语义的命名
let d = 0;          // d 是什么? 日期? 深度? 数据?
let temp = "Alice"; // temp 只是临时的? 那是用完即弃还是核心数据?
const n = 3;        // 极度歧义
```

---

## 2. 数据类型: JavaScript 的原子构建块

JavaScript 将所有值分为两大类: **基本类型 (Primitives)** 和 **引用类型 (Reference Types)**。这一区分不仅是语法层面的, 更是**内存存储模型**层面的根本差异。

### 2.1 基本数据类型 (Primitives)

基本类型共 **7 种**, 它们的值直接存储在**栈 (Stack)** 内存中, 大小固定, 访问高效。

#### ① String — 文本序列

```javascript
// --- String 类型演示 ---

// 三种字面量形式 (推荐模板字符串处理动态内容)
const singleQuote = 'Hello';             // 单引号字符串, 栈中存储: 'Hello'
const doubleQuote = "World";             // 双引号字符串, 栈中存储: 'World'
const templateLiteral = `${singleQuote}, ${doubleQuote}!`; // 模板字符串 (ES6+)

console.log(templateLiteral);            // 输出: Hello, World!
console.log(typeof templateLiteral);     // 输出: "string"
console.log(templateLiteral.length);     // 输出: 13 (字符串是不可变的类数组对象)

// 字符串不可变性演示
let str = "abc";
// str[0] = "z";    // 严格模式下此操作静默失败 (非严格模式), 但严格模式也不报错, 只是无效
console.log(str);   // 输出: abc (字符串内容未改变)
// 正确做法: 赋值一个新的字符串
str = "z" + str.slice(1);
console.log(str);   // 输出: zbc
```

`Note`: *JavaScript 的字符串基于 UTF-16 编码。对于 emoji 或部分汉字等增补字符, `length` 属性返回的是 UTF-16 代码单元数量而非"字符"数量, 可能出现 `"😀".length === 2` 的情况。使用 `Array.from("😀").length` 可获得正确的字符数。*

#### ② Number — 双精度浮点数

```javascript
// --- Number 类型演示 ---
// JS 的 Number 遵循 IEEE 754 双精度浮点标准 (64-bit)
// 这意味着它能安全表示的整数范围为: -(2^53 - 1) 到 (2^53 - 1)

const intVal = 42;                          // 整数字面量
const floatVal = 3.14;                      // 浮点数字面量
const negativeVal = -273.15;               // 负数
const scientificVal = 1.5e6;               // 科学计数法, 即 1,500,000
const hexVal = 0xFF;                        // 十六进制, 即十进制的 255
const binaryVal = 0b1010;                  // 二进制, 即十进制的 10
const octalVal = 0o17;                     // 八进制, 即十进制的 15
const separatorVal = 1_000_000;            // ES2021 数字分隔符, 提升可读性

// 特殊 Number 值
console.log(Number.MAX_SAFE_INTEGER);       // 输出: 9007199254740991 (2^53 - 1)
console.log(Number.MIN_SAFE_INTEGER);       // 输出: -9007199254740991
console.log(Infinity);                      // 正无穷大
console.log(-Infinity);                     // 负无穷大
console.log(NaN);                           // Not a Number (非数字), 但 typeof NaN === "number"!
console.log(NaN === NaN);                   // 输出: false! NaN 是 JS 中唯一不等于自身的值
console.log(Number.isNaN(NaN));             // 输出: true (推荐使用 Number.isNaN 而非全局 isNaN)

// 浮点数精度陷阱 (IEEE 754 的固有问题)
console.log(0.1 + 0.2);                    // 输出: 0.30000000000000004 (不是 0.3!)
console.log(0.1 + 0.2 === 0.3);            // 输出: false
// 正确的浮点数比较方式
console.log(Math.abs(0.1 + 0.2 - 0.3) < Number.EPSILON); // 输出: true (使用机器精度 epsilon)
```

#### ③ Boolean — 逻辑真假

```javascript
// --- Boolean 类型演示 ---
// Boolean 只有两个值: true 和 false, 是所有逻辑判断的基础

const isAuthenticated = true;   // 栈中存储: true (二进制 1)
const hasPermission = false;    // 栈中存储: false (二进制 0)

// Falsy 值 (在布尔上下文中被视为 false 的值, 共 6 个)
// false, 0, -0, 0n, "", null, undefined, NaN
if (!0)          console.log("0 是 falsy");         // 执行
if (!NaN)        console.log("NaN 是 falsy");       // 执行
if (!"")         console.log("空字符串是 falsy");    // 执行
if (!null)       console.log("null 是 falsy");       // 执行
if (!undefined)  console.log("undefined 是 falsy"); // 执行

// 所有其他值均为 Truthy (包括 "0", [], {} 等)
if ("0")  console.log('"0" 是 truthy, 注意! 非空字符串均为 truthy'); // 执行
if ([])   console.log("空数组 [] 是 truthy");                          // 执行
if ({})   console.log("空对象 {} 是 truthy");                          // 执行
```

#### ④ null — 有意为之的空值

```javascript
// --- null 类型演示 ---
// null 是一个关键字, 表示"刻意赋予的空值", 语义上代表"此处不存在任何对象"
// 用于主动清空一个之前持有对象引用的变量

let currentUser = { name: "Alice" }; // currentUser 指向堆中一个对象
currentUser = null;                  // 主动断开引用, 告知 GC 该对象可被回收

console.log(currentUser);            // 输出: null
console.log(typeof null);            // 输出: "object" ← 历史遗留 Bug! null 本质是基本类型
// 正确判断 null 的方式:
console.log(currentUser === null);   // 输出: true (严格等于, 这是唯一可靠的方式)
```

`Note`: *`typeof null === "object"` 是 JavaScript 初版实现中的 Bug。在最初的实现里, 值的类型标签用低位比特表示, 而对象的标签是 `000`, `null` 指针 (全零位) 被错误地判定为对象。此 Bug 已被永久保留以维持向后兼容性。*

#### ⑤ undefined — 未赋值的状态

```javascript
// --- undefined 类型演示 ---
// undefined 表示"变量已声明, 但尚未被赋予任何值"
// 这是 JS 引擎自动赋予的默认状态, 与 null 的"主动为空"形成语义对比

let uninitializedVar;             // [声明] 引擎自动将值设为 undefined
console.log(uninitializedVar);    // 输出: undefined
console.log(typeof uninitializedVar); // 输出: "undefined"

// 函数无返回值时, 默认返回 undefined
function doNothing() {
    // 无 return 语句
}
const result = doNothing();
console.log(result);              // 输出: undefined

// null vs undefined 的语义对比
// undefined: 引擎说 "这个变量还没有值" (被动状态)
// null:      开发者说 "这个位置现在是空的" (主动声明)
console.log(null == undefined);   // 输出: true  (宽松相等, 二者被视为相等)
console.log(null === undefined);  // 输出: false (严格相等, 类型不同)
```

#### ⑥ Symbol — 唯一标识符 (ES6+)

```javascript
// --- Symbol 类型演示 ---
// Symbol 创建的每一个值都是全局唯一的, 主要用途: 作为对象的唯一属性键, 防止命名冲突

const id1 = Symbol("user_id");   // 创建 Symbol, 参数是描述 (description), 仅用于调试
const id2 = Symbol("user_id");   // 即使描述相同, 也是完全不同的 Symbol

console.log(id1 === id2);                  // 输出: false (每个 Symbol 都是唯一的)
console.log(typeof id1);                   // 输出: "symbol"
console.log(id1.description);             // 输出: "user_id" (ES2019+)

// 作为对象属性键, 防止第三方代码意外覆盖
const INTERNAL_STATE = Symbol("internalState");
const myObj = {
    [INTERNAL_STATE]: "secret_data",   // 以 Symbol 作为属性键
    name: "public_data",
};
console.log(myObj[INTERNAL_STATE]);        // 输出: "secret_data"
console.log(Object.keys(myObj));           // 输出: ["name"] (Symbol 键不会出现在常规枚举中)

// 全局 Symbol 注册表: Symbol.for() 可创建/复用全局共享的 Symbol
const globalSym1 = Symbol.for("app.theme");
const globalSym2 = Symbol.for("app.theme");
console.log(globalSym1 === globalSym2);    // 输出: true (来自同一注册表)
```

#### ⑦ BigInt — 任意精度整数 (ES2020+)

```javascript
// --- BigInt 类型演示 ---
// BigInt 可以表示任意精度的整数, 突破了 Number 类型 2^53-1 的安全整数上限
// 适用场景: 加密算法、数据库 ID (64位整数)、高精度金融计算

// 两种创建方式
const bigIntLiteral = 9007199254740993n;        // 字面量: 数字后加 n
const bigIntConstructor = BigInt("9007199254740993"); // 构造函数

console.log(typeof bigIntLiteral);              // 输出: "bigint"
console.log(9007199254740992n + 1n);           // 输出: 9007199254740993n (精确!)
console.log(9007199254740992 + 1);             // 输出: 9007199254740992 (Number 精度丢失!)

// BigInt 与 Number 不能直接混合运算
// console.log(1n + 1); // 若取消注释, 抛出 TypeError: Cannot mix BigInt and other types

// 需要显式转换
console.log(Number(1n) + 1);                   // 输出: 2 (转为 Number 再运算, 注意可能丢失精度)
console.log(1n + BigInt(1));                   // 输出: 2n (转为 BigInt 再运算)
```

---

### 2.2 引用数据类型 (Reference Types)

引用类型的核心是 **Object (对象)**。与基本类型不同, 对象的实际数据存储在**堆 (Heap)** 内存中, 而变量本身只在栈中存储一个指向堆地址的**引用 (Reference)**。

**数组、函数、正则表达式, 本质上都是对象。**

```javascript
// --- Object (普通对象) 演示 ---
const person = {
    name: "Alice",          // 属性 (Property): 键值对
    age: 30,
    greet() {               // 方法 (Method): 值为函数的属性
        return `Hi, I'm ${this.name}`;
    },
};

console.log(person.name);           // 输出: Alice (点表示法访问属性)
console.log(person["age"]);         // 输出: 30 (括号表示法, 可动态访问)
console.log(person.greet());        // 输出: Hi, I'm Alice
console.log(typeof person);         // 输出: "object"
```

```javascript
// --- Array (数组) 演示: 数组是特殊的对象 ---
const colors = ["red", "green", "blue"]; // 字面量创建数组

console.log(colors[0]);              // 输出: red (索引访问)
console.log(colors.length);         // 输出: 3
console.log(typeof colors);         // 输出: "object" (注意: 不是 "array"!)
console.log(Array.isArray(colors)); // 输出: true (正确判断数组的方式)
```

```javascript
// --- Function (函数) 演示: 函数是一等公民对象 ---
function add(a, b) {
    return a + b; // 返回两数之和
}

console.log(typeof add);            // 输出: "function" (typeof 对函数有特殊处理)
console.log(add instanceof Function); // 输出: true (函数是 Function 的实例)
console.log(add.name);              // 输出: "add" (函数对象拥有 name 属性)
console.log(add.length);            // 输出: 2 (函数对象拥有 length 属性, 表示形参个数)
// 函数可以像普通值一样被赋值给变量, 传入其他函数
const multiply = (a, b) => a * b;  // 箭头函数表达式
console.log(multiply(3, 4));        // 输出: 12
```

```javascript
// --- RegExp (正则表达式) 演示: 正则也是对象 ---
const emailPattern = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/;

console.log(typeof emailPattern);              // 输出: "object"
console.log(emailPattern instanceof RegExp);  // 输出: true
console.log(emailPattern.test("user@example.com")); // 输出: true
console.log(emailPattern.test("invalid-email"));    // 输出: false
```

---

### 2.3 ES2025 视角: 不可变数据与 Record/Tuple 提案

在现代 JavaScript 工程实践中, **不可变数据 (Immutable Data)** 是一个极其重要的模式, 它能有效避免因意外修改共享对象而引发的难以追踪的 Bug。

**当前可用的不可变化方案:**

```javascript
// --- Object.freeze() — 浅层冻结对象 ---
const config = Object.freeze({
    apiUrl: "https://api.example.com",
    timeout: 5000,
    nested: { retries: 3 },           // 嵌套对象并未被冻结
});

// config.apiUrl = "https://other.com"; // 严格模式下抛出 TypeError: Cannot assign to read only property
// config.newProp = "value";            // 严格模式下抛出 TypeError: Cannot add property newProp

config.nested.retries = 99; // 合法! freeze 只是浅层的, 嵌套对象未被保护
console.log(config.nested.retries);   // 输出: 99

console.log(Object.isFrozen(config)); // 输出: true
```

`Note`: *截至 ES2025, **Record 和 Tuple** 提案 (TC39 Stage 2) 旨在引入原生的深度不可变原始数据结构 (语法: `#{ key: value }` 和 `#[1, 2, 3]`), 但尚未正式纳入标准。在此之前, 推荐使用 `Object.freeze()` 处理浅层不可变需求, 或引入 `Immer.js` 等库处理深度不可变的复杂场景。*

---

## 3. 类型鉴定: 从初级到专家

### 3.1 初级方法: `typeof` 操作符

```javascript
// --- typeof 操作符演示 ---
// typeof 返回一个描述类型的字符串, 适合快速检查基本类型

console.log(typeof "hello");        // 输出: "string"
console.log(typeof 42);             // 输出: "number"
console.log(typeof 42n);            // 输出: "bigint"
console.log(typeof true);           // 输出: "boolean"
console.log(typeof undefined);      // 输出: "undefined"
console.log(typeof Symbol("s"));    // 输出: "symbol"

// typeof 的两大局限性:
console.log(typeof null);           // 输出: "object" ← Bug! null 是基本类型, 不是对象
console.log(typeof []);             // 输出: "object" ← 无法区分数组和普通对象
console.log(typeof {});             // 输出: "object" ← 同上
console.log(typeof function(){}); // 输出: "function" ← 函数是特例, 有专属返回值
```

### 3.2 进阶方法: `instanceof` 原型链判断

```javascript
// --- instanceof 操作符演示 ---
// instanceof 检查某个对象的原型链上是否存在指定构造函数的 prototype
// 仅适用于引用类型, 不适用于基本类型字面量

const arr = [1, 2, 3];
const obj = { a: 1 };
const date = new Date();

console.log(arr instanceof Array);      // 输出: true
console.log(arr instanceof Object);     // 输出: true (数组也是对象, 原型链向上追溯)
console.log(obj instanceof Object);     // 输出: true
console.log(date instanceof Date);      // 输出: true

// instanceof 对基本类型无效
console.log("hello" instanceof String); // 输出: false (字符串字面量不是 String 对象)
console.log(42 instanceof Number);      // 输出: false (数字字面量不是 Number 对象)

// instanceof 跨 iframe/窗口 时可能失效, 因为不同 realm 的 Array 构造函数不是同一个对象
```

### 3.3 标准方法: `Array.isArray()` 专项判断

```javascript
// --- Array.isArray() 演示 ---
// 这是判断数组的最可靠方式, 不受原型链污染和跨 realm 问题影响

console.log(Array.isArray([1, 2, 3]));    // 输出: true
console.log(Array.isArray([]));            // 输出: true (空数组)
console.log(Array.isArray(new Array(3))); // 输出: true
console.log(Array.isArray({}));            // 输出: false
console.log(Array.isArray("string"));      // 输出: false
console.log(Array.isArray(null));          // 输出: false
```

### 3.4 终极方案: `Object.prototype.toString.call()`

这是类型检测的"终极武器"。每个内置对象都有一个内部 `[[Class]]` 槽 (在 ES6 后由 `Symbol.toStringTag` 控制), `Object.prototype.toString` 能够读取并暴露这个内部标签, 从而精确识别几乎所有类型。

```javascript
// --- Object.prototype.toString.call() 演示 ---
// 通过 call() 将 this 指向目标值, 调用 Object 原型上的 toString 方法
// 返回格式固定为: "[object TypeTag]"

const getType = (value) => Object.prototype.toString.call(value);

console.log(getType("hello"));          // 输出: "[object String]"
console.log(getType(42));               // 输出: "[object Number]"
console.log(getType(42n));              // 输出: "[object BigInt]"
console.log(getType(true));             // 输出: "[object Boolean]"
console.log(getType(null));             // 输出: "[object Null]"   ← 完美区分 null!
console.log(getType(undefined));        // 输出: "[object Undefined]"
console.log(getType(Symbol("s")));      // 输出: "[object Symbol]"
console.log(getType([]));               // 输出: "[object Array]"  ← 完美区分数组!
console.log(getType({}));               // 输出: "[object Object]"
console.log(getType(function(){}));   // 输出: "[object Function]"
console.log(getType(new Date()));       // 输出: "[object Date]"
console.log(getType(/regex/));          // 输出: "[object RegExp]"
console.log(getType(new Map()));        // 输出: "[object Map]"
console.log(getType(new Set()));        // 输出: "[object Set]"

// 封装为通用工具函数
function getExactType(value) {
    // 截取 "[object TypeTag]" 中的 "TypeTag" 部分
    return Object.prototype.toString.call(value).slice(8, -1).toLowerCase();
}
console.log(getExactType(null));        // 输出: "null"
console.log(getExactType([]));          // 输出: "array"
console.log(getExactType(new Map()));   // 输出: "map"
```

---

### 3.5 四种方法横向对比表

| 被检测值 | `typeof` | `instanceof Object` | `Array.isArray()` | `toString.call()` |
|:---|:---:|:---:|:---:|:---:|
| `null` | `"object"` ❌ | `false` | `false` | `"[object Null]"` ✅ |
| `[]` | `"object"` ❌ | `true` | `true` ✅ | `"[object Array]"` ✅ |
| `{}` | `"object"` | `true` | `false` | `"[object Object]"` ✅ |
| `function(){}` | `"function"` ✅ | `true` | `false` | `"[object Function]"` ✅ |
| `42` | `"number"` ✅ | `false` | `false` | `"[object Number]"` ✅ |
| `"str"` | `"string"` ✅ | `false` | `false` | `"[object String]"` ✅ |
| `undefined` | `"undefined"` ✅ | 抛出错误 ❌ | `false` | `"[object Undefined]"` ✅ |
| `new Date()` | `"object"` ❌ | `true` | `false` | `"[object Date]"` ✅ |

> **结论**: 在需要精确类型判断时, 优先使用 `Object.prototype.toString.call()`。判断数组时, 使用更简洁的 `Array.isArray()`。

---

## 4. 数据类型转换: 手动与自动的博弈

### 4.1 隐式转换 (Type Coercion): JS 的自动裁判

JavaScript 是弱类型语言, 在某些操作中会自动进行类型转换。这一机制虽然方便, 却也是无数 Bug 的根源。

```javascript
// --- + 运算符: 字符串优先级 ---
// 规则: 只要有一个操作数是字符串, + 就执行字符串拼接, 而非数字加法

console.log(1 + "2");           // 输出: "12" (数字 1 被转为字符串 "1")
console.log("3" + 4 + 5);      // 输出: "345" (从左到右: "3"+4="34", "34"+5="345")
console.log(3 + 4 + "5");      // 输出: "75"  (从左到右: 3+4=7, 7+"5"="75")

// --- 算术运算符 -, *, / : 数字优先级 ---
// 规则: 非 + 的算术运算符会尝试将操作数转为数字

console.log("6" - 2);          // 输出: 4    (字符串 "6" 被转为数字 6)
console.log("6" * "2");        // 输出: 12   (两个字符串均被转为数字)
console.log("abc" - 1);        // 输出: NaN  ("abc" 无法转为数字)

// --- 比较运算符中的隐式转换 ---
console.log(0 == "0");          // 输出: true  (宽松相等: 字符串 "0" 被转为数字 0)
console.log(0 == false);        // 输出: true  (false 被转为数字 0)
console.log("" == false);       // 输出: true  (两者均转为数字 0)
console.log(null == undefined); // 输出: true  (规范特殊规定)
console.log(null == 0);         // 输出: false (null 仅与 undefined 宽松相等)

// --- 布尔上下文中的隐式转换 ---
// if, while, 逻辑运算符 &&, || 会触发 ToBoolean 转换
if (1)         console.log("1 是 truthy");   // 执行
if ("hello")   console.log("非空字符串是 truthy"); // 执行
if (0)         console.log("0 是 truthy");   // 不执行
```

`Note`: *永远使用 `===` (严格相等) 代替 `==` (宽松相等)。严格相等在比较前不进行任何类型转换, 行为可预测。宽松相等的隐式转换规则极其复杂 (有一张著名的"转换真值表"), 仅在明确知道自己在做什么时才使用。*

### 4.2 显式转换 (Type Casting): 专业工程师的主动出击

```javascript
// --- 显式转换为 Number ---

// Number() 构造函数 (不使用 new, 作为普通函数调用)
console.log(Number("42"));         // 输出: 42
console.log(Number("3.14"));       // 输出: 3.14
console.log(Number(""));           // 输出: 0 (空字符串转为 0, 注意!)
console.log(Number("  42  "));     // 输出: 42 (自动修剪空白)
console.log(Number("42abc"));      // 输出: NaN (含非数字字符)
console.log(Number(true));         // 输出: 1
console.log(Number(false));        // 输出: 0
console.log(Number(null));         // 输出: 0
console.log(Number(undefined));    // 输出: NaN

// parseInt() 和 parseFloat() — 宽容的字符串解析
console.log(parseInt("42px", 10));     // 输出: 42 (停在第一个非数字字符处, 第二个参数是进制)
console.log(parseFloat("3.14em"));     // 输出: 3.14
console.log(parseInt("0xFF", 16));     // 输出: 255 (十六进制解析)
```

```javascript
// --- 显式转换为 String ---

// String() 构造函数
console.log(String(42));            // 输出: "42"
console.log(String(3.14));          // 输出: "3.14"
console.log(String(true));          // 输出: "true"
console.log(String(null));          // 输出: "null"
console.log(String(undefined));     // 输出: "undefined"

// .toString() 方法 (不能用于 null 和 undefined)
console.log((255).toString(16));    // 输出: "ff" (转为十六进制字符串)
console.log((10).toString(2));      // 输出: "1010" (转为二进制字符串)

// 模板字符串 (推荐用于组合场景)
const count = 42;
const message = `当前数量: ${count}`; // count 自动被转为字符串
console.log(message);                 // 输出: 当前数量: 42
```

```javascript
// --- 显式转换为 Boolean ---

// Boolean() 构造函数
console.log(Boolean(0));            // 输出: false
console.log(Boolean(""));           // 输出: false
console.log(Boolean(null));         // 输出: false
console.log(Boolean(undefined));    // 输出: false
console.log(Boolean(NaN));          // 输出: false
console.log(Boolean(1));            // 输出: true
console.log(Boolean("hello"));      // 输出: true
console.log(Boolean([]));           // 输出: true (空数组是 truthy!)
console.log(Boolean({}));           // 输出: true (空对象是 truthy!)

// 双重逻辑非 !! 是简洁的 Boolean 转换惯用法
console.log(!!"hello");             // 输出: true
console.log(!!0);                   // 输出: false
```

**为什么 2025 年我们提倡显式转换?**

```javascript
// --- 显式 vs 隐式 的可读性对比 ---

// ❌ 隐式: 意图不清晰, 依赖读者熟记转换规则
const userInput = "42";
const count1 = userInput * 1;       // 依赖 * 的隐式转换
const flag1 = !!userInput;          // 依赖双重非的隐式转换 (!!虽是惯用法但略晦涩)

// ✅ 显式: 意图一目了然, 任何背景的工程师都能立刻读懂
const count2 = Number(userInput);   // 清晰表达: 我要把这个值转为数字
const flag2 = Boolean(userInput);   // 清晰表达: 我要把这个值转为布尔值
```

---

## 5. 数据存储: 栈 (Stack) 与 堆 (Heap)

这是理解 JavaScript "传值"与"传址"行为的基础, 也是理解为什么修改一个对象会影响到另一个"副本"的根本原因。

### 5.1 内存模型图解

```
执行上下文 (Execution Context)
─────────────────────────────────────────────────────────────────
 栈内存 (Stack)                    堆内存 (Heap)
 [高速, 自动管理, 存储固定大小数据]  [灵活, GC 管理, 存储动态大小数据]
 ┌─────────────────────┐           ┌─────────────────────────────┐
 │  标识符  │  值       │           │  地址      │  对象内容        │
 ├──────────┼──────────┤           ├────────────┼─────────────────┤
 │  age     │  25      │           │  @0x7f3a   │  { name:"Alice" │
 │  pi      │  3.14159 │           │            │    age: 30 }     │
 │  isOn    │  true    │           ├────────────┼─────────────────┤
 │  user    │  @0x7f3a │──────────▶│  @0x8b2c   │  [1, 2, 3]      │
 │  nums    │  @0x8b2c │──────────▶│            │                 │
 └─────────────────────┘           └─────────────────────────────┘
    ↑ 基本类型: 值直接存于栈            ↑ 引用类型: 对象存于堆,
                                          栈中只存堆地址 (引用)
```

### 5.2 "传值" — 复制基本类型

```javascript
// --- 基本类型的"传值"复制演示 ---
// 复制一个基本类型, 是在栈中创建一个全新的独立副本

let originalAge = 25;    // 栈: originalAge → 25
let copiedAge = originalAge; // 栈: copiedAge → 25 (独立副本, 值相同但互不关联)

copiedAge = 30;          // 仅修改栈中 copiedAge 的值为 30

console.log(originalAge); // 输出: 25 (完全不受影响)
console.log(copiedAge);   // 输出: 30

// 内存状态:
// 修改后: 栈中 originalAge → 25, copiedAge → 30 (各自独立)
```

### 5.3 "传址" — 复制引用类型

```javascript
// --- 引用类型的"传址"复制演示 ---
// 复制一个引用类型, 是在栈中复制了堆地址, 两个变量最终指向堆中同一个对象!

const originalUser = { name: "Alice", score: 100 };
// 栈: originalUser → @0x7f3a | 堆 @0x7f3a: { name: "Alice", score: 100 }

const copiedUser = originalUser;
// 栈: copiedUser → @0x7f3a | (与 originalUser 指向堆中同一地址!)

copiedUser.score = 999; // 通过 copiedUser 的引用, 修改堆中 @0x7f3a 的对象属性

console.log(originalUser.score); // 输出: 999 (originalUser 也被"影响"了, 因为它们共享同一对象!)
console.log(copiedUser.score);   // 输出: 999

console.log(originalUser === copiedUser); // 输出: true (它们持有同一个堆地址)
```

```javascript
// --- 如何创建真正的对象副本 (避免传址陷阱) ---

const original = { name: "Alice", age: 30 };

// 方法一: 展开运算符 (浅拷贝, ES2018+)
const shallowCopy = { ...original };
shallowCopy.name = "Bob"; // 修改不影响 original
console.log(original.name);    // 输出: Alice (浅拷贝对顶层基本类型属性有效)

// 方法二: Object.assign() (浅拷贝)
const shallowCopy2 = Object.assign({}, original);

// 方法三: structuredClone() (深拷贝, ES2022+, 推荐!)
const nested = { name: "Alice", address: { city: "Beijing" } };
const deepCopy = structuredClone(nested); // 递归复制所有层级
deepCopy.address.city = "Shanghai";       // 修改深拷贝的嵌套对象

console.log(nested.address.city);         // 输出: Beijing (原对象完全不受影响!)
console.log(deepCopy.address.city);       // 输出: Shanghai
```

`Note`: *展开运算符 `{...obj}` 和 `Object.assign()` 都是**浅拷贝 (Shallow Copy)**: 对于顶层属性是基本类型的, 会创建独立副本; 但对于顶层属性是引用类型的 (如嵌套对象), 仍然复制的是引用地址。`structuredClone()` 是 2022 年引入的原生**深拷贝 (Deep Copy)** API, 但它不支持函数、DOM 节点等特殊对象。*

---

## 6. 代码风格规范 (Style Guide 2025)

良好的代码风格是团队协作和长期维护的基石。以下是截至 2025 年被业界广泛认可的最佳实践:

```javascript
// =========================================================
// 2025 JavaScript 代码风格完整示例
// =========================================================

// ✅ 1. 变量命名: 小驼峰 (camelCase), 语义化
const maxLoginAttempts = 5;           // 常量配置值: 使用语义化 camelCase
let currentLoginCount = 0;            // 可变状态: let + camelCase
let isSessionExpired = false;         // Boolean 以 is/has/can 开头

// ✅ 2. 模块级常量: SCREAMING_SNAKE_CASE
const API_ENDPOINT = "https://api.example.com/v2";
const DEFAULT_TIMEOUT_MS = 3000;

// ✅ 3. 优先 const, 仅在值需要重新绑定时使用 let
const userList = [];        // 虽是空数组, 但引用不变, 用 const
userList.push("Alice");     // 修改内容合法

// ✅ 4. 行末分号 (本教程规范)
const greeting = "Hello";  // 每行语句末尾加分号, 消除 ASI 歧义

// ✅ 5. 字符串: 优先模板字符串处理动态内容, 否则用单引号
const userName = "Alice";
const welcomeMsg = `欢迎, ${userName}! 你有 ${maxLoginAttempts} 次登录机会。`;
const staticLabel = 'Submit'; // 静态字符串用单引号 (减少 shift 键操作)

// ✅ 6. 显式类型转换, 不依赖隐式规则
const rawInput = "42";
const parsedValue = Number(rawInput);   // 明确的意图
const displayText = String(parsedValue); // 明确的意图

// ✅ 7. 严格相等 ===, 而非宽松相等 ==
if (currentLoginCount === 0) {
    console.log("首次登录");
}

// ❌ 避免的反面示例 (附说明)
// var x = 1;           // var 存在提升和函数作用域问题
// if (count == "0")    // 宽松相等, 行为不可预测
// let a = b = 0;       // 严格模式下 b 未声明会抛出 ReferenceError

console.log(welcomeMsg); // 输出: 欢迎, Alice! 你有 5 次登录机会。
```

---

## 7. 本章小结

| 核心概念 | 要点回顾 |
|:---|:---|
| **`let` vs `const`** | `const` 优先; `let` 用于需要重新绑定的变量; 永远不用 `var` |
| **暂时性死区 (TDZ)** | `let`/`const` 在声明前不可访问, 访问会抛出 `ReferenceError` |
| **7 种基本类型** | `String`, `Number`, `Boolean`, `null`, `undefined`, `Symbol`, `BigInt` |
| **引用类型** | 本质是 `Object`; 数组、函数、正则均为对象 |
| **类型检测终极方案** | `Object.prototype.toString.call()` 覆盖所有类型 |
| **隐式转换陷阱** | `+` 字符串优先; 使用 `===` 避免宽松比较 |
| **显式转换** | `Number()`, `String()`, `Boolean()` 让意图清晰可读 |
| **栈 vs 堆** | 基本类型存栈 (传值); 引用类型存堆 (传址, 复制的是引用) |
| **深拷贝** | 使用 `structuredClone()` 实现原生深拷贝 |
