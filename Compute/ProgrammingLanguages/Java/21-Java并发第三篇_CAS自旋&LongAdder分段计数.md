# Java 并发狂飙: CAS 自旋锁肉搏战与 LongAdder 分段计数全景指南
## (Java Concurrency Vol.3: CAS Spin Lock & LongAdder Striped Counter Inside)

> **适用规范**: JDK 21 LTS | **前置章节**: 线程池七大参数与 ForkJoinPool

---

## 1. 锁的阿喀琉斯之踵: 为什么 `synchronized` 在高并发计数场景是一把杀鸡用牛刀

### 1.1 一个简单的计数器, 为什么会让服务器崩溃

想象一个电商平台的秒杀系统, 后台需要一个全局计数器精确统计已售出的商品数量. 最直觉的写法是声明一个 `int count`, 每卖出一件就执行 `count++`. 但稍有并发经验的人都知道, `count++` 这个操作看起来是一行代码, 底层实际上由三条指令组成: **读取 (Read)**, **加一 (Increment)**, **写回 (Write Back)**. 这三步中间任何一个时间缝隙, 都可能被另一条线程插进来, 导致两个线程都读到了同一个旧值, 各自加一后写回, 实际效果却只加了一次. 这就是经典的**丢失更新 (Lost Update)** 并发灾难.

面对这个问题, 第一个念头往往是: "给它加锁不就行了?" 于是 `synchronized` 登场. 它确实能彻底消灭数据竞争, 但代价极为惨烈: `synchronized` 的本质是**悲观锁 (Pessimistic Lock)**, 它默认认为"只要我一不看着, 别人就一定会来捣乱." 因此它做的事情是, 在操作之前把整栋楼的大门直接焊死, 让所有其他线程全部**阻塞 (Block)** 在门外傻等. 线程阻塞意味着操作系统必须将该线程从 CPU 核心上**上下文切换 (Context Switch)** 出去, 换上下一个可运行的线程. 这个内核态的上下文切换开销, 在纳秒级别的计数操作面前, 简直就是用核弹去轰一只蚊子.

### 1.2 乐观主义革命: 硬件级原子操作的天才哲学

真正工业级的解法不是加一把更重的锁, 而是彻底换一种世界观. **乐观锁 (Optimistic Lock)** 的哲学是: "我假设大多数时候都没有竞争, 我先大胆去干, 干完之前再回头检查一眼有没有人悄悄改过我的数据. 如果有人动过, 我就重来一遍; 如果没人动过, 恭喜, 操作成功."

这套哲学在现代 CPU 硬件层面有一个完美的物理实现, 它的名字叫做 **CAS (Compare-And-Swap, 比较并交换)**. CAS 是一条由 CPU 硬件原生保证原子性的指令, 它在一个不可分割的单一原子操作中完成三件事: 读取内存中的当前值, 与一个期望值进行比较, 只有完全相等时才将内存值替换为新值. 这整个过程在硬件层面是**不可中断的 (Uninterruptible)**, 无需任何操作系统的锁介入, 自然也就没有了上下文切换的毁灭性开销.

---

## 2. 深度解剖: CAS 的物理本质与 JDK 的黑魔法 `Unsafe`

### 2.1 CAS 的三元组: 内存地址, 期望值, 新值

CAS 操作可以被精确描述为一个拥有三个参数的原子函数:

```
boolean CAS(内存地址 V, 期望旧值 E, 待写入新值 N)
```

执行逻辑如下:
- 如果内存地址 `V` 当前存储的值**等于**期望旧值 `E`, 则将 `V` 的值原子地更新为新值 `N`, 并返回 `true`, 代表操作成功.
- 如果 `V` 当前的值**不等于** `E`, 说明在此期间已有其他线程修改了这块内存, 本次操作什么也不做, 直接返回 `false`, 代表操作失败.

调用方在收到 `false` 时, 会立刻**重新读取内存最新值**, 然后**再次尝试 CAS**, 不断循环, 直到成功为止. 这个"失败了就重读再试"的循环模式, 就是赫赫有名的 **CAS 自旋 (Spin)**. 由于线程在自旋时并未陷入阻塞, 而是在 CPU 上积极地反复尝试, 因此它有另一个名字: **自旋锁 (Spin Lock)**.

在 x86 架构的 CPU 上, CAS 指令被实现为带有 `LOCK` 前缀的 `CMPXCHG` 指令, JVM 在运行时会将 Java 层的 CAS 调用直接内联为这条汇编指令, 无需经过任何操作系统内核, 延迟极低.

### 2.2 JDK 的黑魔法武器库: `sun.misc.Unsafe`

Java 是一门以安全著称的语言, 它通过 JVM 屏蔽了几乎所有直接操作内存的能力. 但为了让 `AtomicInteger` 这类原子类能够直接调用 CPU 的 CAS 指令, JDK 内部维护着一个名为 **`sun.misc.Unsafe`** 的特权类. 它之所以叫 "Unsafe (不安全的)", 是因为它提供了一系列绕过 JVM 安全检查的黑科技操作, 包括直接读写任意内存地址, 以及最关键的: 直接发起 CAS 原子操作.

`Unsafe` 的核心 CAS 方法签名如下:

```java
// Unsafe 中的 CAS 原语, 直接操作对象字段在内存中的偏移量
public final native boolean compareAndSetInt(Object o, long offset, int expected, int x);
```

这是一个 `native` 方法, 其实现在 JVM 的 C++ 源码中, 最终会映射到 CPU 的 `CMPXCHG` 指令. 普通开发者无法也不应该直接使用 `Unsafe`, 但理解它是理解所有原子类底层机制的钥匙.

> **版本说明**: `sun.misc.Unsafe` 是 JDK 内部私有 API, 长期以来被各种框架非法直接使用. 为了规范这一现象, JDK 9 通过 **Java 模块系统 (JPMS, Java Platform Module System, 在 Java 9 正式标准化 Standardized)** 进行了强力封装, 限制了外部模块对其的直接访问. JDK 9 同步提供了面向公众的替代品 **`java.lang.invoke.VarHandle` (在 Java 9 正式标准化 Standardized)**, 开发者应优先使用 `VarHandle` 来实现低级别的原子操作.

### 2.3 CAS 自旋的物理代价: 它不是银弹

CAS 自旋虽然避免了线程阻塞, 但它有一个必须正视的内在缺陷: **在竞争极其激烈的场景下, 大量线程会同时自旋重试, 这会让 CPU 空转, 白白消耗算力.** 想象 1000 个线程同时对同一个 `AtomicInteger` 做 CAS, 每一时刻只有一个线程能成功, 其他 999 个线程都在原地疯狂空转, 这会把 CPU 资源压榨成一片焦土.

因此, **CAS 自旋适用于竞争不激烈, 临界区极短 (纳秒级) 的场景.** 一旦竞争变得激烈, 就必须升级武器, 这正是后文 `LongAdder` 诞生的历史必然.

---

## 3. `AtomicInteger` 全家桶: JDK 原子类的工业级用法

### 3.1 原子类的家族谱系

JDK 在 **`java.util.concurrent.atomic`** 包下为我们封装好了一整套开箱即用的原子类, 它们的底层全部由 CAS + `Unsafe` (JDK 9+ 后逐步迁移至 `VarHandle`) 驱动:

| 分类 | 代表类 | 核心用途 |
|---|---|---|
| **基本类型原子类** | `AtomicInteger`, `AtomicLong`, `AtomicBoolean` | 对单个基本类型变量进行原子读写 |
| **引用类型原子类** | `AtomicReference<V>` | 对对象引用进行原子替换 |
| **带版本戳的引用类** | `AtomicStampedReference<V>` | 解决 ABA 问题的终极武器 |
| **字段更新器** | `AtomicIntegerFieldUpdater<T>` | 让普通对象的 `volatile int` 字段享受 CAS 能力, 无需包装成原子类 |
| **高并发累加器** | `LongAdder`, `LongAccumulator` | 在极高并发下彻底碾压 `AtomicLong` 的分段计数利器 |

### 3.2 `AtomicInteger` 的核心 API 精讲

`AtomicInteger` 是原子类家族中最常用的成员, 它的几个核心方法必须烂熟于心:

```java
AtomicInteger counter = new AtomicInteger(0);

// 原子地加 1, 返回加 1 之前的旧值 (getAndIncrement: 先 get 再 increment)
int oldVal = counter.getAndIncrement(); // 返回 0, counter 变为 1

// 原子地加 1, 返回加 1 之后的新值 (incrementAndGet: 先 increment 再 get)
int newVal = counter.incrementAndGet(); // 返回 2, counter 变为 2

// 原子地加上一个 delta 值, 返回新值
int result = counter.addAndGet(10); // 返回 12, counter 变为 12

// 核心: 手动发起 CAS 操作
// 期望当前值是 12, 如果是, 就原子地改为 100
boolean success = counter.compareAndSet(12, 100); // 返回 true, counter 变为 100

// JDK 8 引入的函数式原子更新 (在 Java 8 正式标准化 Standardized)
// 原子地对当前值应用一个 IntUnaryOperator, 返回新值
int updated = counter.updateAndGet(x -> x * 2); // 返回 200, counter 变为 200
```

---

## 4. CAS 的命门: ABA 问题的幽灵与版本戳的驱魔之术

### 4.1 ABA 问题: 看起来没变, 其实早就换了一个人

CAS 的正确性建立在一个假设之上: "如果内存值和我期望的一样, 说明这块内存在我不看的时候没有被别人动过." 但这个假设存在一个致命的盲区, 叫做 **ABA 问题 (ABA Problem)**.

故事是这样的:

- 线程 T1 读取内存值为 `A`, 准备将其 CAS 改为 `C`.
- T1 刚读完, 时间片耗尽, 被 CPU 调度出去睡觉.
- 线程 T2 醒来, 将内存值从 `A` 改为 `B`.
- 线程 T3 醒来, 又将内存值从 `B` 改回 `A`.
- T1 重新被唤醒, 发现内存值依然是 `A`, 与期望值完全吻合, CAS 操作成功, 将值改为 `C`.

对于 T1 而言, 它的 CAS 成功了, 它以为这块内存是"干净的旧值 A". 但事实上, 这个 `A` 已经是一个经历了 A → B → A 两次变更之后的"死灰复燃 A", 它的语义已经完全不同了. 在链表、栈等**基于引用的数据结构**场景中, 这种幽灵般的 ABA 变更会导致数据结构被悄无声息地破坏, 引发极难复现的 Bug.

### 4.2 `AtomicStampedReference`: 给每次修改打上时间戳

解法非常优雅: **在 CAS 比较时, 不仅比较值本身, 还同时比较一个单调递增的版本号 (Stamp)**. 这样即使值回到了 `A`, 版本号已经从 `1` 变成了 `3`, CAS 一眼就能识破这个"冒牌 A".

JDK 为此提供了 **`AtomicStampedReference<V>`**:

```java
// 初始值为 "A", 初始版本号 (stamp) 为 1
AtomicStampedReference<String> ref = new AtomicStampedReference<>("A", 1);

// 读取当前版本号
int[] stampHolder = new int[1];
String currentVal = ref.get(stampHolder); // currentVal = "A", stampHolder[0] = 1
int currentStamp = stampHolder[0];        // currentStamp = 1

// CAS: 要求值是 "A" 且版本号是 1, 才能改为 "C" 并将版本号升为 2
boolean success = ref.compareAndSet(
    "A",          // 期望旧值
    "C",          // 待写入新值
    currentStamp, // 期望旧版本号 (1)
    currentStamp + 1 // 新版本号 (2)
);
// success = true, 此后 ref 持有 ("C", 2)

// 就算值被改回 "A", 版本号已经是 3, 下面这个 CAS 将必然失败
// 因为版本号对不上 (期望 1, 实际 3), 幽灵 ABA 被彻底驱逐
ref.compareAndSet("A", "C", 1, 2); // 必然返回 false
```

---

## 5. 高并发计数的天花板: `LongAdder` 的分段热点消散术

### 5.1 `AtomicLong` 的性能悬崖

在并发计数场景下, `AtomicLong` 已经比 `synchronized` 强很多了. 但当并发量飙升到数万甚至数十万时, `AtomicLong` 依然会遭遇性能悬崖. 原因在于: **所有线程都在争抢同一个 `AtomicLong` 的同一块内存地址**, 进行 CAS 操作. 竞争越激烈, 失败的线程自旋越频繁, CPU 在无效空转上的消耗越大, 性能反而越差. 本质上, 这依然是一个**单点热点 (Single Hot Spot)** 问题.

### 5.2 `LongAdder` 的分治哲学: 化整为零, 各自为战

**`LongAdder` (在 Java 8 正式标准化 Standardized)** 是道格·李 (Doug Lea) 针对高并发计数场景专门设计的神器, 它的核心思想借鉴了数据库**分库分表**的哲学: **与其让所有人争一个柜台, 不如多开几个窗口, 大家分流.**

`LongAdder` 内部维护两个关键数据结构:

- **`base`**: 一个基础计数值. 在竞争不激烈时, 所有线程都直接 CAS 更新这一个 `base`, 逻辑与 `AtomicLong` 完全一致.
- **`cells`**: 一个 **`Cell[]` 数组** (每个 `Cell` 对象内部封装一个 `long` 值). 一旦 `base` 上的竞争被检测到 (即 CAS 失败), `LongAdder` 就会动态地为每个争抢的线程分配一个专属的 `Cell` 槽位.

**分流机制**:
每个线程根据自身的**线程探针哈希值 (Thread Probe Hash)** 被分配到 `cells` 数组的某一个下标槽位. 之后该线程的所有累加操作都只打在自己专属的那个 `Cell` 上, 不同线程打在不同的 `Cell` 上, **彻底消灭了竞争**.

**汇总机制**:
当外部调用 `sum()` 方法获取最终总数时, `LongAdder` 将 `base` 的值与 `cells` 数组中所有 `Cell` 的值**全部加在一起**, 作为最终结果返回:

```
最终值 = base + cells[0] + cells[1] + cells[2] + ... + cells[n]
```

> **重要注意**: `sum()` 方法在执行期间**没有加锁**, 因此它返回的是一个**近似值 (Approximate Value)**, 而非精确快照. 这在高并发统计场景 (如 PV 统计, 访问计数) 下完全可以接受, 但如果业务要求绝对精确的强一致性 (如金融扣款), 则必须使用加锁方案.

### 5.3 伪共享 (False Sharing) 的幽灵与 `@Contended` 的盾牌

`LongAdder` 的 `Cell[]` 数组设计看起来天衣无缝, 但还潜藏着一个硬件层面的性能杀手: **伪共享 (False Sharing)**.

现代 CPU 的 L1/L2 缓存以**缓存行 (Cache Line)** 为最小操作单位, 一个缓存行通常是 **64 字节**. 如果 `Cell[]` 数组中相邻的两个 `Cell` 对象恰好落在同一条缓存行上, 那么线程 A 修改 `cells[0]`, 哪怕线程 B 只是在读/写 `cells[1]`, 这两个线程也会因为争抢同一条缓存行而互相失效对方的 CPU 缓存. 这完全摧毁了 `Cell` 分流的初衷.

JDK 的解法是用 **`@jdk.internal.vm.annotation.Contended`** 注解标注 `Cell` 类. 这个注解指示 JVM 在该对象的前后各填充足够的**空白字节 (Padding)**, 确保每个 `Cell` 独占一整条缓存行, 从根源上斩断伪共享.

---

## 6. 实战落地: 编写 CAS 自旋计数器与 LongAdder 百万级并发压测项目

### 6.1 搭建测试主类骨架

```java
import java.util.concurrent.*;
import java.util.concurrent.atomic.*;

/**
 * 实战演练: CAS 自旋锁 vs AtomicLong vs LongAdder 并发计数压测
 * 运行环境: JDK 21 LTS
 */
public class CasAndLongAdderBenchmark {
    // 并发线程数
    private static final int THREAD_COUNT  = 50;
    // 每个线程执行的累加次数
    private static final int OPS_PER_THREAD = 200_000; // JDK 7+ 数字字面量下划线, 正式标准化 Standardized
    // 预期最终结果
    private static final long EXPECTED = (long) THREAD_COUNT * OPS_PER_THREAD;

    public static void main(String[] args) throws InterruptedException {
        System.out.println("=== 预期最终结果: " + EXPECTED + " ===\n");
        benchmarkAtomicLong();
        benchmarkLongAdder();
        demonstrateCasSpinLock();
        demonstrateABAProblem();
    }
}
```

### 6.2 `AtomicLong` 与 `LongAdder` 并发压测对比

```java
private static void benchmarkAtomicLong() throws InterruptedException {
    AtomicLong counter = new AtomicLong(0);
    ExecutorService pool = Executors.newFixedThreadPool(THREAD_COUNT);
    CountDownLatch latch = new CountDownLatch(THREAD_COUNT);

    long start = System.currentTimeMillis();
    for (int i = 0; i < THREAD_COUNT; i++) {
        pool.submit(() -> {
            for (int j = 0; j < OPS_PER_THREAD; j++) {
                counter.incrementAndGet(); // 所有线程争抢同一个热点
            }
            latch.countDown();
        });
    }
    latch.await();
    long elapsed = System.currentTimeMillis() - start;

    System.out.printf("[AtomicLong]  结果: %d, 耗时: %d ms%n", counter.get(), elapsed);
    pool.shutdown();
}

private static void benchmarkLongAdder() throws InterruptedException {
    LongAdder counter = new LongAdder(); // 分段 Cell 数组, 线程各自打在专属槽位上
    ExecutorService pool = Executors.newFixedThreadPool(THREAD_COUNT);
    CountDownLatch latch = new CountDownLatch(THREAD_COUNT);

    long start = System.currentTimeMillis();
    for (int i = 0; i < THREAD_COUNT; i++) {
        pool.submit(() -> {
            for (int j = 0; j < OPS_PER_THREAD; j++) {
                counter.increment();
            }
            latch.countDown();
        });
    }
    latch.await();
    long elapsed = System.currentTimeMillis() - start;

    // sum() 汇总所有 Cell 的值, 高并发下是近似值
    System.out.printf("[LongAdder]   结果: %d, 耗时: %d ms%n", counter.sum(), elapsed);
    pool.shutdown();
}
```

**控制台预期输出解读**:

在 50 线程 × 200,000 次的压测规模下, `LongAdder` 的耗时通常会比 `AtomicLong` 快 **2 到 5 倍**, 并发线程数越多, 差距越悬殊. 这正是分段热点消散的魔力.

### 6.3 手写一个 CAS 自旋锁, 理解其物理本质

用 `AtomicInteger` 亲手实现一个最小化的 CAS 自旋锁, 帮助深刻理解 CAS 自旋的运转机制:

```java
private static void demonstrateCasSpinLock() throws InterruptedException {
    // 0 代表锁未被持有 (unlocked), 1 代表锁已被持有 (locked)
    AtomicInteger spinLock = new AtomicInteger(0);
    int[] sharedCounter = {0}; // 被保护的临界区资源

    Runnable task = () -> {
        for (int i = 0; i < 1000; i++) {
            // 自旋抢锁: 不断尝试将 0 (unlocked) CAS 改为 1 (locked)
            // 只要 CAS 返回 false (说明锁被别人持有), 就继续空转重试
            while (!spinLock.compareAndSet(0, 1)) {
                // 空转自旋, 等待锁释放
                // JDK 9+ 可用 Thread.onSpinWait() 提示 CPU 当前处于自旋等待
                // (Thread.onSpinWait() 在 Java 9 正式标准化 Standardized)
                Thread.onSpinWait();
            }
            // ---- 临界区开始 ----
            sharedCounter[0]++;
            // ---- 临界区结束 ----
            spinLock.set(0); // 释放锁: 将状态重置回 0 (unlocked)
        }
    };

    Thread t1 = new Thread(task);
    Thread t2 = new Thread(task);
    t1.start(); t2.start();
    t1.join();  t2.join();

    // 两个线程各执行 1000 次, 结果必须精确等于 2000
    System.out.println("[CAS 自旋锁] 最终计数 (期望 2000): " + sharedCounter[0]);
}
```

### 6.4 复现并修复 ABA 问题

```java
private static void demonstrateABAProblem() throws InterruptedException {
    // ---- 复现 ABA 问题 (不带版本号, 使用普通 AtomicReference) ----
    AtomicReference<String> atomicRef = new AtomicReference<>("A");

    // 模拟线程 T2/T3: 先将 A 改为 B, 再改回 A
    Thread t2 = new Thread(() -> {
        atomicRef.compareAndSet("A", "B");
        atomicRef.compareAndSet("B", "A"); // 值回到 A, 但语义已变
    });
    t2.start();
    t2.join();

    // T1 苏醒: 发现值是 A, CAS 成功, 但这是一个被污染过的 A!
    boolean naiveCasSuccess = atomicRef.compareAndSet("A", "C");
    System.out.println("[AtomicReference ABA] CAS 成功 (被 ABA 欺骗了): " + naiveCasSuccess);

    // ---- 修复方案: AtomicStampedReference 版本戳 ----
    AtomicStampedReference<String> stampedRef = new AtomicStampedReference<>("A", 1);

    Thread t3 = new Thread(() -> {
        stampedRef.compareAndSet("A", "B", 1, 2); // A→B, stamp: 1→2
        stampedRef.compareAndSet("B", "A", 2, 3); // B→A, stamp: 2→3
    });
    t3.start();
    t3.join();

    // T1 苏醒: 值是 A 没错, 但版本号是 3, 期望版本号是 1, CAS 被戳穿!
    boolean stampedCasSuccess = stampedRef.compareAndSet("A", "C", 1, 2);
    System.out.println("[AtomicStampedReference] ABA 被版本戳识破, CAS 失败: " + !stampedCasSuccess);
    System.out.println("[AtomicStampedReference] 当前版本号: " + stampedRef.getStamp()); // 3
}
```

---

## 7. 附录: 两大 CAS 与原子类核心生产 CR

### 7.1 在高频循环中对 `AtomicLong` 无节制自旋, 导致 CPU 100% 空转

**错误代码: 暴力自旋, CPU 被榨成废铁**

```java
// 错误示例: 在竞争极其激烈的场景下用 AtomicLong 做无脑自旋累加
// 50+ 线程同时调用此方法时, CPU 使用率会直接飙到 100%
public class WrongAtomicCounter {
    private final AtomicLong counter = new AtomicLong(0);

    // 看起来人畜无害, 实则在高并发下是 CPU 杀手
    public void increment() {
        counter.incrementAndGet(); // 内部自旋 CAS, 高竞争下大量 CPU 周期浪费在空转重试
    }

    public long getCount() {
        return counter.get();
    }
}
```

**优雅重构: 感知场景, 选择正确武器**

```java
// 正确示范: 针对高并发纯累加场景, 无脑换 LongAdder, 彻底消散热点竞争
public class CorrectHighConcurrencyCounter {
    // LongAdder: 内部 Cell[] 分段, 不同线程打在不同槽位, 近乎零竞争
    private final LongAdder counter = new LongAdder();

    public void increment() {
        counter.increment(); // 线程各自累加到专属 Cell, 互不干扰
    }

    // 注意: sum() 返回近似值, 适用于统计、监控等允许最终一致性的场景
    // 若业务要求强一致性精确值, 需在无并发写入时调用 (或配合外部锁)
    public long getCount() {
        return counter.sum();
    }
}
```

**核心判断法则**: 如果你的操作是**高并发纯累加/递减统计** (如 QPS 计数, 在线人数), 永远选 `LongAdder`. 只有在需要**原子性的读-改-写复合逻辑** (如 `compareAndSet`, `updateAndGet`) 时, 才选 `AtomicLong` 或 `AtomicInteger`.

---

### 7.2 错误地在自旋锁临界区内执行耗时操作, 导致其他线程长时间空转卡死

**错误代码: 临界区内干"重活", 让所有人陪你一起傻等**

```java
// 错误示范: 把耗时的 I/O 操作或数据库查询塞进 CAS 自旋锁保护的临界区
// 其他所有线程在这段时间内全部在 while(!lock.compareAndSet(0,1)) 空转
// CPU 白白燃烧, 吞吐量断崖式崩溃
public class WrongSpinLockUsage {
    private final AtomicInteger lock = new AtomicInteger(0);

    public void updateUserProfile(long userId) {
        while (!lock.compareAndSet(0, 1)) { /* 自旋等待 */ }

        try {
            // 绝对禁止! 在自旋锁临界区内做任何可能阻塞或耗时的操作:
            // - 数据库查询 / 远程 RPC 调用 / 文件 I/O
            // - Thread.sleep() / 任何 blocking 操作
            String data = fetchFromDatabase(userId); // 假设耗时 50ms
            processData(data);                       // 假设耗时 10ms
        } finally {
            lock.set(0);
        }
    }

    private String fetchFromDatabase(long id) { return "data"; }
    private void processData(String d) {}
}
```

**优雅重构: 正确区分自旋锁与互斥锁的适用边界**

```java
import java.util.concurrent.locks.ReentrantLock;

// 正确示范: 临界区内有耗时操作时, 果断换回互斥锁 ReentrantLock
// 线程在等待时会主动让出 CPU (进入 WAITING 状态), 不浪费算力
public class CorrectLockUsage {

    // 规则: 临界区操作 > 几十纳秒 → 放弃自旋锁, 改用 ReentrantLock
    private final ReentrantLock mutex = new ReentrantLock();

    public void updateUserProfile(long userId) {
        mutex.lock(); // 获取不到锁时线程休眠, CPU 让给其他有效工作
        try {
            String data = fetchFromDatabase(userId); // 耗时 I/O 在互斥锁下安全执行
            processData(data);
        } finally {
            mutex.unlock(); // finally 块中释放锁, 防止异常导致死锁
        }
    }

    // 自旋锁的正确使用姿势: 临界区只做纳秒级的内存操作 (如简单赋值, 链表节点替换)
    // 且竞争线程数极少 (2~4 个) 时, 自旋锁才能发挥真正的零切换优势
    private String fetchFromDatabase(long id) { return "data"; }
    private void processData(String d) {}
}
```

**铁律总结**:

| 场景 | 推荐方案 | 理由 |
|---|---|---|
| 高并发纯计数/统计 | `LongAdder` | 分段消散热点, 近乎零竞争 |
| 原子性复合判断 (如 CAS + 条件) | `AtomicInteger` / `AtomicReference` | 精确控制 CAS 语义 |
| 临界区极短 (< 100ns), 低竞争 | 手写 CAS 自旋锁 | 零上下文切换开销 |
| 临界区有 I/O 或耗时逻辑 | `ReentrantLock` / `synchronized` | 让出 CPU, 避免空转灾难 |
| 基于引用的数据结构原子操作 | `AtomicStampedReference` | 防范 ABA 幽灵污染 |
