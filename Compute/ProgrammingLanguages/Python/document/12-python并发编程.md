# 第十二章: Python 并发编程的艺术与现实

> **作者视角**: 本章不是官方文档的复述。这是一次架构评审——我们将逐一审判每一个并发决策背后的代价与收益。读完本章, 你应该能在白板前自信地解释为什么 Instagram 用 asyncio, 而科学计算库用 multiprocessing。

---

## 12.1 在动手之前: 并发的本质是什么?

并发 (Concurrency) 与并行 (Parallelism) 是两个经常被混淆的概念。在进入 Python 具体实现之前, 必须先从操作系统层面厘清它们。

- **并发**: 逻辑上的"同时处理多件事"。在单核 CPU 上, 通过任务切换制造多任务的幻觉。时间维度上是交错执行的。
- **并行**: 物理上的"真正同时执行"。需要多核 CPU, 多个任务在同一时刻真正在不同核心上运算。

```
并发 (单核):  任务A ──┐  任务B ──┐  任务A ──┐  任务B ──
             [CPU]  切换  [CPU]  切换  [CPU]  切换  [CPU]

并行 (多核):  任务A ─────────────────────── (核心 0)
             任务B ─────────────────────── (核心 1)
```

Python 的三种并发模型——Threading、Multiprocessing、Asyncio——分别对应不同的实现哲学, 而它们的选择边界, 正是由一个臭名昭著的设计决策划定的: **GIL**。

---

## 12.2 GIL: 房间里的大象

### 12.2.1 GIL 是什么?

GIL (Global Interpreter Lock, 全局解释器锁) 是 CPython 解释器内部的一把互斥锁 (Mutex)。它的规则极其简单:

> **在任意时刻, 只允许一个线程持有 GIL, 也就是说, 只有一个线程在执行 Python 字节码。**

这意味着, 即使你的机器有 32 个 CPU 核心, 即使你启动了 32 个 Python 线程, 在任意一个时钟周期内, 只有 1 个线程在真正工作。其余 31 个线程都在等待 GIL。

### 12.2.2 为什么 GIL 存在? ——历史债务与工程权衡

GIL 的存在不是设计失误, 而是一个**极其务实的工程决策**, 产生于 1991 年 Python 诞生初期。

**根本原因: CPython 的内存管理依赖引用计数 (Reference Counting)**

```python
# 在 CPython 内部, 每个 Python 对象的 C 结构体大致如下:
# typedef struct _object {
#     Py_ssize_t ob_refcnt;   <-- 引用计数器, 这是关键
#     PyTypeObject *ob_type;
# } PyObject;

a = []   # ob_refcnt = 1
b = a    # ob_refcnt = 2  (两个变量指向同一对象)
del a    # ob_refcnt = 1
del b    # ob_refcnt = 0  --> 触发 __del__, 内存被释放
```

**问题**: `ob_refcnt` 的读-改-写 (Read-Modify-Write) 不是原子操作。如果两个线程同时对同一个对象增减引用计数, 就会产生竞态条件 (Race Condition), 导致对象被提前释放 (use-after-free) 或内存泄漏。

**GIL 的解决方案**: 用一把全局大锁, 保证同一时刻只有一个线程在操作任何 Python 对象。简单、粗暴、有效。

**为什么 2024 年它还在?**

移除 GIL 需要对 CPython 的整个对象模型和内存管理系统进行外科手术级别的重构。历史上有过多次尝试 (Gilectomy 项目), 都因为单线程性能下降 20%~40% 而被放弃。社区对"移除 GIL 后的 Python 在单线程场景下变慢"的接受度极低。

**注**: Python 3.13 引入了实验性的 No-GIL 构建选项 (PEP 703), 这是一个重要的里程碑, 但默认构建仍然保留 GIL。

### 12.2.3 GIL 的实际影响

```
GIL 的影响:

CPU 密集型 (多线程):
  线程 1:  [运行字节码] --> [释放GIL] --> [等待GIL...等待...] --> [运行字节码]
  线程 2:  [等待GIL...] --> [获取GIL, 运行字节码] --> [释放GIL] --> [等待GIL...]
  结果: 总吞吐量 ≈ 单线程, 还多了 GIL 争抢的开销。性能可能更差!

I/O 密集型 (多线程):
  线程 1:  [运行字节码] --> [发起I/O, 释放GIL] --> .....(等待I/O).... --> [获取GIL, 处理结果]
  线程 2:  [等待GIL] --> [获取GIL, 运行字节码] --> [发起I/O, 释放GIL]
  结果: 当线程等待 I/O 时主动释放 GIL, 其他线程得以运行。有效!
```

这就是 Threading 在 I/O 密集型任务中有效、在 CPU 密集型任务中无效的底层原因。

---

## 12.3 CPU-bound vs I/O-bound: 并发模型选择的第一道分叉

在选择任何并发方案之前, 你必须先回答这个问题: **你的瓶颈在哪里?**

### 12.3.1 CPU 密集型 (CPU-bound)

任务的执行时间主要消耗在 CPU 计算上。增加 CPU 核心数可以线性提升吞吐量。

**特征**: 大量数学运算、图像处理、视频编解码、机器学习训练、密码学运算。

**时间花在哪**: CPU 执行指令上。等待的是 CPU 时间片。

**证明**:

```python
import time

def cpu_bound_task(n):
    """一个纯 CPU 密集型任务: 计算从 1 到 n 的所有整数的平方和。"""
    total = 0
    for i in range(n):
        total += i * i  # 每次循环都在做 CPU 运算, 没有任何 I/O 等待
    return total

start = time.time()
cpu_bound_task(10_000_000)  # 1000 万次迭代
cpu_bound_task(10_000_000)
print(f"串行耗时: {time.time() - start:.2f}s")
# 在多线程下跑这两个任务, 耗时几乎相同, 因为 GIL 让它们串行执行
```

### 12.3.2 I/O 密集型 (I/O-bound)

任务的执行时间主要消耗在等待 I/O 操作完成上。CPU 大部分时间是空闲的。

**特征**: 网络请求 (HTTP/gRPC)、数据库查询、文件读写、DNS 解析。

**时间花在哪**: 等待网络包、等待磁盘寻道、等待数据库锁。CPU 是闲的。

**核心洞察**: 在等待 I/O 的时间里, CPU 完全可以去处理其他任务。并发的本质价值, 就是榨干这段"等待时间"。

```
I/O 密集型任务的时间分布:
  [CPU: 构建请求 5ms] --> [等待服务器响应: 200ms] --> [CPU: 解析响应 3ms]
                              ↑
                        这 200ms, CPU 在睡觉
                        并发的价值: 让 CPU 在这 200ms 里处理其他请求
```

---

## 12.4 三种并发模型深度解析

### 12.4.1 Threading (多线程): 共享内存的双刃剑

Python 的 `threading` 模块基于操作系统原生线程 (OS Threads) 实现。所有线程**共享同一个进程的内存空间**。

**生命周期**: `Thread` 对象创建 → `start()` 调用 (OS 创建原生线程) → `run()` 执行 → 线程函数返回 (线程终止) → `join()` 等待回收。

```python
import threading
import time
import queue

# ==============================================================
# 示例: 多线程生产者-消费者模型
# 注意: 此代码故意展示了"有保护"和"无保护"两种状态的对比
# ==============================================================

# --- 共享状态 (Race Condition 高风险区) ---
# 警告: 下面这个 counter 是线程不安全的。在真实场景中, += 操作并非原子操作。
# 它在字节码层面分解为: LOAD, BINARY_ADD, STORE 三步。
# GIL 可能在 LOAD 之后、STORE 之前被另一个线程抢走, 导致更新丢失。
unsafe_counter = 0

# --- 线程安全的共享状态 ---
safe_counter = 0
lock = threading.Lock()  # 互斥锁: 同一时刻只允许一个线程进入临界区

# --- 线程安全的通信通道 ---
# queue.Queue 内部已经用 threading.Lock 保护了所有操作, 是线程安全的。
task_queue = queue.Queue(maxsize=10)  # 最多缓存 10 个任务, 防止生产者无限堆积


def producer(queue_obj, num_tasks):
    """
    生产者线程函数: 负责生成任务并放入队列。
    生命周期点: 此函数的开始即线程开始执行, 函数返回即线程终止。
    """
    thread_name = threading.current_thread().name  # 获取当前线程名, 用于日志
    for i in range(num_tasks):
        task = f"task-{i}"
        # queue.put() 是阻塞调用: 如果队列已满 (maxsize=10), 线程会在此处挂起,
        # 等待消费者取走任务后再继续。这是一个天然的背压 (Back-pressure) 机制。
        queue_obj.put(task)
        print(f"[{thread_name}] 生产了: {task}")
        time.sleep(0.05)  # 模拟生产间隔

    # 生产完毕后, 放入哨兵值 (Sentinel), 通知消费者没有更多任务了。
    # 如果有 N 个消费者, 需要放 N 个 None。
    queue_obj.put(None)
    print(f"[{thread_name}] 生产完毕, 放入哨兵值。")


def consumer(queue_obj, consumer_id):
    """
    消费者线程函数: 持续从队列取任务并处理。
    生命周期点: 收到 None 哨兵值时, 函数返回, 线程终止。
    """
    thread_name = threading.current_thread().name
    while True:
        # queue.get() 是阻塞调用: 如果队列为空, 线程会在此处挂起, 等待生产者放入任务。
        # 这是线程安全的阻塞等待, 不会忙等 (Busy-waiting) 浪费 CPU。
        task = queue_obj.get()

        if task is None:
            # 收到哨兵值, 退出循环, 线程即将终止。
            # 注意: 要把 None 重新放回队列, 以通知其他消费者 (如果有的话)。
            # 本例只有一个消费者, 所以直接退出。
            print(f"[{thread_name}] 收到哨兵, 退出。")
            break

        # --- 临界区 (Critical Section) ---
        # 使用 with lock: 确保 lock.acquire() 和 lock.release() 成对调用,
        # 即使 with 块内部抛出异常也能正确释放锁, 防止死锁 (Deadlock)。
        with lock:
            # Race Condition 风险点: 如果没有 lock 保护, 多个线程可能同时读取
            # safe_counter 的旧值, 各自加 1 后写回, 导致更新丢失。
            global safe_counter
            safe_counter += 1  # 在锁的保护下, 这个操作是安全的
        # --- 临界区结束, 锁自动释放 ---

        print(f"[{thread_name}] 消费了: {task}, 当前计数: {safe_counter}")
        time.sleep(0.1)  # 模拟处理耗时 (I/O 密集型的典型场景)

        # 通知队列, 本任务已处理完毕。这对 queue.join() 的正确工作至关重要。
        queue_obj.task_done()


if __name__ == "__main__":
    # --- 创建并启动线程 ---
    # threading.Thread(target=..., args=...) 创建线程对象, 但线程尚未启动。
    producer_thread = threading.Thread(
        target=producer,
        args=(task_queue, 5),  # 生产 5 个任务
        name="Producer-1",
        daemon=True  # 守护线程: 主线程退出时, 守护线程会被强制终止。
                     # 适用于后台服务类线程。非守护线程 (默认) 会阻止主线程退出。
    )

    consumer_thread = threading.Thread(
        target=consumer,
        args=(task_queue, 1),
        name="Consumer-1",
        daemon=True
    )

    # .start() 调用后, OS 真正创建原生线程, 线程开始并发执行。
    # 此后 producer_thread 和 consumer_thread 与主线程并发运行。
    producer_thread.start()
    consumer_thread.start()

    # .join() 让主线程在此阻塞, 直到指定线程终止。
    # 如果没有 join(), 主线程可能先于子线程退出, 导致 daemon 线程被强制终止。
    producer_thread.join()
    consumer_thread.join()

    print(f"\n最终安全计数器值: {safe_counter}")
```

**Threading 的核心局限**:
- GIL 使其无法利用多核进行 CPU 并行计算。
- 共享内存带来锁管理的复杂性: 死锁 (Deadlock)、活锁 (Livelock)、优先级反转。
- 调试竞态条件极其困难, 因为 Bug 具有时序依赖性, 难以稳定复现。

---

### 12.4.2 Multiprocessing (多进程): 真正的并行, 真实的代价

`multiprocessing` 模块通过 fork/spawn 创建**独立的 Python 进程**。每个进程拥有自己独立的 GIL、独立的内存空间、独立的 Python 解释器实例。

**这意味着 GIL 不再是障碍**: 4 个进程在 4 个 CPU 核心上真正并行执行 Python 字节码。

**代价**: 进程间内存不共享, 通信必须通过 IPC (Inter-Process Communication) 机制, 如 `Pipe`、`Queue`、`shared_memory`。数据需要序列化 (pickle) 和反序列化, 这有开销。

```python
import multiprocessing
import os
import time
from multiprocessing import Pool, Queue, Process

# ==============================================================
# 示例 1: 使用 Pool 进行 CPU 密集型并行计算
# ==============================================================

def is_prime(n):
    """
    判断 n 是否为质数。纯 CPU 密集型任务。
    注意: 此函数必须在模块顶层定义 (不能是 lambda 或嵌套函数),
    因为 multiprocessing 需要 pickle 序列化函数对象发送给子进程。
    在 Windows 上使用 spawn 启动方式时, 这一点尤其关键。
    """
    if n < 2:
        return False
    if n == 2:
        return True
    if n % 2 == 0:
        return False
    # 只需检查到 sqrt(n), 时间复杂度 O(sqrt(n))
    for i in range(3, int(n**0.5) + 1, 2):
        if n % i == 0:
            return False
    return True


def find_primes_in_range(start, end):
    """
    在 [start, end) 范围内寻找所有质数。
    此函数将在子进程中执行, 拥有独立的内存空间和 GIL。
    进程 ID (os.getpid()) 会与主进程不同, 证明真正的并行。
    """
    pid = os.getpid()  # 获取当前进程 ID, 用于证明不同进程在执行
    primes = [n for n in range(start, end) if is_prime(n)]
    print(f"  进程 {pid}: 在 [{start}, {end}) 范围内找到 {len(primes)} 个质数")
    return primes


if __name__ == "__main__":
    # ==== 重要: multiprocessing 代码必须在 if __name__ == "__main__": 块内 ====
    # 在 Windows (spawn 模式) 下, 子进程会重新导入主模块。
    # 如果不加此保护, 子进程导入时会再次执行顶层代码, 导致无限递归地创建进程。

    N = 100_000  # 在 10 万以内的整数中寻找质数
    num_workers = multiprocessing.cpu_count()  # 获取 CPU 核心数, 作为进程数的参考
    print(f"使用 {num_workers} 个工作进程 (CPU 核心数)")

    # 将任务范围切分成 num_workers 份
    chunk_size = N // num_workers
    ranges = [(i * chunk_size, (i + 1) * chunk_size) for i in range(num_workers)]
    ranges[-1] = (ranges[-1][0], N)  # 确保最后一块覆盖到 N

    # --- 方式 1: 使用 Pool.starmap() ---
    # Pool 创建一个进程池, 进程可以被复用。
    # starmap 将 ranges 列表中的每个元组解包为参数, 分发给工作进程。
    # with 语句确保 Pool 在使用后被正确关闭和回收 (pool.terminate() + pool.join())。
    start_time = time.time()
    with Pool(processes=num_workers) as pool:
        # 阻塞直到所有子任务完成, 返回结果列表 (顺序与输入一致)
        results = pool.starmap(find_primes_in_range, ranges)

    # 合并所有子进程的结果
    all_primes = [p for sublist in results for p in sublist]
    elapsed = time.time() - start_time
    print(f"找到 {len(all_primes)} 个质数, 耗时: {elapsed:.2f}s")

    # --- 方式 2: 使用 concurrent.futures.ProcessPoolExecutor (推荐的现代写法) ---
    # ProcessPoolExecutor 是对 multiprocessing.Pool 的高层封装,
    # 提供了 Future 接口, 与 ThreadPoolExecutor API 一致, 更易于维护。
    from concurrent.futures import ProcessPoolExecutor, as_completed

    start_time = time.time()
    futures_results = []
    with ProcessPoolExecutor(max_workers=num_workers) as executor:
        # submit() 提交任务, 立即返回 Future 对象 (非阻塞)
        future_to_range = {
            executor.submit(find_primes_in_range, start, end): (start, end)
            for start, end in ranges
        }
        # as_completed() 是一个迭代器, 按任务完成的顺序 (而非提交顺序) yield Future
        for future in as_completed(future_to_range):
            try:
                result = future.result()  # 获取子进程的返回值。如果子进程抛出异常, 此处会重新抛出。
                futures_results.extend(result)
            except Exception as e:
                r = future_to_range[future]
                print(f"范围 {r} 的任务出错: {e}")

    elapsed = time.time() - start_time
    print(f"[ProcessPoolExecutor] 找到 {len(futures_results)} 个质数, 耗时: {elapsed:.2f}s")
```

**进程间通信 (IPC) 的代价**:

```python
import multiprocessing
import pickle

# 演示: 跨进程传递数据的代价
data = list(range(1_000_000))  # 1 百万个整数

# 当你把 data 放入 multiprocessing.Queue 或通过 Pool.map 传递参数时,
# Python 在幕后做了什么:
serialized = pickle.dumps(data)  # 序列化: 将 Python 对象转为字节流
print(f"100 万整数序列化后大小: {len(serialized) / 1024 / 1024:.2f} MB")
# 子进程收到数据后还需要 pickle.loads() 反序列化, 这都是额外的 CPU 和内存开销。

# 对于大数据量的 CPU 密集型任务, 应该考虑:
# 1. 使用 multiprocessing.shared_memory (Python 3.8+): 真正零拷贝的共享内存
# 2. 使用 numpy + shared_memory: 适合数值计算
# 3. 使用 mmap: 底层文件映射共享
```

---

### 12.4.3 Asyncio: 协程与事件循环的革命

Asyncio 是 Python 并发模型中最精妙也最容易被误解的部分。它与 Threading 和 Multiprocessing 有本质区别:

> **Asyncio 是单线程、单进程的。它通过协程 (Coroutine) 和事件循环 (Event Loop) 实现并发, 而非依赖操作系统的线程或进程调度。**

### 12.4.4 事件循环 (Event Loop) 的运作机制

事件循环本质上是一个**无限循环**, 它持续检查"有没有任务已经准备好继续执行"。

```
事件循环的伪代码逻辑:

ready_queue = []     # 准备好立即执行的协程队列
io_poll = {}         # 正在等待 I/O 的协程映射: {fd: coroutine}

while True:
    # 1. 执行所有已就绪的协程, 直到它们主动 await (挂起)
    while ready_queue:
        coro = ready_queue.pop(0)
        coro.send(None)  # 恢复执行协程, 直到下一个 await 点

    # 2. 调用 OS 的 I/O 多路复用接口 (select/epoll/kqueue)
    #    询问: "有哪些 fd 的 I/O 已经完成了?"
    #    这是一个阻塞调用, 但最多阻塞到下一个定时器到期
    completed_fds = os_io_poll(io_poll.keys(), timeout=next_timer_deadline)

    # 3. 将 I/O 完成的协程移入就绪队列
    for fd in completed_fds:
        coro = io_poll.pop(fd)
        ready_queue.append(coro)

    # 4. 检查定时器 (asyncio.sleep 等)
    for timer in expired_timers:
        ready_queue.append(timer.coro)
```

**关键洞察**: 整个过程只有一个线程, 没有任何上下文切换 (Context Switch) 的 OS 开销。任务切换是由 `await` 关键字显式触发的——这是**协作式多任务 (Cooperative Multitasking)**。

### 12.4.5 async/await 背后的生成器机制

`async def` 和 `await` 在语言层面是对**生成器 (Generator)** 的语法糖升华。

```python
# ==============================================================
# 解剖: async/await 的底层生成器逻辑
# ==============================================================

# --- 理解生成器的暂停与恢复 ---
def simple_generator():
    """一个简单的生成器, 演示暂停与恢复的机制。"""
    print("生成器: 开始执行")
    value = yield "第一个暂停点"  # yield 暂停执行, 将 "第一个暂停点" 返回给调用者
    print(f"生成器: 从暂停点恢复, 收到值: {value}")
    yield "第二个暂停点"
    print("生成器: 执行完毕")

gen = simple_generator()
result1 = next(gen)         # 执行到第一个 yield, 返回 "第一个暂停点"
print(f"主程序收到: {result1}")
result2 = gen.send("hello")  # 恢复执行, 传入 "hello" 作为 yield 的返回值
print(f"主程序收到: {result2}")

# --- async/await 是对上述机制的封装 ---
# 在 CPython 内部:
# `async def` 定义的函数 -> 本质上是一个 coroutine 对象 (基于生成器协议)
# `await expr`           -> 本质上类似于 `yield from expr`
#                           它将控制权交还给事件循环, 并携带一个"等待的 I/O 请求"


# ==============================================================
# 实战: asyncio 并发 HTTP 请求
# ==============================================================
import asyncio
import aiohttp  # pip install aiohttp  -- 异步 HTTP 库
import time

async def fetch_url(session: aiohttp.ClientSession, url: str, semaphore: asyncio.Semaphore) -> dict:
    """
    异步获取单个 URL 的内容。
    这是一个协程函数 (coroutine function), 调用后返回协程对象, 不会立即执行。

    参数:
        session: 复用的 aiohttp 会话 (管理连接池, 避免重复 TCP 握手)
        url: 目标 URL
        semaphore: 信号量, 用于限制最大并发请求数 (限流)
    """
    # semaphore 是异步版的信号量。
    # async with semaphore: 如果当前并发数已达上限, 协程在此处挂起,
    # 等待其他协程释放信号量。这是异步限流的标准模式。
    async with semaphore:
        try:
            # ===== 关键的 await 挂起点 =====
            # session.get(url) 发起异步 HTTP 请求。
            # await 将控制权交还给事件循环, 协程挂起。
            # 事件循环可以去执行其他已就绪的协程。
            # 当 HTTP 响应头到达时, 事件循环唤醒此协程继续执行。
            async with session.get(url, timeout=aiohttp.ClientTimeout(total=10)) as response:
                # ===== 第二个 await 挂起点 =====
                # response.text() 异步读取响应体。
                # 如果响应体很大, 数据可能分多个 TCP 包到达, 需要多次 await。
                text = await response.text()
                return {
                    "url": url,
                    "status": response.status,
                    "length": len(text),
                    "error": None
                }
        except aiohttp.ClientError as e:
            # 网络错误处理: 连接超时、DNS 解析失败等
            return {"url": url, "status": -1, "length": 0, "error": str(e)}
        except asyncio.TimeoutError:
            return {"url": url, "status": -1, "length": 0, "error": "Timeout"}


async def fetch_all(urls: list[str], max_concurrency: int = 10) -> list[dict]:
    """
    并发抓取所有 URL。
    这是顶层协程, 负责创建会话、调度所有子协程。
    """
    # asyncio.Semaphore(max_concurrency) 创建异步信号量。
    # 即使有 1000 个 URL, 同一时刻最多也只有 max_concurrency 个 HTTP 连接。
    # 这防止了对目标服务器的连接轰炸, 也保护了本机的文件描述符资源。
    semaphore = asyncio.Semaphore(max_concurrency)

    # aiohttp.ClientSession 是异步 HTTP 客户端的核心。
    # 它在内部维护一个连接池 (Connection Pool), 对同一 host 的请求复用 TCP 连接。
    # 必须用 async with 确保会话在使用后被正确关闭 (释放连接池资源)。
    async with aiohttp.ClientSession() as session:
        # asyncio.gather() 接受多个协程, 并发调度它们。
        # 它等待所有协程完成, 并按输入顺序返回结果列表。
        # return_exceptions=True: 如果某个协程抛出异常, 不中断其他协程,
        # 而是将异常对象作为对应位置的返回值。
        tasks = [fetch_url(session, url, semaphore) for url in urls]
        results = await asyncio.gather(*tasks, return_exceptions=True)
        return results


# --- 启动异步程序的标准入口 ---
if __name__ == "__main__":
    test_urls = [
        "https://httpbin.org/delay/1",  # 模拟 1 秒延迟的接口
        "https://httpbin.org/delay/2",
        "https://httpbin.org/get",
        "https://httpbin.org/status/404",
    ]

    start = time.time()
    # asyncio.run() 是 Python 3.7+ 推荐的启动方式。
    # 它创建新的事件循环, 运行指定协程直到完成, 然后关闭事件循环并清理资源。
    # 不要在已有事件循环的环境中 (如 Jupyter Notebook) 直接调用它。
    results = asyncio.run(fetch_all(test_urls, max_concurrency=5))
    elapsed = time.time() - start

    for r in results:
        print(f"URL: {r['url'][:40]:<40} | 状态: {r['status']} | 长度: {r['length']}")
    print(f"\n总耗时: {elapsed:.2f}s  (串行耗时约为各请求延迟之和)")
```

### 12.4.6 asyncio 的关键陷阱: 阻塞事件循环

```python
import asyncio
import time

# ==============================================================
# 反模式: 在协程中调用阻塞的同步代码
# 这是 asyncio 新手最常犯的错误, 后果极为严重。
# ==============================================================

async def bad_coroutine():
    """
    错误示范: 在协程中调用 time.sleep() (同步阻塞调用)。
    time.sleep() 会直接阻塞 OS 线程 (即事件循环所在的线程)。
    在 time.sleep() 期间, 事件循环完全冻结, 无法处理任何其他协程。
    这等于让整个异步服务暂停——在生产环境中是灾难性的。
    """
    print("bad_coroutine 开始")
    time.sleep(2)  # 危险! 阻塞事件循环 2 秒
    print("bad_coroutine 结束")


async def good_coroutine():
    """
    正确示范: 使用 asyncio.sleep() (异步非阻塞)。
    asyncio.sleep() 会让协程挂起, 将控制权交还给事件循环,
    事件循环可以在这 2 秒内处理其他协程。
    """
    print("good_coroutine 开始")
    await asyncio.sleep(2)  # 正确: 非阻塞挂起
    print("good_coroutine 结束")


async def handle_blocking_io():
    """
    如果必须调用阻塞的同步库 (如无异步版本的数据库驱动),
    使用 loop.run_in_executor() 将其推入线程池执行,
    这样不会阻塞事件循环。
    """
    loop = asyncio.get_running_loop()
    # run_in_executor(executor=None 使用默认线程池, func, *args)
    # 将 time.sleep(2) 在线程池的某个线程中运行,
    # 当前协程 await 等待其完成, 但事件循环不被阻塞。
    result = await loop.run_in_executor(None, time.sleep, 2)
    return result
```

---

## 12.5 三种模型的横向对比

| 维度 | Threading (多线程) | Multiprocessing (多进程) | Asyncio (异步 I/O) |
|------|-------------------|------------------------|-------------------|
| **内存开销** | 低 (共享堆内存, 每线程约 8MB 栈空间) | 高 (每进程独立内存, 数据需拷贝或 pickle) | 极低 (单线程, 协程栈很小) |
| **数据共享难度** | 低 (共享内存, 但需要锁保护) | 高 (需要 Queue/Pipe/SharedMemory, 序列化开销) | 中 (单线程无竞态, 但需避免阻塞) |
| **Context Switch 成本** | 中 (OS 内核线程切换, 需保存/恢复 CPU 寄存器, 约 1-10µs) | 高 (进程切换, 还需刷新 TLB 和 CPU 缓存, 约 10-100µs) | 极低 (用户态协程切换, 无系统调用, 约 100ns) |
| **GIL 影响** | 严重 (CPU 密集型任务无法并行, 仅 I/O 密集型受益) | 无影响 (每进程有独立 GIL) | 无影响 (单线程, GIL 始终被持有) |
| **最大并发数量** | 数千 (受 OS 线程数限制) | 等于 CPU 核心数 (进程数) | 数万甚至数十万 (协程数量) |
| **适用场景** | I/O 密集 + 需共享状态; 遗留代码集成 | CPU 密集型; 需要真正并行计算 | 高并发 I/O; 网络服务; 爬虫; API 聚合 |
| **调试难度** | 高 (竞态条件难以复现) | 中 (进程隔离减少共享状态问题) | 中 (单线程无竞态, 但异步调用栈难以追踪) |
| **代表库** | `threading`, `concurrent.futures.ThreadPoolExecutor` | `multiprocessing`, `concurrent.futures.ProcessPoolExecutor` | `asyncio`, `aiohttp`, `fastapi`, `uvicorn` |

---

## 12.6 架构师选型标准: 什么时候用什么?

```
                    你的任务是什么?
                         |
           ┌─────────────┴──────────────┐
           ↓                            ↓
      CPU 密集型                    I/O 密集型
    (大量计算, 无等待)           (网络/磁盘/数据库)
           |                            |
    用 multiprocessing              需要维护状态?
    ProcessPoolExecutor           或与同步代码集成?
                                        |
                              ┌─────────┴──────────┐
                              ↓                    ↓
                           是的                  否/全新项目
                      (遗留代码, 共享               |
                       内存需求强)            高并发需求?
                              |              (>1000 并发)
                    ThreadPoolExecutor              |
                      / threading           ┌───────┴───────┐
                                            ↓               ↓
                                           是               否
                                        asyncio         threading 或
                                      + aiohttp         asyncio 均可
```

### 12.6.1 用 `concurrent.futures` 的时机

这是"通用执行器"接口。当你需要快速并发化一批独立任务, 且不需要深度定制时:

```python
from concurrent.futures import ThreadPoolExecutor, ProcessPoolExecutor, as_completed

# 场景: 并发调用多个第三方 REST API (I/O 密集型) --> 用 Thread
# 场景: 并发处理一批图片 (CPU 密集型) --> 用 Process

def process_image(filepath):
    """模拟 CPU 密集型图片处理。"""
    # ... PIL, OpenCV 等处理逻辑 ...
    return f"processed: {filepath}"

image_files = [f"image_{i}.jpg" for i in range(100)]

# CPU 密集型: 使用 ProcessPoolExecutor
with ProcessPoolExecutor(max_workers=4) as executor:
    futures = {executor.submit(process_image, f): f for f in image_files}
    for future in as_completed(futures):
        result = future.result()
        # 处理结果...
```

**选择 `concurrent.futures` 的原则**:
- 任务彼此独立, 无需复杂的协程间通信。
- 需要 `ThreadPoolExecutor` 和 `ProcessPoolExecutor` 可互换 (相同 API)。
- 代码库是同步风格, 不想引入 async/await 的复杂性。

### 12.6.2 用 `asyncio` 的时机

当你的应用是 **I/O 密集型**, 且并发数量极高 (>1000), 且愿意接受 async/await 的编程范式:

```python
# 典型场景:
# - Web 框架: FastAPI, Starlette, aiohttp server
# - 高并发爬虫
# - 实时消息推送 (WebSocket)
# - API 网关/聚合层 (fan-out 并发调多个下游服务)
# - 数据库异步驱动: asyncpg (PostgreSQL), motor (MongoDB)

# asyncio 的优势不是"快", 而是"用极少的资源支撑极高的并发"
# 10000 个协程 vs 10000 个线程: 内存差距可达 100 倍
```

### 12.6.3 只能用 `multiprocessing` 的时机

```python
# 以下场景必须使用多进程:

# 1. 突破 GIL: CPU 密集型任务需要真正利用多核 (科学计算, ML 预处理, 视频编码)

# 2. 故障隔离: 子进程崩溃不影响主进程
#    示例: 浏览器的每个 Tab 对应一个独立进程, 一个 Tab 崩溃不影响其他 Tab

# 3. 内存隔离: 防止内存泄漏扩散
#    示例: 对接有内存泄漏的 C 扩展库时, 定期重启子进程

# 4. 使用有状态的 C 扩展: 某些 C 库不是线程安全的, 只能用多进程隔离
```

---

## 12.7 综合实战: 混合并发架构

真实的生产系统往往不是"只用一种模型"。以下是一个混合架构示例:

```python
import asyncio
import multiprocessing
from concurrent.futures import ProcessPoolExecutor
import aiohttp

# ==============================================================
# 场景: 一个数据管道
# 1. asyncio: 异步从 100 个 API 抓取原始数据 (I/O 密集型)
# 2. ProcessPoolExecutor: 并行处理/分析每条数据 (CPU 密集型)
# ==============================================================

def heavy_analysis(raw_data: str) -> dict:
    """
    CPU 密集型分析函数, 在子进程中执行。
    不能是 async def, 因为它在同步进程中运行。
    必须在模块顶层定义, 以支持 pickle 序列化。
    """
    # 模拟复杂的 CPU 运算 (NLP, 统计分析等)
    word_count = len(raw_data.split())
    char_freq = {}
    for char in raw_data:
        char_freq[char] = char_freq.get(char, 0) + 1
    return {"word_count": word_count, "unique_chars": len(char_freq)}


async def pipeline(urls: list[str]):
    """
    混合并发管道:
    异步 I/O 负责抓取, 多进程负责分析。
    """
    loop = asyncio.get_running_loop()

    # 创建进程池 (在事件循环启动前创建, 避免 fork 安全问题)
    # 注意: 在 Python 3.12+ 中, asyncio 提供了 loop.run_in_executor 直接支持进程池
    process_executor = ProcessPoolExecutor(max_workers=multiprocessing.cpu_count())

    semaphore = asyncio.Semaphore(20)  # 最多 20 个并发 HTTP 请求

    async def fetch_and_analyze(session, url):
        async with semaphore:
            # --- I/O 阶段 (asyncio 协程) ---
            async with session.get(url) as resp:
                # await 挂起点: 等待 HTTP 响应体
                raw = await resp.text()

            # --- CPU 阶段 (提交给进程池) ---
            # run_in_executor 将同步的 heavy_analysis 推入进程池,
            # 并返回一个 Future, await 等待其完成。
            # 在 heavy_analysis 运行期间, 事件循环可以继续处理其他协程。
            result = await loop.run_in_executor(process_executor, heavy_analysis, raw)
            return {"url": url, "analysis": result}

    async with aiohttp.ClientSession() as session:
        tasks = [fetch_and_analyze(session, url) for url in urls]
        results = await asyncio.gather(*tasks, return_exceptions=True)

    # 清理进程池
    process_executor.shutdown(wait=True)
    return results
```

---

## 12.8 Security/Safety Note: 并发编程的安全陷阱

1. **竞态条件 (Race Condition)**: 永远不要假设多线程环境下的复合操作是原子的。`if key not in cache: cache[key] = value` 是典型的 TOCTOU (Time-of-Check-Time-of-Use) 漏洞。使用锁保护, 或使用线程安全的数据结构 (`queue.Queue`)。

2. **死锁 (Deadlock)**: 多个线程以不同顺序获取多把锁时必然发生死锁。原则: **总是以固定的全局顺序获取锁**。或使用 `threading.Lock` 的 `timeout` 参数检测死锁。

3. **asyncio 中的信号处理**: 在多线程环境中, Python 的信号 (SIGINT, SIGTERM) 只能被主线程接收。异步服务的优雅退出必须在主线程的事件循环中注册信号处理器 (`loop.add_signal_handler`)。

4. **子进程的 `fork` 安全**: 在多线程程序中使用 `fork()` (Linux 默认的进程启动方式) 极其危险。`fork` 只复制调用线程, 但子进程继承了父进程所有互斥锁的状态。如果父进程中有线程持有锁时发生 `fork`, 子进程中该锁将永远无法被释放——死锁。**解决方案**: 在 Python 的 `multiprocessing` 中, macOS 和 Windows 默认使用 `spawn` (更安全), Linux 默认 `fork`。推荐在代码中显式设置 `multiprocessing.set_start_method('spawn')`。

5. **pickle 反序列化漏洞**: `multiprocessing.Queue` 使用 pickle 序列化数据。**永远不要** 从不可信来源反序列化 pickle 数据——它可以执行任意代码。在分布式系统中, 进程间通信应使用 JSON、Protobuf 等安全格式。

---

## 12.9 实战练习题

### 练习 1: 多进程爬虫与结果聚合

**题目**: 编写一个多进程网页爬虫, 爬取 Hacker News 首页 Top 30 条新闻的标题和链接。要求:
1. 主进程负责获取 Top 30 条新闻的 ID 列表 (通过 HN 官方 API)。
2. 使用 `ProcessPoolExecutor` 并发获取每条新闻的详情 (标题、URL、分数)。
3. 最终将结果按分数降序排列并打印。
4. 处理网络异常, 确保单条新闻获取失败不影响整体流程。

**参考答案**:

```python
import requests
import json
from concurrent.futures import ProcessPoolExecutor, as_completed
import time

# --- 必须在模块顶层定义, 支持 pickle 序列化 ---
HN_API_BASE = "https://hacker-news.firebaseio.com/v0"

def fetch_item(item_id: int) -> dict | None:
    """
    获取单条 HN 新闻详情。在子进程中执行。

    参数:
        item_id: HN 新闻的整数 ID

    返回:
        包含标题、URL、分数的字典, 或 None (获取失败时)

    进程生命周期: 此函数由进程池中的工作进程调用, 函数返回后,
    进程回到池中等待下一个任务 (进程本身不会终止)。
    """
    try:
        # 同步 HTTP 请求 -- 在独立进程中使用同步库是完全合理的。
        # 每个进程都有独立的 requests 会话, 无需担心线程安全。
        response = requests.get(
            f"{HN_API_BASE}/item/{item_id}.json",
            timeout=5  # 5 秒超时, 防止进程被单个慢请求卡死
        )
        response.raise_for_status()  # 非 2xx 状态码抛出 HTTPError
        data = response.json()

        # 过滤: 只返回有 URL 的新闻 (排除 Ask HN, Show HN 等讨论贴)
        if data and data.get("type") == "story" and data.get("url"):
            return {
                "id": item_id,
                "title": data.get("title", "N/A"),
                "url": data.get("url", ""),
                "score": data.get("score", 0),
                "by": data.get("by", "unknown")
            }
        return None

    except requests.RequestException as e:
        # 捕获所有网络异常 (超时、连接错误、HTTP 错误等)
        # 返回 None 而不是抛出异常: 单条失败不中断整体流程
        print(f"  [警告] 获取 item {item_id} 失败: {e}")
        return None


def crawl_hn_top_stories(n: int = 30) -> list[dict]:
    """
    主函数: 爬取 HN Top N 条新闻。

    参数:
        n: 爬取数量

    返回:
        按分数降序排列的新闻列表
    """
    print(f"[Step 1] 获取 Top {n} 新闻 ID 列表...")
    # 主进程获取 ID 列表 (单次 API 调用, 无需并发)
    response = requests.get(f"{HN_API_BASE}/topstories.json", timeout=10)
    response.raise_for_status()
    top_ids = response.json()[:n]  # 取前 n 个 ID
    print(f"  获取到 {len(top_ids)} 个 ID")

    print(f"[Step 2] 使用 ProcessPoolExecutor 并发获取新闻详情...")
    start = time.time()
    results = []

    # 使用进程池并发获取详情
    # max_workers=8: 对于 I/O 密集型任务, 进程数可以适当超过 CPU 核心数,
    # 但对于 multiprocessing 来说, 超过核心数收益递减, 因为每个进程都有 CPU 开销。
    # 对于这类"少量 CPU + 大量 I/O 等待"的场景, asyncio + aiohttp 是更优选择。
    # 此处使用多进程仅作为教学示例。
    with ProcessPoolExecutor(max_workers=8) as executor:
        # 提交所有任务, 返回 future 字典
        future_to_id = {executor.submit(fetch_item, id_): id_ for id_ in top_ids}

        for future in as_completed(future_to_id):
            item_id = future_to_id[future]
            try:
                result = future.result()  # 获取子进程返回值
                if result is not None:
                    results.append(result)
            except Exception as e:
                # future.result() 会重新抛出子进程中的未捕获异常
                print(f"  [错误] item {item_id} 引发未预期异常: {e}")

    elapsed = time.time() - start
    print(f"  并发获取完成, 耗时: {elapsed:.2f}s, 成功: {len(results)} 条")

    # 按分数降序排列
    results.sort(key=lambda x: x["score"], reverse=True)
    return results


if __name__ == "__main__":
    stories = crawl_hn_top_stories(30)
    print("\n=== HN Top Stories (按分数排序) ===")
    for i, story in enumerate(stories, 1):
        print(f"{i:2}. [{story['score']:4}分] {story['title'][:60]}")
        print(f"     by {story['by']} | {story['url'][:70]}")
```

---

### 练习 2: 异步并发请求限流器

**题目**: 实现一个**令牌桶 (Token Bucket) 限流器**, 集成到 asyncio 并发请求中。要求:
1. 实现 `AsyncTokenBucket` 类, 支持配置每秒最大请求数 (rate) 和桶容量 (capacity)。
2. 使用此限流器并发请求 50 个 URL, 确保每秒不超过 10 个请求。
3. 统计实际 QPS (每秒请求数), 验证限流效果。

**参考答案**:

```python
import asyncio
import time
import aiohttp
from dataclasses import dataclass, field
from collections import deque

@dataclass
class AsyncTokenBucket:
    """
    异步令牌桶限流器。

    令牌桶算法原理:
    - 桶有固定容量 (capacity), 代表允许的瞬时并发峰值。
    - 令牌以固定速率 (rate 个/秒) 填充到桶中。
    - 每次请求消耗 1 个令牌。
    - 如果桶中没有令牌, 请求等待直到令牌可用。

    与信号量 (Semaphore) 的区别:
    Semaphore 限制"同时进行中的请求数" (并发数)。
    TokenBucket 限制"单位时间内的请求数" (QPS/TPS)。
    """
    rate: float      # 每秒产生的令牌数 (即最大 QPS)
    capacity: float  # 桶的最大容量 (允许的瞬时突发量)

    # 使用 field(init=False) 定义运行时状态, 不通过构造函数初始化
    _tokens: float = field(default=0.0, init=False, repr=False)
    _last_refill: float = field(default_factory=time.monotonic, init=False, repr=False)
    _lock: asyncio.Lock = field(default_factory=asyncio.Lock, init=False, repr=False)

    # 请求时间戳记录, 用于统计实际 QPS
    _request_times: deque = field(default_factory=lambda: deque(maxlen=1000), init=False, repr=False)

    def __post_init__(self):
        self._tokens = self.capacity  # 初始满桶

    def _refill(self):
        """
        根据距上次填充的时间, 计算并补充令牌。
        此方法在锁保护下调用, 是线程安全的 (在 asyncio 中即协程安全)。
        """
        now = time.monotonic()
        elapsed = now - self._last_refill  # 距上次填充经过的时间 (秒)
        new_tokens = elapsed * self.rate   # 本次应新增的令牌数
        # 令牌数不超过桶容量 (min), 且不为负数 (max with 0)
        self._tokens = min(self.capacity, self._tokens + new_tokens)
        self._last_refill = now

    async def acquire(self):
        """
        异步获取一个令牌。如果令牌不足, 挂起等待直到令牌可用。
        这是协程安全的: async with self._lock 确保同一时刻只有一个协程
        在检查/修改令牌状态, 消除竞态条件。
        """
        while True:
            # === 协程安全的临界区 ===
            async with self._lock:
                self._refill()  # 先补充令牌
                if self._tokens >= 1.0:
                    self._tokens -= 1.0  # 消耗一个令牌
                    self._request_times.append(time.monotonic())  # 记录请求时间
                    return  # 成功获取令牌, 退出函数
                # 计算还需要等待多长时间才能获得下一个令牌
                wait_time = (1.0 - self._tokens) / self.rate
            # === 临界区结束 ===

            # await 挂起当前协程, 让出 CPU, 等待 wait_time 秒后重试
            # 注意: 此 await 必须在锁外面, 否则会持锁睡眠, 阻塞所有其他协程获取锁
            await asyncio.sleep(wait_time)

    def get_actual_qps(self, window: float = 1.0) -> float:
        """计算最近 window 秒内的实际 QPS。"""
        now = time.monotonic()
        cutoff = now - window
        # 统计 window 内的请求数
        recent = sum(1 for t in self._request_times if t > cutoff)
        return recent / window


async def limited_fetch(session, url, bucket, request_id):
    """受限流器控制的异步请求函数。"""
    # 等待获取令牌 -- 这是限流的核心: 在发起请求前必须先拿到令牌
    await bucket.acquire()

    current_qps = bucket.get_actual_qps()
    print(f"  [请求 {request_id:3}] 发起请求 | 当前 QPS: {current_qps:.1f}")

    try:
        async with session.get(url, timeout=aiohttp.ClientTimeout(total=5)) as resp:
            await resp.text()
            return {"id": request_id, "status": resp.status, "url": url}
    except Exception as e:
        return {"id": request_id, "status": -1, "url": url, "error": str(e)}


async def main():
    # 配置: 最大 10 QPS, 桶容量 5 (允许最多 5 个瞬时突发)
    bucket = AsyncTokenBucket(rate=10.0, capacity=5.0)

    # 生成 50 个测试 URL (使用 httpbin 的不同端点)
    urls = [f"https://httpbin.org/anything/{i}" for i in range(50)]

    print(f"准备发送 {len(urls)} 个请求, 限速 {bucket.rate} QPS")
    start = time.time()

    async with aiohttp.ClientSession() as session:
        tasks = [
            limited_fetch(session, url, bucket, i)
            for i, url in enumerate(urls)
        ]
        results = await asyncio.gather(*tasks)

    elapsed = time.time() - start
    success = sum(1 for r in results if r.get("status") == 200)
    actual_qps = len(urls) / elapsed

    print(f"\n=== 结果统计 ===")
    print(f"总请求数: {len(results)}")
    print(f"成功数: {success}")
    print(f"总耗时: {elapsed:.2f}s")
    print(f"实际平均 QPS: {actual_qps:.2f}  (目标: <= {bucket.rate})")
    # 预期: 50 个请求在 ~5 秒内完成 (50 / 10 = 5 秒)

if __name__ == "__main__":
    asyncio.run(main())
```

---

### 练习 3: 多线程生产者-消费者 with 动态扩缩容

**题目**: 实现一个支持**动态扩缩容**的多线程消费者池。要求:
1. 初始启动 2 个消费者线程。
2. 监控线程定期检测队列积压情况:
   - 队列积压 > 10 时, 动态添加消费者线程 (最多 8 个)。
   - 队列积压 < 2 且消费者 > 2 时, 停止多余的消费者线程。
3. 生产者持续以随机速率生产任务。
4. 主线程收集统计数据并定期打印。

**参考答案**:

```python
import threading
import queue
import time
import random
from dataclasses import dataclass, field
from typing import Optional

@dataclass
class Stats:
    """线程安全的统计数据容器。"""
    produced: int = 0
    consumed: int = 0
    _lock: threading.Lock = field(default_factory=threading.Lock, init=False, repr=False)

    def inc_produced(self):
        with self._lock:  # 原子性递增, 防止 Race Condition
            self.produced += 1

    def inc_consumed(self):
        with self._lock:
            self.consumed += 1

    def snapshot(self):
        with self._lock:
            return self.produced, self.consumed


class DynamicConsumerPool:
    """
    动态消费者线程池。

    核心设计:
    - consumers: 活跃消费者线程列表, 用 pool_lock 保护
    - stop_events: 每个消费者对应一个 Event, 用于优雅停止
    - 消费者线程通过检查自己的 stop_event 决定是否退出
    """

    def __init__(self, task_queue: queue.Queue, stats: Stats,
                 min_workers: int = 2, max_workers: int = 8):
        self.task_queue = task_queue
        self.stats = stats
        self.min_workers = min_workers
        self.max_workers = max_workers

        self.consumers: list[threading.Thread] = []
        # stop_events[i] 对应 consumers[i] 的停止信号
        self.stop_events: list[threading.Event] = []
        self.pool_lock = threading.Lock()  # 保护 consumers 和 stop_events 列表的并发修改

        # 全局停止标志: 设置后所有消费者都会退出
        self.global_stop = threading.Event()

    def _consumer_worker(self, worker_id: int, stop_event: threading.Event):
        """
        消费者工作函数。

        生命周期:
        - 启动点: threading.Thread.start() 调用后, OS 创建线程, 此函数开始执行
        - 运行中: 持续从队列取任务处理
        - 停止点: stop_event 被设置 (由监控线程触发的缩容) 或 global_stop 被设置
        - 终止点: 函数返回, OS 线程终止, 资源被回收
        """
        print(f"  [消费者 {worker_id}] 启动")
        while not self.global_stop.is_set():
            # 检查是否被要求停止 (缩容信号)
            if stop_event.is_set():
                print(f"  [消费者 {worker_id}] 收到停止信号, 退出")
                break

            try:
                # 非阻塞获取任务: timeout=0.5 防止线程无限阻塞
                # 每 0.5 秒醒来一次检查 stop_event 和 global_stop
                task = self.task_queue.get(timeout=0.5)
            except queue.Empty:
                # 队列为空, 继续循环 (检查停止条件)
                continue

            # --- 处理任务 ---
            # 模拟 I/O 等待 (如数据库写入, 文件操作)
            time.sleep(random.uniform(0.1, 0.5))
            self.stats.inc_consumed()
            self.task_queue.task_done()

        print(f"  [消费者 {worker_id}] 已退出")

    def _add_consumer(self):
        """添加一个新消费者线程 (扩容)。必须在 pool_lock 保护下调用。"""
        if len(self.consumers) >= self.max_workers:
            return False

        worker_id = len(self.consumers)  # 简单递增 ID
        stop_event = threading.Event()
        thread = threading.Thread(
            target=self._consumer_worker,
            args=(worker_id, stop_event),
            name=f"Consumer-{worker_id}",
            daemon=True  # 守护线程: 主线程退出时自动终止
        )
        self.consumers.append(thread)
        self.stop_events.append(stop_event)
        thread.start()  # 线程生命周期: 启动点
        return True

    def _remove_consumer(self):
        """停止最后一个消费者线程 (缩容)。必须在 pool_lock 保护下调用。"""
        if len(self.consumers) <= self.min_workers:
            return False

        # 停止最后一个消费者 (LIFO 顺序, 简单有效)
        stop_event = self.stop_events.pop()
        thread = self.consumers.pop()
        stop_event.set()  # 设置停止事件, 消费者将在下一次循环检查时退出
        # 注意: 不 join() 这里, 让监控线程继续运行。线程会在后台自行退出。
        return True

    def initialize(self):
        """初始化最小数量的消费者。"""
        with self.pool_lock:
            for _ in range(self.min_workers):
                self._add_consumer()

    def adjust(self, queue_size: int):
        """
        根据队列积压情况动态调整消费者数量。
        由监控线程调用。
        """
        with self.pool_lock:
            current = len(self.consumers)
            if queue_size > 10 and current < self.max_workers:
                added = self._add_consumer()
                if added:
                    print(f"  [扩容] 队列积压 {queue_size}, 添加消费者 -> 当前 {len(self.consumers)} 个")
            elif queue_size < 2 and current > self.min_workers:
                removed = self._remove_consumer()
                if removed:
                    print(f"  [缩容] 队列积压 {queue_size}, 移除消费者 -> 当前 {len(self.consumers)} 个")

    def shutdown(self):
        """优雅关闭: 设置全局停止标志, 等待所有线程终止。"""
        self.global_stop.set()
        with self.pool_lock:
            for thread in self.consumers:
                thread.join(timeout=2.0)  # 最多等待 2 秒
        print("  [池] 所有消费者已关闭")


def producer_worker(task_queue: queue.Queue, stats: Stats, stop_event: threading.Event):
    """
    生产者线程: 以随机速率持续生产任务。

    生命周期: stop_event 被设置时退出。
    Race Condition 风险: stats.inc_produced() 内部已加锁, 安全。
    """
    task_id = 0
    while not stop_event.is_set():
        # 以随机速率生产任务, 模拟真实业务负载波动
        batch_size = random.randint(1, 5)  # 每次生产 1~5 个任务
        for _ in range(batch_size):
            task_queue.put(f"task-{task_id}")  # 队列满时会阻塞 (背压机制)
            stats.inc_produced()
            task_id += 1

        sleep_time = random.uniform(0.05, 0.3)  # 生产间隔随机
        time.sleep(sleep_time)


def monitor_worker(pool: DynamicConsumerPool, task_queue: queue.Queue,
                   stats: Stats, stop_event: threading.Event):
    """
    监控线程: 每秒打印一次统计数据, 并触发扩缩容决策。

    职责:
    1. 检测队列积压
    2. 触发 pool.adjust() 进行动态扩缩容
    3. 打印运行统计
    """
    while not stop_event.is_set():
        time.sleep(1.0)  # 每秒检查一次
        q_size = task_queue.qsize()  # 当前队列积压量
        produced, consumed = stats.snapshot()
        active_consumers = len(pool.consumers)

        print(f"\n[监控] 队列积压: {q_size:3} | 消费者: {active_consumers} | "
              f"已生产: {produced:5} | 已消费: {consumed:5} | "
              f"积压率: {produced - consumed:4}")

        # 根据积压情况动态调整消费者数量
        pool.adjust(q_size)


if __name__ == "__main__":
    print("=== 动态消费者池演示 (运行 15 秒) ===\n")

    # 共享基础设施
    task_queue = queue.Queue(maxsize=50)  # 最大 50 个待处理任务
    stats = Stats()
    pool = DynamicConsumerPool(task_queue, stats, min_workers=2, max_workers=8)

    # 启动标志
    producer_stop = threading.Event()
    monitor_stop = threading.Event()

    # 初始化消费者池 (启动 min_workers 个消费者)
    pool.initialize()

    # 启动生产者线程
    producer_thread = threading.Thread(
        target=producer_worker,
        args=(task_queue, stats, producer_stop),
        name="Producer",
        daemon=True
    )
    producer_thread.start()

    # 启动监控线程
    monitor_thread = threading.Thread(
        target=monitor_worker,
        args=(pool, task_queue, stats, monitor_stop),
        name="Monitor",
        daemon=True
    )
    monitor_thread.start()

    # 主线程等待 15 秒后开始优雅关闭
    time.sleep(15)
    print("\n\n=== 开始优雅关闭 ===")

    # 1. 停止生产者
    producer_stop.set()
    producer_thread.join(timeout=2)
    print("[主线程] 生产者已停止")

    # 2. 停止监控
    monitor_stop.set()
    monitor_thread.join(timeout=2)
    print("[主线程] 监控器已停止")

    # 3. 等待队列排空 (可选, 取决于业务需求)
    print(f"[主线程] 等待队列排空 (当前积压: {task_queue.qsize()})...")
    task_queue.join()  # 阻塞直到所有已入队的任务都被 task_done() 标记完成
    print("[主线程] 队列已清空")

    # 4. 关闭消费者池
    pool.shutdown()

    produced, consumed = stats.snapshot()
    print(f"\n=== 最终统计 ===")
    print(f"总生产: {produced} | 总消费: {consumed} | 差值: {produced - consumed}")
```

---

## 12.10 总结: 架构师的决策清单

```
选型决策树 (快速参考):

问题 1: 任务是 CPU 密集型还是 I/O 密集型?
  → CPU 密集: 无条件用 multiprocessing / ProcessPoolExecutor
  → I/O 密集: 继续问题 2

问题 2: 并发数量级是多少?
  → < 100: threading / ThreadPoolExecutor 足够, 简单直接
  → > 1000: asyncio, 内存效率无可匹敌
  → 100~1000: 两者均可, 看生态和团队熟悉度

问题 3: 需要与同步遗留代码集成吗?
  → 是: threading 或 loop.run_in_executor()
  → 否: asyncio 优先

问题 4: 对故障隔离有要求吗?
  → 是 (子任务崩溃不能影响主服务): multiprocessing

并发不是银弹。正确的问题永远是:
"我的瓶颈在哪里?" 而不是 "哪种并发模型更高级?"
```

---

*参考资源*:
- CPython 源码: `Python/ceval_gil.c` (GIL 实现)
- Python 官方文档: `asyncio` 事件循环内部实现
- PEP 703: Making the Global Interpreter Lock Optional in CPython
- David Beazley: "Understanding the Python GIL" (2010 PyCon 经典演讲)
- Łukasz Langa: "AsyncIO + Multiprocessing" PyCon 2022
