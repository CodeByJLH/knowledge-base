# 第八章: JavaScript 原型链继承机制

> 基于 ECMAScript 2025 (ES16) 标准, 默认运行于 `"use strict"` 严格模式。

---

## 目录

1. [原型设计的核心初衷与内存哲学](#1-原型设计的核心初衷与内存哲学)
2. [ECMAScript 规范中的原型链查找机制](#2-ECMAScript规范中的原型链查找机制)
3. [V8引擎视角下的原型内存模型](#3-V8引擎视角下的原型内存模型)
4. [经典继承方案的渐进式演进与缺陷解构](#4-经典继承方案的渐进式演进与缺陷解构)
5. [Class继承的规范级等价转译](#5-Class继承的规范级等价转译)
6. [附录](#6-附录)

---

## 1. 原型设计的核心初衷与内存哲学

### 1.1 设计抉择: 共享模型 vs. 深拷贝模型

传统的类继承语言 (如 Java, C++) 在实例化时对父类成员进行深拷贝, 每个实例独立持有完整的方法副本。这在方法数量庞大时带来严重的内存浪费。

JavaScript 选择了**原型共享模型 (Prototype-based)**:

- 所有实例通过内部指针 `[[Prototype]]` 委托到同一个原型对象。
- 方法在堆内存中仅存在一份, 所有实例共享同一个函数对象的引用。
- V8 在此之上叠加隐藏类 (Hidden Classes) 与内联缓存 (Inline Cache), 进一步压缩属性访问的时间开销。

### 1.2 双轨制原型: `prototype` 与 `[[Prototype]]`

| 标识符 | 所属位置 | V8 内部角色 |
|---|---|---|
| `prototype` | 仅存在于**函数对象**上 | 作为构造器的"模板对象", 新实例的 `[[Prototype]]` 指向它 |
| `[[Prototype]]` | 存在于**所有对象**的内部槽位 | 属性查找时的向上委托指针, 构成原型链 |

```js
function Foo() {}

// Foo.prototype 是一个普通对象, 存放在堆中
// 当 new Foo() 时, 引擎将新实例的 [[Prototype]] 指向 Foo.prototype
const f = new Foo();

// Object.getPrototypeOf 暴露内部槽位 [[Prototype]]
console.log(Object.getPrototypeOf(f) === Foo.prototype); // true
```

### 1.3 学习心智模型

> JavaScript 中没有真正的"类继承", 一切继承本质上都是**对象与对象之间的委托 (Delegation)**。

---

## 2. ECMAScript规范中的原型链查找机制

### 2.1 OrdinaryGetPrototypeOf 与 OrdinarySetPrototypeOf

**`Object.getPrototypeOf(obj)`** 在规范中触发 `OrdinaryGetPrototypeOf(O)`:

```
1. Return O.[[Prototype]].
```

直接读取内部槽位, 无任何副作用。

**`Object.setPrototypeOf(obj, proto)`** 触发 `OrdinarySetPrototypeOf(O, V)`:

```
1. 检测 V 是否与 O.[[Prototype]] 相同, 相同则直接返回 true (幂等)。
2. 若 O.[[Extensible]] 为 false, 抛出 TypeError (严格模式)。
3. 检测是否存在循环引用 (沿 V 的原型链向上查找, 若遇到 O 则拒绝)。
4. 设置 O.[[Prototype]] = V, 返回 true。
```

### 2.2 `[[Get]]` 内部方法的属性读取追踪

访问 `obj.prop` 触发 `OrdinaryGet(O, P, Receiver)`:

```
1. 在 O 自身查找属性描述符 desc。
2. 若 desc 为 undefined:
     a. 取 O.[[Prototype]] 为 parent。
     b. 若 parent 为 null, 返回 undefined (链终止)。
     c. 否则对 parent 递归调用 [[Get]], 继续向上委托。
3. 若 desc 存在且为数据属性, 返回 desc.[[Value]]。
4. 若 desc 为访问器属性, 调用 desc.[[Get]](Receiver)。
```

**属性遮蔽 (Property Shadowing) 的陷阱:**

```js
function Animal(name) {
  this.name = name;
}
// 原型上定义 toString 方法
Animal.prototype.toString = function () {
  return `[Animal: ${this.name}]`;
};

const cat = new Animal("Tom");

// 意外: 直接在实例上赋值同名属性, 遮蔽了原型方法
// cat 自身现在有 toString 属性, 原型上的方法永远不会被访问到
cat.toString = "oops";

// 此时 cat.toString 是字符串, 调用会抛出 TypeError
// cat.toString(); // TypeError: cat.toString is not a function
console.log(typeof cat.toString);             // "string"
console.log(typeof Animal.prototype.toString); // "function"
```

### 2.3 `[[Set]]` 内部方法的属性写入拦截

执行 `obj.prop = value` 时, 若 `obj` 自身无 `prop`, 规范会沿原型链向上检查。存在三种分支:

**情况 1: 原型上的 `prop` 是可写的 (`writable: true`)**

```js
const proto = { x: 1 }; // x 默认 writable: true
const obj = Object.create(proto);

// [[Set]] 发现 proto 上的 x 可写
// 在 obj 自身创建新属性 x, 发生遮蔽
obj.x = 99;

console.log(obj.x);        // 99 (来自 obj 自身)
console.log(proto.x);      // 1  (原型未被修改)
console.log(Object.prototype.hasOwnProperty.call(obj, "x")); // true
```

**情况 2: 原型上的 `prop` 是只读的 (`writable: false`) — 严格模式直接抛出 TypeError**

```js
const proto = {};
Object.defineProperty(proto, "x", { value: 1, writable: false });

const obj = Object.create(proto);

// 规范逻辑: [[Set]] 发现原型上的 x 不可写
// 严格模式下无法在 obj 自身创建遮蔽属性, 直接抛出 TypeError
// 这打破了"赋值只影响自身"的直觉认知
try {
  obj.x = 99; // TypeError: Cannot assign to read only property 'x'
} catch (e) {
  console.log(e instanceof TypeError); // true
}

// obj 自身仍然没有 x 属性
console.log(Object.prototype.hasOwnProperty.call(obj, "x")); // false
```

Note: *这是最常见的学习盲区。赋值操作不仅仅看自身对象, 原型链上只读属性的存在会导致赋值在严格模式下直接失败。*

**情况 3: 原型上的 `prop` 是 setter**

```js
let stored = 0;
const proto = {
  get x() { return stored; },
  set x(v) { stored = v * 2; } // setter 拦截赋值
};

const obj = Object.create(proto);

// [[Set]] 发现原型上有 setter, 调用 setter
// obj 自身不会创建任何新属性
obj.x = 5;

console.log(stored);  // 10 (setter 执行了 v * 2)
console.log(Object.prototype.hasOwnProperty.call(obj, "x")); // false
```

---

## 3. V8引擎视角下的原型内存模型

### 3.1 隐藏类 (Hidden Classes / Shapes) 与原型变动惩罚

V8 为每个对象维护一个 Hidden Class 来描述其属性结构, 从而跳过逐属性查找, 直接通过偏移量访问内存中的属性值 (Inline Cache, IC)。

当原型对象发生结构变更 (增删属性、通过 `Object.setPrototypeOf` 或 `__proto__` 改变原型链) 时:

1. V8 必须**废弃**当前所有依赖该原型 Hidden Class 的 IC 条目。
2. 所有依赖旧链条的对象需要迁移到新的 Hidden Class。
3. JIT 编译的优化代码被标记为 deoptimized, 回退到解释执行。

```
【频繁修改原型前】
  obj [Shape_A] --IC--> proto [Shape_P]  (IC 命中, 单次内存跳转)

【Object.setPrototypeOf(proto, ...) 之后】
  obj [Shape_A] --IC MISS--> 重新遍历原型链  (IC 失效, 性能骤降)
```

> **实践原则**: 原型结构应在初始化阶段一次性固定, 绝不在运行时动态修改。

### 3.2 原型链拓扑终止点

```
【常规对象的原型链终止】

  obj
   │ [[Prototype]]
   ▼
  Object.prototype  ──────── { hasOwnProperty, toString, ... }
   │ [[Prototype]]
   ▼
  null                        ← 链终止, [[Get]] 返回 undefined


【Object.create(null) 创建的纯净对象】

  pureObj
   │ [[Prototype]]
   ▼
  null                        ← 无任何委托, 是真正的"空对象"
```

```js
// 无原型对象: 没有 [[Prototype]] 委托链
const dict = Object.create(null);
dict.key = "value";

// hasOwnProperty 来自 Object.prototype, 此对象无法访问它
// dict.hasOwnProperty("key"); // TypeError: dict.hasOwnProperty is not a function

// 正确做法: 借用 Object.prototype 上的方法
console.log(Object.prototype.hasOwnProperty.call(dict, "key")); // true

// 常用场景: 用作纯净的键值字典, 避免原型属性污染查找结果
```

---

## 4. 经典继承方案的渐进式演进与缺陷解构

### 4.1 原型链继承 `Child.prototype = new Parent()`

```js
function Parent(name) {
  this.name = name;
  this.colors = ["red", "blue"]; // 引用类型属性
}
Parent.prototype.sayName = function () {
  return this.name;
};

function Child() {}
// 将 Child.prototype 替换为 Parent 的一个实例
// 此时 Child.prototype 上带有 colors 引用
Child.prototype = new Parent("proto-instance");

/*
  内存结构:
    Child.prototype (一个 Parent 实例)
      ├─ name: "proto-instance"
      ├─ colors: ["red", "blue"]   ← 所有 Child 实例共享此引用!
      └─ [[Prototype]] → Parent.prototype → { sayName }
*/

const c1 = new Child();
const c2 = new Child();

c1.colors.push("green");
// c2.colors 也被污染, 因为两者指向同一个数组对象
console.log(c2.colors); // ["red", "blue", "green"]
```

**缺陷:**
1. 引用类型属性被所有子类实例共享, 修改一个会影响所有实例。
2. 无法在创建子类实例时向父类构造函数传参。

---

### 4.2 借用构造函数继承 `Parent.call(this)`

```js
function Parent(name) {
  this.name = name;
  this.colors = ["red", "blue"];
}
Parent.prototype.sayName = function () {
  return this.name;
};

function Child(name) {
  // 在子类执行上下文中调用父类构造函数
  // this 绑定为当前新实例, 属性被独立复制到每个实例
  Parent.call(this, name);
}

/*
  内存结构:
    c1 ── { name, colors } (自身属性, 独立副本)
      └─ [[Prototype]] → Child.prototype → Object.prototype
         (Parent.prototype 不在链上!)
*/

const c1 = new Child("Alice");
const c2 = new Child("Bob");

c1.colors.push("green");
console.log(c2.colors); // ["red", "blue"]  ← 独立, 解决了共享问题

// 但 Parent.prototype 上的方法无法被访问
// c1.sayName(); // TypeError: c1.sayName is not a function
```

**缺陷:** `Child.prototype` 与 `Parent.prototype` 完全断开, 父类原型上的方法无法复用。

---

### 4.3 组合继承

```js
function Parent(name) {
  this.name = name;
  this.colors = ["red", "blue"];
}
Parent.prototype.sayName = function () {
  return this.name;
};

function Child(name, age) {
  Parent.call(this, name); // 第 1 次调用父类构造函数
  this.age = age;
}

// 第 2 次调用父类构造函数 ← 产生冗余
Child.prototype = new Parent();
Child.prototype.constructor = Child;

/*
  内存结构 (冗余属性):
    Child.prototype (Parent 实例)
      ├─ name: undefined    ← 冗余, 子类实例自身属性会遮蔽它
      ├─ colors: [...]      ← 冗余, 同上
      └─ [[Prototype]] → Parent.prototype
*/

const c1 = new Child("Alice", 25);
console.log(c1.sayName()); // "Alice"  ← 原型链正常
console.log(c1.colors);    // ["red", "blue"] ← 实例独立
```

**缺陷:** 父类构造函数被调用两次, `Child.prototype` 上存在来自第二次调用的冗余属性 (`name`, `colors`)。这些属性会永远被实例自身的同名属性遮蔽, 占用多余内存。

---

### 4.4 寄生组合式继承 (ES5 最优方案)

核心思路: 用 `Object.create(Parent.prototype)` 替代 `new Parent()` 来创建子类原型, 从而**完全避免第二次调用父类构造函数**。

```js
function Parent(name) {
  this.name = name;
  this.colors = ["red", "blue"];
}
Parent.prototype.sayName = function () {
  return this.name;
};

function Child(name, age) {
  Parent.call(this, name); // 唯一一次调用父类构造函数, 初始化实例属性
  this.age = age;
}

// Object.create(Parent.prototype) 创建一个 [[Prototype]] 指向 Parent.prototype 的空对象
// 无需执行 Parent 构造函数, 原型链正确建立, 无任何冗余属性
Child.prototype = Object.create(Parent.prototype);
Child.prototype.constructor = Child; // 修复 constructor 指针

/*
  内存结构 (精确, 无冗余):
    c1 ── { name: "Alice", colors: [...], age: 25 }  (自身属性)
      └─ [[Prototype]]
           ▼
         Child.prototype  (干净的空对象)
           └─ [[Prototype]]
                ▼
              Parent.prototype ── { sayName }
                └─ [[Prototype]]
                     ▼
                   Object.prototype
*/

const c1 = new Child("Alice", 25);
console.log(c1.sayName());                                    // "Alice"
console.log(c1 instanceof Child);                             // true
console.log(c1 instanceof Parent);                            // true
// Child.prototype 上无任何冗余属性
console.log(Object.prototype.hasOwnProperty.call(Child.prototype, "name")); // false
```

---

## 5. Class继承的规范级等价转译

### 5.1 `class Child extends Parent` 的底层镜像

```js
class Parent {
  constructor(name) {
    this.name = name;
  }
  sayName() {
    return this.name;
  }
  static create(name) {
    return new this(name);
  }
}

class Child extends Parent {
  constructor(name, age) {
    super(name); // 必须先于 this 调用
    this.age = age;
  }
}
```

以上 Class 语法在规范层面等价于:

```js
// ─────────────────────────────────────────────────
// 父类: 与普通构造函数相同, 但 [[ConstructorKind]] = "base"
// ─────────────────────────────────────────────────
function Parent(name) {
  this.name = name;
}
Parent.prototype.sayName = function () { return this.name; };
Parent.create = function (name) { return new this(name); };

// ─────────────────────────────────────────────────
// 子类原型链建立: 两条原型链同时构造
// ─────────────────────────────────────────────────

// 链 1 (实例方法委托): Child.prototype.[[Prototype]] → Parent.prototype
Child.prototype = Object.create(Parent.prototype);
Child.prototype.constructor = Child;

// 链 2 (静态方法委托): Child.[[Prototype]] → Parent
Object.setPrototypeOf(Child, Parent);

function Child(name, age) {
  // [[ConstructorKind]] = "derived", 必须通过 super() 由父类创建实例
  Parent.call(this, name);
  this.age = age;
}
```

### 5.2 双重原型链构造

```
【实例方法委托链】

  Child.prototype
    └─ [[Prototype]] → Parent.prototype → { sayName }


【静态/类方法委托链】

  Child (函数对象)
    └─ [[Prototype]] → Parent → { create }
```

```js
class Parent {
  static create() { return new this(); }
}
class Child extends Parent {}

// 实例方法链
console.log(Child.prototype.__proto__ === Parent.prototype); // true

// 静态方法链: Child 可直接继承 Parent 的静态方法
console.log(Child.__proto__ === Parent); // true
console.log(Child.create() instanceof Child); // true ← 静态方法正确委托
```

### 5.3 `super()` 的内存原理: `[[ConstructorKind]]`

ECMAScript 规范为每个函数对象设置内部槽位 `[[ConstructorKind]]`:

| 值 | 含义 |
|---|---|
| `"base"` | 普通构造函数或基类 `class`, `new` 时由引擎直接分配新对象并绑定为 `this` |
| `"derived"` | `extends` 派生类, `new` 时不自动分配对象, **必须由 `super()` 委托父类完成** |

```js
class Base {
  constructor() {
    // [[ConstructorKind]] = "base"
    // 引擎在此之前已经: 1) 分配内存  2) 将 [[Prototype]] 设为 Base.prototype  3) 绑定 this
    this.x = 1;
  }
}

class Derived extends Base {
  constructor() {
    // [[ConstructorKind]] = "derived"
    // 此时 this 尚未初始化, 不可访问!

    super(); // 触发 Base.constructor: 分配内存, 初始化 this.x = 1
             // super() 返回后, this 才可用

    // V8 执行栈视角:
    //   1. new Derived()  → 引擎创建空记录, 还没有 this
    //   2. super()        → 进入 Base.constructor, 分配实例对象 { x:1 }, [[Prototype]] → Derived.prototype
    //   3. super() 返回   → 该实例交回 Derived.constructor, 绑定为 this
    //   4. Derived 继续加工 this
    this.y = 2;
  }
}

const d = new Derived();
console.log(d.x); // 1
console.log(d.y); // 2
console.log(Object.getPrototypeOf(d) === Derived.prototype); // true
```

Note: *`[[Prototype]]` 在 `super()` 执行时被设置为**最终子类**的 `prototype` (即 `Derived.prototype`), 而非 `Base.prototype`。这保证了 `instanceof Derived` 正确返回 `true`。*

---

## 6. 附录

### 6.1 ECMAScript 规范抽象操作

| 抽象操作 | 触发场景 | 核心作用 |
|---|---|---|
| `OrdinaryGetPrototypeOf(O)` | `Object.getPrototypeOf(obj)` | 读取对象的 `[[Prototype]]` 内部槽位 |
| `OrdinarySetPrototypeOf(O, V)` | `Object.setPrototypeOf(obj, proto)` | 修改 `[[Prototype]]`, 检测循环引用与可扩展性 |
| `OrdinaryGet(O, P, Receiver)` | `obj.prop` 属性读取 | 递归遍历原型链查找属性描述符 |
| `OrdinarySet(O, P, V, Receiver)` | `obj.prop = value` 属性写入 | 检查原型链上的属性描述符, 决定是否创建遮蔽属性或抛出错误 |
| `HasProperty(O, P)` | `P in obj` | 沿原型链检查属性是否存在 (含继承属性) |
| `HasOwnProperty(O, P)` | `obj.hasOwnProperty(P)` | 仅检查对象自身属性, 不沿原型链向上 |
| `CreateMethodProperty(O, P, V)` | Class 方法定义 | 在对象上创建不可枚举的方法属性 |
| `OrdinaryDefineOwnProperty(O, P, Desc)` | `Object.defineProperty()` | 创建或修改对象自身的属性描述符 |

### 6.2 V8 内部槽位

| 内部槽位 | 存在于 | 核心作用 |
|---|---|---|
| `[[Prototype]]` | 所有对象 | 指向原型对象的指针, 构成委托链, `null` 表示链终止 |
| `[[Extensible]]` | 所有对象 | 布尔值, `false` 时禁止添加新属性或修改 `[[Prototype]]` |
| `[[ConstructorKind]]` | 函数对象 | `"base"` 或 `"derived"`, 控制 `new` 时 `this` 的初始化方式 |
| `[[HomeObject]]` | 方法函数 | Class 方法中 `super` 的静态绑定目标, 在方法定义时固定 |
| `[[Call]]` | 函数对象 | 响应普通函数调用 `f()` 的内部方法 |
| `[[Construct]]` | 构造函数 | 响应 `new` 操作符的内部方法, 箭头函数无此槽位 |
