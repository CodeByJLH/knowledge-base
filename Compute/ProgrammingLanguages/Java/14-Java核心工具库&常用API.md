# Java 核心工具库与常用 API 底层原理与现代生产级实战指南

> **定位**: 本指南面向自学者与初中级开发者, 基于 **JDK 21 LTS** 规范撰写. 目标是帮助读者彻底看清字符串, 包装类, 时间处理, 数学计算以及对象拷贝背后的内存本质, 从根源上杜绝因误用 API 导致的线上性能崩塌.

---

## 1. 字符串 (String) 的修罗场: 内存本质与性能天平

### 1.1 String 的终极铁律: 不可变性 (Immutability)

`String` 是 Java 中被误解最深, 也是被滥用最广的类. 理解它, 必须先从底层的字节码层面建立认知.

**不可变性的字节码根基**在于三重锁定:

- **`final class String`**: 类本身被 `final` 修饰, 任何人都不能继承 `String` 并偷梁换柱地改写其行为.
- **底层数组被 `private final` 修饰**: 存储字符数据的数组引用本身不可被重新指向.
- **没有任何公共的 setter 方法**: 外部世界根本没有入口去修改数组内的内容.

这三重保险共同构成了 `String` 不可变的铁律. 当你执行 `String s = "hello"; s = s + " world";` 时, 并没有修改原来的 `"hello"` 对象, 而是在堆内存中新建了一个 `"hello world"` 对象, 并将变量 `s` 的引用指向了这个新对象. 原来的 `"hello"` 对象则静静等待 GC 回收.

**JDK 9 的内存革命: Compact Strings**

在 **JDK 8 及之前**, `String` 的底层存储结构是 `private final char[] value`. 由于 Java 的 `char` 类型占用 **2 个字节** (UTF-16 编码), 这意味着即便是纯 ASCII 字符 (如英文字母和数字), 每个字符也强制占用了本不需要的那第 2 个字节, 造成了极大的内存浪费.

**从 JDK 9 正式标准化**起, JDK 工程师对此进行了彻底重构, 引入了 **Compact Strings** 机制:

- 底层存储从 `char[]` 变更为 **`byte[]`**.
- 新增了一个 **`byte coder`** 字段作为编码标记, 用于标识当前字符串使用 **`LATIN-1`** (单字节, 值为 0) 还是 **`UTF-16`** (双字节, 值为 1) 编码.
- 如果字符串的所有字符都能用 LATIN-1 表示 (即纯 ASCII 或西欧字符), 则每个字符只占 **1 个字节**, 内存占用直接减半.
- 只有当字符串包含中文, 日文等需要 UTF-16 表示的字符时, 才回退到双字节存储.

对于大量处理英文日志, URL, JSON key 的后端系统而言, 这一改动带来了**高达 30%~50% 的堆内存节省**, 是一次对生产环境意义深远的底层优化.

```java
// JDK 9+ 底层结构示意 (简化版)
// private final byte[] value;
// private final byte coder; // 0 = LATIN1, 1 = UTF16

String ascii = "hello";   // value 占 5 字节 (LATIN-1 编码)
String chinese = "你好";  // value 占 4 字节 (UTF-16 编码, 每字符 2 字节)
```

---

### 1.2 字符串常量池 (String Pool) 的幽灵行为

字符串常量池 (String Pool) 是 JVM 在 **堆内存 (Heap)** 中专门开辟的一块特殊区域 (注: 从 **JDK 7** 起, String Pool 从方法区/永久代迁移到了堆中), 用于存储字符串字面量, 实现字符串的复用.

**两种创建方式的内存本质差异**如下:

**方式一: 字面量赋值**

```java
String s1 = "abc";
String s2 = "abc";
System.out.println(s1 == s2); // true
```

执行 `String s1 = "abc"` 时, JVM 首先检索常量池中是否已存在内容为 `"abc"` 的对象. 若不存在, 则在常量池中创建一个新对象, `s1` 直接指向它. 执行 `String s2 = "abc"` 时, JVM 检索到常量池中已有 `"abc"`, 直接让 `s2` 也指向同一个对象. 因此 `s1 == s2` 比较的是两个引用, 它们指向同一个对象, 结果为 **`true`**.

**方式二: `new String()` 构造方法**

```java
String s3 = new String("abc");
String s4 = new String("abc");
System.out.println(s3 == s4);           // false
System.out.println(s3.equals(s4));      // true
System.out.println(s3 == s1);           // false
```

`new String("abc")` 会**强制在堆内存中创建一个全新的对象**, 绕过常量池的复用机制. `s3` 和 `s4` 是堆上两个完全独立的对象, `==` 比较引用地址, 当然是 **`false`**. 而 `equals()` 比较的是字符串的内容, 所以是 **`true`**.

> **大厂 CR 红线**: 除非有明确需要在堆上创建独立副本的场景 (极其罕见), 否则永远使用字面量方式赋值字符串, 让常量池为你自动管理对象复用. **永远用 `.equals()` 比较字符串内容, 永远不要用 `==`.**

---

### 1.3 高频拼接的罪与罚: String vs StringBuilder vs StringBuffer

**`String` 拼接在循环中的罪行**

```java
// 大厂 CR 绝对禁止的写法
String result = "";
for (int i = 0; i < 10000; i++) {
    result += i;  // 每次循环都制造一次 GC 垃圾
}
```

这段代码表面上只有一个 `+=` 操作, 但编译器在背后做了手脚. 每一次 `+=` 都会被编译器翻译成:

    new StringBuilder(result).append(i).toString()

这意味着每次循环都会: **创建一个新的 `StringBuilder` 对象** → **执行拼接** → **调用 `toString()` 在堆上生成一个新的 `String` 对象** → **将上一轮的 `result` 对象变成垃圾**. 一个 10000 次的循环会在堆上产生大约 **20000 个短命对象**, 引发频繁的 Minor GC, 在高并发场景下直接造成服务停顿 (STW, Stop-The-World).

**`StringBuilder` vs `StringBuffer` 的工业界应用场景分野**

| 特性 | `StringBuilder` | `StringBuffer` |
|---|---|---|
| 线程安全性 | **不安全** (无锁) | **安全** (方法带 `synchronized`) |
| 性能 | **高** | **低** (锁竞争开销) |
| 引入版本 | **Java 5** | **Java 1.0** |
| 工业界场景 | 单线程拼接 (99% 的场景) | 多线程共享拼接 Buffer (极罕见) |

**正确写法:**

```java
// 正确: 使用 StringBuilder 一次性完成拼接
StringBuilder sb = new StringBuilder();
for (int i = 0; i < 10000; i++) {
    sb.append(i);
}
String result = sb.toString(); // 只有这一个 String 对象产生
```

在现代 JDK 中, 编译器对于简单的非循环拼接 (如 `String s = "a" + "b" + "c"`) 已经能自动优化为 `StringBuilder`, 但**在循环中的拼接, 编译器无能为力, 必须由开发者手动优化.**

---

## 2. 数据孪生体: 基本类型与包装类 (Wrapper Classes) 的暗礁

### 2.1 自动装箱 (Autoboxing) 与自动拆箱 (Unboxing) 的隐形成本

Java 的自动装箱/拆箱是 **Java 5** 引入的语法糖, 它让基本类型和包装类之间的转换看起来无缝, 但编译器在背后做的事情隐藏着巨大的性能隐患.

**编译器的底层手脚:**

- **装箱 (Boxing)**: `Integer i = 5;` 本质上是 `Integer i = Integer.valueOf(5);`
- **拆箱 (Unboxing)**: `int j = i;` 本质上是 `int j = i.intValue();`

`Integer.valueOf()` 会在堆上创建一个 `Integer` 对象 (在缓存范围之外时). 这在单次调用中开销可以忽略, 但在高并发大循环中会变成噩梦:

```java
// 看似无害, 实则致命
Long sum = 0L; // 注意: 是 Long 包装类, 不是 long 基本类型
for (long i = 0; i < 10_000_000L; i++) {
    sum += i; // 每次 += 都触发: sum 拆箱 -> 相加 -> 结果装箱为新 Long 对象
}
```

这个循环会产生 **约 1000 万个短命的 `Long` 对象**, 瞬间引发剧烈的 GC 抖动. 将 `Long sum` 改为 `long sum` 即可完全规避.

> **大厂 CR 红线**: 在高并发的计数器, 累加器, 循环计算场景中, **严禁使用包装类型作为循环变量或累加器.** 基本类型的运算不产生任何堆对象.

---

### 2.2 包装类的高频翻车点: 缓存机制 (Cache Pool)

面试必考, 生产必踩.

```java
Integer a = 127;
Integer b = 127;
System.out.println(a == b); // true

Integer c = 128;
Integer d = 128;
System.out.println(c == d); // false
```

原因在于 `Integer.valueOf()` 内部实现了一个**整型缓存池 (IntegerCache)**. JVM 在启动时会预先创建 **-128 到 127** 范围内的所有 256 个 `Integer` 对象并缓存起来. 当 `Integer.valueOf(127)` 被调用时, 直接从缓存中取出已有对象返回, 因此 `a` 和 `b` 指向的是同一个缓存对象, `==` 为 `true`. 而 `128` 超出了缓存范围, 每次都在堆上 `new` 一个新对象, `c` 和 `d` 是两个不同的对象, `==` 为 `false`.

**各主要整型包装类的缓存范围:**

| 包装类 | 缓存范围 |
|---|---|
| `Byte` | -128 ~ 127 (全部范围) |
| `Short` | -128 ~ 127 |
| `Integer` | -128 ~ 127 (上限可通过 JVM 参数 `-XX:AutoBoxCacheMax` 调整) |
| `Long` | -128 ~ 127 |
| `Character` | 0 ~ 127 |
| `Boolean` | `true` 和 `false` 两个实例全部缓存 |
| `Float` / `Double` | **无缓存** |

> **大厂 CR 红线**: **比较包装类的值是否相等, 必须且只能使用 `.equals()` 方法, 永远不要用 `==`.** 缓存机制让 `==` 的行为充满了迷惑性的随机感.

---

### 2.3 空指针惨案 (NullPointerException): 拆箱引爆的定时炸弹

```java
Integer score = null; // 从数据库查询, 可能为 null
int result = score + 10; // 自动拆箱: score.intValue() -> NullPointerException!
```

当一个包装类变量为 `null` 时, 对它执行任何需要拆箱的操作 (算术运算, 赋值给基本类型变量, 作为基本类型参数传入方法), JVM 都会尝试调用 `.xxxValue()` 方法. 而对 `null` 调用任何方法, 必然爆发 **`NullPointerException`**.

这类 NPE 往往出现在深夜的生产环境中, 因为它不是由 "空指针直接调用方法" 这种显而易见的写法触发的, 而是被自动拆箱这个隐式行为引爆的, 排查时极易摸不着头脑.

```java
// 正确的防御姿势
Integer score = getScoreFromDB();
int result = (score != null ? score : 0) + 10;

// 或使用 Optional (Java 8 正式标准化)
int result = Optional.ofNullable(score).orElse(0) + 10;
```

---

## 3. 数字的统治者: Math 科学工具与随机数的并发演进

### 3.1 `java.lang.Math` 工具箱的边界与溢出防线

`java.lang.Math` 是一个纯静态工具类, 封装了常用的数学运算. 其核心方法一览:

```java
Math.abs(-5);        // 绝对值: 5
Math.ceil(3.2);      // 向上取整: 4.0
Math.floor(3.9);     // 向下取整: 3.0
Math.round(3.5);     // 四舍五入: 4
Math.max(10, 20);    // 最大值: 20
Math.pow(2, 10);     // 幂运算: 1024.0
Math.sqrt(16);       // 平方根: 4.0
```

**大厂防溢出红线: `Math.addExact()` 系列**

整数溢出是一个极度危险且极难发现的隐患. 两个 `int` 类型的大数相加, 结果溢出时不会抛出任何异常, 而是**静默地回绕 (wrap around) 成一个错误的负数**, 程序继续运行, 带着一个错误的数据向下游传播:

```java
int a = Integer.MAX_VALUE; // 2147483647
int b = 1;
int c = a + b; // 结果是 -2147483648, 没有任何报错! 定时炸弹已埋入业务逻辑.
```

**Java 8 正式标准化**引入了 `Math.addExact()`, `Math.subtractExact()`, `Math.multiplyExact()` 等 **Exact 系列方法**. 它们在运算溢出时会立即抛出 **`ArithmeticException`**, 将潜在的数据错误暴露在第一现场, 而不是让它无声无息地流入下游:

```java
// 安全的溢出防御写法
int c = Math.addExact(Integer.MAX_VALUE, 1); // 立即抛出 ArithmeticException: integer overflow
```

在涉及订单金额, 积分累加, 库存计算等核心业务场景中, 应当优先使用 Exact 系列方法, 或直接升级为 `BigDecimal` / `BigInteger` 架构.

---

### 3.2 高并发随机数的血泪史

**`java.util.Random` 的致命缺陷**

`java.util.Random` 是绝大多数入门教程默认推荐的随机数工具, 但它在高并发场景下是一颗性能炸弹.

其底层原理: `Random` 维护了一个 **`AtomicLong seed`** (原子长整型种子). 每次调用 `nextInt()` 等方法时, 它需要通过 **CAS (Compare-And-Swap)** 操作来更新这个全局共享的种子.

在高并发场景下 (例如上万个线程同时调用同一个 `static Random` 实例的 `nextInt()`), 会发生以下惨剧:

1. 所有线程同时尝试用 CAS 更新 `seed`.
2. CAS 本质上是一种乐观锁, 只有一个线程能成功, 其余所有线程 **CAS 失败后进入自旋 (Spin) 重试**.
3. 在极高并发下, 大量线程陷入持续自旋等待, **CPU 使用率瞬间飙升至 100%**, 服务器直接卡死, 所有正常业务请求被阻塞.

**解耦救星: `ThreadLocalRandom`**

`ThreadLocalRandom` 在 **Java 7 正式标准化**引入, 是专门为高并发设计的随机数工具.

其底层原理与 `Random` 截然不同: **每个线程在自己的 `Thread` 对象内部持有一份独立的随机种子**, 而不是共享一个全局种子. 生成随机数时, 每个线程只操作自己私有的种子, **完全不存在任何锁竞争, 也不存在 CAS 自旋等待**.

```java
// 高并发正确姿势
// 错误: static Random 引发 CAS 竞争风暴
private static final Random random = new Random();
int randomValue = random.nextInt(100);

// 正确: ThreadLocalRandom 线程私有种子, 零竞争
int randomValue = ThreadLocalRandom.current().nextInt(100);
```

> **大厂 CR 红线**: 在任何多线程环境下, 全面禁止使用 `java.util.Random`. 统一替换为 `ThreadLocalRandom.current()`. 这是一个对代码改动极小, 但对高并发性能提升极其显著的优化.

---

## 4. 克隆分身术: 浅拷贝与深拷贝的内存肉搏

### 4.1 浅拷贝 (Shallow Copy) 与 `Cloneable` 的历史巨坑

Java 的对象克隆机制通过 `Object.clone()` 方法实现. 要使一个类支持克隆, 必须:

1. 实现 `Cloneable` **标志接口 (Marker Interface)** (该接口本身没有任何方法, 仅作为权限标记).
2. 重写 `clone()` 方法并调用 `super.clone()`.

```java
class Address {
    String city;
    Address(String city) { this.city = city; }
}

class User implements Cloneable {
    String name;
    Address address; // 引用类型字段

    @Override
    public User clone() throws CloneNotSupportedException {
        return (User) super.clone();
    }
}
```

`super.clone()` 执行的是**浅拷贝**: 它会为 `User` 对象在堆上开辟一块新内存, 并将原对象的所有字段值逐一复制过去. 对于 `String name` 这样的基本类型或不可变引用, 复制没有问题. 但对于 `Address address` 这个引用类型字段, **浅拷贝只复制了引用 (指针) 本身, 而没有复制引用所指向的对象**.

**内存指针拆解:**

    堆内存:
    [原 User 对象] --> address 字段 --> [同一个 Address 对象 {city="Beijing"}]
                                                ^
    [克隆 User 对象] --> address 字段 --------- (指向同一个 Address 对象!)

这意味着原对象和克隆对象的 `address` 字段**指向堆内存中同一个 `Address` 实体**. 任何一方通过 `user.address.city = "Shanghai"` 修改 `city`, **另一方看到的 `city` 也会同步变化**, 数据污染就此发生.

---

### 4.2 深拷贝 (Deep Copy) 的工业界标准解法

深拷贝的目标是: **在堆内存中为对象及其所有层级的引用类型子对象, 全部开辟独立的新空间**, 彻底切断两个对象之间的任何内存关联.

**方案一: 手写嵌套克隆**

让 `Address` 也实现 `Cloneable`, 并在 `User.clone()` 中手动克隆 `address` 字段:

```java
class Address implements Cloneable {
    String city;
    @Override
    public Address clone() throws CloneNotSupportedException {
        return (Address) super.clone();
    }
}

class User implements Cloneable {
    String name;
    Address address;

    @Override
    public User clone() throws CloneNotSupportedException {
        User cloned = (User) super.clone();
        cloned.address = this.address.clone(); // 手动深拷贝引用类型字段
        return cloned;
    }
}
```

**方案二: 序列化/反序列化 (通用深拷贝)**

利用 Java 序列化机制, 将对象序列化为字节流再反序列化回来, 可以实现任意深度的深拷贝, 无需为每一层手动实现克隆:

```java
// 需要 User 及其所有引用类型字段实现 Serializable 接口
public static <T extends Serializable> T deepCopy(T original) throws Exception {
    ByteArrayOutputStream bos = new ByteArrayOutputStream();
    new ObjectOutputStream(bos).writeObject(original);
    ByteArrayInputStream bis = new ByteArrayInputStream(bos.toByteArray());
    return (T) new ObjectInputStream(bis).readObject();
}
```

此方案的缺点是性能开销相对较大, 适用于对象层级深而复杂的场景. 对于高频调用场景, 应优先考虑下面提到的现代方案.

---

### 4.3 现代 Java 对拷贝的降维打击: Record

**`Record` 在 Java 14 首次引入预览 (Preview), 并于 Java 16 正式标准化.**

`Record` 是一种特殊的类, 专为**不可变数据载体 (Immutable Data Carrier)** 设计. 一个 `record` 类型的对象在被创建后, 其所有字段都无法被修改:

```java
// 用 record 声明一个不可变的用户数据模型
record User(String name, Address address) {}
record Address(String city) {}

User user1 = new User("Alice", new Address("Beijing"));
// user1.address().city 无法被修改, 因为 record 没有 setter
// 任何修改都必须创建新对象, 这保证了对象本身的不可变性
```

当一个对象是**不可变的 (Immutable)**, 拷贝这个概念本身就失去了意义. 你无法修改原对象, 也无法通过副本去影响原对象. 多个线程可以**零风险地共享同一个 `record` 实例**, 根本不需要任何拷贝逻辑. 这是从设计层面彻底消灭了浅拷贝/深拷贝问题的根源.

> **架构建议**: 在设计 DTO (数据传输对象), VO (值对象), 配置类等数据容器时, 优先使用 `record` 代替普通 POJO + 手写克隆逻辑, 这是现代 Java 的最佳实践.

---

## 5. 时间与空间的维度: 彻底洗白 Java 日期时间 API

### 5.1 老旧 API 的高并发血案: `SimpleDateFormat` 的致命缺陷

在 **Java 8 之前**, 日期格式化的标准工具是 `SimpleDateFormat`. 然而它在多线程下是一个彻头彻尾的定时炸弹.

**根本原因**: `SimpleDateFormat` 内部持有一个 `Calendar` 对象作为成员变量来存储解析/格式化的中间状态. 当多个线程共享同一个 `SimpleDateFormat` 实例并发调用 `parse()` 或 `format()` 时, 线程 A 设置的 `Calendar` 状态会被线程 B 的操作覆盖, 导致输出了错误的时间字符串, 或者抛出 `NumberFormatException`. 更恐怖的是, 这类 Bug 具有**随机性和难复现性**, 只在特定并发压力下才会触发, 线下测试几乎不可能发现.

```java
// 大厂绝对禁止的写法
// 将 SimpleDateFormat 声明为 static, 在多线程环境下共享同一个实例
private static final SimpleDateFormat sdf = new SimpleDateFormat("yyyy-MM-dd");

// 多线程并发调用 sdf.format() 或 sdf.parse() -> 数据错乱, 线上故障
```

---

### 5.2 现代守护神: `java.time` 新一代日期时间 API

`java.time` 包 (基于 **Joda-Time** 库设计) 在 **Java 8 正式标准化**引入, 彻底解决了老旧 API 的所有痛点.

**核心三剑客:**

| 类名 | 用途 | 特点 |
|---|---|---|
| **`LocalDate`** | 仅表示日期 (年/月/日), 无时间, 无时区 | 不可变, 线程安全 |
| **`LocalTime`** | 仅表示时间 (时/分/秒/纳秒), 无日期, 无时区 | 不可变, 线程安全 |
| **`LocalDateTime`** | 同时表示日期和时间, 无时区 | 不可变, 线程安全 |

它们与 `String` 一样, 所有 "修改" 操作都会返回一个**新的对象**, 而不是修改自身. 这赋予了它们天然的线程安全性.

```java
LocalDate today = LocalDate.now();                          // 2025-07-15
LocalDate birthday = LocalDate.of(1995, 6, 20);
long age = ChronoUnit.YEARS.between(birthday, today);       // 计算年龄

LocalDateTime now = LocalDateTime.now();
LocalDateTime nextWeek = now.plusDays(7);                   // 加 7 天, 返回新对象, 原对象不变

// 日期格式化 (线程安全的 DateTimeFormatter)
DateTimeFormatter formatter = DateTimeFormatter.ofPattern("yyyy年MM月dd日");
String formatted = now.format(formatter);                   // "2025年07月15日"
```

---

### 5.3 时区与格式化安全: `ZonedDateTime` 与 `DateTimeFormatter`

**跨时区时间处理** 使用 `ZonedDateTime`:

```java
ZonedDateTime shanghaiTime = ZonedDateTime.now(ZoneId.of("Asia/Shanghai"));
ZonedDateTime newYorkTime = shanghaiTime.withZoneSameInstant(ZoneId.of("America/New_York"));
// 同一个时刻, 在不同时区的本地表示
```

**线程安全的格式化工具** `DateTimeFormatter`:

`DateTimeFormatter` 是**不可变的 (Immutable)**, 因此它天然是线程安全的. 可以放心声明为 `static final` 常量在多线程间共享:

```java
// 正确且高效: static final 共享, 零风险
private static final DateTimeFormatter FORMATTER =
    DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

// 在任意线程中直接调用, 绝对安全
String timestamp = LocalDateTime.now().format(FORMATTER);
```

---

## 6. 工业级数学精度与大数克星

### 6.1 浮点数失真风暴

```java
System.out.println(0.1 + 0.2); // 输出: 0.30000000000000004
```

这不是 Java 的 Bug, 而是**所有遵循 IEEE 754 标准的计算机语言的共同困境**. 根本原因在于: 计算机底层使用二进制存储数字, 而 `0.1` 这样的十进制小数, 在二进制中是一个**无限循环小数** (就像 `1/3` 在十进制中是 `0.3333...`). 有限位数的浮点数寄存器无法精确表示它, 只能存储一个无限接近但不等于 `0.1` 的近似值. 两个近似值相加, 误差被放大并显现出来.

对于电商价格, 金融账单, 税务计算等**精度敏感**的场景, 使用 `double` 进行运算是一条不可逾越的红线.

---

### 6.2 金融级精度之王: `BigDecimal`

**构造方法的生死抉择**:

```java
// 死路: 用 double 构造, double 本身就已经失真了!
BigDecimal wrong = new BigDecimal(0.1);
System.out.println(wrong);
// 输出: 0.1000000000000000055511151231257827021181583404541015625 (噩梦)

// 正路一: 用 String 构造, 精确无误
BigDecimal correct1 = new BigDecimal("0.1");

// 正路二: 使用 BigDecimal.valueOf(), 内部通过 Double.toString() 转换, 也是安全的
BigDecimal correct2 = BigDecimal.valueOf(0.1);
```

**四则运算:**

```java
BigDecimal price = new BigDecimal("19.99");
BigDecimal quantity = new BigDecimal("3");
BigDecimal discount = new BigDecimal("0.85");

BigDecimal subtotal = price.multiply(quantity);              // 59.97
BigDecimal finalPrice = subtotal.multiply(discount);         // 50.9745
```

**除法运算的必备规约: `RoundingMode`**

`BigDecimal` 的除法必须指定保留小数位数与舍入模式, 否则一旦结果是无限循环小数 (如 `1 / 3`), 将立即抛出 `ArithmeticException` 导致线程崩溃:

```java
BigDecimal a = new BigDecimal("10");
BigDecimal b = new BigDecimal("3");

// 致命写法: a.divide(b) -> ArithmeticException: Non-terminating decimal expansion
// BigDecimal result = a.divide(b);

// 正确写法: 明确指定保留 2 位小数, 使用银行家舍入 (金融标准)
BigDecimal result = a.divide(b, 2, RoundingMode.HALF_EVEN); // 3.33

// 常用舍入模式:
// RoundingMode.HALF_UP   : 四舍五入 (常见)
// RoundingMode.HALF_EVEN : 银行家舍入, 五入偶数 (金融系统标准, 减少累积误差)
// RoundingMode.DOWN      : 截断 (向零取整)
```

> **大厂 CR 红线**: 任何涉及货币计算的代码, 全面禁止 `float` 和 `double`. 统一使用 `BigDecimal` 并在所有除法操作上强制指定 `RoundingMode`.

---

## 7. 现代 Java 工具链的颠覆式进化 (基于 JDK 21 顶峰)

### 7.1 终结字符串拼接噩梦: String Templates (字符串模板)

在 JDK 21 之前, 构建包含变量的字符串有以下几种主流方式, 各有痛点:

```java
// 方式一: 拼接 (可读性差, 引号和 + 号满天飞)
String msg1 = "My name is " + name + ", age is " + age;

// 方式二: String.format (性能有一定开销, 格式符与参数分离, 容易写错)
String msg2 = String.format("My name is %s, age is %d", name, age);

// 方式三: formatted() (Java 15 正式标准化, 是 String.format 的实例方法版)
String msg3 = "My name is %s, age is %d".formatted(name, age);
```

**String Templates 在 Java 21 首次引入预览 (Preview)**, 提供了一种更优雅, 更安全, 更直观的解决方案:

```java
// 使用 STR 模板处理器 (String Templates, Java 21 Preview)
String name = "Alice";
int age = 30;
String msg = STR."My name is \{name}, age is \{age}";
// 输出: My name is Alice, age is 30
```

`\{expression}` 语法将变量 (或任意表达式) 直接嵌入字符串中, 编译器在编译时会对表达式进行求值和嵌入. 相比字符串拼接, 它的可读性大幅提升; 相比 `String.format`, 它将格式与参数融为一体, 消灭了参数错位的可能性.

> **注意**: String Templates 在 JDK 21 中为预览特性, 需要在编译和运行时添加 `--enable-preview` 参数. 请持续关注后续 LTS 版本的正式标准化进展.

---

## 8. 附录: 核心 API 设计大厂 Code Review 性能调优红线重构

---

### 反面教材 1: `java.util.Random` 并发自旋风暴 -> `ThreadLocalRandom` 零竞争架构

**问题代码 (高并发 CPU 卡死的元凶):**

```java
// 高并发抽奖服务
public class LotteryService {
    // 致命错误: static Random 实例被所有线程共享
    private static final Random RANDOM = new Random();

    public int drawPrize() {
        // 上万线程同时调用, CAS 自旋竞争 AtomicLong seed, CPU 瞬间 100%
        return RANDOM.nextInt(100);
    }
}
```

**优雅重构 (Java 7 标准化 `ThreadLocalRandom`, 并发零锁零竞争):**

```java
public class LotteryService {

    public int drawPrize() {
        // 每个线程访问自己私有的种子, 无锁, 无竞争, 性能与单线程等价
        return ThreadLocalRandom.current().nextInt(100);
    }
}
```

---

### 反面教材 2: 浅拷贝订单数据污染 -> 深拷贝或 `record` 不可变模型

**问题代码 (克隆后修改子对象, 原始订单数据被神秘篡改):**

```java
class OrderItem implements Cloneable {
    String productName;
    int quantity;
}

class Order implements Cloneable {
    String orderId;
    OrderItem item; // 引用类型字段

    @Override
    public Order clone() throws CloneNotSupportedException {
        return (Order) super.clone(); // 浅拷贝! item 字段仍指向同一个对象
    }
}

// 调用处:
Order original = new Order("ORD-001", new OrderItem("iPhone", 1));
Order cloned = original.clone();
cloned.item.quantity = 99;  // 修改克隆对象的 item
// 此时 original.item.quantity 也变成了 99! 原始订单数据被污染!
```

**优雅重构方案一: 手动深拷贝, 彻底切断引用**

```java
class OrderItem implements Cloneable {
    String productName;
    int quantity;

    @Override
    public OrderItem clone() throws CloneNotSupportedException {
        return (OrderItem) super.clone(); // OrderItem 只有基本类型, 浅拷贝即深拷贝
    }
}

class Order implements Cloneable {
    String orderId;
    OrderItem item;

    @Override
    public Order clone() throws CloneNotSupportedException {
        Order cloned = (Order) super.clone();
        cloned.item = this.item.clone(); // 手动为引用类型字段执行深拷贝
        return cloned;
    }
}
```

**优雅重构方案二: 直接重构为 Java 16 标准化 `record` 纯不可变数据模型 (终极解法)**

    record OrderItem(String productName, int quantity) {}
    record Order(String orderId, OrderItem item) {}
    
    // record 字段全部不可变, 无法被任何人修改
    // 无需任何拷贝逻辑, 多线程安全共享同一个实例, 从根源消灭问题

---

### 反面教材 3: `static SimpleDateFormat` 多线程时间错乱 -> `DateTimeFormatter` 线程安全架构

**问题代码 (高并发下日志时间格式诡异错乱):**

```java
public class OrderService {
    // 致命错误: static SimpleDateFormat 被所有线程共享
    // 内部 Calendar 状态在并发写入时相互覆盖, 输出错误时间
    private static final SimpleDateFormat SDF =
        new SimpleDateFormat("yyyy-MM-dd HH:mm:ss");

    public String getCurrentTime() {
        return SDF.format(new Date()); // 多线程并发调用 -> 时间错乱
    }
}
```

**优雅重构 (Java 8 标准化 `DateTimeFormatter`, 天然不可变, static 共享零风险):**

```java
public class OrderService {
    // DateTimeFormatter 是不可变对象, 声明为 static final 共享完全安全
    private static final DateTimeFormatter FORMATTER =
        DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss");

    public String getCurrentTime() {
        return LocalDateTime.now().format(FORMATTER); // 任意并发, 永远正确
    }
}
```

---

### 反面教材 4: `double` 金额计算精度灾难 -> `BigDecimal` 金融级精度架构

**问题代码 (月底对账神秘产生几分钱误差):**

```java
public class RefundService {

    public double calculateRefund(double originalPrice, double discountRate, int quantity) {
        // double 运算产生浮点误差, 月底累计可能差几分到几元
        return originalPrice * discountRate * quantity;
    }
}

// 调用:
double refund = calculateRefund(19.99, 0.85, 3);
// 期望: 50.9745, 实际可能: 50.97449999999... -> 大量订单累计后, 账目对不上!
```

**优雅重构 (全线 `BigDecimal` 架构, 强制规约除法舍入模式):**

```java
public class RefundService {

    public BigDecimal calculateRefund(String originalPrice, String discountRate, int quantity) {
        BigDecimal price    = new BigDecimal(originalPrice);  // 必须用 String 构造
        BigDecimal discount = new BigDecimal(discountRate);
        BigDecimal qty      = BigDecimal.valueOf(quantity);

        // 乘法: 直接调用 multiply
        BigDecimal subtotal = price.multiply(qty);

        // 除法: 必须指定保留位数与舍入模式, 金融场景推荐 HALF_EVEN (银行家舍入)
        // 若此处是乘法则无需指定, 但最终结果入库前通常需要统一 scale
        return subtotal.multiply(discount)
                       .setScale(2, RoundingMode.HALF_EVEN);
    }
}

// 调用:
BigDecimal refund = calculateRefund("19.99", "0.85", 3);
// 输出: 50.97 (精确, 经过银行家舍入, 可直接入账)
```
