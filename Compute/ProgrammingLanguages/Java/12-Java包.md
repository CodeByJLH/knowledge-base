# Java 包机制零基础通关、访问权限防线与工业级命名全景指南

**Java Packages: Private Namespace & Accessibility Defense**

> 适用规范: **JDK 21 LTS** | 目标读者: 零基础但追求顶级技术素养的 Java 工程师

---

## 1. 物理空间的划界: 什么是 Java 的包机制与其底层映射机制

### 1.1 包的本质: 顶级命名空间管理机制

**包 (Package)** 是 Java 语言在源码与字节码层面提供的顶级物理命名空间 (Namespace) 管理机制. 它要解决的核心工程问题直接而残酷: 在一个由数十个团队协同构建的大型系统中, `User` 类、`Order` 类、`Config` 类这类高频类名必然在不同团队的代码库中大量重复出现. 没有包机制作为命名空间隔离屏障, 这些同名类在 JVM 统一的类加载空间里将发生惨烈的名字碰撞 (Name Collision), 整个系统彻底无法构建.

包机制从根本上为每个类打上一个全局唯一的**命名空间前缀**, 确保 `com.amazon.auth.User` 与 `com.google.api.User` 在 JVM 的整个类加载宇宙中永远是两个地址迥异、毫不相干的独立实体.

### 1.2 包声明: 必须是源文件的绝对第一行有效语句

如果一个类属于某个包, 那么在 `.java` 源文件中, **`package` 声明语句必须出现在文件的绝对第一行有效代码位置** (文件级注释和空行除外). 该约束由 **Java 语言规范 (JLS, Java Language Specification)** 在语法层面强制执行, `package` 声明之前不允许出现任何其他有效执行语句.

```java
// 合法: 注释在 package 之前是被允许的
package com.hooli.pay;

public class PaymentGateway {
}
```

```java
// 致命错误: import 出现在 package 声明之前, javac 直接熔断
import java.util.List;
package com.hooli.pay; // 编译错误: class, interface, or enum expected
```

包路径的命名惯例遵循工业界通行的**倒置域名规范 (Reverse Domain Notation)**: 以组织的互联网域名倒序作为包名前缀 (如 `com.hooli`、`org.apache`、`io.netty`), 后接项目名、子系统名与模块名, 全部使用小写字母, 以 `.` 作为层级分隔符.

### 1.3 文件系统映射: JVM 类加载器的物理硬指针

这是绝大多数初学者最容易忽略的致命细节. Java 的包机制与操作系统的文件目录系统之间存在一条由 **JVM 类加载器 (ClassLoader)** 强制绑定的物理映射铁律:

**一个类的 `package` 声明路径, 必须与该类编译后生成的 `.class` 文件在磁盘上的存储目录路径一一对应.**

| 包声明语句 | `.class` 文件必须存放的磁盘目录 |
|---|---|
| `package com.hooli.pay;` | `com/hooli/pay/PaymentGateway.class` |
| `package org.apache.http;` | `org/apache/http/HttpClient.class` |
| `package io.netty.channel;` | `io/netty/channel/Channel.class` |

当 JVM 需要加载 `com.hooli.pay.PaymentGateway` 这个类时, 类加载器将把**全限定类名 (Fully Qualified Class Name)** 中的 `.` 全部替换为操作系统的路径分隔符 (`/` 或 `\`), 然后在**类路径 (Classpath)** 下按此路径精确定位 `.class` 文件. 如果包声明与物理目录存在任何错位, JVM 在运行时将直接抛出 `java.lang.ClassNotFoundException` 或 `java.lang.NoClassDefFoundError`, 程序当场崩溃, 没有任何容错余地.

现代构建工具 (**Maven**、**Gradle**) 在执行 `javac` 编译时会自动将 `.class` 文件输出到与包路径对应的目录结构中 (通常是 `target/classes/` 或 `build/classes/` 下), 这个自动化过程的底层本质正是在严格遵守上述物理映射铁律.

---

## 2. 类的主权身份证: 全限定类名与 `import` 导包的静态真相

### 2.1 全限定类名: JVM 眼中类的唯一物理身份

在 **JVM (Java Virtual Machine)** 的运行时字节码世界里, 根本不存在孤立的 `String`、`User` 或 `Order` 这样的简短类名. JVM 识别和加载任何一个类的唯一依据, 是该类的**全限定类名 (Fully Qualified Class Name, FQCN)**.

**全限定类名 = 包路径 + "." + 简单类名**

```
java.lang.String
java.util.ArrayList
com.amazon.auth.User
org.springframework.web.servlet.DispatcherServlet
```

这串字符串是 JVM 在整个类加载宇宙中唯一且永久的类身份证. 字节码层面的 `CONSTANT_Class_info` 常量池条目、方法描述符、字段描述符, 全部使用 FQCN (以 `/` 替代 `.` 的内部形式) 来精确引用类型, 没有任何"简称"或"别名".

### 2.2 `import` 的本质: 编译器的地址缩写映射表

初学者最常见的致命误区是认为 `import` 类似于 C 语言的 `#include`, 是把其他文件的代码"复制粘贴"进来. 这个认知是彻底错误的. **`import` 声明对程序的运行时行为和字节码内容没有任何影响.**

**`import` 的唯一作用**: 在编译期 (Compile-time) 向 Java 编译器 (`javac`) 注册一张"类名简写 → 全限定类名"的地址缩写映射表, 让程序员在源码中写 `ArrayList` 时, 编译器能够自动将其展开为 `java.util.ArrayList` 并写入字节码. 仅此而已.

```java
package com.hooli.pay;

import java.util.ArrayList; // 告知编译器: "ArrayList" → "java.util.ArrayList"

public class Invoice {
    // 源码里写 ArrayList, 编译后字节码里写的是 java.util.ArrayList
    ArrayList<String> items = new ArrayList<>();
}
```

不使用 `import` 也完全可以正常编译和运行, 只是每次都必须写出完整的全限定类名:

```java
package com.hooli.pay;

public class Invoice {
    java.util.ArrayList<String> items = new java.util.ArrayList<>();
}
```

两段代码编译后产生的字节码在类型引用层面完全等价. `import` 只是服务于开发者可读性的源码层工具, 对 JVM 完全透明.

### 2.3 同名类的修罗场: `import` 机制的强制熔断

工业级场景中最典型的 `import` 熔断案例: 如果在同一个类中需要同时使用 `java.util.Date` (通用日期类) 和 `java.sql.Date` (数据库 SQL 日期类), 编译器将立即陷入名字消解歧义 (Name Disambiguation) 困境.

**解决方案只有一条铁律: `import` 只能声明其中一个, 另一个在代码中必须全程使用全限定类名书写, 没有任何捷径.**

```java
package com.hooli.pay;

import java.util.Date; // 仅注册 java.util.Date 的简写映射

public class PayRecord {
    Date createTime = new Date(); // 合法: 指向 java.util.Date

    // java.sql.Date 无简写映射, 必须写全限定名
    java.sql.Date settlementDate = new java.sql.Date(System.currentTimeMillis());
}
```

试图在同一个文件中同时 `import java.util.Date` 和 `import java.sql.Date` 将直接触发编译器报错: `The import java.sql.Date conflicts with another import statement`. 编译器无法处理两个映射到同一简称的全限定名共存的歧义状态.

---

## 3. 特权阶层与静态飞地: `java.lang` 的天生豁免与 `import static` 静态导入

### 3.1 `java.lang` 的免死金牌: 编译器的无条件隐式导入

Java 程序员每天都在使用 `System.out.println()`、`String`、`Integer`、`Math` 等类, 却从未需要显式书写任何 `import` 语句. 原因只有一个:

**Java 编译器 (`javac`) 在编译任意 `.java` 文件时, 会无条件地、自动地、隐式地向该文件注入 `import java.lang.*;` 这条通配符导入声明.**

`java.lang` 包是 Java 平台定义的**核心生存包 (Core Survival Package)**, 它承载了 Java 语言运行所依赖的最基础、最高频的核心类型:

| 类 / 接口 | 职责 |
|---|---|
| `java.lang.Object` | 一切 Java 类的根祖先 |
| `java.lang.String` | 不可变字符串 |
| `java.lang.System` | JVM 系统级交互接口 |
| `java.lang.Math` | 数学运算工具集 |
| `java.lang.Thread` | 线程 |
| `java.lang.Runnable` | 函数式接口: 线程任务 |
| `java.lang.Integer` 等包装类 | 基本类型的对象封装 |

这条隐式导入规则由 **JLS §7.5.5** 明确规定. 任何开发者都无法通过显式代码禁用或覆盖这一行为.

### 3.2 `import static` 静态导入: 瞄准静态成员的精确制导

> **版本基准**: **`import static` 自 Java 5 正式标准化 (Standardized in Java SE 5, JSR-201)**. 该特性未经预览阶段, 直接作为正式语言特性随 Java 5 发布, 在 **JDK 21** 中完整保留. (注: 此特性早于 Java 8, 不适用于 Preview/Standardized 双阶段注释规范.)

普通的 `import` 导入的是**类**. `import static` 靶向引入的是某个类内部的 **`static` 静态成员 (包括静态常量与静态方法)**. 引入后, 可在源码中直接使用静态成员的简短名称, 彻底剥离类名前缀.

**不使用 `import static` 的冗余写法:**

```java
double result = Math.pow(2, 10);
double area   = Math.PI * Math.pow(radius, 2);
```

**使用 `import static` 后的精炼写法:**

```java
import static java.lang.Math.pow;
import static java.lang.Math.PI;

double result = pow(2, 10);
double area   = PI * pow(radius, 2);
```

`import static` 在两类工业场景中是绝对标配:

**场景一: 单元测试框架.** JUnit 5 的断言方法 (`assertEquals`、`assertThrows` 等) 全部是 `org.junit.jupiter.api.Assertions` 的静态方法. 通过 `import static` 引入后, 测试代码可以直接调用 `assertEquals(expected, actual)`, 大幅消除重复的类名前缀噪声, 测试代码可读性直线上升.

**场景二: 枚举常量访问.** 在大量引用枚举常量的场景中, 静态导入枚举类型后可直接书写 `PENDING`、`APPROVED` 等常量名, 消灭重复的枚举类名前缀.

---

## 4. 封装的四道铁闸: 重新认识四大访问权限修饰符

Java 的访问控制系统在**编译期 (Compile-time)** 强制执行. 非法的成员访问不会延迟到运行时才爆发, 而是由 `javac` 在源码编译阶段直接熔断, 产生 `cannot access` 或 `is not public in ...; cannot be accessed from outside package` 类型的编译错误. 这是 Java 类型安全的一道核心防线.

四大访问权限修饰符从最严苛到最开放依次排列:

### 4.1 `private`: 绝对私有域 - 铁壁铜墙最高封锁

`private` 是访问控制体系中最高级别的封装指令. 它将成员的可见边界死死锁定在**当前类 (Declaring Class) 的大括号 `{}` 内部**.

**物理边界**: 当前类内部.
**屏蔽范围**: 外界所有类, 包括同一个包内的邻居类, 包括该类自己的直接子类 (无论子类在何包), 一律在编译期被无条件拒绝访问.

```java
package com.hooli.pay;

public class PaymentProcessor {
    private String secretKey = "k9x2"; // 只有 PaymentProcessor 内部能读写

    public void process() {
        validate(secretKey); // 合法: 同一个类内部访问 private 成员
    }

    private void validate(String key) {}
}
```

```java
package com.hooli.pay;

public class AuditService {
    void audit() {
        PaymentProcessor p = new PaymentProcessor();
        // p.secretKey; // 编译错误: private 成员, 即使同包也无法越界
    }
}
```

`private` 是封装 (Encapsulation) 这一面向对象核心原则的基础执行者. 所有不需要对外暴露的内部实现细节, 默认应当声明为 `private`.

### 4.2 `default` (包访问权限): 包私有的内聚屏障

当一个类的成员**不书写任何访问修饰符**时, 该成员处于 **`default` (包私有, Package-Private)** 访问权限状态. 这是 Java 语言的默认访问级别, 而非某个具体的关键字. 在源码中你看不到它, 但它实实在在地存在于字节码的 `access_flags` 中.

**物理边界**: 当前包 (Package) 内的所有类.
**屏蔽范围**: 所有位于不同包路径下的类, 包括跨包的子类, 一律无法访问.

```java
package com.hooli.pay;

class SignatureBuilder {         // 无修饰符: 包私有类
    String build(String input) { // 无修饰符: 包私有方法
        return input + "_signed";
    }
}
```

```java
package com.hooli.pay;

public class PaymentGateway {   // 同包, 可自由访问 SignatureBuilder
    void execute() {
        SignatureBuilder sb = new SignatureBuilder(); // 合法
        sb.build("payload");                          // 合法
    }
}
```

```java
package com.hooli.risk; // 不同包!

// import com.hooli.pay.SignatureBuilder; // 编译错误: 不是 public, 对此包不可见

public class RiskEngine {
    void check() {
        // new SignatureBuilder(); // 编译错误: 访问被彻底拒绝
    }
}
```

`default` 访问权限是大厂架构师实现**包内高内聚 (High Cohesion)、包间低耦合 (Low Coupling)** 的首选利器. 将只需在包内协作的核心实现类设为 `default`, 可从源头封堵外部模块对内部实现的非法直连依赖.

### 4.3 `protected`: 继承血脉护照

`protected` 专为面向对象的继承体系设计. 它的访问边界由两个维度叠加而成:

**维度一**: 当前包内的所有类 (与 `default` 相同).
**维度二**: 任意包中声明继承了当前类的直接或间接子类 (跨包继承场景).

**物理边界**: 同包内所有类 + 任意包内的子类 (通过继承关系访问).
**屏蔽范围**: 不同包中且无继承关系的普通类.

```java
package com.hooli.pay;

public class BaseProcessor {
    protected String config = "default_cfg";
    protected void init() {}
}
```

```java
package com.hooli.risk; // 不同包

import com.hooli.pay.BaseProcessor;

public class RiskProcessor extends BaseProcessor { // 跨包继承
    void setup() {
        init();            // 合法: 子类内部通过继承访问父类 protected 方法
        String c = config; // 合法: 子类内部通过继承访问父类 protected 字段
    }
}
```

**`protected` 的精确语义**: 它授予的是基于继承关系的定向访问权, 而非对外部世界的无差别开放. 子类获得的是通过 `this` (自身引用) 或 `super` 向上访问父类 `protected` 成员的权限, 而非通过任意外部父类实例变量随意访问的权限.

### 4.4 `public`: 全宇宙裸奔 - 最终的架构信任宣言

`public` 彻底放弃全部访问控制防线. 被 `public` 修饰的成员对 **JVM 类加载宇宙中的任意包、任意类** 无条件暴露. 它是架构层面的一份公开信任声明: "这是一个经过深思熟虑、设计稳定、永远不会随意变更的公共 API 契约."

**物理边界**: 无任何限制.

```java
package com.hooli.pay;

public class PaymentClient {     // public 类: 对外公开的门面
    public void pay(String amt) { // public 方法: 正式 API 契约
        // ...
    }
}
```

**架构警告**: 将所有类和方法无脑声明为 `public` 是严重的架构腐化行为. 其危害在于: 系统的全部内部实现细节大面积向外泄漏, 外部模块可以直接依赖任意内部组件, 导致任何一处内部重构都可能触发大量外部代码的编译崩溃. 这是**高耦合 (High Coupling)** 的温床, 是架构熵增最快速的路径之一.

**原则**: `public` 应当是经过有意识的审慎选择的结果, 而不是懒省事时的默认选项.

---

## 5. 四大物理维度的"权限肉搏战"案例拆解

用四个精确对应的具体代码场景, 拆解四种修饰符在不同组合下的真实编译行为.

### 5.1 维度一: 同包不同类 (Same Package, No Inheritance)

**场景**: 类 `ServiceA` 和类 `Target` 位于同一个包 `com.demo`, 无任何继承关系.

```java
package com.demo;

class Target {
    private   int a = 1; // 仅 Target 自身可见
              int b = 2; // default: 同包可见
    protected int c = 3; // protected: 同包可见 + 子类可见
    public    int d = 4; // public: 全宇宙可见
}
```

```java
package com.demo;

class ServiceA {
    void test() {
        Target t = new Target();
        // t.a;     // 编译错误: private, 绝对封锁
        t.b = 20; // 合法: default, 同包畅通
        t.c = 30; // 合法: protected, 同包内对任意类可见
        t.d = 40; // 合法: public, 无任何限制
    }
}
```

**结论**: 在同包非继承场景下, `default`、`protected`、`public` 对同包类完全畅通. `private` 是唯一的封锁线.

### 5.2 维度二: 同包有继承 (Same Package, With Inheritance)

**场景**: 类 `Child` 继承 `Target`, 二者同在 `com.demo` 包.

```java
package com.demo;

class Child extends Target {
    void test() {
        // this.a;   // 编译错误: private 成员无法继承, 对子类同样封死
        this.b = 20; // 合法: default, 同包且可继承
        this.c = 30; // 合法: protected 为继承而生
        this.d = 40; // 合法: public, 无任何限制
    }
}
```

**结论**: 表现与维度一高度一致. 同包继承关系对 `private` 的封锁毫无加成, `private` 成员天生无法被继承.

### 5.3 维度三: 异包无继承 (Different Packages, No Inheritance)

**场景**: 类 `ExternalService` 位于 `com.external`, 尝试访问 `com.demo.Target`. 二者无任何继承关系. (注: 此场景要求 `Target` 自身必须是 `public` 类, 否则 `import` 这一步就直接失败.)

```java
package com.external;

import com.demo.Target;

class ExternalService {
    void test() {
        Target t = new Target();
        // t.a; // 编译错误: private
        // t.b; // 编译错误: default, 包私有, 异包不可见
        // t.c; // 编译错误: protected, 无继承关系的异包访问被拒绝
        t.d = 40; // 合法: public 是唯一合法的访问通道
    }
}
```

**结论**: 异包非继承场景是最严苛的隔离. 外部模块对一个类的可访问成员, **唯一合法入口只有 `public`**. `default` 和 `protected` 均在编译期被无条件拒绝, 没有任何例外.

### 5.4 维度四: 异包有继承 (Different Packages, With Inheritance)

**场景**: 类 `RemoteChild` 在 `com.external`, 跨包继承 `com.demo.Target`.

```java
package com.external;

import com.demo.Target;

class RemoteChild extends Target {
    void test() {
        // this.a;   // 编译错误: private, 任何继承关系均无法突破
        // this.b;   // 编译错误: default, 已越出包边界, 子类身份无法解救
        this.c = 30; // 合法: protected 专为此场景设计
        this.d = 40; // 合法: public, 无任何限制
    }
}
```

**结论**: 跨包继承场景精确体现了 `protected` 的语义设计. `default` 成员的包边界是绝对防线, 子类身份无法为其提供任何豁免. `private` 依然是全场最高级封锁.

### 5.5 四维权限可见性速查矩阵

| 访问场景 | `private` | `default` | `protected` | `public` |
|---|:---:|:---:|:---:|:---:|
| 同包, 无继承 | ✗ | ✓ | ✓ | ✓ |
| 同包, 有继承 | ✗ | ✓ | ✓ | ✓ |
| 异包, 无继承 | ✗ | ✗ | ✗ | ✓ |
| 异包, 有继承 | ✗ | ✗ | ✓ | ✓ |

---

## 6. 顶层类的访问修饰符禁令

### 6.1 什么是顶层类

**顶层类 (Top-Level Class)** 是指直接声明在 `.java` 源文件中、没有被嵌套在其他任何类内部的普通类. 一个 `.java` 文件中可以定义多个顶层类, 但其中**至多只有一个**可以声明为 `public`, 且该 `public` 类的类名必须与文件名完全一致 (大小写敏感), 这是 **JLS §7.6** 的强制规定.

与之对应的是**嵌套类 (Nested Class)**: 嵌套类声明在另一个类的大括号内部, 可以合法使用全部四种访问修饰符 (`private`、`default`、`protected`、`public`). 本章的禁令仅针对顶层类.

### 6.2 顶层类只能是 `public` 或 `default`: 两条铁律的推导

Java 编译器在语法层面对顶层类的修饰符做了硬性约束: **顶层类只允许声明为 `public` 或 `default` (无修饰符), 声明为 `private` 或 `protected` 均是语法错误, 会立即触发编译期熔断.**

**为什么 `private` 在顶层类上是语法死罪?**

`private` 的语义是仅在**当前类**的大括号内部可见. 如果一个顶层类被声明为 `private`, 它的可见边界就会被死锁在它自己的大括号内部, 意味着全天下 (包括它自己所在的包) 没有任何外部代码能够引用它: 无法实例化, 无法继承, 无法作为任何字段或参数类型. 这个类将永远沦为一个不可被触达的**"死代码幽灵 (Dead Code Ghost)"**, 在工程上毫无存在意义. Java 编译器不允许这种毫无意义的语法构造存在.

**为什么 `protected` 在顶层类上也是语法死罪?**

`protected` 的语义依赖一个前提: 存在一个可以被继承的"父容器"语义边界, 才能定义"继承了我的子类可以访问我". 但顶层类在 Java 的包体系结构中根本不存在任何所谓的"父包"上下文 (详见第 7 章), 因此顶层类的 `protected` 声明没有任何可以依附的语义锚点. 其实际可见性将退化为 `default` (因为它无法跨包), 与 `default` 在语义上完全重叠. Java 语言规范拒绝引入这种语义模糊的冗余构造, 直接在编译器层面封死.

```java
private class CoreProcessor {}    // 编译错误: modifier private not allowed here
protected class ServiceHandler {} // 编译错误: modifier protected not allowed here
class InternalHelper {}           // 合法: default 顶层类, 包私有
public class PublicApi {}         // 合法: public 顶层类, 对全宇宙开放
```

### 6.3 正确封锁外部实例化的工程姿势

如果目的是防止外部代码任意 `new` 出某个类的实例, 正确的工程手段不是将顶层类声明为 `private`, 而是将**构造方法 (Constructor)** 声明为 `private`:

```java
public class CoreProcessor {
    private CoreProcessor() {} // 私有构造器: 外部无法 new

    public static CoreProcessor getInstance() {
        return new CoreProcessor(); // 仅类内部可调用私有构造器
    }
}

// 调用方:
// new CoreProcessor()          // 编译错误: 构造器是 private
// CoreProcessor.getInstance()  // 合法: 通过公开工厂方法获取实例
```

这正是**单例模式 (Singleton Pattern)** 与**工具类 (Utility Class)** 封装的正统实现范式: 控制"谁能看见这个类"与"谁能实例化这个类"是两个独立的工程问题, 分别由**类**的访问修饰符与**构造方法**的访问修饰符各司其职.

---

## 7. 包的欺骗防御: 为什么没有"父包"与"子包"的血缘连续性

### 7.1 新手的最大物理错觉: 包名前缀幻觉

以下是一个极其常见的认知陷阱. 初学者看到 `com.baidu.util` 和 `com.baidu.util.string` 两个包名时, 由于后者的字面上包含前者的完整路径作为前缀, 非常自然地产生一种错觉: `com.baidu.util.string` 是 `com.baidu.util` 的"子包", 后者天然继承了前者的访问权限, 二者之间存在某种血缘连续性.

这个认知是彻底错误的, 且会在工业级开发中导致真实的编译错误.

### 7.2 JVM 类加载器视角下的物理现实: 平行孤岛

在 **JVM 类加载器 (ClassLoader)** 的底层类加载模型中, 一个包名只是一个用于命名空间隔离的字符串前缀, 仅此而已. 类加载器在解析全限定类名时, 将包路径中的 `.` 替换为 `/` 得到物理目录路径, 直接定位 `.class` 文件. 这个过程中不存在任何"检查包 A 是否是包 B 的字符串前缀"的逻辑, 更不存在任何父子包之间的**权限传递 (Permission Inheritance)** 机制.

**结论**: 在 Java 的类加载体系中, `com.baidu.util` 和 `com.baidu.util.string` 是两个在命名空间层面完全独立、彼此没有任何血缘关系、彻底平行的物理孤岛. 无论包名的字符串前缀嵌套有多深, JVM 一视同仁, 它们永远是平行孤岛.

```java
package com.baidu.util;

class InternalHelper { // default: 仅 com.baidu.util 包内可见
    void process() {}
}
```

```java
package com.baidu.util.string; // "子包"? 在 JVM 眼中这只是另一个完全独立的包

// import com.baidu.util.InternalHelper; // 编译错误: InternalHelper 不是 public!

class StringUtils {
    void use() {
        // new InternalHelper(); // 编译错误: 访问被拒绝, 包边界是绝对防线
    }
}
```

**包名长度的欺骗性**: `com.baidu.util.string` 的包名比 `com.baidu.util` 更长, 视觉上像是"更深层的子目录", 但这不赋予它任何额外的访问权限. 包边界就是命名空间的绝对物理隔离边界, 与包名的字符串长度和前缀关系毫无关联. 包路径再长, 也无法越过孤岛边界.

---

## 8. 附录: 访问权限溃败大厂 Code Review 红线重构

> 以下三个案例直接来源于工业级 Code Review 现场的典型失误. 以清晰的对比形式展示问题根源与正确修复路径.

---

### 8.1 反面教材 1: 无脑 `public` 导致底层加密技术细节裸奔

**事故背景**: 工程师在编写核心支付组件时, 将负责 MD5 签名拼装的底层工具类全部声明为 `public`, 导致上游业务线绕过标准支付网关直接私自调用该底层类进行非法签名, 风控体系彻底失效.

**错误代码 (Bad):**

```java
// com/hooli/pay/internal/MD5Signer.java
package com.hooli.pay.internal;

public class MD5Signer {                          // 灾难: public 裸奔
    public static String sign(String payload) {   // 底层实现向全宇宙暴露
        return md5(payload + "secret_salt");
    }

    private static String md5(String input) { /* ... */ }
}

// com/rogue/billing/RogueCaller.java
package com.rogue.billing;

import com.hooli.pay.internal.MD5Signer;

public class RogueCaller {
    void cheat() {
        String fakeSign = MD5Signer.sign("tampered_payload"); // 合法! 因为是 public
    }
}
```

**优雅重构 (Good):**

```java
// com/hooli/pay/internal/MD5Signer.java
package com.hooli.pay.internal;

class MD5Signer {                          // default 权限: 包私有, 仅包内可见
    static String sign(String payload) {   // default 方法: 仅同包网关可调用
        return md5(payload + "secret_salt");
    }

    private static String md5(String input) { /* ... */ }
}

// com/rogue/billing/RogueCaller.java
package com.rogue.billing;

// import com.hooli.pay.internal.MD5Signer; // 编译错误: 类不是 public, 不可见
// MD5Signer.sign(...);                      // 永远不可能到达这一行
```

**修复核心**: 将底层实现类的权限从 `public` 降级为 `default`, 利用包边界作为物理防火墙, 将非法访问在编译期彻底熔断. 外部调用者永远无法触碰内部实现, 封装边界从此铁板一块.

---

### 8.2 反面教材 2: 跨包调用误把平行包当成亲骨肉

**事故背景**: 新手工程师将通用实体类放在 `com.infra.model` 下, 将专属解密器放在 `com.infra.model.crypto` 下, 将解密器方法设为 `default` 权限, 并在实体类中调用. 本地编译持续报错, 工程师完全不明所以.

**错误代码 (Bad):**

```java
// com/infra/model/crypto/AesDecryptor.java
package com.infra.model.crypto;

class AesDecryptor {           // default: 仅 com.infra.model.crypto 包内可见
    String decrypt(String c) { // default 方法
        return "decrypted_" + c;
    }
}

// com/infra/model/UserEntity.java
package com.infra.model;

import com.infra.model.crypto.AesDecryptor; // 编译错误: AesDecryptor 不是 public!

public class UserEntity {
    String getEmail(String cipher) {
        AesDecryptor d = new AesDecryptor(); // 永远不会执行到这里
        return d.decrypt(cipher);
    }
}
```

**优雅重构方案一 (Good): 归并到同一物理包, 消灭空间隔离**

```java
// com/infra/model/AesDecryptor.java
package com.infra.model; // 迁移至与 UserEntity 同包, 彻底消灭跨包隔离

class AesDecryptor {
    String decrypt(String c) {
        return "decrypted_" + c;
    }
}

// com/infra/model/UserEntity.java
package com.infra.model;

public class UserEntity {
    String getEmail(String cipher) {
        AesDecryptor d = new AesDecryptor(); // 合法: 同包访问
        return d.decrypt(cipher);
    }
}
```

**优雅重构方案二 (Good): 建立继承关系并提升权限为 `protected`**

```java
// com/infra/model/crypto/AesDecryptor.java
package com.infra.model.crypto;

public class AesDecryptor {              // 必须 public, 否则异包无法继承
    protected String decrypt(String c) { // protected: 子类可通过继承访问
        return "decrypted_" + c;
    }
}

// com/infra/model/UserEntity.java
package com.infra.model;

import com.infra.model.crypto.AesDecryptor;

public class UserEntity extends AesDecryptor { // 跨包继承, 建立血缘通道
    String getEmail(String cipher) {
        return decrypt(cipher); // 合法: 子类内部通过继承访问 protected 方法
    }
}
```

**修复核心**: 深刻认清 `com.infra.model` 和 `com.infra.model.crypto` 是两个完全平行的物理孤岛命名空间, 包名前缀的字面相似性不赋予任何访问特权. 解决路径只有两条: 消灭空间隔离 (合并到同一包), 或建立合法的继承访问通道.

---

### 8.3 反面教材 3: 顶层类妄图私有导致 CI 流水线全线崩溃

**事故背景**: 新手工程师为防止外界随意 `new` 出核心处理器实例, 直接在顶层类声明上添加 `private` 修饰符. 编译器当场抛出 `modifier private not allowed here`, 导致整个项目无法通过 CI 自动化构建流水线.

**错误代码 (Bad):**

```java
// com/hooli/core/CoreProcessor.java
package com.hooli.core;

private class CoreProcessor { // 编译错误: modifier private not allowed here
    public void execute() { /* ... */ }
}
```

**优雅重构 (Good): 私有构造器封锁实例化权, 顶层类权限回归正轨**

```java
// com/hooli/core/CoreProcessor.java
package com.hooli.core;

public class CoreProcessor {          // 顶层类: 只能 public 或 default
    private CoreProcessor() {}        // 私有构造器: 外部代码无法 new 出实例

    public static CoreProcessor create() { // 工厂方法: 唯一合法的实例化入口
        return new CoreProcessor();
    }

    public void execute() { /* ... */ }
}

// 调用方行为:
// new CoreProcessor()         // 编译错误: 构造器是 private
// CoreProcessor.create()      // 合法: 通过公开工厂方法获取实例
```

**修复核心**: 彻底理解顶层类的权限铁律. 控制"谁能看见这个类"与"谁能实例化这个类"是两个独立的工程问题, 前者由类的访问修饰符控制, 后者由构造方法的访问修饰符控制. 将顶层类声明为 `private` 是对这两个维度的混淆与误用. 利用**私有构造器 (Private Constructor)** 搭配**工厂方法 (Factory Method)** 才是封锁外部实例化的正统工程范式, 也是**单例模式 (Singleton Pattern)** 的基础实现结构.

---

*本指南基于 **JDK 21 LTS** 规范撰写. 所有代码示例均以 `javac` 编译期行为为准.*
