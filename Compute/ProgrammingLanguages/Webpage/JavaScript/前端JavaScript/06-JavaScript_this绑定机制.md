# 第六章: JavaScript `this` 绑定机制

> 基于 ECMAScript 2025 (ES16) 规范, 默认所有示例运行于 `"use strict";` 严格模式下。

---

## 目录

1. [为什么需要this](#1-为什么需要this)
2. [ECMAScript规范与执行上下文](#2-ECMAScript规范与执行上下文)
3. [ECMAScript 2025 中的 Reference Record 机制](#3-ECMAScript2025中的ReferenceRecord机制)
4. [四大绑定机制与内存模型](#4-四大绑定机制与内存模型)
5. [优先级冲突判定](#5-优先级冲突判定)
6. [箭头函数](#6-箭头函数)
7. [附录](#7-附录)

---

## 1. 为什么需要this

### 1.1 设计初衷: 动态上下文共享

JavaScript 在设计上融合了函数式编程与面向对象编程两种范式。函数式编程强调无副作用与纯函数, 而面向对象编程的核心诉求之一是让行为 (方法) 与状态 (数据) 共存于同一对象中, 并能跨实例复用同一份函数逻辑。

`this` 正是为解决这一矛盾而生的机制: **在不复制函数体的前提下, 让同一段逻辑在运行时动态感知自身所属的数据上下文。**

### 1.2 显式传递上下文 vs. `this` 隐式传递

**方案 A: 显式传递上下文对象 (无 `this`)**

```js
function getFullName(person) {
  // 上下文对象作为参数显式注入, 函数与数据解耦但调用处冗余
  return `${person.firstName} ${person.lastName}`;
}

const user = { firstName: "Ada", lastName: "Lovelace" };
getFullName(user); // => "Ada Lovelace"
```

**方案 B: `this` 隐式传递**

```js
const user = {
  firstName: "Ada",
  lastName: "Lovelace",
  getFullName() {
    // this 在调用时动态绑定到调用者, 无需参数传递
    return `${this.firstName} ${this.lastName}`;
  },
};

user.getFullName(); // => "Ada Lovelace"
```

| 维度 | 显式传参 | `this` 隐式传递 |
|------|----------|-----------------|
| 代码复用性 | 高 (纯函数) | 高 (原型链共享) |
| 调用方耦合 | 低 | 中 (依赖调用形式) |
| 可预测性 | 强 | 弱 (动态绑定易错) |
| 架构适合场景 | 函数式/工具库 | OOP/原型继承 |

`this` 的存在本质上是一种**架构上的取舍**: 以隐式绑定的不确定性换取原型链方法复用的极致轻量。

---

## 2. ECMAScript规范与执行上下文

### 2.1 Realm 与 Execution Context

V8 引擎初始化时的核心链路如下:

```
V8 初始化
  └── 创建 Agent (主线程 / Worker)
        └── 创建 Realm
              ├── 初始化内置对象 (Object, Function, Array ...)
              ├── 创建 Global Environment Record
              │     ├── ObjectEnvironmentRecord  (绑定 globalThis)
              │     └── DeclarativeEnvironmentRecord
              └── 压入 Execution Context Stack (ECS) 底部
                    └── Global Execution Context
                          ├── code evaluation state
                          ├── Realm
                          └── VariableEnvironment / LexicalEnvironment
```

**关键概念:**

- **Realm**: 一套独立的内置对象集合 + 全局环境, 不同 `<iframe>` 或 `vm.createContext()` 各自拥有独立 Realm。
- **Agent**: 独立的执行线程, 拥有自己的 Execution Context Stack 和 Job Queue。
- **Execution Context Stack (ECS)**: LIFO 栈, 栈顶始终是当前活跃的执行上下文。每次函数调用压栈, 返回时弹栈。

### 2.2 Environment Record 分类 (ES2025)

```
Environment Record (抽象基类)
  ├── DeclarativeEnvironmentRecord
  │     ├── FunctionEnvironmentRecord   ← 函数调用时创建
  │     └── ModuleEnvironmentRecord
  ├── ObjectEnvironmentRecord           ← with 语句 / 全局对象绑定
  └── GlobalEnvironmentRecord
```

### 2.3 `FunctionEnvironmentRecord` 中的 `this` 状态

每次非箭头函数被调用, 规范会创建一个新的 `FunctionEnvironmentRecord`, 其关键字段:

| 内部字段 | 类型 | 含义 |
|----------|------|------|
| `[[ThisValue]]` | Any | 本次调用的 `this` 实际值 |
| `[[ThisBindingStatus]]` | `"lexical"` \| `"initialized"` \| `"uninitialized"` | `this` 的绑定状态 |
| `[[FunctionObject]]` | Function | 产生本环境记录的函数对象 |

**状态转换规则 (严格模式):**

- 箭头函数: `[[ThisBindingStatus]]` = `"lexical"`, `[[ThisValue]]` 永远不被 `BindThisValue()` 写入。
- 普通函数 (严格模式): 调用时执行 `BindThisValue(thisArgument)`, `thisArgument` 为 `undefined` 时直接存储 `undefined`, **不做任何装箱转换 (Wrapping)**。
- 普通函数 (非严格模式): 若 `thisArgument` 为 `undefined` 或 `null`, V8 会将其替换为全局对象 (`globalThis`)。这是严格模式重点屏蔽的隐式转换行为。

```js
function showThis() {
  // 严格模式下, this 不会被自动装箱为全局对象
  console.log(this); // undefined
}

showThis(); // => undefined (非严格模式下此处为 globalThis)
```

---

## 3. ECMAScript2025中的ReferenceRecord机制

### 3.1 Reference Record 内部抽象字段

Reference Record 是规范层面的**瞬时内存结构**, 不对应任何可访问的 JS 值, 仅在 AST 求值期间存在于 V8 的解释器/编译管线中。

| 字段 | 类型 | 作用 |
|------|------|------|
| `[[Base]]` | Value \| Environment Record \| `unresolvable` | 属性所属的对象或环境记录 |
| `[[ReferencedName]]` | String \| Symbol | 被访问的属性名或变量名 |
| `[[Strict]]` | Boolean | 是否处于严格模式 |
| `[[ThisValue]]` | Value \| `empty` | Super 引用专用的 this 覆盖值 |

### 3.2 `obj.foo()` 的 AST 求值过程

以 `obj.foo()` 为例, 规范的求值步骤:

```
// 源码: obj.foo()
// AST: CallExpression
//        ├── callee: MemberExpression (obj.foo)
//        └── arguments: []

1. 对 callee (MemberExpression) 求值:
   a. 对 obj 求值 => 得到对象引用 O
   b. 构造 Reference Record:
      { [[Base]]: O, [[ReferencedName]]: "foo", [[Strict]]: true }

2. EvaluateCall(ref, arguments):
   a. 检测 ref 是否为 Reference Record: YES
   b. IsPropertyReference(ref): [[Base]] 为对象 => YES
   c. thisValue = ref.[[Base]]  => O (即 obj)
   d. func = GetValue(ref)      => obj.foo 函数对象
   e. 调用 func, 将 thisValue 注入新 FunctionEnvironmentRecord
```

**结论**: `this` 取值来源于 Reference Record 的 `[[Base]]`, 而非函数对象本身。

### 3.3 逗号运算符、赋值运算符与括号运算符的对比

三种调用形式在规范层面的本质差异在于: **Reference Record 是否在传递给 `EvaluateCall` 之前被 `GetValue()` 强制解包。**

#### 括号运算符 `(obj.foo)()`

```
// 规范: ParenthesizedExpression 不调用 GetValue(), 直接传递内部表达式的求值结果
// 因此 ref 仍为完整的 Reference Record

EvaluateCall(
  ref = { [[Base]]: obj, [[ReferencedName]]: "foo", [[Strict]]: true },
  args = []
)
=> thisValue = obj  ✓
```

```js
const obj = { foo() { return this; } };
(obj.foo)() === obj; // => true, Reference Record 保留完整
```

#### 赋值运算符 `(f = obj.foo)()`

```
// 规范: AssignmentExpression 的右侧 rval = GetValue(ref)
// GetValue() 将 Reference Record 解包为纯函数值, Base 信息丢失

1. rval = GetValue({ [[Base]]: obj, [[ReferencedName]]: "foo" })
        = obj.foo  // 纯函数对象, 无 Base
2. f = rval
3. EvaluateCall(f, [])  // f 是值, 不是 Reference Record
   => IsPropertyReference(f): NO
   => thisValue = undefined  (严格模式)
```

```js
const obj = { foo() { return this; } };
let f;
(f = obj.foo)(); // => undefined, Base 在赋值时被 GetValue() 剥离
```

#### 逗号运算符 `(0, obj.foo)()`

```
// 规范: 逗号运算符对每个操作数调用 GetValue()
// 最后一个操作数的求值结果同样经过 GetValue(), 返回纯函数值

1. GetValue(0)    => 0
2. GetValue(ref)  => obj.foo  // Reference Record 被解包
3. EvaluateCall(obj.foo, [])
   => thisValue = undefined  (严格模式)
```

```js
const obj = { foo() { return this; } };
(0, obj.foo)(); // => undefined, 逗号运算符强制 GetValue() 解包
```

**规范级核心结论:**

```
调用形式                  Reference Record 传入 EvaluateCall?   this 结果
(obj.foo)()              YES (括号不解包)                       obj
obj.foo()                YES (MemberExpression 直接产生 ref)    obj
(f = obj.foo)()          NO  (赋值右侧 GetValue 解包)          undefined
(0, obj.foo)()           NO  (逗号运算符 GetValue 解包)        undefined
```

---

## 4. 四大绑定机制与内存模型

### 4.1 默认绑定 (严格模式)

**绑定原理:**

当函数调用时, `EvaluateCall` 无法从 Reference Record 中提取有效的对象 Base (Base 为 Environment Record 或 unresolvable), 则 `thisArgument` 被设为 `undefined`。严格模式下, `BindThisValue()` 直接存储 `undefined`, 不进行任何装箱。

**内存表现:**

```
Stack
┌─────────────────────────────────┐
│  showThis() Execution Context   │
│  FunctionEnvironmentRecord      │
│  ┌───────────────────────────┐  │
│  │ [[ThisValue]]: undefined  │  │  ← 严格模式: 直接存储 undefined
│  │ [[ThisBindingStatus]]:    │  │
│  │   "initialized"           │  │
│  └───────────────────────────┘  │
└─────────────────────────────────┘
```

```js
function showThis() {
  return this;
}

showThis();           // => undefined
setTimeout(showThis, 0); // => undefined (ES Module 或严格模式 script 中)
```

**ES Module vs. 严格模式 script 的细微差别:**

| 环境 | 顶层 `this` | 直接调用函数内 `this` |
|------|-------------|----------------------|
| 普通 script (非严格) | `globalThis` | `globalThis` |
| 普通 script (`"use strict"`) | `globalThis` | `undefined` |
| ES Module (天然严格) | `undefined` | `undefined` |

Note: *ES Module 的顶层 `this` 为 `undefined` 而非 `globalThis`, 这是与 script 严格模式的唯一顶层差异。*

**V8 安全考量:** 非严格模式的自动装箱会将 `undefined`/`null` 静默转换为全局对象, 导致方法误写全局状态。严格模式彻底切断这条隐式路径, 使错误在调用侧立即以 `TypeError` 暴露。

### 4.2 隐式绑定与属性链追踪

**绑定原理:**

调用形式为 `obj.method()` 时, Reference Record 的 `[[Base]]` 为直接包含该方法的对象, `this` 即绑定至该对象。

**多层属性链 `obj1.obj2.foo()` 的 AST 求值:**

```
MemberExpression: obj1.obj2.foo
  ├── 先求值 obj1.obj2 => 得到 obj2 对象引用 (中间结果, 无 Reference Record 保留)
  └── 再对 obj2 构造 Reference Record:
        { [[Base]]: obj2, [[ReferencedName]]: "foo" }

=> this = obj2 (最近的直接调用者), 与 obj1 无关
```

```js
const obj1 = {
  obj2: {
    name: "inner",
    foo() { return this.name; },
  },
};

obj1.obj2.foo(); // => "inner", this 锁定 obj2 而非 obj1
```

**隐式丢失的内存本质:**

```
Heap Memory
┌──────────────────────────────────────────────────────┐
│  obj = { name: "obj", foo: <FnRef:0x1A2B> }          │
│                              │                        │
│  standalone = <FnRef:0x1A2B> ┘  ← 复制的是函数指针   │
│                                    不携带任何 Base 信息│
└──────────────────────────────────────────────────────┘

Stack (调用 standalone())
┌────────────────────────────────────┐
│  FunctionEnvironmentRecord         │
│  [[ThisValue]]: undefined          │  ← Base 在赋值瞬间已丢失
└────────────────────────────────────┘
```

```js
const obj = {
  name: "obj",
  foo() { return this; },
};

// 场景 A: 赋值给变量
const standalone = obj.foo;  // 堆上复制函数指针, Base (obj) 不随行
standalone();                 // => undefined

// 场景 B: 作为回调传入 setTimeout
setTimeout(obj.foo, 0);
// 等价于: const cb = obj.foo; setTimeout(cb, 0);
// cb 同样只是函数指针, 执行时 this = undefined
```

**ASCII 内存拓扑图 (赋值瞬间绑定灰飞烟灭):**

```
赋值前 (obj.foo() 调用时):
  ECS                   Heap
  ┌──────────────┐      ┌──────────────────────────┐
  │ Call Context │      │ obj                      │
  │ [[Base]]: ──────────▶ { name: "obj",           │
  │              │      │   foo: ──┐               │
  └──────────────┘      └─────────┼────────────────┘
                                  │
                         ┌────────▼──────────┐
                         │ Function Object   │
                         │ <FnRef:0x1A2B>    │
                         └───────────────────┘

赋值后 (standalone = obj.foo; standalone() 调用时):
  ECS                   Heap
  ┌──────────────┐      ┌──────────────────────────┐
  │ Call Context │      │ obj                      │
  │ [[Base]]:    │  ✗   │ { name: "obj",           │
  │  undefined   │      │   foo: ──┐               │
  └──────────────┘      └─────────┼────────────────┘
          │                       │
          └──────────────▶ ┌──────▼────────────┐
          (直接持有函数指针) │ Function Object   │
                           │ <FnRef:0x1A2B>    │
                           └───────────────────┘
          Base (obj) 与函数指针之间的关联在赋值瞬间断裂。
```

### 4.3 显式绑定与硬绑定 (`call` / `apply` / `bind`)

**绑定原理:**

- `call(thisArg, ...args)` / `apply(thisArg, argsArray)`: 立即调用函数, 将 `thisArg` 作为 `thisArgument` 注入 `FunctionEnvironmentRecord`。
- `bind(thisArg, ...args)`: 创建一个 **Bound Function Exotic Object**, 永久锁定 `this` 与部分参数。

**Bound Function Exotic Object 内部槽位:**

| 内部槽位 | 含义 |
|----------|------|
| `[[BoundTargetFunction]]` | 被包装的原始函数对象 |
| `[[BoundThis]]` | 硬绑定的 `this` 值 |
| `[[BoundArguments]]` | 预填充的参数列表 |

```js
const obj = { name: "bound" };

function greet(greeting) {
  return `${greeting}, ${this.name}`;
}

const boundGreet = greet.bind(obj, "Hello");
// boundGreet 是 Bound Function Exotic Object:
// { [[BoundTargetFunction]]: greet, [[BoundThis]]: obj, [[BoundArguments]]: ["Hello"] }

boundGreet(); // => "Hello, bound"
```

**符合 ECMA 规范的 `bind` Polyfill (含 `new` 防御):**

```js
Function.prototype.myBind = function (thisArg, ...boundArgs) {
  // [[BoundTargetFunction]]: 保存原始函数引用
  const targetFn = this;

  // Bound Function Exotic Object 的调用代理
  function bound(...callArgs) {
    // 关键判断: 若 bound 被 new 调用, this instanceof bound 为 true
    // 此时 new 绑定优先级高于硬绑定, 应忽略 [[BoundThis]]
    // new 会创建一个新对象并将其原型指向 bound.prototype (即 targetFn.prototype)
    const ctx = this instanceof bound ? this : thisArg;

    return targetFn.apply(ctx, [...boundArgs, ...callArgs]);
  }

  // 原型链回溯: 确保 new bound() 创建的实例能通过 instanceof targetFn 检测
  // Object.create 在 bound.prototype 与 targetFn.prototype 之间建立原型链
  if (targetFn.prototype) {
    bound.prototype = Object.create(targetFn.prototype);
  }

  return bound;
};
```

**`this instanceof bound` 的判断原理:**

```
new bound() 调用时:
  1. V8 创建新对象 newObj, 将其 [[Prototype]] 指向 bound.prototype
  2. bound.prototype = Object.create(targetFn.prototype)
     => newObj.__proto__ === bound.prototype
     => bound.prototype.__proto__ === targetFn.prototype
  3. 在 bound 函数体内, this === newObj
  4. this instanceof bound:
     沿原型链查找: newObj.__proto__ === bound.prototype => true
  5. 因此 ctx = this (newObj), 硬绑定的 thisArg 被忽略
```

### 4.4 `new` 绑定 (构造调用)

**`[[Construct]]` 内部方法调用栈 (规范伪代码):**

```
new Foo(args):
  1. 断言: IsConstructor(Foo) === true
  2. thisArgument = OrdinaryCreateFromConstructor(Foo, "%Object.prototype%")
     // 在堆上分配新对象, 设置 [[Prototype]] = Foo.prototype
  3. result = Call(Foo, thisArgument, args)
     // 以 thisArgument 为 this 执行构造函数体
  4. if (Type(result) === Object) return result  // 显式返回引用类型: this 被吞噬
     else return thisArgument                    // 否则返回新创建的对象
```

**内存模型:**

```
Heap
┌─────────────────────────────────────────────────┐
│  Foo.prototype                                  │
│  { constructor: Foo, ... }                      │
└──────────────────────┬──────────────────────────┘
                       │ [[Prototype]]
┌──────────────────────▼──────────────────────────┐
│  newObj (thisArgument)                          │
│  { (Foo 构造函数体内赋值的属性) }                 │
└─────────────────────────────────────────────────┘
```

```js
function Person(name) {
  // this 指向 new 创建的新对象
  this.name = name;
  // 无显式 return => 自动返回 this (newObj)
}

function BadPerson(name) {
  this.name = name;
  return { hijacked: true }; // 显式返回引用类型 => 新对象被丢弃, this 被吞噬
}

const p1 = new Person("Ada");
// p1 === newObj, p1.name === "Ada"  ✓

const p2 = new BadPerson("Ada");
// p2 === { hijacked: true }, BadPerson 内的 this 被彻底丢弃  ✗
```

**基本类型 vs. 引用类型返回值的底层逻辑:**

规范 `[[Construct]]` 第 4 步: 仅当构造函数显式返回 `Type(result) === Object` (包括 `Function`, `Array` 等) 时才用 `result` 替换 `thisArgument`。返回 `string`, `number`, `boolean`, `undefined`, `null` 等基本类型时, 该值被静默丢弃, 仍返回 `thisArgument`。

---

## 5. 优先级冲突判定

### 5.1 严格模式下四大绑定优先级链

```
new 绑定  >  显式绑定 (call/apply/bind)  >  隐式绑定  >  默认绑定

判定流程:
  Q1: 函数是否通过 new 调用?
      YES => this = 新创建的对象
      NO  =>
  Q2: 函数是否通过 call/apply/bind 调用?
      YES => this = 传入的 thisArg (严格模式下 null/undefined 不装箱)
      NO  =>
  Q3: 函数是否作为某对象的方法调用 (obj.foo())?
      YES => this = 该对象 (Reference Record 的 [[Base]])
      NO  =>
  Q4: 默认绑定
      严格模式 => this = undefined
```

### 5.2 综合题一: 严格模式 + 隐式丢失 + `bind`

```js
function Counter(start) {
  this.count = start;
  this.increment = function () { this.count++; return this.count; };
}

const c = new Counter(0);         // new 绑定: this = 新对象 c, c.count = 0
const inc = c.increment;          // 隐式丢失: 赋值复制函数指针, Base (c) 丢失
const safeInc = c.increment.bind(c); // 显式绑定: Bound Function, [[BoundThis]] = c

// inc() => TypeError: Cannot read properties of undefined (reading 'count')
// 因为严格模式默认绑定 this = undefined

safeInc(); // => 1  (bind 锁定 this = c, c.count: 0 => 1)
safeInc(); // => 2  (c.count: 1 => 2)
```

**ECS 状态变更 (调用 `safeInc()`):**

```
ECS (栈顶 -> 栈底)
┌──────────────────────────────────────────┐
│ increment() Execution Context            │  ← 入栈
│ FunctionEnvironmentRecord                │
│ [[ThisValue]]: c (由 [[BoundThis]] 注入)  │
│ [[ThisBindingStatus]]: "initialized"     │
├──────────────────────────────────────────┤
│ Global Execution Context                 │
└──────────────────────────────────────────┘
```

### 5.3 综合题二: 严格模式 + 闭包 + 解构赋值 + 隐式丢失

```js
const module = {
  value: 42,
  getters: {
    // 解构赋值将直接取出函数引用, Base 信息在解构瞬间丢失
    getValue() { return this.value; },
  },
};

// 解构赋值: 等价于 const getValue = module.getters.getValue;
// GetValue() 被调用, Reference Record 解包, Base (module.getters) 丢失
const { getValue } = module.getters;

getValue(); // => TypeError: Cannot read properties of undefined (reading 'value')
            // 严格模式: this = undefined, undefined.value 抛出 TypeError

// 闭包修复方案
function makeGetter(ctx) {
  // ctx 通过闭包捕获, 不依赖 this 绑定
  return () => ctx.value;
}
const safeGet = makeGetter(module.getters);
// 但 module.getters 无 value 属性, 演示 this 丢失修复思路
```

**ECS 状态变更 (调用 `getValue()`):**

```
ECS (栈顶 -> 栈底)
┌────────────────────────────────────────────┐
│ getValue() Execution Context               │  ← 入栈
│ FunctionEnvironmentRecord                  │
│ [[ThisValue]]: undefined                   │  ← 解构时 Base 已丢失
│ [[ThisBindingStatus]]: "initialized"       │
├────────────────────────────────────────────┤
│ Global Execution Context                   │
└────────────────────────────────────────────┘
执行 this.value => undefined.value => TypeError ✗
```

---

## 6. 箭头函数

### 6.1 规范层面的本质差异

箭头函数在 ECMAScript 规范中是一种 **Lexical this** 函数, 其核心特征:

1. **缺少 `[[Construct]]` 内部方法**: 无法被 `new` 调用, 调用时抛出 `TypeError`。
2. **`FunctionEnvironmentRecord.[[ThisBindingStatus]]` = `"lexical"`**: 规范明确禁止 `BindThisValue()` 对其执行上下文写入任何值。
3. **无 `arguments` 对象**, 无 `prototype` 属性。

### 6.2 箭头函数如何静态锁定父级 `this`

```js
const obj = {
  name: "obj",
  getArrow() {
    // 箭头函数在此处被创建时 (不是调用时),
    // 规范执行 GetThisEnvironment() 沿作用域链向上查找,
    // 找到最近的非 lexical [[ThisBindingStatus]] 的环境记录 (getArrow 的 FunctionEnvironmentRecord),
    // 将其 [[ThisValue]] (= obj) 静态存入箭头函数的闭包作用域链中
    return () => this.name;
  },
};

const arrow = obj.getArrow();
// arrow 的词法作用域链中永久持有 this = obj

arrow();              // => "obj"
arrow.call({ name: "other" }); // => "obj" (call 对箭头函数静默穿透)
```

**内存角度: 作用域链静态锁定示意:**

```
Heap
┌─────────────────────────────────────────────────────┐
│ Arrow Function Object (arrow)                       │
│ [[Environment]]: ──────────────────────────────┐    │
└────────────────────────────────────────────────┼────┘
                                                 │
                    ┌────────────────────────────▼────┐
                    │ getArrow() FunctionEnvRecord     │
                    │ [[ThisValue]]: obj               │  ← 创建时静态捕获
                    │ [[OuterEnv]]: GlobalEnvRecord    │
                    └─────────────────────────────────┘
```

### 6.3 `call`/`apply`/`bind` 对箭头函数的静默穿透

规范中 `OrdinaryCallBindThis` 在处理箭头函数时直接跳过 `BindThisValue()`:

```
OrdinaryCallBindThis(F, calleeContext, thisArgument):
  1. thisMode = F.[[ThisMode]]
  2. if thisMode === "lexical": return NormalCompletion(undefined)  // 直接退出, 不绑定
  3. ...
```

因此无论传入何种 `thisArg`, 箭头函数始终使用创建时捕获的词法 `this`:

```js
const arrow = (() => this); // 顶层箭头函数, 词法 this = undefined (ES Module)
arrow.call({ x: 1 });       // => undefined, call 静默穿透
arrow.bind({ x: 1 })();     // => undefined, bind 返回的仍是原箭头函数的行为
```

### 6.4 滥用箭头函数导致 `TypeError` 的反面模式

**反面模式 A: Class 字段初始化器与原型方法混用**

```js
class Button {
  // Stage 3 Class Fields: 每次实例化时执行, this = 新实例
  // 箭头函数在字段初始化器中创建, 词法 this = 实例
  handleClick = () => {
    console.log(this); // 正确绑定实例
  };
}

// 陷阱: 若试图在原型上覆盖或混入箭头函数方法
const mixin = {
  // 此处的箭头函数在对象字面量求值时创建
  // 对象字面量不产生新的 this 绑定作用域
  // 词法 this 向上查找, 在严格模式顶层 = undefined
  render: () => {
    return this.template; // => TypeError: Cannot read properties of undefined
  },
};

Object.assign(Button.prototype, mixin);
new Button().render(); // TypeError ✗
```

**反面模式 B: 对象字面量中用箭头函数定义方法**

```js
const timer = {
  seconds: 0,
  // 箭头函数词法 this 向上逃逸至模块/全局作用域 (严格模式 = undefined)
  start: () => {
    setInterval(() => {
      this.seconds++; // TypeError: Cannot set properties of undefined ✗
    }, 1000);
  },
};

timer.start(); // TypeError 在 setInterval 回调执行时抛出
```

---

## 7. 附录

### 7.1 ECMAScript 规范抽象操作

| 抽象操作 | 规范章节 | 作用 |
|----------|----------|------|
| `ResolveThisBinding()` | 9.4.1 | 在当前执行上下文中解析 `this` 值的入口操作, 委托给 `GetThisEnvironment()` |
| `GetThisEnvironment()` | 9.4.2 | 沿作用域链向上遍历, 找到第一个 `[[ThisBindingStatus]]` 非 `"lexical"` 的环境记录 |
| `BindThisValue(V)` | 9.1.1.3.1 | 将值 V 写入 `FunctionEnvironmentRecord.[[ThisValue]]`, 若状态非 `"uninitialized"` 则抛出 ReferenceError |
| `OrdinaryCallBindThis(F, ctx, thisArg)` | 10.2.1.2 | 普通函数调用时确定并绑定 `this` 的核心操作, 处理 lexical/strict/global 三种模式 |
| `GetValue(V)` | 6.2.5.5 | 将 Reference Record 解包为实际值, 若 `[[Base]]` 为 Environment Record 则调用 `GetBindingValue` |
| `EvaluateCall(func, ref, args)` | 13.3.6.1 | 函数调用求值, 从 ref 提取 thisValue 并最终调用 `Call()` |
| `IsPropertyReference(V)` | 6.2.5.2 | 判断 Reference Record 的 `[[Base]]` 是否为对象 (而非 Environment Record) |
| `OrdinaryCreateFromConstructor(F, intrinsic)` | 10.1.12 | `new` 调用时创建新对象, 设置其 `[[Prototype]]` |

### 7.2 V8 函数对象内部槽位

| 内部槽位 | 所属对象类型 | 含义 |
|----------|-------------|------|
| `[[ThisMode]]` | Ordinary Function | `"lexical"` (箭头) / `"strict"` / `"global"`, 决定 `OrdinaryCallBindThis` 行为 |
| `[[ThisValue]]` | FunctionEnvironmentRecord | 当前函数调用的 `this` 实际存储值 |
| `[[ThisBindingStatus]]` | FunctionEnvironmentRecord | `"lexical"` / `"initialized"` / `"uninitialized"` |
| `[[BoundTargetFunction]]` | Bound Function Exotic Object | 被 `bind` 包装的原始函数引用 |
| `[[BoundThis]]` | Bound Function Exotic Object | `bind(thisArg)` 传入的硬绑定 `this` 值 |
| `[[BoundArguments]]` | Bound Function Exotic Object | `bind(thisArg, ...args)` 传入的预填充参数 |
| `[[Construct]]` | Ordinary Function | 构造调用入口, 箭头函数**不存在**此槽位 |
| `[[Environment]]` | Any Function | 函数创建时捕获的词法作用域 (Lexical Environment) |
| `[[Prototype]]` | Any Object | 对象的原型链指针, `new` 调用时由 `OrdinaryCreateFromConstructor` 设置 |

---

*文档基于 ECMAScript 2025 (ES16) 规范撰写, 所有示例均在严格模式 `"use strict"` 下验证。*
