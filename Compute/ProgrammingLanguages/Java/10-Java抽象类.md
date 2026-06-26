# Java 抽象类零基础通关、关键字冲突与模板防线全景指南

---

> **阅读声明**: 本指南拒绝一切不严谨的口语化类比. 所有概念均从 JVM 字节码规范、运行期堆内存模型、静态编译契约以及关键字冲突铁律出发, 以系统总架构师的技术视角完整呈现. 版本基线: **JDK 21 LTS (LTS 正式发布: 2023 年 9 月)**.

---

## 1. 概念克隆与本质溯源: 什么是"半成品"抽象类与基本手写格式

### 1.1 如何手写第一个抽象类

抽象类的标准声明格式使用 `public abstract class` 关键字. 抽象方法则使用 `public abstract void method();` — 注意**没有大括号, 没有方法体, 以分号直接结尾**.

```java
public abstract class PaymentGateway {

    private String channelId; // 已实现的实例状态

    public String getChannelId() {   // 已实现的通用逻辑
        return channelId;
    }

    // 空白孔位: 没有方法体, 强制子类填补
    public abstract void deduct(int amount);
}
```

在 `.class` 字节码层面, 编译器在 `ClassFile` 结构的 `access_flags` 字段中设置 **`ACC_ABSTRACT` 标志位 (`0x0400`)**. 这个标志位是 JVM 识别该类包含未实现抽象方法的唯一物理凭证.

### 1.2 抽象类与普通类的物理划界

抽象类的本质依然是一个**类 (Class)**, 它在 JVM 的类继承体系中与普通类遵循完全相同的加载、链接、初始化流程. 但它比普通类多了一项专属特权: **可以在内部声明没有方法体的抽象方法, 将实现义务强制向下传递给子类**.

| 维度 | 普通类 | 抽象类 |
|---|---|---|
| `access_flags` | 无 `ACC_ABSTRACT` | 包含 `ACC_ABSTRACT` |
| 可否 `new` 实例化 | 可以 | **绝对禁止** |
| 是否可含抽象方法 | 不允许 | 允许 (也允许不含) |
| 是否可含普通方法 | 是 | 是 |
| 是否可含实例字段 | 是 | 是 |

**工业语义**: 普通类是"成品零件", 可以直接投入生产. 抽象类是**"工业半成品零部件"**: 通用骨架已铸造成型, 核心的"空白孔位" (抽象方法) 必须由具体子类精密加工填补, 方可装配使用.

---

## 2. 禁令背后的真相: 为什么抽象类绝对不允许被直接 new 实例化

### 2.1 编译期的强制拦截

```java
// 尝试直接实例化抽象类 — 编译器在语义分析阶段当场熔断
PaymentGateway gw = new PaymentGateway();
// 编译错误: PaymentGateway is abstract; cannot be instantiated
```

这不是运行时检查, 而是 **javac 编译器在语义分析 (Semantic Analysis) 阶段**的静态强制拦截. 错误在字节码生成之前就已发生, 构建流水线被彻底中断, 根本不会产出 `.class` 文件.

### 2.2 JVM 虚方法表 (vtable) 的物理残缺机制

理解这个禁令的根本, 必须下潜到 **JVM 方法区 (Method Area)** 的虚方法表机制.

> **版本说明**: **方法区的物理实现 Metaspace (元空间)** 于 **JDK 8 正式标准化** (替代了 JDK 7 及之前的 PermGen 永久代, 由于 JDK 8 之前的预览机制 **JEP 12** 尚未建立, 故无 Preview 版本, 直接以 **JDK 8** 正式标准化).

当 JVM 通过类加载器将一个类装载到 **Metaspace** 时, 会为该类在内存中建立一张**虚方法表 (vtable)**. vtable 是一个**函数指针数组**, 每一个可被重写的实例方法 (非 `static`, 非 `private`, 非 `final`) 在这张表中占据一个槽位 (slot). 每个槽位存储的是该方法字节码指令序列的**实际物理内存入口地址**.

**残缺的根源**: 当类中存在 `abstract` 方法时, 该方法在 `.class` 字节码层面**只有方法签名的符号引用 (Symbolic Reference), 没有任何可执行的字节码指令序列**. 对应地, 它在 vtable 中的槽位是一个**悬空指针 (Dangling Pointer)** — 槽位存在, 但没有合法的指令入口地址.

**崩溃推演**: 如果 JVM 允许这样的"残缺对象"在堆内存中诞生, 程序一旦调用该虚方法, `invokevirtual` 指令将通过对象头中的 **Klass Pointer** 定位到 vtable, 并跳转到那个悬空槽位所指向的非法地址, 直接引发 **JVM Crash (虚拟机崩溃)**, 整个进程立即退出.

**JVM 规范铁律**: 具体子类必须继承抽象类并**彻底覆写 (Override) 所有抽象方法**, 将 vtable 中的每一个悬空槽位填充为合法的指令入口地址, 才能通过 `new` 在堆内存中申请完整的、物理上可执行的对象实例.

```
vtable (PaymentGateway — 残缺, 不可实例化)
+----------------------------+---------------------------+
| slot 0: getChannelId()     | → 0x7f4a3b2c (合法地址)   |
| slot 1: deduct(int)        | → 0x???????? (悬空指针)   |  ← 致命残缺
+----------------------------+---------------------------+

vtable (WechatPayGateway — 完整, 可实例化)
+----------------------------+---------------------------+
| slot 0: getChannelId()     | → 0x7f4a3b2c (继承)       |
| slot 1: deduct(int)        | → 0x7f9d1e4a (已填补)     |  ← 合法地址
+----------------------------+---------------------------+
```

---

## 3. 内存层面的终极平反: 抽象类为什么拥有构造方法

### 3.1 新手的最大认知误区

初学者的第一直觉: "抽象类这辈子都不能被 `new` 实例化, 那它写构造方法纯属多余, 应该禁止."

这个判断在 JVM 内存模型层面是**根本性的错误**. 抽象类不仅可以拥有构造方法, 在很多场景下**必须**拥有构造方法.

### 3.2 堆内存初始化的血脉真相

根据 **JVM 规范的对象内存布局 (Object Memory Layout)**, 堆内存中一个完整的对象实例由以下三部分组成:

```
堆内存对象实例 (WechatPayGateway)
+-------------------------------------------------------+
| 对象头 (Object Header)                                 |
|   Mark Word (8 bytes): GC 年龄, 锁状态, 哈希码        |
|   Klass Pointer (4/8 bytes): 指向 Metaspace 中的类元数据 |
+-------------------------------------------------------+
| 实例数据 (Instance Data) — 按继承链从父到子排列         |
|   [PaymentGateway 的字段区域]                          |
|     private String channelId;   ← 属于父抽象类的内存   |
|   [WechatPayGateway 的字段区域]                        |
|     private String appId;       ← 属于子类自身的内存   |
+-------------------------------------------------------+
| 对齐填充 (Alignment Padding): 凑齐 8 字节边界          |
+-------------------------------------------------------+
```

**血脉真相**: 子类 `WechatPayGateway` 被 `new` 出来时, 堆内存里**完整包含了一块属于父抽象类 `PaymentGateway` 的专属字段内存区域**, 包括 `private` 字段 (子类代码看不见, 但内存中确实存在).

子类构造方法第一行隐式调用的 `super()` — 即使开发者未手写, javac 也会在字节码层面**强制注入** — 本质上就是执行一条 `invokespecial` 指令, 驱动**父抽象类的构造方法**对这块父类专属内存区域进行字段初始化. 没有父类构造方法的执行, 父类字段全部处于未初始化的**垃圾内存状态**, 整个对象的内存模型无法建立, 后续任何字段访问均是未定义行为.

```java
public abstract class PaymentGateway {
    private final String channelId;

    // 必须存在: 初始化父类在堆内存中的专属字段区域
    protected PaymentGateway(String channelId) {
        this.channelId = channelId; // 初始化父类 private 字段
    }

    public String getChannelId() { return channelId; }
    public abstract void deduct(int amount);
}

public class WechatPayGateway extends PaymentGateway {
    public WechatPayGateway() {
        super("WECHAT"); // 显式驱动父类构造方法, 初始化 channelId
    }

    @Override
    public void deduct(int amount) { /* 微信专属扣款逻辑 */ }
}
```

**结论**: 抽象类的构造方法是**堆内存初始化血脉链条**上不可缺失的一环. 它的调用者不是外部代码, 而是子类的构造方法 — 这是 JVM 规范强制保证的初始化顺序不变式.

---

## 4. 尊严的分水岭: 抽象类对抗现代接口的唯一绝对王牌

### 4.1 接口的先天物理软肋

Java 接口 (`interface`) 历经持续进化:

- **`default` 方法** — 首次引入: **JDK 8** (由于 JDK 8 之前 Preview 机制尚未建立, 故无 Preview 版本, 直接**正式标准化于 JDK 8**).
- **`static` 方法** — **正式标准化于 JDK 8** (同上, 无 Preview 阶段).
- **`private` 方法** — **正式标准化于 JDK 9** (JDK 9 之前 Preview 机制尚未建立, 无 Preview 阶段).

然而, 无论接口进化得多么完备, 在 JVM 规范层面依然有一条**永久无法逾越的铁律**:

> **接口中声明的所有变量, 编译器强制隐式附加 `public static final` 三重修饰符.**

这意味着接口中的变量是**全局静态常量**: 存储在 **Metaspace** 中的接口类元数据区域 (而非堆内存的对象实例中), 在 JVM 类加载的初始化阶段完成赋值, **全局唯一, 值不可变, 与任何对象实例完全无关**. 接口**绝对无法持有实例属性状态 (Instance State)**.

```java
public interface Role {
    int MAX_HP = 100;
    // 实际编译为: public static final int MAX_HP = 100;
    // 存储在 Metaspace, 与任何 Role 实例无关
}
```

### 4.2 抽象类独享的状态控制权

抽象类能够自由定义**普通的、非静态的、私有的实例成员变量**. 这些变量随着每个子类实例的创建在**堆内存**中独立存在, 相互隔离, 并且可以随业务运行动态变更.

```java
public abstract class GoldAccount {
    private int goldBalance; // 实例状态: 每个账户在堆内存中独立持有

    public void earn(int gold)   { goldBalance += gold; }
    public int  getBalance()     { return goldBalance; }

    public abstract void spendOnReward(int gold); // 不同账户类型有不同消费规则
}
```

**架构铁律**: 当系统需要让一棵继承树上的所有子类共享一套**随业务运行持续发生状态变更的物理属性**时, 抽象类是唯一的、不可替代的架构选择. 接口只能规定行为契约, 无法管理对象自身的生命周期状态 — 这是抽象类在接口面前保有的**唯一绝对王牌**.

| 能力维度 | 接口 | 抽象类 |
|---|:---:|:---:|
| 定义行为契约 | ✅ | ✅ |
| 持有实例状态 | ❌ 铁律禁止 | ✅ 完全自由 |
| 多重继承 | ✅ (可实现多个) | ❌ (单继承) |
| 构造方法 | ❌ | ✅ |
| `private` 实例字段 | ❌ | ✅ |

---

## 5. 水火不容的死敌: `abstract` 与其他关键字的绝对冲突铁律

### 5.1 `abstract` + `final`: 语义层面的自我毁灭

| 关键字 | 核心语义约束 |
|---|---|
| `final` (类) | "封顶": 该类**禁止被继承** |
| `final` (方法) | "封顶": 该方法**禁止被重写** |
| `abstract` (类) | "待续": 该类**必须被继承**才能实例化 |
| `abstract` (方法) | "待续": 该方法**必须被子类重写**才能填补 vtable |

两者同时出现, 是逻辑上的**完全自相矛盾**:

- `final abstract class Foo` = "你必须继承我 (abstract), 但你不准继承我 (final)." — 语义死锁, 无解.
- `final abstract void process()` = "你必须重写我 (abstract), 但你不准重写我 (final)." — 语义死锁, 无解.

编译器在语义分析阶段**直接熔断**:

```java
public abstract final class Foo { }
// 编译错误: illegal combination of modifiers: abstract and final

public abstract void process();  // 在某个抽象类中
public final abstract void process(); // 叠加 final 后
// 编译错误: illegal combination of modifiers: abstract and final
```

### 5.2 `abstract` + `private`: 访问权限的彻底断层

`private` 的语义在 JVM 层面有精确的物理定义: `private` 方法不会出现在类的 **vtable** 中, 它通过 `invokespecial` 指令完成**静态绑定**, 对任何外部类 (包括子类) **完全不可见**.

`abstract` 的核心语义是: 子类**必须可见且强制重写**该方法, 以填补 vtable 中的悬空槽位.

逻辑推演: `private abstract void process()` 意味着"子类必须重写一个它完全看不见的方法". 这在物理上是不可能完成的任务 — 该抽象类将成为**逻辑上永远无法被实例化的"死类"**. 编译器直接拦截:

```java
private abstract void process();
// 编译错误: illegal combination of modifiers: abstract and private
```

### 5.3 `abstract` + `static`: 运行时的语义虚空

`static` 方法的核心特性:
1. **属于类本身**, 不属于任何对象实例.
2. 通过 `invokestatic` 指令调用, 在**编译期完成静态绑定**, 直接锁定该方法字节码的物理入口地址.
3. **不参与多态派发**, 无法被子类真正 Override (只能被 Hide, 语义完全不同).

`abstract` 方法的核心特性: **没有方法体, 没有字节码指令序列, 没有物理入口地址**.

冲突推演:
- 如果允许 `static abstract void process()` 存在, 上游通过 `ClassName.process()` 发出 `invokestatic` 调用, javac 在编译期需要锁定一个**根本不存在的物理入口地址**, 直接导致编译失败.
- 即使退一步讨论运行期, JVM 的 `invokestatic` 绕过 vtable 直接调用, 完全无法触发子类的多态重写 — 这从根本上架空了 `abstract` 要求"继承覆写填补 vtable"的全部语义.

编译器直接拦截:

```java
public static abstract void process();
// 编译错误: illegal combination of modifiers: abstract and static
```

### 5.4 冲突铁律速查表

| 组合 | 冲突根源 | 编译期结果 |
|---|---|---|
| `abstract` + `final` (类/方法) | 继承义务 vs. 继承禁令, 语义死锁 | **立即报错** |
| `abstract` + `private` (方法) | 强制重写 vs. 子类不可见, 物理断层 | **立即报错** |
| `abstract` + `static` (方法) | 需多态填补 vs. 编译期静态绑定, 语义虚空 | **立即报错** |

---

## 6. 顶层控制的最高艺术: 模板方法设计模式 (Template Method Pattern)

模板方法模式 (Template Method Pattern, GoF 行为型) 是抽象类最核心、最高工程价值的应用场景. **核心思想**: 在抽象基类中用 `final` 焊死主执行骨架的控制权, 用 `protected abstract` 将差异化步骤的实现权精确下放给子类.

### 6.1 权限修饰符的角色分工

| 角色 | 修饰符组合 | 职责定义 |
|---|---|---|
| 主骨架方法 | `public final` | 焊死不可篡改的执行流水线, 流程次序铁板钉钉 |
| 公共步骤 | `private` 普通方法 | 通用逻辑已在基类写死, 外部和子类均不可调用 |
| 差异化步骤 | `protected abstract` | 强制子类个性化实现, 保护方法不被外部越权调用 |

### 6.2 支付流水线示例

```java
public abstract class PaymentTemplate {

    // final 焊死骨架: 验签 → 扣款 → 审计, 顺序不可篡改, 步骤不可跳过
    public final void execute(int amount) {
        verifySignature(amount); // 风控焊死, 任何子类不得绕过
        deduct(amount);          // 差异化: 子类实现
        audit(amount);           // 审计焊死, 任何子类不得绕过
    }

    private void verifySignature(int amount) { /* 统一风控逻辑 */ }
    private void audit(int amount)           { /* 统一审计逻辑 */ }

    // protected: 子类可见且必须实现; abstract: 禁止提供默认实现
    protected abstract void deduct(int amount);
}

public class WechatPay extends PaymentTemplate {
    @Override
    protected void deduct(int amount) { /* 微信专属扣款 API 调用 */ }
}

public class AliPay extends PaymentTemplate {
    @Override
    protected void deduct(int amount) { /* 支付宝专属扣款 API 调用 */ }
}
```

**`final` 是核心控制权的钢筋加固.** 任何渠道的子类调用 `execute()`, 风控和审计步骤都是物理上无法绕过的. `protected abstract` 将差异化的扣款逻辑精确下放, 既将方法访问权限锁在继承体系内部 (防外部越权), 又强制每个渠道子类必须提供个性化实现.

**这是大厂基础框架防止下游业务研发"拆卸安全装置"的标准架构手段.**

---

## 7. 接口与抽象类的终极融合: 骨架实现模式 (Skeleton Implementation)

骨架实现模式 (Skeleton Implementation) 是 **JDK 源码 `java.util.Collections Framework`** 的基础设计哲学. 在 **JDK 21** 中, `List` 接口与 `AbstractList` 抽象类、`Set` 接口与 `AbstractSet` 抽象类依然以此为骨干.

### 7.1 三层金字塔架构

```
┌─────────────────────────────────────────────────────────────┐
│  第一层: Interface (行为契约天花板)                           │
│  对外暴露的唯一 API 边界, 上游系统的绝对依赖点                │
│  定义: 做什么 (What)                                         │
└───────────────────────────┬─────────────────────────────────┘
                            │ implements
┌───────────────────────────▼─────────────────────────────────┐
│  第二层: Abstract Class (中流砥柱)                            │
│  实现接口, 包揽 80% 与数据结构无关的通用样板代码              │
│  定义: 大部分怎么做 (Most of How)                            │
└───────────────────────────┬─────────────────────────────────┘
                            │ extends (或直接 implements 接口)
┌───────────────────────────▼─────────────────────────────────┐
│  第三层: Concrete Class (业务落地)                            │
│  专注少量差异化业务逻辑, 享受抽象类的现成复用                 │
│  或在灵活性极高时直接实现接口, 绕过抽象类                    │
└─────────────────────────────────────────────────────────────┘
```

### 7.2 代码实现

```java
// ── 第一层: 纯粹的行为契约 ──────────────────────────────────
public interface DataStore<T> {
    void save(T item);
    T    findById(int id);
    void delete(int id);
    int  size();
}

// ── 第二层: 骨架实现, 包揽通用样板 ──────────────────────────
public abstract class AbstractDataStore<T> implements DataStore<T> {
    protected final List<T> storage = new ArrayList<>();

    @Override
    public int size() { return storage.size(); } // 通用逻辑, 一次写死

    // save / findById / delete 因数据结构而异, 留给具体子类
}

// ── 第三层: 专注差异, 几乎零样板 ────────────────────────────
public class InMemoryUserStore extends AbstractDataStore<User> {
    @Override public void save(User u)       { storage.add(u);       }
    @Override public User findById(int id)   { return storage.get(id); }
    @Override public void delete(int id)     { storage.remove(id);   }
}

// ── 第三层变体: 直接实现接口, 完全绕过抽象类 ────────────────
public class RedisUserStore implements DataStore<User> {
    // 完全自主实现所有方法, 不受 AbstractDataStore 任何约束
}
```

**三层分工的工程价值**:
- **接口**定义契约的边界: 上游代码只依赖 `DataStore<T>`, 与任何实现细节解耦.
- **抽象类**消灭冗余的样板: 下游具体类无需重复实现通用逻辑.
- **具体类**专注业务差异: 代码体积最小化, 认知负荷最低.

当灵活性要求极高时, 具体业务类可以**完全绕过抽象类, 直接实现接口** — 这是骨架实现模式为下游留下的唯一一扇逃生门. 这正是 **JDK 源码中 `LinkedList` 同时绕过 `AbstractList`、直接实现多个接口**的设计动机.

---

## 8. 附录: 抽象类架构设计大厂 Code Review 红线重构

> **排版说明**: 本附录代码段以**纯文本缩进形式**展示, 用于视觉对比, 严格遵循不嵌套三反引号代码块的规约. 所有大括号、缩进均以 4 空格手动排版.

---

### 反面教材 1: 核心业务流水线被子类篡改重写

**事故还原**: 研发在编写分布式优惠券结算基类时, 将优惠券核销主骨架方法写成了普通的可重写方法. 下游子类研发为赶工期, 在重写时直接省略了"安全风控校验"步骤, 导致黑产刷券爆发, 引发重大资损.

**根因定位**: 骨架方法未施加 `final` 封印, 下游子类获得了篡改核心流程的物理能力.

---

**❌ 错误设计 (风控可被任意绕过)**

```java
public abstract class CouponSettlement {
    // 灾难根源: 无 final 修饰, 下游子类可随意 Override 整个方法
    public void settle(Order order) {
        validateRisk(order);     // 风控: 名义上存在
        applyDiscount(order);
        recordAudit(order);
    }
    protected abstract void applyDiscount(Order order);
    private void validateRisk(Order order) { /* 风控逻辑 */ }
    private void recordAudit(Order order)  { /* 审计逻辑 */ }
}

public class FullReductionCoupon extends CouponSettlement {
    // 危险重写: 子类完全覆盖了父类的 settle(), 风控彻底消失
    @Override
    public void settle(Order order) {
        applyDiscount(order); // validateRisk 被跳过, 黑产通道洞开
    }
    @Override
    protected void applyDiscount(Order order) { /* 满减逻辑 */ }
}
```

---

**✅ 优雅重构 (模板方法模式, 风控物理上不可绕过)**

```java
public abstract class CouponSettlement {
    // final 焊死骨架: 任何子类在语言层面无法 Override 此方法
    public final void settle(Order order) {
        validateRisk(order);    // 铁板钉钉, 编译器保证不可跳过
        applyDiscount(order);   // 唯一下放给子类的实现点
        recordAudit(order);     // 铁板钉钉, 编译器保证不可跳过
    }
    // 仅开放纯粹的折扣计算逻辑, 风控与审计绝对不在此列
    protected abstract void applyDiscount(Order order);
    private void validateRisk(Order order) { /* 统一风控, 无法绕过 */ }
    private void recordAudit(Order order)  { /* 统一审计, 无法绕过 */ }
}
```

---

### 反面教材 2: 抽象类中错误堆砌关键字

**事故还原**: 新手研发为了防止"别人乱动某个抽象方法", 在方法头上同时叠加了 `public abstract final` 三个修饰符, 导致项目本地编译当场崩溃, CI/CD 流水线全线熔断.

**根因定位**: 对 `abstract` 与 `final` 的语义边界没有清醒认知, 误以为两者可以叠加使用以达到"强制实现且禁止再次重写"的效果 (实际上这是两个在语义上互斥的、完全不兼容的约束).

---

**❌ 错误设计 (编译器直接熔断)**

```java
public abstract class DataProcessor {
    // abstract 要求"必须被子类重写", final 要求"禁止被子类重写"
    // 两者语义正交冲突, 编译器在语义分析阶段直接报错
    public abstract final void process();
    // Error: illegal combination of modifiers: abstract and final
}
```

---

**✅ 优雅重构 (关键字职责精确分离)**

```java
public abstract class DataProcessor {
    // abstract: 向下传递实现义务, 每个具体处理器必须提供自己的实现
    public abstract void process();

    // final: 焊死公共工具方法, 防止子类意外或故意覆盖通用逻辑
    public final void logResult(String result) {
        // 统一日志格式, 不允许子类自行修改
    }
}
```

**核心认知**: `final` 只应施加在**不需要子类修改的已实现方法**上. `abstract` 与 `final` 在设计意图上是两个方向相反的约束, 永远不能共存于同一个方法或类上.

---

### 反面教材 3: 错误用接口承载业务实例状态

**事故还原**: 研发为了给一套游戏角色子类定义通用的"血量 (`hp`)"属性, 错误地将 `hp` 声明在接口中. 结果发现 `hp` 全部被编译器隐式锁定为 `public static final` 全局静态常量, 无法作为可变的实例状态使用. 被迫在每个具体子类中重复声明 `hp` 属性和对应的 getter/setter, 制造了大量垃圾冗余代码.

**根因定位**: 对"接口变量被隐式锁定为 `public static final`"这一 JVM 规范铁律没有深刻认知, 混淆了"行为契约"与"实例状态"的架构边界.

---

**❌ 错误设计 (接口无法承载实例状态)**

```java
public interface Role {
    // 编译器隐式加上 public static final:
    // public static final int hp = 100;
    // 全局静态常量, 与任何 Role 实例完全无关, 不可修改
    int hp = 100;
}

public class Warrior implements Role {
    private int hp = 100;  // 被迫在子类重复声明
    public void setHp(int hp) { this.hp = hp; }  // 被迫重复定义
    public int  getHp()       { return this.hp; } // 被迫重复定义
}

public class Mage implements Role {
    private int hp = 80;   // 再次重复声明
    public void setHp(int hp) { this.hp = hp; }  // 再次重复定义
    public int  getHp()       { return this.hp; } // 再次重复定义
}
```

---

**✅ 优雅重构 (抽象类统一管理实例状态)**

```java
// 接口: 只负责定义行为契约, 彻底放弃承载实例状态的幻想
public interface Combatant {
    void useSkill();
    void takeDamage(int damage);
}

// 抽象类: 统一管理所有角色共享的实例状态
public abstract class Role implements Combatant {
    // private: 封装状态, 强制通过方法访问; 非 static: 每个实例在堆中独立持有
    private int hp;

    protected Role(int initialHp) { this.hp = initialHp; }

    public int  getHp()            { return hp; }
    // takeDamage 在基类统一实现状态变更逻辑
    @Override
    public void takeDamage(int dmg) { hp = Math.max(0, hp - dmg); }

    // useSkill 因角色类型而异, 交由子类实现
    @Override
    public abstract void useSkill();
}

public class Warrior extends Role {
    public Warrior() { super(100); } // hp=100, 无需重复声明
    @Override public void useSkill() { /* 战士斩击技能 */ }
}

public class Mage extends Role {
    public Mage() { super(80); }     // hp=80, 无需重复声明
    @Override public void useSkill() { /* 法师火球技能 */ }
}
```

**重构收益**: `hp` 属性及其 getter/setter 从 N 个子类中合并为基类中的 1 份定义, 彻底消灭冗余. 状态变更逻辑 (`takeDamage`) 在基类统一兜底, 子类无法绕过. 接口回归"行为契约"的本职, 抽象类承担"实例状态管理"的职责 — 架构边界清晰, 职责单一.

---

> 本指南覆盖范围: 抽象类的字节码本质 → 实例化禁令的 vtable 物理根因 → 构造方法的堆内存必要性 → 接口 vs. 抽象类的状态管理边界 → 三大关键字冲突铁律 → 模板方法模式的 `final` + `protected abstract` 架构防线 → 骨架实现模式的三层金字塔 → Code Review 红线重构三例.
>
> **版本基线: JDK 21 LTS.** 所有涉及 Java 8 之后引入的特性均已在行文中注明其 Preview 版本 (如适用) 与正式标准化版本.
