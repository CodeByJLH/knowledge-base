# Java 变量, 数据类型与现代代码风格全景指南

> **作者视角**: 本指南由一位长期担任一线大厂 Code Review 主席的资深技术专家撰写, 基于 **JDK 21 LTS** 规范, 旨在帮助自学者和初中级开发人员从第一天起就写出符合工业级标准, 优雅且易于维护的 Java 代码, 彻底摆脱 "野路子" 的坏习惯.

---

## 1. 变量的本质与内存画卷

### 1.1 变量在内存中到底是什么?

很多初学者把"变量"理解为一个抽象的数学符号, 但在 Java 的世界里, 变量是一件极其具体的事情 —— 它是 **JVM 在内存中申请的一块有明确大小的存储空间**, 并为这块空间绑定了一个人类可读的标签名称.

我们来拆解变量声明的三个组成部分:

```java
int userAge = 25;
```

用一个经典的酒店比喻来彻底拿下这个概念:

- **变量名 (`userAge`)** 就是酒店走廊上的 **"门牌号"**. 它是你找到这个房间的唯一凭证. 你不需要知道这个房间在几楼几号, 只需要喊一声 "userAge", 服务员就能精准带你过去.
- **数据类型 (`int`)** 就是 **"房间的规格"**. `byte` 是只能放一张行军床的经济单间 (1字节), `int` 是舒适的标准间 (4字节), `long` 是带会客厅的豪华套间 (8字节), `double` 是带私人泳池的总统套房 (8字节). 规格决定了这个房间能容纳的"客人体量".
- **变量值 (`25`)** 就是 **"入住的客人"**. 客人可以退房换人 (重新赋值), 但房间的规格 (类型) 不会因此改变. 你不能把一个体重一吨的大象塞进一间经济单间 —— 编译器会在你尝试这么做之前就把你拦下来.

这个比喻揭示了 Java 作为强类型语言的核心哲学: **"先定规格, 再入住客人"**, 任何试图越界的行为都会被提前拦截.

---

### 1.2 基本数据类型 vs 引用数据类型的内存分野

理解这两类类型的核心, 在于理解 JVM 内存模型中两块最重要的区域:

**栈内存 (Stack)**: 线程私有, 速度极快, 生命周期与方法调用绑定. 方法调用时自动分配, 方法结束时自动销毁. **局部变量**就住在这里.

**堆内存 (Heap)**: 全局共享, 由 GC (垃圾回收器) 统一管理. **对象实例**就住在这里.

这两者的核心差异在于:

- **基本数据类型** (`int`, `double`, `boolean` 等) 的局部变量, 其**值直接存放在栈上**. 代码 `int age = 25;` 执行后, 栈上那块 4 字节的内存里直接存储着数字 `25`. 简单粗暴, 高效直接.

- **引用数据类型** (所有 `class`, `interface`, `数组`) 的变量, 其在栈上存放的**并非对象本身, 而是一串指向堆内存的地址指针**. 代码 `String name = new String("Alice");` 执行后, 字符串对象 `"Alice"` 在堆上开辟空间, 而栈上的 `name` 变量里存的只是一个类似 `0x7f3a9c01` 这样的内存地址. `name` 变量本身只是一个"门牌号", 真正的豪华套房 (对象) 在堆的某个角落里.

这个区别是理解后续 `==` 比较陷阱, 参数传递行为和 GC 工作原理的根基.

---

## 2. 硬核全景解剖: Java 数据类型

### 2.1 四大类八种基本数据类型 (Primitive Types)

#### 2.1.1 整数型

| 类型 | 字节占用 | 取值范围 | 典型使用场景 |
|---|---|---|---|
| **`byte`** | 1 字节 (8 bit) | -128 ~ 127 | 文件流处理, 网络字节操作 |
| **`short`** | 2 字节 (16 bit) | -32,768 ~ 32,767 | 几乎不用, 历史遗留 |
| **`int`** | 4 字节 (32 bit) | -2^31 ~ 2^31-1 | **整数的默认首选类型** |
| **`long`** | 8 字节 (64 bit) | -2^63 ~ 2^63-1 | 时间戳, 数据库ID, 超大整数 |

**关于 `long` 类型必须加后缀 `L` 的深层原因**:

Java 编译器在处理整数字面量时, 默认将其识别为 `int` 类型. 当你写下:

```java
long population = 8000000000; // 编译错误! 80亿超出了 int 的范围
```

编译器在把这个字面量 "装入" `long` 变量之前, 会先尝试将其作为 `int` 解析, 而 80 亿已经远远超出了 `int` 的上限 (~21亿), 解析就会直接失败. 后缀 `L` (或小写 `l`, 但强烈建议用大写 `L` 避免与数字 `1` 混淆) 是在告诉编译器: **"请直接将这个字面量作为 long 类型来处理, 不要先经过 int."**

```java
long population = 8000000000L; // 正确
```

#### 2.1.2 浮点型

| 类型 | 字节占用 | 精度 | 典型使用场景 |
|---|---|---|---|
| **`float`** | 4 字节 | 约 6~7 位有效小数 | 几乎不推荐使用 |
| **`double`** | 8 字节 | 约 15~16 位有效小数 | 科学计算, 非金融场景 |

**关于 `float` 类型必须加后缀 `F` 的原因**: 与 `long` 同理, Java 浮点字面量默认是 `double` 类型 (8字节). 不加 `F` 时, 编译器会拒绝将一个 `double` 字面量隐式"降级"塞入 `float` (精度损失), 因此必须显式声明:

```java
float price = 9.99F; // 必须加 F
double ratio = 3.14159; // double 是浮点字面量的默认类型, 无需后缀
```

---

#### 2.1.3 【工业界血泪控诉】: 金融计算中绝对禁止 float 和 double

这是每一位 Java 开发者都必须被烙印在脑海里的铁律. 请看下面这段"看似无害"的代码:

```java
double price = 0.1 + 0.2;
System.out.println(price); // 你觉得会输出 0.3? 太天真了.
// 实际输出: 0.30000000000000004
```

这不是 Java 的 bug, 这是 IEEE 754 浮点数标准的**本质特性**. `float` 和 `double` 在底层使用二进制科学计数法存储数值, 而像 `0.1` 这样的十进制小数, 在二进制中是**无限循环小数** (就像十进制中的 `1/3 = 0.33333...`), 因此存储时必然存在截断误差.

在普通的科学计算中, 这点误差可以容忍. 但在金融系统里, 这意味着什么? 意味着你帮客户计算了一笔 10 亿元的交易, 多收了或少收了几分钱, 或者年终对账时账目对不平, 然后你的老板收到了监管机构的罚款通知.

**工业级铁律: 所有涉及货币, 价格, 税率, 财务对账的计算, 必须且只能使用 `java.math.BigDecimal`.**

`BigDecimal` 使用十进制任意精度算法, 可以精确表示任何十进制小数:

```java
// 正确做法: 必须使用字符串构造器, 而不是 double 构造器!
BigDecimal price1 = new BigDecimal("0.1");
BigDecimal price2 = new BigDecimal("0.2");
BigDecimal total = price1.add(price2);
System.out.println(total); // 精确输出: 0.3

// 致命错误: 永远不要用 double 值构造 BigDecimal!
// new BigDecimal(0.1) 依然会得到那个带误差的值
```

`BigDecimal(double)` 构造器是一个历史遗留的陷阱 API. 正确方式是 **`new BigDecimal("0.1")`** (传入字符串), 或使用 **`BigDecimal.valueOf(0.1)`** (内部也是转换为字符串再解析).

---

#### 2.1.4 字符型

**`char`** 占用 **2 字节 (16 bit)**, 存储一个 Unicode 码点 (范围 `\u0000` ~ `\uFFFF`). 这是因为 Java 设计之初就支持国际化, 2 字节可以覆盖 BMP (基本多语言平面) 中绝大多数语言的字符.

```java
char letterA = 'A';       // 单引号
char chineseChar = '汉';  // 2字节可以存储汉字
char unicodeChar = '\u4e2d'; // '中' 的 Unicode 表示
```

注意 `char` 是无符号类型, 其数值范围是 0 ~ 65535, 可以参与数值运算 (会自动提升为 `int`).

#### 2.1.5 布尔型

**`boolean`** 从逻辑上只需要表示 `true` 或 `false` 两个状态, 1 bit 即可胜任. 然而 **JVM 规范并未强制规定 `boolean` 的底层存储大小**, 这取决于具体的 JVM 实现:

- 作为**局部变量或字段**, 大多数 JVM 实现 (如 HotSpot) 会使用 **4 字节 (int)** 来存储 `boolean`, 因为 32 位 CPU 的最小寻址单位就是 4 字节, 用 4 字节操作比拆位运算更高效.
- 作为 **`boolean[]` 数组元素**, HotSpot 则使用 **1 字节** 存储.

结论: **不要依赖 `boolean` 的底层字节大小做任何假设**, 将其当作一个纯粹的逻辑类型使用即可.

---

### 2.2 引用数据类型 (Reference Types)

Java 中除八种基本类型外, 其余所有类型均为引用类型:

- **类 (Class)**: 对象的蓝图. 如 `ArrayList`, `HashMap`, 以及你自己定义的所有 POJO.
- **接口 (Interface)**: 行为契约的定义. 如 `Comparable`, `Runnable`.
- **数组 (Array)**: 同类型元素的有序集合. 如 `int[]`, `String[]`. 注意数组本身是对象, 存储在堆上.

**String —— 最特殊的引用类型**:

`String` 在 Java 中享有最高"VIP待遇": 它是唯一一个有字面量语法 (`"hello"`) 的非基本类型. 其背后有一套重要的 JVM 优化机制 —— **字符串常量池 (String Constant Pool)**:

```java
String s1 = "hello"; // 字面量方式: 先在常量池查找, 没有则创建
String s2 = "hello"; // 常量池中已存在, 直接返回同一个引用
String s3 = new String("hello"); // 强制在堆上新建一个对象

System.out.println(s1 == s2);      // true: 指向常量池同一地址
System.out.println(s1 == s3);      // false: s3 是堆上的新对象
System.out.println(s1.equals(s3)); // true: 内容比较才正确
```

**铁律: String 的相等性比较, 永远使用 `.equals()`, 永远不要用 `==`.**

---

### 2.3 高频面试大坑: 自动装箱与拆箱机制

Java 的泛型不支持基本类型 (如 `List<int>` 是非法的), 因此每种基本类型都有一个对应的**包装类 (Wrapper Class)**: `int` → `Integer`, `double` → `Double`, `boolean` → `Boolean` 等.

**自动装箱 (Autoboxing)**: 基本类型 → 包装类, 编译器自动调用 `Integer.valueOf(int)`.
**自动拆箱 (Unboxing)**: 包装类 → 基本类型, 编译器自动调用 `intValue()`.

```java
Integer a = 10;  // 自动装箱: 等价于 Integer.valueOf(10)
int b = a;       // 自动拆箱: 等价于 a.intValue()
```

#### 2.3.1 Integer 缓存池 (IntegerCache) —— 面试必考的深水炸弹

`Integer.valueOf()` 有一个鲜为人知但极为重要的内部缓存机制: **JVM 会预先缓存 -128 到 127 范围内的所有 `Integer` 对象**. 当你请求这个范围内的值时, 会直接返回缓存中已有的对象引用, 而不是创建新对象.

```java
Integer a = 127;
Integer b = 127;
System.out.println(a == b); // true: 两者指向缓存中的同一个对象

Integer c = 128;
Integer d = 128;
System.out.println(c == d); // false: 128 超出缓存范围, 各自新建了对象
System.out.println(c.equals(d)); // true: equals() 比较的是数值
```

这个坑的根源在于: 你以为你在用 `==` 比较数值, 实际上你在比较**内存地址**. 两个 `127` 因为走了缓存所以地址相同 (碰巧为 `true`), 但两个 `128` 各自在堆上新建, 地址当然不同.

**铁律: 包装类之间的数值比较, 永远使用 `.equals()`, 永远不要用 `==`.**

---

## 3. 坚守不变性: Java 常量的深度修炼

### 3.1 深度揭秘: 什么是"魔法值" (Magic Values)?

**魔法值** (Magic Values), 也叫**硬编码字面量**, 是指在代码逻辑中直接写死的, 没有明确名称解释的数字或字符串. 例如:

```java
// 代码中充斥着魔法值的真实案例:
if (user.getStatus() == 3) {
    price = price * 0.85;
    sendNotification(user, "TYPE_02");
}
```

请问: `3` 是什么状态? `0.85` 是几折优惠? `"TYPE_02"` 是什么通知类型? 只有当初写下这段代码的"神秘术士"才知道这些咒语的含义. 这就是"魔法值"名称的由来 —— **它像魔法咒语一样, 外人根本看不懂**.

把魔法值比作"地下接头暗号": 两个接头的地下工作者都知道 "3" 代表"已激活", 但这个暗号对所有第三方来说都是密文. 代码维护就是一件长期的团队协作工程, 任何只有"当事人才懂"的暗号都是对团队智力资源的公然掠夺.

**魔法值的三大罪状**:

**罪状一: 可读性极差.** 过了三个月, 连作者本人都不记得 `3` 代表"已激活"还是"已锁定". 这不是玩笑 —— 代码审查的真实案例中, 工程师反复阅读自己三个月前写的代码, 然后发 Slack 消息问同事: "这个 `3` 是什么意思?"

**罪状二: 极难维护.** 如果这个 `3` 在整个 50 万行的项目中硬编码了 200 次, 当产品经理微笑着告诉你"我们把'已激活'状态改成用 `5` 表示吧", 你的心情会如何? 全局搜索替换? 但 `3` 这个数字也出现在循环次数, 数组索引等无数其他语境中, 你怎么区分?

**罪状三: 极易写错.** 散落各处的硬编码没有任何编译期保护. 某人不小心把 `3` 写成了 `3 ` (多了个空格), 或者写成了 `33`, 编译器不会报任何错误, 但运行时 bug 就悄悄种下了.

大厂普遍将 **"在业务逻辑中出现无注释的魔法值"** 列为 Code Review 的**一票否决红线**, 直接打回重写, 无需商量.

---

### 3.2 符号常量与 final 关键字

**字面量 (Literal)** 是指直接写死在代码里的值, 如整数 `100`, 字符串 `"SUCCESS"`, 布尔值 `true`. 字面量本身没有名字, 因此一旦散落在代码各处, 就会退化为魔法值.

消灭魔法值的标准武器是 **`public static final` 符号常量**:

```java
public class OrderConstants {
    // 标准的全局符号常量定义方式
    public static final int STATUS_PENDING   = 1; // 待支付
    public static final int STATUS_ACTIVE    = 3; // 已激活
    public static final int STATUS_CANCELLED = 5; // 已取消

    public static final double VIP_DISCOUNT_RATE = 0.85; // VIP 折扣率
    public static final String NOTIFY_TYPE_SMS   = "TYPE_02"; // 短信通知
}
```

重构后的业务代码瞬间变得自解释:

```java
if (user.getStatus() == OrderConstants.STATUS_ACTIVE) {
    price = price.multiply(BigDecimal.valueOf(OrderConstants.VIP_DISCOUNT_RATE));
    sendNotification(user, OrderConstants.NOTIFY_TYPE_SMS);
}
```

任何人看到这段代码, 无需任何注释, 都能立刻理解业务含义.

#### 3.2.1 final 修饰基本类型 vs 引用类型的核心区别

这是一个被大量初学者忽视的深坑:

**`final` 修饰基本类型**: 变量的**值**不可变. 一旦赋值, 数值将永远不可更改.

```java
final int MAX_SIZE = 100;
MAX_SIZE = 200; // 编译错误: 无法为 final 变量赋值
```

**`final` 修饰引用类型**: 变量的**引用地址**不可变, 但该地址指向的对象内部属性**依然可变**!

```java
final List<String> names = new ArrayList<>();
names = new ArrayList<>();   // 编译错误: 引用地址不可改变
names.add("Alice");          // 完全合法! 对象内部可以修改
names.add("Bob");            // 完全合法!
```

`final` 只是钉死了"门牌号"指向的房间不能换, 但房间里的家具你随便搬. 这意味着 **`final List` 并不是真正的不可变集合**, 你依然可以向其中添加或删除元素. 如果需要真正的不可变, 需要使用下一节介绍的不可变集合工厂方法.

---

### 3.3 现代不可变集合常量

> **版本标注**: `List.of()`, `Set.of()`, `Map.of()` 系列工厂方法在 **Java 9 正式标准化引入**.

在 Java 9 之前, 创建一个"只读"集合需要这样写:

```java
// Java 8 及之前的繁琐写法:
List<String> allowedRoles = new ArrayList<>();
allowedRoles.add("ADMIN");
allowedRoles.add("OPERATOR");
allowedRoles = Collections.unmodifiableList(allowedRoles); // 两步才能只读
```

Java 9 引入的集合工厂方法彻底简化了这一过程, 且返回的是**真正的不可变集合** (调用 `add()` 会直接抛出 `UnsupportedOperationException`):

```java
// Java 9+ 的优雅写法:
public static final List<String> ALLOWED_ROLES = List.of("ADMIN", "OPERATOR", "VIEWER");
public static final Set<String> FORBIDDEN_WORDS = Set.of("spam", "ads", "illegal");
public static final Map<String, Integer> HTTP_STATUS = Map.of(
    "OK", 200,
    "NOT_FOUND", 404,
    "SERVER_ERROR", 500
);
```

这类常量集合的优势是三重的:
1. **不可变性有编译和运行时双重保护**, 任何试图修改的操作都会在运行时抛出异常.
2. **内存效率更高**, JVM 可以对这类不可变对象做更多优化.
3. **线程安全**, 不可变对象天然是线程安全的, 无需任何同步措施.

---

## 4. 标识符命名规范与文件约束

### 4.1 编译器硬性死理 (必须严格遵守)

这不是"建议", 这是 Java 编译器设立的死亡红线. 违反这些规则, 代码直接无法编译.

**规则一: public 类名与源文件名必须严格一致.**

如果你的类声明为 `public class UserController`, 那么这个文件名必须是且只能是 `UserController.java`. 大小写完全一致, 一个字母都不能差. 这是 Java 编译器的强制约束, 用于保证 `.class` 字节码文件的类路径查找机制正常工作.

```
// 类名: UserController
// 文件名: UserController.java  ✓ 正确
// 文件名: usercontroller.java  ✗ 编译报错
// 文件名: User_Controller.java ✗ 编译报错
```

**规则二: 一个源文件中最多只能有一个 public 类.**

Java 规定每个 `.java` 文件中可以定义多个类, 但 **`public` 修饰的类最多只能有一个**, 且该类的名字必须与文件名匹配. 其他辅助类可以是包级私有 (无修饰符), 但它们通常应该被拆分到各自的文件中.

---

### 4.2 四大核心命名规范 (行业道德准则)

这些是行业几十年沉淀下来的最佳实践, 不遵守不会导致编译失败, 但**会导致 Code Review 被打回, 会让同事在背后悄悄叹气, 会让你在技术评级中被扣分**.

#### 4.2.1 类名/接口名: 帕斯卡命名法 (PascalCase)

每个单词的首字母大写, 其余字母小写, 单词直接拼接.

```
UserService       ✓
OrderRepository   ✓
PaymentGateway    ✓
userservice       ✗ 完全小写
User_Service      ✗ 禁止下划线
```

#### 4.2.2 方法名/变量名: 骆驼命名法 (camelCase)

第一个单词全小写, 后续每个单词首字母大写.

```java
// 变量名:
int userAge = 25;
String firstName = "Alice";
boolean isEmailVerified = true;

// 方法名 —— 必须是"动词"或"动宾短语":
user.save();                  // ✓ 动词
order.calculateTotal();       // ✓ 动宾短语
payment.processRefund();      // ✓ 动宾短语
user.data();                  // ✗ 名词, 禁止: 它到底在"获取"还是"设置"?
```

#### 4.2.3 常量名: 全大写加下划线 (UPPER_SNAKE_CASE)

所有字母大写, 单词之间用下划线 `_` 分隔. 见到这种命名, 任何人都能立刻识别出它是常量.

```java
public static final int MAX_RETRY_COUNT = 3;
public static final String DEFAULT_CHARSET = "UTF-8";
public static final double TAX_RATE_VAT = 0.13;
```

#### 4.2.4 包名: 全小写反向域名法

包名全部小写, 以公司/组织的反向域名开头, 不得出现大写字母或下划线.

```
com.alibaba.payment.service    ✓
com.google.common.collect      ✓
Com.MyCompany.MyProject        ✗ 禁止大写
com.my_company.my_project      ✗ 禁止下划线
```

---

### 4.3 有意义的命名 (Clean Code 准则)

以下这类命名方式在一线大厂的 Code Review 中会被直接 "NACK" (Not Acknowledged, 即打回):

```java
// 反面教材: 天书命名大赏
int a = getUserList().size();
String s = user.getFirstName() + " " + user.getLastName();
boolean f = checkPermission(userId);
```

看到这段代码的 Review 者需要去溯源每一行才能理解 `a`, `s`, `f` 是什么含义. 这在团队协作中是对所有人时间的粗暴浪费.

正确做法:

```java
// 优雅命名: 代码即文档
int activeUserCount = getUserList().size();
String fullName = user.getFirstName() + " " + user.getLastName();
boolean hasAdminPermission = checkPermission(userId);
```

**名字宁可写长一点, 也要做到"见名知意".** 现代 IDE 有自动补全功能, 多写几个字母的成本几乎为零. 但一个晦涩的变量名所造成的认知负担, 会在这段代码的整个生命周期内不断消耗所有阅读者的脑力资源.

**命名的终极标准**: 如果删掉这个变量的所有注释, 只看名字, 还能立刻理解它代表什么业务含义 —— 那这个名字就是合格的.

---

## 5. 现代 Java 的新时代代码风格演进 (基于 JDK 21)

### 5.1 局部变量类型推断: var 关键字

> **版本标注**: `var` 关键字在 **Java 10 正式标准化引入**.

在 Java 10 之前, 声明一个局部变量时必须在左侧写出完整的类型:

```java
// Java 9 及之前的繁琐写法:
Map<String, List<OrderItemDTO>> orderGroupedByStatus = new HashMap<String, List<OrderItemDTO>>();
```

类型名写了两遍, 冗余且易错. `var` 允许编译器根据右侧的初始化表达式自动推断类型:

```java
// Java 10+ 的简洁写法:
var orderGroupedByStatus = new HashMap<String, List<OrderItemDTO>>();
```

**重要澄清**: `var` 是编译时类型推断, **不是动态类型**. 编译完成后, `orderGroupedByStatus` 的类型被静态确定为 `HashMap<String, List<OrderItemDTO>>`, Java 依然是强类型语言. 这与 JavaScript 的 `var` (动态类型) 有本质区别.

**大厂最佳实践 —— 什么时候用 `var`, 什么时候绝对不用**:

**推荐使用 `var` 的场景**:
- 右侧表达式类型显而易见时 (如 `new` 表达式, 工厂方法返回值).
- 复杂泛型类型时 (如上例), 消除重复噪音.
- 在增强 `for` 循环中.

**严禁使用 `var` 的场景**:
- 初始化表达式不在同一行时 (推断来源不明).
- 方法返回值类型不直观时 (如 `var result = processOrder(id);` —— `result` 到底是什么类型?).
- 接口/父类类型声明场景 (破坏多态设计).
- **方法参数和字段定义不允许使用 `var`** (这是语法层面的硬限制).

```java
// 好: 类型显而易见
var userList = new ArrayList<UserDTO>();
var name = user.getFullName(); // 显然是 String

// 坏: 类型模糊, 可读性下降
var result = someService.process(request); // result 是什么? 鬼知道
```

---

### 5.2 不变量的终极贯彻: Record 关键字

> **版本标注**: `record` 关键字在 **Java 14 引入预览 (Preview)**, 在 **Java 16 正式标准化**.

大厂推崇**不可变性 (Immutability)** 的核心理由: 不可变对象天然线程安全, 无需加锁; 状态不可变意味着行为可预测; 不可变数据更易于测试和推理.

在 `record` 出现之前, 定义一个不可变的数据传输对象 (DTO) 需要写大量样板代码:

```java
// Java 15 及之前: 一个简单 DTO 需要 20+ 行
public final class UserDTO {
    private final long id;
    private final String name;
    private final String email;

    public UserDTO(long id, String name, String email) {
        this.id = id;
        this.name = name;
        this.email = email;
    }
    public long getId() { return id; }
    public String getName() { return name; }
    public String getEmail() { return email; }
    // 还需要 equals(), hashCode(), toString() ...
}
```

`record` 用一行代码彻底取代上述所有样板:

```java
// Java 16+: 一行搞定, 编译器自动生成构造器, getter, equals, hashCode, toString
public record UserDTO(long id, String name, String email) {}

// 使用方式:
UserDTO user = new UserDTO(1L, "Alice", "alice@example.com");
System.out.println(user.name()); // record 的 getter 不带 get 前缀
System.out.println(user);        // 自动生成: UserDTO[id=1, name=Alice, email=...]
```

`record` 的所有字段隐式为 `private final`, 且没有 setter 方法, 构成了**真正的结构性不可变**.

---

### 5.3 现代 JDK 21 震撼引入: 未命名变量 (Unnamed Variables)

> **版本标注**: 下划线 `_` 作为未命名变量在 **Java 21 引入预览 (Preview)**, 在 **Java 22 正式标准化**.

在实际编码中, 我们经常遭遇一种尴尬处境: 语法上必须声明一个变量, 但在逻辑上我们根本不打算使用它.

**场景一: 异常捕获中不需要异常对象**:

```java
// 旧写法: 必须声明 e, 但从未使用过它, IDE 会报警告
try {
    int value = Integer.parseInt(input);
} catch (NumberFormatException e) {
    return defaultValue;
}

// Java 21+ 新写法: 用 _ 明确表达"我知道有这个变量, 但我故意不用它"
try {
    int value = Integer.parseInt(input);
} catch (NumberFormatException _) {
    return defaultValue;
}
```

**场景二: 循环中只需要执行次数, 不需要循环变量本身**:

```java
// 旧写法: i 从未被使用, 只是为了满足语法
for (int i = 0; i < 3; i++) {
    retryOperation();
}

// Java 21+ 新写法 (与增强 for 配合):
for (var _ : someList) {
    processCount++;
}
```

`_` 的语义价值在于: 它是一种明确的**意图声明** —— "我不是忘了用这个变量, 我是故意不用它". 这消除了团队协作中因未使用变量引发的歧义和 IDE 警告噪音, 让代码意图更加透明.

---

## 6. 大厂生产级代码风格与排版美学

### 6.1 括号与大括号的艺术: Egyptian Brackets 风格

Java 工业界统一采用 **行尾折行风格 (Egyptian Brackets Style)**, 即开大括号 `{` 永远与代码同行, 而不是独占一行:

```java
// 正确: Egyptian Brackets 风格 (Java 工业界标准)
public void processOrder(Order order) {
    if (order.isValid()) {
        // ...
    } else {
        // ...
    }
}

// 错误: Allman 风格 (C#/C++ 常见, 在 Java 中视为不规范)
public void processOrder(Order order)
{
    if (order.isValid())
    {
        // ...
    }
}
```

**严禁省略大括号的 `if` 单行语句**, 这是工业界 Code Review 的另一条高压线:

```java
// 严禁: 省略大括号的单行 if
if (user == null)
    return;

// 正确: 始终使用大括号, 哪怕只有一行
if (user == null) {
    return;
}
```

省略大括号的代码在后续维护时极易引入 bug: 当有人在 `if` 后面新增一行代码时, 往往会误以为新增的行也在 `if` 的作用范围内, 而实际上它不是. 苹果公司 2014 年著名的 SSL/TLS 安全漏洞 "goto fail" 就是由省略大括号引发的.

---

### 6.2 空格与缩进

**缩进标准**: 统一使用 **4 个空格**缩进, **严禁混用 Tab 和空格**. 大多数 Java 项目 (包括 Google Style Guide 和 Oracle 官方规范) 都以 4 空格为标准. 在团队 `.editorconfig` 或 IDE 格式化配置中统一强制.

**符号空格规范**:

```java
// 正确的空格风格:
int total = price + tax;                    // 运算符两侧各一个空格
if (total > 1000) {                         // if 与括号之间一个空格
    processLargeOrder(order, true);         // 方法名与括号之间无空格
    Map<String, Integer> map = new HashMap<>(); // 泛型尖括号内无空格
}

// 错误示范:
int total=price+tax;        // 运算符周围无空格: 阅读困难
if(total>1000){             // 关键字后无空格: 压迫感
    processLargeOrder(order,true); // 逗号后无空格
}
```

**每行最大长度**: 通常不超过 **120 个字符** (部分团队采用 80 字符). 超长行需要在合理位置换行, 换行后续行缩进 8 个空格 (双倍缩进, 以与代码块区分).

---

### 6.3 注释的优雅边界

Java 有三种注释形式, 各司其职:

**`//` 单行注释**: 用于解释复杂的单行逻辑. 注意 `//` 后跟一个空格, 内容首字母大写.

```java
int offset = index - 1; // Arrays are 0-indexed, convert to 1-based display
```

**`/* */` 块注释**: 用于临时注释掉一大段代码 (调试用途), 或对一段多行逻辑做整体说明. 生产代码中尽量少用, 不应长期存在被注释掉的代码.

**`/** */` Javadoc 文档注释**: 用于对 **public 类, 接口, 方法, 字段**进行 API 文档说明. 这是团队间接口契约的正式载体. 必须标注 `@param`, `@return`, `@throws`:

```java
/**
 * 根据用户 ID 查询用户信息.
 *
 * @param userId 用户唯一标识符, 不能为 null 或空字符串
 * @return 对应的 UserDTO, 若用户不存在则返回 Optional.empty()
 * @throws IllegalArgumentException 当 userId 格式不合法时抛出
 */
public Optional<UserDTO> findUserById(String userId) {
    // ...
}
```

**注释的最高境界**: 好的代码本身就是最好的注释. 如果你的命名足够清晰, 结构足够整洁, 绝大多数注释是不必要的. 当你发现自己需要写很多注释来解释一段代码时, 那是代码在向你发出重构信号, 而不是注释越多越好.

---

## 7. 附录: 大厂 Code Review 常见错误反面教材

### 反面教材 1: 浮点数直接计算导致精度丢失

**❌ 错误写法 (提交后立即被 NACK)**:

```java
// 订单价格计算 - 浮点数陷阱
double itemPrice = 0.10;
double discount = 0.03;
double finalPrice = itemPrice - discount;
System.out.println(finalPrice);
// 期望输出: 0.07
// 实际输出: 0.06999999999999999
// 恭喜你, 你的财务系统出现了系统性精度误差
```

**✅ 优雅重构 (使用 BigDecimal 字符串构造器)**:

```java
// 订单价格计算 - 工业级精确写法
BigDecimal itemPrice = new BigDecimal("0.10");
BigDecimal discount  = new BigDecimal("0.03");
BigDecimal finalPrice = itemPrice.subtract(discount);
System.out.println(finalPrice);
// 精确输出: 0.07
// 注意: BigDecimal 运算必须使用方法调用, 不能使用 +, -, *, / 运算符
```

---

### 反面教材 2: 一个文件包含多个 public 类且命名混乱

**❌ 错误写法 (直接编译报错)**:

```java
// 文件名: UserManager.java
public class UserService {     // 编译错误! 文件名与 public 类名不一致
    // ...
}

public class OrderService {    // 编译错误! 一个文件不能有两个 public 类
    // ...
}

class HelperUtils {            // 虽然可以编译, 但这是反模式
    // ...
}
```

**✅ 优雅重构 (严格遵循一文件一 public 类原则)**:

```java
// 文件名: UserService.java
public class UserService {
    // 用户相关业务逻辑
}

// 文件名: OrderService.java
public class OrderService {
    // 订单相关业务逻辑
}

// 文件名: StringUtils.java (工具类单独成文件)
public class StringUtils {
    // 通用字符串工具方法
}
```

---

### 反面教材 3: 包装类型使用 == 进行数值比较引发的越界惨案

**❌ 错误写法 (IntegerCache 缓存边界的定时炸弹)**:

```java
// 测试环境用小数值测试, 全部通过, 信心满满上线
Integer userLevel = getUserLevel(userId);   // 返回值通常在 1~5 之间
Integer threshold = 3;

if (userLevel == threshold) {               // 对吗? 在小数值时"碰巧"正确
    grantPremiumAccess(userId);             // 但当 level > 127 时将永远为 false!
}

// 在单元测试中:
Integer a = 100; Integer b = 100;
assert a == b;  // 通过 (IntegerCache 命中, 127 以内缓存)

Integer c = 200; Integer d = 200;
assert c == d;  // 失败! 缓存未命中, 两个不同的堆对象, 地址不同
```

**✅ 优雅重构 (包装类比较永远使用 equals())**:

```java
Integer userLevel = getUserLevel(userId);
Integer threshold = 3;

// 方式一: 使用 equals() 比较 (首选)
if (threshold.equals(userLevel)) {
    grantPremiumAccess(userId);
}

// 方式二: 先拆箱为基本类型再比较 (在无 NPE 风险时可用)
if (userLevel != null && userLevel.intValue() == 3) {
    grantPremiumAccess(userId);
}

// 方式三: 使用 Objects.equals() 防 null 比较
if (Objects.equals(userLevel, threshold)) {
    grantPremiumAccess(userId);
}
```

---

## 结语

从今天起, 请将本指南中的每一条规范内化为本能反应. 代码风格不是"可选的美化", 而是**工程师职业素养的直接体现**. 一位真正的工业级 Java 工程师, 从来不靠别人提醒才能写出规范的代码 —— 规范早已成为他下意识的编码肌肉记忆.

愿你的每一次提交都能通过 Code Review, 愿你的代码库永远没有魔法值.
