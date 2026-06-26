# Java 并发狂飙: 线程元神、synchronized 锁升级全幕剧与 JMM 底层防线指南

> **Java Concurrency Vol.1: Thread Genesis, Monitor Lock Inflation & JMM Defense**
>
> 基于 **JDK 21 LTS** | 面向并发初学者的底层全景拆解

---

## 写在前面: 为什么你必须认真对待并发?

许多初学者第一次写出多线程程序, 看到它正常运行, 就以为自己掌握了并发. 但真正的并发危机往往深藏在 CPU 的高速缓存、JVM 的对象头、以及操作系统的调度队列里, 无声无息地等待某一个流量洪峰的到来, 然后在你最不期待的时刻彻底引爆.

本文不堆砌概念, 不贩卖焦虑. 我们将像外科医生一样, 用最精准的手术刀切开 JVM 的内存结构, 亲眼目睹一把锁是如何从一粒轻盈的偏向锁, 一步步膨胀成一头沉重的操作系统级监视器怪兽的. 我们还将穿越到 CPU 的硬件层, 亲手触摸 `volatile` 的内存屏障究竟在汇编层面筑起了一道怎样的物理高墙.

准备好了吗? 让我们出发.

---

## 1. 物理时空的分工: 彻底分清进程 (Process) 与线程 (Thread) 的物理界限

### 1.1 什么是进程: 操作系统的独立封地

想象一下, 你的电脑操作系统是一片广阔的土地, 这片土地上有无数块被围墙圈起来的独立庄园. **进程 (Process)** 就是这样的庄园 —— 它是操作系统分配资源 (尤其是内存空间) 的最小独立单位.

你现在打开的每一个软件, 都是一个独立运行的进程:

- IntelliJ IDEA 是一个进程
- 你的 Chrome 浏览器是另一个进程
- 你的 Java 应用程序运行时也是一个独立的进程

这些庄园之间拥有各自独立的物理内存空间, 彼此之间有坚不可摧的围墙隔离, 老死不相往来. **一个进程崩溃绝对不会直接污染另一个进程的内存**, 这是操作系统在硬件层面提供的最基础的安全隔离保障.

当你的 Java 程序抛出 `OutOfMemoryError` 崩溃退出时, 隔壁正在运行的 Chrome 浏览器丝毫感觉不到 —— 这就是进程隔离的物理价值所在.

### 1.2 什么是线程: 进程内部的冲锋死士

如果说进程是庄园, 那么**线程 (Thread)** 就是庄园里的工人. 线程是 CPU 调度和执行任务的最小基本单位.

一个进程内部可以同时包含多个线程, 它们拥有以下物理特征:

- **共享堆内存 (Heap)**: 所有线程共用同一块堆空间, 对象就存在这里. 这是多线程协作的基础, 也是数据竞争问题的根源.
- **独享栈内存 (Stack)**: 每个线程都有自己私有的栈空间, 用于存放方法的局部变量、调用帧. 线程的栈内存彼此完全隔离.
- **独享程序计数器 (PC Register)**: 每个线程都有自己的程序计数器, 记录当前线程执行到了哪一行字节码指令, 以便 CPU 在线程切换后能准确恢复执行现场.

用一个最接地气的物理比喻来理解: 多线程就像一个大型工厂 (进程) 里, 同时开动了多条流水线 (线程). 所有流水线共享同一个物料仓库 (堆内存), 但每条流水线有自己独立的操作台 (栈内存). 大家协作分工, 让整个工厂的生产效率 (吞吐量) 远超单条流水线单打独斗的模式.

但共享仓库带来了一个致命问题: 如果两条流水线同时伸手去抢同一块材料, 就会发生数据竞争 —— 并发编程的所有故事, 都从这个"共享"开始.

---

## 2. 兵器库的总装: 掌握 Java 线程创建的两大正统流派与 start() 物理内幕

### 2.1 现代正统的解耦流: 实现 `Runnable` 接口

Java 创建线程有两种基础流派. 先来看**古老但有致命软肋的 `extends Thread` 流派**:

```java
// 古老流派: 强耦合, 有单继承尴尬
class MyTask extends Thread {
    @Override
    public void run() {
        System.out.println("任务执行: " + Thread.currentThread().getName());
    }
}
```

这种写法的致命软肋在于 Java 是单继承语言. 一旦你的类继承了 `Thread`, 它就永远无法再继承其他业务父类. 在工业代码中, 这几乎是不可接受的设计约束.

**现代正统流派: `implements Runnable` 接口解耦**. 它将"任务本身"与"线程的肉身载体"彻底分离:

```java
// 现代正统: 任务与线程载体彻底解耦
class PrintTask implements Runnable {
    @Override
    public void run() {
        System.out.println("任务执行: " + Thread.currentThread().getName());
    }
}

public class ThreadDemo {
    public static void main(String[] args) {
        Runnable task = new PrintTask();
        // Thread 负责提供"执行轨道", Runnable 负责定义"要执行的内容"
        Thread t = new Thread(task, "worker-1");
        t.start();
    }
}
```

这种解耦设计让 `PrintTask` 可以自由继承任何业务父类, 同一个 `task` 实例还可以被提交给线程池 (如 `ExecutorService`) 去执行 —— 这才是工业级代码该有的样子.

> **现代补充**: **JDK 8** 起, 由于 `Runnable` 是函数式接口 (`@FunctionalInterface`), 可以直接用 Lambda 表达式替代匿名内部类:
> ```java
> // Lambda 简写 (Java 8 正式标准化)
> Thread t = new Thread(() -> System.out.println("Lambda 线程任务"), "worker-lambda");
> t.start();
> ```

### 2.2 start() 方法的物理内幕与 run() 的降维打击

这是初学者最容易踩的第一个深坑. 请把这句话刻进脑子: **永远不要直接调用 `.run()` 方法来启动一个线程.**

来看这段危险的代码:

```java
Thread t = new Thread(() -> {
    System.out.println("执行线程: " + Thread.currentThread().getName());
});

// 危险! 直接调用 run()
t.run();
// 输出: 执行线程: main  ← 你看, 还是主线程在执行! 没有任何并发发生!
```

直接调用 `.run()` 本质上就是在当前线程 (通常是 `main` 线程) 里做了一次普通的方法调用. JVM 没有任何感知, 操作系统也完全没有参与, 程序里只有一条执行轨道在运行.

**只有调用 `.start()` 才能真正开启一条新线程.** 它背后的物理链路如下:

```
t.start()
    └─► Java 层: 修改线程状态为 RUNNABLE, 检查是否重复启动
        └─► JVM 层: 调用 native 方法 start0()
            └─► OS 内核层: 系统调用 pthread_create() (Linux) / CreateThread() (Windows)
                └─► 物理层: 操作系统在内核空间为这条新线程分配独立的栈内存和调度上下文
                    └─► CPU 调度器: 在某个未来时刻将这条线程的 PC 值装载到 CPU 寄存器, 开始执行
```

`.start()` 调用了一个被 `native` 关键字修饰的本地方法, 它穿越了 JVM 虚拟机的边界, 向操作系统内核发出了一道物理指令: **"给我劈开一条全新的、真实的 CPU 执行轨道."** 这才是真正意义上的并发.

---

## 3. 【核心技术炸弹】synchronized 的底层全景剧: 从无锁到重量级锁的无情膨胀

`synchronized` 是 Java 并发编程中最基础也最深刻的关键字. 绝大多数初学者只知道它"能加锁", 却对它底层的锁膨胀全过程一无所知. 这一章, 我们要彻底改变这一现状.

### 3.1 锁在内存里的藏身之处: 对象头 `Mark Word` 结构拆解

Java 堆内存里的每一个对象, 其内存布局都由两部分组成:

```
┌─────────────────────────────────────────────────────────────┐
│                       Java Object                           │
├────────────────────────┬────────────────────────────────────┤
│    Object Header       │         Instance Data              │
│  ┌──────────────────┐  │  (对象的实际字段数据, 如 int、String) │
│  │  Mark Word (64位) │  │                                    │
│  ├──────────────────┤  │                                    │
│  │  Klass Pointer   │  │                                    │
│  └──────────────────┘  │                                    │
└────────────────────────┴────────────────────────────────────┘
```

关键在于 **`Mark Word`** 这 64 位 (在 64 位 JVM 上) 的空间. 它是一张**动态的信息契约**, 根据对象当前的锁状态, 这 64 位会被复用来存放完全不同的信息:

| 锁状态 | Mark Word 主要内容 | 最后 3 位标志位 |
|--------|-------------------|----------------|
| **无锁 (Unlocked)** | 对象哈希码 (HashCode) + 分代年龄 | `001` |
| **偏向锁 (Biased Lock)** | 持有偏向的线程 ID + Epoch + 分代年龄 | `101` |
| **轻量级锁 (Lightweight Lock)** | 指向线程栈中 Lock Record 的指针 | `00` |
| **重量级锁 (Heavyweight Lock)** | 指向操作系统 Monitor 对象的指针 | `10` |
| **GC 标记** | (空) | `11` |

这张表是理解 `synchronized` 锁升级全过程的根基. 每一次锁状态的变化, 本质上就是这 64 位 Mark Word 被原子性地改写了一次.

> **关键提示**: 在 **JDK 15** 中, JVM 默认**禁用了偏向锁** (`-XX:-UseBiasedLocking`), 并在 **JDK 18** 中彻底废弃了偏向锁相关 JVM 参数. 这是因为现代多核高并发场景下, 维护偏向锁的撤销 (Revocation) 开销反而得不偿失. 在 **JDK 21 LTS** 中, 偏向锁机制已被完全移除. 但理解偏向锁的设计思路, 对于读懂遗留系统代码和理解锁的演进历史至关重要, 本文仍会完整讲解其设计原理.

### 3.2 锁升级的四幕大剧全物理过程

现在, 让我们像翻动一本动画翻页书一样, 亲眼目睹一把锁从诞生到最终重量化的完整史诗.

**第一幕: 无锁状态 (001) —— 世界一片祥和**

一个对象刚刚被 `new` 出来时, 它的 Mark Word 里安静地躺着自己的哈希码和 GC 分代年龄信息. 此时没有任何线程持有这个对象的锁, 世界一片太平. 标志位是 `001`.

**第二幕: 偏向锁状态 (101) —— 极度偏心的快速通道**

场景: 你的 `synchronized` 代码块在现实业务中, 往往大多数时候只被**同一个线程**反复进入. 比如单线程循环处理任务的场景.

JVM 为这种场景设计了偏向锁这把"快速通道". 当线程 A **第一次**进入 `synchronized` 代码块时, JVM 做了如下动作:

```
1. 用一条 CAS 指令 (Compare And Swap) 将 线程 A 的 Thread ID 原子性地写入对象的 Mark Word
2. 同时将标志位从 001 改为 101
3. 以后线程 A 每次再进入这个 synchronized 代码块:
   - 只需检查: Mark Word 里的 Thread ID == 自己的 Thread ID ?
   - 如果是, 直接通行! 无需任何 CAS, 无需任何操作系统调用, 开销几乎为零.
```

这就是"偏向"的含义 —— JVM 把这把锁, 偏心地"送"给了第一个抢到它的线程, 并说: "以后你来了, 直接进, 不用敲门."

**第三幕: 轻量级锁 / 自旋锁状态 (00) —— 偏心的代价, 线程的角力**

场景: 偏向锁的平静被打破了! 线程 B 也来争抢这把锁了.

JVM 检测到竞争发生后, 会触发**偏向锁撤销 (Revocation)** 流程. 这个过程需要在一个叫做 **"安全点 (Safe Point)"** 的时机暂停持有偏向锁的线程才能完成, 有一定开销. 撤销完成后, 锁升级为**轻量级锁**:

```
1. JVM 在争抢线程 (假设是线程 B) 的私有栈帧中, 分配一块叫 Lock Record 的空间
2. 将对象当前的 Mark Word 复制一份到这个 Lock Record 里 (称为 Displaced Mark Word)
3. 线程 B 尝试用 CAS 将对象 Mark Word 替换为指向自己 Lock Record 的指针
4. CAS 成功 → 线程 B 获得轻量级锁, 标志位变为 00
5. CAS 失败 → 说明还有其他线程在竞争
```

此时, 如果线程 A 还持有锁而线程 B 没抢到, 线程 B **不会立刻阻塞** (那样太耗资源了). 它会进入**自旋 (Spin)** 状态 —— 不停地执行 CAS 重试循环, 就像一个不肯排队的人在锁门前原地踏步打转, 期待锁的持有者很快就会出来释放锁.

自旋完全在用户态 (JVM 内存) 里执行, 不需要陷入操作系统内核, 因此开销极低. **JDK 6** 起引入的**自适应自旋 (Adaptive Spinning)** 让 JVM 能根据历史成功率动态调整自旋次数 —— 这是 **JDK 6 正式标准化**的特性.

**第四幕: 重量级锁状态 (10) —— 操作系统出手, 线程强制入狱**

场景: 自旋是有极限的. 当自旋超过阈值 (JVM 自适应控制), 或者同时有大量线程疯狂竞争同一把锁时, JVM 会意识到继续让线程原地打转只会白白耗尽 CPU 算力.

此时, 锁被**升级为重量级锁**:

```
1. JVM 向操作系统申请一个 Monitor (监视器) 对象
2. 将 Monitor 对象的物理地址指针写入对象的 Mark Word, 标志位变为 10
3. 所有抢不到锁的线程被操作系统剥夺执行权, 打入 Monitor 的 EntryList (入口等待队列)
4. 这些线程进入 BLOCKED 状态, 由操作系统调度器管理, CPU 不再为它们分配时间片
5. 当锁持有者释放锁时, 操作系统从 EntryList 中选取一个线程将其唤醒, 重新参与锁竞争
```

这一升级的代价是昂贵的: 线程的阻塞与唤醒需要**从用户态切换到内核态**, 这是一次涉及 CPU 上下文保存与恢复的重量级操作, 耗时可能高达数微秒乃至数十微秒. 这就是为什么高并发系统要尽一切可能减少重量级锁的使用.

**锁升级全过程总览**:

```
对象初始化
    │
    ▼
[无锁状态 001]
    │
    │ 第一个线程进入 synchronized
    ▼
[偏向锁状态 101]  ← Thread ID 写入 Mark Word, 同一线程重入零开销
    │
    │ 第二个线程出现竞争
    ▼
[轻量级锁状态 00] ← CAS 自旋抢锁, 不阻塞, 用户态完成
    │
    │ 自旋次数超限 / 竞争线程数过多
    ▼
[重量级锁状态 10] ← Monitor 对象出场, 线程强制 BLOCKED 入队
```

> **特别说明 (JDK 21 视角)**: 在 **JDK 21 LTS** 的虚拟线程 (`Virtual Thread`) 特性下 (该特性在 **JDK 19** 以 Preview 形式首次提出, 在 **JDK 21** 正式标准化), 平台线程 (Platform Thread) 阻塞在重量级锁时的开销被进一步关注. 虚拟线程在遇到 `synchronized` 时依然会 pin 住平台线程, 这是 JDK 21 的已知限制之一, 后续版本 (JDK 24+) 正在持续改进.

---

## 4. 灵魂纽带的呼唤: wait() 与 notify() 的底层条件等待队列

### 4.1 为什么要配合 synchronized 使用 wait/notify

`wait()` 和 `notify()` 是定义在 `Object` 类上的方法. 许多初学者看到它们在 `Object` 上定义会感到困惑: "为什么不放在 `Thread` 类里?"

答案就藏在 Monitor 里. **`wait()` 和 `notify()` 的操作对象是锁 (Monitor), 而不是线程.** 每一把锁 (每一个 Java 对象的 Monitor) 都维护着自己的等待队列. 因此这两个方法自然应该挂载在 `Object` 上, 而不是 `Thread` 上.

**物理规约 —— 使用前必须持有 Monitor**: 如果你直接在没有 `synchronized` 保护的地方调用 `obj.wait()`, JVM 会立刻抛出 `IllegalMonitorStateException`, 因为调用线程根本没有持有这个对象的 Monitor, 它没有资格对这个 Monitor 的等待队列进行任何操作.

```java
Object obj = new Object();
// 危险! 直接调用 wait(), 必然爆炸
obj.wait(); // 抛出: java.lang.IllegalMonitorStateException
```

### 4.2 等待队列 (WaitSet) 与同步队列 (EntryList) 的交接内幕

一个 Monitor 对象在内部维护着两个独立的队列, 它们分工明确:

```
                     ┌───────────────────────────────┐
                     │         Monitor                │
                     │                                │
  抢锁失败           │  ┌───────────────────────────┐ │
  线程 B, C, D ───► │  │  EntryList (入口等待队列)  │ │
                     │  │  B → C → D → ...          │ │
                     │  └───────────────────────────┘ │
                     │                                │
                     │  ┌───────────────────────────┐ │
  wait() 后的        │  │  WaitSet (条件等待队列)    │ │
  线程 A         ───►│  │  A → ...                  │ │
                     │  └───────────────────────────┘ │
                     │                                │
                     │  ┌───────────────────────────┐ │
                     │  │  Owner (当前持锁线程)      │ │
                     │  │  [线程 X 正在执行中]       │ │
                     │  └───────────────────────────┘ │
                     └───────────────────────────────┘
```

用一个最形象的生产者-消费者场景来讲透这整个流程:

**完整的舞台剧剧本**:

```
场景: 一个共享缓冲区, 消费者线程 A 去取货, 但缓冲区是空的.

步骤 1: 消费者线程 A 与生产者线程 B 同时争抢 Monitor.
        A 抢到了 (成为 Owner), B 失败进入 EntryList 阻塞等待.

步骤 2: A 进入 synchronized 代码块, 发现缓冲区为空, 无法消费.
        A 调用 obj.wait():
          - A 主动释放 Monitor 所有权
          - A 从 Owner 位置被移入 WaitSet, 进入 WAITING 状态 (深度睡眠)

步骤 3: Monitor 空出来了! EntryList 里的线程 B 被唤醒, 获得 Monitor.
        B 开始生产, 向缓冲区放入一条数据.

步骤 4: B 生产完毕, 调用 obj.notify() (或 notifyAll()):
          - 从 WaitSet 里随机捞出一个线程 (就是线程 A), 将其移入 EntryList
          - 注意: 此时 A 还没有拿到锁! 它只是从死囚岛 WaitSet 被转移到排队队列 EntryList

步骤 5: B 执行完 synchronized 块, 释放 Monitor.
        A 从 EntryList 重新竞争 Monitor, 获得后继续从 wait() 返回处向下执行.
```

这就是为什么工业代码中, `wait()` 必须放在 `while` 循环里而不是 `if` 里:

```java
synchronized (lock) {
    // 必须用 while 而非 if! 因为 wait 返回后条件可能仍不满足 (虚假唤醒问题)
    while (buffer.isEmpty()) {
        lock.wait();
    }
    // 安全地消费
    process(buffer.poll());
}
```

---

## 5. 硬件层面的最高防线: volatile、JMM (Java 内存模型) 与 happens-before

### 5.1 现代 CPU 缓存导致的"可见性幻觉"

我们先来理解一个让无数初学者困惑的物理现象.

现代 CPU 的主频动辄 3GHz 以上, 而主内存 (RAM) 的访问延迟相比之下极为缓慢 (约 100 纳秒级别). 为了弥补这个速度鸿沟, 每个 CPU 核心都配备了多级高速缓存 (L1/L2/L3 Cache):

```
        CPU 核心 1                    CPU 核心 2
   ┌─────────────────┐           ┌─────────────────┐
   │   线程 A         │           │   线程 B         │
   │                 │           │                 │
   │  L1 Cache       │           │  L1 Cache       │
   │  flag = true ✓  │           │  flag = false ✗ │  ← 还没同步!
   └────────┬────────┘           └────────┬────────┘
            │                             │
            └──────────┬──────────────────┘
                       │
               ┌───────▼────────┐
               │   主内存 (RAM)  │
               │   flag = false  │  ← 线程 A 的修改还没刷回!
               └────────────────┘
```

**可见性问题**就这样产生了: 线程 A 在核心 1 上将 `flag` 改为 `true`, 但这个修改可能只停留在核心 1 的 L1 Cache 里. 在核心 2 上运行的线程 B 读取 `flag` 时, 得到的依然是主内存里的旧值 `false`. 线程 B 因此陷入了一个基于"幻觉数据"的死循环.

这不是 Java 的 Bug, 这是现代多核 CPU 硬件架构的必然产物.

### 5.2 Java 内存模型 (JMM) 的三大幽灵与 volatile 铁闸

**Java 内存模型 (JMM, Java Memory Model)** 是 Java 语言规范对多线程内存行为的抽象定义. 它将每个线程看作拥有一块私有的"工作内存 (Working Memory)", 主内存是所有线程共享的公共区域.

JMM 定义了三大并发问题的根源:

- **原子性 (Atomicity)**: 一个操作要么完整执行, 要么根本不执行. `i++` 在底层是"读-改-写"三步, 本身不是原子的.
- **可见性 (Visibility)**: 一个线程对共享变量的修改, 何时对其他线程可见.
- **有序性 (Ordering)**: 程序指令的实际执行顺序, 在编译器优化和 CPU 乱序执行的影响下, 可能与代码书写顺序不同.

**`volatile` 关键字精确解决了后两个问题 (可见性 + 有序性)**:

**铁律一: 强制刷回主内存, 保证可见性**

当一个变量被 `volatile` 修饰后, 只要任何一个线程写入了这个变量, JVM 会触发硬件层的 **缓存一致性协议 (如 Intel 的 MESI 协议)**:

```
线程 A 写入 volatile flag = true
    │
    ▼
JVM 生成 lock 前缀汇编指令
    │
    ├─► 将 flag 的新值从 CPU 缓存立即写回主内存
    │
    └─► 通过缓存一致性协议, 使其他所有 CPU 核心中关于 flag 的缓存行 (Cache Line) 失效
            │
            ▼
        其他核心下次读取 flag, 发现本地缓存失效, 强制从主内存重新加载最新值
```

**铁律二: 插入内存屏障, 禁止指令重排序, 保证有序性**

`volatile` 写操作之前会插入 **StoreStore 屏障** (禁止前面的写与 volatile 写乱序), 之后插入 **StoreLoad 屏障** (禁止 volatile 写与后续读乱序). `volatile` 读操作之后会插入 **LoadLoad 屏障**和 **LoadStore 屏障**.

在 x86 架构上, StoreLoad 屏障对应汇编层的 `mfence` 指令或 `lock addl $0x0, (%rsp)` 指令, 它是一道不可逾越的物理高墙, 强行将屏障两侧的内存操作隔开, 让 CPU 无法将屏障前后的指令乱序执行.

`volatile` 最经典的工业应用场景是**双重检查锁 (Double-Checked Locking) 单例模式**:

```java
public class Singleton {
    // volatile 是此处正确性的核心保障
    // 没有它, instance = new Singleton() 的三步操作可能被重排序
    // 导致其他线程拿到一个"已分配内存但未初始化"的半成品对象
    private static volatile Singleton instance;

    public static Singleton getInstance() {
        if (instance == null) {
            synchronized (Singleton.class) {
                if (instance == null) {
                    instance = new Singleton();
                }
            }
        }
        return instance;
    }
}
```

### 5.3 happens-before 规则的保姆级降维解读

**happens-before** 是 JMM 给全天下 Java 程序员签下的一份"确定性因果协议". 它用一套规则来承诺: 在哪些情况下, 操作 A 对内存的所有修改, 操作 B 一定能看到.

你不需要死背枯燥的八大原则. 用最直白的语言理解最核心的几条:

**规则一: 程序顺序规则**
在同一条线程里, 按照代码书写顺序, 前面的操作 happens-before 后面的操作. (废话? 但这是一切推导的基础.)

**规则二: volatile 变量规则**
对一个 `volatile` 变量的写操作, happens-before 任何后续对这个变量的读操作. 换句话说: 只要操作 A 是对 volatile 变量的写, 操作 B 是对它的读, 那么 A 产生的所有内存变化, 对 B 来说百分之百可见.

**规则三: Monitor 锁规则**
对一个锁的解锁 (unlock), happens-before 任何后续对这个锁的加锁 (lock). 这就是 `synchronized` 能保证可见性的底层依据: 线程 A 在 `synchronized` 块里的所有写操作, 在 A 退出时全部刷回主内存; 线程 B 拿到同一把锁进入时, 能看到 A 写入的所有数据.

**规则四: 线程启动规则**
主线程调用 `t.start()` 之前的所有操作, happens-before 线程 t 中的任何操作. 也就是说, 在 `start()` 之前准备好的所有数据, 新线程都能正确看到.

这几条规则构成了并发编程中"谁能看到谁"的完整因果图谱. 每当你在多线程代码里感到困惑时, 回来对照这几条规则, 就能找到答案.

---

## 6. 实战落地: 编写一个最基础简单的线程同步与可见性观测项目

### 6.1 编写 Main 方法综合测试类

我们将通过一个完整的可运行程序, 亲眼见证 `volatile` 的威力. 整个工程由一个主类完成.

### 6.2 编写 volatile 熔断死循环的闭环实验

**第一步: 不加 volatile 的危险版本**

```java
public class LockAndJmmApplication {

    // 没有 volatile 修饰: 线程 A 对这个变量的修改, 线程 B 可能永远看不到
    static boolean running = true;

    public static void main(String[] args) throws InterruptedException {

        // 线程 A: 疯狂轮询 running 标志位
        Thread workerThread = new Thread(() -> {
            System.out.println("[线程 A] 开始运行, 等待熔断信号...");
            while (running) {
                // 工作中, 什么都不做, 但 CPU 被死死占用
            }
            // 没有 volatile, 这行代码大概率永远不会被执行到
            System.out.println("[线程 A] 检测到熔断信号, 安全退出.");
        }, "worker-thread");

        workerThread.start();

        // 主线程休眠 1 秒, 模拟某个时刻发出停止指令
        Thread.sleep(1000);

        System.out.println("[主线程] 发出熔断信号: running = false");
        running = false;

        // 等待线程 A 结束, 最多等 3 秒
        workerThread.join(3000);

        if (workerThread.isAlive()) {
            System.out.println("[主线程] 线程 A 3 秒内没有停下来! 可见性问题确认.");
        }
    }
}
```

**预期输出 (没有 volatile 时)**:
```
[线程 A] 开始运行, 等待熔断信号...
[主线程] 发出熔断信号: running = false
[主线程] 线程 A 3 秒内没有停下来! 可见性问题确认.
```

线程 A 死循环了! 它的 CPU 核心里缓存的 `running` 始终是 `true`, 完全没有感知到主线程在主内存里做出的修改.

**第二步: 加上 volatile, 见证瞬间熔断**

只需改动一个单词:

```java
public class LockAndJmmApplication {

    // 加上 volatile: 打通 CPU 缓存一致性通道
    static volatile boolean running = true;

    public static void main(String[] args) throws InterruptedException {

        Thread workerThread = new Thread(() -> {
            System.out.println("[线程 A] 开始运行, 等待熔断信号...");
            while (running) {
                // 每次循环都会从主内存重新读取 running 的最新值
            }
            System.out.println("[线程 A] 检测到熔断信号, 安全退出.");
        }, "worker-thread");

        workerThread.start();

        Thread.sleep(1000);

        System.out.println("[主线程] 发出熔断信号: running = false");
        running = false;

        workerThread.join(3000);

        if (!workerThread.isAlive()) {
            System.out.println("[主线程] 线程 A 已在 1 秒内感知并优雅退出. volatile 生效!");
        }
    }
}
```

### 6.3 控制台打印结果与底层原理解读

**加上 volatile 后的预期输出**:

```
[线程 A] 开始运行, 等待熔断信号...
[主线程] 发出熔断信号: running = false
[线程 A] 检测到熔断信号, 安全退出.
[主线程] 线程 A 已在 1 秒内感知并优雅退出. volatile 生效!
```

**底层发生了什么?** 当主线程执行 `running = false` 时:

```
主线程 (CPU 核心 N) 写入 running = false
    │
    ▼
JVM 在该赋值语句的汇编码中插入 lock 前缀指令 (内存屏障)
    │
    ├─► 强制将 CPU 核心 N 的缓存中 running 的新值写回主内存
    │
    └─► 通过 MESI 缓存一致性协议, 向所有其他 CPU 核心广播:
            "running 所在的 Cache Line 已经失效, 你们的缓存是脏的!"
                │
                ▼
        线程 A 所在的 CPU 核心收到失效信号
        下一次 while(running) 循环读取时, 发现本地缓存失效
        强制去主内存重新加载: running = false
        循环条件为假, 线程 A 优雅退出
```

这就是 `volatile` 内存屏障在硬件层面真实发生的故事. 短短一个关键字, 背后是 CPU 缓存一致性协议的整套物理联动机制.

---

## 7. 附录: 乱加锁与重排序的三大并发底层生产翻车 CR

### 7.1 无视可见性: 后台线程死循环把 CPU 打满到 100%

**翻车代码: 未加 volatile 的标志位控制**

```java
// ❌ 翻车代码: 线上部署后后台线程死循环, CPU 飙升 100%
public class BrokenStopFlag {

    // 致命: 没有 volatile, 后台线程可能永远看不到主线程的修改
    private boolean stopFlag = false;

    public void startWorker() {
        new Thread(() -> {
            while (!stopFlag) {
                doWork();
            }
            // 这行永远不会被执行
            System.out.println("后台线程已停止.");
        }).start();
    }

    public void stop() {
        stopFlag = true; // 这个修改可能永远停留在发起线程的 CPU 缓存里
    }
}
```

**优雅重构: 挂载 volatile, 打通缓存一致性通道**

```java
// ✅ 重构: volatile 保证可见性, 后台线程必然在下一次循环感知停止信号
public class SafeStopFlag {

    // volatile 是此处正确性的唯一保障
    private volatile boolean stopFlag = false;

    public void startWorker() {
        new Thread(() -> {
            while (!stopFlag) {
                doWork();
            }
            System.out.println("后台线程已感知信号, 安全退出.");
        }).start();
    }

    public void stop() {
        // volatile 写: JVM 插入内存屏障, 强制刷回主内存并使其他核心缓存失效
        stopFlag = true;
    }
}
```

### 7.2 锁错对象: synchronized 直接变成毫无意义的空气自旋

**翻车代码: 每次都 new 一个全新的锁对象**

```java
// ❌ 翻车代码: 锁的是 "空气", 并发安全毫无保障
public class BrokenCounter {

    private int count = 0;

    public void increment() {
        // 每次进入方法都创建一个全新的 Object 实例
        // 每个线程拿到的是不同的锁对象, 彼此根本没有竞争关系
        // synchronized 升级的 Monitor, 是独属于这个临时对象的 Monitor
        // 这个临时对象用完就被 GC, 锁也随之消亡, 完全没有保护作用
        synchronized (new Object()) {
            count++;
        }
    }
}
```

**根本原因**: `synchronized` 保护的是对同一把锁对象的互斥访问. 如果每次都 `new Object()`, 每个线程持有的都是一把不同的独立锁, 它们之间根本不存在互斥, 相当于每个线程都在独立地对一把从不冲突的锁进行"升级", 最终的 `count++` 操作没有得到任何并发保护.

**优雅重构: 锁定全局唯一的 final 静态常量**

```java
// ✅ 重构: 所有线程竞争同一把全局唯一的锁对象, synchronized 才真正生效
public class SafeCounter {

    // final 防止引用被意外替换, static 确保全局唯一
    private static final Object LOCK = new Object();

    private int count = 0;

    public void increment() {
        // 所有调用此方法的线程, 争夺的是同一个 LOCK 对象的 Monitor
        // 锁升级路径才会真实发生, 互斥保护才真正有效
        synchronized (LOCK) {
            count++;
        }
    }
}
```

### 7.3 忘记 wait 前置契约: 运行时疯狂弹栈 IllegalMonitorStateException

**翻车代码: 直接裸调 wait(), 运行就崩**

```java
// ❌ 翻车代码: 直接裸调 wait(), 线上一运行立即崩溃
public class BrokenWaitUsage {

    private final Object condition = new Object();
    private boolean dataReady = false;

    public void consumer() {
        try {
            if (!dataReady) {
                // 致命: 当前线程没有持有 condition 的 Monitor
                // JVM 直接抛出: java.lang.IllegalMonitorStateException
                condition.wait();
            }
            processData();
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
```

**优雅重构: 将 wait/notify 完整套入 synchronized 铁闸门内**

```java
// ✅ 重构: 严格遵守 wait/notify 的物理规约
public class SafeWaitUsage {

    private final Object condition = new Object();
    private boolean dataReady = false;

    public void consumer() throws InterruptedException {
        // 第一步: 必须先进入 synchronized 块, 夺取 condition 对象的 Monitor 所有权
        synchronized (condition) {
            // 第二步: 用 while 而非 if, 防止虚假唤醒 (Spurious Wakeup) 导致的逻辑错误
            while (!dataReady) {
                // 此时当前线程持有 Monitor, 可以合法地调用 wait()
                // wait() 会自动释放 Monitor 并将线程送入 WaitSet
                condition.wait();
                // 被 notify() 唤醒后, 从这里继续, 重新检查循环条件
            }
            processData();
        }
    }

    public void producer() throws InterruptedException {
        // 同样必须在 synchronized 块内调用 notify
        synchronized (condition) {
            produceData();
            dataReady = true;
            // 从 WaitSet 中唤醒一个等待线程, 将其转移到 EntryList
            condition.notifyAll();
        }
    }
}
```

---

## 总结: 你刚刚触摸到的底层地基

恭喜你完成了 Java 并发最硬核一章的旅程. 让我们用一张知识坐标图来巩固你刚刚建立的每一块底层基石:

| 核心概念 | 物理本质 | 保护目标 | 关键限制 |
|----------|----------|----------|----------|
| **进程 / 线程** | OS 资源封地 / CPU 执行轨道 | 隔离 / 并发 | 线程共享堆, 竞争由此而生 |
| **Mark Word** | 对象头 64 位动态契约 | 锁状态记录 | 随锁升级被原子改写 |
| **偏向锁** | Thread ID 写入 Mark Word | 单线程重入零开销 | JDK 15 禁用, JDK 21 移除 |
| **轻量级锁** | CAS + Lock Record 用户态自旋 | 短暂竞争低开销 | 自旋过度触发升级 |
| **重量级锁** | OS Monitor + EntryList/WaitSet | 强竞争线程阻塞 | 用户态/内核态切换代价昂贵 |
| **volatile** | 内存屏障 + 缓存一致性协议 | 可见性 + 有序性 | 不保证原子性 (如 i++) |
| **happens-before** | JMM 因果约束协议 | 跨线程可见性保证 | 不直接等于"时序先后" |
| **wait / notify** | Monitor WaitSet 条件队列 | 线程间条件协作 | 必须在 synchronized 内使用 |
