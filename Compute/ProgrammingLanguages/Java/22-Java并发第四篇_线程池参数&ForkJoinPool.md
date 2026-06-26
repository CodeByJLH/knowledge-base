# Java 并发狂飙: 线程池七大参数肉搏战与 ForkJoinPool 工作窃取全景指南

> **Java Concurrency Vol.3: ThreadPoolExecutor 7 Parameters & ForkJoinPool Work-Stealing Inside**
>
> 基于 **JDK 21 LTS** | 面向工业级生产实战 | 彻底告别概念堆砌

---

## 1. 工业级劳务派遣: 频繁 `new Thread()` 的毁灭性代价与线程池本质

### 1.1 频繁创建原生线程的系统灾难

想象一家工厂, 每来一个订单就跑去人才市场临时招一个工人, 订单完成立刻开除. 这种做法在小规模下勉强可行, 但一旦面对洪峰流量, 就是系统级自杀.

**裸奔 `new Thread()` 的三大毁灭性代价:**

**代价一: 内核资源的高昂创建成本.** 每一次 `new Thread()` 都需要操作系统进行内核态切换, 为新线程分配独立的栈内存 (JVM 默认每个线程栈空间约 **512KB ~ 1MB**). 一万个请求涌来就创建一万个线程, 光是线程栈就能瞬间榨干数 GB 内存.

**代价二: 上下文切换的 CPU 内耗.** 当线程数量远超 CPU 核心数时, 操作系统调度器需要在海量线程间疯狂切换. 每次上下文切换都要保存和恢复寄存器、程序计数器等状态, 这些切换本身消耗的 CPU 时间甚至会超过真正执行业务逻辑的时间, 最终导致系统吞吐量断崖式下跌.

**代价三: 生命周期管理的彻底失控.** 裸奔线程无法统一监控、限流和熔断. 当第 9999 个线程因异常崩溃时, 没有任何兜底机制, 故障会像多米诺骨牌一样蔓延.

```java
// 典型的灾难性写法 — 每个请求都 new 一个线程
for (int i = 0; i < 10000; i++) {
    new Thread(() -> handleRequest()).start(); // 服务器会在这里原地暴毙
}
```

### 1.2 工业级解耦的终极防线: 线程池大仓库

线程池的本质是一个**对象池 (Object Pool)** 设计模式的线程级实现. 它的核心哲学极其简单而优雅: **线程不再是用完即扔的一次性筷子, 而是循环使用的精钢餐具.**

线程池内部常驻着一批"核心员工"线程. 当任务到来时, 不再创建新线程, 而是将任务放入一个**工作队列 (Work Queue)** 中. 这些核心员工线程会在一个无限循环里不断地从队列里领取任务、执行任务、领取下一个任务 —— 如此往复, 永不销毁.

**这一机制带来了三大工业级红利:**

- **线程百分之百复用**: 彻底消灭了创建和销毁线程的开销.
- **全局并发上限管控**: 通过参数精确控制最大线程数, 服务器资源永远在可控范围内.
- **任务解耦与异步缓冲**: 生产者只负责提交任务, 消费者 (线程) 只负责执行, 队列天然地平滑了流量波峰.

---

## 2. 【绝对核心重炮】肉搏战: 彻底扒开 `ThreadPoolExecutor` 的 7 大硬核参数

### 2.1 七大参数全景物理拆解

`ThreadPoolExecutor` 的完整构造方法签名如下. 这 7 个参数就是线程池的"基因密码", 每一个都牵动着整个调度系统的生死:

```java
public ThreadPoolExecutor(
    int             corePoolSize,       // 参数 1: 核心线程数
    int             maximumPoolSize,    // 参数 2: 最大线程数
    long            keepAliveTime,      // 参数 3: 空闲存活时间
    TimeUnit        unit,               // 参数 4: 时间单位
    BlockingQueue<Runnable> workQueue,  // 参数 5: 任务工作队列
    ThreadFactory   threadFactory,      // 参数 6: 线程工厂
    RejectedExecutionHandler handler    // 参数 7: 拒绝策略
)
```

下面用"外包公司运营"这个物理比喻, 把每一个参数彻底讲透:

---

**`corePoolSize` — 核心线程数 (正式员工编制)**

这是公司的"铁饭碗员工"总数. 哪怕整个下午没有一个任务进来, 这几个核心线程依然会在线程池内部空转待命, **绝对不会被销毁**. 它们是线程池的最低保障战斗力.

> 工厂比喻: 就算今天零订单, 工厂也要给这几个"在编工人"发工资, 因为他们随时准备开工, 不能让客户等.

---

**`maximumPoolSize` — 最大线程数 (正式工 + 临时工上限)**

这是整个线程池中**所有线程数量的绝对上限**, 包含核心线程 + 临时扩充线程. 当双十一大促来临、核心员工全部满载、任务队列也已塞满时, 线程池才被允许突破 `corePoolSize`, 继续招募临时工, 直到总数触碰 `maximumPoolSize` 这条红线.

> 工厂比喻: 正常时期最多 10 个正式员工. 大促期间可以临时再招 5 个外包, 但公司总人数绝对不超过 15 个 (maximumPoolSize = 15).

**`maximumPoolSize` 必须 >= `corePoolSize`**, 否则构造时直接抛出 `IllegalArgumentException`.

---

**`keepAliveTime` — 空闲存活时间 (临时工裁员计时器)**

当并发洪峰退去, 那些被临时招募的扩充线程一旦空闲下来, 就开始倒计时. 超过 `keepAliveTime` 还没有新任务分配, 它们就会被线程池**无情裁员销毁**, 直到线程总数收缩回 `corePoolSize`.

> 特别说明: 通过调用 `executor.allowCoreThreadTimeOut(true)`, 可以让核心线程也遵守这个超时规则, 实现完全弹性的"零碳待机"模式, 适合任务非常稀疏的场景.

---

**`unit` — 时间单位**

`keepAliveTime` 的物理量纲. 使用 **`TimeUnit`** 枚举指定, 常用值为 `TimeUnit.SECONDS` 和 `TimeUnit.MILLISECONDS`. 生产环境通常设置为秒级.

---

**`workQueue` — 任务工作队列 (待办工作区)**

这是线程池架构中最能影响系统行为的核心组件. 当所有核心线程都在忙碌时, 新来的任务不会立刻触发线程扩容, 而是先被放进这个队列里耐心排队. JDK 提供了三种工业级选择:

| 队列类型 | 容量特性 | 适用场景 | 生产风险 |
|---|---|---|---|
| **`ArrayBlockingQueue`** | 有界, 必须手动指定容量 | **工业级首选**, 强制流控 | 无 OOM 风险 |
| **`LinkedBlockingQueue`** | 默认无界 (`Integer.MAX_VALUE`) | 慎用! | **OOM 高危区** |
| **`SynchronousQueue`** | 容量为零, 任务直接移交 | `CachedThreadPool` 场景 | 无缓冲, 需谨慎 |

> 生产红线: **永远使用 `ArrayBlockingQueue` 并指定明确的容量上限**, 这是防止任务队列无限膨胀导致 OOM 的第一道防线.

---

**`threadFactory` — 线程工厂 (人力资源部)**

每当线程池需要创建一个新线程时, 都会委托 `ThreadFactory` 来完成这件事. 大厂标准做法是自定义线程工厂, 给每个线程赋予**业务语义化的命名** (如 `order-processor-1`), 方便在 JVM 线程 Dump 和监控大盘里快速定位问题.

```java
// 生产级线程工厂: 使用 JDK 21 的 Thread.ofVirtual() 风格命名 (仅示意, 见下文)
ThreadFactory namedFactory = new ThreadFactory() {
    private final AtomicInteger count = new AtomicInteger(0);

    @Override
    public Thread newThread(Runnable r) {
        Thread t = new Thread(r);
        t.setName("order-processor-" + count.incrementAndGet());
        t.setDaemon(false); // 非守护线程, 确保任务执行完毕再退出 JVM
        return t;
    }
};
```

> **JDK 版本说明**: `Thread.Builder` 接口和 `Thread.ofPlatform()` / `Thread.ofVirtual()` 工厂方法随**虚拟线程 (Virtual Threads)** 一同引入. 虚拟线程在 **Java 19 首次以 Preview 形式提出**, 在 **Java 21 LTS 正式标准化 (Standardized)**.

---

**`handler` — 拒绝策略 (终极熔断器)**

这是最容易被初学者忽视、却在生产事故中出现频率最高的参数. 当工作队列已满且线程数已达到 `maximumPoolSize` 时, 线程池会触发拒绝策略. 具体的四种策略将在第 3 章中深度拆解.

---

### 2.2 线程池调度核心流程的"四步生死拳"

理解了 7 大参数后, 让我们像看电影分镜一样, 完整走一遍一个任务从提交到执行的物理路径:

```
提交任务 execute(task)
        │
        ▼
┌───────────────────────────────┐
│  当前线程数 < corePoolSize ?   │
└───────────────────────────────┘
        │ YES                        │ NO
        ▼                            ▼
  创建核心线程执行任务       ┌──────────────────────┐
  (第一步: 优先喂饱正式工)   │  workQueue 未满?      │
                             └──────────────────────┘
                                     │ YES            │ NO
                                     ▼                ▼
                               任务入队排队    ┌──────────────────────────┐
                               (第二步: 塞    │  线程数 < maximumPoolSize?│
                               进待办工作区)  └──────────────────────────┘
                                                      │ YES         │ NO
                                                      ▼             ▼
                                               创建临时工线程   触发拒绝策略 handler
                                               执行任务        (第四步: 熔断)
                                               (第三步: 紧急
                                               扩招临时工)
```

**第一拳 — 核心线程优先**: 任务进来, 先检查活跃线程数是否低于 `corePoolSize`. 若未满, 立刻创建一个新的核心线程来执行这个任务, 即便此时其他核心线程正处于空闲状态 (这是线程池的"贪婪扩展"策略, 尽快把核心编制填满).

**第二拳 — 任务入队排队**: 核心线程全部满载, 新任务不会立刻触发线程扩容. 任务先被塞进 `workQueue` 排队. 这是最高频的正常运行状态.

**第三拳 — 临时工紧急扩招**: `workQueue` 也已满载. 线程池检查当前总线程数是否低于 `maximumPoolSize`, 若是, 则打破常规, 紧急创建临时扩充线程来消化这个无处安放的任务.

**第四拳 — 终极熔断拒绝**: 队列满了, 最大线程数也顶到天花板了. 新任务彻底无路可走, 线程池冷酷地调用 `handler.rejectedExecution()`, 触发拒绝策略.

> 关键记忆口诀: **"核心 → 队列 → 扩容 → 拒绝"**, 四步物理拐点, 缺一不可.

---

## 3. 熔断的艺术: 拆解大厂通用的 4 大标准拒绝策略

### 3.1 四大拒绝策略的底层逻辑与应用场景

JDK 内置了四个实现了 `RejectedExecutionHandler` 接口的标准策略类, 每一个都有其独特的性格与使用场景.

---

**`AbortPolicy` — 当场斩首 (默认策略)**

这是 `ThreadPoolExecutor` 的**默认拒绝策略**. 它的行事风格最为简单粗暴: 直接抛出 `RejectedExecutionException` 运行时异常, 用一个惨烈的报错向整个调用链条大声宣告: "系统已超载, 我拒绝接单!"

```java
// AbortPolicy 核心源码 (节选 JDK 21)
public static class AbortPolicy implements RejectedExecutionHandler {
    public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
        throw new RejectedExecutionException("Task " + r.toString()
                + " rejected from " + e.toString());
    }
}
```

- **适用场景**: 对任务丢失零容忍的核心业务链路 (如支付、下单). 异常会强制上游捕获并触发告警, 防止无声无息地丢失数据.
- **风险提示**: 调用方必须显式捕获 `RejectedExecutionException`, 否则会直接引爆上层调用栈.

---

**`CallerRunsPolicy` — 谁提交谁来干 (天然限流神器)**

线程池对提交任务的调用者说: "我实在忙不过来了, 这个任务你自己来干吧." 于是这个任务会在**提交任务的那个线程** (通常是主线程或 Tomcat 工作线程) 上直接串行执行.

```java
public static class CallerRunsPolicy implements RejectedExecutionHandler {
    public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
        if (!e.isShutdown()) {
            r.run(); // 直接在调用者线程上跑, 阻塞调用者
        }
    }
}
```

- **天才之处**: 当调用者线程被阻塞执行任务时, 它无法继续提交新任务, 这**形成了一个天然的反压 (Back-pressure) 限流机制**, 从源头上降低了任务提交速度, 保护了下游系统.
- **适用场景**: 允许任务降速但不允许任务丢失的场景, 如日志归档、报表生成等非实时业务.

---

**`DiscardPolicy` — 悄悄人间蒸发 (静默丢弃)**

线程池直接把任务扔进垃圾桶, **既不执行, 也不抛异常, 不留任何痕迹**. 任务就这样凭空消失了.

```java
public static class DiscardPolicy implements RejectedExecutionHandler {
    public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
        // 什么都不做, 任务悄无声息地消失
    }
}
```

- **适用场景**: **极度谨慎使用!** 仅适合允许丢失且无需感知的边缘数据, 如用户行为埋点日志、非关键的统计数据上报. **绝对禁止用于任何涉及资金或状态变更的业务.**

---

**`DiscardOldestPolicy` — 喜新厌旧, 插队绝杀**

线程池把工作队列里**排在最前面、等待时间最长的那个老任务**直接踢出队列丢弃, 然后将当前这个新任务放入队列插队.

```java
public static class DiscardOldestPolicy implements RejectedExecutionHandler {
    public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
        if (!e.isShutdown()) {
            e.getQueue().poll(); // 踢掉队头最老的任务
            e.execute(r);        // 重新尝试提交新任务
        }
    }
}
```

- **适用场景**: 任务具有明显时效性、新数据比旧数据更有价值的场景, 如实时行情刷新、传感器数据采集. 旧数据已经过时, 不如让位给最新的数据.
- **风险提示**: 若 `workQueue` 使用的是带有优先级的 `PriorityBlockingQueue`, 被踢掉的不一定是"最不重要"的任务, 可能引发逻辑混乱.

---

**四大策略选型一览**

| 策略 | 行为 | 是否丢任务 | 是否抛异常 | 生产首选场景 |
|---|---|---|---|---|
| **`AbortPolicy`** | 直接抛异常 | 是 | **是** | 核心支付/下单链路 |
| **`CallerRunsPolicy`** | 退回给调用者串行执行 | 否 | 否 | 通用限流降速场景 |
| **`DiscardPolicy`** | 静默丢弃 | **是** | 否 | 边缘埋点/非关键日志 |
| **`DiscardOldestPolicy`** | 踢出最老任务, 放入新任务 | **是** | 否 | 时效性强的实时数据 |

---

## 4. 压榨多核算力: `ForkJoinPool` 与工作窃取 (Work-Stealing) 算法

### 4.1 分治任务的拆解艺术

**`ForkJoinPool`** 是 Java 并发工具箱里一件极其精密的重型武器. 它自 **Java 7 正式标准化 (Standardized)**, 并在 **Java 8 成为并行流 (Parallel Streams) 的默认底层执行引擎** —— 你每次调用 `.parallelStream()`, 背后就是这台机器在轰鸣运转.

`ThreadPoolExecutor` 擅长处理大量**相互独立、颗粒度均匀**的任务. `ForkJoinPool` 则是为另一类场景而生: **将一个超大任务递归地拆解成无数个小任务, 并行计算后再汇总结果**. 这正是经典的**分治 (Divide and Conquer)** 思想在并发世界里的极致实现.

**两个核心操作:**

- **`fork()`**: 将当前任务一分为二地"劈叉", 把子任务推入线程的本地任务队列异步执行, 自己继续干剩余的活. 就像一棵任务树不断向下生长枝叶.
- **`join()`**: 等待子任务执行完毕, 拿回它的计算结果, 与当前线程的结果合并汇总. 就像树枝上的果实成熟后汇聚到主干.

`ForkJoinPool` 提供了两种任务基类:

| 基类 | 是否有返回值 | 典型用途 |
|---|---|---|
| **`RecursiveTask<V>`** | **有** | 求和、矩阵运算、数据汇总 |
| **`RecursiveAction`** | 无 | 数组排序、文件批量处理 |

### 4.2 工作窃取算法的物理内幕

这是 `ForkJoinPool` 性能碾压传统线程池的核心秘密武器.

**传统线程池的调度瓶颈:** 所有线程共享同一个任务队列. 每次取任务都需要加锁竞争, 线程数越多, 锁争抢越激烈, 吞吐量反而因此下降. 这是一个典型的**集中式瓶颈 (Centralized Bottleneck)**.

**`ForkJoinPool` 的革命性设计:**

`ForkJoinPool` 内部为**每一条工作线程都配备了一个完全独立的双端队列 (Deque, 即 Double-Ended Queue)**. 这 N 个队列互相独立, 互不干扰.

```
CPU Core 1                CPU Core 2                CPU Core 3
┌──────────┐              ┌──────────┐              ┌──────────┐
│ Thread-1  │              │ Thread-2  │              │ Thread-3  │
│ [Deque-1] │              │ [Deque-2] │              │ [Deque-3] │
│ [T4][T3]  │    窃取!     │ [T9][T8]  │              │ []        │
│ [T2][T1]◄ │◄─────────── │ [T7][T6]  │              │ 空闲!     │
└──────────┘              │ [T5]      │              └──────────┘
  Thread-1 从队头取任务      └──────────┘               Thread-3 悄悄走向
  (LIFO: 后进先出)         Thread-2 从队头取任务         Thread-2 的队尾
                           (LIFO: 后进先出)             窃取 T5 来帮忙执行
                                                        (FIFO: 先进先出)
```

**物理过程拆解:**

**步骤一 — 正常执行**: 每条线程使用**后进先出 (LIFO)** 策略从自己队列的**头部**取任务执行. LIFO 的妙处在于最新 `fork()` 出来的子任务会被立刻拾起执行, 保持任务树的深度优先遍历特性, 利于数据局部性 (Data Locality), 对 CPU 缓存友好.

**步骤二 — 工作窃取触发**: 线程 A 把自己队列里的任务全部干完了, CPU 核心即将进入闲置. 为了不浪费算力, 线程 A 化身"小偷", 随机挑选另一条正在满载运行的线程 B.

**步骤三 — 从队尾偷任务**: 线程 A 从线程 B 的**队列尾部** (而非头部) 窃取一个任务. 这个设计极其精妙:

- 线程 B 自己从头部取任务 (最新的子任务), 线程 A 从尾部偷任务 (最老的、颗粒度更大的父级任务). **两者操作不同端, 绝大多数情况下无需加锁竞争**, 只有在队列仅剩最后一个任务时才有极低概率的锁冲突.

**步骤四 — 合并与递归**: 窃取来的任务被执行完毕后, 结果通过 `join()` 链路逐层向上汇聚, 最终在根任务处得到完整的计算结果.

**工作窃取的工程价值:**
- **极致的负载均衡**: 没有任何中央调度器的参与, 纯粹依靠线程的自发行为实现动态负载均衡.
- **最小化锁竞争**: N 个独立队列 + 头尾分离操作, 将锁争用降到理论最低值.
- **多核算力压榨天花板**: 在大规模并行计算场景下, CPU 核心的利用率接近 100%.

> **`ForkJoinPool` 的黄金法则:** 它最适合**计算密集型 (CPU-Bound)** 且可递归分解的任务. 对于 I/O 密集型任务 (如大量数据库查询), 线程会频繁阻塞等待, 工作窃取的优势无法发挥, 此时应优先选择 `ThreadPoolExecutor`.

---

## 5. 实战落地: 编写一个七参数完全定制与工作窃取大任务执行项目

### 5.1 编写 Main 方法综合测试类

下面我们编写一个完整的、可直接运行的测试程序, 将本文所有核心知识点串联起来, 亲眼在控制台看见 **"核心 → 队列 → 扩容 → 拒绝"** 的四步生死拐点.

### 5.2 编写参数严密、模拟触发拒绝策略, 以及 ForkJoin 分治计算的完整步骤

**步骤一: 手动组装精准线程池** — 正式工 2 人, 最大 4 人, 队列容量 3.

> 数学预判: 该线程池最多能同时承载 `maximumPoolSize + queueCapacity = 4 + 3 = 7` 个任务不触发拒绝. 第 **8** 个任务必然触发 `AbortPolicy`.

**步骤二: 连续提交 8 个任务** — 亲眼观察四步生死拳的全程演变.

**步骤三: 编写 ForkJoin 分治任务** — 模拟计算 1 到 100,000,000 的大数字累加.

```java
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * 综合测试类: ThreadPoolExecutor 七参数联动 + ForkJoinPool 工作窃取
 * 运行环境: JDK 21 LTS
 */
public class ThreadPoolAndForkJoinApplication {

    // ──────────────────────────────────────────────
    // Part 1: ForkJoin 分治累加任务 (RecursiveTask)
    // ──────────────────────────────────────────────

    static class SumTask extends RecursiveTask<Long> {

        // 任务拆分阈值: 子任务规模小于此值时, 停止分叉, 直接计算
        private static final long THRESHOLD = 10_000L;

        private final long start;
        private final long end;

        SumTask(long start, long end) {
            this.start = start;
            this.end   = end;
        }

        @Override
        protected Long compute() {
            if ((end - start) <= THRESHOLD) {
                // 递归基: 规模足够小, 直接顺序累加
                long sum = 0;
                for (long i = start; i <= end; i++) {
                    sum += i;
                }
                return sum;
            }

            // 递归步: 从中间劈开, fork 出左半子任务, 当前线程负责右半
            long mid        = (start + end) / 2;
            SumTask left    = new SumTask(start, mid);
            SumTask right   = new SumTask(mid + 1, end);

            left.fork();                          // 将左半任务推入队列异步执行
            long rightResult = right.compute();   // 当前线程同步计算右半
            long leftResult  = left.join();       // 等待并拿回左半结果

            return leftResult + rightResult;
        }
    }

    // ──────────────────────────────────────────────
    // Part 2: 自定义线程工厂 (生产级命名规范)
    // ──────────────────────────────────────────────

    static class NamedThreadFactory implements ThreadFactory {
        private final String     prefix;
        private final AtomicInteger count = new AtomicInteger(0);

        NamedThreadFactory(String prefix) {
            this.prefix = prefix;
        }

        @Override
        public Thread newThread(Runnable r) {
            Thread t = new Thread(r);
            t.setName(prefix + "-" + count.incrementAndGet());
            t.setDaemon(false);
            return t;
        }
    }

    // ──────────────────────────────────────────────
    // Main 方法: 组装线程池 + 提交 8 个任务 + ForkJoin 计算
    // ──────────────────────────────────────────────

    public static void main(String[] args) throws Exception {

        System.out.println("═══════════════════════════════════════════════════");
        System.out.println("  Part 1: ThreadPoolExecutor 7 参数联动演示");
        System.out.println("═══════════════════════════════════════════════════");

        // 手动组装: corePoolSize=2, maximumPoolSize=4, keepAliveTime=30s,
        //           workQueue 有界队列容量=3, AbortPolicy 默认拒绝策略
        ThreadPoolExecutor executor = new ThreadPoolExecutor(
            2,
            4,
            30L,
            TimeUnit.SECONDS,
            new ArrayBlockingQueue<>(3),
            new NamedThreadFactory("order-processor"),
            new ThreadPoolExecutor.AbortPolicy()
        );

        // 连续提交 8 个任务, 观察四步生死拳的全程演变
        for (int i = 1; i <= 8; i++) {
            final int taskId = i;
            try {
                executor.execute(() -> {
                    String threadName = Thread.currentThread().getName();
                    System.out.printf("[Task-%02d] 由线程 [%s] 开始执行%n",
                            taskId, threadName);
                    try {
                        Thread.sleep(2000); // 模拟业务耗时 2 秒
                    } catch (InterruptedException e) {
                        Thread.currentThread().interrupt();
                    }
                    System.out.printf("[Task-%02d] 执行完毕%n", taskId);
                });

                System.out.printf("[主线程] Task-%02d 提交成功 | 活跃线程: %d | 队列积压: %d%n",
                        taskId,
                        executor.getActiveCount(),
                        executor.getQueue().size());

            } catch (RejectedExecutionException e) {
                // 第 8 个任务必然触发此处
                System.out.printf("[主线程] Task-%02d 被拒绝! AbortPolicy 触发 ——" +
                        " 队列已满且线程数已达上限!%n", taskId);
            }
        }

        executor.shutdown();
        executor.awaitTermination(30, TimeUnit.SECONDS);

        System.out.println("\n═══════════════════════════════════════════════════");
        System.out.println("  Part 2: ForkJoinPool 工作窃取 — 计算 1 到 1 亿累加");
        System.out.println("═══════════════════════════════════════════════════");

        // ForkJoinPool 并行度默认等于 Runtime.getRuntime().availableProcessors()
        ForkJoinPool forkJoinPool = new ForkJoinPool();

        long startTime = System.currentTimeMillis();
        Long result    = forkJoinPool.invoke(new SumTask(1, 100_000_000L));
        long elapsed   = System.currentTimeMillis() - startTime;

        System.out.printf("ForkJoin 并行计算结果: %,d%n", result);
        System.out.printf("ForkJoin 耗时: %d ms | 并行度 (核心数): %d%n",
                elapsed, forkJoinPool.getParallelism());

        // 数学验证: 高斯求和公式 n*(n+1)/2
        long expected = 100_000_000L * 100_000_001L / 2;
        System.out.printf("理论正确值: %,d | 结果校验: %s%n",
                expected, result.equals(expected) ? "✓ 正确" : "✗ 错误");

        forkJoinPool.shutdown();
    }
}
```

### 5.3 控制台打印结果与参数联动深度解读

程序运行后, 控制台将呈现以下关键日志 (时序可能因调度略有差异):

```
═══════════════════════════════════════════════════
  Part 1: ThreadPoolExecutor 7 参数联动演示
═══════════════════════════════════════════════════
[主线程] Task-01 提交成功 | 活跃线程: 1 | 队列积压: 0   ← 第一拳: 创建核心线程 #1
[主线程] Task-02 提交成功 | 活跃线程: 2 | 队列积压: 0   ← 第一拳: 创建核心线程 #2
[主线程] Task-03 提交成功 | 活跃线程: 2 | 队列积压: 1   ← 第二拳: 核心线程满, 任务入队
[主线程] Task-04 提交成功 | 活跃线程: 2 | 队列积压: 2   ← 第二拳: 继续入队
[主线程] Task-05 提交成功 | 活跃线程: 2 | 队列积压: 3   ← 第二拳: 队列打满 (容量=3)
[主线程] Task-06 提交成功 | 活跃线程: 3 | 队列积压: 3   ← 第三拳: 队列满, 创建临时工 #3
[主线程] Task-07 提交成功 | 活跃线程: 4 | 队列积压: 3   ← 第三拳: 再创建临时工 #4 (达到 max)
[主线程] Task-08 被拒绝! AbortPolicy 触发 —— 队列已满且线程数已达上限!  ← 第四拳: 熔断

[Task-01] 由线程 [order-processor-1] 开始执行
[Task-02] 由线程 [order-processor-2] 开始执行
[Task-06] 由线程 [order-processor-3] 开始执行   ← 临时工直接执行触发其创建的那个任务
[Task-07] 由线程 [order-processor-4] 开始执行   ← 同上

═══════════════════════════════════════════════════
  Part 2: ForkJoinPool 工作窃取 — 计算 1 到 1 亿累加
═══════════════════════════════════════════════════
ForkJoin 并行计算结果: 5,000,000,050,000,000
ForkJoin 耗时: 187 ms | 并行度 (核心数): 8
理论正确值: 5,000,000,050,000,000 | 结果校验: ✓ 正确
```

**拐点深度复盘:**

**Task-01 ~ Task-02**: 两个任务依次触发核心线程的创建. 此阶段活跃线程数从 0 → 2, 队列积压为 0. 这是"填满正式工编制"阶段.

**Task-03 ~ Task-05**: 核心线程全部满载 (正在执行 Task-01 和 Task-02 的 2 秒睡眠). 后续任务开始顺序入队. 队列积压从 1 → 2 → **3 (队列打满)**. 这是最常见的"缓冲消化"阶段.

**Task-06 ~ Task-07**: 队列已无空位. 线程池突破 `corePoolSize` 限制, 紧急创建临时扩充线程. 注意: **临时工线程不会去队列里取任务, 而是直接执行触发了它创建的那个任务** (Task-06 和 Task-07). 活跃线程数从 2 → 3 → **4 (达到 maximumPoolSize)**.

**Task-08**: 队列满 (积压 3) + 线程数到顶 (活跃 4). 线程池无路可走, `AbortPolicy` 冷酷地抛出异常. **这就是生产环境触发告警的黄金时刻.**

> 关键认知校正: 初学者常误以为任务 3 会创建临时线程. 真正的触发顺序是: **队列先于临时线程被填充**. 只有队列满了, 才会触发临时扩容. 这与"银行开新窗口"的直觉相反, 但这正是 JDK 的设计取舍: 优先利用有界缓冲来平滑突发流量.

---

## 6. 附录: 乱用工具类导致线上崩溃的两大线程池核心 CR

### 6.1 贪图省事调用 `Executors` 快捷键导致高并发下直接内存撑爆 OOM

**问题代码 — 线上 OOM 定时炸弹:**

```java
// ❌ 致命错误: 使用 Executors 快捷键创建线程池
public class OrderService {

    // 看起来人畜无害, 实则是 OOM 定时炸弹
    private static final ExecutorService pool =
            Executors.newFixedThreadPool(10);

    public void processOrder(OrderRequest request) {
        pool.submit(() -> doHeavyWork(request));
    }
}
```

**为什么这是定时炸弹?** 打开 JDK 源码, `Executors.newFixedThreadPool(10)` 的底层实现是:

```java
// JDK 源码 (节选)
public static ExecutorService newFixedThreadPool(int nThreads) {
    return new ThreadPoolExecutor(
        nThreads, nThreads,
        0L, TimeUnit.MILLISECONDS,
        new LinkedBlockingQueue<Runnable>()  // 容量默认为 Integer.MAX_VALUE = 21 亿!
    );
}
```

`LinkedBlockingQueue` 的无参构造默认容量为 `Integer.MAX_VALUE` (约 **21 亿**). 双十一大促流量来袭时, 10 个线程处理速度追不上提交速度, 任务会以每秒数千个的速度疯狂堆积进这个"无底洞"队列. 队列中每个任务对象本身就占用堆内存, 随着积压量指数级增长, JVM 堆被彻底榨干, `OutOfMemoryError: Java heap space` 轰然爆发.

**优雅重构 — 大厂生产红线标准:**

```java
// ✅ 工业级标准: 手动 new ThreadPoolExecutor, 所有参数白纸黑字
public class OrderService {

    private static final ThreadPoolExecutor ORDER_POOL = new ThreadPoolExecutor(
        10,                                    // corePoolSize: 10 个正式工
        20,                                    // maximumPoolSize: 最多扩到 20 个
        60L,                                   // keepAliveTime: 临时工 60 秒无活即裁
        TimeUnit.SECONDS,
        new ArrayBlockingQueue<>(500),         // 有界队列: 最多缓冲 500 个待处理订单
        new NamedThreadFactory("order-pool"),  // 语义化命名, 便于线程 Dump 排查
        new ThreadPoolExecutor.CallerRunsPolicy() // 拒绝时: 退回调用者执行, 天然限流
    );

    public void processOrder(OrderRequest request) {
        ORDER_POOL.submit(() -> doHeavyWork(request));
    }
}
```

**重构要点:**
- `ArrayBlockingQueue(500)`: 队列容量上限**白纸黑字**, 任何时候积压超过 500 立刻触发拒绝策略.
- `CallerRunsPolicy`: 拒绝时退回主线程串行执行, 形成天然反压, 保护数据库等下游资源.
- 语义化线程名: 线上出现 CPU 飙升时, 通过 `jstack` 命令秒速定位是哪个业务池出了问题.

---

### 6.2 错误使用自定义拒绝策略导致业务主线程死锁卡死

**问题代码 — 自定义拒绝策略埋入无限循环陷阱:**

```java
// ❌ 致命错误: 在拒绝策略内部再次调用 executor.submit(), 构成递归死锁
public class BadRejectionHandler implements RejectedExecutionHandler {

    private final ThreadPoolExecutor executor;

    public BadRejectionHandler(ThreadPoolExecutor executor) {
        this.executor = executor;
    }

    @Override
    public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
        // 地狱陷阱: 线程池满了 → 触发此方法 → 再次 submit → 再次被拒绝
        //           → 再次触发此方法 → 无限递归, 调用栈溢出或主线程永久阻塞
        executor.submit(r);  // StackOverflowError 或永久挂起在这里
    }
}
```

更隐蔽的变体: 在拒绝策略中调用带有超时等待的阻塞方法:

```java
// ❌ 另一种变体: 在拒绝策略中死等, 阻塞主线程
@Override
public void rejectedExecution(Runnable r, ThreadPoolExecutor e) {
    try {
        // 试图等待队列腾出空间, 但主线程被阻塞后无法处理其他请求
        // 若队列消费速度慢于生产速度, 系统将全面停摆
        e.getQueue().put(r); // BlockingQueue.put() 会无限阻塞直到有空位
    } catch (InterruptedException ex) {
        Thread.currentThread().interrupt();
    }
}
```

**优雅重构 — 安全的自定义拒绝策略模板:**

```java
// ✅ 工业级标准: 安全的自定义拒绝策略
public class SafeRejectionHandler implements RejectedExecutionHandler {

    private static final Logger log =
            LoggerFactory.getLogger(SafeRejectionHandler.class);

    @Override
    public void rejectedExecution(Runnable r, ThreadPoolExecutor executor) {
        // 第一步: 立刻打印告警日志, 触发监控大盘报警
        log.warn("[线程池熔断] 任务被拒绝 | 活跃线程: {} | 队列积压: {} | 任务: {}",
                executor.getActiveCount(),
                executor.getQueue().size(),
                r.toString());

        // 第二步: 若线程池未关闭, 退回给调用者线程串行执行 (CallerRunsPolicy 的精髓)
        if (!executor.isShutdown()) {
            r.run(); // 在调用者线程上直接执行, 不递归提交, 不阻塞等待
        }
        // 若线程池已关闭 (如优雅停机阶段), 则静默丢弃, 避免雪上加霜
    }
}
```

**或者, 直接使用 JDK 内置的 `CallerRunsPolicy` 即可覆盖 90% 的生产场景:**

```java
// ✅ 最简洁的工业级方案: 直接使用 CallerRunsPolicy
ThreadPoolExecutor executor = new ThreadPoolExecutor(
    10, 20, 60L, TimeUnit.SECONDS,
    new ArrayBlockingQueue<>(500),
    new NamedThreadFactory("biz-pool"),
    new ThreadPoolExecutor.CallerRunsPolicy() // 天然安全, 无任何副作用
);
```

**重构要点:**
- **绝对禁止**在拒绝策略内部再次调用 `executor.submit()` 或 `executor.execute()`.
- **绝对禁止**在拒绝策略内部调用任何无限期阻塞操作 (`put()`, `take()`, `await()` 无超时版本等).
- 自定义拒绝策略的职责应当极其单纯: **记录日志 + 降级处理 (如退回串行执行或丢弃)**, 二者取其一即可.

---

## 附: 核心知识点速查卡

| 知识点 | 核心结论 |
|---|---|
| **线程池调度四步口诀** | 核心线程 → 任务队列 → 临时扩容 → 拒绝策略 |
| **队列选型红线** | 生产环境必须使用 `ArrayBlockingQueue` 并指定明确容量上限 |
| **`Executors` 快捷键** | 禁止在生产环境使用, 底层无界队列是 OOM 定时炸弹 |
| **拒绝策略首选** | `CallerRunsPolicy` 兼顾安全性与限流效果, 适用性最广 |
| **`ForkJoinPool` 适用场景** | CPU 密集型分治计算; I/O 密集型场景优先使用 `ThreadPoolExecutor` |
| **工作窃取核心设计** | 每线程独立 Deque + 头取尾偷 = 最小化锁竞争 + 极致负载均衡 |
| **`ForkJoinPool` 正式标准化** | **Java 7 Standardized**, Java 8 成为 Parallel Streams 底层引擎 |
| **虚拟线程 Thread.ofVirtual()** | **Java 19 Preview**, **Java 21 LTS Standardized** |
