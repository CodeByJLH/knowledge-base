# Java 并发狂飙: AQS 独占锁血脉、ReentrantLock 公平战争与 Condition 精准唤醒机制

**Java Concurrency Vol.2-Adv: AQS Architecture, ReentrantLock & Condition Mastery**

> 基于 **JDK 21 LTS** | 面向中高级 Java 工程师的硬核并发进阶指南

---

## 1. 显式锁的救赎: 为什么大厂高并发在特定场景下抛弃了 synchronized

在 Java 并发世界里, `synchronized` 曾经是当之无愧的王者. 但随着业务复杂度进入工业级别, 它的先天性短板开始在真实的高并发战场上不断暴雷. 理解这些短板, 是你彻底领悟显式锁价值的第一步.

### 1.1 synchronized 的三大先天性死穴

**死穴一: 不可中断性**

想象一条长长的饭堂排队. 一旦你进入了等待锁的队列, 你就没有任何退路 —— 你不能向外喊一声"我不等了", 也没有任何人能把你从队列里强行拉走. 用技术语言说: 当线程 A 已经持有 `synchronized` 锁, 线程 B 尝试进入同步块被阻塞时, **无论外部调用多少次 `Thread.interrupt()`, 线程 B 都感知不到中断信号, 只能无限期死等**. 这在需要"响应取消信号"的业务场景下是灾难性的.

**死穴二: 无超时机制**

`synchronized` 的抢锁逻辑是绝对二元制的: 要么立刻抢到, 要么立刻阻塞. 它没有任何办法表达"等 3 秒, 拿不到锁我就换一条路走"这种弹性控制逻辑. 在分布式系统或竞争激烈的数据库连接池场景下, 这种硬等策略极易引发级联阻塞, 把整个线程池拖死.

**死穴三: 强制非公平且无法干预**

`synchronized` 的锁竞争策略完全由 JVM 内部的 C++ 层决定, Java 程序员对此毫无控制权. 当一把热点锁被释放的瞬间, 等待队列里的"老兵"和刚刚到来的"新兵"同台竞技, 新来的线程完全可能凭借 CPU 调度的时机优势抢先拿锁. **已经等待很久的线程可能被反复"插队"**, 在极端情况下造成线程饥饿 (Thread Starvation).

### 1.2 现代工业级显式锁 `ReentrantLock` 登场

**`java.util.concurrent.locks.ReentrantLock`** 是 **Java 5** 随 `java.util.concurrent (JUC)` 包一同引入的显式锁旗舰实现. 它完整实现了 **`java.util.concurrent.locks.Lock`** 接口, 将锁的获取与释放的控制权彻底交还给程序员本身.

相比 `synchronized` 的三大死穴, `ReentrantLock` 给出了三把精准手术刀:

| 能力维度 | synchronized | ReentrantLock |
|---|---|---|
| **可中断抢锁** | 不支持 | `lockInterruptibly()` 支持响应中断 |
| **限时尝试抢锁** | 不支持 | `tryLock(long time, TimeUnit unit)` |
| **公平性选择** | 无法干预 | 构造函数传入 `true` 即可开启公平模式 |
| **多条件变量** | 仅单一 wait/notify | 可派生多个独立 `Condition` 对象 |
| **锁状态可查询** | 不支持 | `isLocked()`, `getQueueLength()` 等 |

**ReentrantLock 的使用范式铁律: 锁的获取必须在 `try` 块外部, 锁的释放必须在 `finally` 块内部.** 这个结构在第 6 章会被深度拆解, 这里先把范式刻进脑海:

```java
ReentrantLock lock = new ReentrantLock();

// 正确范式: lock() 紧贴 try 块上方, unlock() 焊死在 finally 内
lock.lock();
try {
    // 临界区业务逻辑
} finally {
    lock.unlock();
}
```

**可重入性 (Reentrant)** 是其名称的含义: 同一个线程可以对同一把锁连续调用多次 `lock()` 而不会死锁. 每次 `lock()` 都会让内部的持锁计数器 +1, 每次 `unlock()` 计数器 -1, 直到归零才真正释放锁.

---

## 2. 【核心技术炸弹】: 讲透 AQS（AbstractQueuedSynchronizer）的双轴驱动血脉

**`java.util.concurrent.locks.AbstractQueuedSynchronizer`**, 简称 **AQS**, 是整个 JUC 并发包的骨骼与灵魂. `ReentrantLock`、`Semaphore`、`CountDownLatch`、`ReentrantReadWriteLock` 等几乎所有高并发工具类, 其核心同步逻辑都建立在 AQS 这套地基之上. 彻底读懂 AQS, 就等于拿到了整个 JUC 世界的万能钥匙.

### 2.1 核心状态位: 灵魂由一个 volatile 的 `state` 变量铸就

AQS 的整个调度哲学, 建立在一个极其简洁的基础设施之上 —— 一个被 **`volatile`** 关键字修饰的 32 位整型变量 **`state`**.

```java
// AQS 源码 (JDK 21) 核心字段 - 摘录自 AbstractQueuedSynchronizer.java
public abstract class AbstractQueuedSynchronizer {

    // 同步状态: volatile 保证多线程间的可见性
    private volatile int state;

    // 子类通过以下三个方法操作 state, 而非直接读写字段
    protected final int getState()                { return state; }
    protected final void setState(int newState)   { state = newState; }

    // CAS 原子更新 state: 期望值为 expect, 新值为 update
    protected final boolean compareAndSetState(int expect, int update) {
        return U.compareAndSetInt(this, STATE, expect, update);
    }
}
```

**`state` 在 `ReentrantLock` 语境下的物理含义:**

- **`state == 0`**: 锁当前处于空闲状态, 没有任何线程持有它.
- **`state == 1`**: 有一个线程已经持有锁, 且未发生重入.
- **`state == N (N > 1)`**: 持有锁的线程发生了 N 次可重入调用, 需要对应地调用 N 次 `unlock()` 才能真正释放.

**`volatile` + CAS 的黄金拍档:**

单靠 `volatile` 只能保证可见性, 无法保证"读-改-写"的原子性. 因此 AQS 使用 **CAS (Compare-And-Swap, 比较并交换)** 操作来修改 `state`. CAS 是一条 CPU 级别的原子指令: 它接受三个参数 —— 内存地址、期望值、新值. **只有当内存中的实际值等于期望值时, 才会将其更新为新值, 整个过程不可分割.** 这是整个无锁并发编程的基石.

当线程 A 尝试抢锁时, 底层会执行 `compareAndSetState(0, 1)`. 这条 CAS 指令的语义是: "我期望 state 当前是 0 (锁空闲), 如果是, 就把它原子性地改为 1 (我来持锁)." 如果 CAS 成功, 线程 A 抢锁成功, AQS 同时将 **`exclusiveOwnerThread`** (独占锁持有者) 字段记录为线程 A. 如果 CAS 失败, 说明已有其他线程捷足先登.

### 2.2 物理归宿: CLH 双向变种队列的生死接尾

当线程 B 尝试抢锁失败后, AQS 绝不会让它进行毫无意义的 CPU 空转 (Busy-Waiting). AQS 的第二根支柱登场 —— **基于双向链表实现的虚拟 CLH 变种同步队列 (Sync Queue)**.

**CLH 队列节点 `Node` 的核心结构:**

```java
// AQS 内部静态类 Node 的关键字段 (概念简化展示)
static final class Node {
    volatile Node prev;         // 前驱节点指针
    volatile Node next;         // 后继节点指针
    volatile Thread thread;     // 被封装在此节点内的挂起线程
    volatile int waitStatus;    // 节点的等待状态 (核心调度信号)
}
```

**`waitStatus` 的关键取值:**

| 状态值 | 常量名 | 物理语义 |
|---|---|---|
| **0** | (初始值) | 节点刚刚入队, 尚未设置任何信号 |
| **-1** | `SIGNAL` | 后继节点需要被唤醒, 当前节点释放锁后必须执行唤醒动作 |
| **-2** | `CONDITION` | 节点当前在 Condition 的条件队列里等待 |
| **1** | `CANCELLED` | 线程等待超时或被中断, 节点已作废, 需从队列中摘除 |

**完整的抢锁-入队-挂起-唤醒生命周期:**

```
线程A (持锁中, state=1)      线程B (抢锁失败)      线程C (抢锁失败)
       |                          |                     |
       |                    CAS(0->1) 失败         CAS(0->1) 失败
       |                          |                     |
       |                   封装成 Node(B)          封装成 Node(C)
       |                          |                     |
       |           [虚拟哨兵Head] <-> [Node(B)] <-> [Node(C)]   Tail指针
       |                          |
       |                    LockSupport.park(B)  <- B 挂起
       |                                               |
 unlock() 执行                                  LockSupport.park(C)  <- C 挂起
 state CAS(1->0)
       |
 唤醒 Head.next (即 Node(B))
 LockSupport.unpark(B)
       |
 B 醒来, 再次尝试 CAS(0->1) 成功
 B 成为新的 Head, 持锁运行
```

**虚拟哨兵头节点 (Dummy Head Node):** AQS 队列的 Head 节点始终是一个不承载任何真实线程的哨兵节点. 这个设计极大简化了队列操作的边界判断逻辑. 真正等待的第一个节点, 永远是 `Head.next`.

**`LockSupport.park()` 与 `LockSupport.unpark()`:** AQS 底层用这对工具方法来精准挂起和唤醒线程. 相比 `Object.wait()/notify()`, `LockSupport` 不需要持有任何 Monitor 锁即可调用, 且 `unpark()` 可以先于 `park()` 调用 (提前发放一张"通行许可证"), 不会造成死锁.

---

## 3. 公平锁与非公平锁的调度战争: 探寻"合法的插队艺术"

`ReentrantLock` 在构造时接受一个布尔参数 `fair`:

```java
ReentrantLock unfairLock = new ReentrantLock();        // 默认: 非公平锁
ReentrantLock fairLock   = new ReentrantLock(true);    // 显式指定: 公平锁
```

两者在底层分别对应 AQS 的两个内部实现类 **`NonfairSync`** 和 **`FairSync`**, 其核心差异集中在 `tryAcquire()` 方法的一个关键判断上.

### 3.1 默认的王道选择: 非公平锁（NonfairSync）的野蛮冲锋

非公平锁的抢锁逻辑可以用四个字概括: **上来就抢**. 线程 C 新鲜出炉想要拿锁, 它根本不会低头看一眼同步队列里是否有排了很久的"老兵"在候场. 它直接举起 CAS 大锤, 砸向 `state`:

```java
// NonfairSync.tryAcquire() 核心逻辑 (概念示意)
final boolean nonfairTryAcquire(int acquires) {
    final Thread current = Thread.currentThread();
    int c = getState();
    if (c == 0) {
        // 核心: 不检查队列, 直接 CAS 抢锁!
        if (compareAndSetState(0, acquires)) {
            setExclusiveOwnerThread(current);
            return true;
        }
    } else if (current == getExclusiveOwnerThread()) {
        // 可重入逻辑: 当前线程已持锁, 直接 state+1
        setState(c + acquires);
        return true;
    }
    return false;
}
```

**非公平锁的核心优势 —— 吞吐量 (Throughput):**

唤醒一个在 AQS 队列里沉睡的线程, 需要经历: 操作系统调度决策、CPU 上下文切换、线程从内核态切回用户态等一系列重量级操作. 这段"唤醒延迟"在现代硬件上通常在微秒级别. 非公平锁巧妙地利用这段窗口期 —— 当老锁主刚释放锁、正在唤醒队列里的线程 B 的期间, 新来的线程 C 如果恰好 CAS 成功, 它就能用几乎零成本的代价立刻投入工作. **这相当于将本来会浪费在上下文切换上的 CPU 时间转化成了实际的业务吞吐量**, 这正是 `ReentrantLock` 默认选择非公平策略的深刻工程原因.

**非公平锁的代价:** 极端情况下, 如果新线程的涌入速度持续大于队列唤醒速度, 队列里等待已久的线程可能长期得不到调度机会 —— 即**线程饥饿 (Thread Starvation)** 问题. 在对响应延迟极度敏感、且需要严格保障每个任务都能在有界时间内完成的场景下, 非公平锁不是最优选.

### 3.2 道德的防线: 公平锁（FairSync）的严谨排队

公平锁的 `tryAcquire()` 与非公平版本只有一行之差, 却是两种截然不同的世界观:

```java
// FairSync.tryAcquire() 核心逻辑 (概念示意)
protected final boolean tryAcquire(int acquires) {
    final Thread current = Thread.currentThread();
    int c = getState();
    if (c == 0) {
        // 核心差异: 先问 hasQueuedPredecessors(), 队列里有人就乖乖排队!
        if (!hasQueuedPredecessors() && compareAndSetState(0, acquires)) {
            setExclusiveOwnerThread(current);
            return true;
        }
    } else if (current == getExclusiveOwnerThread()) {
        setState(c + acquires);
        return true;
    }
    return false;
}
```

**`hasQueuedPredecessors()` 方法的内部逻辑:**

```java
// AQS 源码核心方法 - 判断同步队列中是否存在等待更早的节点
public final boolean hasQueuedPredecessors() {
    Node h, s;
    if ((h = head) != null) {
        // 如果队列中存在有效的等待节点
        if ((s = h.next) == null || s.waitStatus > 0) {
            // 从尾部反向扫描, 寻找最早入队的有效节点
            s = null;
            for (Node p = tail; p != h && p != null; p = p.prev) {
                if (p.waitStatus <= 0) s = p;
            }
        }
        // 如果找到的节点不是当前线程, 说明有人比你排得更早
        if (s != null && s.thread != Thread.currentThread()) return true;
    }
    return false;
}
```

这个方法相当于在门口设置了一个严格的"排队核查员": **只要同步队列不为空、且队列头部的等待者不是当前线程本身, 新来的线程就必须去队尾排队, 没有任何商量余地.** 这从根本上消灭了插队的可能性, 保证了绝对的 FIFO (先进先出) 调度顺序, 彻底杜绝了线程饥饿.

**两种策略的工程选型建议:**

| 场景 | 推荐策略 | 核心理由 |
|---|---|---|
| **通用高吞吐服务** | 非公平锁 (默认) | 最大化 CPU 利用率, 整体吞吐量更高 |
| **严格任务顺序保障** | 公平锁 | 消灭线程饥饿, 保证每个任务的推进上界 |
| **持锁时间极短的热点竞争** | 非公平锁 | 短持锁场景下上下文切换成本占比更大 |
| **持锁时间较长的重量级任务** | 公平锁 | 减少无效唤醒, 每次唤醒都更有价值 |

---

## 4. 精准唤醒的指挥官: Condition 条件变量的指针转移艺术

如果说 `ReentrantLock` 是 `synchronized` 的超级替代品, 那么 **`Condition`** 就是 `Object.wait()/notify()` 的精准进化版. 两者的本质区别, 在于等待队列的数量.

### 4.1 从 wait/notify 的盲目广播到 Condition 的指名道姓

**`synchronized` + `notifyAll()` 的广播困境:**

在经典的生产者-消费者模型中, 生产者线程和消费者线程都可能因为缓冲区"满了"或"空了"而进入等待. 如果它们都挂在同一个对象的 `wait()` 队列里, 当缓冲区有了空位时, 你必须调用 `notifyAll()` —— 这会将所有沉睡的线程 (包括消费者线程) 全部唤醒. 被唤醒的消费者检查条件后发现依然不满足, 只能再次 `wait()`. 这是一场大规模的"无效唤醒"风暴, 直接蹂躏 CPU.

**`ReentrantLock` + `Condition` 的精准外科手术:**

```java
ReentrantLock lock = new ReentrantLock();

// 派生出两个相互独立的条件变量, 各自管理各自的等待线程群体
Condition notFull  = lock.newCondition();  // 生产者在此等待"不满"信号
Condition notEmpty = lock.newCondition();  // 消费者在此等待"不空"信号
```

- **生产者发现缓冲区已满** → 调用 `notFull.await()`, 只在 `notFull` 条件队列里静静等待.
- **消费者取走元素后** → 调用 `notFull.signal()`, 精准唤醒一个等在 `notFull` 里的生产者.
- **消费者发现缓冲区为空** → 调用 `notEmpty.await()`, 只在 `notEmpty` 条件队列里静静等待.
- **生产者放入元素后** → 调用 `notEmpty.signal()`, 精准唤醒一个等在 `notEmpty` 里的消费者.

两个等待群体被**物理隔离**在两个独立的条件队列中. 唤醒动作精准到位, 绝无误伤. 这就是 `Condition` 对 `notifyAll()` 的降维打击.

### 4.2 单向等待队列与双向同步队列的物理交接内幕

理解 Condition 的精髓, 需要在脑海中同时维护两种数据结构:

**结构一: AQS 双向同步队列 (Sync Queue)**

这是我们在第 2.2 节深入剖析的 CLH 变种队列. 所有抢锁失败的线程都被封装成 `Node` 节点, 排在这条双向链表里等候唤醒. `waitStatus` 为 `SIGNAL`.

**结构二: Condition 单向条件队列 (Condition Queue)**

每一个 `ConditionObject` (Condition 接口的 AQS 内部实现) 内部维护着一条**独立的单向链表**. 调用 `condition.await()` 的线程会被封装成 `Node` 节点, 追加到这条单向链表的末尾. `waitStatus` 为 `CONDITION (-2)`.

**物理交接全过程 (`await()` → `signal()` 的指针转移魔术):**

```
【调用 condition.await() 的瞬间】

  线程X (持锁, 在同步队列 Head 位置)
       |
       | 1. 释放锁, state CAS -> 0
       | 2. 将自身 Node 追加到 Condition 单向条件队列尾部
       | 3. LockSupport.park(X), 线程X 挂起进入沉睡
       v

  [Condition 条件队列 (单向)]
  firstWaiter -> [Node(X), status=CONDITION] -> [Node(Y)] -> null

  [AQS 同步队列 (双向)]
  Head(哨兵) <-> [Node(Z)] <-> Tail
                  (Z 是下一个抢锁候选者)

---

【调用 condition.signal() 的瞬间】

  某线程持锁后调用 notFull.signal()
       |
       | 1. 从条件队列 firstWaiter 摘下 Node(X)
       | 2. 将 Node(X) 的 waitStatus 从 CONDITION 改为 0
       | 3. 将 Node(X) CAS 追加到 AQS 同步队列的 Tail 位置
       v

  [Condition 条件队列]
  firstWaiter -> [Node(Y)] -> null  (X 已被摘走)

  [AQS 同步队列 (双向)]
  Head(哨兵) <-> [Node(Z)] <-> [Node(X), status=SIGNAL] <- Tail
                                (X 重新获得排队抢锁资格!)
```

这就是 AQS 设计中最精妙的乾坤大挪移: **`signal()` 并不直接唤醒线程, 而是将节点从条件队列转移到同步队列, 使其重新参与锁竞争.** 线程 X 真正醒来 (被 `LockSupport.unpark()`), 是在它从同步队列中被选为下一个持锁者的时刻. 整套机制闭环严密, 没有一个 CPU 周期被浪费.

**`signalAll()` 与 `signal()` 的区别:** `signal()` 只将条件队列的第一个节点转移到同步队列. `signalAll()` 则将条件队列中的**所有节点**依次转移到同步队列, 它们在同步队列中依然只有一个能抢到锁, 其余重新挂起. `signalAll()` 在语义上更安全, 但会增加额外的上下文切换开销.

---

## 5. 实战落地: 编写一个基于 ReentrantLock 与 Condition 的工业级高性能阻塞生产消费队列

前四章是理论的核弹, 这一章是实战的导弹. 我们将用一个完整的、可直接运行的程序, 把 AQS、公平/非公平锁、Condition 精准唤醒全部串联起来, 让你真正看清这套机制在真实代码中是如何精密咬合运转的.

### 5.1 编写 Main 方法综合实战类

整个实战由两个类构成:

- **`MyBoundedBuffer<T>`**: 自定义的有界阻塞缓冲区, 内部封装了 `ReentrantLock` 和两个 `Condition`.
- **`AqsLockConditionApplication`**: 包含 `main` 方法的驱动类, 负责启动生产者/消费者线程并演示限时抢锁.

### 5.2 编写安全锁闭环、限时尝试拿锁与多条件精准唤醒的代码

```java
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.Condition;
import java.util.concurrent.locks.ReentrantLock;

// ============================================================
// 自定义有界阻塞缓冲区: 封装 ReentrantLock + 双 Condition
// ============================================================
class MyBoundedBuffer<T> {

    private final Object[] items;
    private int putIndex, takeIndex, count;

    private final ReentrantLock lock = new ReentrantLock();
    // notFull: 生产者在此等待 "缓冲区有空位" 信号
    private final Condition notFull  = lock.newCondition();
    // notEmpty: 消费者在此等待 "缓冲区有数据" 信号
    private final Condition notEmpty = lock.newCondition();

    public MyBoundedBuffer(int capacity) {
        this.items = new Object[capacity];
    }

    // 生产: 缓冲区满则挂起, 放入后唤醒一个消费者
    public void put(T item) throws InterruptedException {
        lock.lock();
        try {
            while (count == items.length) {
                System.out.printf("[生产者-%s] 缓冲区已满(%d), 进入 notFull 等待...%n",
                        Thread.currentThread().getName(), count);
                notFull.await();
            }
            items[putIndex] = item;
            putIndex = (putIndex + 1) % items.length;
            count++;
            System.out.printf("[生产者-%s] 放入: %-8s | 当前库存: %d%n",
                    Thread.currentThread().getName(), item, count);
            // 精准唤醒一个等在 notEmpty 里的消费者
            notEmpty.signal();
        } finally {
            lock.unlock();
        }
    }

    // 消费: 缓冲区空则挂起, 取出后唤醒一个生产者
    @SuppressWarnings("unchecked")
    public T take() throws InterruptedException {
        lock.lock();
        try {
            while (count == 0) {
                System.out.printf("[消费者-%s] 缓冲区为空, 进入 notEmpty 等待...%n",
                        Thread.currentThread().getName());
                notEmpty.await();
            }
            T item = (T) items[takeIndex];
            items[takeIndex] = null;
            takeIndex = (takeIndex + 1) % items.length;
            count--;
            System.out.printf("[消费者-%s] 取出: %-8s | 剩余库存: %d%n",
                    Thread.currentThread().getName(), item, count);
            // 精准唤醒一个等在 notFull 里的生产者
            notFull.signal();
            return item;
        } finally {
            lock.unlock();
        }
    }

    // 暴露 lock 引用, 供外部演示 tryLock
    public ReentrantLock getLock() {
        return lock;
    }
}

// ============================================================
// 主驱动类: 3 生产者 + 2 消费者 + 主线程限时抢锁演示
// ============================================================
public class AqsLockConditionApplication {

    public static void main(String[] args) throws InterruptedException {

        // 容量为 3 的有界缓冲区
        MyBoundedBuffer<String> buffer = new MyBoundedBuffer<>(3);

        // --- 启动 3 个生产者线程 ---
        for (int i = 1; i <= 3; i++) {
            final int id = i;
            Thread producer = new Thread(() -> {
                for (int j = 1; j <= 4; j++) {
                    try {
                        buffer.put("P" + id + "-item" + j);
                        Thread.sleep(50);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                }
            }, "Producer-" + i);
            producer.start();
        }

        // --- 启动 2 个消费者线程 ---
        for (int i = 1; i <= 2; i++) {
            Thread consumer = new Thread(() -> {
                for (int j = 1; j <= 6; j++) {
                    try {
                        buffer.take();
                        Thread.sleep(120);
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                }
            }, "Consumer-" + i);
            consumer.start();
        }

        // --- 主线程演示 tryLock: 限时 2 秒尝试拿锁, 拿不到优雅放弃 ---
        Thread.sleep(200); // 让生产消费先热身
        System.out.println("\n[主线程] 尝试用 tryLock(2s) 获取缓冲区锁...");

        ReentrantLock lock = buffer.getLock();
        boolean acquired = lock.tryLock(2, TimeUnit.SECONDS);
        if (acquired) {
            try {
                System.out.printf("[主线程] 成功拿到锁! 当前队列等待线程数: %d%n",
                        lock.getQueueLength());
            } finally {
                lock.unlock();
                System.out.println("[主线程] 锁已释放.");
            }
        } else {
            // 2 秒内未拿到锁, 执行降级逻辑而非死等
            System.out.println("[主线程] 2 秒内未拿到锁, 执行降级逻辑, 防止主线程卡死.");
        }
    }
}
```

### 5.3 控制台打印结果与 AQS 状态变更深度解读

运行上述代码, 你将在控制台看到类似如下的交替输出 (因线程调度顺序略有浮动, 每次运行结果不完全相同):

```
[生产者-Producer-1] 放入: P1-item1  | 当前库存: 1
[生产者-Producer-2] 放入: P2-item1  | 当前库存: 2
[生产者-Producer-3] 放入: P3-item1  | 当前库存: 3
[生产者-Producer-1] 缓冲区已满(3), 进入 notFull 等待...
[消费者-Consumer-1] 取出: P1-item1  | 剩余库存: 2
[生产者-Producer-1] 放入: P1-item2  | 当前库存: 3
[消费者-Consumer-2] 取出: P2-item1  | 剩余库存: 2
...
[主线程] 尝试用 tryLock(2s) 获取缓冲区锁...
[主线程] 成功拿到锁! 当前队列等待线程数: 2
[主线程] 锁已释放.
```

**观察要点逐条解读:**

**要点一: `notFull.await()` 的精准触发.** 当你看到 "[生产者-X] 缓冲区已满, 进入 notFull 等待..." 时, 这意味着此线程刚刚完成了以下 AQS 内部动作: 释放 `ReentrantLock` (state CAS 回 0), 自身 `Node` 被追加到 `notFull` 的单向条件队列, `LockSupport.park()` 使线程进入 `WAITING` 状态. **整个过程消费者完全不受干扰**, 两个条件队列的物理隔离在这里展示得淋漓尽致.

**要点二: `notEmpty.signal()` 的乾坤转移.** 当一个生产者成功 `put()` 后, 你看到的下一行往往是某个消费者开始 `take()`. 这是因为 `put()` 末尾调用了 `notEmpty.signal()`, AQS 将某个沉睡在 `notEmpty` 条件队列里的消费者节点, 无声无息地转移到了 AQS 同步队列尾部. 消费者并非立刻运行, 而是在抢锁成功后才真正执行 `take()` 逻辑.

**要点三: `tryLock()` 的防死卡保护.** 主线程的 `tryLock(2, TimeUnit.SECONDS)` 展示了 `synchronized` 永远无法实现的弹性控制. 在高并发系统中, 这种模式可以将"无限等锁"转化为"超时降级", 有效防止因单点锁竞争导致整个调用链雪崩.

**要点四: `while` 循环而非 `if` 判断.** 代码中 `put()` 和 `take()` 的等待条件使用了 `while (count == items.length)` 而非 `if`. 这是并发编程的**黄金守则**, 用来防范**虚假唤醒 (Spurious Wakeup)** —— 线程可能在没有被显式 `signal()` 的情况下从 `await()` 中醒来. 用 `while` 确保醒来后重新检查条件, 是工业级安全代码的必备范式.

---

## 6. 附录: 忘记手动释放与死锁的两大显式锁生产翻车 CR

### 6.1 忘记在 finally 块中释放锁导致系统运行两分钟直接永久卡死

**翻车代码 (绝对禁止出现在任何生产代码中):**

```java
// ❌ 危险写法: unlock() 没有被 finally 保护
public void processOrder(Order order) {
    lock.lock();
    // 假设 order 为 null, 下面这行抛出 NullPointerException
    String result = order.getProductName().toUpperCase();
    // ← 异常在此处抛出, 程序直接跳出方法, 下面的 unlock 永远不会执行!
    lock.unlock(); // 永远无法到达的代码
}
```

**事故现场还原:** `NullPointerException` 在 `lock.lock()` 之后、`lock.unlock()` 之前抛出. 异常沿调用栈向上传播, `unlock()` 这行代码被完全跳过. 这把 `ReentrantLock` 的 `state` 永远停留在 1, 独占线程永远记录为已崩溃的线程. **此后所有调用 `processOrder()` 的线程, 全部在 AQS 同步队列里无限期石化, 系统资源被耗尽, 直至服务完全无响应.**

**优雅重构 (工业金牌范式):**

```java
// ✅ 正确写法: lock() 在 try 外, unlock() 焊死在 finally 内
public void processOrder(Order order) {
    lock.lock(); // 在 try 块外获取锁
    try {
        // 无论此处发生任何异常, finally 都必然执行
        String result = order.getProductName().toUpperCase();
        System.out.println("处理结果: " + result);
    } finally {
        lock.unlock(); // 铁律: 锁的释放永远在 finally 里, 绝无例外
    }
}
```

**`finally` 块的物理保证:** Java 语言规范明确规定, `finally` 块在正常返回、任何异常抛出、甚至 `return` 语句执行前都会被执行. 将 `unlock()` 置于 `finally` 内, 是 **100% 保证锁被释放的唯一可靠手段**.

### 6.2 错误在 lock 动作前置于 try 大括号内部引发反向释放雷区

**翻车代码 (另一个高频陷阱):**

```java
// ❌ 危险写法: lock() 被错误地放在了 try 块内部的第一行
public void updateInventory(int delta) {
    try {
        lock.lock(); // ← 错误! lock() 在 try 块内部
        inventory += delta;
    } finally {
        lock.unlock(); // ← 危险! 如果 lock() 本身抛异常, 此处会引发二次爆炸
    }
}
```

**事故现场还原:** 假设 `lock.lock()` 在极端情况下 (如线程被中断且锁实现存在 bug) 抛出异常, 程序立刻跳入 `finally` 块执行 `lock.unlock()`. 但问题在于: **当前线程根本没有成功持有这把锁!** 对一把自己并未持有的 `ReentrantLock` 调用 `unlock()`, 会立刻抛出 **`IllegalMonitorStateException`**. 这个二次异常会完全覆盖、吞噬掉原始的 `lock()` 异常, 导致排查人员完全无从溯源真实的错误根因.

更严重的场景: 即使 `lock()` 正常执行, 这种写法在语义上也存在歧义 —— 它无法向代码阅读者清晰传达"只有成功拿到锁才会进入 try 块"这一意图.

**优雅重构 (JUC 框架内部亲身践行的最严谨工业规约):**

```java
// ✅ 正确写法: lock() 严格贴在 try 块的外侧上方
public void updateInventory(int delta) {
    lock.lock(); // ← 必须在 try 块外部! 只有成功拿到锁才进入 try
    try {
        // 到达此处, 100% 确认持锁成功, finally 的 unlock() 有意义
        inventory += delta;
    } finally {
        lock.unlock(); // 持锁者才有资格解锁, 语义清晰, 无二次爆炸风险
    }
}
```

**标准结构的三重保障:**

- **保障一:** `lock()` 在 `try` 外, 若 `lock()` 本身抛异常, `finally` 不会执行 `unlock()`, 不会引发 `IllegalMonitorStateException`.
- **保障二:** 进入 `try` 块意味着一定持锁成功, `finally` 里的 `unlock()` 调用永远合法.
- **保障三:** `try` 块内任意位置的异常都能被 `finally` 兜底, 锁的释放有绝对保证.

---

## 总结: AQS 知识体系一览

```
                    ┌─────────────────────────────────────────────┐
                    │       AbstractQueuedSynchronizer (AQS)       │
                    │                                             │
                    │  volatile int state  ←──── CAS 原子操作    │
                    │                                             │
                    │  双向 CLH 同步队列 (Sync Queue)              │
                    │  Head(哨兵) ↔ Node ↔ Node ↔ ... ↔ Tail     │
                    │                                             │
                    │  Condition 单向条件队列 (Condition Queue)    │
                    │  firstWaiter → Node → Node → ... → null     │
                    └──────────────────┬──────────────────────────┘
                                       │ 继承/组合
              ┌────────────────────────┼────────────────────────┐
              │                        │                        │
    ┌─────────▼──────────┐  ┌──────────▼─────────┐  ┌──────────▼────────┐
    │   ReentrantLock    │  │     Semaphore       │  │  CountDownLatch   │
    │  NonfairSync (默认) │  │  (state=许可证数量)  │  │  (state=倒计数)   │
    │  FairSync          │  └────────────────────┘  └───────────────────┘
    └────────────────────┘
              │
    ┌─────────▼──────────┐
    │     Condition      │ → await(): 释放锁, 节点入条件队列, park()
    │  (ConditionObject) │ → signal(): 节点从条件队列转移到同步队列
    └────────────────────┘
```

| 核心概念 | 一句话本质 |
|---|---|
| **`volatile state`** | 并发世界的裁判哨声, 0 代表空闲, N 代表持锁/重入深度 |
| **CAS** | CPU 级别的原子"判断+修改"指令, 无锁并发的基石 |
| **CLH 同步队列** | 抢锁失败者的有序等待室, 双向链表保证 O(1) 入队和定向唤醒 |
| **`LockSupport.park/unpark`** | 精准的线程冬眠与唤醒手术刀, 无需持有 Monitor |
| **非公平锁** | 允许插队, 最大化吞吐量, 生产环境默认首选 |
| **公平锁** | 严格 FIFO, 消灭线程饥饿, 以吞吐量换取公平性 |
| **Condition 条件队列** | 独立的单向等待室, signal() 将节点迁回同步队列参与竞锁 |
| **`try-finally` 铁律** | 显式锁的生命保障线, 任何情况下都必须释放锁 |

> **JDK 版本说明:** 本文所有内容基于 **JDK 21 LTS**. `ReentrantLock` 和 `AQS` 核心机制自 **Java 5** 引入后持续演进. JDK 9 引入 **`VarHandle`** (正式标准化于 **Java 9**) 替代了早期 AQS 中基于 `Unsafe` 的 CAS 操作, 使底层原子操作更加安全和规范. JDK 21 引入的**虚拟线程 (Virtual Threads)** (预览于 **Java 19**, 正式标准化于 **Java 21**, 详见 **JEP 444**) 在阻塞语义上有重大变化: 虚拟线程在调用 `ReentrantLock.lock()` 时, 底层会触发虚拟线程的卸载 (unmount) 而非平台线程的阻塞, 极大提升了高并发场景下的线程资源利用率, 是未来并发编程模型演进的重要方向.
