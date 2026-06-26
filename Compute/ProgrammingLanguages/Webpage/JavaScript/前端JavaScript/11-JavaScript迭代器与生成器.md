# 第十一章: JavaScript 迭代器与生成器

---

## 目录

1. [迭代协议的规范定义与心智模型](#1-迭代协议的规范定义与心智模型)
2. [生成器(Generator)的底层执行与内存模型](#2-生成器(Generator)的底层执行与内存模型)
3. [双向数据流与yield表达式的精密计算](#3-双向数据流与yield表达式的精密计算)
4. [异步迭代(Async Iterator)与工业级数据流控制](#4-异步迭代(Async Iterator)与工业级数据流控制)
5. [附录](#5-附录)

---

## 1. 迭代协议的规范定义与心智模型

### 1.1 工业设计初衷

在 ES6 之前, JavaScript 的数据消费方式是高度碎片化的。遍历 `Array` 依赖数字下标的 `for` 循环, 遍历 `Object` 依赖 `for...in`(其行为充满陷阱, 会枚举原型链属性), 而 `Map`、`Set` 这类集合结构彼时根本不存在标准遍历语义。这种状态意味着任何试图消费任意数据结构的抽象函数(如 `flatten`、`zip`)都必须在内部做类型判断, 产生了大量不可组合的特定实现。

问题的本质在于: **数据的物理存储拓扑与数据的逻辑消费行为之间没有被解耦**。

以线性结构(`Array`, 链表)与非线性结构(`Set`, `Map`, `Tree`)并存的现代开发为例:

- `Array` 的物理布局是连续内存块, 用整数偏移量寻址。
- `Map` 的物理布局是哈希表或红黑树, 没有"下一个"的天然语义。
- 自定义链表节点通过 `.next` 指针串联, 遍历逻辑完全封装在结构内部。

ES6 引入统一迭代接口的核心动机是: **通过一套最小化的协议契约, 将"我知道如何访问下一个元素"的能力从数据结构中解耦出来, 以一个标准化的接口暴露给任意消费者**。任何数据结构只要实现该协议, 就能被 `for...of`、扩展运算符 `...`、解构赋值、`Promise.all()` 等所有原生消费机制统一接纳, 实现真正意义上的多态消费。

---

### 1.2 可迭代协议(Iterable Protocol)的严密解构

根据 ECMA-262 规范, 一个对象若要被称为 **可迭代对象(Iterable)**, 必须满足以下条件:

> 该对象自身, 或其原型链上的某个对象, 必须部署一个键名为 `[Symbol.iterator]` 的方法。

`Symbol.iterator` 是一个 **众所周知的 Symbol(Well-Known Symbol)**, 规范用它作为一个不会与任意字符串键名冲突的全局协议入口。

**调用契约**: 当该方法被无参调用时, 必须返回一个符合**迭代器协议**的对象。它可以是一个普通对象(Plain Object), 也可以是一个规范意义上的"异质对象(Exotic Object)"(如生成器对象), 但必须持有一个 `next` 方法。

```javascript
// 一个最小化的自定义可迭代对象
const range = {
  from: 1,
  to: 3,

  // 部署 [Symbol.iterator] 方法, 使该对象满足可迭代协议
  [Symbol.iterator]() {
    let current = this.from;
    const last = this.to;

    // 返回一个满足迭代器协议的对象
    return {
      next() {
        // 当 current <= last 时, 序列尚未耗尽
        if (current <= last) {
          return { value: current++, done: false };
        }
        // 序列耗尽, done 置为 true, value 语义上为 undefined
        return { value: undefined, done: true };
      }
    };
  }
};

// for...of 引擎在内部调用 range[Symbol.iterator]() 获取迭代器, 再驱动 next()
for (const n of range) {
  console.log(n); // 依次输出: 1, 2, 3
}
```

**Note**: *`Array.prototype[Symbol.iterator]`、`String.prototype[Symbol.iterator]`、`Map.prototype[Symbol.iterator]` 等均是规范内置的可迭代协议实现。*

---

### 1.3 迭代器协议(Iterator Protocol)的返回值契约

迭代器协议要求对象持有一个 `next()` 方法, 每次调用该方法必须返回一个 **IteratorResult 对象**。

**IteratorResult 的物理结构**:

```
{
  value: any,
  done: boolean
}
```

**`done` 与 `value` 的语义矩阵**:

| `done` | `value` 的语义 |
|--------|----------------|
| `false` | 序列当前产出值, 可以是任意类型, 包括 `undefined` |
| `true` | 可选的"终结返回值", 通常由生成器函数的 `return` 语句提供; 若省略则规范默认补全为 `undefined` |

**关键细节**: 当 `done: true` 时, `value` 所携带的值**不会**被 `for...of` 循环消费。它只在显式调用 `iterator.next()` 的场合可读。这是一个高频认知盲区:

```javascript
function* gen() {
  yield 1;
  return 99; // 这是终结返回值
}

const it = gen();

console.log(it.next()); // { value: 1, done: false }
console.log(it.next()); // { value: 99, done: true }  ← 手动调用可见
console.log(it.next()); // { value: undefined, done: true } ← 状态已 completed, value 恒为 undefined

// for...of 会忽略 done: true 时的 value
for (const v of gen()) {
  console.log(v); // 只输出: 1, 不输出 99
}
```

---

### 1.4 双向生命周期管理: 提前终止机制

迭代器协议定义了两个**可选方法**: `return(value)` 和 `throw(exception)`。它们构成了迭代器的"提前终止协议", 是生产环境资源管理的关键钩子, 也是学习者极易遗漏的重难点。

#### 1.4.1 `return(value)` — 正常提前终止

当消费者通过以下方式**正常中断**迭代时, JS 引擎会检测迭代器对象是否部署了 `return()` 方法, 如果部署了, 则隐式调用它:

- `for...of` 循环中执行 `break`
- `for...of` 循环中执行 `return`(在函数体内)
- `for...of` 循环中执行 `throw` 并被外部 `catch` 处理

#### 1.4.2 `throw(exception)` — 异常注入

允许消费者向迭代器内部注入一个异常, 使迭代器在其内部处理该错误(主要用于生成器, 详见第 3 节)。

#### 1.4.3 工业场景: 文件流迭代器的资源释放

考虑以下场景: 我们用自定义迭代器封装一个大文件的逐行读取, 并在满足条件时 `break`。若不处理 `return()`, 文件描述符(fd)将永远泄漏。

```javascript
// 模拟底层文件描述符资源
class FileDescriptor {
  constructor(path) {
    this.path = path;
    this.closed = false;
    this.lines = ['line1', 'line2', 'line3', 'line4', 'line5'];
    this.cursor = 0;
    console.log(`[fd] opened: ${path}`);
  }

  readLine() {
    // 模拟逐行读取
    return this.cursor < this.lines.length
      ? this.lines[this.cursor++]
      : null;
  }

  close() {
    // 释放底层 IO 资源
    this.closed = true;
    console.log(`[fd] closed: ${this.path}`);
  }
}

// 将文件描述符封装为可迭代对象
function createFileIterator(path) {
  const fd = new FileDescriptor(path);

  return {
    [Symbol.iterator]() {
      return {
        next() {
          const line = fd.readLine();
          if (line !== null) {
            return { value: line, done: false };
          }
          // 文件自然读完时, 同样需要关闭资源
          fd.close();
          return { value: undefined, done: true };
        },

        // 提前终止钩子: 引擎在 break/return/throw 时隐式调用此方法
        return(value) {
          if (!fd.closed) {
            // 无论消费者因何中断, 底层资源必须被释放
            fd.close();
          }
          // 规范要求 return() 必须返回一个 IteratorResult 对象
          return { value, done: true };
        }
      };
    }
  };
}

const fileIter = createFileIterator('/var/log/access.log');

for (const line of fileIter) {
  console.log(`Processing: ${line}`);

  if (line === 'line2') {
    // 触发 break: 引擎检测到迭代器有 return() 方法, 隐式调用它
    // 输出: [fd] closed: /var/log/access.log
    break;
  }
}
// 文件描述符已在 break 时被安全关闭, 无资源泄漏
```

**引擎内部的调用链路推导**:

```
for...of 遭遇 break
  ↓
ECMA-262 § IteratorClose(iteratorRecord, normalCompletion)
  ↓
检查 iterator.return 是否为 callable
  ↓
  是 → Call(iterator.return, iterator, [undefined])
  ↓
  执行用户提供的资源释放逻辑 (fd.close())
  ↓
  返回 { value: undefined, done: true }
  ↓
for...of 循环正式终止
```

**Note**: *在严格模式下, 若 `return()` 方法返回的不是对象类型, 引擎将抛出 `TypeError`。这是规范的强制约束。*

---

## 2. 生成器(Generator)的底层执行与内存模型

### 2.1 协作式多任务(Coroutine)的流派引入

JavaScript 引擎遵循 **Run-to-completion** 模型: 一个函数一旦开始执行, 在它返回之前, 没有任何外部代码可以介入。这是单线程事件循环安全性的基础保障。

生成器(Generator)打破了这一铁律, 但方式是**协作式的(Cooperative)**, 而非**抢占式的(Preemptive)**。

生成器是 JavaScript 对**协程(Coroutine)**的一种受限实现:

- **完整协程**: 可在任意代码点挂起, 如 Go 的 goroutine。
- **半协程(Semi-coroutine)/ 生成器**: 只能在 `yield` 表达式处挂起, 控制权交还其**直接调用者**, 而非任意目标。

这意味着, 生成器函数拥有一个**独立的、可持久化的执行上下文**, 它不随函数调用的结束而销毁, 而是在 `yield` 时被冻结、在 `next()` 时被复苏。

---

### 2.2 生成器对象的内部槽位与状态机机理

调用一个生成器函数 `function* f() {}` 时, 引擎**不会执行函数体**, 而是创建并返回一个**生成器对象(Generator Object)**。该对象在规范中持有以下核心内部槽位:

| 内部槽位 | 类型 | 描述 |
|----------|------|------|
| `[[GeneratorState]]` | Enum | 状态机当前状态 |
| `[[GeneratorContext]]` | ExecutionContext | 被冻结的执行上下文, 含作用域链、PC 指针、局部变量 |
| `[[GeneratorBrand]]` | String / undefined | 用于 `instanceof` 判断 |

**`[[GeneratorState]]` 的四态转换**:

```
             调用生成器函数
                  ↓
         ┌─────────────────┐
         │  suspendedStart │  ← 对象已创建, 首行代码尚未执行
         └────────┬────────┘
                  │ 首次 next() 调用
                  ↓
         ┌─────────────────┐
         │    executing    │  ← 协程占有 CPU, 正在运行
         └────────┬────────┘
         ┌────────┴────────┐
         │遇到 yield        │ 遇到 return 或函数末尾
         ↓                 ↓
┌────────────────┐  ┌──────────────┐
│ suspendedYield │  │  completed   │  ← 状态彻底固化, 再调 next() 恒返回 { value: undefined, done: true }
└───────┬────────┘  └──────────────┘
        │ 再次 next() / throw() / return()
        └──────────────────┘(循环回 executing)
```

---

### 2.3 V8 引擎视角下的堆栈重构与激活记录

这是理解生成器性能特性与内存行为的核心。

**传统函数的执行上下文生命周期**:

```
调用栈 (ECS - Execution Context Stack)

  ┌─────────────────────────────┐
  │   foo() 的执行上下文         │  ← foo 执行时压栈
  │   - 词法环境 (LexicalEnv)   │
  │   - 变量环境 (VariableEnv)  │
  │   - 外部引用链               │
  └─────────────────────────────┘
  │   全局执行上下文             │
  └─────────────────────────────┘

  foo() 返回 → 立即弹栈 → GC 可回收其作用域链
```

**生成器函数的 `yield` 挂起: 内存乾坤大挪移**:

```
阶段 1: 生成器进入 executing 状态 (gen.next() 被调用)

  调用栈 (ECS)                          堆内存 (Heap)
  ┌──────────────────────────────┐      ┌─────────────────────────────┐
  │  gen* 的执行上下文            │      │  生成器对象 gen              │
  │  - LexicalEnv { x: 5 }      │      │  [[GeneratorState]]: executing│
  │  - PC 指针: 指向当前字节码位置 │      │  [[GeneratorContext]]: null  │
  │  - 虚拟寄存器: 暂存中间值      │      └─────────────────────────────┘
  └──────────────────────────────┘
  │  caller 的执行上下文          │
  └──────────────────────────────┘


阶段 2: 遭遇 yield expr — V8 执行上下文迁移

  调用栈 (ECS)                          堆内存 (Heap)
  ┌──────────────────────────────┐      ┌──────────────────────────────────┐
  │  (gen* 的执行上下文已弹出)    │      │  生成器对象 gen                  │
  └──────────────────────────────┘      │  [[GeneratorState]]: suspendedYield│
  │  caller 的执行上下文          │      │  [[GeneratorContext]]: {          │
  │  (接收到 yield 的抛出值)      │      │    LexicalEnv: { x: 5 },         │
  └──────────────────────────────┘      │    PC: 指向 yield 下一条字节码,   │
                                        │    Regs: { r0: <暂存值>, ... }   │
                                        │  }                               │
                                        └──────────────────────────────────┘
  ↑ gen* 的执行上下文从栈顶弹出, 但未销毁, 而是序列化并持久化绑定至堆上的生成器对象内部。
  ↑ GC 无法回收该上下文, 因为生成器对象持有对它的强引用。


阶段 3: gen.next() 再次驱动 — 上下文复苏

  调用栈 (ECS)                          堆内存 (Heap)
  ┌──────────────────────────────┐      ┌──────────────────────────────────┐
  │  gen* 的执行上下文 (复原)     │  ←── │  生成器对象 gen                  │
  │  - LexicalEnv: { x: 5 }     │      │  [[GeneratorState]]: executing   │
  │  - PC: 从 yield 下一条继续   │      │  [[GeneratorContext]]: 已读取并清空│
  │  - 寄存器值: 完整还原         │      └──────────────────────────────────┘
  └──────────────────────────────┘
  │  caller 的执行上下文          │
  └──────────────────────────────┘
  ↑ V8 从堆上读取冻结的 [[GeneratorContext]], 将其重新压入 ECS 顶部。
  ↑ 恢复 PC 指针至暂停字节码的下一位置, 控制流从此处无缝继续。
```

**内存影响**: 生成器对象只要未到达 `completed` 状态, 其 `[[GeneratorContext]]` 持有的作用域链就会阻止 GC 回收相关变量, 即使生成器当前处于 `suspendedYield`。这是使用生成器时需意识到的内存驻留特征。

---

## 3. 双向数据流与yield表达式的精密计算

### 3.1 求值双向性的心智转化

`yield` 是一个表达式(expression), 而非语句(statement)。理解它需要同时持有两个时间线视角:

| 视角 | 时机 | 行为 |
|------|------|------|
| 输出门(Output Gate)| `yield expr` 被引擎求值的瞬间 | 计算 `expr`, 将结果作为当次 `next()` 的返回值抛出给调用者; 函数在此处挂起 |
| 输入门(Input Gate)| 下一次 `next(val)` 被调用时 | `val` 成为整个 `yield expr` 这个表达式的**求值结果**, 代码继续执行 |

**第一次 `next()` 调用传入的值会被丢弃**, 因为此时还没有任何 `yield` 表达式在等待一个输入值。

---

### 3.2 严格的逐行时序演算

```javascript
function* pipeline() {
  // 目标语句: let a = 10 + (yield (20 + (yield 30)));
  // 我们将其拆解为多行等价写法, 以便追踪每个子表达式
  const innerYieldValue = yield 30;           // 第一个 yield 点
  const outerYieldValue = yield 20 + innerYieldValue; // 第二个 yield 点
  const a = 10 + outerYieldValue;             // a 在此处才被赋值
  return a;
}

const gen = pipeline();
```

**第 0 步: `gen = pipeline()`**

- 引擎创建生成器对象, `[[GeneratorState]]` = `suspendedStart`。
- **函数体一行代码都未执行**。作用域内: `{ innerYieldValue: <TDZ>, outerYieldValue: <TDZ>, a: <TDZ> }`

---

**第 1 步: `gen.next()`** (传入的参数无意义, 将被丢弃)

```
执行流启动 → [[GeneratorState]] = executing

代码执行至: yield 30

  1. 引擎求值 yield 右侧的表达式: 30
  2. 将 30 作为本次 next() 的返回值准备抛出
  3. 挂起: [[GeneratorState]] = suspendedYield
  4. PC 指针冻结在 "yield 30" 节点

返回给调用者: { value: 30, done: false }

局部作用域瞬时状态:
  innerYieldValue: <未赋值, 正在等待 yield 表达式的求值结果>
  outerYieldValue: <TDZ>
  a:               <TDZ>
```

---

**第 2 步: `gen.next(100)`** (传入值 100)

```
[[GeneratorState]] = executing (从 PC 处恢复)

恢复点: "yield 30" 这一表达式需要产生一个值, 以完成 innerYieldValue 的赋值

  1. next(100) 传入的 100 被作为 "yield 30" 整个表达式的求值结果
  2. innerYieldValue = 100  ← innerYieldValue 在此刻正式被赋值

代码继续执行至: yield (20 + innerYieldValue)
  即: yield (20 + 100)  → yield 120

  1. 引擎求值 yield 右侧: 20 + 100 = 120
  2. 将 120 作为本次 next() 的返回值准备抛出
  3. 挂起: [[GeneratorState]] = suspendedYield
  4. PC 指针冻结在 "yield 120" 节点

返回给调用者: { value: 120, done: false }

局部作用域瞬时状态:
  innerYieldValue: 100     ← 已赋值
  outerYieldValue: <未赋值, 正在等待下一次 next() 的传入值>
  a:               <TDZ>
```

---

**第 3 步: `gen.next(200)`** (传入值 200)

```
[[GeneratorState]] = executing (从 PC 处恢复)

恢复点: "yield 120" 这一表达式需要产生一个值, 以完成 outerYieldValue 的赋值

  1. next(200) 传入的 200 成为 "yield (20 + innerYieldValue)" 整个表达式的求值结果
  2. outerYieldValue = 200  ← outerYieldValue 在此刻正式被赋值

代码继续执行:
  a = 10 + outerYieldValue
  a = 10 + 200
  a = 210  ← a 在此刻才被赋值

  遇到 return a, 即 return 210
  [[GeneratorState]] = completed

返回给调用者: { value: 210, done: true }

局部作用域最终状态:
  innerYieldValue: 100
  outerYieldValue: 200
  a:               210
```

**时序总表**:

| 调用 | 传入 | 返回 `value` | `done` | `a` 的状态 |
|------|------|-------------|--------|-----------|
| `next()` | — (丢弃) | `30` | `false` | TDZ |
| `next(100)` | `100` → `innerYieldValue` | `120` | `false` | TDZ |
| `next(200)` | `200` → `outerYieldValue` | `210` | `true` | `210` |

---

### 3.3 委托生成器(`yield*`)的规范级解包

`yield*` 不是简单的"遍历并 yield 每个值"的语法糖。根据 ECMA-262 规范, `yield* expr` 是一个完整的委托协议, 其伪代码算法(简化版)如下:

```
// yield* expr 的规范等价逻辑
let iterable = expr;
let iterator = GetIterator(iterable);    // 获取子迭代器
let received = NormalCompletion(undefined);

while (true) {
  if (received.type === "normal") {
    // 将外部 next(val) 的传入值透传给子迭代器
    let result = IteratorNext(iterator, received.value);
    if (result.done === true) {
      // 子迭代器完成: 其 value 作为 yield* 表达式的返回值留在父函数内
      return result.value;   // 这是 yield* 表达式自身的求值结果
    }
    // 子迭代器尚未完成: 将子迭代器产出的值向上抛给父函数的调用者
    received = yield result.value;
  } else if (received.type === "throw") {
    // 将外部 throw(err) 透传给子迭代器的 throw() 方法
    let throwMethod = iterator.throw;
    if (throwMethod !== undefined) {
      received = throwMethod.call(iterator, received.value);
    } else {
      // 子迭代器不支持 throw, 关闭它并重新抛出异常
      IteratorClose(iterator);
      throw received.value;
    }
  } else {  // return
    IteratorClose(iterator);
    return received.value;
  }
}
```

**核心特性拆解**:

```javascript
function* inner() {
  const x = yield 'A'; // 接收外部传入的值
  yield 'B';
  return 'inner_done'; // 子生成器的终结值
}

function* outer() {
  // yield* 建立了一条通信隧道:
  //   外部 next(val) → 穿透 outer → 直接送达 inner 的 yield 处
  const result = yield* inner(); // result 接收 inner return 的值
  // result === 'inner_done'
  yield `outer_got: ${result}`;
}

const gen = outer();

console.log(gen.next());        // { value: 'A', done: false }
                                // outer 将控制权完全委托给 inner

console.log(gen.next('hello')); // { value: 'B', done: false }
                                // 'hello' 穿透 outer, 成为 inner 内 yield 'A' 的求值结果
                                // 即 inner 内的 x === 'hello'

console.log(gen.next());        // { value: 'outer_got: inner_done', done: false }
                                // inner return 'inner_done' → yield* 表达式求值为 'inner_done'
                                // result === 'inner_done', outer 继续执行到下一个 yield

console.log(gen.next());        // { value: undefined, done: true }
```

**`yield*` 与普通遍历的本质区别**:

| 维度 | `for...of` + `yield` | `yield*` |
|------|----------------------|----------|
| `next(val)` 传参 | 传参被父生成器的 yield 接收, 无法透传子迭代器 | 直接穿透送达子迭代器 |
| `throw(err)` 传播 | 父生成器处理, 子迭代器感知不到 | 透传至子迭代器的 `throw()` 方法 |
| 子迭代器 `return` 值 | 被 `for...of` 忽略 | 成为 `yield*` 表达式的求值结果, 可在父函数内参与运算 |
| 规范实现 | 语法糖循环 | 完整的双向委托隧道 |

---

## 4. 异步迭代(Async Iterator)与工业级数据流控制

### 4.1 从同步到异步的范式跃迁

同步迭代器的前提是: 每次调用 `next()` 时, 下一个值**可以立即、同步地**被获取。这在内存数据结构上成立。

但在以下场景中, 这一前提崩溃:

- 从磁盘逐块读取文件(IO 等待)
- 从网络接收数据帧(网络延迟)
- 轮询带分页的 REST API(多次 HTTP 往返)

我们无法让 `next()` 阻塞主线程等待 IO 完成。因此, 异步迭代协议将 `next()` 的返回值从 `IteratorResult` 提升为 `Promise<IteratorResult>`。

接入协议从 `[Symbol.iterator]` 变更为 `[Symbol.asyncIterator]`, 消费语法从 `for...of` 变更为 `for await...of`。

---

### 4.2 接口契约变更

```
同步迭代器:
  next() → { value: T, done: boolean }

异步迭代器:
  next() → Promise<{ value: T, done: boolean }>
           ^^^^^^^^
           返回的是一个 Pending 状态的 Promise
           该 Promise resolve 后才能读取 IteratorResult
```

---

### 4.3 `for await...of` 的幕后全景真相

`for await...of` 是以下逻辑的语法糖:

```javascript
// 原始 for await...of
async function consume(asyncIterable) {
  for await (const item of asyncIterable) {
    console.log(item);
  }
}

// 完全等价的手动展开版本
async function consumeManual(asyncIterable) {
  // 获取异步迭代器
  const asyncIterator = asyncIterable[Symbol.asyncIterator]();

  while (true) {
    let result;
    try {
      // 每次循环: 调用 next(), 得到一个 Promise
      // await 解包该 Promise, 等待其 resolve 为 IteratorResult
      result = await asyncIterator.next();
    } catch (err) {
      // next() 返回的 Promise 若 reject, 异常在此处被捕获
      // 等价于 for await...of 内部代码块抛出异常后的 catch 行为
      // 同时需要尝试调用 return() 关闭迭代器
      try {
        if (typeof asyncIterator.return === 'function') {
          await asyncIterator.return();
        }
      } catch (_) {
        // 忽略 return() 自身的异常
      }
      throw err;
    }

    // IteratorResult.done === true 时退出循环
    if (result.done) {
      break;
    }

    // 执行循环体逻辑
    try {
      console.log(result.value);
    } catch (bodyErr) {
      // 循环体内抛出的异常: 需关闭迭代器后重新抛出
      try {
        if (typeof asyncIterator.return === 'function') {
          await asyncIterator.return();
        }
      } catch (_) {}
      throw bodyErr;
    }
  }
}
```

---

### 4.4 异步生成器的生产级应用

#### 场景: 对带分页限制的后端 API 进行流式抓取

```javascript
// 模拟一个带分页限制的后端 API 调用
async function fetchPage(endpoint, page, pageSize) {
  // 在真实场景中, 这里是 fetch() 调用
  // 这里用本地数据模拟网络延迟
  await new Promise(r => setTimeout(r, 50)); // 模拟 50ms 网络延迟
  const total = 25; // 模拟总数据量
  const start = page * pageSize;
  if (start >= total) return { items: [], hasMore: false };
  const items = Array.from(
    { length: Math.min(pageSize, total - start) },
    (_, i) => ({ id: start + i, data: `record_${start + i}` })
  );
  return { items, hasMore: start + pageSize < total };
}

// 异步生成器: 将分页 API 封装为透明的流式数据源
async function* paginatedStream(endpoint, pageSize = 10) {
  let page = 0;

  while (true) {
    // await 等待 HTTP 请求完成, 不阻塞事件循环
    const { items, hasMore } = await fetchPage(endpoint, page, pageSize);

    // 用 yield* 将当前页的所有条目逐个向外产出
    // yield* 在此处遍历普通数组, 简洁委托给数组迭代器
    yield* items;

    if (!hasMore) {
      // 所有页均已消费完毕, 生成器自然终止
      return;
    }

    page++;
  }
}

// 消费侧: 使用方感知不到分页的存在, 数据呈现为一个连续流
async function processAllRecords() {
  for await (const record of paginatedStream('/api/records', 10)) {
    // 每条记录在 fetch 完成后立即被处理, 无需等待所有数据加载完毕
    console.log(`Processing: id=${record.id}, data=${record.data}`);
  }
}

processAllRecords();
```

---

### 4.5 异步生成器的内部任务队列机制(`[[AsyncGeneratorQueue]]`)

当外部代码在异步生成器尚未 resolve 前**连续并发调用多次 `next()`** 时, 引擎如何处理?

```javascript
async function* slowGen() {
  yield await new Promise(r => setTimeout(() => r(1), 100));
  yield await new Promise(r => setTimeout(() => r(2), 100));
  yield await new Promise(r => setTimeout(() => r(3), 100));
}

const gen = slowGen();

// 在生成器尚未产出任何值时, 连续发出 3 次请求
const p1 = gen.next(); // 请求立即入队
const p2 = gen.next(); // 请求立即入队
const p3 = gen.next(); // 请求立即入队

// 三个 Promise 将依次按顺序 resolve
Promise.all([p1, p2, p3]).then(results => {
  console.log(results);
  // [
  //   { value: 1, done: false },
  //   { value: 2, done: false },
  //   { value: 3, done: false }
  // ]
  // 三个结果严格按调用顺序返回, 不会乱序
});
```

**`[[AsyncGeneratorQueue]]` FIFO 机制推导**:

```
时刻 T=0:
  gen.next() #1 → 生成器进入 executing, 开始执行 await Promise(100ms)
                → 生成器挂起在 await, 状态变为 suspendedAwait(内部状态)
                → 返回一个 Pending 的外部 Promise P1

  gen.next() #2 → 生成器已在 executing/suspendedAwait
                → 请求 #2 被封装为 AsyncGeneratorRequest { promise: P2, ... }
                → 入队 [[AsyncGeneratorQueue]]: [Req#2]

  gen.next() #3 → 同上
                → 入队 [[AsyncGeneratorQueue]]: [Req#2, Req#3]

时刻 T=100ms:
  内部 Promise(100ms) resolve(1)
  → 生成器遇到 yield 1, 用 1 resolve P1
  → 生成器状态 → suspendedYield

  引擎检查 [[AsyncGeneratorQueue]], 队列非空
  → 取出队首 Req#2, 自动驱动 next() 恢复生成器
  → 生成器进入 executing, 开始执行第二个 await Promise(100ms)

时刻 T=200ms:
  → P2 以 { value: 2, done: false } resolve
  → 取出队首 Req#3, 继续驱动...

时刻 T=300ms:
  → P3 以 { value: 3, done: false } resolve
  → 队列清空
```

**保证**: 无论外部调用多快速, `[[AsyncGeneratorQueue]]` 确保所有响应严格按照**调用顺序(FIFO)**依次 resolve, 不会发生乱序。

---

## 5. 附录

### 5.1 规范抽象操作

| 抽象操作 | 精确定义 | 触发时机 | 核心作用 |
|----------|----------|----------|----------|
| `GetIterator(obj, hint)` | 从对象获取迭代器记录(IteratorRecord)| `for...of`、扩展运算符、解构赋值初始化时 | 调用 `obj[Symbol.iterator]()` 或 `obj[Symbol.asyncIterator]()`, 验证返回值为对象, 返回 `{ iterator, nextMethod }` 记录 |
| `IteratorNext(iteratorRecord, value?)` | 调用迭代器的 `next()` 方法 | 每次循环迭代步进时 | 调用 `iteratorRecord.nextMethod(value)`, 验证返回值为对象, 否则抛 `TypeError` |
| `IteratorComplete(iterResult)` | 读取 IteratorResult 的 `done` 字段 | `IteratorNext` 返回后 | 返回 `ToBoolean(iterResult.done)`, 决定循环是否终止 |
| `IteratorValue(iterResult)` | 读取 IteratorResult 的 `value` 字段 | 消费当次产出值时 | 返回 `iterResult.value`, 用于循环变量赋值 |
| `IteratorClose(iteratorRecord, completion)` | 优雅关闭迭代器 | `break`、`return`、未捕获异常中断 `for...of` 时 | 检查并调用 `iterator.return()`, 保障资源释放; 在严格模式下若 `return()` 返回非对象则抛 `TypeError` |
| `GeneratorStart(generator, genBody)` | 初始化生成器执行上下文 | 首次 `next()` 驱动 `suspendedStart` → `executing` 时 | 创建新执行上下文, 绑定 `genBody` 函数代码, 将上下文存入 `[[GeneratorContext]]`, 开始执行 |
| `GeneratorResume(generator, value, brand)` | 恢复已挂起生成器的执行 | 任何后续 `next(val)` / `return(val)` / `throw(err)` 调用时 | 从 `[[GeneratorContext]]` 读取冻结的执行上下文, 将其压回 ECS 顶部, 以 `value` 恢复 `yield` 表达式的求值, 继续执行字节码 |
| `AsyncGeneratorEnqueue(generator, completion)` | 将请求入队到异步生成器的任务队列 | 异步生成器处于 executing/suspendedAwait 状态时收到 `next()` 调用 | 创建 `AsyncGeneratorRequest` 对象, 将其追加到 `[[AsyncGeneratorQueue]]` 的队尾, 返回一个新的 Pending Promise |

---

### 5.2 内部槽位与状态枚举

| 内部槽位 / 状态 | 所属对象 | 类型 | 精确定义与核心作用 |
|----------------|----------|------|--------------------|
| `[[GeneratorState]]` | Generator Object | Enum | 状态机核心: `suspendedStart` / `executing` / `suspendedYield` / `completed`. 每个 `GeneratorResume` 调用前校验此状态, `completed` 状态下任何驱动均直接返回 `{ value: undefined, done: true }` |
| `[[GeneratorContext]]` | Generator Object | ExecutionContext / null | 生成器暂停时, 冻结的执行上下文在此持久化: 包含词法环境(闭包引用)、变量环境、当前字节码偏移量(PC 指针)、虚拟寄存器状态. `completed` 后置为 `null`, 允许 GC 回收 |
| `[[GeneratorBrand]]` | Generator Object | String / undefined | 用于 `%GeneratorPrototype%.next()` 中验证接收者是否为合法生成器对象, 防止方法被错误调用 |
| `[[AsyncGeneratorState]]` | AsyncGenerator Object | Enum | 异步版状态机: `suspendedStart` / `executing` / `suspendedYield` / `awaiting-return` / `completed`. `awaiting-return` 是同步生成器不具备的额外状态, 对应 `return()` 被调用后等待内部 Promise 清算的阶段 |
| `[[AsyncGeneratorQueue]]` | AsyncGenerator Object | List of AsyncGeneratorRequest | FIFO 队列, 每个元素为 `{ completion, capability }`, `capability` 持有外部 Promise 的 resolve/reject 引用. 队列保障并发 `next()` 调用的顺序语义 |
| `[[AsyncGeneratorContext]]` | AsyncGenerator Object | ExecutionContext / null | 等同于同步版 `[[GeneratorContext]]`, 额外需处理内部 `await` 产生的 PromiseReactionJob 调度 |

---

**Note**: *本文所有规范引用基于 ECMAScript 2025 (ES16) 标准。所有示例代码默认运行于严格模式(`"use strict"`)下。生成器对象的 `[[GeneratorContext]]` 在 `completed` 状态后由引擎置为 `null`, 是防止闭包变量无限期存活的关键 GC 配合机制。*
