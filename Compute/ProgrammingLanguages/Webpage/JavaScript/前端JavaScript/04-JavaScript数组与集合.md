# 第四章: 数组与集合

> **目标读者**: 已掌握基础流程控制, 准备学习如何组织与管理大量数据的初学者。
> **规范基准**: ECMAScript 2025 (ES16) 标准。
> **运行环境**: 所有代码默认运行于 `"use strict"` 严格模式下, 代码块内无需重复声明。

---

## 目录

1. [前置知识: 引用类型与值类型的本质区别](#1-前置知识-引用类型与值类型的本质区别)
2. [数组 (Array): 从基础到 ES2025 非破坏性操作](#2-数组-array-从基础到-es2025-非破坏性操作)
3. [集合 (Set): 唯一值的守护者](#3-集合-set-唯一值的守护者)
4. [引用类型的深浅之争](#4-引用类型的深浅之争)
5. [数据操作风格建议: 拥抱不可变性](#5-数据操作风格建议-拥抱不可变性)
6. [附录: 数据结构大作战](#6-附录-数据结构大作战)

---

## 1. 前置知识: 引用类型与值类型的本质区别

在学习数组和集合之前, 必须理解 JavaScript 中最核心的内存模型概念, 否则你将在后续的"浅拷贝陷阱"中反复踩坑。

### 1.1 两种类型的内存存储方式

JavaScript 引擎管理两块核心内存区域:

- **栈 (Stack)**: 存储**固定大小**的原始值 (Primitive Values), 访问速度极快。
- **堆 (Heap)**: 存储**动态大小**的引用类型对象, 通过内存地址指针访问。

```
【值类型 - 直接存储在栈上】
┌─────────────┬───────────┐
│  变量名      │  值        │
├─────────────┼───────────┤
│  age        │  25       │  ← 值直接存储在栈帧中
│  name       │  "Alice"  │
│  isActive   │  true     │
└─────────────┴───────────┘

【引用类型 - 栈存地址, 堆存数据】
栈 (Stack)                        堆 (Heap)
┌─────────────┬──────────────┐    ┌────────────────────────────────┐
│  变量名      │  内存地址     │    │  地址: 0x7F4A  (Array 对象)    │
├─────────────┼──────────────┤    │  ┌───┬───┬───┬───┐            │
│  scores     │  → 0x7F4A   │───▶│  │ 95│ 87│ 92│ 78│            │
│  config     │  → 0x8B2C   │    │  └───┴───┴───┴───┘            │
└─────────────┴──────────────┘    │  地址: 0x8B2C  (Object 对象)  │
                                   │  { theme: "dark", ... }       │
                                   └────────────────────────────────┘
```

```javascript
// 【值类型】赋值 = 复制值本身, 两个变量完全独立
let originalScore = 100;
let copiedScore = originalScore; // 栈上创建一个全新的 100
copiedScore = 200;               // 修改副本, 不影响原始变量

console.log(originalScore); // 输出: 100 (原始值未受影响)
console.log(copiedScore);   // 输出: 200

// 【引用类型】赋值 = 复制内存地址, 两个变量指向同一个堆对象
const originalArr = [1, 2, 3]; // 堆中创建数组, 栈中存储其地址 (假设为 0x7F4A)
const aliasArr = originalArr;  // aliasArr 也存储 0x7F4A, 并非新数组!

aliasArr.push(4); // 通过 aliasArr 找到 0x7F4A 并修改

console.log(originalArr); // 输出: [1, 2, 3, 4] ← 被"意外"修改了!
console.log(aliasArr);    // 输出: [1, 2, 3, 4] ← 两者指向同一对象
console.log(originalArr === aliasArr); // 输出: true (地址相同)
```

### 1.2 类数组对象 (Array-like Objects) vs. 真实数组

这是初学者极易混淆的概念。类数组对象拥有 `length` 属性和数字索引, **但不是真正的 Array 实例**, 因此无法使用 `push()`、`map()` 等数组方法。

| 特征 | 真实数组 (`Array`) | 类数组对象 (Array-like) |
|---|---|---|
| `instanceof Array` | `true` | `false` |
| 数字索引访问 | ✅ | ✅ |
| `length` 属性 | ✅ (动态) | ✅ (静态/手动) |
| `push()`, `map()` 等方法 | ✅ | ❌ |
| 常见来源 | 字面量 `[]`, `new Array()` | `arguments`, `NodeList`, 字符串 |

```javascript
// 常见的类数组对象示例: DOM 的 NodeList
// (假设 HTML 中有 3 个 <p> 元素)
// const paragraphs = document.querySelectorAll("p"); // 返回 NodeList (类数组)
// paragraphs.push(...)  // ❌ TypeError: paragraphs.push is not a function

// 解决方案: 使用 Array.from() 将类数组对象转换为真实数组
// const realArray = Array.from(paragraphs); // ✅ 现在可以使用所有数组方法

// 使用数字字符串模拟类数组对象来演示概念
const arrayLike = { 0: "a", 1: "b", 2: "c", length: 3 };
// arrayLike.map(...)  // ❌ TypeError

const realArray = Array.from(arrayLike); // 转换为真实数组
console.log(realArray);        // 输出: ["a", "b", "c"]
console.log(Array.isArray(realArray)); // 输出: true ← 现在是真正的数组

// 字符串也是类数组对象 (有 length 和数字索引)
const str = "hello";
console.log(str[0]);    // 输出: "h" ← 可以用索引访问
console.log(str.length); // 输出: 5
// str.push("!")        // ❌ TypeError
const charArray = Array.from(str); // 转换为字符数组
console.log(charArray); // 输出: ["h", "e", "l", "l", "o"]
```

### 1.3 可迭代协议 (Iterable Protocol) 基础

ES2015 引入了**可迭代协议**, 这是 `for...of` 循环、展开运算符 `...`、`Array.from()` 等现代语法能统一工作的底层基础。

任何对象只要实现了 `[Symbol.iterator]()` 方法并返回一个迭代器 (Iterator), 就是**可迭代对象 (Iterable)**。

内置可迭代类型包括: `Array`、`String`、`Set`、`Map`、`NodeList`。

```javascript
// 验证一个对象是否可迭代: 检查其 Symbol.iterator 属性
const arr = [10, 20, 30];
const str = "Hi";
const set = new Set([1, 2, 3]);
const num = 42;

console.log(typeof arr[Symbol.iterator]); // 输出: "function" ← 可迭代
console.log(typeof str[Symbol.iterator]); // 输出: "function" ← 可迭代
console.log(typeof set[Symbol.iterator]); // 输出: "function" ← 可迭代
console.log(typeof num[Symbol.iterator]); // 输出: "undefined" ← 不可迭代

// 手动调用迭代器 (理解 for...of 的底层机制)
const iterator = arr[Symbol.iterator](); // 获取迭代器对象

console.log(iterator.next()); // 输出: { value: 10, done: false }
console.log(iterator.next()); // 输出: { value: 20, done: false }
console.log(iterator.next()); // 输出: { value: 30, done: false }
console.log(iterator.next()); // 输出: { value: undefined, done: true } ← 迭代结束

// for...of 本质上就是在循环调用 .next() 直到 done === true
// 这就是为什么 for...of 可以统一遍历 Array, String, Set 等不同类型
```

---

## 2. 数组 (Array): 从基础到 ES2025 非破坏性操作

### 2.1 内存模型与索引机制

在 JavaScript 中, 数组是一种**特殊的对象**, 其键为字符串化的数字索引。引擎在底层会对**密集数组 (Dense Array)** 进行优化, 使用类似 C 语言的连续内存块存储, 从而实现 $O(1)$ 的索引访问。

```
密集数组 scores = [95, 87, 92, 78] 的内存抽象模型:

堆内存 (Heap):
┌──────────┬──────┬──────┬──────┬──────┐
│  索引     │  [0] │  [1] │  [2] │  [3] │
├──────────┼──────┼──────┼──────┼──────┤
│  值       │  95  │  87  │  92  │  78  │
├──────────┼──────┼──────┼──────┼──────┤
│  地址偏移 │ +0   │ +8   │ +16  │ +24  │  (每个 64位 浮点数占 8 字节)
└──────────┴──────┴──────┴──────┴──────┘
  ↑
  基地址 (存储在栈上的变量 scores 所持有)

访问 scores[2]: 基地址 + 2 * 8 = 直接定位到 92, 时间复杂度 O(1)
```

```javascript
// 数组创建: 优先使用字面量语法, 避免 new Array() 的歧义
const scores = [95, 87, 92, 78]; // ✅ 推荐: 字面量创建

// length 属性与动态缩减特性
console.log(scores.length); // 输出: 4

// 通过减小 length 可以截断数组 (破坏性操作!)
scores.length = 2;
console.log(scores); // 输出: [95, 87] ← 后两个元素被永久删除
console.log(scores.length); // 输出: 2

// 通过增大 length 会创建稀疏数组 (性能陷阱, 应避免)
scores.length = 5;
console.log(scores);      // 输出: [95, 87, <3 empty items>]
console.log(scores[4]);   // 输出: undefined (空槽, 非 undefined 值)
```

Note: *稀疏数组 (Sparse Array) 中的"空槽"与存储 `undefined` 值的槽位是不同的概念, 许多数组方法 (如 `forEach`) 会跳过空槽, 这是常见的 bug 来源, 应尽量避免创建稀疏数组。*

### 2.2 数组创建的多种方式

```javascript
// 方式 1: 字面量 (最常用, 最推荐)
const fruits = ["apple", "banana", "cherry"];

// 方式 2: Array.from() - 从可迭代对象或类数组对象创建
// 参数 2 是可选的映射函数, 类似 map()
const doubled = Array.from([1, 2, 3], (x) => x * 2);
console.log(doubled); // 输出: [2, 4, 6]

// 从字符串创建字符数组
const chars = Array.from("hello");
console.log(chars); // 输出: ["h", "e", "l", "l", "o"]

// 创建指定长度并填充的数组 (常用于初始化)
const zeros = Array.from({ length: 5 }, () => 0);
console.log(zeros); // 输出: [0, 0, 0, 0, 0]

// 方式 3: Array.of() - 与 new Array() 行为一致但无歧义
// new Array(3) 创建长度为 3 的空数组, Array.of(3) 创建 [3]
const arr1 = new Array(3);    // [<3 empty items>] ← 歧义!
const arr2 = Array.of(3);     // [3] ← 明确
console.log(arr1.length); // 输出: 3 (空数组)
console.log(arr2);        // 输出: [3] (包含数字 3)
```

### 2.3 现代遍历全家桶

#### 2.3.1 `forEach()` - 声明式遍历 (只执行副作用)

```javascript
const products = ["keyboard", "mouse", "monitor"];

// forEach 接收回调函数, 参数依次为: 当前值, 当前索引, 原数组
// 用途: 执行有副作用的操作 (如打印、更新 DOM), 不用于构建新数组
products.forEach((product, index, arr) => {
  // product: 当前元素值
  // index:   当前元素的索引
  // arr:     原数组的引用 (通常不需要)
  console.log(`[${index}] ${product}`);
  // 执行结果预测:
  // [0] keyboard
  // [1] mouse
  // [2] monitor
});

// Note: forEach 没有返回值 (返回 undefined), 且不能用 break 中断
// 如果需要中断循环, 应使用 for...of 或普通 for 循环
```

#### 2.3.2 `for...of` - 迭代器遍历 (获取值)

```javascript
const temperatures = [22.5, 18.3, 25.1, 19.8];

// for...of 直接获取每个元素的值
// 底层调用数组的 [Symbol.iterator](), 每次迭代调用 .next()
for (const temp of temperatures) {
  // temp: 当前迭代的温度值
  if (temp > 20) {
    console.log(`${temp}°C - 温暖`);
    // 执行结果预测:
    // 22.5°C - 温暖
    // 25.1°C - 温暖
  }
}
// 优势: 可以使用 break 和 continue, 语义清晰
```

#### 2.3.3 `entries()` - 同时获取索引与值

```javascript
const colors = ["red", "green", "blue"];

// array.entries() 返回一个迭代器, 每次产出 [index, value] 对
// 使用解构赋值同时获取索引和值
for (const [index, color] of colors.entries()) {
  // index: 当前元素的索引 (number 类型)
  // color: 当前元素的值
  console.log(`索引 ${index} 对应颜色: ${color}`);
  // 执行结果预测:
  // 索引 0 对应颜色: red
  // 索引 1 对应颜色: green
  // 索引 2 对应颜色: blue
}
```

### 2.4 必会核心方法

#### 2.4.1 修改原数组的方法 (Mutating Methods)

Note: *以下方法会直接修改原数组。在现代开发中, 尤其是 React/Vue 等框架中, 应优先考虑使用 ES2025 的非破坏性替代方法 (见 2.5 节)。*

**`push()` - 末尾添加元素**

```javascript
const stack = ["first"];
// push() 接受一个或多个参数, 依次添加到数组末尾
// 返回值: 操作后数组的新 length
const newLength = stack.push("second", "third");

// 内存状态变化: ["first"] → ["first", "second", "third"]
console.log(stack);     // 输出: ["first", "second", "third"]
console.log(newLength); // 输出: 3 ← 返回新长度, 非新数组
```

**`pop()` - 移除并返回末尾元素**

```javascript
const stack = ["first", "second", "third"];
// pop() 无参数, 移除最后一个元素
// 返回值: 被移除的元素本身
const removed = stack.pop();

// 内存状态变化: ["first", "second", "third"] → ["first", "second"]
console.log(removed); // 输出: "third" ← 被移除的元素
console.log(stack);   // 输出: ["first", "second"]
```

**`shift()` - 移除并返回头部元素**

```javascript
const queue = ["first", "second", "third"];
// shift() 移除第一个元素, 其余元素索引全部左移 1 位
// 时间复杂度 O(n) - 因为需要重新索引所有剩余元素
const first = queue.shift();

// 内存状态变化: ["first", "second", "third"] → ["second", "third"]
// 索引变化: "second" 从 [1] 变为 [0], "third" 从 [2] 变为 [1]
console.log(first); // 输出: "first"
console.log(queue); // 输出: ["second", "third"]
```

**`unshift()` - 头部添加元素**

```javascript
const queue = ["second", "third"];
// unshift() 在头部插入元素, 所有现有元素索引右移
// 时间复杂度 O(n) - 同 shift()
const newLength = queue.unshift("first");

// 内存状态变化: ["second", "third"] → ["first", "second", "third"]
console.log(queue);     // 输出: ["first", "second", "third"]
console.log(newLength); // 输出: 3
```

**`splice()` - 万能的增删改**

```javascript
// splice(startIndex, deleteCount, ...itemsToInsert)
// 返回值: 被删除元素组成的数组
const months = ["Jan", "Mar", "Apr", "Jun"];

// 场景 1: 在索引 1 处插入 "Feb" (删除 0 个, 插入 1 个)
const deletedA = months.splice(1, 0, "Feb");
// 内存变化: ["Jan", "Mar", "Apr", "Jun"] → ["Jan", "Feb", "Mar", "Apr", "Jun"]
console.log(months);   // 输出: ["Jan", "Feb", "Mar", "Apr", "Jun"]
console.log(deletedA); // 输出: [] ← 没有删除任何元素

// 场景 2: 删除索引 4 处的 "Jun", 并替换为 "May" 和 "Jun"
const deletedB = months.splice(4, 1, "May", "Jun");
// 内存变化: [..., "Apr", "Jun"] → [..., "Apr", "May", "Jun"]
console.log(months);   // 输出: ["Jan", "Feb", "Mar", "Apr", "May", "Jun"]
console.log(deletedB); // 输出: ["Jun"] ← 被删除的元素

// 场景 3: 从索引 2 开始, 删除到末尾 (省略 deleteCount 或传 Infinity)
const deletedC = months.splice(2);
console.log(months);   // 输出: ["Jan", "Feb"]
console.log(deletedC); // 输出: ["Mar", "Apr", "May", "Jun"]
```

**`sort()` - 原地排序**

```javascript
// ⚠ sort() 默认将元素转换为字符串后按 Unicode 码点排序
// 对数字数组直接使用会产生错误结果!
const numbersWrong = [10, 9, 100, 2, 21];
numbersWrong.sort(); // 默认字符串排序
console.log(numbersWrong); // 输出: [10, 100, 2, 21, 9] ← 错误! "10" < "2" (字符串比较)

// ✅ 正确做法: 提供比较函数 (compareFn)
// compareFn(a, b) 规则:
//   返回 < 0: a 排在 b 前面
//   返回 > 0: b 排在 a 前面
//   返回 = 0: 顺序不变
const numbers = [10, 9, 100, 2, 21];
numbers.sort((a, b) => a - b); // 升序: a - b
console.log(numbers); // 输出: [2, 9, 10, 21, 100] ← 正确

// 降序排序
numbers.sort((a, b) => b - a);
console.log(numbers); // 输出: [100, 21, 10, 9, 2]

// 字符串数组排序 (使用 localeCompare 支持国际化)
const names = ["Charlie", "Alice", "Bob", "张三", "李四"];
names.sort((a, b) => a.localeCompare(b, "zh-CN"));
console.log(names); // 输出: ["Alice", "Bob", "Charlie", "李四", "张三"] (中文按拼音)
```

#### 2.4.2 搜索与查询方法 (Non-Mutating)

**`indexOf()` - 查找基本值的索引**

```javascript
const fruits = ["apple", "banana", "cherry", "banana"];

// indexOf(searchValue, fromIndex?) 使用严格相等 (===) 比较
// 返回第一个匹配项的索引, 未找到返回 -1
console.log(fruits.indexOf("banana"));    // 输出: 1 (第一次出现)
console.log(fruits.indexOf("banana", 2)); // 输出: 3 (从索引 2 开始搜索)
console.log(fruits.indexOf("grape"));     // 输出: -1 (未找到)

// 注意: indexOf 无法查找 NaN (因为 NaN !== NaN)
const nums = [1, NaN, 3];
console.log(nums.indexOf(NaN)); // 输出: -1 ← 永远找不到 NaN!
```

**`includes()` - 检查元素是否存在**

```javascript
const tags = ["javascript", "es2025", "frontend"];

// includes() 返回布尔值, 且能正确处理 NaN
console.log(tags.includes("es2025")); // 输出: true
console.log(tags.includes("python")); // 输出: false

// 能正确检测 NaN (底层使用 SameValueZero 算法)
const values = [1, NaN, 3];
console.log(values.includes(NaN)); // 输出: true ← includes 可以找到 NaN!
```

**`find()` - 查找满足条件的第一个元素**

```javascript
const users = [
  { id: 1, name: "Alice", age: 28 },
  { id: 2, name: "Bob", age: 34 },
  { id: 3, name: "Charlie", age: 22 },
];

// find() 接收谓词函数, 返回第一个使谓词返回 true 的元素本身
// 未找到返回 undefined
const adultUser = users.find((user) => user.age >= 30);
// 遍历逻辑: id=1(28 < 30, 跳过) → id=2(34 >= 30, 返回)
console.log(adultUser); // 输出: { id: 2, name: "Bob", age: 34 }

// 注意: find 返回的是原数组中对象的引用, 修改它会影响原数组!
// (参见第 4 节 深浅拷贝)
```

**`findIndex()` - 查找满足条件的第一个元素的索引**

```javascript
const inventory = [
  { name: "apple", count: 5 },
  { name: "banana", count: 0 },  // 库存为 0
  { name: "cherry", count: 12 },
];

// findIndex() 返回第一个满足条件的元素的索引, 未找到返回 -1
const outOfStockIndex = inventory.findIndex((item) => item.count === 0);
console.log(outOfStockIndex); // 输出: 1

// 常见用途: 找到索引后, 配合 splice() 删除该元素
if (outOfStockIndex !== -1) {
  inventory.splice(outOfStockIndex, 1); // 删除缺货商品
}
console.log(inventory.length); // 输出: 2
```

**`findLastIndex()` - 从末尾反向查找索引 (ES2023)**

```javascript
const logs = [
  { level: "info", msg: "Server started" },
  { level: "error", msg: "DB connection failed" },
  { level: "info", msg: "Retrying..." },
  { level: "error", msg: "Timeout" }, // ← 最后一个 error
  { level: "info", msg: "Recovered" },
];

// findLastIndex() 从数组末尾开始遍历, 返回最后一个匹配项的索引
const lastErrorIndex = logs.findLastIndex((log) => log.level === "error");
// 遍历顺序: index 4 (info) → 3 (error, 返回!)
console.log(lastErrorIndex); // 输出: 3
console.log(logs[lastErrorIndex].msg); // 输出: "Timeout"
```

### 2.5 ES2025 黄金标准: 非破坏性方法

这是 ES2023/2025 引入的里程碑特性。这些方法**不修改原数组**, 而是返回一个经过修改的**新数组**。

**为什么"不修改原数据"是现代编程的核心准则?**

在函数式编程和现代前端框架 (React, Vue 3) 的**响应式系统**中, 数据变更检测依赖于**引用比较**。如果你用 `sort()` 修改了原数组, 框架可能检测不到变化 (引用地址未变), 导致 UI 不更新。非破坏性方法创建新数组 (新地址), 框架能可靠地检测到变更。

```
破坏性操作 (sort):
scores (0x7F4A) ──▶ [95, 87, 92, 78]
    sort() 后:
scores (0x7F4A) ──▶ [78, 87, 92, 95]  ← 地址不变! 框架感知不到

非破坏性操作 (toSorted):
scores (0x7F4A) ──▶ [95, 87, 92, 78]  ← 原数组不变
sorted (0x9C1E) ──▶ [78, 87, 92, 95]  ← 全新地址! 框架可检测到变更
```

**`toSorted()` - 非破坏性排序**

```javascript
const originalScores = [95, 87, 92, 78];

// toSorted() 与 sort() 接受相同的比较函数, 但返回新数组
const sortedScores = originalScores.toSorted((a, b) => a - b);

// 内存状态:
// originalScores 指向的堆对象: [95, 87, 92, 78] (未变)
// sortedScores 指向全新的堆对象: [78, 87, 92, 95]
console.log(originalScores); // 输出: [95, 87, 92, 78] ← 原数组完好
console.log(sortedScores);   // 输出: [78, 87, 92, 95] ← 新的已排序数组
console.log(originalScores === sortedScores); // 输出: false ← 不同对象
```

**`toReversed()` - 非破坏性反转**

```javascript
const originalOrder = ["a", "b", "c", "d"];

// toReversed() 返回反转后的新数组
const reversedOrder = originalOrder.toReversed();

console.log(originalOrder); // 输出: ["a", "b", "c", "d"] ← 未变
console.log(reversedOrder); // 输出: ["d", "c", "b", "a"] ← 新数组
```

**`toSpliced()` - 非破坏性的 splice**

```javascript
const originalMonths = ["Jan", "Feb", "Apr", "May"];

// toSpliced(startIndex, deleteCount, ...itemsToInsert)
// 在索引 2 处插入 "Mar" (删除 0 个)
const fixedMonths = originalMonths.toSpliced(2, 0, "Mar");

console.log(originalMonths); // 输出: ["Jan", "Feb", "Apr", "May"] ← 未变
console.log(fixedMonths);    // 输出: ["Jan", "Feb", "Mar", "Apr", "May"]

// 替换: 将 "Apr" 替换为 "March" (删除 1 个, 插入 "March")
const corrected = originalMonths.toSpliced(2, 1, "March");
console.log(corrected); // 输出: ["Jan", "Feb", "March", "May"]
```

**`with()` - 非破坏性的单元素替换**

```javascript
const config = ["production", "v1", "enabled", "debug"];
// config[2] 当前是 "enabled", 需要将其改为 "disabled"

// 传统破坏性方式: config[2] = "disabled" ← 直接修改原数组

// with(index, newValue) 返回替换指定索引后的新数组
const updatedConfig = config.with(2, "disabled");

// 内存状态:
// config:        ["production", "v1", "enabled", "debug"] (未变)
// updatedConfig: ["production", "v1", "disabled", "debug"] (新对象)
console.log(config);        // 输出: ["production", "v1", "enabled", "debug"]
console.log(updatedConfig); // 输出: ["production", "v1", "disabled", "debug"]

// with() 支持负索引 (从末尾计算)
const lastUpdated = config.with(-1, "production"); // 修改最后一个元素
console.log(lastUpdated); // 输出: ["production", "v1", "enabled", "production"]
```

---

## 3. 集合 (Set): 唯一值的守护者

### 3.1 核心特性与哈希机制

`Set` 是一种**不允许重复值**的集合数据结构。其底层使用**哈希表 (Hash Table)** 实现, 提供接近 $O(1)$ 的增删查操作。

**哈希机制简析**:
$$\text{hash}(value) \rightarrow \text{bucket\_index}$$

插入元素时, 引擎计算该元素的哈希值并将其存入对应的"桶 (bucket)"。查询时同样计算哈希值直接定位, 无需遍历。这与数组的线性搜索 $O(n)$ 形成鲜明对比。

```
Set 内部哈希表示意图 (简化):

new Set([1, "hello", true])

哈希计算:
  hash(1)       → bucket[3]
  hash("hello") → bucket[7]
  hash(true)    → bucket[1]

内存布局:
┌──────┬──────┬──────┬──────┬──────┬──────┬──────┬──────┐
│ [0]  │ [1]  │ [2]  │ [3]  │ [4]  │ [5]  │ [6]  │ [7]  │
├──────┼──────┼──────┼──────┼──────┼──────┼──────┼──────┤
│      │ true │      │ 1    │      │      │      │"hello"│
└──────┴──────┴──────┴──────┴──────┴──────┴──────┴──────┘

查询 has("hello"): 计算 hash("hello") → 直接检查 bucket[7] → O(1)
```

Note: *`Set` 使用 **SameValueZero** 算法判断重复性, 该算法与 `===` 基本相同, 但 `NaN` 被视为等于自身 (即 `Set` 中 `NaN` 只能存一个)。对象类型的去重基于**引用地址**, 而非对象内容。*

### 3.2 基础 API

```javascript
// 创建 Set: 构造函数接受任意可迭代对象
const skills = new Set(["js", "css", "html", "js"]); // "js" 重复, 自动去除
// 内存状态: Set { "js", "css", "html" } (插入顺序保留)
console.log(skills.size); // 输出: 3 (注意: 是 .size 而非 .length)

// add() - 添加元素, 返回 Set 本身 (支持链式调用)
skills.add("python");
skills.add("js"); // 尝试添加已存在的值, 无效果
console.log(skills.size); // 输出: 4 (只添加了 "python")

// has() - O(1) 查询, 返回布尔值
console.log(skills.has("css"));    // 输出: true
console.log(skills.has("java"));   // 输出: false

// delete() - 删除指定元素, 返回布尔值 (表示是否删除成功)
const deleted = skills.delete("html");
console.log(deleted);      // 输出: true
console.log(skills.size);  // 输出: 3

// 尝试删除不存在的元素
const notDeleted = skills.delete("ruby");
console.log(notDeleted); // 输出: false

// clear() - 清空所有元素
const tempSet = new Set([1, 2, 3]);
tempSet.clear();
console.log(tempSet.size); // 输出: 0

// 遍历 Set (Set 是可迭代对象)
for (const skill of skills) {
  console.log(skill);
  // 执行结果预测 (按插入顺序):
  // js
  // css
  // python
}
```

### 3.3 ES2025 集合运算 (里程碑特性)

ES2025 正式将集合论中的经典运算引入原生 `Set`, 无需再手动实现或依赖第三方库。

```
集合运算可视化:

A = { 1, 2, 3, 4 }
B = { 3, 4, 5, 6 }

┌──────────────────────────────────┐
│  A              B                │
│  ┌─────────┬───────────┐        │
│  │ 1, 2   │ 3, 4 │ 5, 6│       │
│  └─────────┴───────────┘        │
│  A only   ↑ intersection ↑ B only│
└──────────────────────────────────┘

intersection (交集):    { 3, 4 }         A ∩ B
union (并集):           { 1, 2, 3, 4, 5, 6 }  A ∪ B
difference (差集 A-B):  { 1, 2 }         A \ B
symmetricDifference:    { 1, 2, 5, 6 }   A △ B (只在其中一个集合中)
```

**`intersection()` - 交集: 两个集合中都有的元素**

```javascript
const setA = new Set([1, 2, 3, 4]);
const setB = new Set([3, 4, 5, 6]);

// intersection() 返回一个新 Set, 包含 A 和 B 中共有的元素
const common = setA.intersection(setB);
// 运算逻辑: 遍历 setA 中每个元素, 检查 setB.has(elem)
console.log(common); // 输出: Set(2) { 3, 4 }
console.log(setA);   // 输出: Set(4) { 1, 2, 3, 4 } ← 原集合未变
```

**`union()` - 并集: 两个集合中所有不重复的元素**

```javascript
const frontend = new Set(["html", "css", "js"]);
const backend = new Set(["js", "python", "sql"]);

// union() 合并两个集合, 自动去重
const fullStack = frontend.union(backend);
// "js" 在两个集合中都存在, 但结果集中只有一个
console.log(fullStack);
// 输出: Set(5) { "html", "css", "js", "python", "sql" }
```

**`difference()` - 差集: 在 A 中但不在 B 中的元素**

```javascript
const allUsers = new Set(["alice", "bob", "charlie", "dave"]);
const premiumUsers = new Set(["bob", "dave"]);

// difference() 返回在 A 中但不在 B 中的元素
const freeUsers = allUsers.difference(premiumUsers);
// 运算逻辑: 遍历 allUsers, 过滤掉 premiumUsers 中存在的
console.log(freeUsers); // 输出: Set(2) { "alice", "charlie" }

// 注意: 差集不满足交换律, A.difference(B) ≠ B.difference(A)
const premiumOnly = premiumUsers.difference(allUsers);
console.log(premiumOnly); // 输出: Set(0) {} ← premiumUsers 是 allUsers 的子集
```

**`symmetricDifference()` - 对称差集: 只在其中一个集合中存在的元素**

```javascript
const monday = new Set(["alice", "bob", "charlie"]);
const tuesday = new Set(["bob", "dave", "eve"]);

// symmetricDifference() = union(A, B) - intersection(A, B)
// 即: 只在 monday 或只在 tuesday 出勤 (两天都来的 "bob" 不算)
const uniqueAttendees = monday.symmetricDifference(tuesday);
console.log(uniqueAttendees);
// 输出: Set(4) { "alice", "charlie", "dave", "eve" }
// "bob" 两天都有, 因此被排除
```

**`isSubsetOf()` - 子集判断**

```javascript
const evens = new Set([2, 4, 6, 8, 10]);
const smallEvens = new Set([2, 4]);
const primes = new Set([2, 3, 5, 7]);

// isSubsetOf() 判断调用者的每个元素是否都在参数集合中
console.log(smallEvens.isSubsetOf(evens)); // 输出: true (2, 4 都在 evens 中)
console.log(primes.isSubsetOf(evens));     // 输出: false (3, 5, 7 不在 evens 中)
console.log(evens.isSubsetOf(evens));      // 输出: true (集合是自身的子集)

// 相关方法: isSupersetOf() (超集) 和 isDisjointFrom() (不相交)
console.log(evens.isSupersetOf(smallEvens)); // 输出: true
console.log(evens.isDisjointFrom(primes));   // 输出: false (2 是公共元素)
```

### 3.4 实战应用: 数组与 Set 的转换

```javascript
// ★ 最优雅的数组去重方案: Array → Set → Array
const rawData = [1, 2, 2, 3, 4, 4, 4, 5];

// 步骤 1: 传入数组, 利用 Set 自动去重
const uniqueSet = new Set(rawData);
// uniqueSet 内存: Set { 1, 2, 3, 4, 5 }

// 步骤 2: 使用展开运算符 (...) 将 Set 转回数组 (利用可迭代协议)
const uniqueArray = [...uniqueSet];
console.log(uniqueArray); // 输出: [1, 2, 3, 4, 5]

// 也可以用 Array.from()
const uniqueArray2 = Array.from(uniqueSet);
console.log(uniqueArray2); // 输出: [1, 2, 3, 4, 5]

// 一行写法 (生产代码常见模式):
const deduplicated = [...new Set([1, 2, 2, 3, 4, 4])];
console.log(deduplicated); // 输出: [1, 2, 3, 4]

// 字符串去重 (利用字符串的可迭代性)
const str = "abracadabra";
const uniqueChars = [...new Set(str)]; // 字符串 → 字符 Set → 字符数组
console.log(uniqueChars.join("")); // 输出: "abrcd" (保持首次出现顺序)
```

---

## 4. 引用类型的深浅之争

### 4.1 浅拷贝 (Shallow Copy) 及其陷阱

浅拷贝创建一个新数组, 但**只复制一层**: 对于基本值, 复制值本身; 对于嵌套的对象/数组, **只复制引用地址**。

```
浅拷贝的内存模型:

原始数组 original:
栈: original → 0x1000
堆 (0x1000): [ 1, 2, { name: "Alice" } ]
                          ↓
                       0x2000 (嵌套对象的地址)

浅拷贝后 copy:
栈: copy → 0x3000 (新地址!)
堆 (0x3000): [ 1, 2, { name: "Alice" } ]
                          ↓
                       0x2000 (同一个嵌套对象的地址! ← 陷阱所在)
```

**展开运算符 `...` 的浅拷贝局限**

```javascript
const original = [1, 2, { name: "Alice", scores: [90, 85] }];

// 使用展开运算符创建浅拷贝
const shallowCopy = [...original];

// 验证: 顶层是新数组 (引用不同)
console.log(original === shallowCopy); // 输出: false ← 不同数组对象

// 修改浅拷贝的基本值: 不影响原数组
shallowCopy[0] = 999;
console.log(original[0]);   // 输出: 1 ← 未受影响 (基本值是独立副本)
console.log(shallowCopy[0]); // 输出: 999

// ⚠ 修改浅拷贝中嵌套对象的属性: 原数组也会被影响!
// shallowCopy[2] 和 original[2] 指向堆中同一个对象 (0x2000)
shallowCopy[2].name = "Bob";
console.log(original[2].name);    // 输出: "Bob" ← 被意外修改了!
console.log(shallowCopy[2].name); // 输出: "Bob"

// 修改嵌套数组同理
shallowCopy[2].scores.push(95);
console.log(original[2].scores); // 输出: [90, 85, 95] ← 原数组也被修改!
```

**`Array.from()` 同样是浅拷贝**

```javascript
const matrix = [[1, 2], [3, 4]];
const copiedMatrix = Array.from(matrix); // 浅拷贝

copiedMatrix[0].push(99); // 修改第一个嵌套数组
console.log(matrix[0]); // 输出: [1, 2, 99] ← 原矩阵被修改!
```

### 4.2 深拷贝 (Deep Copy): `structuredClone()` 现代标准

`structuredClone()` 是 2022 年引入 Web 标准的原生深拷贝方法, 递归地克隆整个对象结构。

```
深拷贝的内存模型:

原始数组 original (0x1000):
└── 嵌套对象 (0x2000): { name: "Alice" }

深拷贝 deepCopy (0x3000):
└── 克隆的嵌套对象 (0x4000): { name: "Alice" } ← 全新的对象!

original 和 deepCopy 之间没有任何共享的内存地址
```

```javascript
const original = [1, 2, { name: "Alice", scores: [90, 85], createdAt: new Date() }];

// ✅ 使用 structuredClone() 进行真正的深拷贝
const deepCopy = structuredClone(original);

// 修改深拷贝中嵌套对象的属性
deepCopy[2].name = "Bob";
deepCopy[2].scores.push(999);

// 原数组完全不受影响
console.log(original[2].name);   // 输出: "Alice" ← 安全!
console.log(original[2].scores); // 输出: [90, 85] ← 安全!

// structuredClone 正确处理特殊类型 (Date 对象)
console.log(deepCopy[2].createdAt instanceof Date); // 输出: true ← Date 被正确克隆
```

**`structuredClone()` 对比 `JSON.parse(JSON.stringify())` 的优势**

```javascript
const complexData = {
  date: new Date("2025-01-01"),    // Date 对象
  undef: undefined,                 // undefined 值
  func: () => "hello",             // 函数
  regex: /pattern/gi,              // 正则表达式
  map: new Map([["key", "val"]]),  // Map 对象
  set: new Set([1, 2, 3]),         // Set 对象
};

// ❌ JSON 方案的缺陷:
const jsonCopy = JSON.parse(JSON.stringify(complexData));
// Date → 字符串 (丢失类型): "2025-01-01T00:00:00.000Z"
// undefined → 丢失 (JSON 不支持 undefined)
// function → 丢失 (JSON 不支持函数)
// RegExp → 变成空对象 {}
// Map/Set → 变成空对象 {}
console.log(jsonCopy.date instanceof Date); // 输出: false ← 变成了字符串!
console.log("undef" in jsonCopy);           // 输出: false ← 丢失!
console.log(jsonCopy.map);                  // 输出: {} ← 变成空对象!

// ✅ structuredClone 的正确处理:
const cloned = structuredClone(complexData);
console.log(cloned.date instanceof Date); // 输出: true ← 正确保留 Date 类型
console.log(cloned.set instanceof Set);   // 输出: true ← 正确保留 Set 类型
// Note: structuredClone 不支持克隆函数, 包含函数的对象会抛出 DataCloneError
```

| 特性 | `structuredClone()` | `JSON.parse(JSON.stringify())` |
|---|---|---|
| `Date` 对象 | ✅ 保留类型 | ❌ 转为字符串 |
| `undefined` | ✅ 保留 | ❌ 丢失 |
| `NaN` / `Infinity` | ✅ 保留 | ❌ 转为 `null` |
| `Map` / `Set` | ✅ 保留 | ❌ 转为 `{}` |
| `RegExp` | ✅ 保留 | ❌ 转为 `{}` |
| 循环引用 | ✅ 正确处理 | ❌ 抛出错误 |
| 函数 | ❌ 抛出错误 | ❌ 丢失 |
| 性能 | 较好 (原生实现) | 较差 (序列化/反序列化) |

---

## 5. 数据操作风格建议: 拥抱不可变性

### 5.1 不可变性 (Immutability) 原则

**核心原则**: 永远不直接修改你接收到的数据, 而是创建并返回新的数据副本。

```javascript
// ❌ 反模式: 破坏性操作
function sortAndProcess(data) {
  data.sort((a, b) => a - b); // 修改了传入的原数组! 调用方无法预知
  return data[0];
}

const myData = [3, 1, 2];
const result = sortAndProcess(myData);
console.log(myData); // 输出: [1, 2, 3] ← 调用方的数据被意外修改!

// ✅ 正确模式: 非破坏性操作
function sortAndProcessSafe(data) {
  const sorted = data.toSorted((a, b) => a - b); // 不修改原数组
  return sorted[0];
}

const myData2 = [3, 1, 2];
const result2 = sortAndProcessSafe(myData2);
console.log(myData2); // 输出: [3, 1, 2] ← 原数组完好
console.log(result2); // 输出: 1 ← 最小值
```

### 5.2 展开运算符 `...` 的多种用法

```javascript
// 用法 1: 数组合并 (替代 concat)
const arr1 = [1, 2, 3];
const arr2 = [4, 5, 6];
const merged = [...arr1, ...arr2]; // 创建包含所有元素的新数组
console.log(merged); // 输出: [1, 2, 3, 4, 5, 6]

// 在合并时插入元素
const withMiddle = [...arr1, 99, ...arr2]; // 在两个数组中间插入 99
console.log(withMiddle); // 输出: [1, 2, 3, 99, 4, 5, 6]

// 用法 2: 浅拷贝数组
const original = [10, 20, 30];
const copy = [...original]; // 创建顶层副本
copy.push(40);
console.log(original); // 输出: [10, 20, 30] ← 未受影响

// 用法 3: 字符串转字符数组 (利用字符串的可迭代性)
const greeting = "Hello";
const charArray = [...greeting];
console.log(charArray); // 输出: ["H", "e", "l", "l", "o"]

// 优势: 正确处理 Unicode 字符 (包括 Emoji)
const emoji = "😀🎉";
const emojiChars = [...emoji]; // 正确将 Emoji 作为单个字符处理
console.log(emojiChars);          // 输出: ["😀", "🎉"] ← 正确!
console.log(emojiChars.length);   // 输出: 2

// 对比: 使用 split("") 处理 Emoji 时会出错
const wrongSplit = emoji.split("");
console.log(wrongSplit.length); // 输出: 4 ← 错误! Emoji 被拆成了代理对

// 用法 4: 对象浅合并 (注意: 后者属性覆盖前者)
const defaultConfig = { theme: "light", lang: "en", fontSize: 14 };
const userConfig = { theme: "dark", fontSize: 16 };
const finalConfig = { ...defaultConfig, ...userConfig };
// 合并逻辑: 先展开 defaultConfig, 再展开 userConfig 覆盖同名属性
console.log(finalConfig);
// 输出: { theme: "dark", lang: "en", fontSize: 16 }
// "theme" 和 "fontSize" 被 userConfig 的值覆盖, "lang" 保留默认值
```

---

## 6. 附录: 数据结构大作战

### 6.1 快速查询表: Array vs. Set 效率对比

| 操作 | `Array` 时间复杂度 | `Set` 时间复杂度 | 说明 |
|---|---|---|---|
| 末尾添加 | $O(1)$ (均摊) | $O(1)$ | Array 的 `push`, Set 的 `add` |
| 头部添加 | $O(n)$ | $O(1)$ | Array 需要移动所有元素 |
| 按索引访问 | $O(1)$ | ❌ 不支持 | Set 无索引概念 |
| 搜索/查找 | $O(n)$ | $O(1)$ | Array `includes()` vs Set `has()` |
| 删除指定元素 | $O(n)$ | $O(1)$ | Array 需要遍历找到再 splice |
| 删除末尾 | $O(1)$ | ❌ 不支持 | Set 无"末尾"概念 |
| 获取大小 | $O(1)$ | $O(1)$ | `length` vs `size` |

### 6.2 对比表: Array vs. Set 特性差异

| 特性 | `Array` | `Set` |
|---|---|---|
| **元素唯一性** | ❌ 允许重复 | ✅ 自动去重 |
| **元素顺序** | ✅ 有序 (插入顺序) | ✅ 有序 (插入顺序) |
| **元素访问** | 索引访问 `arr[i]` | 仅 `has()` 查询, 无索引 |
| **搜索效率** | $O(n)$ | $O(1)$ |
| **适用场景** | 有序序列, 需要索引, 允许重复 | 唯一值集合, 高频 has() 查询, 集合运算 |
| **遍历** | `for...of`, `forEach`, `entries()` | `for...of`, `forEach` |
| **互转** | `new Set(arr)` | `[...set]` 或 `Array.from(set)` |
| **ES2025 集合运算** | ❌ 需手动实现 | ✅ `intersection()` 等原生支持 |

**适用场景决策指南**:
- 需要**按位置访问**数据? → `Array`
- 数据可能**重复**但你需要唯一值? → `Set`
- 需要**高频判断某值是否存在** (`has()`)? → `Set` (性能显著优于 `Array.includes()`)
- 需要执行**交集、并集**等集合运算? → `Set`
- 数据是**有序列表**且需要复杂变换 (`map`, `filter`, `reduce`)? → `Array`

### 6.3 方法速查表: 本章所有方法汇总

#### 数组方法

| 方法名 | 改变原数组? | 返回值类型 | 功能简述 |
|---|---|---|---|
| `push(...items)` | ✅ 是 | `number` (新 length) | 末尾添加一或多个元素 |
| `pop()` | ✅ 是 | 被删元素 / `undefined` | 移除并返回末尾元素 |
| `shift()` | ✅ 是 | 被删元素 / `undefined` | 移除并返回头部元素 |
| `unshift(...items)` | ✅ 是 | `number` (新 length) | 头部添加一或多个元素 |
| `splice(start, del, ...items)` | ✅ 是 | `Array` (被删元素) | 万能增删改 |
| `sort(compareFn?)` | ✅ 是 | 原数组 | 原地排序 |
| `indexOf(val, from?)` | ❌ 否 | `number` (-1 表示未找到) | 查找基本值的第一个索引 |
| `includes(val, from?)` | ❌ 否 | `boolean` | 检查值是否存在 |
| `find(predicate)` | ❌ 否 | 元素 / `undefined` | 返回第一个匹配的元素 |
| `findIndex(predicate)` | ❌ 否 | `number` (-1 表示未找到) | 返回第一个匹配的索引 |
| `findLastIndex(predicate)` | ❌ 否 | `number` (-1 表示未找到) | 从末尾反向查找索引 (ES2023) |
| `forEach(callback)` | ❌ 否 | `undefined` | 声明式遍历, 执行副作用 |
| `entries()` | ❌ 否 | `Iterator<[number, T]>` | 返回 [index, value] 迭代器 |
| `toSorted(compareFn?)` | ❌ 否 | 新 `Array` | 非破坏性排序 (ES2023) |
| `toReversed()` | ❌ 否 | 新 `Array` | 非破坏性反转 (ES2023) |
| `toSpliced(start, del, ...items)` | ❌ 否 | 新 `Array` | 非破坏性增删改 (ES2023) |
| `with(index, value)` | ❌ 否 | 新 `Array` | 非破坏性单元素替换 (ES2023) |
| `Array.from(iterable, mapFn?)` | - | 新 `Array` | 从可迭代/类数组对象创建数组 |
| `Array.of(...items)` | - | 新 `Array` | 从参数创建数组 (无歧义) |

#### Set 方法与属性

| 方法/属性 | 改变原 Set? | 返回值类型 | 功能简述 |
|---|---|---|---|
| `add(value)` | ✅ 是 | `Set` 本身 | 添加元素 (支持链式) |
| `delete(value)` | ✅ 是 | `boolean` | 删除指定元素 |
| `has(value)` | ❌ 否 | `boolean` | $O(1)$ 查询元素是否存在 |
| `clear()` | ✅ 是 | `undefined` | 清空所有元素 |
| `size` | - | `number` | 元素数量 (属性, 非方法) |
| `forEach(callback)` | ❌ 否 | `undefined` | 遍历所有元素 |
| `intersection(other)` | ❌ 否 | 新 `Set` | 交集 (ES2025) |
| `union(other)` | ❌ 否 | 新 `Set` | 并集 (ES2025) |
| `difference(other)` | ❌ 否 | 新 `Set` | 差集 A \ B (ES2025) |
| `symmetricDifference(other)` | ❌ 否 | 新 `Set` | 对称差集 (ES2025) |
| `isSubsetOf(other)` | ❌ 否 | `boolean` | 判断是否为子集 (ES2025) |
| `isSupersetOf(other)` | ❌ 否 | `boolean` | 判断是否为超集 (ES2025) |
| `isDisjointFrom(other)` | ❌ 否 | `boolean` | 判断是否不相交 (ES2025) |

#### 其他相关方法

| 方法 | 所属 | 功能简述 |
|---|---|---|
| `structuredClone(value)` | 全局函数 | 深拷贝任意可序列化值 |
| `Array.isArray(value)` | `Array` 静态方法 | 判断值是否为真实数组 |

---

> **章节总结**: 本章从内存模型出发, 系统讲解了 `Array` 的索引机制、现代遍历方式和 ES2025 非破坏性操作; 深入剖析了 `Set` 的哈希原理和全新集合运算 API; 并通过内存图解揭示了浅拷贝的陷阱与 `structuredClone()` 的解决之道。核心理念: **理解数据的内存模型, 拥抱不可变性编程风格。**
