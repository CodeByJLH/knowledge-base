# 第七章: 对象、构造函数与类

> **《JavaScript 2025: 从零开始的现代指南》**
> ECMAScript 2025 (ES16) · 严格模式默认开启

---

## 目录

1. [ 属性与行为的封装](#1-属性与行为的封装)
2. [从构造函数到 Class](#2-从构造函数到Class)
3. [原型链: JavaScript 的遗传密码](#3-原型链-JavaScript 的遗传密码)
4. [Class的继承: 逻辑的延续与扩展](#4-Class的继承-逻辑的延续与扩展)
5. [字典 (Map): 高性能键值对容器](#5-字典(Map)-高性能键值对容器)
6. [对象的高级操纵与克隆](#6-对象的高级操纵与克隆)
7. [代码风格与工程建议](#7-代码风格与工程建议)
8. [附录: 对象与类速查手册](#8-附录-对象与类速查手册)

---

## 1. 属性与行为的封装

### 1.1 核心概念: 对象是什么?

在 JavaScript 的内存模型中, 对象是一块**堆内存 (Heap Memory)** 区域, 存储着一组**键值对 (key-value pairs)**。变量名持有的是指向这块堆内存的**引用 (Reference)**, 而非数据本身。

```
栈内存 (Stack)          堆内存 (Heap)
┌─────────────┐        ┌──────────────────────┐
│ user  [ref] │───────▶│ { name: "Alice",     │
└─────────────┘        │   age: 30,           │
                       │   greet: [Function]  │
                       └──────────────────────┘
```

`Note`: *理解"引用传递"是避免大量 bug 的关键。当你把对象赋值给另一个变量时, 复制的是引用, 而非对象本身。*

---

### 1.2 声明与初始化

#### 对象字面量 (Object Literal) — 最常用方式

```javascript
// 使用对象字面量创建一个用户对象
// 内存: 在堆上分配一块区域, user 变量指向它
const user = {
  name: "Alice",          // 字符串属性
  age: 30,                // 数字属性
  isAdmin: false,         // 布尔属性
  address: {              // 嵌套对象: address 也是一个引用, 指向另一块堆内存
    city: "Shanghai",
    zip: "200000"
  },
  greet() {               // 方法简写 (ES6+), 等价于 greet: function() {...}
    // this 在此处指向调用该方法的对象, 即 user 本身
    console.log(`Hello, I am ${this.name}`);
  }
};

// --- 属性访问 ---

// 点符号访问 (Dot Notation): 语义清晰, 适用于已知静态键名
console.log(user.name);           // 执行结果: "Alice"
console.log(user.address.city);   // 执行结果: "Shanghai"

// 方括号访问 (Bracket Notation): 键名为变量或非法标识符时必须使用
const key = "age";
console.log(user[key]);           // 执行结果: 30 (动态访问)
console.log(user["is-admin"]);    // 若键名含特殊字符, 必须用方括号

// 调用方法
user.greet();                     // 执行结果: "Hello, I am Alice"
```

---

### 1.3 对象的动态性与计算属性名

JavaScript 对象在创建后仍可动态增删属性, 这是其与静态语言结构体的核心差异。

#### 动态增删属性

```javascript
const config = { debug: true };

// 动态添加属性: 直接赋值即可在对象上创建新属性
config.version = "2.5.0";        // 堆内存中的对象新增了 version 键
config.author = "Team Core";

console.log(config);
// 执行结果: { debug: true, version: "2.5.0", author: "Team Core" }

// 删除属性: delete 操作符将属性从对象上彻底移除
delete config.debug;
console.log(config.debug);        // 执行结果: undefined (属性已不存在)
console.log("debug" in config);   // 执行结果: false
```

#### 计算属性名 (Computed Property Names) — 实战核心

计算属性名允许在对象字面量中使用**表达式**作为键名, 方括号内的代码会在运行时被求值。

**场景 1: 动态构建 API 请求参数**

```javascript
// 场景: 根据不同的排序字段动态构建查询对象
const sortField = "createdAt";
const sortOrder = "desc";

// [expression] 语法: 运行时对表达式求值作为键名
const queryParams = {
  page: 1,
  limit: 20,
  [`sort_${sortField}`]: sortOrder,   // 键名: "sort_createdAt", 值: "desc"
  [`filter_status`]: "active"         // 键名: "filter_status"
};

console.log(queryParams);
// 执行结果: { page: 1, limit: 20, sort_createdAt: "desc", filter_status: "active" }
```

**场景 2: 动态事件处理映射表**

```javascript
// 场景: 根据动作类型 (action type) 分发处理函数
const ACTION_PREFIX = "USER";

const handlers = {
  [`${ACTION_PREFIX}_LOGIN`]:  (payload) => console.log("Login:", payload),
  [`${ACTION_PREFIX}_LOGOUT`]: (payload) => console.log("Logout:", payload),
  [`${ACTION_PREFIX}_UPDATE`]: (payload) => console.log("Update:", payload),
};

// 根据服务器推送的事件类型动态分发
const incomingEvent = "USER_LOGIN";
handlers[incomingEvent]({ userId: 42 }); // 执行结果: "Login: { userId: 42 }"
```

**场景 3: 函数式数据合并 (Redux-style)**

```javascript
// 场景: 不可变更新对象中的某个动态键
function updateField(state, fieldName, value) {
  // 返回一个新对象 (不修改原 state), 仅覆盖指定字段
  return {
    ...state,               // 展开原有所有属性 (浅拷贝)
    [fieldName]: value      // 用计算属性名覆盖/添加目标字段
  };
}

const formState = { username: "alice", email: "a@b.com", age: 25 };
const newState = updateField(formState, "email", "alice@new.com");

console.log(newState);
// 执行结果: { username: "alice", email: "alice@new.com", age: 25 }
console.log(formState.email); // 执行结果: "a@b.com" (原对象未被修改)
```

---

### 1.4 属性描述符 (Property Descriptors)

每个对象属性在底层都附带一个**属性描述符 (Descriptor)**, 控制该属性的元级行为。这是 JavaScript 对象系统中最底层、最强大的特性之一。

#### 数据描述符的三个控制位

| 描述符 | 类型 | 默认值 (defineProperty) | 作用 |
|---|---|---|---|
| `writable` | Boolean | `false` | 控制值是否可被重新赋值 |
| `enumerable` | Boolean | `false` | 控制属性是否出现在 `for...in` / `Object.keys()` 中 |
| `configurable` | Boolean | `false` | 控制属性是否可被 `delete` 或再次 `defineProperty` 修改 |

`Note`: *字面量直接创建的属性, 三个标志位默认均为 `true`。通过 `Object.defineProperty` 创建的属性默认均为 `false`。*

```javascript
const product = {};

// Object.defineProperty(对象, 键名, 描述符对象)
// 在 product 对象上精确定义 id 属性
Object.defineProperty(product, "id", {
  value: "SKU-001",  // 属性的实际值
  writable: false,   // 禁止重新赋值 (只读)
  enumerable: true,  // 允许枚举 (出现在 Object.keys() 中)
  configurable: false // 禁止删除或再次修改描述符
});

// --- 测试 writable: false ---
// 严格模式下, 对 writable:false 的属性赋值会抛出 TypeError
try {
  product.id = "SKU-999"; // 尝试修改只读属性
} catch (e) {
  console.log(e instanceof TypeError); // 执行结果: true
  console.log(e.message);              // 执行结果: "Cannot assign to read only property 'id'..."
}
console.log(product.id); // 执行结果: "SKU-001" (值未被修改)

// --- 测试 enumerable ---
Object.defineProperty(product, "_internalCode", {
  value: "INTERNAL-42",
  enumerable: false,   // 隐藏此属性, 不出现在枚举中
  writable: true,
  configurable: true
});

console.log(Object.keys(product));        // 执行结果: ["id"] (_internalCode 不可见)
console.log(product._internalCode);       // 执行结果: "INTERNAL-42" (仍可直接访问)

// --- 读取现有属性的描述符 ---
const desc = Object.getOwnPropertyDescriptor(product, "id");
console.log(desc);
// 执行结果: { value: "SKU-001", writable: false, enumerable: true, configurable: false }

// --- 批量定义多个属性 ---
Object.defineProperties(product, {
  name:  { value: "Laptop Pro", writable: true, enumerable: true, configurable: true },
  price: { value: 9999,         writable: true, enumerable: true, configurable: true }
});
console.log(product.name);  // 执行结果: "Laptop Pro"
console.log(product.price); // 执行结果: 9999
```

---

### 1.5 存取器属性 (Getters / Setters)

存取器属性让你在"读取"或"设置"属性时执行自定义逻辑, 实现**计算属性**和**输入校验**。

```javascript
// 场景: 一个温度对象, 内部用摄氏度存储, 对外同时暴露华氏度
const temperature = {
  _celsius: 25,        // 约定: 下划线前缀表示"内部存储字段", 不直接操作

  // getter: 当访问 temperature.fahrenheit 时触发
  // 语法: get 方法名() { return 计算结果; }
  get fahrenheit() {
    // 原型查找: this -> temperature 对象 -> Object.prototype
    // this._celsius 在 temperature 对象上找到, 停止查找
    return this._celsius * 9 / 5 + 32;
  },

  // setter: 当执行 temperature.fahrenheit = 值 时触发
  // 语法: set 方法名(参数) { 执行逻辑; }
  set fahrenheit(value) {
    if (typeof value !== "number") {
      throw new TypeError("Temperature must be a number");
    }
    // 将华氏度转回摄氏度并存入内部字段
    this._celsius = (value - 32) * 5 / 9;
  },

  get celsius() {
    return this._celsius;
  },

  set celsius(value) {
    if (value < -273.15) {
      throw new RangeError("Temperature below absolute zero is not possible");
    }
    this._celsius = value;
  }
};

console.log(temperature.celsius);     // 执行结果: 25 (触发 getter)
console.log(temperature.fahrenheit);  // 执行结果: 77 (触发 getter, 25 * 9/5 + 32)

temperature.fahrenheit = 212;         // 触发 setter
console.log(temperature.celsius);     // 执行结果: 100 (setter 反向换算后存入 _celsius)

try {
  temperature.celsius = -300;         // 触发 setter 中的校验
} catch (e) {
  console.log(e.message);             // 执行结果: "Temperature below absolute zero..."
}
```

---

## 2. 从构造函数到Class

### 2.1 类比: 工业模具

> 想象你要生产 100 辆汽车。你不会手工捏出每一辆, 而是先制造一套**工业模具 (Class/Constructor)**, 然后用模具**批量压制零件 (实例化)**。
>
> - **模具 (Class)**: 定义了每辆车应有的**形状 (属性)** 和**功能 (方法)**。
> - **零件 (Instance)**: 由模具生产出的每一个具体对象, 拥有各自独立的数据。
> - **`new` 关键字**: 就是"启动冲压机"的动作。

---

### 2.2 构造函数 (Constructor Functions) — 前 ES6 的实现方式

在 ES6 之前, JavaScript 通过**普通函数 + `new` 关键字**模拟"类"。理解这个机制是理解 `Class` 语法糖背后原理的基础。

#### `new` 关键字的四个步骤

当执行 `new Fn(args)` 时, JavaScript 引擎在底层执行以下四步:

```
Step 1: 在堆内存上创建一个空对象 {}
Step 2: 将空对象的 [[Prototype]] 指向 Fn.prototype
Step 3: 将构造函数内部的 this 绑定到这个空对象, 并执行函数体
Step 4: 若函数没有显式 return 一个对象, 则自动返回 this (即新创建的对象)
```

```javascript
// 构造函数: 约定首字母大写以区别于普通函数
function Vehicle(make, model, year) {
  // Step 3 执行至此: this 已指向 Step 1 创建的空对象
  // 以下操作是在给新对象添加"自有属性 (Own Properties)"
  this.make  = make;    // 堆内存: 新对象.make = "Toyota"
  this.model = model;   // 堆内存: 新对象.model = "Corolla"
  this.year  = year;    // 堆内存: 新对象.year = 2024

  // ⚠️ 错误示范: 将方法定义在构造函数内部
  // 每次 new Vehicle() 都会在堆上创建一个全新的 Function 对象
  // 100 辆车 = 100 个独立的 describe 函数副本 -> 内存浪费!
  // this.describe = function() { ... }; // 不推荐
}

// ✅ 正确做法: 将共享方法挂载到 prototype 上
// Vehicle.prototype 是一个对象, 所有由 Vehicle 构造的实例共享同一个 describe 函数
Vehicle.prototype.describe = function () {
  // 原型查找: this 先找自身 (无 describe), 然后沿 [[Prototype]] 找到 Vehicle.prototype.describe
  return `${this.year} ${this.make} ${this.model}`;
};

// --- 实例化 ---
const car1 = new Vehicle("Toyota", "Corolla", 2024);
const car2 = new Vehicle("Honda",  "Civic",   2023);

// car1 和 car2 各自在堆上有独立的 make/model/year (自有属性)
// 但它们共享 Vehicle.prototype 上的 describe 方法 (内存优化)
console.log(car1.describe()); // 执行结果: "2024 Toyota Corolla"
console.log(car2.describe()); // 执行结果: "2023 Honda Civic"

// 验证: 两个实例的 describe 是同一个函数引用 (共享内存)
console.log(car1.describe === car2.describe); // 执行结果: true ✅

// --- 严格模式下: 不使用 new 调用构造函数会报错 ---
try {
  const broken = Vehicle("Ford", "Mustang", 2025); // 忘记写 new
  // 严格模式下 this 为 undefined, 访问 undefined.make 抛出 TypeError
} catch (e) {
  console.log(e instanceof TypeError); // 执行结果: true
}
```

---

### 2.3 现代 Class 语法 — ES6+ 的标准写法

`Class` 是构造函数模式的**语法糖 (Syntactic Sugar)**, 底层机制完全相同, 但语义更清晰、功能更强大。

`Note`: *Class 声明**不会**被提升 (Hoisting), 使用前必须先声明。且 Class 内部**自动启用严格模式**。*

#### 基础结构

```javascript
// class 关键字定义类, 首字母约定大写
class Car {
  // constructor 是特殊方法, 执行 new Car() 时自动调用
  // 职责: 初始化实例的自有属性
  constructor(make, model, year) {
    // this 指向 new 创建的新实例
    this.make  = make;
    this.model = model;
    this.year  = year;
    this._mileage = 0;   // 内部状态, 下划线表示"不建议外部直接修改"
  }

  // 类中的方法自动挂载到 Car.prototype 上 (非实例自有)
  // 内存布局: car1.[[Prototype]] === Car.prototype, Car.prototype.describe 存在
  describe() {
    return `${this.year} ${this.make} ${this.model}`;
  }

  // getter: 访问 instance.mileage 时触发
  get mileage() {
    return this._mileage;
  }

  // setter: 执行 instance.mileage = value 时触发
  set mileage(value) {
    if (value < this._mileage) {
      throw new RangeError("Mileage cannot decrease");
    }
    this._mileage = value;
  }
}

const myCar = new Car("Tesla", "Model 3", 2025);
console.log(myCar.describe());   // 执行结果: "2025 Tesla Model 3"

myCar.mileage = 500;
console.log(myCar.mileage);      // 执行结果: 500

try {
  myCar.mileage = 100;           // 尝试减少里程
} catch (e) {
  console.log(e.message);        // 执行结果: "Mileage cannot decrease"
}

// Class 语法下, 严格模式自动开启
// 不使用 new 调用 Class 会立即抛出 TypeError (无需依赖 this === undefined)
try {
  const bad = Car("Ford", "F150", 2025); // 缺少 new
} catch (e) {
  console.log(e instanceof TypeError); // 执行结果: true
  // 错误信息: "Class constructor Car cannot be invoked without 'new'"
}
```

---

### 2.4 ES2025 私有特性: `#` 前缀

私有字段 (`#field`) 是真正由语言层面强制执行的封装, 与下划线约定不同, 它在类外部**完全不可访问**。

```javascript
class BankAccount {
  // 私有字段声明: 必须在类体顶部声明 (不在 constructor 内)
  // 内存: #balance 和 #transactionLog 仅存在于该实例的私有槽 (Private Slots) 中
  #balance = 0;                    // 私有字段, 初始值 0
  #transactionLog = [];            // 私有字段, 记录所有交易
  #owner;                          // 声明但不初始化, 将在 constructor 中赋值

  constructor(owner, initialDeposit) {
    this.#owner = owner;           // 在 constructor 中为私有字段赋值
    if (initialDeposit > 0) {
      this.#balance = initialDeposit;
      this.#log("Initial deposit", initialDeposit);
    }
  }

  // 私有方法: 只能在类内部被调用
  // 不会出现在原型上, 也无法从外部访问
  #log(type, amount) {
    this.#transactionLog.push({
      type,
      amount,
      date: new Date().toISOString(),
      balanceAfter: this.#balance
    });
  }

  deposit(amount) {
    if (amount <= 0) throw new RangeError("Deposit amount must be positive");
    this.#balance += amount;       // 访问私有字段: 仅在类内部合法
    this.#log("Deposit", amount);  // 调用私有方法
    return this;                   // 支持链式调用
  }

  withdraw(amount) {
    if (amount > this.#balance) {
      throw new RangeError("Insufficient funds");
    }
    this.#balance -= amount;
    this.#log("Withdrawal", amount);
    return this;
  }

  // 公开只读 getter: 外界只能读取余额, 不能直接设置
  get balance() {
    return this.#balance;
  }

  get owner() {
    return this.#owner;
  }

  // 公开方法: 返回交易记录的只读副本 (防止外部修改内部数组)
  getStatement() {
    // structuredClone 深拷贝, 确保外部拿到的是副本而非引用
    return structuredClone(this.#transactionLog);
  }

  // 静态私有方法: 工厂方法, 在类内部使用私有静态逻辑
  static #validateOwnerName(name) {
    return typeof name === "string" && name.trim().length >= 2;
  }

  // 公开工厂方法, 内部使用私有静态方法校验
  static create(owner, initialDeposit = 0) {
    if (!BankAccount.#validateOwnerName(owner)) {
      throw new TypeError("Invalid owner name");
    }
    return new BankAccount(owner, initialDeposit);
  }
}

// --- 测试私有字段的封装性 ---
const account = BankAccount.create("Alice", 1000);

// 链式操作
account.deposit(500).deposit(200).withdraw(300);

console.log(account.balance);  // 执行结果: 1400 (1000+500+200-300)
console.log(account.owner);    // 执行结果: "Alice"

// 尝试从外部访问私有字段 -> 语法错误 (SyntaxError), 而非运行时错误
// console.log(account.#balance); // ❌ SyntaxError: Private field '#balance' must be declared in an enclosing class

// 尝试用方括号动态访问 -> undefined (私有字段不在普通属性槽中)
console.log(account["#balance"]); // 执行结果: undefined

console.log(account.getStatement().length); // 执行结果: 4 (初始存款 + 3 次操作)
```

---

### 2.5 静态成员 (Static Members)

静态属性和静态方法**属于类本身**, 不属于任何实例。常用于工厂方法、工具函数和共享配置。

```javascript
class MathUtils {
  // 静态属性: 挂载在 MathUtils 上, 而非 MathUtils.prototype 上
  // 内存: MathUtils.PI 直接存储在 MathUtils 函数对象的属性槽中
  static PI = 3.14159265358979;
  static #instanceCount = 0; // 私有静态字段: 跟踪全局实例数量

  constructor(value) {
    this.value = value;
    MathUtils.#instanceCount++; // 每次实例化, 修改类级别的私有计数器
  }

  // 静态方法: 通过 MathUtils.circleArea(r) 调用, 无需实例化
  // this 在静态方法中指向类本身 (MathUtils), 而非实例
  static circleArea(radius) {
    return MathUtils.PI * radius ** 2;
  }

  static circlePerimeter(radius) {
    return 2 * MathUtils.PI * radius;
  }

  // 静态工厂方法: 比直接 new 更具语义
  static fromDegrees(degrees) {
    return new MathUtils(degrees * (MathUtils.PI / 180));
  }

  static getInstanceCount() {
    return MathUtils.#instanceCount;
  }

  // 实例方法: 需要通过实例访问
  toFixed(digits) {
    return this.value.toFixed(digits);
  }
}

// 静态方法直接通过类名调用, 无需 new
console.log(MathUtils.circleArea(5));       // 执行结果: 78.539...
console.log(MathUtils.circlePerimeter(5));  // 执行结果: 31.415...

const radians = MathUtils.fromDegrees(90);  // 工厂方法
console.log(radians.toFixed(4));             // 执行结果: "1.5708"

console.log(MathUtils.getInstanceCount()); // 执行结果: 1

// 验证: 静态方法不在原型上, 实例无法调用
// radians.circleArea(3); // ❌ TypeError: radians.circleArea is not a function
```

---

---

## 3. 原型链: JavaScript 的遗传密码

### 3.1 原型系统的内存模型

JavaScript 的对象继承机制建立在**原型链 (Prototype Chain)** 上。每个对象都有一个内部插槽 `[[Prototype]]` (可通过 `Object.getPrototypeOf()` 访问), 指向其**原型对象**。属性查找时, 引擎沿这条链逐级向上搜索。

```
实例 (car1)                    Car.prototype                  Object.prototype       null
┌──────────────────┐          ┌────────────────────┐         ┌──────────────────┐
│ make: "Tesla"    │          │ constructor: Car    │         │ toString()       │
│ model: "Model3"  │          │ describe()          │         │ hasOwnProperty() │
│ [[Prototype]] ───┼─────────▶│ [[Prototype]] ──────┼────────▶│ valueOf()        │
└──────────────────┘          └────────────────────┘         │ [[Prototype]]:null│
                                                              └──────────────────┘
```

**属性查找路径**: `实例` → `类原型` → `Object.prototype` → `null` (未找到则返回 `undefined`)

---

### 3.2 函数的 `prototype` 属性 vs 实例的 `[[Prototype]]`

这是最容易混淆的概念, 必须区分清楚:

| 概念 | 归属 | 描述 |
|---|---|---|
| `Fn.prototype` | 函数对象的属性 | 由 `Fn` 构造的实例, 其 `[[Prototype]]` 将指向此对象 |
| `instance.[[Prototype]]` | 实例的内部插槽 | 指向其构造函数的 `prototype`, 即原型链的"上一级" |
| `Object.getPrototypeOf(obj)` | 标准 API | 获取对象的 `[[Prototype]]`, 即 `__proto__` 的标准替代 |

```javascript
class Animal {
  constructor(name) {
    this.name = name;   // 自有属性: 存储在实例对象上
  }

  // 方法挂载在 Animal.prototype 上 (所有实例共享)
  speak() {
    return `${this.name} makes a sound.`;
  }

  toString() {
    return `[Animal: ${this.name}]`;
  }
}

const dog = new Animal("Rex");

// --- 验证原型链结构 ---

// Object.getPrototypeOf(实例) 返回构造函数的 prototype
console.log(Object.getPrototypeOf(dog) === Animal.prototype);
// 执行结果: true

// Animal.prototype 的原型是 Object.prototype
console.log(Object.getPrototypeOf(Animal.prototype) === Object.prototype);
// 执行结果: true

// 原型链的终点: Object.prototype 的原型为 null
console.log(Object.getPrototypeOf(Object.prototype));
// 执行结果: null

// --- 验证属性归属 ---

// hasOwnProperty / Object.hasOwn: 检查是否为"自有属性"(不沿原型链向上查找)
console.log(Object.hasOwn(dog, "name"));   // 执行结果: true  (自有属性)
console.log(Object.hasOwn(dog, "speak"));  // 执行结果: false (在原型上, 非自有)

// in 操作符: 检查自身及整个原型链
console.log("speak" in dog);    // 执行结果: true  (在原型链上找到)
console.log("toString" in dog); // 执行结果: true  (在 Object.prototype 上找到)

// --- 性能验证: 共享内存 ---
const cat = new Animal("Whiskers");
console.log(dog.speak === cat.speak); // 执行结果: true (同一个函数引用, 共享内存)
```

---

### 3.3 原型查找的完整链路演示

```javascript
class Shape {
  constructor(color) {
    this.color = color;
  }
  area() { return 0; }  // 定义在 Shape.prototype 上
}

class Circle extends Shape {
  constructor(color, radius) {
    super(color);         // 调用 Shape.constructor, 初始化 this.color
    this.radius = radius; // Circle 实例的自有属性
  }
  // 方法定义在 Circle.prototype 上
  area() { return Math.PI * this.radius ** 2; }
}

const c = new Circle("red", 5);

/*
c 的完整原型链:
c (实例)
  └── [[Prototype]] ──▶ Circle.prototype
                           └── [[Prototype]] ──▶ Shape.prototype
                                                    └── [[Prototype]] ──▶ Object.prototype
                                                                            └── [[Prototype]] ──▶ null
*/

// 属性查找: c.color -> 在 c 自身找到 (自有属性)
console.log(c.color);   // 执行结果: "red"

// 属性查找: c.area() -> c 自身无 area -> 查 Circle.prototype 找到 -> 停止
console.log(c.area().toFixed(2));  // 执行结果: "78.54"

// 属性查找: c.toString() -> c 无 -> Circle.prototype 无 -> Shape.prototype 无 
//           -> Object.prototype 找到 toString -> 返回 "[object Object]"
console.log(c.toString()); // 执行结果: "[object Circle]" (如有自定义) 或 "[object Object]"

// instanceof: 检查原型链中是否包含指定构造函数的 prototype
console.log(c instanceof Circle); // 执行结果: true  (Circle.prototype 在链上)
console.log(c instanceof Shape);  // 执行结果: true  (Shape.prototype 在链上)
console.log(c instanceof Object); // 执行结果: true  (Object.prototype 在链上)
```

---

### 3.4 性能优化: 方法应挂载在原型上

```javascript
// ❌ 反模式: 每次 new 都在堆上创建独立的函数对象
class BadExample {
  constructor(value) {
    this.value = value;
    // 箭头函数作为实例属性: 每个实例独占一个 Function 对象
    this.show = () => console.log(this.value);
    this.compute = () => this.value * 2;
  }
}

// ✅ 正确模式: 方法定义在类体中, 自动挂载到 prototype
class GoodExample {
  constructor(value) {
    this.value = value;
    // 仅存储数据作为自有属性
  }
  // 方法在 GoodExample.prototype 上, 所有实例共享同一个 Function 对象
  show()    { console.log(this.value); }
  compute() { return this.value * 2;   }
}

// 内存对比: 创建 10000 个实例
const badInstances  = Array.from({ length: 10000 }, (_, i) => new BadExample(i));
const goodInstances = Array.from({ length: 10000 }, (_, i) => new GoodExample(i));

// BadExample: 堆上存在 10000 个 show + 10000 个 compute = 20000 个 Function 对象
// GoodExample: 堆上仅存在 1 个 show + 1 个 compute (在 prototype 上)

console.log(badInstances[0].show === badInstances[1].show);   // 执行结果: false (不同引用)
console.log(goodInstances[0].show === goodInstances[1].show); // 执行结果: true  (相同引用)
```

---

### 3.5 原型修改禁忌

```javascript
const obj = {};

// ❌ 直接操作 __proto__: 已废弃, 触发 V8 引擎内部 C++ 对象形状 (Shape/Hidden Class) 变更
// 这会导致 V8 放弃对该对象的 JIT 优化, 性能下降可达 1000 倍
obj.__proto__ = { customMethod() {} }; // 危险操作!

// ✅ 创建时指定原型: 性能最优
const base = { customMethod() { return "base"; } };
const derived = Object.create(base);  // derived.[[Prototype]] === base
console.log(derived.customMethod());  // 执行结果: "base" (原型链查找)

// ✅ 若必须动态修改原型, 使用标准 API
// Object.setPrototypeOf 仍有性能影响, 但比 __proto__ 稍好
// 最佳实践: 在设计阶段确定继承关系, 避免运行时修改
```

`Note`: *V8 引擎为每个对象维护一个隐藏类 (Hidden Class) 来优化属性访问。修改 `[[Prototype]]` 会强制引擎丢弃优化信息并重建, 这是严重的性能反模式。*

---

## 4. Class的继承: 逻辑的延续与扩展

### 4.1 `extends` 关键字

```javascript
// 基类 (父类): 定义所有"员工"共有的属性和行为
class Employee {
  constructor(name, department, salary) {
    this.name       = name;
    this.department = department;
    this.#salary    = salary;   // 私有字段在子类中也不可直接访问
  }

  #salary;

  // 公开 getter: 子类通过此方式间接访问父类私有字段
  get salary() { return this.#salary; }

  set salary(value) {
    if (value < 0) throw new RangeError("Salary cannot be negative");
    this.#salary = value;
  }

  introduce() {
    return `Hi, I'm ${this.name} from ${this.department}.`;
  }

  getAnnualCost() {
    return this.#salary * 12;
  }
}

// 派生类 (子类): 使用 extends 继承 Employee
class Manager extends Employee {
  // constructor 中必须在访问 this 之前调用 super()
  // super() 相当于执行父类的 constructor, 初始化父类部分
  constructor(name, department, salary, teamSize) {
    super(name, department, salary); // Step 1: 调用父类 constructor
    // Step 2: super() 返回后才可使用 this
    this.teamSize = teamSize;        // Manager 特有的自有属性
    this.#bonus   = salary * 0.2;   // Manager 私有字段
  }

  #bonus;

  get bonus() { return this.#bonus; }

  // 方法重写 (Overriding): 覆盖父类的同名方法
  // 引擎: 在 Manager.prototype 上找到 introduce, 无需向上查找 Employee.prototype
  introduce() {
    // super.introduce() 显式调用父类版本, 在此基础上扩展
    const base = super.introduce();
    return `${base} I manage a team of ${this.teamSize}.`;
  }

  // Manager 特有方法
  getAnnualCost() {
    // super.getAnnualCost() 调用父类方法获取基础薪资成本
    return super.getAnnualCost() + this.#bonus * 12;
  }
}
```

---

### 4.2 `super` 的调用规则

```javascript
// 在 constructor 中: super() 必须在 this 之前调用
class A {
  constructor(x) { this.x = x; }
}

class B extends A {
  constructor(x, y) {
    // 错误示范:
    // this.y = y;  // ❌ ReferenceError: Must call super constructor before accessing 'this'
    
    super(x);      // ✅ 必须先调用 super()
    this.y = y;    // super() 之后才可使用 this
  }
}

// 在方法中: super.method() 调用父类原型上的同名方法
class C extends A {
  describe() {
    // super.describe 在 A.prototype 上查找 describe 方法
    // 若 A.prototype 无 describe, 继续向 Object.prototype 查找
    return `C: x=${this.x}`;
  }
}

const b = new B(1, 2);
console.log(b.x, b.y); // 执行结果: 1 2

const manager = new Manager("Carol", "Engineering", 20000, 8);
console.log(manager.introduce());
// 执行结果: "Hi, I'm Carol from Engineering. I manage a team of 8."
console.log(manager.getAnnualCost()); // 执行结果: 288000 (20000*12 + 4000*12)
console.log(manager instanceof Employee); // 执行结果: true
console.log(manager instanceof Manager);  // 执行结果: true
```

---

### 4.3 抽象类模拟 — `new.target` 校验

JavaScript 没有原生的 `abstract` 关键字, 但可以利用 `new.target` 元属性模拟抽象类行为。

`new.target` 在普通函数/constructor 中引用被 `new` 调用的构造函数本身。若没有 `new` 则为 `undefined`。

```javascript
// 模拟抽象基类: 不允许直接实例化, 只能被继承
class AbstractShape {
  constructor(color) {
    // new.target: 当前被 new 调用的构造函数
    // 若直接 new AbstractShape(), new.target === AbstractShape -> 拒绝
    // 若 new Circle(...) 间接调用 super(), new.target === Circle -> 允许
    if (new.target === AbstractShape) {
      throw new TypeError(
        `[AbstractShape] Cannot instantiate abstract class directly. ` +
        `Use a concrete subclass like Circle or Rectangle.`
      );
    }
    this.color = color;
  }

  // 模拟抽象方法: 强制子类必须实现
  area() {
    throw new Error(
      `[AbstractShape] Abstract method 'area()' must be implemented by ${new.target?.name ?? "subclass"}`
    );
  }

  perimeter() {
    throw new Error(`[AbstractShape] Abstract method 'perimeter()' must be implemented`);
  }

  // 非抽象的共享方法
  describe() {
    // 此处 this.area() 和 this.perimeter() 会查找子类重写版本 (多态)
    return `A ${this.color} shape with area=${this.area().toFixed(2)}, perimeter=${this.perimeter().toFixed(2)}`;
  }
}

// 具体实现类 (Concrete Class)
class Circle extends AbstractShape {
  constructor(color, radius) {
    super(color);           // new.target === Circle, 通过校验
    this.radius = radius;
  }

  area()      { return Math.PI * this.radius ** 2; }
  perimeter() { return 2 * Math.PI * this.radius;  }
}

class Rectangle extends AbstractShape {
  constructor(color, width, height) {
    super(color);
    this.width  = width;
    this.height = height;
  }

  area()      { return this.width * this.height;          }
  perimeter() { return 2 * (this.width + this.height);    }
}

// --- 测试 ---

// 直接实例化抽象类 -> 抛出 TypeError
try {
  const s = new AbstractShape("red");
} catch (e) {
  console.log(e.message); // 执行结果: "[AbstractShape] Cannot instantiate abstract class directly..."
}

// 通过子类实例化 -> 正常工作
const circle = new Circle("blue", 5);
console.log(circle.describe());
// 执行结果: "A blue shape with area=78.54, perimeter=31.42"

const rect = new Rectangle("green", 4, 6);
console.log(rect.describe());
// 执行结果: "A green shape with area=24.00, perimeter=20.00"

// 多态: 统一接口处理不同类型
const shapes = [circle, rect, new Circle("yellow", 3)];
const totalArea = shapes.reduce((sum, s) => sum + s.area(), 0);
console.log(totalArea.toFixed(2)); // 执行结果: "130.83"
```


---

## 5. 字典(Map): 高性能键值对容器

### 5.1 为什么需要 Map?

普通对象 (`{}`) 的键只能是**字符串**或 **Symbol**。`Map` 支持任意类型作为键 (包括对象、函数、NaN 等), 且保证**插入顺序**。

---

### 5.2 基本声明与核心 API

```javascript
// 初始化: 可传入 [key, value] 迭代器作为初始数据
// 内存: Map 内部维护一个有序的条目列表 (类似链表结构)
const inventory = new Map([
  ["apple",  { count: 100, price: 3.5 }],
  ["banana", { count: 50,  price: 2.0 }],
  ["cherry", { count: 200, price: 8.0 }]
]);

// set(key, value): 添加或更新键值对, 返回 Map 本身 (支持链式)
inventory
  .set("date",  { count: 30,  price: 15.0 })  // 新增
  .set("apple", { count: 110, price: 3.5  });  // 更新已有键

// get(key): 按键取值, 不存在返回 undefined
console.log(inventory.get("banana")); // 执行结果: { count: 50, price: 2.0 }
console.log(inventory.get("grape"));  // 执行结果: undefined

// has(key): 检查键是否存在, 返回 boolean
console.log(inventory.has("cherry")); // 执行结果: true
console.log(inventory.has("grape"));  // 执行结果: false

// size: 属性 (非方法), 返回条目数量
console.log(inventory.size);          // 执行结果: 4

// delete(key): 删除指定键, 成功返回 true, 不存在返回 false
console.log(inventory.delete("date")); // 执行结果: true
console.log(inventory.size);           // 执行结果: 3

// --- 迭代 ---

// keys(): 返回键的迭代器
for (const key of inventory.keys()) {
  process.stdout.write(key + " "); // 执行结果: "apple banana cherry " (保持插入顺序)
}

// values(): 返回值的迭代器
for (const val of inventory.values()) {
  process.stdout.write(val.count + " "); // 执行结果: "110 50 200 "
}

// entries(): 返回 [key, value] 迭代器 (默认行为, 与 for...of 直接遍历等价)
for (const [fruit, data] of inventory) {  // 解构赋值
  console.log(`${fruit}: $${data.price}`);
}
// 执行结果:
// apple: $3.5
// banana: $2
// cherry: $8

// forEach: 类似数组
inventory.forEach((value, key) => {       // 注意: 参数顺序是 value, key (与 Array.forEach 不同)
  console.log(`${key} has ${value.count} units`);
});

// clear(): 清空所有条目
// inventory.clear();
// console.log(inventory.size); // 执行结果: 0
```

---

### 5.3 任意类型键 — Map 的核心优势

```javascript
// 场景: 用 DOM 元素或对象作为键, 建立关联元数据
const userMetadata = new Map();

const user1 = { id: 1, name: "Alice" };
const user2 = { id: 2, name: "Bob" };

// 用对象作为键: 普通对象做不到这一点 ({} 键会被转换为字符串 "[object Object]")
userMetadata.set(user1, { lastLogin: "2025-01-10", sessionCount: 42 });
userMetadata.set(user2, { lastLogin: "2025-01-09", sessionCount: 7  });

console.log(userMetadata.get(user1));
// 执行结果: { lastLogin: "2025-01-10", sessionCount: 42 }

// 用函数作为键
const fn1 = () => "handler1";
const fn2 = () => "handler2";
const eventHandlers = new Map();
eventHandlers.set(fn1, { priority: 1, active: true  });
eventHandlers.set(fn2, { priority: 2, active: false });
console.log(eventHandlers.get(fn1)); // 执行结果: { priority: 1, active: true }

// Map 正确处理 NaN 作为键 (普通对象中 NaN 会转字符串)
const edgeCases = new Map();
edgeCases.set(NaN, "not a number");
console.log(edgeCases.get(NaN));     // 执行结果: "not a number" ✅
```

---

### 5.4 ES2025 增强: `Map.groupBy()` 数据分组

```javascript
// 数据集: 员工列表
const employees = [
  { name: "Alice",   dept: "Engineering", level: "Senior" },
  { name: "Bob",     dept: "Marketing",   level: "Junior" },
  { name: "Carol",   dept: "Engineering", level: "Lead"   },
  { name: "David",   dept: "Marketing",   level: "Senior" },
  { name: "Eve",     dept: "Engineering", level: "Junior" },
  { name: "Frank",   dept: "HR",          level: "Senior" },
];

// Map.groupBy(iterable, keySelector):
// 按 keySelector 函数的返回值分组, 返回一个 Map
// 键: 分组依据 (dept 字符串), 值: 属于该分组的元素数组
const byDept = Map.groupBy(employees, (emp) => emp.dept);

console.log(byDept.get("Engineering"));
// 执行结果: [
//   { name: "Alice", dept: "Engineering", level: "Senior" },
//   { name: "Carol", dept: "Engineering", level: "Lead" },
//   { name: "Eve",   dept: "Engineering", level: "Junior" }
// ]

console.log(byDept.size); // 执行结果: 3 (Engineering, Marketing, HR)

// 多级分组: 先按部门, 再按级别
const byDeptAndLevel = Map.groupBy(employees, (emp) => `${emp.dept}::${emp.level}`);
console.log([...byDeptAndLevel.keys()]);
// 执行结果: ["Engineering::Senior", "Marketing::Junior", ...]

// 对比: Object.groupBy 返回的是普通对象 (键只能是字符串)
const byDeptObj = Object.groupBy(employees, (emp) => emp.dept);
console.log(byDeptObj["Engineering"].length); // 执行结果: 3
```

---

### 5.5 Object vs Map 全维度对比

| 维度 | 普通对象 `{}` | `Map` |
|---|---|---|
| **键的类型** | 仅 String / Symbol | 任意类型 (对象、函数、NaN 等) |
| **键的顺序** | 整数键优先, 其余按插入顺序 | 严格按插入顺序 |
| **大小** | 需 `Object.keys().length` | 直接读 `.size` 属性 |
| **迭代** | 需 `Object.entries()` 转换 | 原生可迭代 (for...of) |
| **原型污染** | 继承 Object.prototype 的键 | 无原型链干扰 |
| **序列化** | `JSON.stringify()` 原生支持 | 需手动转换 |
| **性能 (频繁增删)** | ⚠️ 较慢 (Hidden Class 重建) | ✅ 经过优化, 更快 |
| **内存泄漏风险** | 对象键被转字符串, 无引用问题 | 强引用键 (用 WeakMap 可避免) |
| **适用场景** | 结构化记录, 配置对象, JSON 数据 | 高频查改字典, 任意类型键映射 |

**决策指南**:
- 用 `Object`: 需要 JSON 序列化、表示固定结构的业务实体 (User, Product 等)
- 用 `Map`: 键类型不确定、需要高频增删、需要维护插入顺序的字典

---

### 5.6 内存泄漏警告: Map vs WeakMap

```javascript
// ⚠️ 内存泄漏场景: 用 Map 存储 DOM 元素关联数据
// Map 持有对元素的强引用, 即使 DOM 从页面移除, 内存也不会释放

const cache = new Map();
// 假设 element 是一个 DOM 节点
// cache.set(element, largeData);
// element = null;      // 即使置空, Map 仍持有引用 -> 内存泄漏!

// ✅ 解决方案: WeakMap (弱引用, 不阻止 GC 回收)
const weakCache = new WeakMap();
// weakCache.set(element, largeData);
// element = null;  // GC 可以回收 element 及关联的 largeData

// WeakMap 的限制: 键必须是对象, 不可迭代, 无 size 属性
// 适用场景: 缓存 DOM 节点关联数据、私有数据存储 (ES2022 私有字段出现前的方案)
```

---

## 6. 对象的高级操纵与克隆

### 6.1 深拷贝 vs 浅拷贝

**浅拷贝 (Shallow Clone)**: 仅复制顶层属性。若属性值为对象 (引用类型), 复制的是引用, 双方仍指向同一块堆内存。

**深拷贝 (Deep Clone)**: 递归复制所有层级, 两个对象完全独立, 互不影响。

```javascript
const original = {
  name: "Alice",
  scores: [95, 88, 72],       // 引用类型: 数组
  address: {                   // 引用类型: 嵌套对象
    city: "Shanghai",
    coords: { lat: 31.2, lng: 121.5 }
  }
};

// --- 浅拷贝: 展开运算符 (Spread Operator) ---
const shallow = { ...original };

// 验证: 顶层属性是独立的
shallow.name = "Bob";
console.log(original.name); // 执行结果: "Alice" (原始值类型, 独立)

// 验证: 深层引用类型仍是共享的
shallow.scores.push(100);
console.log(original.scores); // 执行结果: [95, 88, 72, 100] ⚠️ 原对象被污染!

shallow.address.city = "Beijing";
console.log(original.address.city); // 执行结果: "Beijing" ⚠️ 原对象被污染!

// --- 深拷贝: structuredClone() (ES2022+, Node 17+) ---
// 重新获取未污染的原始对象
const clean = {
  name: "Alice",
  scores: [95, 88, 72],
  address: { city: "Shanghai", coords: { lat: 31.2, lng: 121.5 } }
};

// structuredClone 使用"结构化克隆算法", 递归克隆所有层级
// 内存: 在堆上创建全新的对象树, 与原对象完全隔离
const deep = structuredClone(clean);

deep.scores.push(100);
console.log(clean.scores);     // 执行结果: [95, 88, 72] ✅ 原对象不受影响

deep.address.city = "Beijing";
console.log(clean.address.city); // 执行结果: "Shanghai" ✅ 原对象不受影响

// --- structuredClone 支持的复杂类型 ---
const complexObj = {
  date:   new Date("2025-01-01"),  // Date 对象
  map:    new Map([["a", 1]]),     // Map
  set:    new Set([1, 2, 3]),      // Set
  buffer: new ArrayBuffer(8),      // ArrayBuffer
  regex:  /hello/gi,               // RegExp
};

const clonedComplex = structuredClone(complexObj);
console.log(clonedComplex.date instanceof Date);         // 执行结果: true ✅
console.log(clonedComplex.map instanceof Map);           // 执行结果: true ✅
console.log(clonedComplex.date === complexObj.date);     // 执行结果: false (独立副本)

// ⚠️ structuredClone 的限制: 不支持 Function, Symbol, DOM 节点
// const withFn = { fn: () => "hello" };
// structuredClone(withFn); // ❌ DataCloneError: () => "hello" could not be cloned
```

---

### 6.2 `Object.hasOwn()` — 现代属性检测

```javascript
// 为什么不用 hasOwnProperty?
// 1. 对象可能覆盖 hasOwnProperty (原型污染攻击)
// 2. Object.create(null) 创建的对象无 hasOwnProperty 方法
// 3. Object.hasOwn 是静态方法, 更安全、更简洁

const malicious = {
  hasOwnProperty: () => true  // ⚠️ 覆盖了原型方法
};
// malicious.hasOwnProperty("anything") // 执行结果: true (不可信!)

// ✅ 使用 Object.hasOwn (ES2022): 不受实例方法覆盖影响
console.log(Object.hasOwn(malicious, "hasOwnProperty")); // 执行结果: true (准确)
console.log(Object.hasOwn(malicious, "name"));           // 执行结果: false (准确)

// 对 Object.create(null) 创建的"纯字典"也有效
const pureDict = Object.create(null); // [[Prototype]] = null, 无任何原型方法
pureDict.key = "value";

// pureDict.hasOwnProperty("key"); // ❌ TypeError: pureDict.hasOwnProperty is not a function
console.log(Object.hasOwn(pureDict, "key")); // ✅ 执行结果: true
```

---

### 6.3 对象完整性封装

```javascript
// Object.freeze(): "深度只读" (实际是浅层冻结)
// 效果: writable=false, configurable=false, 且不能添加新属性
const CONFIG = Object.freeze({
  API_URL:  "https://api.example.com",
  TIMEOUT:  5000,
  RETRIES:  3,
  headers:  { "Content-Type": "application/json" }  // 注意: 嵌套对象未被冻结!
});

// 严格模式下, 修改冻结对象的属性会抛出 TypeError
try {
  CONFIG.TIMEOUT = 10000;   // ❌ 尝试修改已冻结属性
} catch (e) {
  console.log(e instanceof TypeError); // 执行结果: true
}
console.log(CONFIG.TIMEOUT); // 执行结果: 5000 (未被修改)

// ⚠️ freeze 是浅层的: 嵌套对象未被保护
CONFIG.headers["Authorization"] = "Bearer token"; // 不报错!
console.log(CONFIG.headers); // 执行结果: { "Content-Type": "...", "Authorization": "..." }

// 检测冻结状态
console.log(Object.isFrozen(CONFIG)); // 执行结果: true

// --- Object.seal(): "可修改值, 但不可增删属性" ---
const session = Object.seal({
  userId: 42,
  token:  "abc123",
  expiry: Date.now() + 3600000
});

session.token = "xyz789";    // ✅ 允许修改已有属性的值
try {
  session.newField = "extra"; // ❌ 不允许添加新属性
} catch (e) {
  console.log(e instanceof TypeError); // 执行结果: true
}
console.log(Object.isSealed(session)); // 执行结果: true

// --- 对比表 ---
// | 操作         | freeze | seal  | 普通对象 |
// |------------|--------|-------|--------|
// | 读取属性     | ✅      | ✅    | ✅      |
// | 修改属性值   | ❌      | ✅    | ✅      |
// | 添加新属性   | ❌      | ❌    | ✅      |
// | 删除属性     | ❌      | ❌    | ✅      |
```

---

## 7. 代码风格与工程建议

### 7.1 优先使用 Class 而非构造函数
尽管底层都是原型链机制，但 `class` 语法提供了更严格的约束（例如：必须使用 `new` 调用、内部自动开启严格模式）和更清晰的继承语义。除非你需要维护极老旧的代码库，否则在现代 JavaScript 开发中请全面拥抱 Class 语法。

### 7.2 拥抱现代内置 API，拒绝低效的 Workaround
- **深拷贝**：彻底抛弃 `JSON.parse(JSON.stringify(obj))` 这种存在诸多局限性（丢失函数、破坏 Date/Map 对象、无法处理循环引用）的黑魔法。现代浏览器和 Node.js 环境请一律使用原生 `structuredClone()`。
- **属性检测**：使用 `Object.hasOwn(obj, prop)` 替代 `obj.hasOwnProperty(prop)`，彻底杜绝原型污染导致的运行时报错风险。

### 7.3 组合优于继承 (Composition over Inheritance)
面向对象编程中最常见的误区就是过度设计极其复杂的继承树。深度继承（超过 3 层）会导致代码脆弱且极其难以追踪（所谓的"大猩猩/香蕉问题"：你只想要一个香蕉，结果拿到了一只拿着香蕉的大猩猩，以及整片丛林）。
- 当对象之间是强 **"is-a"（是一个）** 关系时，使用继承（例如 `Dog extends Animal`）。
- 当对象之间是 **"has-a"（有一个）** 或 **"can-do"（能做某事）** 关系时，优先考虑组合（将功能拆分成独立的类或对象，通过属性注入）。

### 7.4 严禁污染内置对象原型
永远不要向 `Array.prototype`、`Object.prototype` 或 `String.prototype` 挂载自定义方法（例如 `Array.prototype.last = function() {...}`）。这会导致全局作用域污染，引发不可预知的 Bug，在团队协作中是绝对的反模式，并且极易与未来的 ECMAScript 标准规范发生冲突。

---

## 8. 附录: 对象与类速查手册

### 8.1 常用 Object 静态方法
| 方法                         | 描述                                         | 返回值 / 效果          |
| ---------------------------- | -------------------------------------------- | ---------------------- |
| `Object.keys(obj)`           | 获取对象所有可枚举的**自有属性名**           | `Array<String>`        |
| `Object.values(obj)`         | 获取对象所有可枚举的**自有属性值**           | `Array<any>`           |
| `Object.entries(obj)`        | 获取对象所有可枚举的**自有键值对**           | `Array<[String, any]>` |
| `Object.fromEntries(arr)`    | 将键值对数组（或 Map 迭代器）还原为对象      | `Object`               |
| `Object.assign(tar, ...src)` | 将一个或多个源对象**浅拷贝**合并到目标对象   | `Object` (修改了 tar)  |
| `Object.hasOwn(obj, key)`    | ES2022: 判断对象是否拥有指定的**自有属性**   | `Boolean`              |
| `Object.freeze(obj)`         | **浅冻结**对象：不可修改值、不可增删属性     | 冻结后的 `Object`      |
| `Object.seal(obj)`           | **浅封闭**对象：允许修改已有值、不可增删属性 | 封闭后的 `Object`      |
| `Object.getPrototypeOf(obj)` | 获取对象的原型（`[[Prototype]]` 内部插槽）   | 原型对象或 `null`      |

### 8.2 Class 语法全景速查表
```javascript
class ModernClass extends BaseClass {
  // 1. 字段声明 (Field Declarations)
  publicField = "公开数据";      // 实例化时自动挂载为自有属性
  #privateField = "私有数据";    // 仅类内部可见, 外部无法通过任何方式访问
  static staticField = "静态数据"; // 挂载在 ModernClass 本身上

  // 2. 构造函数
  constructor(value) {
    super();                   // 继承场景下, 必须在调用 this 前调用 super()
    this.publicField = value;
  }

  // 3. 存取器属性 (Getters / Setters)
  get data() { return this.#privateField; }
  set data(val) { this.#privateField = val; }

  // 4. 实例方法 (挂载在 ModernClass.prototype 上)
  publicMethod() { 
    return `访问: ${this.publicField}`; 
  }

  // 5. 私有方法 (仅类内部方法可互相调用)
  #privateMethod() { 
    return this.#privateField; 
  }

  // 6. 静态方法 (通过 ModernClass.staticMethod() 调用, this 指向类本身)
  static staticMethod() { 
    return ModernClass.staticField; 
  }
}
