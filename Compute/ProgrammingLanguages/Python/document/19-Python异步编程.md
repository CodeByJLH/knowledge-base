# 第十九章: Python 异步编程体系

> **本章定位**: 面向 Python 初学者与进阶读者。从操作系统与内核的高维视角拆解异步编程的物理本质, 帮助读者从一开始就建立正确、硬核的异步高并发心智模型。

---

## 19.1 筑基: 多线程是一剂毒药吗?

### 一场真实的生产灾难

某初创公司的后端工程师接到一个需求: 为用户构建一个能同时爬取 5,000 个新闻页面的 Python 爬虫服务。他直觉上选择了最熟悉的方案——为每一个网络请求都开启一个独立的 `threading.Thread`。

代码在本地测试时一切正常, 但当系统在生产环境中真正承受 5,000 条并发请求时, 灾难发生了:

```
MemoryError: unable to allocate stack for new thread
Killed (OOM)
```

服务器死机了。操作系统杀死了进程。原因如下:

**死穴一: 线程上下文切换的 CPU 内耗**

操作系统的线程调度器需要为每个线程保存和恢复"现场"——包括 CPU 寄存器、程序计数器、栈指针等全套状态快照。5,000 个线程意味着调度器每秒需要进行数万次这样的保存/恢复操作。CPU 的算力大半消耗在线程的"换衣服"上, 而不是在真正处理业务逻辑上。这就是**上下文切换（Context Switching）**的算力内耗。

**死穴二: 线程栈的内存海啸**

Linux 系统默认为每个线程分配 **8 MB** 的栈空间。5,000 个线程即意味着:

```
5,000 × 8 MB = 40,000 MB ≈ 40 GB
```

一台 16 GB 内存的服务器在这个数学面前毫无抵抗力, 直接触发 OOM（Out of Memory）, 操作系统的 OOM Killer 随即斩杀进程。

### 打破错误认知: 并发不等于多线程

> **Note**: *并发（Concurrency）的核心是"同时处理多件事的能力", 而不是"同时运行多个线程"。这是两个完全不同的概念。*

Python asyncio 的物理事实是: **整个事件循环永远运行在单个操作系统线程内**。它支撑数万并发连接的秘密, 在于它能在这一根单线程内, 以极低的代价反复切换正在等待 I/O 的任务。没有线程栈的内存开销, 没有内核级别的上下文切换代价。

### 大白话: 同步阻塞 vs. 异步非阻塞

**同步阻塞模型（传统多线程爬虫）**: 想象一位餐厅服务员, 接到一桌客人的点单后, 他把订单交给厨房, 然后站在厨房门口死等, 什么也不做。直到厨师喊"好了！", 他才端菜回去。期间, 大堂里其他顾客举手呼唤, 无人响应。

**异步非阻塞模型（asyncio 协程）**: 服务员接到点单, 把订单夹到厨房的传菜夹上（向操作系统注册 I/O 事件）, 立刻转身去服务大堂里举手的其他顾客。当厨房的铃声响起（操作系统通知 I/O 就绪）, 他才折回来端那桌的菜。一个服务员, 服务了整个大堂。

---

## 19.2 物理本质: 事件循环与生成器内核

### 事件循环的机械构造

事件循环（Event Loop）在本质上就是一个永不退出的 `while True` 死循环, 它在幕后的行为逻辑如下:

```python
# 伪代码: 事件循环的物理骨架
while True:
    # 1. 询问操作系统内核: 当前哪些 I/O 文件描述符已经就绪?
    #    Linux 底层调用 epoll_wait(), Windows 调用 IOCP
    #    这个调用本身是非阻塞的, 有超时时间
    ready_events = epoll.poll(timeout=最近的定时器到期时间)

    # 2. 遍历所有就绪事件, 唤醒对应的协程
    for event in ready_events:
        coroutine = event_to_coroutine_map[event]
        coroutine.send(None)  # 将控制权注入协程, 让它继续跑

    # 3. 检查并触发所有已到期的定时器回调
    run_expired_timers()
```

在 Linux 上, 这个多路复用机制叫做 `epoll`; 在 macOS 上叫 `kqueue`; 在 Windows 上叫 `IOCP`。Python 的 `asyncio` 库在启动时会自动选择当前平台性能最优的实现。

### 物理拓扑图: Python asyncio 单线程流转

```
┌─────────────────────────────────────────────────────────────────────┐
│                     单线程物理边界 (Single OS Thread)                 │
│                                                                     │
│   ┌─────────────────────────────────────────────────────────────┐   │
│   │              事件循环 (Event Loop) — 中央调度器               │   │
│   │                                                             │   │
│   │   ┌──────────┐   await 挂起    ┌──────────────────────────┐ │   │
│   │   │ 协程 A    │ ─────────────► │  挂起队列 / I/O 等待池    │ │   │
│   │   │(正在运行) │                │  [协程A: 等待网络响应]    │ │   │
│   │   └──────────┘                │  [协程C: 等待文件读取]    │ │   │
│   │        │                      └──────────────────────────┘ │   │
│   │        │ 控制权返还事件循环                      │           │   │
│   │        ▼                                        │ epoll 通知 │   │
│   │   ┌──────────┐                                  │ I/O 就绪   │   │
│   │   │ 事件循环  │ ◄────────────────────────────────┘           │   │
│   │   │(调度决策) │                                              │   │
│   │   └──────────┘                                              │   │
│   │        │ 分配控制权                                          │   │
│   │        ▼                                                     │   │
│   │   ┌──────────┐                                              │   │
│   │   │ 协程 B    │  (趁协程A等待期间, 协程B获得CPU执行权)        │   │
│   │   │(正在运行) │                                              │   │
│   │   └──────────┘                                              │   │
│   └─────────────────────────────────────────────────────────────┘   │
│                                                                     │
│   底层系统调用层: epoll(Linux) / kqueue(macOS) / IOCP(Windows)       │
└─────────────────────────────────────────────────────────────────────┘
```

**关键物理事实**: 在任意时刻, 只有一个协程持有 CPU 控制权并在执行代码。协程与协程之间的切换发生在 `await` 关键字处, 且切换过程完全在用户态（User Space）完成, 无需进入内核, 因此开销极低。

### 协程的爷爷: 从 `yield` 到 `async/await` 的技术演进

理解协程的底牌, 必须先看懂生成器（Generator）。

**第一代: `yield` — 可暂停的函数**

```python
def counter():
    print("开始计数")
    yield 1      # 在此处暂停, 将 1 返回给调用者, 保留函数栈帧
    print("继续计数")
    yield 2      # 再次暂停, 将 2 返回给调用者
    print("结束")

gen = counter()   # 仅创建生成器对象, 函数体一行未执行
print(next(gen))  # 驱动函数执行到第一个 yield, 打印"开始计数", 返回 1
print(next(gen))  # 从上次暂停处恢复, 打印"继续计数", 返回 2
```

`yield` 揭示了一个革命性的事实: **一个 Python 函数可以被暂停在中间某行, 将执行权交还给调用者, 并在未来从断点处精确恢复**。这就是协程状态机的物理基础。

**第二代: `yield from` — 委托链的出现（PEP 380, Python 3.3）**

`yield from` 允许一个生成器将迭代权委托给另一个可迭代对象, 并透传所有的值和异常。这奠定了异步调用链的基础。

**第三代: `async/await` — 语义的最终升华（PEP 492, Python 3.5）**

`async def` 和 `await` 是对 `yield from` 协议的语法糖封装和语义升级, 明确区分了"异步协程"和"普通生成器", 让代码意图更清晰。在 CPython 解释器的底层, 一个 `async def` 函数仍然被编译成一个特殊的代码对象（Code Object）, 其状态机的挂起与恢复机制与生成器一脉相承。

> **Note**: *协程的本质是一个"可以被暂停执行、在挂起时保存完整执行现场（局部变量 + 指令指针）、并能在未来任意时刻从断点处精确恢复"的特殊状态机函数。这与操作系统的线程上下文切换在逻辑上同构, 但实现开销低了数个数量级。*

---

## 19.3 原生实战: `async` 与 `await` 的生存法则

### 协程函数的物理诞生

```python
import asyncio

# async def 定义的是协程函数 (Coroutine Function), 不是普通函数
async def fetch_page(url: str) -> str:
    # await 是控制权的交接点:
    # 当前协程在此处挂起, 控制权归还事件循环
    # asyncio.sleep 向事件循环注册一个定时器, 模拟网络 I/O 等待
    await asyncio.sleep(1)
    return f"页面内容: {url}"

# ⚠️ 关键警告: 直接调用协程函数不会执行任何代码
# 它只返回一个惰性的、未激活的协程对象
coro_obj = fetch_page("https://example.com")
print(type(coro_obj))   # <class 'coroutine'>
print(coro_obj)         # <coroutine object fetch_page at 0x...>

# 协程对象此刻是死的, 没有任何一行函数体被执行
# 必须将它交给事件循环才能激活
```

### 唤醒能量源: `asyncio.run()`

`asyncio.run()` 是整个异步世界的唯一入口。它的职责是:
1. 创建一个全新的事件循环实例。
2. 将传入的协程对象注册为根任务并立即调度运行。
3. 运行事件循环直到根任务完成。
4. 关闭并清理事件循环。

```python
import asyncio

async def main():
    # asyncio.sleep(0) 让出控制权一次, 让事件循环有机会调度其他任务
    await asyncio.sleep(0)
    print("主协程执行完毕")

# asyncio.run 是 Python 3.7+ 推荐的唯一事件循环启动方式
# 禁止在一个已运行的事件循环内嵌套调用 asyncio.run()
asyncio.run(main())
```

### 控制权交接标志 `await`

`await` 的物理含义是一条精确的三步指令:

1. **挂起自身**: 将当前协程的执行现场（局部变量、指令指针）冻结保存。
2. **归还控制权**: 将 CPU 控制权交还给事件循环调度器。
3. **登记唤醒条件**: 告知事件循环"当 `await` 后面的对象完成时, 来唤醒我"。

`await` 只能用在 `async def` 函数内部, 且只能 `await` 一个 **Awaitable 对象**（协程对象、`asyncio.Task`、`asyncio.Future`）。

### 无损对比验证: 同步死等 vs. 异步让权

```python
import asyncio
import time

# ──────────────────────────────────────────────
# 场景一: 同步阻塞 — 串行死等, 总耗时累加
# ──────────────────────────────────────────────
def sync_demo():
    print(f"\n[同步] 开始: {time.strftime('%H:%M:%S')}")

    # time.sleep 直接阻塞操作系统线程, 事件循环(如有)被整体冻结
    time.sleep(1)
    print(f"[同步] 任务A完成: {time.strftime('%H:%M:%S')}")

    time.sleep(1)
    print(f"[同步] 任务B完成: {time.strftime('%H:%M:%S')}")

    # 总耗时 ≈ 1s + 1s = 2s, 两个任务串行执行

# ──────────────────────────────────────────────
# 场景二: 异步非阻塞 — 并发交替, 总耗时取最长
# ──────────────────────────────────────────────
async def task_a():
    print(f"[异步] 任务A 启动: {time.strftime('%H:%M:%S')}")
    # await 让出控制权, 事件循环趁机去跑 task_b
    # 当前线程物理上并没有睡眠, 只是协程A被挂起
    await asyncio.sleep(1)
    print(f"[异步] 任务A 完成: {time.strftime('%H:%M:%S')}")

async def task_b():
    print(f"[异步] 任务B 启动: {time.strftime('%H:%M:%S')}")
    await asyncio.sleep(1)
    print(f"[异步] 任务B 完成: {time.strftime('%H:%M:%S')}")

async def async_demo():
    print(f"\n[异步] 开始: {time.strftime('%H:%M:%S')}")
    # asyncio.gather 同时调度两个协程进入事件循环
    # 它们的 await asyncio.sleep(1) 几乎同时发生
    # 因此总耗时 ≈ max(1s, 1s) = 1s, 而非 1s + 1s = 2s
    await asyncio.gather(task_a(), task_b())
    print(f"[异步] 全部完成: {time.strftime('%H:%M:%S')}")

sync_demo()          # 耗时约 2 秒
asyncio.run(async_demo())  # 耗时约 1 秒
```

**预期输出**:
```
[同步] 开始: 10:00:00
[同步] 任务A完成: 10:00:01
[同步] 任务B完成: 10:00:02     ← 串行累计, 总耗时 2s

[异步] 开始: 10:00:02
[异步] 任务A 启动: 10:00:02
[异步] 任务B 启动: 10:00:02    ← 几乎同时启动
[异步] 任务A 完成: 10:00:03
[异步] 任务B 完成: 10:00:03    ← 几乎同时完成, 总耗时仅 1s
```

---

## 19.4 掌控雷电: 多任务并发控制矩阵

### 任务的包装: `asyncio.create_task()`

调用 `asyncio.create_task()` 会立即将协程包装成一个 `Task` 对象并注册进事件循环的就绪队列。它是 `asyncio.Future` 的子类, 代表一个"正在后台运行的异步操作实体"。

**Task 与 Future 的关系**:
- `Future`: 代表一个"尚未完成的异步操作结果占位符", 是底层原语。
- `Task`: 是 `Future` 的子类, 在 `Future` 的基础上封装了协程的驱动逻辑, 是日常开发中直接使用的实体。

```python
import asyncio
import time

async def download(name: str, delay: float) -> str:
    print(f"  [{name}] 开始下载, 预计 {delay}s")
    # 挂起点: 控制权归还事件循环, 同时注册 delay 秒后唤醒的定时器
    await asyncio.sleep(delay)
    result = f"{name} 下载完成"
    print(f"  [{name}] ✓ {result}")
    return result

async def main():
    print("=== create_task 演示 ===")
    start = time.perf_counter()

    # create_task 立即将协程注册进事件循环就绪队列
    # 此时 task_a 和 task_b 已经在"后台排队", 但尚未获得 CPU 执行权
    # 当前协程(main)仍持有控制权, 直到遇到下一个 await
    task_a = asyncio.create_task(download("图片A", 2.0))
    task_b = asyncio.create_task(download("图片B", 1.0))

    # await task 将控制权交还事件循环, 并等待 task 完成
    # 事件循环此时会交替运行 task_a 和 task_b
    result_a = await task_a
    result_b = await task_b

    elapsed = time.perf_counter() - start
    print(f"总耗时: {elapsed:.2f}s (而非串行的 3.0s)")

asyncio.run(main())
```

### 并发控制: `asyncio.gather()` 的细节

`asyncio.gather()` 是生产环境中批量并发任务的标准范式, 它接受任意数量的 Awaitable 对象, 并发调度所有任务, 按照**传入顺序**（而非完成顺序）收集并返回结果列表。

```python
import asyncio

async def fetch(url: str, delay: float) -> str:
    await asyncio.sleep(delay)
    return f"响应内容: {url}"

async def main():
    urls = [
        ("https://api.site-a.com", 1.5),
        ("https://api.site-b.com", 0.5),
        ("https://api.site-c.com", 2.0),
    ]

    # gather 将所有协程同时注册进事件循环
    # return_exceptions=True: 即使某个任务抛出异常, 其他任务仍继续运行
    # 异常对象会作为结果项出现在返回列表中, 而不是中断整个 gather
    results = await asyncio.gather(
        *[fetch(url, delay) for url, delay in urls],
        return_exceptions=True
    )

    # results 的顺序与传入顺序一致, 与任务完成时间无关
    for i, result in enumerate(results):
        if isinstance(result, Exception):
            print(f"任务 {i} 失败: {result}")
        else:
            print(f"任务 {i} 成功: {result}")

    # 总耗时 ≈ max(1.5, 0.5, 2.0) = 2.0s, 而非串行的 4.0s

asyncio.run(main())
```

### ⚠️ 高危避坑: 毒杀事件循环的隐式阻塞

这是 asyncio 开发中最常见、危害最严重的错误:

```python
import asyncio
import time
import requests  # 同步阻塞的 HTTP 库

async def bad_coroutine():
    print("开始请求...")
    # ❌ 致命错误: requests.get 是同步阻塞调用
    # 它会直接占用操作系统线程, 物理卡住整条线程
    # 事件循环整体冻结, 所有其他协程全部停止响应
    response = requests.get("https://httpbin.org/delay/2")
    print("请求完成")

async def heartbeat():
    for i in range(10):
        print(f"  心跳 {i}")
        await asyncio.sleep(0.3)  # 正常情况每 0.3s 跳一次

async def main():
    # 预期: heartbeat 每 0.3s 打印一次, bad_coroutine 在后台等待
    # 实际: bad_coroutine 的 requests.get 冻结整条线程
    #       heartbeat 在 requests.get 返回前完全无法运行
    await asyncio.gather(bad_coroutine(), heartbeat())

asyncio.run(main())
```

> **Note**: *asyncio 是单线程模型。任何同步阻塞调用都会物理卡死唯一的那条线程, 事件循环无法继续轮询, 所有在等待 I/O 的协程将全部冻结。这是原理层面的必然, 不是 bug。*

### 破局之道: `run_in_executor` 线程池接管

当项目中存在无法替换的老旧同步库（如遗留的同步数据库驱动、CPU 密集型计算模块）时, 使用 `loop.run_in_executor()` 将阻塞操作卸载到线程池, 实现物理隔离:

```python
import asyncio
import time
import requests
from concurrent.futures import ThreadPoolExecutor

# ──────────────────────────────────────────────
# 这是一个无法改造的老旧同步函数
# ──────────────────────────────────────────────
def legacy_sync_request(url: str) -> str:
    # 此函数内部是同步阻塞的, 我们无法修改它
    response = requests.get(url, timeout=10)
    return response.text[:50]

async def safe_async_request(url: str) -> str:
    loop = asyncio.get_running_loop()

    # run_in_executor 将同步函数提交给线程池执行
    # 物理上: legacy_sync_request 在一个独立的工作线程中阻塞等待
    # 主线程(事件循环所在线程)完全不受影响, 继续调度其他协程
    # await 在此挂起当前协程, 等线程池的工作线程完成后再唤醒
    result = await loop.run_in_executor(
        None,                    # None 表示使用默认的全局线程池
        legacy_sync_request,     # 要在线程池中执行的同步函数
        url                      # 传给该函数的参数
    )
    return result

async def heartbeat():
    for i in range(5):
        print(f"  ✓ 事件循环正常跳动 [{i}]")
        await asyncio.sleep(0.5)

async def main():
    print("=== run_in_executor 物理隔离演示 ===")
    start = time.perf_counter()

    # 同步阻塞请求被隔离进线程池, 心跳协程正常运行
    results = await asyncio.gather(
        safe_async_request("https://httpbin.org/delay/2"),
        heartbeat(),
    )

    elapsed = time.perf_counter() - start
    print(f"\n请求结果(前50字符): {results[0]}")
    print(f"总耗时: {elapsed:.2f}s, 心跳全程未被卡断")

asyncio.run(main())
```

**预期输出**:
```
=== run_in_executor 物理隔离演示 ===
  ✓ 事件循环正常跳动 [0]
  ✓ 事件循环正常跳动 [1]
  ✓ 事件循环正常跳动 [2]
  ✓ 事件循环正常跳动 [3]
  ✓ 事件循环正常跳动 [4]
请求结果(前50字符): ...
总耗时: 2.xx s, 心跳全程未被卡断
```

心跳在整个同步请求期间始终正常运行, 证明主事件循环没有被阻塞。

### 孤儿协程警告

```python
import asyncio

async def orphan():
    await asyncio.sleep(1)
    print("我永远不会被打印")

async def main():
    # ❌ 既没有 await, 也没有丢进 gather 或 create_task
    # 这个协程对象被创建后直接被垃圾回收
    orphan()  # RuntimeWarning: coroutine 'orphan' was never awaited

asyncio.run(main())
```

Python 会在程序退出时打印:
```
RuntimeWarning: coroutine 'orphan' was never awaited
```

**根本原因**: 协程函数调用只创建了一个惰性对象。没有驱动力（`await` / `create_task` / `gather`）注入这个对象, 它就是一具永远不会苏醒的躯壳。工程实践中, 此类警告往往意味着一个静默的业务逻辑缺陷——某项关键任务从未被执行。

---

## 19.5 异步生态与现代风向

### 生态换血: 同步库 vs. 异步库替代矩阵

进入 asyncio 异步世界后, 所有与外部 I/O 交互的同步库都必须替换为对应的异步版本。只有整条调用链全部是非阻塞的, 异步引擎才能发挥出最大吞吐量。

| 功能领域 | 同步库 (禁止在协程中使用) | 异步替代库 |
|---------|--------------------------|------------|
| HTTP 请求 | `requests` | `aiohttp`, `httpx` (async) |
| MySQL | `pymysql`, `mysqlclient` | `aiomysql`, `asyncmy` |
| PostgreSQL | `psycopg2` | `asyncpg`, `psycopg3` (async) |
| Redis | `redis-py` (sync) | `aioredis`, `redis-py` (async mode) |
| MongoDB | `pymongo` (sync) | `motor` |
| 文件 I/O | 内置 `open()` | `aiofiles` |
| DNS 解析 | `socket.getaddrinfo()` | `aiodns` |
| Web 框架 | `Flask`, `Django` (sync) | `FastAPI`, `Sanic`, `aiohttp.web` |
| 任务队列 | `Celery` (sync) | `arq`, `taskiq` |

> **Note**: *使用 `httpx` 时需显式以异步模式调用: `async with httpx.AsyncClient() as client`。`httpx` 同时支持同步和异步两种模式, 在协程中务必使用异步模式。*

### 核心价值总结

| 维度 | 传统多线程 | asyncio 异步 |
|------|-----------|-------------|
| 并发单元 | 操作系统线程 | 协程（用户态） |
| 内存开销（万并发） | ~80 GB（8MB × 10,000） | ~几十 MB |
| 上下文切换 | 内核态切换（微秒级代价） | 用户态切换（纳秒级代价） |
| 适用场景 | CPU 密集型任务 | I/O 密集型高并发 |
| GIL 限制 | 受 GIL 限制（CPython） | 无需考虑 GIL（单线程） |
| 代码复杂度 | 竞争条件、锁、死锁风险高 | 单线程无竞争, 逻辑更清晰 |

asyncio 并非银弹。它的最大战场是 **I/O 密集型高并发场景**（HTTP 服务、数据库读写、消息队列）。对于 CPU 密集型任务（图像处理、数值计算），应使用 `multiprocessing` 多进程绕过 GIL 限制。

---

## 课后练习题与全量参考答案

### 题目 1: 多任务异步下载器模拟

编写一个模拟高并发图片下载器的 Python 异步程序, 创建 5 个模拟下载任务, 每个任务通过 `asyncio.sleep` 模拟不同的网络延迟, 使用 `asyncio.create_task` 和 `asyncio.gather` 实现并发, 并按顺序打印所有下载结果。

**参考答案**:

```python
import asyncio
import time

# 模拟单张图片的下载过程
async def download_image(image_id: int, delay: float) -> str:
    print(f"  [图片{image_id}] 开始下载, 模拟网络延迟 {delay:.1f}s")

    # 挂起点: 当前协程在此暂停, 控制权交还事件循环
    # 事件循环此时会去运行其他就绪的协程
    # delay 秒后, 事件循环定时器触发, 唤醒此协程继续执行
    await asyncio.sleep(delay)

    result = f"图片{image_id}.jpg [大小: {int(delay * 100)}KB]"
    print(f"  [图片{image_id}] ✓ 下载完成")
    return result

async def main():
    # 定义 5 个下载任务的参数: (图片ID, 模拟延迟秒数)
    tasks_config = [
        (1, 2.0),
        (2, 0.5),
        (3, 1.5),
        (4, 0.8),
        (5, 1.2),
    ]

    print(f"下载器启动, 共 {len(tasks_config)} 个任务")
    start = time.perf_counter()

    # create_task 将每个协程立即注册进事件循环就绪队列
    # 所有任务几乎同时开始, 而非等待上一个完成才启动下一个
    tasks = [
        asyncio.create_task(download_image(img_id, delay))
        for img_id, delay in tasks_config
    ]

    # gather 等待所有任务完成, 结果列表的顺序与 tasks 列表顺序一致
    # 即使图片2(0.5s)最先完成, results[0] 仍然是图片1的结果
    results = await asyncio.gather(*tasks)

    elapsed = time.perf_counter() - start
    print(f"\n===== 下载报告 =====")
    for result in results:
        print(f"  ✓ {result}")
    print(f"\n总耗时: {elapsed:.2f}s")
    print(f"若串行下载需: {sum(d for _, d in tasks_config):.1f}s")
    print(f"并发加速比: {sum(d for _, d in tasks_config) / elapsed:.1f}x")

asyncio.run(main())
```

**预期输出**:
```
下载器启动, 共 5 个任务
  [图片1] 开始下载, 模拟网络延迟 2.0s
  [图片2] 开始下载, 模拟网络延迟 0.5s
  [图片3] 开始下载, 模拟网络延迟 1.5s
  [图片4] 开始下载, 模拟网络延迟 0.8s
  [图片5] 开始下载, 模拟网络延迟 1.2s
  [图片2] ✓ 下载完成
  [图片4] ✓ 下载完成
  [图片5] ✓ 下载完成
  [图片3] ✓ 下载完成
  [图片1] ✓ 下载完成

===== 下载报告 =====
  ✓ 图片1.jpg [大小: 200KB]
  ✓ 图片2.jpg [大小: 50KB]
  ✓ 图片3.jpg [大小: 150KB]
  ✓ 图片4.jpg [大小: 80KB]
  ✓ 图片5.jpg [大小: 120KB]

总耗时: 2.00s
若串行下载需: 6.0s
并发加速比: 3.0x
```

---

### 题目 2: 防死锁线程池隔离器

展示同步阻塞函数毒杀事件循环的过程, 并用 `ThreadPoolExecutor` 进行物理隔离重构。

**参考答案**:

```python
import asyncio
import time
from concurrent.futures import ThreadPoolExecutor

# ──────────────────────────────────────────────
# 这是一个无法改造的遗留同步函数
# 模拟一个耗时 2 秒的同步阻塞操作（如老旧数据库驱动的查询）
# ──────────────────────────────────────────────
def legacy_blocking_query(query_id: int) -> str:
    # time.sleep 直接阻塞操作系统线程
    # 在此期间, 调用此函数的线程物理上无法执行任何其他代码
    time.sleep(2)
    return f"查询{query_id}的结果数据"

# ──────────────────────────────────────────────
# 心跳协程: 验证事件循环是否正常运转
# 若事件循环被阻塞, 此协程的打印间隔将明显超过 0.3s
# ──────────────────────────────────────────────
async def heartbeat(label: str):
    for i in range(7):
        print(f"  [{label}] 心跳 {i} at {time.strftime('%H:%M:%S')}")
        await asyncio.sleep(0.3)

# ──────────────────────────────────────────────
# 演示一: 直接在协程中调用同步阻塞函数 (错误示范)
# ──────────────────────────────────────────────
async def bad_query():
    print(f"\n[错误] 开始同步查询 at {time.strftime('%H:%M:%S')}")
    # ❌ 直接调用同步函数, 主线程被 time.sleep(2) 物理卡住
    # 事件循环在这 2 秒内无法运转, 心跳协程被迫冻结
    result = legacy_blocking_query(1)
    print(f"[错误] 查询完成 at {time.strftime('%H:%M:%S')}: {result}")

async def demo_bad():
    print("=" * 40)
    print("演示一: 阻塞版本 (心跳将被冻结 2s)")
    print("=" * 40)
    # 心跳和查询同时运行, 但查询会冻结心跳
    await asyncio.gather(bad_query(), heartbeat("冻结版"))

# ──────────────────────────────────────────────
# 演示二: 使用 run_in_executor 物理隔离 (正确方案)
# ──────────────────────────────────────────────
async def safe_query():
    print(f"\n[正确] 开始异步查询 at {time.strftime('%H:%M:%S')}")
    loop = asyncio.get_running_loop()

    # run_in_executor 将同步函数提交给线程池中的工作线程执行
    # 主线程(事件循环)此刻完全释放, 可继续调度心跳协程
    # await 在此挂起 safe_query 协程, 等线程池任务完成后唤醒
    result = await loop.run_in_executor(
        None,                    # 使用默认全局线程池
        legacy_blocking_query,   # 待执行的同步函数
        2                        # 传入的参数: query_id=2
    )
    print(f"[正确] 查询完成 at {time.strftime('%H:%M:%S')}: {result}")

async def demo_good():
    print("\n" + "=" * 40)
    print("演示二: 隔离版本 (心跳全程正常跳动)")
    print("=" * 40)
    await asyncio.gather(safe_query(), heartbeat("健康版"))

async def main():
    await demo_bad()
    # 暂停 1 秒, 视觉上分隔两个演示
    await asyncio.sleep(1)
    await demo_good()

asyncio.run(main())
```

**预期输出对比**:
```
========================================
演示一: 阻塞版本 (心跳将被冻结 2s)
========================================
[错误] 开始同步查询 at 10:00:00
  [冻结版] 心跳 0 at 10:00:00
# ← 此处沉默约 2 秒, 心跳被完全冻结
  [冻结版] 心跳 1 at 10:00:02   ← 间隔 2s, 不是预期的 0.3s！
[错误] 查询完成 at 10:00:02: 查询1的结果数据

========================================
演示二: 隔离版本 (心跳全程正常跳动)
========================================
[正确] 开始异步查询 at 10:00:03
  [健康版] 心跳 0 at 10:00:03
  [健康版] 心跳 1 at 10:00:03   ← 间隔正常 0.3s ✓
  [健康版] 心跳 2 at 10:00:04   ← 间隔正常 0.3s ✓
  [健康版] 心跳 3 at 10:00:04
  [健康版] 心跳 4 at 10:00:04
  [健康版] 心跳 5 at 10:00:05
[正确] 查询完成 at 10:00:05: 查询2的结果数据
  [健康版] 心跳 6 at 10:00:05
```

两次演示的心跳间隔对比, 直观证明了 `run_in_executor` 的物理隔离效果。

---

## 本章总结

| 知识点 | 核心结论 |
|--------|---------|
| asyncio 物理本质 | 单线程 + 用户态协程切换 + 内核 epoll/IOCP 多路复用 |
| 事件循环 | `while True` 死循环, 轮询 I/O 就绪事件并精准唤醒协程 |
| 协程底层 | 状态机函数, 从生成器 `yield` 演进而来 |
| `await` 语义 | 挂起自身 + 归还控制权 + 登记唤醒条件 |
| 最大陷阱 | 在协程中调用同步阻塞函数将冻结整个事件循环 |
| 应急方案 | `run_in_executor` 将同步代码物理隔离至线程池 |
| 生态要求 | 整条 I/O 链路必须全部替换为异步库才能发挥最大性能 |

> **Note**: *asyncio 的高并发优势仅在 I/O 密集型场景下成立。对于 CPU 密集型任务（如科学计算、图像处理）, 请使用 `multiprocessing` 模块开启多进程, 以真正绕过 GIL 利用多核 CPU。*
