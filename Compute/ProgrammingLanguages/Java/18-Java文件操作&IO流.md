# Java 永恒存储: I/O 装饰器流体系、对象序列化与现代 Files 全景通关指南

> **适用规范**: JDK 21 LTS | **目标读者**: 零基础初学者 | **核心主线**: 装饰器模式驱动的 I/O 流体系

---

## 1. 物理坐标与四大始祖: 彻底分清 I/O 方向与两大阵营

### 1.1 以 JVM 内存为中心的物理参照铁律

在你正式踏入 Java I/O 的世界之前, 必须先在脑子里刻下一条**黄金铁律**, 否则你永远搞不清楚那些眼花缭乱的类名到底在干什么:

> **全天下所有的 I/O 流, 其方向的参照物只有一个 —— JVM 内存.**

这不是抽象概念, 而是有物理意义的. 你的 Java 程序活在 JVM（Java 虚拟机）这个沙盒里, 沙盒内部就是"内存空间". 外部世界包括硬盘文件、网络套接字、键盘输入等等.

```
外部世界（硬盘/网络/键盘）
         |
         |  ←←←  Input（输入）: 数据从外部流进内存
         |
    [ JVM 内存 ]
         |
         |  →→→  Output（输出）: 数据从内存流出到外部
         |
外部世界（硬盘/网络/屏幕）
```

**Input（输入）**: 数据从外部流向 JVM 内存. 比如你读取一个文本文件的内容到程序里, 就是"输入".

**Output（输出）**: 数据从 JVM 内存流向外部. 比如你把程序计算出来的结果写入到一个文件里, 就是"输出".

记住这个方向铁律, 你就永远不会再搞混 InputStream 和 OutputStream 到底谁负责读、谁负责写了.

---

### 1.2 统治 I/O 世界的四大顶层始祖

Java I/O 类库庞大到令初学者窒息, 但无论再多的子类, 都只有四个老祖宗. 认清这四位, 你就认清了整个 I/O 世界的版图划分.

这四大始祖按照**两个维度**来划分:

- **维度一: 数据单位** —— 操作的最小单元是字节还是字符?
- **维度二: 数据方向** —— 是流入内存（输入）还是流出内存（输出）?

两两组合, 正好四个:

| | 输入（流入 JVM 内存）| 输出（流出 JVM 内存）|
|:---:|:---:|:---:|
| **字节流（8 位二进制）** | `InputStream` | `OutputStream` |
| **字符流（文本字符）** | `Reader` | `Writer` |

**`InputStream`（字节输入流）**

宇宙万物最底层的物理苦力. 以一个**字节（byte, 即 8 位二进制）**为最小搬运单位, 负责把硬盘上任意类型的文件——图片、视频、PDF、可执行程序——的原始二进制字节一个一个地读进 JVM 内存. 它不理解文字编码, 不理解任何格式, 只认 0 和 1.

**`OutputStream`（字节输出流）**

与 `InputStream` 相反方向的物理苦力. 负责把 JVM 内存里的原始字节, 一个一个地搬运到外部世界（硬盘文件、网络连接等）.

**`Reader`（字符输入流）**

专为人类语言文字而生. 以一个**字符（char）**为最小处理单位, 天生内置了字符编码解码能力（如 UTF-8、GBK）. 本质上, 它的底层最终还是在读字节, 但它会帮你自动按照指定的编码表把那些字节翻译成你能看懂的汉字、英文字母等字符.

**`Writer`（字符输出流）**

`Reader` 的反向搭档. 负责把内存里的字符（包括汉字等）按照指定编码自动翻译成字节, 然后写出到外部. 你只需要管"写什么字", 编码细节它全包了.

> **一句话选型口诀**: 处理图片、视频、压缩包等**二进制文件**, 用字节流; 处理 `.txt`、`.csv`、`.json` 等**纯文本文件**, 用字符流.

---

## 2. 教科书级的设计艺术: 讲透 Java I/O 的装饰器模式（Decorator Pattern）

### 2.1 为什么 Java 不为每种功能组合都写一个独立的类

假设我们要处理一个文件, 需要同时具备以下四种能力:

1. 连接到具体的文件
2. 缓冲加速（批量读取, 减少磁盘访问次数）
3. 解密数据
4. 统计读取的行数

如果用**继承（Inheritance）**的思路来设计, 我们需要写:

- `FileInputStream`（仅连接文件）
- `BufferedFileInputStream`（连接文件 + 缓冲）
- `DecryptedBufferedFileInputStream`（连接文件 + 缓冲 + 解密）
- `CountingDecryptedBufferedFileInputStream`（连接文件 + 缓冲 + 解密 + 计数）
- ……

这就是教科书级的**类爆炸（Class Explosion）**! 仅仅 4 种功能的全排列组合就能产生 2⁴ = 16 个类, 假如有 10 种功能特性, 那就需要 1024 个类, 整个类库会直接炸裂.

Java I/O 的设计者们早在 JDK 1.0 时代就意识到了这个问题, 并从设计模式的智慧库里拿出了一个绝佳的解法 ——**装饰器模式（Decorator Pattern）**.

核心思想只有一句话:

> **不通过继承来叠加功能, 而是通过"在运行时动态包裹"来叠加功能.**

---

### 2.2 俄罗斯套娃与手抓饼的物理隐喻

用最接地气的例子来理解装饰器模式的两类角色.

**角色一: 节点流（Node Stream）—— 手抓饼的肉身**

`FileInputStream`、`FileOutputStream`、`FileReader`、`FileWriter` 这类流叫做**节点流**. 它们是真正和硬盘"直接握手"的底层工人. 节点流在被 `new` 出来的那一刻, 就会和操作系统打交道, 在硬盘上找到对应的文件, 建立起一条真实的数据通道.

类比一下: 节点流就是手抓饼里的那张**圆形饼皮**, 是整个东西存在的物质基础, 没有它什么都谈不上.

**角色二: 包装流 / 处理流（Wrapper Stream）—— 叠加的配料**

`BufferedInputStream`、`BufferedOutputStream`、`InputStreamReader` 这类流叫做**包装流**. 它们本身**不能独立存在**, 不能直接连接到硬盘文件. 它们只做一件事: **接收另一个流对象, 然后在它外面包裹一层新能力**.

看看 `BufferedInputStream` 的构造方法签名:

```java
// 包装流的构造方法, 必须传入另一个 InputStream 对象
public BufferedInputStream(InputStream in)
```

注意! 它的参数类型是 `InputStream`, 这意味着你可以往里面传任何 `InputStream` 的子类对象, 包括另一个包装流! 这就是套娃得以无限叠加的关键.

类比一下: `BufferedInputStream` 就是手抓饼上加的**煎蛋**, `DataInputStream` 就是**培根**. 你可以在饼皮上一层层叠加配料, 最终做出你想要的那个手抓饼, 而不需要提前做 16 种不同馅料的饼.

---

### 2.3 动态组合的代码美学

光说不练是耍流氓. 来看一段让初学者望而生畏的典型 Java I/O 创建代码:

```java
// 这行代码到底在干什么? 为什么要套这么多层?
BufferedReader reader = new BufferedReader(new InputStreamReader(new FileInputStream("data.txt"), StandardCharsets.UTF_8));
```

现在用装饰器模式的眼光从**里到外**逐层解读:

**第一层（最里面）: `new FileInputStream("data.txt")`**

这是**节点流**, 也就是手抓饼的饼皮. 它向操作系统申请打开 `data.txt` 文件, 建立底层字节通道. 它只能一次给你一个原始字节, 速度慢、不懂编码.

**第二层（中间）: `new InputStreamReader(..., StandardCharsets.UTF_8)`**

这是第一个**包装流**, 负责**字节流 → 字符流**的翻译工作. 它拿到 `FileInputStream` 吐出来的原始字节, 按照 `UTF_8` 编码表把若干个字节翻译成一个可读的字符. 现在我们有了一个 `Reader`, 可以以字符为单位读取数据了.

**第三层（最外面）: `new BufferedReader(...)`**

这是第二个**包装流**, 负责**缓冲加速**. 它在内存里开辟一个 8KB 的大水池, 一次性从 `InputStreamReader` 里读入大量字符存入水池, 后续读取操作直接从内存水池中取用, 速度飞升. 同时它还提供了 `readLine()` 这个极好用的方法, 可以一次读一整行文本.

**整个调用链路**:

```
硬盘文件（data.txt）
      ↓ [字节]
FileInputStream（节点流：建立与硬盘的物理连接）
      ↓ [字节]
InputStreamReader（包装流：字节 → 字符, 处理 UTF-8 编码）
      ↓ [字符]
BufferedReader（包装流：内存缓冲池, 提供 readLine()）
      ↓ [缓冲后的字符/行]
你的 Java 程序代码
```

这就是装饰器模式的优雅之处: 每一层只专注做好自己的一件事, 通过嵌套组合产生复合能力, **没有任何一个类需要同时承担多个职责**.

---

## 3. 效率的物理飞跃: `Buffered` 包装流的超级蓄水池机制

### 3.1 原始水管的致命性能瓶颈

想象这样一个场景: 你要把一个 5MB 的文件从硬盘读取到内存里进行处理.

如果你直接使用没有缓冲的 `FileInputStream` 调用 `read()` 方法, 每一次 `read()` 调用都会发生以下物理过程:

1. Java 程序发起系统调用（`System Call`）, 切换到内核态
2. 操作系统通知硬盘控制器: "我要读取某个位置的数据"
3. 机械硬盘磁头物理移动到对应磁道（寻道时间）
4. 等待盘片旋转到对应扇区（旋转等待时间）
5. 读取**1 个字节**的数据
6. 返回给 Java 程序

一个 5MB 的文件有 `5 × 1024 × 1024 = 5,242,880` 个字节. 不加缓冲的情况下, 就要重复以上过程超过 **500 万次**! 即便是固态硬盘, 如此高频的系统调用开销也会让性能惨不忍睹.

---

### 3.2 `BufferedInputStream` 与 `BufferedReader` 的内存大水池

**`BufferedInputStream`** 和 **`BufferedReader`** 解决性能问题的原理非常直观:

> **用"一次性批量读入"替换"每次只读一个"**.

它们在 JVM 堆内存里开辟了一个默认大小为 **8192 字节（8KB）**的字节数组作为缓冲区（水池）.

工作流程如下:

```
第一次调用 read():
  程序   → 向硬盘一次性请求读入 8192 个字节 → 全部装入内存水池
  程序   ← 从内存水池取出第 1 个字节返回

第二次调用 read():
  程序   ← 直接从内存水池取出第 2 个字节（不再访问硬盘！）

...

第 8192 次调用 read():
  程序   ← 直接从内存水池取出第 8192 个字节（水池清空）

第 8193 次调用 read():
  程序   → 向硬盘再次请求读入下一批 8192 个字节 → 重新装满水池
  ...
```

**结论**: 缓冲流把原本高达 500 万次的硬盘访问, 压缩为仅仅 `5,242,880 / 8192 ≈ 640` 次. 性能提升幅度达到**数千倍乃至上万倍**, 这不是夸张, 是铁板钉钉的物理数学.

`BufferedReader` 还额外提供了一个杀手级方法:

```java
// 一次读取一整行文本, 遇到换行符停止, 文件末尾返回 null
String line = bufferedReader.readLine();
```

这个方法让逐行处理文本文件变得极其优雅, 而背后的效率依然由缓冲池保障.

---

## 4. 对象的跨时空传送: 对象序列化与 `Serializable` 强标签

### 4.1 什么是对象的序列化与反序列化

你的 Java 程序运行时, 内存里有各种活生生的对象, 比如一个 `UserGameData` 对象, 记录着玩家的名字、等级、装备列表……

但有一个残酷的现实: **程序一旦停止运行, JVM 内存里的一切都会灰飞烟灭.** 下次重启程序, 玩家的所有游戏进度全部消失, 这显然不能接受.

**序列化（Serialization）**: 把内存中一个活生生的 Java 对象, 按照特定规则**打碎成一串连续的二进制字节序列**. 这串字节序列可以被存入硬盘文件（即持久化）, 也可以通过网络发送给另一台机器.

**反序列化（Deserialization）**: 把硬盘上或网络里的那串二进制字节序列, 在 JVM 内存中**重新组装、复原成一个与原对象完全一致的新对象**. 就像从冰冻中解冻, 对象"复活"了.

```
内存中的 Java 对象
        |
        |  序列化 (ObjectOutputStream.writeObject)
        ↓
  一串字节: [AC ED 00 05 73 72 ...]  → 存入硬盘 / 发送网络
        |
        |  反序列化 (ObjectInputStream.readObject)
        ↓
内存中的 Java 对象（完整复原）
```

---

### 4.2 接入序列化世界的通行证: `Serializable` 接口

让你的类支持序列化非常简单, 只需要做两件事:

**第一件事: 实现 `java.io.Serializable` 接口**

```java
import java.io.Serializable;

public class UserGameData implements Serializable {
    // ... 类的内容
}
```

**必须重点强调**: `Serializable` 接口里面**没有任何抽象方法, 一个都没有!** 这是一个纯粹的**标记接口（Marker Interface）**, 它的作用仅仅是在这个类上打一个"我允许被序列化"的标签, 出示给 JVM 这个身份绿卡.

如果你的类没有实现 `Serializable`, 却试图把它的对象写入 `ObjectOutputStream`, JVM 会立刻无情地抛出:

```
java.io.NotSerializableException: com.example.UserGameData
```

**第二件事（强烈推荐）: 显式声明 `serialVersionUID`**

```java
public class UserGameData implements Serializable {
    // 版本号: 就像文件的版本标识. 强烈建议显式声明!
    private static final long serialVersionUID = 1L;

    private String playerName;
    private int level;
    // ...
}
```

`serialVersionUID` 是序列化的版本兼容性保障. 如果不显式声明, JVM 会在运行时根据类的结构自动计算一个版本号. 一旦你修改了类（比如增加了一个字段）, 自动计算出的版本号就会变化, 导致读取旧数据时抛出 `InvalidClassException`, 存档直接损坏. **显式写 `1L` 是工业级实践的必选项.**

> `transient` 关键字: 如果某个字段不希望被序列化（比如密码、数据库连接这类敏感或无法序列化的字段）, 可以用 `transient` 修饰它. 被 `transient` 修饰的字段在序列化时会被跳过, 反序列化后其值为该类型的默认值（如 `null`、`0`）.

---

## 5. 现代安全合闸协议: Try-with-resources 的自动化救赎

### 5.1 为什么 I/O 流用完后必须手动关闭

每一个 I/O 流对象在被 `new` 出来的时候, 都会向操作系统申请一个**文件描述符（File Descriptor）**, 这是操作系统内核管理的宝贵的有限资源.

Linux 系统默认每个进程最多只能同时打开 **1024 个**文件描述符. 如果你在代码里大量创建流但从不关闭, 文件描述符资源会被逐渐耗尽, 最终触发:

```
java.io.IOException: Too many open files
```

服务器当场崩溃, 不接受任何新的文件操作请求. 这是真实生产环境中因 I/O 管理不当而导致服务器宕机的最常见原因之一.

**关闭流的正确姿势要点**:
- 必须调用 `close()` 方法来释放底层操作系统资源
- 关闭顺序应该是**从外到里**（先关最外层的包装流, 它会自动触发内层流的关闭）
- 即使读写过程中发生了异常, 也必须确保 `close()` 被调用

---

### 5.2 现代 Java 的终极自动化关闭机制

> **Try-with-resources 自 Java 7 正式标准化（Standardized）.**

在 Java 7 之前, 正确关闭 I/O 流需要写出这样丑陋而危险的代码:

```java
// ❌ Java 7 之前的旧时代写法: 冗长、丑陋且极易出 bug
BufferedReader reader = null;
try {
    reader = new BufferedReader(new FileReader("data.txt"));
    String line;
    while ((line = reader.readLine()) != null) {
        System.out.println(line);
    }
} catch (IOException e) {
    e.printStackTrace();
} finally {
    // 这里极易忘写! 而且如果 close() 本身也抛异常, 会掩盖原始异常!
    if (reader != null) {
        try {
            reader.close();
        } catch (IOException e) {
            e.printStackTrace();
        }
    }
}
```

这段代码完全正确但极其丑陋: `finally` 块里还需要再写一个 `try-catch`, 逻辑嵌套深、视觉混乱、极易被初学者漏写 `close()`.

**自 Java 7 起**, 对于所有实现了 `java.lang.AutoCloseable` 接口的对象（所有 I/O 流都已实现此接口）, 可以使用 Try-with-resources 语法:

```java
// ✅ 现代写法: 把需要关闭的资源声明在 try 的小括号里
try (BufferedReader reader = new BufferedReader(new FileReader("data.txt"))) {
    String line;
    while ((line = reader.readLine()) != null) {
        System.out.println(line);
    }
} catch (IOException e) {
    e.printStackTrace();
}
// 无论 try 块内是正常执行完毕, 还是抛出了任何异常,
// reader.close() 都会被 JVM 雷打不动地自动调用!
```

Try-with-resources 还支持在小括号里同时声明多个资源（**自 Java 9 还支持在括号外声明但在括号内引用的 effectively final 变量**, Java 9 正式标准化）:

```java
// 同时管理多个资源, 关闭顺序是声明顺序的逆序（先关 writer, 再关 reader）
try (BufferedReader reader = new BufferedReader(new FileReader("in.txt"));
     BufferedWriter writer = new BufferedWriter(new FileWriter("out.txt"))) {
    String line;
    while ((line = reader.readLine()) != null) {
        writer.write(line);
        writer.newLine();
    }
} catch (IOException e) {
    e.printStackTrace();
}
```

**高能警告**: 从今天起, 在涉及任何 I/O 流、数据库连接、网络连接等资源管理的场景, 你的肌肉记忆应该是**直接写 `try (...)`**, 永远不要再回头写那种 `finally { stream.close(); }` 的上古代码了.

---

## 6. 硬盘文件的现代指挥官: NIO.2 的 `Files` 工具类极简轰炸

### 6.1 传统 `java.io.File` 类的老旧软肋

JDK 1.0 时代设计的 `java.io.File` 类有几个让人抓狂的设计缺陷:

**语义混乱**: 同一个 `File` 对象, 它可以代表一个文件, 也可以代表一个目录. 语义模糊导致代码可读性极差.

```java
File f = new File("/home/user/documents"); // 这是文件还是目录? 看名字根本不知道
```

**失败无声息**: `File` 的很多操作方法在失败时只是冷冰冰地返回一个 `false`, 而不抛出任何异常, 完全不告诉你失败的原因.

```java
boolean success = file.delete(); // 删除失败只得到 false, 为什么失败? 不知道!
```

**功能羸弱**: 无法原子性地复制文件、无法方便地遍历目录树、无法获取文件的元数据（创建时间、修改时间、大小）等现代操作需求.

---

### 6.2 现代 `java.nio.file.Files` 静态工具全家桶

> **NIO.2（`Path` / `Files` 体系）自 Java 7 正式标准化（Standardized）.**

Java 7 引入了 `java.nio.file` 包, 彻底重新设计了文件系统操作 API. 核心组件是两个:

- **`Path`**: 纯粹代表一个文件系统路径（文件或目录的地址）, 语义清晰.
- **`Files`**: 一个静态工具类, 包含了大量操作文件的静态方法.

在 JDK 21 体系下, `Files` 工具类能让你用极少的代码完成大量过去需要大费周章的操作:

**创建目录**:
```java
// 创建多级目录（不会因为父目录已存在而报错）
Files.createDirectories(Path.of("/data/logs/2024/01"));
```

**读取整个文本文件**:
```java
// 一行代码读取整个文件为字符串, Files.readString 自 Java 11 正式标准化（Standardized）
String content = Files.readString(Path.of("readme.txt"), StandardCharsets.UTF_8);
```

**写入字符串到文件**:
```java
// 一行代码写入完整字符串, Files.writeString 自 Java 11 正式标准化（Standardized）
Files.writeString(Path.of("output.txt"), "Hello, NIO.2!", StandardCharsets.UTF_8);
```

**复制文件**:
```java
// 复制文件, 如果目标已存在则覆盖
Files.copy(Path.of("source.txt"), Path.of("backup.txt"), StandardCopyOption.REPLACE_EXISTING);
```

**删除文件**:
```java
// 失败时抛出具体异常, 不再静默返回 false!
Files.delete(Path.of("temp.tmp"));          // 不存在则抛出 NoSuchFileException
Files.deleteIfExists(Path.of("temp.tmp"));  // 不存在也不报错
```

**逐行读取大文件（流式处理）**:
```java
// Files.lines 返回 Stream<String>, 自 Java 8 正式标准化（Standardized）
// 惰性读取, 不会一次性把整个大文件加载进内存, 适合处理 GB 级别的超大文件
try (Stream<String> lines = Files.lines(Path.of("bigfile.log"), StandardCharsets.UTF_8)) {
    lines.filter(line -> line.contains("ERROR"))
         .forEach(System.out::println);
}
```

**获取文件元数据**:
```java
// 一次性获取大量属性, 效率远超旧式 File 类
BasicFileAttributes attrs = Files.readAttributes(Path.of("data.txt"), BasicFileAttributes.class);
System.out.println("文件大小: " + attrs.size() + " 字节");
System.out.println("最后修改时间: " + attrs.lastModifiedTime());
```

`Files` 工具类相比旧式 `File` 类的代码量直接**减少 80% ~ 90%**, 且失败时总是抛出包含详细原因的 `IOException` 子类异常, 排查问题不再靠猜.

---

## 7. 实战落地: 编写支持对象序列化与高效率文件读写的全闭环项目

### 7.1 项目结构与实体类准备

**步骤一: 编写 `UserGameData` 实体类**

这个类代表游戏玩家的存档数据. 它必须实现 `Serializable` 接口才能被序列化.

```java
import java.io.Serializable;

/**
 * 游戏玩家存档数据实体类.
 * 实现 Serializable 接口, 获得序列化能力.
 */
public class UserGameData implements Serializable {

    // 版本号: 保障反序列化时的类版本兼容性
    private static final long serialVersionUID = 1L;

    private String playerName;
    private int level;
    private long totalScore;

    public UserGameData(String playerName, int level, long totalScore) {
        this.playerName = playerName;
        this.level = level;
        this.totalScore = totalScore;
    }

    @Override
    public String toString() {
        return "UserGameData { playerName='" + playerName + "', level=" + level + ", totalScore=" + totalScore + " }";
    }
}
```

---

### 7.2 综合实战主类: 序列化 + 缓冲读写全闭环

```java
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;

public class IoComprehensiveApplication {

    // 存档文件路径
    private static final String SAVE_FILE = "player.dat";
    // 测试文本文件路径
    private static final String TEXT_FILE = "notes.txt";

    public static void main(String[] args) throws IOException {
        // 准备一个测试文本文件（使用现代 Files.writeString, Java 11 正式标准化）
        Files.writeString(Path.of(TEXT_FILE), "第一行: 欢迎来到 Java I/O 世界\n第二行: 装饰器模式是核心灵魂\n第三行: Try-with-resources 是安全合闸", StandardCharsets.UTF_8);

        serializePlayerData();
        deserializePlayerData();
        readTextFileWithBufferedReader();
    }

    /**
     * 步骤二: 利用装饰器套娃 + Try-with-resources 将对象序列化写入硬盘.
     * 调用链（由里到外）:
     *   FileOutputStream      → 节点流: 建立与 player.dat 的字节通道
     *   BufferedOutputStream  → 包装流: 增加内存缓冲池, 减少磁盘写入次数
     *   ObjectOutputStream    → 包装流: 增加对象序列化能力
     */
    private static void serializePlayerData() throws IOException {
        UserGameData player = new UserGameData("龙之传人", 88, 9980000L);

        try (ObjectOutputStream oos = new ObjectOutputStream(
                new BufferedOutputStream(
                        new FileOutputStream(SAVE_FILE)))) {
            oos.writeObject(player);
            System.out.println("[序列化] 玩家存档已写入: " + SAVE_FILE);
        }
    }

    /**
     * 步骤三（反序列化部分）: 从硬盘读取字节流并重建对象.
     * 调用链（由里到外）:
     *   FileInputStream       → 节点流: 从 player.dat 读取字节
     *   BufferedInputStream   → 包装流: 内存缓冲加速
     *   ObjectInputStream     → 包装流: 反序列化还原对象
     */
    private static void deserializePlayerData() throws IOException {
        try (ObjectInputStream ois = new ObjectInputStream(
                new BufferedInputStream(
                        new FileInputStream(SAVE_FILE)))) {
            UserGameData restoredPlayer = (UserGameData) ois.readObject();
            System.out.println("[反序列化] 存档已读取: " + restoredPlayer);
        } catch (ClassNotFoundException e) {
            throw new RuntimeException("反序列化失败: 找不到对应的类定义", e);
        }
    }

    /**
     * 步骤三（文本读取部分）: 使用 Files.newBufferedReader 高效逐行读取文本.
     * Files.newBufferedReader 自 Java 7 正式标准化（Standardized）.
     */
    private static void readTextFileWithBufferedReader() throws IOException {
        System.out.println("\n[文本读取] 开始逐行读取 " + TEXT_FILE + ":");
        try (BufferedReader reader = Files.newBufferedReader(Path.of(TEXT_FILE), StandardCharsets.UTF_8)) {
            String line;
            while ((line = reader.readLine()) != null) {
                System.out.println("  > " + line);
            }
        }
    }
}
```

---

### 7.3 运行效果与调用链路深度解读

**预期控制台输出**:

```
[序列化] 玩家存档已写入: player.dat
[反序列化] 存档已读取: UserGameData { playerName='龙之传人', level=88, totalScore=9980000 }

[文本读取] 开始逐行读取 notes.txt:
  > 第一行: 欢迎来到 Java I/O 世界
  > 第二行: 装饰器模式是核心灵魂
  > 第三行: Try-with-resources 是安全合闸
```

**各层流的功勋解读**:

| 流对象 | 类型 | 立下的功劳 |
|:---|:---:|:---|
| `FileOutputStream` | 节点流 | 向操作系统申请打开 `player.dat` 文件, 建立字节输出通道 |
| `BufferedOutputStream` | 包装流 | 开辟内存写入缓冲池, 将大量小写操作合并为少量大块写入, 大幅减少磁盘 IO 次数 |
| `ObjectOutputStream` | 包装流 | 将 Java 对象序列化为符合 JVM 标准的二进制字节格式（含对象头、字段数据等）, 送入下层流 |
| `FileInputStream` | 节点流 | 向操作系统申请读取 `player.dat` 文件, 建立字节输入通道 |
| `BufferedInputStream` | 包装流 | 开辟内存读取缓冲池, 一次性批量读入字节, 减少磁盘访问次数 |
| `ObjectInputStream` | 包装流 | 从字节流中按照序列化协议解析出 Java 对象结构, 在堆内存中重建对象实例 |
| `Files.newBufferedReader` | 工厂方法 | 内部自动创建 `InputStreamReader`（处理 UTF-8 编码）和 `BufferedReader`（内存缓冲）的组合, 一行代码顶三层套娃 |

> 每一层只负责一件事, 每一层的职责清晰可替换 —— 这就是装饰器模式在工业级 Java I/O 里的完美落地.

---

## 8. 附录: 乱码、资源泄漏与序列化踩坑的三大 I/O 生产翻车 CR

### 8.1 忘记关闭流通道导致服务器文件句柄耗尽崩溃

**❌ 翻车代码: 文件句柄泄漏定时炸弹**

```java
// 这是一个高频被调用的业务方法, 比如每次用户请求都会调用一次
public String readUserConfig(String userId) throws IOException {
    // 每次调用都创建新的流, 但从来不关闭!
    FileInputStream fis = new FileInputStream("/data/config/" + userId + ".cfg");
    BufferedInputStream bis = new BufferedInputStream(fis);
    // 读取数据...
    byte[] buffer = new byte[1024];
    bis.read(buffer);
    // 方法返回, fis 和 bis 对象成为垃圾, 但操作系统文件描述符没有被释放!
    return new String(buffer, StandardCharsets.UTF_8);
}
// 系统运行 72 小时后: java.io.IOException: Too many open files
// 服务器宕机, 业务全线中断.
```

**✅ 优雅重构: Try-with-resources 自动化安全合闸**

```java
public String readUserConfig(String userId) throws IOException {
    // 把流的创建放入 try 小括号内, JVM 保证无论如何都会调用 close()
    try (BufferedInputStream bis = new BufferedInputStream(
            new FileInputStream("/data/config/" + userId + ".cfg"))) {
        byte[] buffer = new byte[1024];
        int bytesRead = bis.read(buffer);
        return new String(buffer, 0, bytesRead, StandardCharsets.UTF_8);
    }
    // 方法执行完毕, bis 和内层的 fis 均已被自动关闭, 文件描述符安全释放
}
```

---

### 8.2 裸奔节点流导致上万次机械寻道把系统卡死

**❌ 翻车代码: 无缓冲逐字节写入大文件**

```java
public void saveReport(byte[] reportData) throws IOException {
    // 直接使用节点流, 没有任何缓冲层
    try (FileOutputStream fos = new FileOutputStream("report.pdf")) {
        for (byte b : reportData) {
            // 5MB 文件 = 5,242,880 次循环 = 5,242,880 次磁盘写入系统调用!
            // 磁盘 I/O 100% 占满, 线上系统当场假死
            fos.write(b);
        }
    }
}
```

**✅ 优雅重构: 装饰器模式套上 `BufferedOutputStream` 蓄水池**

```java
public void saveReport(byte[] reportData) throws IOException {
    // 用 BufferedOutputStream 包裹节点流, 启用内存缓冲池
    try (BufferedOutputStream bos = new BufferedOutputStream(
            new FileOutputStream("report.pdf"))) {
        // 一次性写入所有字节, BufferedOutputStream 自动分批落盘
        // 5MB 文件仅需约 640 次磁盘写入（5,242,880 / 8192 ≈ 640）
        bos.write(reportData);
    }
    // 磁盘 I/O 占用率从 100% 骤降至接近 0%, 性能提升数千倍
}
```

---

### 8.3 忘记序列化标签导致对象写入时全线崩溃爆雷

**❌ 翻车代码: 未实现 `Serializable` 接口的实体类**

```java
// Order 类没有实现任何接口, 完全是一个普通 POJO
public class Order {
    private String orderId;
    private double amount;
    private String status;

    public Order(String orderId, double amount, String status) {
        this.orderId = orderId;
        this.amount = amount;
        this.status = status;
    }
}

// 在业务代码里尝试序列化
public void sendOrder(Order order) throws IOException {
    try (ObjectOutputStream oos = new ObjectOutputStream(
            new FileOutputStream("order.dat"))) {
        // 当场爆炸! Order 类没有 Serializable 标记!
        // 抛出: java.io.NotSerializableException: com.example.Order
        // 业务全面中断, 支付回执丢失!
        oos.writeObject(order);
    }
}
```

**✅ 优雅重构: 挂载 `Serializable` 强身份标签 + 显式 `serialVersionUID`**

```java
import java.io.Serializable;

// 实现 Serializable 接口: 向 JVM 出示序列化身份绿卡
public class Order implements Serializable {

    // 显式声明版本号: 防止类结构修改后反序列化旧数据时 InvalidClassException 崩溃
    private static final long serialVersionUID = 1L;

    private String orderId;
    private double amount;
    private String status;

    public Order(String orderId, double amount, String status) {
        this.orderId = orderId;
        this.amount = amount;
        this.status = status;
    }
}

// 此时序列化操作完全正常, 支付回执安全落盘
public void sendOrder(Order order) throws IOException {
    try (ObjectOutputStream oos = new ObjectOutputStream(
            new BufferedOutputStream(
                    new FileOutputStream("order.dat")))) {
        oos.writeObject(order);
    }
}
```

---

## 核心知识版本速查表

| 特性 / API | 首次引入 / 正式标准化版本 |
|:---|:---:|
| Try-with-resources 语法 | **Java 7 正式标准化（Standardized）** |
| NIO.2（`Path` / `Files` 体系）| **Java 7 正式标准化（Standardized）** |
| `Files.newBufferedReader` / `Files.newBufferedWriter` | **Java 7 正式标准化（Standardized）** |
| `Files.lines`（返回 `Stream<String>`）| **Java 8 正式标准化（Standardized）** |
| Try-with-resources 支持 effectively final 变量 | **Java 9 正式标准化（Standardized）** |
| `Files.readString` / `Files.writeString` | **Java 11 正式标准化（Standardized）** |
