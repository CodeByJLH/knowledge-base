# Java JVM(第四篇): GC 垃圾回收算法全谱系与三大现代收集器博弈指南

> **JVM Vol.4: GC Algorithms Spectrum & Modern Collectors Battle Inside**
>
> 本篇面向零基础初学者, 基于 **JDK 21 LTS** 规范撰写。全文使用英文标点符号, 带你从底层物理逻辑彻底攻克 Java 垃圾回收机制的每一寸细节。

---

## 1. 生死的终极审判: 如何精准判定一个对象已经是死去的垃圾

在 JVM 的世界里, 垃圾回收器的第一步永远不是"回收", 而是"判决"。你必须先搞清楚哪些对象还活着、哪些对象已经死去, 才能精准下刀。JVM 历史上出现过两种截然不同的判定方案, 其中一种因为致命缺陷早已退出历史舞台, 另一种则成为现代 JVM 的绝对主权。

### 1.1 引用计数法(Reference Counting)的循环死锁致命软肋

引用计数法是最直觉、最好理解的垃圾判定方案。它的逻辑极其朴素: 给每一个对象都挂载一个**引用计数器(Reference Counter)**。每当有一个地方持有对这个对象的引用, 计数器就加 1；当这个引用失效(比如变量离开作用域、被赋值为 null), 计数器就减 1。当计数器归零时, 这个对象就被宣判死亡, 内存可以被立即回收。

这个方案看起来很美, 但它有一个无法自救的**循环死锁致命软肋**。

想象两个人 A 和 B 被关在一座孤岛上, 外界再也没有人认识他们、没有人联系他们。但是 A 的口袋里装着 B 的照片, B 的口袋里也装着 A 的照片。按照引用计数法的逻辑: 

- A 的计数器 = 1(因为 B 引用了 A)
- B 的计数器 = 1(因为 A 引用了 B)

外部世界完全遗忘了这两个人, 但计数器却永远不会归零。这就是**相互循环引用(Circular Dependency)** 的致命陷阱。这两个完全孤立、没有任何外部访问价值的对象, 却因为彼此抱团, 在内存中永久石化, 最终酿成严重的**内存泄露(Memory Leak)**。

正因如此, 现代主流 JVM(包括 HotSpot)从未在生产级别采用引用计数法作为主垃圾判定方案。

```java
// 用代码直观感受循环引用的陷阱
public class CircularRefDemo {
    Object partner; // 持有对方的引用

    public static void main(String[] args) {
        CircularRefDemo a = new CircularRefDemo();
        CircularRefDemo b = new CircularRefDemo();

        a.partner = b; // A 引用 B, B 的计数器 +1
        b.partner = a; // B 引用 A, A 的计数器 +1

        // 将外部引用全部置空, A 和 B 对外部世界完全不可见
        a = null;
        b = null;
        // 但由于互相引用, 引用计数法下两者计数器均为 1, 永远无法被回收
    }
}
```

### 1.2 根路径可达性分析(GC Roots)的绝对主权统治

现代 JVM 的正统判定方案叫做**根路径可达性分析(Reachability Analysis)**。它彻底绕开了计数器游戏, 改用一种更强硬的物理搜索逻辑: 

JVM 选定一批地位尊贵、永远合法存活的对象作为**`GC Roots`(造物主根节点)**, 然后从这些根节点出发, 顺着引用链像一张大网一样向下物理搜索。每一个能被这张网触达的对象, 都被判定为活着；所有被这张网搜索完之后依然没有被触达的对象, 无论它们内部是否存在循环引用, 统统被判定为死去的垃圾, 等待被清理。

这个方案天然免疫循环引用问题——A 和 B 哪怕抱团取暖, 只要没有任何一条路能从 GC Roots 走到它们身上, 它们就是垃圾, 判决无可撤销。

**大厂面试必问: 四大绝对 GC Roots 根节点**

| GC Root 类型 | 物理含义 |
|---|---|
| **虚拟机栈帧局部变量** | 当前所有正在执行的线程, 其调用栈中每一帧的局部变量表所引用的对象(正在用的局部变量) |
| **方法区类静态属性** | 类的 `static` 字段所引用的对象(随类加载而存在, 生命周期极长) |
| **方法区常量** | 常量池中的字符串常量、`final static` 常量所引用的对象 |
| **本地方法栈 JNI 引用** | 通过 `native` 方法(即 JNI)从 C/C++ 层调用回 Java 层时所引用的对象 |

只要一个对象到上述任意一个 GC Root 之间, 找不到任何一条物理指针相连的引用路径(**不可达, Unreachable**), 哪怕它有再复杂的循环引用, 它在 JVM 眼中就已经是一具等待清理的尸体。

---

## 2. 三大基础清理法术的物理代价与演进

判定了谁该死之后, JVM 就要动手了。历史上诞生了三大基础清理法术, 每一种都有其物理代价和适用场景。理解它们的代价, 是理解所有现代收集器设计哲学的基石。

### 2.1 标记-清除(Mark-Sweep)引发的内存碎片空洞

**标记-清除**是最古老、最朴素的清理法术, 分两个动作: 

- **标记阶段(Mark)**: 从 GC Roots 出发, 把所有可达的存活对象打上标记。
- **清除阶段(Sweep)**: 遍历整个堆内存, 将所有未被标记的对象所占用的内存原地直接物理抹除, 归还给内存池。

听起来简单直接, 但它留下了一个致命的硬件代价: **内存碎片(Memory Fragmentation)**。

想象你的内存是一条长长的停车场, 清理完毕后, 存活对象像一个个随机停放的小车, 占据着分散的位置, 空出来的是密密麻麻、大小不一的零碎空隙。当后续程序试图申请一块连续的大数组(比如一个 10MB 的 `byte[]`), 虽然停车场总剩余面积远远超过 10MB, 但由于没有一段足够长的连续空位, JVM 不得不被迫提前触发下一次 GC 来腾出大块连续空间——这直接降低了整个系统的吞吐效率。

### 2.2 标记-复制(Mark-Copy)在年轻代 8:1:1 调配下的真香定律

为了从根本上消灭内存碎片, **标记-复制**算法诞生了。它的核心思路是: 

将内存对半切开, 每次只使用其中一半(称为"From 区"), 清理时把所有活着的对象**整齐地、连续地复制**到另一半空白区域(称为"To 区"), 然后将整个 From 区一次性清空归零。

碎片问题彻底消失了, 因为复制目标区域是连续分配的。但代价同样显而易见: 你直接**阉割了一半的可用堆内存**, 内存利用率仅有 50%。

对此, 现代 JVM 在**年轻代(Young Generation)** 做出了一个天才级改良, 彻底翻盘了这个局面: 

将年轻代划分为三个物理区域: 

- 一个 **Eden(伊甸园)** 区: 新生对象出生的地方, 占绝大多数空间。
- 两个 **Survivor(幸存者)** 区, 分别叫 **From** 和 **To**: 用于在 Minor GC 时暂存短暂存活的对象。

三者默认保持 **8:1:1 的物理比例**(`-XX:SurvivorRatio=8`)。每次 Minor GC, JVM 只将 Eden 区 + 当前 From 区中活着的对象, 整齐复制到那个只占 10% 空间的 To 区(空的 Survivor 区)。然后将 Eden 和 From 区全部清空。

这个设计的精妙之处在于: **每次只需牺牲 10% 的 Survivor 空间作为复制缓冲区, 实现了高达 90% 的超高空间利用率**, 在年轻代对象大多数都是朝生夕死的客观规律下, 这套 8:1:1 配比是真正意义上的"真香"。

> **一个小细节: ** 如果 Survivor 区放不下所有存活对象怎么办？JVM 会通过**空间分配担保(Space Allocation Guarantee)** 机制, 直接将多余的存活对象晋升到老年代, 绝不让 GC 崩溃。

### 2.3 标记-整理(Mark-Compact)在老年代死磕碎片的昂贵移动指针代价

年轻代的对象绝大多数朝生夕死, 复制算法效率极高。但**老年代(Old Generation)** 的情况截然不同: 这里住着的都是经过多次 GC 考验的"老住户", 对象存活率极高, 没有资格浪费内存空间来做复制, 标记-复制在这里彻底失效。

**标记-整理(Mark-Compact)** 算法专为老年代而生, 它的三步动作: 

- **标记阶段(Mark)**: 同标记-清除, 标记出所有存活对象。
- **整理阶段(Compact)**: 让所有存活对象死命向内存空间的**同一端物理规整、挪动对齐**, 像整理书架一样排列整齐。
- **清理阶段(Sweep)**: 整理边界以外的全部空间一次性清空, 再无任何碎片。

内存确实完美规整了, 但代价极其昂贵: 

在整理阶段, JVM 需要在内存中**物理搬运**每一个存活的大对象, 更要挨个修改整个堆中所有指向这些已被搬运对象的引用指针(因为对象搬家了, 所有的"地址"都变了)。这个过程必须停下来、不允许任何干扰, 会带来极其昂贵的 **Stop-The-World(STW, 全世界停止)** 硬直时钟延迟——整个 JVM 的所有业务线程被迫冻结, 等待整理完成。

这就是为什么老年代 GC(Full GC)历来是系统性能的头号噩梦。

---

## 3. 核心技术炸弹: 决战高并发五大工业收集器与触发时机

理解了三大基础算法的物理代价, 我们就能真正读懂现代工业级收集器为什么这样设计、为什么要以这样的方式演进。

### 3.1 早期吞吐量组合: Serial 与 Parallel GC

**Serial / Serial Old: 单线程时代的化石**

**Serial** 是最古老的年轻代收集器, **Serial Old** 是其老年代搭档。它们在执行垃圾回收时, 整个 JVM 的所有工作线程必须全部死死停住、进入 **STW(Stop-The-World)** 状态, 只留孤零零的一个 GC 线程独自清理全部堆内存。

这意味着在 GC 期间, 你的 Web 服务器、你的业务逻辑、你的网络 I/O, 全部冻结。放在多核 CPU 成为标配的今天, 大厂生产环境早已将其淘汰, 仅在客户端(如内嵌式设备)或极小堆场景下保留历史痕迹。

**Parallel Scavenge / Parallel Old: JDK 8 默认的吞吐量之王**

**Parallel Scavenge** 作用于年轻代, **Parallel Old** 负责老年代, 两者组合是 **JDK 8 的默认垃圾收集器**。相比 Serial, 它们将 GC 线程从 1 个扩展为 N 个并行线程, 在 STW 期间可以将多核 CPU 的算力榨干, 大幅缩短单次 GC 的停顿时间, 追求最大化系统吞吐量(**Throughput**, 即 GC 时间占总运行时间的比例尽可能低)。

触发时机: 当年轻代 Eden 区物理空间耗尽时, 必然触发 **Minor GC(年轻代回收)**；当老年代空间不足时, 触发耗时更长的 **Full GC**。

软肋依旧清晰: 每次清理, 无论 Minor GC 还是 Full GC, 都会引发明显的长耗时 STW, 对延迟敏感型在线业务(如电商交易、金融实时系统)并不友好。

```java
// JVM 启动参数示例: 显式指定 Parallel GC
// -XX:+UseParallelGC                  // 年轻代 Parallel Scavenge
// -XX:+UseParallelOldGC               // 老年代 Parallel Old(JDK 8 默认组合)
// -XX:ParallelGCThreads=8             // 并行 GC 线程数
// -XX:GCTimeRatio=99                  // 目标吞吐率: 99% 时间用于业务, 1% 用于 GC
```

### 3.2 划时代的落幕英雄: CMS 收集器

**CMS(Concurrent Mark Sweep)** 收集器是大厂在 JDK 8 时代为了追求低延迟的必选方案。它最核心的设计哲学是: **让 GC 线程与用户业务线程并发运行**, 最大限度压缩 STW 停顿时间。

CMS 将老年代的回收拆解为四个物理阶段: 

| 阶段 | 是否 STW | 动作描述 |
|---|---|---|
| **初始标记(Initial Mark)** | 是(极短) | 仅标记 GC Roots 直接关联的对象, 速度极快 |
| **并发标记(Concurrent Mark)** | 否(并跑) | 从 GC Roots 出发, 并发遍历整个对象引用图, 业务线程同步运行 |
| **重新标记(Remark)** | 是(较短) | 修正并发标记期间因业务线程修改引用而产生的标记偏差 |
| **并发清理(Concurrent Sweep)** | 否(并跑) | 并发清除死亡对象, 业务线程同步运行 |

通过将最耗时的标记和清理阶段都改为与业务线程并发执行, CMS 将 STW 压缩为两段极短的停顿, 在当年是跨时代的进步。

**CMS 的原罪: Concurrent Mode Failure(并发模式失败)**

CMS 底层使用**标记-清除法**, 这注定了它的宿命——线上运行时间越长, 内存碎片就越严重。当碎片积累到临界点, JVM 会爆出令所有运维工程师色变的报警: 

```
[GC [CMS: concurrent mode failure]...]
```

**`Concurrent Mode Failure`** 发生时, JVM 会瞬间放弃 CMS, 退化为孤独的 **Serial Old 单线程收集器**, 对整个老年代执行一次漫长的 STW 全量整理——这就是灾难性的 **Full GC**, 整台服务器所有请求全部硬直冻结, 严重时延迟飙升到数秒甚至数十秒。

正因如此, CMS 在 **JDK 9 中被标记为废弃(Deprecated)**, 并在 **JDK 14 中被彻底移除**。

### 3.3 分区割据的艺术: G1 (Garbage-First) 收集器

**G1(Garbage-First)** 收集器是 CMS 的真正继任者, 它从设计理念上彻底颠覆了前辈的思路, 成为从 **JDK 9 开始的默认垃圾收集器**。

**G1 的核心革命: 打碎物理边界, 化整为零**

G1 抛弃了传统收集器"年轻代一大块、老年代一大块"的固定物理布局, 将整个堆内存彻底打碎, 化整为零成数千个**物理大小相等的独立 `Region`(区域)**(每个 Region 大小默认 1MB~32MB, 由 JVM 自动计算或通过 `-XX:G1HeapRegionSize` 手动指定)。

每个 Region 不再有固定身份, 它可以动态扮演以下角色: 

- **Eden Region**: 接纳新生对象出生。
- **Survivor Region**: Minor GC 后短暂存活的对象中转站。
- **Old Region**: 长期存活对象的最终归宿。
- **Humongous Region**: 专门接纳**超大对象(大小超过单个 Region 容量 50% 的对象)**, 多个连续 Region 拼接组成。

**G1 的核心调度逻辑: 垃圾优先(Garbage-First)**

G1 会实时追踪每个 Region 里存活对象的比例, 从而估算出每个 Region 的**回收价值(垃圾量 / 回收耗时)**。每次执行 GC 时, G1 优先选择垃圾最多、回收性价比最高的 Region 集合进行清理, 而非像前辈们那样必须全量扫描整个堆。

这就是"Garbage-First"名字的由来——**哪里垃圾最多、回收最合算, 就先干哪里**。

**Mixed GC(混合回收)的触发时机**

G1 的回收分为两种模式: 

- **Young GC**: 仅回收年轻代 Region, 周期性触发。
- **Mixed GC(混合回收)**: 当老年代 Region 占整个堆的比例达到物理阈值时触发, 同时回收**部分老年代 Region + 全部年轻代 Region**。

触发 Mixed GC 的默认阈值由参数 **`-XX:InitiatingHeapOccupancyPercent`(IHOP)** 控制, 默认值为 **45%**。即: 当老年代占用的堆空间超过总堆的 45% 时, G1 将在下一次 GC 周期开启并发标记, 随后触发 Mixed GC 进行老年代的分批清理。

```java
// G1 收集器核心调优参数示例
// -XX:+UseG1GC                              // 显式启用 G1(JDK 9+ 默认, 可省略)
// -XX:MaxGCPauseMillis=200                  // 目标最大 STW 停顿时间(毫秒), G1 尽力满足
// -XX:G1HeapRegionSize=4m                   // 手动指定每个 Region 的大小
// -XX:InitiatingHeapOccupancyPercent=45     // 触发 Mixed GC 的老年代占比阈值(默认 45%)
// -XX:G1MixedGCCountTarget=8               // Mixed GC 分几轮完成老年代回收(默认 8 轮)
```

G1 通过 Region 化 + 可预测停顿目标, 在吞吐量与延迟之间取得了出色的平衡, 成为大量 Java 微服务的生产首选。

### 3.4 现代 Java 21 LTS 标配核武器: ZGC (Z Garbage Collector)

> **重要版本声明(硬性标注): ZGC 在 Java 11 首次提出预览(Preview), 并在 Java 15 正式标准化(Standardized)。**

**ZGC(Z Garbage Collector)** 是 **Java 21 LTS 时代冠绝天下的终极利器**, 它的目标只有一个: **无论堆多大(从几百 MB 到数 TB), STW 停顿时间永远不超过 1 毫秒**。

**ZGC 的两大核心黑科技**

ZGC 彻底抛弃了传统的年轻代/老年代物理分代模型, 完全基于两项极度精妙的底层技术构建: 

**技术一: 染色指针(Colored Pointers)**

ZGC 的终极杀手锏在于: 它将对象状态的元数据信息**直接编码刻写在 64 位虚拟内存指针自身的比特位上**, 而不是存储在对象头(Object Header)里。

一个 64 位的指针, ZGC 借用其中 4 个比特位来编码以下对象状态标记: 

| 比特位 | 含义 |
|---|---|
| **Marked0 / Marked1** | 标记对象是否存活(两个交替使用, 跨 GC 周期区分) |
| **Remapped** | 对象是否已完成物理地址重定位(搬家完成) |
| **Finalizable** | 对象是否仅可通过 Finalizer 方法可达 |

因为状态信息已经烙印在指针本身上, ZGC 在进行对象状态检查时, **无需访问对象本体**, 极大减少了 GC 过程中的内存访问次数, 这是 ZGC 超低延迟的底层物理基础。

**技术二: 读屏障(Load Barriers)**

ZGC 在 JIT 编译层面, 对所有"从堆中读取引用"的操作插入了轻量级的**读屏障(Load Barrier)**。每当业务线程读取一个对象引用时, 读屏障会**实时检查该指针的染色状态**, 若发现对象正在被 ZGC 搬运重定位中, 则在当前业务线程的执行路径上**透明地、原子地帮助完成指针修正**, 将引用更新为新地址。

这个机制使得 ZGC 在进行最昂贵的对象**重定位(Relocation, 对象物理搬家)** 和**整理压缩**阶段时, **不需要 STW 冻结业务线程**——业务线程与 ZGC 整理线程可以真正地、物理地并发狂飙, STW 仅发生在初始标记和最终标记两个极短暂的时刻。

**ZGC 的触发策略: 全程自适应(Adaptive)**

ZGC 完全基于自适应算法自动决策触发时机, 核心参数: 

```java
// ZGC 启用与核心参数
// -XX:+UseZGC                     // 启用 ZGC(Java 15+ 正式版, 无需额外参数)
// -Xmx16g                         // 给 ZGC 充足的堆空间, 是调优的第一步
// -XX:ZCollectionInterval=0       // 默认 0, 即全自适应触发, 无需手动干预
// -XX:ZAllocationSpikeTolerance=2 // 内存分配洪峰容忍系数(默认 2), 越大触发越激进
// -XX:+ZGenerational              // Java 21 新增: 开启分代 ZGC(实验性增强, 显著提升年轻代效率)
```

> **Java 21 重要增强: 分代 ZGC(Generational ZGC)**
> **分代 ZGC(Generational ZGC)在 Java 21 中作为实验性功能引入(通过 `-XX:+ZGenerational` 开启), 是 ZGC 在 Java 21 LTS 时代最重要的性能升级**, 通过在 ZGC 内部引入年轻代/老年代逻辑分区来进一步提升短命对象的回收效率, 同时保持亚毫秒级 STW 的终极承诺。

在百万并发压力下, 见证系统 STW 耗时永远钉死在 1 毫秒以内的惊天神话, 这就是 ZGC 存在的意义。

---

## 4. 实战落地: 编写一个频繁触发 Minor GC 与对象晋升老年代的动态观测项目

理论讲到这里, 我们需要用真实运行的代码把上面所有的理论知识"烧进"你的肌肉记忆里。这个实战项目会帮你亲眼看见 JVM 如何在代码运行时不断触发 Minor GC、以及如何将对象从年轻代物理晋升到老年代。

### 4.1 编写 Main 方法综合实战类

```java
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.TimeUnit;

/**
 * GC 算法博弈动态观测实战类
 *
 * 推荐 JVM 启动参数(复制到 IDE 的 VM Options 中):
 * -Xms256m -Xmx256m -XX:+UseG1GC
 * -Xlog:gc*:file=gc.log:time,uptime,level,tags:filecount=5,filesize=20m
 *
 * 以上参数的含义:
 * -Xms256m -Xmx256m  : 固定堆大小为 256MB, 防止堆自动扩展掩盖 GC 触发信号
 * -XX:+UseG1GC       : 使用 G1 收集器(JDK 9+ 默认, 此处显式声明方便观测)
 * -Xlog:gc*          : 开启 JDK 9+ 统一 GC 日志格式, 输出到 gc.log 文件
 */
public class GcAlgorithmsBattleApplication {

    // 常驻老年代的长寿对象容器: 模拟系统中长期存活的业务缓存数据
    private static final List<byte[]> OLD_GEN_ANCHOR = new ArrayList<>();

    public static void main(String[] args) throws InterruptedException {
        System.out.println("=== GC 算法博弈观测启动, 请观察控制台与 gc.log ===");
        runGcPressureLoop();
    }

    private static void runGcPressureLoop() throws InterruptedException {
        int round = 0;

        while (true) {
            round++;

            // 步骤一: 每隔 50ms 产生一个 512KB 的短命大字节数组
            // 模拟高并发请求下瞬间产生、瞬间报废的业务报文数据
            // 局部变量 shortLived 在本次循环结束后立即失去引用, 成为 GC 的猎物
            byte[] shortLived = new byte[512 * 1024]; // 512KB 短命大对象
            TimeUnit.MILLISECONDS.sleep(50);          // 时钟步长 50ms

            // 步骤二: 每隔 10 轮, 强行向老年代锚点塞入一个长寿大对象
            // 这个对象被 OLD_GEN_ANCHOR 静态引用持有, 永远不会被 GC 回收
            // 持续挤压堆空间, 破坏 Survivor 8:1:1 缓冲池的容量上限, 
            // 逼迫 JVM 将年轻代中存活的对象物理晋升(Promotion)到老年代
            if (round % 10 == 0) {
                OLD_GEN_ANCHOR.add(new byte[1024 * 1024]); // 1MB 长寿对象
                System.out.printf("[Round %4d] 老年代锚点注入: 当前常驻对象数 = %d 个, " +
                        "累计占用约 %d MB%n",
                        round,
                        OLD_GEN_ANCHOR.size(),
                        OLD_GEN_ANCHOR.size()); // 每个约 1MB
            }

            // 步骤三: 定期向控制台输出内存水位快照, 感知堆内存的吞吐跳动
            if (round % 20 == 0) {
                Runtime rt = Runtime.getRuntime();
                long usedMb  = (rt.totalMemory() - rt.freeMemory()) / (1024 * 1024);
                long totalMb = rt.totalMemory() / 1024 / 1024;
                System.out.printf("[Round %4d] 当前堆内存使用: %d MB / %d MB%n",
                        round, usedMb, totalMb);
            }
        }
    }
}
```

### 4.2 编写高频产生短命大对象、逼迫 JVM 执行动态复制与老年代晋升的闭环代码

上面的完整代码已经内嵌了全部三个步骤的逻辑, 这里逐步拆解其物理闭环: 

**步骤一: 使用 `TimeUnit` 设立时钟步长**

`TimeUnit.MILLISECONDS.sleep(50)` 让每次循环以 50ms 为节拍, 确保对象产生的频率稳定、可预测, 避免对象产生速度过快直接压垮 JVM 导致 OOM, 失去观测价值。

**步骤二: 512KB 短命大字节数组触发 Minor GC**

`byte[] shortLived = new byte[512 * 1024]` 每次循环产生一个 512KB 的大字节数组, 局部变量在下一次循环开始前自然失去引用。Eden 区会被这些短命对象迅速填满, 当 Eden 区空间耗尽时, JVM 必然触发 **Minor GC(年轻代回收)**。

**步骤三: 1MB 长寿对象强行晋升老年代**

`OLD_GEN_ANCHOR.add(new byte[1024 * 1024])` 每 10 轮向静态列表追加一个 1MB 的长寿对象。由于这些对象被 `static` 字段持有(GC Root), 它们永远存活, 并会在多次 Minor GC 的 Survivor 区复制中不断积累"年龄", 最终跨越分代年龄阈值(默认 15), 被 JVM **物理晋升(Promotion)到老年代**, 持续挤压老年代的可用空间, 为后续触发 Mixed GC 或 Full GC 制造真实压力。

### 4.3 控制台动态输出与物理回收闭环解读

运行上述代码时, 建议同时开启 GC 日志观测。你将在 `gc.log` 中看到类似以下的日志节律: 

```
[0.512s][info][gc] GC(0) Pause Young (Normal) (G1 Evacuation Pause) 48M->12M(256M) 8.234ms
[1.068s][info][gc] GC(1) Pause Young (Normal) (G1 Evacuation Pause) 58M->14M(256M) 7.891ms
...
[12.44s][info][gc] GC(18) Pause Young (Concurrent Start) (G1 Humongous Allocation) 182M->45M(256M) 9.112ms
[12.44s][info][gc] Concurrent Mark Cycle  // 老年代占比接近 IHOP 阈值, G1 开启并发标记
...
[15.23s][info][gc] GC(24) Pause Young (Mixed) (G1 Evacuation Pause) 198M->52M(256M) 11.23ms
```

每一行日志都是 GC 算法在内存铁闸内走完一次完整物理闭环的心跳记录: 从 Eden 填满触发 Minor GC, 到 Survivor 区复制, 再到老年代占比攀升触发 Mixed GC——你在代码中埋下的每一个 `new byte[]`, 最终都会在这份日志里找到它完整的物理归宿。

---

## 5. 附录: 经典并发标记引发漏洞的两大高频面试翻车 CR

并发标记是现代收集器的核心设计, 也是面试中最容易踩坑、回答错误的技术雷区。以下两个案例均基于真实的初学者理解偏差整理, 每个案例均提供直观的反例代码与标准教科书级优雅解答对比。

### 5.1 误认为并发标记阶段对象引用被切断就会被 G1 误杀导致数据丢失

**错误认知描述: **

程序员在阅读 G1 源码或准备面试时, 误认为: 在 G1 **并发标记(Concurrent Mark)** 阶段, 如果业务线程把一个**白对象(未被标记, White Object)** 与正在被标记的**灰对象(标记中, Gray Object)** 之间的唯一引用指针强行切断, GC 就会因为找不到这个白对象而将其误判为垃圾, 导致线上业务数据被误杀清理, 引发资损。

```java
// ❌ 错误理解示意(伪代码)
// 并发标记期间, GC 线程正在处理 GrayObject
// 业务线程同时执行以下操作: 

GrayObject gray = ...;
WhiteObject white = gray.child; // white 是 gray 的唯一引用路径

gray.child = null;              // 业务线程切断了 gray -> white 的唯一引用
anotherBlack.ref = white;       // 业务线程将 white 挂到已标记完的黑对象上

// ❌ 错误认知: GC 已经扫描过 anotherBlack, 不会再访问它, 
//    white 从未被标记, 误以为 GC 会将 white 直接当垃圾清理 —— 这是错的！
```

**优雅重构: G1 的 SATB 防线机制**

G1 使用 **`SATB`(Snapshot-At-The-Beginning, 原始快照)** 技术彻底封锁了这个漏洞。

SATB 的核心思想是: **在并发标记开始的那一刻, 对整个对象引用图拍下一张"虚拟快照", GC 基于这张快照的视角来决定哪些对象存活, 而不是根据并发标记过程中瞬息变化的实时引用状态来判断。**

其底层实现依靠**写屏障(Write Barrier)**: 每当业务线程即将**覆盖(修改)** 一个引用字段时, 写屏障拦截这次操作, **将被覆盖前的旧引用值**(即快照时刻的引用)捕获并推入一个特殊的 **`SATB 队列`**。GC 的重新标记阶段(Remark)会重新审判 SATB 队列中的所有旧引用所指向的对象, 确保它们不会被漏标。

```java
// ✅ SATB 写屏障的保护逻辑(概念层伪代码)

// 当业务线程准备执行 gray.child = null 时, 
// JVM 底层的写屏障自动注入以下保护逻辑: 

void satbWriteBarrier(Object field, Object newValue) {
    Object oldValue = field; // 记录被覆盖之前的旧引用(即 white 对象)
    if (oldValue != null && gcIsMarking()) {
        // 将旧引用丢入 SATB 队列, GC 重新标记阶段会重新审判它
        satbQueue.push(oldValue); // white 对象被安全捕获, 不会漏标
    }
    field = newValue; // 正式完成赋值
}

// 结论: 只要在 GC 并发标记开始时 white 对象活着, 
// 无论业务线程如何修改引用关系, SATB + 写屏障都会保证它不被误杀。
// 对象的生死, 以 GC 开始时的快照为绝对依据。
```

**结论: **

G1 的 SATB 机制锁死了数据主权——只要在 GC 开始时一个对象是活着的, 无论并发标记期间引用关系如何被业务线程翻天覆地地修改, 该对象绝对不会在本次 GC 中被误杀, 数据安全有保障。

---

### 5.2 误认为 ZGC 自适应回收在高并发激进抢占下永远不会发生 Allocation Stall 阻塞

**错误认知描述: **

程序员盲目崇拜 ZGC 的全并发整理能力, 误以为: 既然 ZGC 全程与业务线程并跑, 那么线上系统就可以无限无脑地申请对象, ZGC 一定能跑赢业务, 系统永远不会发生停顿。

```java
// ❌ 错误认知示意: 以为 ZGC 可以无限吸收对象分配压力

// 开发者以为以下代码在 ZGC 下永远不会触发停顿
public void processHighFrequencyRequests() {
    while (true) {
        // 每次请求产生大量短命对象
        byte[] requestBuffer = new byte[2 * 1024 * 1024]; // 2MB/请求
        process(requestBuffer);
        // requestBuffer 立即失去引用, 变成垃圾
        // ❌ 错误认知: ZGC 一定跑得过对象产生速度, 永远不卡
    }
}
```

**优雅重构: Allocation Stall 的触发机制与调优规约**

ZGC 的并发整理速度虽然极快, 但终究受到 CPU 物理算力和带宽的约束。当业务线程产生对象的速度**物理超越** ZGC 并发清理的速度时, 可用堆空间会被迅速耗尽, ZGC 此时会触发最严厉的惩罚机制: 

**`Allocation Stall`(内存分配暂停)**

发生 Allocation Stall 时, ZGC 会强行让**疯狂 `new` 对象的业务线程原地停下**, 让这些本该干业务的线程**临时转职, 帮助 GC 一起回收内存**, 直到腾出足够的可用空间为止。这个过程对业务的伤害比预期的 STW 更难以接受——它持续时间不可控、影响的是真实的业务请求处理线程。

```java
// ✅ 标准调优参数重构规约: 对抗 ZGC Allocation Stall

// 策略一: 扩容堆空间, 拉大 GC 速度与分配速度之间的安全缓冲区
// -Xmx32g                           // 给 ZGC 更大的作战空间, 延迟 Stall 触发时机

// 策略二: 提前触发 GC, 不要等到堆快满了才开始清理
// -XX:ZAllocationSpikeTolerance=5   // 提高洪峰容忍系数(默认 2), 提前感知分配加速信号
// -XX:ZCollectionInterval=1         // 最大 GC 间隔不超过 1 秒, 确保 GC 保持活跃节奏

// 策略三(Java 21): 开启分代 ZGC, 让年轻代短命对象被更频繁、更廉价地回收
// -XX:+ZGenerational                // 短命对象不再堆积老年代, 从源头降低 GC 压力

// 策略四: 监控 Allocation Stall 是否发生(GC 日志关键字)
// 在 gc.log 中搜索以下关键字: 
// "Allocation Stall"  -> 发生了分配暂停, 业务线程被拉去干 GC 的活
// "Out Of Memory"     -> 内存彻底耗尽, 堆扩容或优化刻不容缓
```

**Allocation Stall 触发时的 GC 日志特征: **

```
[14.235s][warning][gc] Allocation Stall (TestThread-42) 238.456ms
[14.474s][info   ][gc] GC(31) Garbage Collection (Allocation Stall)
```

日志中的 `238.456ms` 就是某条业务线程被 Allocation Stall 硬生生卡住了 238 毫秒——这对于一个 P99 延迟目标 50ms 的在线系统而言, 是彻头彻尾的灾难。

**结论: **

ZGC 消灭的是**因 GC 算法本身引起的长时间 STW 停顿**, 它无法消灭**因内存物理空间耗尽引起的分配等待**。再快的垃圾回收器, 也无法违抗内存总量有限这一物理铁律。正确的调优思路是: 给 ZGC 充足的堆空间(`-Xmx`)+ 提前触发回收(`ZAllocationSpikeTolerance`)+ Java 21 分代 ZGC 增强, 从根本上把 Allocation Stall 发生的概率压到最低。

---

> **后记: **
>
> 读完这篇文章, 你应该已经建立起一条完整的 GC 认知链路: 从最底层的**生死判定(可达性分析)** → 三大基础**清理法术的物理代价** → 五大工业收集器的**触发时机与博弈真相** → 亲手**编写代码触发 Minor GC 与晋升** → 并发标记的**面试高频误区攻破**。
>
> GC 调优从来不是玄学, 每一次 STW、每一行 GC 日志背后, 都是本文描述的这些物理机制在精确运作。下一篇, 我们将带着 GC 日志解读与线上调参实战, 把理论彻底落地。
