# Java 访问控制修饰符从入门到精通全景指南

**Java Access Control & Visibility Complete Guide**

> 适用规范: **JDK 21 LTS** | 受众: 零基础自学者 → 大厂技术候选人

---

## 1. 落地初体验: 四大修饰符的"物理地盘"与标准写法

### 1.1 修饰符写在哪里?

访问控制修饰符必须写在类, 属性, 方法声明的**最左侧最前面**, 格式固定, 没有例外:

```java
public class User {
    private   String name;
    protected void   walk() {}
              void   eat()  {}    // 空着不写 = default 包访问权限
    public    String getId() { return name; }
}
```

> 顺序口诀: **修饰符 → 类型 → 名字**. 修饰符永远排第一位.

---

### 1.2 四大修饰符的白话地盘规约

**`private` (私有的)** — 绝对自私.
范围死死锁在**当前这个 Class 的类体内部**. 出了这个类的大括号, 任何人都碰不到, 没有例外.

**`default` (空着不写 / 包私有权限)** — 街坊邻居.
范围锁在**同一个 package 目录内**. 只要 `.java` 文件在同一个文件夹下就能互访, 一旦跨了包目录, 编译器直接视而不见.

**`protected` (受保护的)** — 血脉特权.
在"同一个包"的基础上, 额外开了一扇侧门: **跨包的子类**可以通过继承关系进来访问. 注意: 这扇侧门只对血亲子类开放, 不对外人开放.

**`public` (公共的)** — 普天同庆.
只要对方能 `import` 导包, **任何人, 在任何地方, 无任何限制**地调用. 这是最宽泛的权限.

---

## 2. 大厂高频必考矩阵: 四大修饰符可见性全景决斗表

面试前把这张表背进脑子里, 能当桌边速查卡用.

| 修饰符 | 本类内部 | 同包其他类 | 跨包子类 | 跨包非子类 |
|--------|:--------:|:----------:|:--------:|:----------:|
| `private` | **Yes** | No | No | No |
| `default` (不写) | **Yes** | **Yes** | No | No |
| `protected` | **Yes** | **Yes** | **Yes** | No |
| `public` | **Yes** | **Yes** | **Yes** | **Yes** |

> **速记口诀**: `private` 缩到最小, 往右每列都是在已有基础上多开一扇门, 最终 `public` 全开. 权限是**单调递增**的, 没有跳跃, 没有例外.

---

## 3. 新手必踩的两大"高级语法血案大坑"

### 坑一: 跨包子类下的 `protected` 实例指针"越权"编译错

**场景推演**: `com.father.Parent` 里声明了一个 `protected` 方法, 被 `com.son.Child` 跨包继承. 然后同包里一个无关的 `Test` 类, 想通过 `Child` 的对象实例去点出这个方法.

```java
// --- com/father/Parent.java ---
package com.father;
public class Parent {
    protected void secret() {}
}
```

```java
// --- com/son/Child.java ---
package com.son;
import com.father.Parent;
public class Child extends Parent {
    public void demo() {
        secret();        // OK: 在子类类体内部调用, 血脉特权生效
        super.secret();  // OK: 同上
    }
}
```

```java
// --- com/son/Test.java ---
package com.son;
public class Test {
    public void boom() {
        Child c = new Child();
        c.secret();  // 编译报错! secret() has protected access in Parent
    }
}
```

**底层真相**: JVM 的铁律是 —— **跨包子类对 `protected` 成员的访问特权, 只能收敛在子类自身的类体内部 (用于血脉延续)**. 子类绝对不允许把这个特权"外包"给任何第三方外部类, 让它通过实例指针点出来调用. 哪怕 `Test` 和 `Child` 同处一个包里, 也没用 —— 因为 `Test` 本身不是那个继承链上的节点, 它没资格.

---

### 坑二: 方法重写 (Override) 时的"权限降级"绞杀陷阱

**语法红线**: 子类重写父类方法时, **子类方法的访问权限只能扩大, 绝对不能缩小**.

```java
// 父类
public class Animal {
    protected void breathe() {}
}

// 错误子类: 权限从 protected 降到 private
public class Dog extends Animal {
    @Override
    private void breathe() {}  // 编译报错: attempting to assign weaker access privileges
}

// 正确子类: 权限维持或放大
public class Dog extends Animal {
    @Override
    public void breathe() {}   // OK: public >= protected
}
```

**设计逻辑**: 多态的核心是"父类引用指向子类对象". 父类对外承诺了 `protected` 的可见性契约, 外部代码已经按这份契约在调用. 子类如果缩小权限, 就是单方面撕毁了父亲签下的承诺, 直接破坏**里氏替换原则 (LSP)**. 编译器在源头把这条路堵死: 父亲答应了外面的可见性契约, 儿子绝对不能反悔把门关上.

---

## 4. 工业界红线: 迪米特法则与"不可变性"的安全架构重构

### 4.1 迪米特法则 (最少知道原则, Law of Demeter)

新手写代码有一个典型坏习惯: 把所有类, 方法, 属性全写成 `public`, 美其名曰"方便". 这种做法在大厂 Code Review 里会被直接打回来.

原因很朴素: **暴露的接口越多, 系统耦合越严重**. 每一个 `public` 方法都是一份对外的契约. 契约越多, 未来重构的包袱越重. 任何一个外部调用方都可能在你不知情的情况下悄悄依赖了你随手写出的 `public` 字段. 一旦你要改动这个字段, 全链路都得跟着动, 线上 Bug 就是这么来的.

**工业界黄金原则: 权限能小则小. 用 `private` 兜底, 只在真正需要对外暴露时才逐级放开.** 大厂架构师审查代码, 看的就是这些围墙有没有开错洞, 开大了洞.

---

### 4.2 现代 Java 的封装救星: `record` 的天然防御

传统的 `public` 类配上 `setter` 方法, 会让数据对象极为脆弱:

```java
// 传统危险写法: 外部可绕过任何校验随意写入
public class Order {
    public double amount;  // order.amount = -99999; 合法通过
}
```

**现代化替代方案**: **`record`** 关键字.

> **版本声明**: `record` 于 **Java 14 首次以 Preview 形式引入 (JEP 359)**, 于 **Java 15 进行第二次 Preview (JEP 384)**, 并于 **Java 16 正式标准化 (JEP 395)**. **JDK 21 LTS** 完全支持, 已是主流工程实践的首选.

```java
// record 的天然防御: 一行锁死数据
public record Order(double amount) {}
```

`record` 在底层做了三件事:

- 所有属性隐式声明为 **`private final`**, 构造之后任何外部代码都无法写入.
- 只提供**只读访问器方法** (如 `order.amount()`), **从不生成任何 `setter` 方法**.
- 从语法层面直接锁死数据状态, 实现工业级的终极安全封装.

想使用 `Order`? 只能在构造时传值, 构造之后谁也改不了. 这才是高并发系统里数据对象应有的样子.

---

## 5. 附录: 访问控制 Code Review 红线重构三例

---

### 反面教材 1: 空着不写导致跨包不可见

**问题场景**

自定义了一个业务错误类, 声明时偷懒空着没写修饰符, 误以为默认就是 `public`:

```java
// 错误: 空着不写 = default 包访问权限, 不是 public
class BusinessException extends RuntimeException {
    BusinessException(String msg) { super(msg); }
}
```

在跨包的 Controller 层引用时, 编译器无情报错:

```java
// com.controller 包下
import com.service.BusinessException;
// 编译报错: BusinessException is not public in com.service; cannot be accessed from outside package
```

**优雅重构**

深刻理解 `default` 的物理隔离本质, 显式补全 **`public`** 关键字, 建立合法的跨包访问通道:

```java
// 正确: 显式声明 public, 任何包都可以合法导入使用
public class BusinessException extends RuntimeException {
    public BusinessException(String msg) { super(msg); }
}
```

---

### 反面教材 2: 属性 `public` 裸奔暴露

**问题场景**

类的属性全部 `public` 裸奔, 外部业务代码绕过所有校验, 随意注入非法数据, 直接破坏系统健壮性:

```java
public class Account {
    public double balance;  // 外部可以: account.balance = -1000000.0;
    public int    age;      // 外部可以: account.age = -5;
}
```

**优雅重构**

严格执行迪米特法则: 属性全部 **`private`** 锁死, 提供具备防御性业务校验的 **`public setter`** 方法, 用 `this` 精准绑定实例字段:

```java
public class Account {
    private double balance;
    private int    age;

    public void setBalance(double balance) {
        if (balance < 0) throw new IllegalArgumentException("余额不得为负.");
        this.balance = balance;
    }

    public void setAge(int age) {
        if (age < 0 || age > 150) throw new IllegalArgumentException("年龄非法.");
        this.age = age;
    }
}
```

---

### 反面教材 3: 跨包场景下通过外部指针越权调用 `protected` 方法

**问题场景**

误以为只要继承了父类, 就能在外界通过子类对象实例指针随意点出父类的 `protected` 敏感方法:

```java
// com.son 包下的外部测试类
public class Test {
    public void run() {
        Child c = new Child();
        c.secret();  // 编译报错: secret() has protected access in com.father.Parent
    }
}
```

**优雅重构**

纠正外部指针越权调用的错误姿势. 将对基类 `protected` 方法的调用重构到**子类方法体内部**进行合法封装, 再对外暴露一个 `public` 接口供外部调用, 完美捍卫继承链的物理隔离:

```java
// com/son/Child.java — 正确封装姿势
public class Child extends Parent {
    // 在子类体内部合法调用继承来的 protected 方法, 再向外暴露 public 接口
    public void expose() {
        super.secret();  // 合法: 在子类内部调用, 血脉特权生效
    }
}

// com/son/Test.java — 外部调用正确姿势
public class Test {
    public void run() {
        Child c = new Child();
        c.expose();  // OK: 调用的是子类自己的 public 接口
    }
}
```

---

> **一句话总结**: 访问控制不是语法细节, 而是**系统边界的物理围墙**. 从今天起, 把"权限能小则小, 只在必要时放开"刻进肌肉记忆. 这是大厂区分初级工程师和高级工程师最直观的代码体现.

---

*基于 **JDK 21 LTS** 规范编写 | Record 特性: Java 14 Preview → Java 15 Second Preview → **Java 16 Standardized***
