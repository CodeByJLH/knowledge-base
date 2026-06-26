# Java 计算, 条件判断, 数组与循环控制全景实战指南

> **适用版本**: JDK 21 LTS | **定位**: 自学者 & 初中级开发者硬核补基手册
>
> 写在前面: 本指南不是 API 文档的复读机. 读完这篇, 你应该能在白板前手写出让面试官满意的代码, 也能在 Code Review 时让旁边的人闭嘴.

---

## 1. 硬核拆解: Java 运算符与算术计算陷阱

### 1.1 基础算术运算符的隐藏危机

五个基础运算符 `+`, `-`, `*`, `/`, `%` 看似人畜无害, 实则暗藏两颗地雷.

**地雷一: 整数除法截断 (Integer Division Truncation)**

Java 中两个整数相除, 结果永远向零取整, 小数部分直接被截断丢弃.

```java
int result = 1 / 2;   // 结果是 0, 不是 0.5
int result2 = 7 / 2;  // 结果是 3, 不是 3.5
```

这是无数新人 Bug 的温床. 修复方法: 确保至少一个操作数是浮点类型.

```java
double result = 1.0 / 2;   // 0.5
double result2 = (double) 1 / 2; // 0.5
```

**地雷二: 整数溢出灾难 (Integer Overflow)**

`int` 的上限是 `2^31 - 1 = 2,147,483,647`. 超过这个值, JVM 不会抛出异常 --- 它会安静地溢出, 变成一个负数. 这个 Bug 足以让你的航天飞机坠毁 (不是比喻, 历史上真有类似案例).

```java
int max = Integer.MAX_VALUE;
System.out.println(max + 1); // 输出: -2147483648, 悄无声息的灾难
```

**大厂避坑红线**: **Java 8 正式标准化** 的 `Math` 精确计算方法族是你的安全网. 它们在溢出时会直接抛出 `ArithmeticException`, 让程序快速失败, 而不是带着错误数据继续跑.

```java
// Math.addExact() / Math.subtractExact() / Math.multiplyExact()
// 全部在 Java 8 正式标准化
try {
    int safe = Math.addExact(Integer.MAX_VALUE, 1); // 抛出 ArithmeticException
} catch (ArithmeticException e) {
    System.out.println("溢出被捕获, 系统安全.");
}

long bigProduct = Math.multiplyExact(100000L, 100000L); // 10000000000L, 正常
```

生产环境中涉及金融计算, 大数据统计, 一律上 `Math.xxxExact()` 或 `BigInteger`/`BigDecimal`, 这是底线.

---

### 1.2 自增自减的底层红线 (`++`, `--`)

**前缀 `++i` (先加后用)** vs **后缀 `i++` (先用后加)**

本质区别在于 JVM **操作数栈 (Operand Stack)** 的压栈时机:

- `++i`: 先将变量 `i` 的值加 1, 再将新值压入操作数栈参与后续运算.
- `i++`: 先将变量 `i` 的原始值压入操作数栈保留, 再将 `i` 自增 1.

```java
int i = 5;
int a = ++i; // i 先变成 6, a = 6
int b = i++; // b = 6 (i 当前值), i 随后变成 7
System.out.println(i); // 7
System.out.println(a); // 6
System.out.println(b); // 6
```

**极端恶心写法预警**: 如果你在企业代码库里看到下面这行, 请立刻、马上、义正言辞地提 PR 修掉它:

```java
int count = 0;
count = count++; // count 最终是 0 !!! 自增完全无效
```

执行过程: `count++` 将原始值 `0` 压栈并完成自增 (此时 `count` 内存中是 `1`), 然后赋值操作将栈中保存的原始值 `0` 写回 `count`, 自增结果被彻底覆盖. 这行代码等于什么都没做, 还留下了一个潜伏 Bug.

正确写法只有一种: `count++;` 或 `++count;`, 单独成行, 简洁清晰.

---

### 1.3 短路逻辑运算符的妙用

| 运算符 | 类型 | 行为 |
|--------|------|------|
| `&` | 非短路逻辑与 | **两侧都执行**, 无论左侧结果如何 |
| `\|` | 非短路逻辑或 | **两侧都执行**, 无论左侧结果如何 |
| `&&` | 短路逻辑与 | 左侧为 `false` 时**立即停止**, 右侧不执行 |
| `\|\|` | 短路逻辑或 | 左侧为 `true` 时**立即停止**, 右侧不执行 |

**底层差异**: `&` 和 `|` 是位运算符兼任逻辑运算符, 没有短路机制, 两侧表达式必然全部求值. `&&` 和 `||` 是纯逻辑运算符, 具备短路优化.

**大厂防御性编程铁律**: 在涉及对象属性访问的条件判断中, **必须**使用短路运算符, 否则 `NullPointerException` 随时准备上门.

```java
// 危险写法: user 为 null 时, user.isActive() 直接 NPE 崩溃
if (user != null & user.isActive()) { ... }

// 正确写法: user 为 null 时, && 短路, 右侧不执行, 安全
if (user != null && user.isActive()) { ... }

// 同理, 链式判断
if (config != null && config.getDatabase() != null && config.getDatabase().isConnected()) {
    // 层层短路保护
}
```

这不是风格偏好, 是生产代码的硬性要求.

---

### 1.4 二进制核武器: 位运算符与异或的封神应用

**位运算符速览**:

| 运算符 | 名称 | 示例 (`a=0b1010`, `b=0b1100`) |
|--------|------|------|
| `&` | 按位与 | `a & b = 0b1000` (8) |
| `|` | 按位或 | `a | b = 0b1110` (14) |
| `~` | 按位取反 | `~a = ...0b0101` (有符号补码) |
| `<<` | 左移 | `a << 1 = 0b10100` (20, 等价于 `*2`) |
| `>>` | 有符号右移 | `a >> 1 = 0b0101` (5, 高位补符号位) |
| `>>>` | 无符号右移 | 高位补 `0`, 常用于哈希计算 |

**异或 (`^`) 的深度解剖**

二进制规则: **相同位为 0, 不同位为 1**, 也可理解为无进位二进制加法.

```
  0b1010  (10)
^ 0b1100  (12)
---------
  0b0110  (6)
```

异或拥有三大数学神级特性, 是算法降维打击的核心武器:

1. **`x ^ 0 = x`**: 与 0 异或, 值不变. 0 是异或的单位元.
2. **`x ^ x = 0`**: 自身与自身异或, 结果为 0. 相同元素相消.
3. **结合律与交换律**: `a ^ b ^ a = b`. 顺序无关, 可自由组合.

**工业界算法实战: 只出现一次的数字**

> 题目: 一个整数数组中, 除了一个数字出现一次外, 其余数字均出现两次. 用 $O(1)$ 空间复杂度找出那个只出现一次的数字.

暴力解法需要 HashMap, 空间复杂度 $O(N)$. 而异或只需一个变量:

```java
public int singleNumber(int[] nums) {
    int result = 0;
    for (int num : nums) {
        result ^= num; // 出现两次的数字互相异或为 0 并消除, 只剩唯一的那个
    }
    return result;
}
// 示例: nums = [4, 1, 2, 1, 2]
// 0 ^ 4 ^ 1 ^ 2 ^ 1 ^ 2
// = 4 ^ (1^1) ^ (2^2)
// = 4 ^ 0 ^ 0 = 4
```

空间复杂度 $O(1)$, 时间复杂度 $O(N)$. 这就是位运算的降维打击. 面试官问到这道题还在写 HashMap 的, 自觉降一档.

---

## 2. 条件判断与现代 Switch 的降维打击

### 2.1 if-else 优化与卫语句 (Guard Clauses)

**箭形代码 (Arrow Code)** 是可读性的杀手. 多层嵌套的 `if-else` 让代码向右无限漂移:

```java
// 反例: 箭形代码, 阅读时需要持续追踪括号层级
public String processOrder(Order order) {
    if (order != null) {
        if (order.isValid()) {
            if (order.hasStock()) {
                if (order.getUser().isVip()) {
                    return "VIP 订单处理成功";
                } else {
                    return "普通订单处理成功";
                }
            } else {
                return "库存不足";
            }
        } else {
            return "订单无效";
        }
    } else {
        return "订单为空";
    }
}
```

**卫语句 (Guard Clauses)** 的核心思想: 将所有边界条件和异常路径提前用 `return` 踢出去, 让主干逻辑保持线性, 一路到底.

```java
// 正例: 卫语句风格, 主逻辑无嵌套
public String processOrder(Order order) {
    if (order == null)          return "订单为空";
    if (!order.isValid())       return "订单无效";
    if (!order.hasStock())      return "库存不足";

    // 主干逻辑, 清晰线性
    return order.getUser().isVip() ? "VIP 订单处理成功" : "普通订单处理成功";
}
```

大厂 Code Review 标准: 超过两层嵌套的 `if-else`, 审查者有权要求重构.

---

### 2.2 Switch 的现代化大进化

#### 传统 Switch 的三宗罪

```java
// 传统写法: 容易遗漏 break 导致 Fall-Through 穿透 Bug, 无法作为表达式赋值
int day = 3;
String name;
switch (day) {
    case 1: name = "Monday"; break;
    case 2: name = "Tuesday"; break;
    case 3: name = "Wednesday"; break;
    default: name = "Unknown"; break;
}
```

#### Switch 表达式 (Switch Expressions)

> **版本标注**: **Java 12 预览 (Preview)**, **Java 13 二次预览**, **Java 14 正式标准化 (Standardized)**

引入 `->` 箭头语法, 彻底消灭 `break` 和 Fall-Through 穿透. `switch` 本身成为一个有返回值的**表达式**.

```java
// 箭头语法: 每个分支自动隔离, 无需 break
int day = 3;
String name = switch (day) {
    case 1 -> "Monday";
    case 2 -> "Tuesday";
    case 3 -> "Wednesday";
    default -> "Unknown";
};

// yield 关键字: 当分支需要多行逻辑时, 用 yield 显式返回值
String result = switch (day) {
    case 1, 2, 3, 4, 5 -> "Weekday";
    case 6, 7 -> {
        System.out.println("Weekend detected.");
        yield "Weekend"; // 多行块中用 yield 代替 return
    }
    default -> "Invalid";
};
```

#### Switch 模式匹配 (Pattern Matching for switch)

> **版本标注**: **Java 17 预览 (Preview)**, 经历多轮迭代改进, **Java 21 正式标准化 (Standardized)**

这是 Java 类型系统的一次质的飞跃. 直接在 `switch` 中进行类型判断并自动完成类型转换, 配合 `sealed` 类可实现穷举检查.

```java
// 传统写法需要 instanceof + 强制转换, 冗余且易错
// 现代写法: Java 21 正式标准化的模式匹配
sealed interface Shape permits Circle, Rectangle, Triangle {}
record Circle(double radius) implements Shape {}
record Rectangle(double width, double height) implements Shape {}
record Triangle(double base, double height) implements Shape {}

public double area(Shape shape) {
    return switch (shape) {
        case Circle c    -> Math.PI * c.radius() * c.radius();
        case Rectangle r -> r.width() * r.height();
        case Triangle t  -> 0.5 * t.base() * t.height();
        // 编译器知道 Shape 是 sealed 的, 分支已穷举, 无需 default
    };
}
```

类型判断, 自动绑定变量, 穷举检查三合一. 这就是降维打击.

---

## 3. 线性容器的基石: Java 数组与多维套娃的内存图卷

### 3.1 一维数组的双轨初始化机制

**静态初始化**: 声明时直接赋值, 编译器自动推断长度.

```java
int[] arr1 = {1, 2, 3, 4, 5};              // 简洁写法
int[] arr2 = new int[]{1, 2, 3, 4, 5};     // 显式写法, 两者等价
String[] names = {"Alice", "Bob", "Charlie"};
```

**动态初始化**: 只指定长度, JVM 自动填充默认值.

```java
int[] scores = new int[5];       // [0, 0, 0, 0, 0]
boolean[] flags = new boolean[3]; // [false, false, false]
String[] tags = new String[4];   // [null, null, null, null]
double[] prices = new double[3]; // [0.0, 0.0, 0.0]
```

**JVM 默认初始值规则**:

| 数据类型 | 默认值 |
|----------|--------|
| `byte`, `short`, `int`, `long` | `0` |
| `float`, `double` | `0.0` |
| `char` | `'\u0000'` (空字符) |
| `boolean` | `false` |
| 引用类型 (对象, 数组, String) | `null` |

这个规则由 JVM 规范强制保证, 不受操作系统或硬件影响.

---

### 3.2 二维数组的深度解剖

**静态初始化**:

```java
int[][] matrix = {
    {1, 2, 3},
    {4, 5, 6},
    {7, 8, 9}
};
```

**标准动态初始化** (规则矩阵):

```java
int[][] matrix = new int[3][4]; // 3 行 4 列, 每个元素初始化为 0
```

**【高频面试重点】不规则二维数组 (Jagged Array)**

Java 的二维数组本质是**"数组的数组" (Array of Arrays)**. 高维数组的每个元素都是一个独立的低维数组对象, 它们可以拥有不同的长度.

```java
int[][] irregular = new int[3][];  // 只分配高维, 3 个槽位, 内容均为 null

irregular[0] = new int[2];   // 第 0 行: 2 个元素
irregular[1] = new int[5];   // 第 1 行: 5 个元素
irregular[2] = new int[3];   // 第 2 行: 3 个元素

// 这是合法的, 因为每行本质上是独立的堆对象
```

这种结构在表示三角矩阵, 邻接表等数据结构时能节省大量内存. 面试时能主动提出这个知识点, 是加分项.

---

### 3.3 透视多维数组的堆栈内存套娃

**一维数组的内存模型**:

栈 (Stack) 中存放局部变量 `arr`, 它是一个引用 (指针), 指向堆 (Heap) 中一块连续的内存区域, 该区域存储实际的元素数据.

**二维数组的内存模型** (以 `int[][] matrix = new int[3][4]` 为例):

```
栈 (Stack)                 堆 (Heap)
-----------               ------------------------------------------
| matrix  | ------>       | 高维索引数组 (长度为 3 的引用数组)         |
| (引用)  |               | [ref0] [ref1] [ref2]                    |
-----------                    |       |       |
                               v       v       v
                          [0,0,0,0] [0,0,0,0] [0,0,0,0]
                          (低维数据数组, 每个 4 个 int)
```

**生动比喻** - 把内存模型想象成一家连锁酒店:

- **栈里的 `matrix` 变量**: 集团总部给你的那把**大门主钥匙**, 凭它才能进入系统.
- **堆里的高维索引数组**: 前台的**各家分店地址名录** (一张列有 3 家分店地址的清单, 每个地址是一个指针).
- **堆里的低维数据数组**: 每家分店里**真正可以入住的房间** (实际存储 `int` 数据的内存块).

你去 `matrix[1][2]` 取数, 本质上是: 拿主钥匙 -> 查名录的第 1 条地址 -> 走进那家分店 -> 找第 2 个房间. 两次内存寻址.

---

### 3.4 【终极硬核冷知识】Java 理论上支持几维数组?

答案来自 **JVM 官方规范 (The Java Virtual Machine Specification)**: **Java 理论上最多支持 255 维数组**.

**底层原因**:

JVM 字节码中有一条专门的创建多维数组指令 `multianewarray`. 该指令使用 **1 个字节 (1 byte / 8 bits) 的无符号整数**来编码数组的维度数. 1 字节无符号数的最大值为 $2^8 - 1 = 255$, 因此维度上限硬性锁死在 255.

```java
// 以下代码语法上合法, 实际运行会让你的同事怀疑人生
int[][][][][][][] crazyArray = new int[2][2][2][2][2][2][2];
```

**实际警告**: 超过 **3 维**的数组在工程上几乎没有正当理由存在. 如果你在生产代码里写出 4 维及以上的数组, 那说明你的数据结构设计出了根本性的问题, 是时候用 `List<Map<K, V>>`, 自定义对象或数据库来承载这份复杂度了.

---

## 4. 循环控制的艺术与现代迭代器

### 4.1 四大循环结构的战场分工

**标准 `for` 循环** --- 已知确定次数时的首选, 对循环变量有精细控制需求.

```java
for (int i = 0; i < arr.length; i++) {
    // 可以反向遍历, 步长 +2, 或同时维护两个指针
    System.out.println(arr[i]);
}
```

**`while` 循环** --- 循环次数不确定, 以条件满足为驱动. 适合读取流, 轮询, 搜索等场景.

```java
Scanner scanner = new Scanner(System.in);
while (scanner.hasNextLine()) {
    String line = scanner.nextLine();
    // 处理每一行, 直到输入结束
}
```

**`do-while` 循环** --- 保证**至少执行一次**循环体. 适合菜单交互, 输入验证等场景.

```java
int choice;
do {
    System.out.println("请输入 1-3 的选项:");
    choice = scanner.nextInt();
} while (choice < 1 || choice > 3); // 输入不合法就一直问
```

**死循环防范**: `while(true)` 配合 `break` 是合法的 Server 主循环模式, 但必须有明确的退出条件. 循环内忘写推进循环变量的语句 (如 `i++`) 是新人最常见的死循环来源.

---

### 4.2 增强型 for 循环 (foreach) 与现代 Stream 遍历

**foreach** 是遍历数组和 `Iterable` 集合的语法糖, 屏蔽了下标细节, 减少越界风险.

```java
int[] scores = {85, 92, 78, 96, 88};

// foreach: 适合只读遍历, 不需要下标时优先使用
for (int score : scores) {
    System.out.println(score);
}

// 注意: foreach 不能修改数组本身的元素引用 (基本类型), 以下写法无效
for (int score : scores) {
    score = 0; // 这只改了局部变量 score, 数组不受影响
}
```

**Stream API `.forEach()`** --- **Java 8 正式标准化 (Standardized)** 引入, 函数式风格遍历, 可无缝衔接 `filter()`, `map()`, `collect()` 等管道操作.

```java
int[] scores = {85, 92, 78, 96, 88};

// 简单遍历
Arrays.stream(scores).forEach(System.out::println);

// 管道: 筛选 90 分以上并打印
Arrays.stream(scores)
      .filter(s -> s >= 90)
      .forEach(s -> System.out.println("优秀: " + s));

// List 遍历
List<String> names = List.of("Alice", "Bob", "Charlie");
names.forEach(name -> System.out.println("Hello, " + name));
```

**适用场景对比**: 需要下标或修改元素, 用 `for`; 只读线性遍历, 用 `foreach`; 涉及过滤, 转换, 聚合等数据处理管道, 用 `Stream`.

---

### 4.3 循环中断的精细控制

**`break`**: 立即终止当前所在循环, 跳出循环体.
**`continue`**: 跳过当前迭代的剩余语句, 直接进入下一次循环判断.

```java
// break: 找到第一个负数就停止
for (int num : data) {
    if (num < 0) break;
    process(num);
}

// continue: 跳过所有偶数
for (int i = 0; i < 10; i++) {
    if (i % 2 == 0) continue;
    System.out.println(i); // 只打印奇数
}
```

**带标签的 `break`/`continue`**: 跳出多重嵌套循环的利器. 标签本质是给外层循环起一个名字.

```java
// 在二维矩阵中搜索目标值, 找到后直接退出所有循环
outerLoop:  // 标签, 贴在外层 for 上
for (int i = 0; i < matrix.length; i++) {
    for (int j = 0; j < matrix[i].length; j++) {
        if (matrix[i][j] == target) {
            System.out.println("Found at: [" + i + "][" + j + "]");
            break outerLoop; // 直接跳出外层循环, 而非仅仅内层
        }
    }
}
```

不加标签的 `break` 只能跳出最近一层循环, 这是新人踩坑最多的地方. 带标签的 `break` 优雅解决深层嵌套的提前退出问题, 比设置多个布尔 Flag 变量干净得多.

---

## 5. 附录: 经典控制流与数组实战重构反面教材

### 反面教材 1: 变量交换与临时变量的冗余

**错误写法**: 引入第三个临时变量 `temp`, 代码意图不直观, 消耗额外内存.

```java
int a = 10, b = 20;
int temp = a;
a = b;
b = temp;
// 3 行代码, 1 个额外变量, 才完成最简单的交换
```

**优雅重构**: 利用异或三步走, 零额外空间, 一行逻辑一个动作.

```java
int a = 10, b = 20;
a ^= b;  // a 现在存储 a 和 b 的"差异信息"
b ^= a;  // b 异或差异信息, 恢复出原始的 a 值, 赋给 b
a ^= b;  // a 再异或新 b (即原始 a), 恢复出原始 b 值, 赋给 a
```

推导验证: 设 `a=x, b=y`. 执行后: `a = x^y^y = x^0 = x` ... 等等, 让我们重新推导:
步骤一: `a = x^y`
步骤二: `b = y^(x^y) = x`
步骤三: `a = (x^y)^x = y`
最终 `a=y, b=x`, 交换完毕. $O(1)$ 空间, 无任何额外变量.

**注意**: 此方法仅适用于**整数类型**且 `a` 和 `b` **不指向同一变量**的场景. 面试场合展示此写法是加分项; 生产代码中可读性优先, 临时变量写法反而更清晰.

---

### 反面教材 2: 不了解 JVM 默认值导致的冗余赋值

**错误写法**: 动态初始化数组后, 对全部元素手动赋 `0`, 完全不知道 JVM 已经做过了.

```java
int[] counters = new int[100];
for (int i = 0; i < counters.length; i++) {
    counters[i] = 0;  // 完全多余! JVM 已经把每个元素初始化为 0 了
}

boolean[] visited = new boolean[50];
for (int i = 0; i < visited.length; i++) {
    visited[i] = false;  // 同样多余, JVM 保证 boolean 默认为 false
}

String[] labels = new String[10];
for (int i = 0; i < labels.length; i++) {
    labels[i] = null;  // 引用类型默认就是 null, 此循环是在做无用功
}
```

**优雅重构**: 直接使用 JVM 动态初始化的原生默认值, 一行到位.

```java
int[] counters = new int[100];      // 所有元素已是 0, 可直接使用
boolean[] visited = new boolean[50]; // 所有元素已是 false, 可直接使用
String[] labels = new String[10];   // 所有元素已是 null, 可直接使用
```

这份知识是 JVM 规范的强制保证. 如果你写了这种冗余初始化循环, Code Review 时会收到"你知道 JVM 已经帮你做了吗?"的灵魂拷问.

---

### 反面教材 3: 大量 if-else 进行类型判断与强转

**错误写法**: 用传统 `instanceof` + 强制类型转换, 代码冗长且每加一种类型就要改一处逻辑.

```java
public double computeArea(Object shape) {
    if (shape instanceof Circle) {
        Circle c = (Circle) shape;  // 判断了一次, 又强转一次, 重复劳动
        return Math.PI * c.radius() * c.radius();
    } else if (shape instanceof Rectangle) {
        Rectangle r = (Rectangle) shape;
        return r.width() * r.height();
    } else if (shape instanceof Triangle) {
        Triangle t = (Triangle) shape;
        return 0.5 * t.base() * t.height();
    } else {
        throw new IllegalArgumentException("Unknown shape: " + shape);
    }
}
```

**优雅重构**: 使用 **Java 21 正式标准化** 的 Switch 模式匹配, 类型判断与绑定一步到位.

```java
public double computeArea(Shape shape) {
    return switch (shape) {
        case Circle c    -> Math.PI * c.radius() * c.radius();
        case Rectangle r -> r.width() * r.height();
        case Triangle t  -> 0.5 * t.base() * t.height();
        // sealed 接口确保编译器穷举检查, 无需 default
    };
}
```

代码量减少 60%, 可读性提升 300%, 且当新增 `Shape` 子类时编译器会强制提醒你补全分支. 这就是现代 Java 的正确打开方式.

---

> **写在最后**: Java 的控制流语法从 1.0 时代就已存在, 但它在 **Java 14** 和 **Java 21** 迎来了真正的现代化蜕变. 掌握旧语法是基本功, 善用新特性才是生产力. 希望读完这篇指南, 你不仅能写对代码, 还能在 Code Review 时让人挑不出毛病 --- 这才是硬核的终极标准.
