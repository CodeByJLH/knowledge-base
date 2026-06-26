# 第五章: 函数与作用域 — 代码封装的核心艺术

> **《JavaScript 2025: 从零开始的现代指南》**
> ECMAScript 2025 (ES16) 标准 | 严格模式 (`"use strict"`) 全程生效

---

## 章节导读

函数是 JavaScript 的"一等公民 (First-Class Citizen)"。它不仅仅是一段可复用的代码块, 更是封装逻辑、管理状态、构建模块的核心机制。理解函数, 本质上是理解 JavaScript 引擎如何**分配内存、管理执行上下文、以及追踪变量的生命周期**。

本章将从底层执行机制出发, 逐步构建你对函数的完整认知体系。

---

## 目录

1. [函数分类与声明: 代码的封装艺术](#1-函数分类与声明)
2. [参数处理: 灵活的数据传递](#2-参数处理)
3. [函数的执行机制: 内存与调用栈](#3-函数的执行机制)
4. [作用域与闭包: JavaScript 的核心灵魂](#4-作用域与闭包)
5. [this 指向: JavaScript 的"变色龙"](#5-this-指向)
6. [现代函数特性 (ES2024/2025)](#6-现代函数特性)
7. [代码风格与工程实践](#7-代码风格与工程实践)
8. [函数特性查询表](#8-函数特性查询表)
9. [常用内置函数快照](#9-常用内置函数快照)

---

## 1. 函数分类与声明

### 1.1 具名函数 (Named Functions)

具名函数拥有明确的标识符 (Identifier)。当程序抛出错误时, JavaScript 引擎的**调用栈追踪 (Stack Trace)** 会直接显示该函数名称, 极大地提升了调试效率。

```javascript
// --- 具名函数声明 ---
// 函数名 `calculateTax` 被绑定在当前作用域中
// 同时, 该名称也出现在函数内部的 `name` 属性上, 供堆栈追踪使用
function calculateTax(price, rate) {
  // price: 商品价格, rate: 税率
  // 此处直接进行数学运算并返回结果
  return price * rate;
}

// --- 调用具名函数 ---
const tax = calculateTax(100, 0.08); // 调用函数, 传入实参 100 和 0.08
console.log(tax);                     // 输出: 8

// --- 验证函数名属性 ---
// `Function.prototype.name` 属性存储了函数的名称字符串
console.log(calculateTax.name);       // 输出: "calculateTax"

// --- 模拟堆栈追踪的优势 ---
function outerFunction() {
  // 当 innerFunction 内部抛出错误时
  // 堆栈信息会清晰地显示: innerFunction -> outerFunction
  function innerFunction() {
    throw new Error("故意触发的错误");  // 抛出一个 Error 对象
  }
  innerFunction(); // 调用内部具名函数
}

try {
  outerFunction(); // 用 try...catch 捕获错误, 防止程序崩溃
} catch (error) {
  // error.stack 包含完整的函数调用链信息
  // 具名函数使每一层调用都清晰可辨
  console.log(error.stack);
  // 输出示例 (各引擎格式略有不同):
  // Error: 故意触发的错误
  //   at innerFunction (<anonymous>:10:11)
  //   at outerFunction (<anonymous>:12:3)
}
```

---

### 1.2 匿名函数 (Anonymous Functions)

匿名函数没有自己独立的标识符, 通常作为**值 (Value)** 被赋给变量、或作为参数传递给其他函数。

```javascript
// --- 匿名函数赋值给变量 (函数表达式) ---
// 右侧的 function() {...} 本身没有名字, 它是一个"函数值"
// 该值被赋给变量 `greet`, 通过变量名间接引用
const greet = function () {
  console.log("Hello, Anonymous!");
};

greet(); // 输出: Hello, Anonymous!

// 此时, 引擎会将变量名推断为函数名 (ES6 Name Inference)
console.log(greet.name); // 输出: "greet" (推断自变量名)

// --- 匿名函数作为回调 (Callback) 使用 ---
// `setTimeout` 接受一个函数作为第一个参数 (即"回调函数")
// 此处传入一个匿名函数, 它将在 1000ms 后被执行
setTimeout(function () {
  // 这个函数没有名字, 它只在 setTimeout 的上下文中存在
  console.log("1 秒后执行的匿名回调"); // 输出: 1 秒后执行的匿名回调
}, 1000);

// --- 匿名函数作为数组方法的回调 ---
const numbers = [1, 2, 3, 4, 5]; // 定义一个数字数组

// `filter` 方法接受一个判断函数 (Predicate)
// 这里传入的匿名函数: 对每个元素 `n` 判断其是否为偶数
const evens = numbers.filter(function (n) {
  return n % 2 === 0; // `%` 是取余运算符, 余数为 0 则是偶数
});

console.log(evens); // 输出: [2, 4]
```

---

### 1.3 函数声明 vs. 函数表达式

这是 JavaScript 初学者最容易混淆的概念之一。两者在**提升 (Hoisting)** 行为上存在本质差异。

> `Note`: *在严格模式下, 函数声明的提升行为保持不变。但块级函数声明 (`if` 块内的 `function`) 的行为在严格模式下被严格限定为块级作用域, 避免了非严格模式下的跨块提升问题。*

```javascript
// ============================================================
// 场景 A: 函数声明 (Function Declaration) — 存在完整提升
// ============================================================

// 在声明之前调用: 因为整个函数定义在编译阶段就被提升到作用域顶部
// JavaScript 引擎在执行任何代码前, 已将 `hoistedFn` 完整注册
const result1 = hoistedFn(5); // 可以在声明前调用!
console.log(result1);          // 输出: 25

function hoistedFn(x) {
  // `x` 是形参, 接收传入的实参值 5
  return x * x; // 返回 x 的平方
}

// ============================================================
// 场景 B: 函数表达式 (Function Expression) — 仅变量名被提升
// ============================================================

// 在赋值之前调用: 变量 `expressionFn` 此时处于"暂时性死区 (TDZ)"
// 因为 const/let 声明存在 TDZ, 无法在声明前访问
try {
  // expressionFn(5); // 如果取消注释, 将抛出: ReferenceError: Cannot access 'expressionFn' before initialization
} catch (e) {
  console.log(e.message);
}

const expressionFn = function (x) {
  // 函数体在赋值语句执行后才存在于内存中
  return x * x;
};

const result2 = expressionFn(5); // 赋值后才能正常调用
console.log(result2);             // 输出: 25
```

---

### 1.4 箭头函数 (Arrow Function)

箭头函数是 ES6 引入的简洁语法糖, 但它在底层机制上与普通函数存在**根本性差异**。

```javascript
// ============================================================
// 基础语法演示
// ============================================================

// 形式 1: 多参数, 多行函数体 (需要显式 return)
const add = (a, b) => {
  // `a` 和 `b` 是两个参数
  const sum = a + b; // 计算结果存入局部变量
  return sum;        // 显式返回
};
console.log(add(3, 4)); // 输出: 7

// 形式 2: 单参数 (括号可省略), 单行表达式 (隐式返回)
// 等价于: const double = (n) => { return n * 2; }
const double = n => n * 2;
console.log(double(6)); // 输出: 12

// 形式 3: 无参数 (括号不可省略)
const getTimestamp = () => Date.now();
console.log(getTimestamp()); // 输出: 当前时间戳 (毫秒), 例如 1700000000000

// 形式 4: 隐式返回一个对象字面量 (必须用括号包裹, 否则 `{}` 被解析为函数体)
const makeUser = (name, age) => ({ name, age });
console.log(makeUser("Alice", 30)); // 输出: { name: 'Alice', age: 30 }

// ============================================================
// 核心限制 1: 无独立 `this` — 从词法作用域捕获
// ============================================================

const timer = {
  count: 0,
  start() {
    // 此处的 `this` 指向 `timer` 对象 (隐式绑定)
    // 箭头函数没有自己的 `this`, 它捕获外层 `start` 方法作用域中的 `this`
    // 因此箭头函数内的 `this` 也指向 `timer`
    const tick = () => {
      this.count++; // `this` === timer 对象, 所以修改的是 timer.count
    };
    tick();
    tick();
  },
};

timer.start();
console.log(timer.count); // 输出: 2 (正确累加)

// ============================================================
// 核心限制 2: 无 `arguments` 对象
// ============================================================

const arrowFn = (...rest) => {
  // 箭头函数内部不存在 `arguments` 关键字
  // 必须使用剩余参数 `...rest` 来接收可变数量的参数
  console.log(rest); // `rest` 是一个真正的 Array
};
arrowFn(1, 2, 3); // 输出: [1, 2, 3]

// ============================================================
// 核心限制 3: 不可用作构造函数
// ============================================================

const MyArrow = () => {};
try {
  // new MyArrow(); // 取消注释将抛出: TypeError: MyArrow is not a constructor
} catch (e) {
  console.log(e.message);
}

// ============================================================
// 核心限制 4: 无 `prototype` 属性
// ============================================================
console.log(MyArrow.prototype); // 输出: undefined (普通函数有此属性)
```

---

### 1.5 自执行函数 IIFE (Immediately Invoked Function Expression)

IIFE 是一种在定义后**立即执行**的函数模式。在 ES6 模块化普及之前, 它是创建独立作用域、避免全局污染的主要手段。在现代代码中仍有其应用场景。

```javascript
// ============================================================
// 基础 IIFE 语法
// ============================================================
// 外层括号将函数定义转换为"表达式", 尾部括号 `()` 立即调用它
// 函数内部的变量 `privateData` 对外部完全不可见
(function () {
  const privateData = "我只存在于 IIFE 内部"; // 局部变量, 外部无法访问
  console.log(privateData);                    // 输出: 我只存在于 IIFE 内部
})();

// 尝试访问 IIFE 内部变量 — 将会失败
// console.log(privateData); // ReferenceError: privateData is not defined

// ============================================================
// 带参数的 IIFE — 传入全局依赖
// ============================================================
// 将全局对象作为参数传入, 使依赖关系明确可见
(function (globalObj) {
  // `globalObj` 在这里是 `globalThis` 的局部别名
  // 这是一种常见的 模块化 / 沙箱 (Sandbox) 模式
  console.log(typeof globalObj); // 输出: "object"
})(globalThis); // 将全局对象作为实参传入

// ============================================================
// IIFE 返回值 — 创建独立模块
// ============================================================
// IIFE 的返回值可以赋给一个变量, 实现"模块模式"
const counter = (function () {
  let _count = 0; // 私有变量: `_count` 无法被外部直接访问

  // 返回一个对象, 该对象暴露操作 `_count` 的公共方法
  return {
    increment() { _count++; },           // 公共方法: 自增
    decrement() { _count--; },           // 公共方法: 自减
    getCount() { return _count; },       // 公共方法: 读取当前值
  };
})(); // IIFE 立即执行, `counter` 得到返回的对象

counter.increment(); // 调用公共方法
counter.increment();
counter.decrement();
console.log(counter.getCount()); // 输出: 1
console.log(counter._count);    // 输出: undefined (私有变量, 外部无法访问)
```

---

## 2. 参数处理

### 2.1 默认参数 (Default Parameters)

```javascript
// ============================================================
// 基础默认参数
// ============================================================
// 当调用时未传入 `greeting` 参数, 或传入 `undefined` 时
// JavaScript 引擎自动将其值设定为默认值 "Hello"
function welcome(name, greeting = "Hello") {
  // `greeting` 的默认值在函数签名处声明, 逻辑清晰
  return `${greeting}, ${name}!`; // 使用模板字符串拼接
}

console.log(welcome("Bob"));              // 输出: Hello, Bob!  (使用默认值)
console.log(welcome("Bob", "Hi"));        // 输出: Hi, Bob!     (覆盖默认值)
console.log(welcome("Bob", undefined));   // 输出: Hello, Bob!  (undefined 触发默认值)
console.log(welcome("Bob", null));        // 输出: null, Bob!   (null 不触发默认值!)

// ============================================================
// 默认参数可以是表达式或函数调用
// ============================================================
// 每次函数被调用且未提供该参数时, 默认值表达式才会被求值
function createId(prefix, id = Math.random().toString(36).slice(2, 8)) {
  // `Math.random()` 在每次需要默认值时动态生成
  return `${prefix}-${id}`; // 拼接前缀和随机 ID
}

console.log(createId("user"));  // 输出: user-a3f8k2 (每次不同的随机值)
console.log(createId("order", "fixed-001")); // 输出: order-fixed-001 (使用传入值)

// ============================================================
// 后置参数的默认值
// ============================================================
// Note: 有默认值的参数通常放在参数列表的末尾
// 否则调用时必须显式传入 undefined 来跳过它
function slice(arr, start = 0, end = arr.length) {
  // `end` 的默认值引用了另一个参数 `arr`, 这是合法的
  // 参数从左到右按顺序初始化, 所以 `end` 可以引用已初始化的 `arr`
  return arr.slice(start, end);
}

const data = [10, 20, 30, 40, 50];
console.log(slice(data));          // 输出: [10, 20, 30, 40, 50] (全部)
console.log(slice(data, 1, 3));    // 输出: [20, 30]
```

---

### 2.2 剩余参数 (Rest Parameters)

```javascript
// ============================================================
// 基础剩余参数
// ============================================================
// `...scores` 将所有"多余的"实参收集到一个真正的 Array 中
// 与 `arguments` 不同, `scores` 是一个完整的 Array 实例
// 可以直接调用 .reduce(), .map() 等数组方法
function calculateAverage(subject, ...scores) {
  // `subject`: 第一个固定参数, 接收科目名称
  // `scores`: 剩余参数数组, 接收所有成绩数值
  if (scores.length === 0) return 0; // 边界处理: 没有成绩时返回 0

  // `reduce` 累加所有成绩, 初始值为 0
  const total = scores.reduce((sum, score) => sum + score, 0);
  const avg = total / scores.length; // 计算平均分

  return `${subject} 平均分: ${avg.toFixed(1)}`; // `toFixed(1)` 保留一位小数
}

console.log(calculateAverage("数学", 85, 92, 78, 95)); // 输出: 数学 平均分: 87.5
console.log(calculateAverage("语文", 88));              // 输出: 语文 平均分: 88.0

// ============================================================
// 剩余参数 vs 固定参数的位置规则
// ============================================================
// Note: 剩余参数必须是参数列表中的最后一个参数
// `function bad(...rest, last) {}` 会抛出 SyntaxError

// ============================================================
// 在箭头函数中使用剩余参数
// ============================================================
const sum = (...numbers) => {
  // 箭头函数没有 `arguments` 对象, 只能使用剩余参数
  // `numbers` 是包含所有传入值的真正数组
  return numbers.reduce((acc, n) => acc + n, 0); // 累加求和
};

console.log(sum(1, 2, 3, 4, 5)); // 输出: 15
```

---

### 2.3 对象解构参数 (Named Parameters via Destructuring)

使用对象解构作为参数, 可以实现"具名参数 (Named Parameters)"风格的调用, 提升可读性并避免参数顺序依赖。

```javascript
// ============================================================
// 传统方式 vs 解构参数
// ============================================================

// 传统方式: 调用者必须记住参数顺序, 可读性差
function createUserOld(name, age, role, isActive) {
  return { name, age, role, isActive };
}
// 调用时完全不知道 true/false 代表什么含义
createUserOld("Alice", 30, "admin", true);

// 现代解构方式: 调用时每个值的含义一目了然
// 函数签名中对传入对象进行解构, 同时提供默认值
function createUser({ name, age, role = "viewer", isActive = true } = {}) {
  // `= {}` 是整个参数对象的默认值, 防止调用时不传任何参数导致解构失败
  // `role` 默认为 "viewer", `isActive` 默认为 true
  return {
    id: Math.random().toString(36).slice(2, 8), // 生成随机 ID
    name,
    age,
    role,
    isActive,
  };
}

// 调用时传入一个对象, 参数含义清晰, 顺序可随意
const user1 = createUser({ name: "Alice", age: 30, role: "admin" });
console.log(user1);
// 输出: { id: 'xxxxx', name: 'Alice', age: 30, role: 'admin', isActive: true }

const user2 = createUser({ name: "Bob", age: 25, isActive: false });
console.log(user2.role);     // 输出: "viewer" (使用了默认值)
console.log(user2.isActive); // 输出: false (覆盖了默认值)

// 不传任何参数也安全
const user3 = createUser();  // 整个参数默认为 `{}`, 所有字段使用默认值或 undefined
console.log(user3.role);     // 输出: "viewer"
```

---

## 3. 函数的执行机制

### 3.1 调用栈 (Call Stack): 执行上下文的进出栈

理解调用栈是理解 JavaScript 执行机制的基础。每次函数调用, 引擎都会创建一个**执行上下文 (Execution Context)** 并将其压入调用栈。

```
执行上下文栈的生命周期 (以下列代码为例):

main() 被调用
  └─ [栈底: Global Execution Context]

add() 被调用
  ├─ [Execution Context: add  | a=3, b=4 ]
  └─ [栈底: Global Execution Context     ]

add() 返回 7, 其执行上下文出栈
  └─ [栈底: Global Execution Context]  ← 继续执行后续代码
```

```javascript
// ============================================================
// 可视化调用栈的进出栈过程
// ============================================================

function add(a, b) {
  // [此时调用栈]: Global EC → add EC
  // add 的执行上下文 (EC) 包含: 形参 a=3, b=4; 局部变量 result
  const result = a + b; // 在 add 的 EC 中创建变量 `result`
  return result;        // 返回值后, add EC 被弹出 (销毁) 调用栈
}

function multiply(x, y) {
  // [此时调用栈]: Global EC → multiply EC
  // multiply 的 EC 包含: x=5, y=6; 以及即将调用 add 时产生的嵌套 EC
  const sum = add(x, y); // add EC 被压入栈, 执行完成后弹出, `sum` 得到返回值
  // [add EC 已弹出, 调用栈]: Global EC → multiply EC
  return sum * 2; // multiply EC 在 return 后被弹出调用栈
}

// [全局 EC 中调用 multiply]
const finalResult = multiply(5, 6);
// [multiply EC 已弹出, 调用栈仅剩]: Global EC

console.log(finalResult); // 输出: 22

// ============================================================
// 栈溢出 (Stack Overflow): 无限递归的后果
// ============================================================
function infiniteRecursion() {
  // 每次调用都将新的 EC 压栈, 但没有终止条件
  // 调用栈容量有限 (通常数千帧), 超出后引擎抛出 RangeError
  return infiniteRecursion();
}

try {
  infiniteRecursion();
} catch (e) {
  // 捕获栈溢出错误, 防止程序崩溃
  console.log(e.constructor.name); // 输出: RangeError
  console.log(e.message);          // 输出: Maximum call stack size exceeded
}
```

---

### 3.2 返回值 (Return): 显式与隐式

```javascript
// ============================================================
// 显式返回 (普通函数)
// ============================================================
function divide(a, b) {
  if (b === 0) {
    // 提前返回: 遇到边界条件时立刻终止函数执行
    // 函数中可以有多个 `return` 语句
    return null; // 除数为零时返回 null, 而非抛出错误 (取决于业务需求)
  }
  return a / b; // 正常路径的返回值
} // 函数执行上下文在此销毁

console.log(divide(10, 2));  // 输出: 5
console.log(divide(10, 0));  // 输出: null

// 没有 `return` 语句的函数隐式返回 `undefined`
function logMessage(msg) {
  console.log(msg); // 执行操作, 但不显式返回值
}
const returnVal = logMessage("测试"); // 输出: "测试"
console.log(returnVal);               // 输出: undefined

// ============================================================
// 隐式返回 (箭头函数单行表达式)
// ============================================================
// 当箭头函数体是单个表达式时, 该表达式的值自动成为返回值
const square = x => x * x; // 等价于: (x) => { return x * x; }
console.log(square(9));     // 输出: 81

// 条件表达式也可以作为隐式返回
const clamp = (value, min, max) => value < min ? min : value > max ? max : value;
console.log(clamp(150, 0, 100)); // 输出: 100 (被限制到上界)
console.log(clamp(-10, 0, 100)); // 输出: 0   (被限制到下界)
console.log(clamp(50, 0, 100));  // 输出: 50  (在范围内, 不变)
```

---

## 4. 作用域与闭包

### 4.1 作用域链 (Scope Chain)

JavaScript 采用**词法作用域 (Lexical Scope)**, 即作用域在**代码书写时**就已确定, 而非在运行时。变量查找沿作用域链**由内向外**逐级进行。

```javascript
// ============================================================
// 三层作用域嵌套 — 演示作用域链查找顺序
// ============================================================

const globalVar = "我是全局变量"; // 声明在全局作用域 (Global Scope)

function outerFn() {
  const outerVar = "我是外层函数变量"; // 声明在 outerFn 的函数作用域

  function innerFn() {
    const innerVar = "我是内层函数变量"; // 声明在 innerFn 的函数作用域

    // 变量查找顺序: innerFn 作用域 → outerFn 作用域 → 全局作用域
    // JavaScript 引擎沿作用域链向上查找, 找到即停止

    console.log(innerVar);  // 在 innerFn 自身作用域找到 → 输出: 我是内层函数变量
    console.log(outerVar);  // innerFn 内找不到 → 向上到 outerFn → 找到 → 输出: 我是外层函数变量
    console.log(globalVar); // innerFn, outerFn 内都找不到 → 到全局 → 找到 → 输出: 我是全局变量
  }

  innerFn();
  // console.log(innerVar); // 这里无法访问 innerFn 的局部变量 → ReferenceError
}

outerFn();

// ============================================================
// 块级作用域 (Block Scope) — let 和 const 的特性
// ============================================================
{
  // 花括号创建一个块级作用域
  const blockVar = "我只在块级作用域内存在"; // 仅在此块内可见
  let blockLet = "同上";
  console.log(blockVar); // 输出: 我只在块级作用域内存在
}
// console.log(blockVar); // ReferenceError: blockVar is not defined

// ============================================================
// 作用域遮蔽 (Shadowing) — 内层变量遮蔽外层同名变量
// ============================================================
const value = "外层"; // 全局 `value`

function shadowDemo() {
  const value = "内层 (遮蔽了外层)"; // 在函数作用域内声明同名变量
  // 此处的 `value` 引用的是当前函数作用域的 `value`, 而非全局的 `value`
  // 作用域链查找在当前作用域即命中, 不会继续向上
  console.log(value); // 输出: 内层 (遮蔽了外层)
}

shadowDemo();
console.log(value); // 输出: 外层 (全局 `value` 未受影响)
```

---

### 4.2 闭包 (Closures): 函数与其词法环境的绑定

**闭包**的定义: 一个函数能够"记住"并访问其**词法作用域 (Lexical Scope)**, 即使该函数在其词法作用域之外执行。

从内存模型角度: 当内层函数被外部引用时, 其所在的外层函数的执行上下文**不会被垃圾回收 (Garbage Collection)**, 相关变量在堆 (Heap) 上持续存活。

```javascript
// ============================================================
// 基础闭包: 计数器工厂
// ============================================================
function makeCounter(initialValue = 0) {
  // `count` 是 makeCounter 的局部变量
  // 正常情况下, makeCounter 执行完毕后, `count` 应该被垃圾回收
  let count = initialValue;

  // 但此处返回了一个函数, 该函数"闭合"了对 `count` 的引用
  // 只要返回的函数存在, `count` 就不会被 GC 回收
  // 因为 GC 的标记-清除算法判断: `count` 仍然可达 (通过返回的函数)
  return function increment() {
    count++; // 访问并修改外层作用域的 `count`
    return count;
  };
}

// `counterA` 持有 makeCounter 返回的函数
// 同时, makeCounter 的执行上下文 (包含 count=0) 被"锁定"在内存中
const counterA = makeCounter(0);
const counterB = makeCounter(10); // 独立的闭包, 独立的 `count` 变量

console.log(counterA()); // 输出: 1  (counterA 的 count: 0 → 1)
console.log(counterA()); // 输出: 2  (counterA 的 count: 1 → 2)
console.log(counterB()); // 输出: 11 (counterB 的 count: 10 → 11, 与 counterA 完全独立)
console.log(counterA()); // 输出: 3  (counterA 的 count: 2 → 3)

// ============================================================
// 闭包实战: 私有变量封装 (模块模式)
// ============================================================
function createBankAccount(ownerName, initialBalance) {
  // 以下变量对外部完全不可见, 形成"私有状态"
  let balance = initialBalance; // 私有: 账户余额
  const owner = ownerName;       // 私有: 账户所有者

  // 返回一个对象, 暴露有限的公共 API
  // 这些方法通过闭包访问 `balance` 和 `owner`
  return {
    // 公共方法: 存款
    deposit(amount) {
      if (amount <= 0) throw new Error("存款金额必须为正数"); // 输入验证
      balance += amount; // 修改私有变量 `balance`
      console.log(`${owner} 存入 ${amount} 元, 余额: ${balance} 元`);
    },
    // 公共方法: 取款
    withdraw(amount) {
      if (amount > balance) throw new Error("余额不足"); // 安全检查
      balance -= amount; // 修改私有变量 `balance`
      console.log(`${owner} 取出 ${amount} 元, 余额: ${balance} 元`);
    },
    // 公共方法: 只读查询余额 (不暴露 balance 的直接引用)
    getBalance() {
      return balance; // 返回 balance 的值, 而非引用
    },
  };
}

const account = createBankAccount("Alice", 1000);
account.deposit(500);    // 输出: Alice 存入 500 元, 余额: 1500 元
account.withdraw(200);   // 输出: Alice 取出 200 元, 余额: 1300 元
console.log(account.getBalance()); // 输出: 1300

// 尝试直接访问私有变量 — 失败
console.log(account.balance); // 输出: undefined (私有变量不在公共接口中)

// ============================================================
// 闭包与垃圾回收: 内存注意事项
// ============================================================
// Note: *闭包会阻止被引用的变量被 GC 回收。如果大量闭包持有对大型数据结构的引用,
// 可能导致内存泄漏。当闭包不再需要时, 将持有它的变量设为 null, 可使 GC 回收内存。*

let heavyClosure = (function () {
  const largeData = new Array(1_000_000).fill("data"); // 模拟大型数据
  return () => largeData.length;                       // 闭包引用 largeData
})();

console.log(heavyClosure()); // 输出: 1000000
heavyClosure = null;          // 解除引用 → largeData 现在可被 GC 回收
```

---

## 5. this 指向

`this` 是 JavaScript 中最令人困惑的特性之一。它的值**不在定义时确定, 而在调用时确定** (箭头函数除外)。理解 `this` 的四大绑定规则是掌握 JavaScript 的关键。

### 5.1 默认绑定 (Default Binding)

```javascript
// ============================================================
// 严格模式下的默认绑定: `this` 为 undefined
// ============================================================
function showThis() {
  // 在严格模式下, 函数作为独立函数调用时 (非方法调用)
  // `this` 不会自动绑定到全局对象, 而是保持 `undefined`
  // 这是严格模式的安全机制, 防止意外修改全局对象
  console.log(this); // 严格模式: 输出 undefined
}

showThis(); // 独立调用 (无调用者对象)

// ============================================================
// 非严格模式下的危险行为 (仅作对比, 不在实际代码中使用)
// ============================================================
// function dangerousFunction() {
//   // 非严格模式下, this 指向全局对象 (浏览器中为 window, Node.js 中为 global)
//   // 这意味着函数内的 `this.someVar = value` 会污染全局作用域!
//   console.log(this); // 非严格模式: window 或 global
// }

// ============================================================
// 严格模式的其他限制
// ============================================================

// 限制 1: 禁止删除函数
function undeletable() {}
try {
  // delete undeletable; // 在严格模式下这会抛出 SyntaxError (部分情况下静默失败)
} catch (e) {
  console.log(e.message);
}

// 限制 2: 禁止重名参数
// function duplicateParams(a, a) {} // SyntaxError: Duplicate parameter name not allowed in this context

// 限制 3: 禁止对未声明变量赋值 (防止意外创建全局变量)
try {
  // undeclaredVar = 42; // ReferenceError: undeclaredVar is not defined
} catch (e) {
  console.log(e.constructor.name); // 输出: ReferenceError
}
```

---

### 5.2 隐式绑定 (Implicit Binding) 与隐式丢失

```javascript
// ============================================================
// 隐式绑定: "谁调用, 指向谁"
// ============================================================
const user = {
  name: "Alice",
  greet() {
    // 此处通过 `user.greet()` 调用
    // 调用者是 `user` 对象, 所以 `this` 隐式绑定到 `user`
    console.log(`你好, 我是 ${this.name}`); // `this.name` === user.name === "Alice"
  },
};

user.greet(); // 输出: 你好, 我是 Alice

// ============================================================
// 隐式丢失 (Implicit Loss) — 最经典的 this 陷阱
// ============================================================
const user2 = {
  name: "Bob",
  introduce() {
    // 本意是通过对象调用, 使 `this` 指向 user2
    console.log(`My name is ${this.name}`);
  },
};

// 将对象方法赋值给一个独立变量
// 此时 `standaloneIntroduce` 是一个普通函数引用, 丢失了与 `user2` 的关联
const standaloneIntroduce = user2.introduce;

// 以独立函数方式调用 — 触发默认绑定
// 严格模式下 `this` 为 undefined, 访问 `this.name` 将抛出 TypeError
try {
  standaloneIntroduce(); // TypeError: Cannot read properties of undefined (reading 'name')
} catch (e) {
  console.log(e.message); // 输出: Cannot read properties of undefined (reading 'name')
}

// ============================================================
// 回调中的隐式丢失
// ============================================================
const obj = {
  value: 42,
  getValue() {
    return this.value; // 预期 `this` 指向 `obj`
  },
};

// 将 obj.getValue 作为回调传入, 它在 setTimeout 内部被独立调用
// 调用时已脱离 `obj` 的上下文, `this` 变为 undefined (严格模式)
setTimeout(function () {
  try {
    // 若此处调用 obj.getValue(), 因为是 `obj.` 调用, this 仍然正确
    // 但如果: const fn = obj.getValue; fn(); 则 this 丢失
    const detached = obj.getValue;
    detached(); // 模拟隐式丢失: this 为 undefined
  } catch (e) {
    console.log("回调中的隐式丢失:", e.message);
    // 输出: 回调中的隐式丢失: Cannot read properties of undefined (reading 'value')
  }
}, 0);
```

---

### 5.3 显式绑定 (Explicit Binding): call, apply, bind

```javascript
// ============================================================
// 工具函数: 用于演示不同绑定方式
// ============================================================
function introduce(greeting, punctuation) {
  // `this` 的值由调用方式决定
  // `greeting` 和 `punctuation` 是传入的参数
  console.log(`${greeting}, 我是 ${this.name}${punctuation}`);
}

const person1 = { name: "Alice" }; // 目标对象 1
const person2 = { name: "Bob" };   // 目标对象 2

// ============================================================
// call(): 立即调用, 参数逐一传入
// ============================================================
// 语法: fn.call(thisArg, arg1, arg2, ...)
// 第一个参数为 `this` 的绑定值, 后续参数为函数参数
introduce.call(person1, "你好", "!");
// 执行时 this === person1 → 输出: 你好, 我是 Alice!

introduce.call(person2, "Hi", "~");
// 执行时 this === person2 → 输出: Hi, 我是 Bob~

// ============================================================
// apply(): 立即调用, 参数以数组传入
// ============================================================
// 语法: fn.apply(thisArg, [arg1, arg2, ...])
// 与 call 的唯一区别是参数传递方式 (数组 vs 逐一)
// 适合在参数已经是数组的场景下使用
introduce.apply(person1, ["早上好", "。"]);
// 输出: 早上好, 我是 Alice。

// apply 的经典用途: 将数组展开作为 Math.max 的参数
const scores = [78, 95, 82, 67, 100];
const maxScore = Math.max.apply(null, scores); // null 表示 this 不重要
console.log(maxScore); // 输出: 100
// 现代写法: Math.max(...scores) (扩展运算符更简洁)

// ============================================================
// bind(): 不立即调用, 返回一个永久绑定 this 的新函数
// ============================================================
// 语法: const boundFn = fn.bind(thisArg, arg1, arg2, ...)
// bind 还支持"偏函数 (Partial Application)": 预先填入部分参数

// 基础 bind: 绑定 this
const introduceAlice = introduce.bind(person1);
// `introduceAlice` 是一个新函数, 其 `this` 永久指向 `person1`
introduceAlice("晚上好", "!");  // 输出: 晚上好, 我是 Alice!
introduceAlice("再见", "...");  // 输出: 再见, 我是 Alice...

// 偏函数应用: bind 同时预填充参数
const formalIntroduceAlice = introduce.bind(person1, "您好");
// 第一个函数参数 `greeting` 已被预填充为 "您好"
// 调用时只需提供剩余的 `punctuation` 参数
formalIntroduceAlice("。"); // 输出: 您好, 我是 Alice。

// ============================================================
// call / apply / bind 的对比总结
// ============================================================
//
// | 方法    | 是否立即调用 | 参数传递方式         | 典型用途               |
// |---------|------------|---------------------|----------------------|
// | call    | 是          | 逐一传入 (arg1, arg2) | 已知参数列表时使用       |
// | apply   | 是          | 数组传入 ([arg1, arg2])| 参数已是数组时使用      |
// | bind    | 否          | 逐一传入 (可预填充)    | 事件回调/延迟调用时使用  |
```

---

### 5.4 箭头函数的词法 this (Lexical this)

```javascript
// ============================================================
// 核心原理: 箭头函数没有自己的 `this`
// 它的 `this` 在定义时从外层词法作用域"捕获", 永不改变
// call/apply/bind 无法修改箭头函数的 `this`
// ============================================================

// ============================================================
// 实战对比 1: setTimeout 中的 this 丢失问题
// ============================================================

// --- 问题场景: 使用普通函数回调 ---
const Clock = {
  time: 0,
  startWithRegular() {
    setTimeout(function () {
      // 这是一个普通函数, 被 setTimeout 独立调用
      // 严格模式下 `this` 为 undefined, 访问 this.time 抛出错误
      try {
        this.time++; // TypeError! `this` 不是 Clock 对象
      } catch (e) {
        console.log("普通函数回调中 this 丢失:", e.message);
        // 输出: 普通函数回调中 this 丢失: Cannot read properties of undefined...
      }
    }, 0);
  },
  // --- 解决方案: 使用箭头函数回调 ---
  startWithArrow() {
    // 此方法通过 `Clock.startWithArrow()` 调用, `this` === Clock
    // 箭头函数捕获此处的 `this` (即 Clock), 并永久持有
    setTimeout(() => {
      // 箭头函数的 `this` === Clock (从外层词法作用域捕获)
      this.time++; // 安全! `this` === Clock
      console.log("箭头函数回调中 this 正确:", this.time);
      // 输出: 箭头函数回调中 this 正确: 1
    }, 0);
  },
};

Clock.startWithRegular(); // 触发错误
Clock.startWithArrow();   // 正常工作

// ============================================================
// 实战对比 2: 事件监听器中的 this
// ============================================================

// 模拟一个 UI 组件
function createButtonComponent(label) {
  this.label = label;     // 组件的标签
  this.clickCount = 0;    // 点击次数

  // 方案一: 普通函数 (需要 bind 修正)
  this.handleClickRegular = function () {
    this.clickCount++;    // 如果不 bind, 这里 `this` 会丢失
    console.log(`${this.label} 被点击了 ${this.clickCount} 次`);
  }.bind(this); // 必须显式 bind

  // 方案二: 箭头函数 (天然捕获 this, 更简洁)
  this.handleClickArrow = () => {
    // 此箭头函数定义在构造函数内, 捕获构造函数执行时的 `this`
    // 即刚被创建的组件实例
    this.clickCount++;
    console.log(`${this.label} 被点击了 ${this.clickCount} 次`);
  };
}

const btn = new createButtonComponent("提交按钮");

// 模拟被回调: 作为独立函数调用 (模拟 addEventListener 内部行为)
btn.handleClickRegular(); // 输出: 提交按钮 被点击了 1 次 (bind 修正了 this)
btn.handleClickArrow();   // 输出: 提交按钮 被点击了 2 次 (箭头函数自然正确)

// ============================================================
// bind 无法修改箭头函数的 this
// ============================================================
const fixedThis = { name: "Fixed" };
const arrowWithCapture = (() => {
  // 此箭头函数捕获了模块/全局作用域的 this (严格模式下为 undefined)
  return () => this; // 内层箭头函数同样捕获外层
})();

// 即使使用 bind/call/apply, 也无法改变箭头函数已捕获的 `this`
const boundArrow = arrowWithCapture.bind(fixedThis);
console.log(boundArrow() === arrowWithCapture()); // 输出: true (bind 无效)
```

---

## 6. 现代函数特性 (ES2024/2025)

### 6.1 异步函数基础 (Async/Await)

异步函数是 Promise 的语法糖, 让异步代码像同步代码一样线性可读。

```javascript
// ============================================================
// 基础: Promise 回调地狱 vs async/await
// ============================================================

// 模拟一个异步数据获取操作 (返回 Promise)
function fetchUserData(userId) {
  return new Promise((resolve, reject) => {
    // 模拟网络延迟 (50ms)
    setTimeout(() => {
      if (userId > 0) {
        resolve({ id: userId, name: "Alice", role: "admin" }); // 成功: 传递数据
      } else {
        reject(new Error("无效的用户 ID")); // 失败: 传递错误
      }
    }, 50);
  });
}

function fetchUserPosts(userId) {
  return new Promise(resolve => {
    setTimeout(() => {
      // 根据 userId 返回对应的帖子列表
      resolve([
        { id: 1, title: `用户 ${userId} 的帖子 #1` },
        { id: 2, title: `用户 ${userId} 的帖子 #2` },
      ]);
    }, 50);
  });
}

// --- async/await 风格: 线性阅读, 逻辑清晰 ---
// `async` 关键字将函数标记为异步函数, 它总是返回一个 Promise
async function loadUserProfile(userId) {
  // `await` 暂停函数执行, 等待 Promise 完成
  // 这不会阻塞主线程 — JavaScript 引擎在等待期间处理其他任务
  const user = await fetchUserData(userId);   // 等待用户数据
  const posts = await fetchUserPosts(user.id); // 等待帖子数据

  // 所有数据就绪后继续执行
  console.log(`用户: ${user.name} (${user.role})`);
  console.log(`帖子数量: ${posts.length}`);

  return { user, posts }; // async 函数的返回值被包装在 Promise 中
}

// --- 错误处理: try/catch 捕获异步错误 ---
async function safeLoadProfile(userId) {
  try {
    const profile = await loadUserProfile(userId);
    console.log("加载成功:", profile.user.name);
  } catch (error) {
    // `await` 的 Promise 被 reject 时, 错误被 catch 捕获
    console.error("加载失败:", error.message);
  }
}

safeLoadProfile(1);  // 输出: 用户: Alice (admin) \n 帖子数量: 2 \n 加载成功: Alice
safeLoadProfile(-1); // 输出: 加载失败: 无效的用户 ID

// ============================================================
// 并发执行: Promise.all 与 await 结合
// ============================================================
async function loadDashboard(userId) {
  // 两个请求同时发出, 而非顺序等待 — 性能更优
  const [user, posts] = await Promise.all([
    fetchUserData(userId),  // 并发请求 1
    fetchUserPosts(userId), // 并发请求 2
  ]);

  console.log(`仪表板: ${user.name} 有 ${posts.length} 篇帖子`);
  // 输出: 仪表板: Alice 有 2 篇帖子
}

loadDashboard(1);
```

---

### 6.2 递归与尾调用优化 (Recursion & TCO)

```javascript
// ============================================================
// 基础递归: 阶乘计算
// ============================================================
// 递归函数调用自身来解决子问题
// 必须有明确的"基准情形 (Base Case)"来终止递归
function factorial(n) {
  // 基准情形: n 为 0 或 1 时, 阶乘为 1
  if (n <= 1) return 1;

  // 递归情形: n! = n × (n-1)!
  // 每次调用都向基准情形靠近 (n 递减)
  return n * factorial(n - 1);
}

console.log(factorial(5)); // 5 × 4 × 3 × 2 × 1 = 120
console.log(factorial(0)); // 输出: 1

// ============================================================
// 尾调用优化 (Tail Call Optimization, TCO)
// ============================================================
// 问题: 普通递归每次调用都压栈 → 深度递归导致栈溢出
// 解决: 尾递归 (Tail Recursion) — 递归调用是函数的最后操作
//
// Note: *ES2015 规范要求引擎对严格模式下的尾递归进行 TCO 优化。
// 目前 Safari/JavaScriptCore 实现了 TCO, V8 (Chrome/Node.js) 出于工程考量未默认启用。
// 实践中可通过循环改写深层递归以规避栈溢出。*

// 非尾递归版本 (每次 return 后还需执行乘法, 不是尾调用)
function factorialNonTail(n, acc = 1) {
  if (n <= 1) return acc;
  return n * factorialNonTail(n - 1); // return 之后还有乘法操作 — 非尾调用
}

// 尾递归版本 (用累加器 accumulator 携带状态, 递归调用是最后的操作)
function factorialTail(n, accumulator = 1) {
  if (n <= 1) return accumulator; // 基准情形: 直接返回累积结果
  // 递归调用是此函数的最后一个操作, 没有等待的后续计算
  // 引擎可以复用当前栈帧而非创建新栈帧 (TCO)
  return factorialTail(n - 1, n * accumulator);
}

console.log(factorialTail(5));    // 输出: 120
console.log(factorialTail(1000)); // 在支持 TCO 的环境中不会栈溢出

// ============================================================
// 实用替代方案: 将递归转为迭代 (适用于不支持 TCO 的环境)
// ============================================================
function factorialIterative(n) {
  let result = 1; // 初始化累积变量
  // 使用 for 循环替代递归, 无栈溢出风险, 所有引擎均支持
  for (let i = 2; i <= n; i++) {
    result *= i; // 逐步累乘
  }
  return result;
}

console.log(factorialIterative(10)); // 输出: 3628800
```

---

## 7. 代码风格与工程实践

### 7.1 单一职责原则 (Single Responsibility Principle, SRP)

```javascript
// ============================================================
// 反例: 违反 SRP 的函数 (做了太多事)
// ============================================================
function processUserDataBad(rawData) {
  // ❌ 这个函数同时负责: 验证数据 + 格式化数据 + 发送请求 + 更新 UI
  // 任何一个环节的变更都需要修改整个函数, 难以测试和复用

  if (!rawData.email.includes("@")) {
    throw new Error("邮箱格式无效");
  }

  const formatted = {
    email: rawData.email.toLowerCase().trim(),
    name: rawData.name.trim(),
  };

  // 假设这里有 fetch 调用...
  // 假设这里有 DOM 更新...

  return formatted;
}

// ============================================================
// 正例: 遵循 SRP, 每个函数只做一件事
// ============================================================

// 职责 1: 数据验证
function validateUserEmail(email) {
  if (typeof email !== "string" || !email.includes("@")) {
    throw new TypeError(`无效的邮箱格式: ${email}`);
  }
  return true; // 验证通过
}

// 职责 2: 数据格式化
function normalizeUserData(rawData) {
  return {
    email: rawData.email.toLowerCase().trim(), // 邮箱统一小写并去除空格
    name: rawData.name.trim(),                 // 姓名去除首尾空格
  };
}

// 职责 3: 数据提交 (异步)
async function submitUser(userData) {
  // 实际项目中这里是 fetch 调用
  console.log("提交用户数据:", userData);
  return { success: true, id: "new-user-id" };
}

// 组合函数: 按顺序调用各个单一职责函数
async function registerUser(rawData) {
  validateUserEmail(rawData.email); // 先验证
  const normalized = normalizeUserData(rawData); // 再格式化
  const result = await submitUser(normalized);    // 最后提交
  return result;
}

registerUser({ email: " Alice@Example.COM ", name: " Alice " })
  .then(result => console.log(result)); // 输出: { success: true, id: 'new-user-id' }
```

---

### 7.2 纯函数 (Pure Functions)

```javascript
// ============================================================
// 纯函数的两个核心特性:
// 1. 相同输入 → 永远相同输出 (确定性)
// 2. 无副作用 (不修改外部状态, 不产生 I/O)
// ============================================================

// --- 纯函数示例 ---
// 输入: 价格和折扣率; 输出: 折后价格
// 不依赖任何外部变量, 不修改任何外部状态
const applyDiscount = (price, discountRate) => {
  if (discountRate < 0 || discountRate > 1) {
    throw new RangeError("折扣率必须在 0 到 1 之间"); // 合法范围检查
  }
  return price * (1 - discountRate); // 纯计算
};

console.log(applyDiscount(100, 0.2)); // 输出: 80 (永远如此)
console.log(applyDiscount(100, 0.2)); // 输出: 80 (多次调用结果不变)

// --- 非纯函数示例 (有副作用) ---
let totalRevenue = 0; // 外部可变状态

function impureAddRevenue(amount) {
  totalRevenue += amount; // ❌ 副作用: 修改了外部变量 `totalRevenue`
  return totalRevenue;
}

// --- 对应的纯函数版本 ---
// 不修改外部状态, 将旧值和增量作为输入, 返回新值
const pureAddRevenue = (currentRevenue, amount) => currentRevenue + amount;

let revenue = 0;
revenue = pureAddRevenue(revenue, 100); // revenue = 100
revenue = pureAddRevenue(revenue, 200); // revenue = 300
console.log(revenue);                   // 输出: 300 (状态变化可追踪)
```

---

### 7.3 命名规范

```javascript
// ============================================================
// 函数命名规范: 动词 + 名词 (描述行为)
// ============================================================

// ✅ 好的命名 — 一看名字就知道函数的作用
const getUserById = (id) => { /* ... */ };         // 获取资源
const calculateTotalPrice = (items) => { /* ... */ }; // 计算
const validateEmailFormat = (email) => { /* ... */ }; // 验证
const formatDateToISO = (date) => { /* ... */ };      // 格式化
const isAuthenticated = (token) => { /* ... */ };     // 布尔判断, 用 is/has/can 前缀
const hasPermission = (user, action) => { /* ... */ }; // 布尔判断
const canEditPost = (user, post) => { /* ... */ };     // 布尔判断
const renderUserCard = (userData) => { /* ... */ };    // UI 渲染
const handleSubmitForm = (event) => { /* ... */ };     // 事件处理, 用 handle 前缀
const onButtonClick = (event) => { /* ... */ };        // 事件回调, 用 on 前缀

// ❌ 不好的命名 — 含义模糊
const data = () => {};     // "data" 是名词, 不是动词, 不知道做什么
const process = () => {};  // "process" 太宽泛
const doIt = () => {};     // 完全没有语义
const fn2 = () => {};      // 使用数字序号表示区分, 反模式

// ============================================================
// 布尔返回函数: 使用 is/has/can/should 前缀
// ============================================================
const isValidAge = age => typeof age === "number" && age >= 0 && age <= 150;
const hasAdminRole = user => user?.role === "admin"; // 可选链 (?.) 防止 user 为 null
const canDeletePost = (user, post) => hasAdminRole(user) || post.authorId === user.id;

console.log(isValidAge(25));   // 输出: true
console.log(isValidAge(-1));   // 输出: false
console.log(isValidAge("25")); // 输出: false (类型检查)
```

---

## 8. 函数特性查询表

| 特性 | 具名普通函数 `function foo(){}` | 匿名函数表达式 `const f = function(){}` | 箭头函数 `const f = () => {}` |
|---|---|---|---|
| **`this` 来源** | 调用时动态确定 (四大绑定规则) | 调用时动态确定 (四大绑定规则) | 定义时从外层词法作用域静态捕获 |
| **`arguments` 对象** | ✅ 存在 (类数组对象) | ✅ 存在 (类数组对象) | ❌ 不存在, 须用 `...rest` |
| **`new` 构造调用** | ✅ 可用作构造函数 | ✅ 可用作构造函数 | ❌ 不可作构造函数 (`TypeError`) |
| **`prototype` 属性** | ✅ 存在 (`foo.prototype`) | ✅ 存在 (`f.prototype`) | ❌ 不存在 (`undefined`) |
| **`call/apply/bind` 修改 `this`** | ✅ 有效 | ✅ 有效 | ❌ 无效 (捕获的 `this` 不可更改) |
| **函数提升 (Hoisting)** | ✅ 完整提升 (可在声明前调用) | ❌ 仅变量名提升 (受 TDZ 限制) | ❌ 仅变量名提升 (受 TDZ 限制) |
| **`super` 关键字** | ✅ 可用 (在类方法中) | ✅ 可用 (在类方法中) | ❌ 不支持 |
| **`name` 属性** | 函数名本身, 如 `"foo"` | 推断自变量名, 如 `"f"` | 推断自变量名, 如 `"f"` |
| **适用场景** | 工具函数, 需要调试追踪, 构造函数 | 回调, 需要动态 `this` 的表达式 | 回调, 需要保留外层 `this` 的场景 |
| **语法简洁性** | 中等 | 中等 | 最简洁 (单行可省略 `return`) |

---

## 9. 常用内置函数快照

以下精选了实际开发中最高频使用的内置函数。

### 9.1 Array 方法

```javascript
const nums = [1, 2, 3, 4, 5];
const users = [
  { name: "Alice", age: 30, score: 85 },
  { name: "Bob",   age: 25, score: 92 },
  { name: "Carol", age: 28, score: 78 },
];

// --- map: 变换每个元素, 返回新数组 ---
const doubled = nums.map(n => n * 2);
console.log(doubled); // 输出: [2, 4, 6, 8, 10]

// --- filter: 筛选满足条件的元素, 返回新数组 ---
const adults = users.filter(u => u.age >= 28);
console.log(adults.map(u => u.name)); // 输出: ['Alice', 'Carol']

// --- reduce: 将数组归约为单个值 ---
const total = nums.reduce((acc, n) => acc + n, 0); // acc: 累加器, 初始值 0
console.log(total); // 输出: 15

// --- find: 返回第一个满足条件的元素 (未找到返回 undefined) ---
const topScorer = users.find(u => u.score > 90);
console.log(topScorer?.name); // 输出: 'Bob'

// --- findIndex: 返回第一个满足条件的元素索引 ---
const bobIndex = users.findIndex(u => u.name === "Bob");
console.log(bobIndex); // 输出: 1

// --- some: 至少一个元素满足条件则返回 true ---
const hasHighScore = users.some(u => u.score >= 90);
console.log(hasHighScore); // 输出: true

// --- every: 所有元素满足条件才返回 true ---
const allAdults = users.every(u => u.age >= 18);
console.log(allAdults); // 输出: true

// --- sort: 原地排序 (需要提供比较函数以保证正确性) ---
const sorted = [...users].sort((a, b) => b.score - a.score); // 按分数降序
console.log(sorted.map(u => u.score)); // 输出: [92, 85, 78]

// --- flat: 展平嵌套数组 ---
const nested = [1, [2, 3], [4, [5, 6]]];
console.log(nested.flat());    // 输出: [1, 2, 3, 4, [5, 6]] (展平一层)
console.log(nested.flat(2));   // 输出: [1, 2, 3, 4, 5, 6]   (展平两层)

// --- flatMap: map 后立即 flat(1), 常用于一对多变换 ---
const sentences = ["hello world", "foo bar"];
const words = sentences.flatMap(s => s.split(" ")); // 拆分每个句子为单词
console.log(words); // 输出: ['hello', 'world', 'foo', 'bar']

// --- includes: 检查数组是否包含某值 ---
console.log(nums.includes(3));    // 输出: true
console.log(nums.includes(99));   // 输出: false

// --- Array.from: 从可迭代对象创建数组 ---
const setData = new Set([1, 2, 2, 3, 3]); // Set 自动去重
const uniqueArr = Array.from(setData);
console.log(uniqueArr); // 输出: [1, 2, 3]

// --- Array.isArray: 判断是否为数组 (比 typeof 更可靠) ---
console.log(Array.isArray([]));    // 输出: true
console.log(Array.isArray("[]"));  // 输出: false
```

### 9.2 String 方法

```javascript
const str = "  Hello, JavaScript World!  ";

// --- trim/trimStart/trimEnd: 去除空白字符 ---
console.log(str.trim());       // 输出: 'Hello, JavaScript World!'
console.log(str.trimStart());  // 输出: 'Hello, JavaScript World!  '

// --- split: 按分隔符拆分为数组 ---
const csv = "apple,banana,cherry";
console.log(csv.split(","));   // 输出: ['apple', 'banana', 'cherry']

// --- includes/startsWith/endsWith: 检查子字符串 ---
const url = "https://api.example.com/users";
console.log(url.startsWith("https")); // 输出: true
console.log(url.endsWith("/users"));  // 输出: true
console.log(url.includes("example")); // 输出: true

// --- replace/replaceAll: 替换字符串 ---
const text = "foo bar foo baz foo";
console.log(text.replace("foo", "qux"));    // 输出: 'qux bar foo baz foo' (仅替换第一个)
console.log(text.replaceAll("foo", "qux")); // 输出: 'qux bar qux baz qux' (替换全部)

// --- slice: 截取子字符串 (支持负索引) ---
const lang = "JavaScript";
console.log(lang.slice(0, 4));  // 输出: 'Java'
console.log(lang.slice(-6));    // 输出: 'Script' (从倒数第 6 位开始)

// --- padStart/padEnd: 填充字符串到指定长度 ---
const orderId = "42";
console.log(orderId.padStart(6, "0")); // 输出: '000042' (常用于格式化 ID)

// --- repeat: 重复字符串 ---
console.log("ha".repeat(3)); // 输出: 'hahaha'

// --- at: 支持负索引的字符访问 (ES2022) ---
console.log(lang.at(-1));  // 输出: 't' (最后一个字符)
console.log(lang.at(0));   // 输出: 'J'
```

### 9.3 Object 方法

```javascript
const config = { host: "localhost", port: 3000, debug: true };

// --- Object.keys: 返回所有键名数组 ---
console.log(Object.keys(config)); // 输出: ['host', 'port', 'debug']

// --- Object.values: 返回所有值数组 ---
console.log(Object.values(config)); // 输出: ['localhost', 3000, true]

// --- Object.entries: 返回 [键, 值] 对数组 ---
console.log(Object.entries(config));
// 输出: [['host', 'localhost'], ['port', 3000], ['debug', true]]

// --- Object.assign: 合并对象 (浅拷贝, 原对象不变) ---
const defaults = { timeout: 5000, retries: 3 };
const merged = Object.assign({}, defaults, config); // `{}` 为目标, 后续为源
console.log(merged);
// 输出: { timeout: 5000, retries: 3, host: 'localhost', port: 3000, debug: true }

// --- Object.freeze: 冻结对象, 使其不可修改 ---
const CONSTANTS = Object.freeze({ MAX_RETRIES: 3, TIMEOUT: 5000 });
CONSTANTS.MAX_RETRIES = 99; // 严格模式下抛出 TypeError, 否则静默失败
console.log(CONSTANTS.MAX_RETRIES); // 输出: 3 (未被修改)

// --- Object.fromEntries: 从 [键, 值] 对数组创建对象 (entries 的逆操作) ---
const entries = [["name", "Alice"], ["age", 30]];
const obj = Object.fromEntries(entries);
console.log(obj); // 输出: { name: 'Alice', age: 30 }

// 常用技巧: 对对象的值进行变换
const prices = { apple: 1.5, banana: 0.5, cherry: 3.0 };
const discountedPrices = Object.fromEntries(
  Object.entries(prices).map(([key, val]) => [key, val * 0.9]) // 打九折
);
console.log(discountedPrices); // 输出: { apple: 1.35, banana: 0.45, cherry: 2.7 }
```

### 9.4 Number & Math 方法

```javascript
// --- Number.isInteger: 判断是否为整数 ---
console.log(Number.isInteger(42));   // 输出: true
console.log(Number.isInteger(42.0)); // 输出: true  (42.0 === 42)
console.log(Number.isInteger(42.5)); // 输出: false

// --- Number.isFinite: 判断是否为有限数 (排除 Infinity 和 NaN) ---
console.log(Number.isFinite(100));       // 输出: true
console.log(Number.isFinite(Infinity));  // 输出: false
console.log(Number.isFinite(NaN));       // 输出: false

// --- Number.parseFloat / parseInt: 字符串转数字 ---
console.log(Number.parseFloat("3.14px")); // 输出: 3.14 (解析到非数字字符停止)
console.log(Number.parseInt("42abc", 10)); // 输出: 42 (第二个参数为进制)

// --- toFixed: 格式化为指定小数位数的字符串 ---
const price = 19.9999;
console.log(price.toFixed(2)); // 输出: '20.00' (返回字符串, 注意类型!)

// --- Math.max / Math.min ---
console.log(Math.max(3, 1, 4, 1, 5, 9, 2, 6)); // 输出: 9
console.log(Math.min(3, 1, 4, 1, 5, 9, 2, 6)); // 输出: 1

// --- Math.floor / Math.ceil / Math.round ---
console.log(Math.floor(4.9)); // 输出: 4 (向下取整)
console.log(Math.ceil(4.1));  // 输出: 5 (向上取整)
console.log(Math.round(4.5)); // 输出: 5 (四舍五入)

// --- Math.random: 生成 [0, 1) 的随机浮点数 ---
const randomInt = (min, max) => Math.floor(Math.random() * (max - min + 1)) + min;
console.log(randomInt(1, 6)); // 输出: 1~6 之间的随机整数 (模拟骰子)

// --- Math.abs: 绝对值 ---
console.log(Math.abs(-42)); // 输出: 42
```

### 9.5 JSON & 工具方法

```javascript
// --- JSON.stringify: 对象转 JSON 字符串 ---
const userData = { name: "Alice", age: 30, hobbies: ["coding", "reading"] };
const jsonStr = JSON.stringify(userData);
console.log(jsonStr);
// 输出: '{"name":"Alice","age":30,"hobbies":["coding","reading"]}'

// 带格式化参数: 第三个参数为缩进空格数
const prettyJson = JSON.stringify(userData, null, 2);
console.log(prettyJson);
// 输出:
// {
//   "name": "Alice",
//   "age": 30,
//   "hobbies": ["coding", "reading"]
// }

// --- JSON.parse: JSON 字符串转对象 ---
const parsed = JSON.parse(jsonStr);
console.log(parsed.name);     // 输出: 'Alice'
console.log(parsed.hobbies);  // 输出: ['coding', 'reading']

// --- structuredClone: 深拷贝对象 (ES2022, 替代 JSON 深拷贝) ---
// JSON 深拷贝的缺陷: 丢失 undefined, Date 变字符串, 函数丢失
// structuredClone 支持更多数据类型
const original = { name: "Alice", scores: [85, 92, 78] };
const deepCopy = structuredClone(original);
deepCopy.scores.push(100); // 修改副本的数组
console.log(original.scores); // 输出: [85, 92, 78] (原对象不受影响, 完全独立)
console.log(deepCopy.scores);  // 输出: [85, 92, 78, 100]

// --- console.table: 以表格形式输出数组/对象 (调试利器) ---
const inventory = [
  { item: "apple",  qty: 50, price: 1.5  },
  { item: "banana", qty: 30, price: 0.5  },
];
console.table(inventory);
// 输出: 浏览器/Node.js 控制台中以表格格式显示数据, 便于调试
```

---

## 章节小结

本章从底层执行机制出发, 系统地覆盖了 JavaScript 函数的全貌:

| 核心概念 | 关键结论 |
|---|---|
| **函数声明 vs 表达式** | 声明完整提升, 表达式受 TDZ 限制 |
| **箭头函数** | 无 `this`, 无 `arguments`, 无 `prototype`, 不可 `new` |
| **IIFE** | 创建独立作用域, 实现模块模式 |
| **调用栈** | 每次函数调用创建新 EC 压栈, 返回后弹出 |
| **闭包** | 函数持有对外层词法环境的引用, 阻止 GC 回收 |
| **`this` 的四大规则** | 默认 → 隐式 → 显式 → `new`, 严格模式下默认绑定为 `undefined` |
| **箭头函数的 `this`** | 词法捕获, 不受 `call/apply/bind` 影响 |
| **Async/Await** | Promise 的语法糖, 让异步代码线性可读 |
| **纯函数 & SRP** | 相同输入相同输出, 无副作用, 一个函数一件事 |
