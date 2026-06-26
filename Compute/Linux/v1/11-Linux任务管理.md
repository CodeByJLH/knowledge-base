# 1. 前台与后台的博弈 - 作业控制机制

## 1.1 什么是"作业"(Job)？

在 Shell 的视角下, **作业(Job)** 是由 Shell 创建并管理的一个或多个进程的集合(即**进程组**, Process Group)。每个作业拥有一个独立的**作业号(Job ID, JID)**, 区别于操作系统层面的 **PID(进程 ID)**。

Shell 维护一张作业表, `jobs` 命令可实时查看: 

```bash
# 查看当前 Shell 会话的所有后台作业
jobs
# 输出示例: 
# [1]-  Running    sleep 100 &
# [2]+  Stopped    vim /etc/hosts
```

输出字段解析: 
- `[1]`: 作业号
- `+`: 当前作业(most recent job)；`-`: 前一个作业
- `Running` / `Stopped`: 作业状态
- `sleep 100 &`: 启动命令

**`jobs` 常用选项: **

```bash
jobs -l   # 同时显示 PID
jobs -p   # 仅显示 PID
jobs -r   # 仅显示 Running 状态的作业
jobs -s   # 仅显示 Stopped 状态的作业
```

---

## 1.2 SIGTSTP 信号: 暂停(suspend)的底层原理

当用户在终端按下 **`Ctrl+Z`** 时, 终端驱动程序向**前台进程组**中的所有进程发送 **`SIGTSTP`(Signal 20)** 信号。

```
用户按下 Ctrl+Z
     │
     ▼
终端驱动(tty driver)捕获到该按键
     │
     ▼
内核向前台进程组发送 SIGTSTP 信号
     │
     ▼
进程默认行为: 进入 Stopped(T)状态, 释放 CPU
     │
     ▼
Shell 将该进程从前台进程组移入后台作业表, 状态标记为 Stopped
```

**`SIGTSTP` vs `SIGSTOP` 的关键区别: **

| 信号 | 编号 | 是否可被捕获/忽略 | 触发方式 |
|------|------|-------------------|----------|
| `SIGTSTP` | 20 | **可以**(进程可注册处理函数) | `Ctrl+Z` 或 `kill -TSTP <pid>` |
| `SIGSTOP` | 19 | **不可以**(内核强制执行) | `kill -STOP <pid>` |

这意味着某些守护进程(如 `gdb`)会**捕获 `SIGTSTP`** 以执行清理逻辑, 而非直接暂停。

**手动模拟 suspend: **

```bash
# 向指定 PID 发送 SIGTSTP
kill -TSTP <pid>

# 等价的信号写法
kill -20 <pid>
```

---

## 1.3 SIGCONT 信号: bg 与 fg 的恢复机制

**`SIGCONT`(Signal 18)** 是恢复已停止进程的唯一途径。`bg` 和 `fg` 命令本质上都是通过发送 `SIGCONT` 来唤醒进程的, 区别仅在于将进程恢复到哪个执行环境。

### `bg`: 在后台继续运行

```bash
# 将最近暂停的作业放入后台运行
bg

# 将指定作业号的作业放入后台运行
bg %2

# 等价的底层操作(Shell 内部实际执行)
# 1. 将进程组移出前台进程组
# 2. kill -CONT <pgid>  发送 SIGCONT
# 3. 进程在后台继续执行, 但 stdin 仍绑定到终端(尝试读取会收到 SIGTTIN)
```

**重要细节**: 后台进程若尝试**读取终端输入**, 内核会向其发送 **`SIGTTIN`** 信号, 再次暂停该进程。这是后台进程因"等待输入"而意外停止的常见原因。

### `fg`: 恢复到前台运行

```bash
# 将最近的后台作业恢复到前台
fg

# 将作业号为 1 的作业恢复到前台
fg %1

# 底层操作: 
# 1. 将进程组设置为终端的前台进程组(tcsetpgrp)
# 2. kill -CONT <pgid>  发送 SIGCONT
# 3. Shell 自身进入等待(wait)状态, 直到前台进程结束
```

## 完整的前台↔后台转换流程图

```
┌─────────────────────────────────────────────────────────┐
│                     Shell 作业状态机                      │
│                                                         │
│   command &          bg %n                              │
│   ┌──────►  Running  ◄──────┐                           │
│   │         (后台)           │                           │
│   │           │              │  SIGCONT                 │
│   │      SIGTTOU/            │                          │
│   │      SIGTTIN             │                          │
│   │           │              │                          │
│   │           ▼              │                          │
│  前台  ──► Stopped  ─────────┘                           │
│  运行     (暂停)    Ctrl+Z/SIGTSTP                        │
│   ▲           │                                         │
│   │           │  fg %n                                  │
│   └───────────┘  (SIGCONT + 设为前台进程组)               │
└─────────────────────────────────────────────────────────┘
```

## 快速实践演示

```bash
# 1. 启动一个占用前台的耗时命令
$ ping -c 1000 8.8.8.8
64 bytes from 8.8.8.8: icmp_seq=1 ...

# 2. 按 Ctrl+Z 暂停
^Z
[1]+  Stopped    ping -c 1000 8.8.8.8

# 3. 查看作业列表
$ jobs -l
[1]+  12345 Stopped    ping -c 1000 8.8.8.8

# 4. 恢复到后台运行
$ bg %1
[1]+ ping -c 1000 8.8.8.8 &

# 5. 继续工作...
$ ls /var/log

# 6. 将 ping 拉回前台
$ fg %1
ping -c 1000 8.8.8.8
64 bytes from 8.8.8.8: icmp_seq=8 ...
```

---

# 2. 任务的"永生"与隔离 - disown` 与 `sleep`

## 2.1 SIGHUP 信号: 会话终止的"死亡通知"

理解 `disown` 必须先理解 **`SIGHUP`(Signal 1)** 的传播机制。

当用户关闭终端或 SSH 连接断开时, 内核向**会话领导进程**(通常是 Shell)发送 `SIGHUP`。Shell 收到 `SIGHUP` 后, 会**将该信号转发给它的所有作业**(前台和后台), 默认行为是终止这些进程。

```
SSH 连接断开
     │
     ▼
内核向 Shell(会话领导)发送 SIGHUP
     │
     ▼
Shell 向其作业表中的所有进程组发送 SIGHUP
     │
     ▼
各进程默认行为: 终止(exit)
```

这就是为什么直接在后台运行 `long_task &` 后关闭终端, 任务会消失的根本原因。

---

## 2.2 `disown`: 从 Shell 的作业表中"除名"

**`disown`** 命令将指定作业从 Shell 的作业表中移除。一旦作业不在作业表中, Shell 关闭时就**不会向它发送 `SIGHUP`**, 进程得以存活。

```bash
# 语法
disown [选项] [作业号或PID]

# 常用选项: 
# -h  不从作业表移除, 但标记为"不发送 SIGHUP"(保留在 jobs 输出中)
# -a  对作业表中所有作业执行 disown
# -r  仅对 Running 状态的作业执行 disown
```

**操作演示: **

```bash
# 1. 启动后台任务
$ ./data_processing.sh > output.log 2>&1 &
[1] 23456

# 2. 确认作业在作业表中
$ jobs
[1]+  Running    ./data_processing.sh > output.log 2>&1 &

# 3. 将作业从作业表中移除
$ disown %1

# 4. 确认作业表已清空
$ jobs
# (无输出)

# 5. 进程仍在运行(通过 PID 查询)
$ ps -p 23456
  PID TTY          TIME CMD
23456 pts/0    00:00:03 data_processing.sh
```

**`-h` 选项的使用场景: **

当你需要**继续监控**作业(保留在 `jobs` 输出)但又不希望它在会话结束时被杀死时: 

```bash
$ disown -h %1
$ jobs
[1]+  Running    ./data_processing.sh > output.log 2>&1 &
# 关闭终端后, 进程依然存活
```

---

## 2.3 `disown` 后进程的归属变化

`disown` 后, 进程从 Shell 的子进程变成了**孤儿进程(Orphan Process)**, 被 `init`(PID 1)或 `systemd` 收养。

```
disown 前: 
Shell (PID 1000)
  └── data_processing.sh (PID 23456)  ← 在作业表中, 会收到 SIGHUP

disown 后: 
Shell (PID 1000) ── [Shell 关闭后消失]
systemd / init (PID 1)
  └── data_processing.sh (PID 23456)  ← 父进程变为 1, 不再受 SIGHUP 影响
```

验证父进程变化: 

```bash
# 查看进程的父进程 ID
$ ps -o pid,ppid,cmd -p 23456
  PID  PPID CMD
23456  1000 bash data_processing.sh   # 关闭终端前, PPID = Shell PID

# 关闭终端后重新连接, 再次查询
$ ps -o pid,ppid,cmd -p 23456
  PID  PPID CMD
23456     1 bash data_processing.sh   # PPID 变为 1(被 init 收养)
```

> **`disown` vs `nohup` 的选择: **
>
> | 特性 | `nohup` | `disown` |
> |------|---------|---------|
> | 使用时机 | 启动命令**之前** | 命令**已经运行**后 |
> | 原理 | 让进程忽略 SIGHUP(`SIG_IGN`) | 从 Shell 作业表移除 |
> | stdout 重定向 | 自动重定向到 `nohup.out` | 需手动处理 |
> | 是否能查看 jobs | 否 | 可用 `-h` 保留 |

---

## 2.4 `sleep`: 脚本调度的时间基石

`sleep` 是脚本中最基础的**延迟/定时控制**工具, 其底层通过 `nanosleep(2)` 或 `clock_nanosleep(2)` 系统调用实现精确等待。

```bash
# 基本语法(支持后缀: s秒、m分钟、h小时、d天)
sleep NUMBER[SUFFIX]

sleep 5       # 等待 5 秒
sleep 1.5     # 等待 1.5 秒(支持小数)
sleep 2m      # 等待 2 分钟
sleep 1h30m   # 注意: 这不是一个参数, 需要写成: sleep $((90*60))
sleep 1h 30m  # 多个参数相加: 等待 1.5 小时
```

**`sleep` 在脚本中的核心应用场景: **

### 场景一: 轮询等待(Polling Loop)

```bash
#!/bin/bash
# 等待服务就绪
MAX_WAIT=60
INTERVAL=5
elapsed=0

while ! curl -s http://localhost:8080/health > /dev/null 2>&1; do
    if [ $elapsed -ge $MAX_WAIT ]; then
        echo "ERROR: Service failed to start within ${MAX_WAIT}s"
        exit 1
    fi
    echo "Waiting for service... (${elapsed}s elapsed)"
    sleep $INTERVAL
    elapsed=$((elapsed + INTERVAL))
done
echo "Service is ready!"
```

### 场景二: 限速(Rate Limiting)

```bash
#!/bin/bash
# 批量 API 调用限速, 避免触发 429 Too Many Requests
for item in "${items[@]}"; do
    call_api "$item"
    sleep 0.5   # 每次调用间隔 500ms, 限制为 2 req/s
done
```

### 场景三: 定时触发(Timed Trigger)

```bash
#!/bin/bash
# 在特定时刻执行(配合 date 计算等待时间)
TARGET="23:00:00"
NOW=$(date +%s)
TARGET_TS=$(date -d "today $TARGET" +%s)

# 如果目标时间已过, 等到明天
if [ $TARGET_TS -lt $NOW ]; then
    TARGET_TS=$((TARGET_TS + 86400))
fi

WAIT=$((TARGET_TS - NOW))
echo "Sleeping for ${WAIT} seconds until $TARGET..."
sleep $WAIT
./nightly_backup.sh
```

---

# 3. 精准时间管理 - at`、`crond` 与 `time`

## 3.1 `at`: 一次性计划任务

**`at`** 用于在**未来某个指定时刻**执行一次性任务。它通过 `atd` 守护进程提供服务。

```bash
# 确保 atd 服务运行
systemctl status atd
systemctl enable --now atd
```

### `at` 的时间表达式语法

`at` 支持极其灵活的自然语言时间表达: 

```bash
# 绝对时间
at 14:30               # 今天 14:30(若已过, 则明天)
at 14:30 tomorrow      # 明天 14:30
at 14:30 July 31       # 7月31日 14:30
at 14:30 2025-07-31    # YYYY-MM-DD 格式

# 相对时间
at now + 5 minutes     # 5分钟后
at now + 2 hours       # 2小时后
at now + 3 days        # 3天后
at now + 1 week        # 1周后

# 特殊关键字
at midnight            # 今晚午夜 00:00
at noon                # 今天中午 12:00
at teatime             # 今天下午 4:00(16:00)
at next monday         # 下周一此时
```

### 提交 `at` 任务的三种方式

**方式一: 交互式输入**

```bash
$ at now + 10 minutes
at> echo "10 minutes have passed" >> /tmp/at_test.log
at> mail -s "Task Done" admin@example.com < /tmp/at_test.log
at> <EOT>   # 按 Ctrl+D 结束输入
job 42 at 2025-07-10 15:30:00
```

**方式二: Here Document(推荐)**

```bash
at now + 1 hour << 'EOF'
#!/bin/bash
cd /var/www/html
tar czf /backup/web_$(date +%Y%m%d_%H%M%S).tar.gz .
echo "Backup completed at $(date)" | mail -s "Backup OK" admin@example.com
EOF
```

**方式三: 从脚本文件读取**

```bash
at midnight -f /opt/scripts/nightly_cleanup.sh
```

### 管理 `at` 任务

```bash
# 查看待执行的 at 任务队列
atq
# 输出示例: 
# 42   2025-07-10 15:30:00 a user
# 43   2025-07-11 00:00:00 a user

# 查看指定任务的内容
at -c 42

# 删除指定任务
atrm 42

# 等价命令
at -d 42
```

---

## 3.2 `crond` 与 `crontab`: 周期性计划任务

**`crond`(cron daemon)** 是 Linux 上执行周期性任务的核心守护进程, 在系统启动时自动运行, 每分钟检查一次任务配置。

### crontab 时间表达式详解

crontab 每行由**6个字段**组成: 

```
 ┌───────────── 分钟(0–59)
 │ ┌───────────── 小时(0–23)
 │ │ ┌───────────── 日期(1–31)
 │ │ │ ┌───────────── 月份(1–12 或 Jan–Dec)
 │ │ │ │ ┌───────────── 星期(0–7, 0和7均为周日)
 │ │ │ │ │ ┌───────────── 要执行的命令
 * * * * * /path/to/command
```

**特殊字符: **

| 字符 | 含义 | 示例 |
|------|------|------|
| `*` | 所有可能值 | `* * * * *`: 每分钟 |
| `,` | 列举多个值 | `0,30 * * * *`: 每小时的0分和30分 |
| `-` | 范围 | `0 9-17 * * 1-5`: 工作日9点到17点整点 |
| `/` | 步长 | `*/15 * * * *`: 每15分钟 |
| `@` | 特殊宏 | 见下表 |

**`@` 宏快捷方式: **

```bash
@reboot     # 系统启动时运行一次
@yearly     # 等价于 0 0 1 1 *
@monthly    # 等价于 0 0 1 * *
@weekly     # 等价于 0 0 * * 0
@daily      # 等价于 0 0 * * *
@hourly     # 等价于 0 * * * *
```

### 管理 crontab

```bash
# 编辑当前用户的 crontab(打开 $EDITOR)
crontab -e

# 查看当前用户的 crontab
crontab -l

# 删除当前用户的 crontab(⚠️ 谨慎操作)
crontab -r

# 以指定用户身份管理(需要 root)
crontab -u username -e
crontab -u username -l
```

### crontab 实战示例

```bash
# 编辑 crontab
$ crontab -e

# ─── crontab 内容 ───────────────────────────────────────────
# 环境变量设置(crond 不加载用户 .bashrc, 需手动指定)
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
MAILTO=admin@example.com   # 任务输出发送到此邮件(留空则不发送)

# 每天凌晨 2:30 执行数据库备份
30 2 * * * /opt/scripts/db_backup.sh >> /var/log/db_backup.log 2>&1

# 每15分钟检查一次服务状态
*/15 * * * * /opt/scripts/check_service.sh

# 每周一上午 9:00 发送周报
0 9 * * 1 /opt/scripts/weekly_report.sh

# 工作日每小时整点(9:00-18:00)运行同步任务
0 9-18 * * 1-5 /opt/scripts/sync_data.sh

# 每月1日和15日执行账单生成
0 1 1,15 * * /opt/scripts/generate_invoice.sh

# 系统重启后自动启动应用
@reboot /opt/myapp/start.sh >> /var/log/myapp_startup.log 2>&1
# ────────────────────────────────────────────────────────────
```

### crontab 的配置文件体系

```
/etc/crontab              ← 系统级 crontab(有额外的"用户"字段)
/etc/cron.d/              ← 软件包安装的 cron 任务片段
/etc/cron.hourly/         ← 每小时执行的脚本目录
/etc/cron.daily/          ← 每天执行的脚本目录
/etc/cron.weekly/         ← 每周执行的脚本目录
/etc/cron.monthly/        ← 每月执行的脚本目录
/var/spool/cron/          ← 用户 crontab 存储目录(root 可读)
/var/spool/cron/crontabs/ ← (Debian/Ubuntu) 用户 crontab 位置
```

**`/etc/crontab` 与用户 `crontab` 的格式区别: **

```bash
# /etc/crontab: 有第6个字段"用户名"
# 分 时 日 月 周  用户     命令
  30  2  *  *  *  root    /opt/scripts/db_backup.sh

# 用户 crontab: 无用户字段, 以 crontab -e 编辑的用户身份运行
  30  2  *  *  *  /opt/scripts/db_backup.sh
```

---

## 3.3 `at` vs `crond` 深度对比

| 维度 | `at` | `crond` |
|------|------|---------|
| **执行次数** | 一次性 | 周期性(无限循环) |
| **时间精度** | **分钟级**(atd 每分钟检查一次) | **分钟级**(crond 每分钟唤醒一次) |
| **配置方式** | 命令行实时提交 | 配置文件(crontab) |
| **任务可见性** | `atq` 查看队列 | `crontab -l` 查看 |
| **适用场景** | 维护窗口操作、一次性延迟任务、临时计划 | 日志轮转、备份、监控、定期报告 |
| **守护进程** | `atd` | `crond` / `anacron` |
| **错过时执行** | 若机器关机则任务丢失 | `anacron` 可补救错过的任务 |
| **任务持久化** | 存储于 `/var/spool/at/` | 存储于 `/var/spool/cron/` |
| **输出处理** | 默认邮件通知 | 默认邮件通知(`MAILTO` 变量) |

**选择建议: **
- **服务器维护窗口**(如"3小时后重启服务")→ 使用 `at`
- **每日数据库备份**、**每小时健康检查** → 使用 `crond`
- **系统关机后可能错过的周期任务** → 使用 `anacron`(`crond` 的补充)

---

## 3.4 `time`: 命令执行效率的精确测量

**`time`** 是性能分析的基础工具, 用于测量命令的执行时间, 输出三个关键指标。

```bash
# 基本用法
time command [args]

# 示例
$ time find /usr -name "*.conf" > /dev/null

real    0m0.342s   # ← Wall Clock Time(墙钟时间)
user    0m0.089s   # ← User CPU Time(用户态 CPU 时间)
sys     0m0.253s   # ← Kernel CPU Time(内核态 CPU 时间)
```

## 三个时间指标的深度解析

| 指标 | 定义 | 分析意义 |
|------|------|----------|
| **real** | 命令从开始到结束的**真实经过时间**(含 I/O 等待、调度延迟) | 用户感知的实际耗时 |
| **user** | 进程在**用户态**(应用程序代码)执行消耗的 CPU 时间 | CPU 密集型运算的开销 |
| **sys** | 进程触发**系统调用**(内核态)消耗的 CPU 时间 | I/O 操作、内存分配的开销 |

**经典分析模式: **

```bash
# 案例1: I/O 密集型任务
$ time tar czf archive.tar.gz /var/log/
real    0m8.432s
user    0m1.234s    # user + sys << real
sys     0m0.876s    # → 大量时间在等待磁盘 I/O

# 案例2: CPU 密集型任务
$ time openssl speed aes-256-cbc
real    0m5.021s
user    0m4.987s    # user ≈ real
sys     0m0.034s    # → CPU 始终满负荷, 几乎无 I/O 等待

# 案例3: 多线程并行加速
$ time make -j8
real    0m12.4s
user    0m78.3s     # user >> real(多核并行, CPU 时间累加)
sys     0m6.1s      # → 充分利用了多核

# 关键公式: 
# CPU 利用率 ≈ (user + sys) / real
# 若 user + sys << real → I/O 瓶颈或等待外部资源
# 若 user + sys > real  → 多线程并行
```

**`time` 的内置版 vs 外部版: **

```bash
# Shell 内置的 time(Bash built-in)
$ type time
time is a shell keyword

# /usr/bin/time: 提供更丰富的信息
$ /usr/bin/time -v ls /etc
    Command being timed: "ls /etc"
    Maximum resident set size (kbytes): 2048   # 峰值内存使用
    Major (requiring I/O) page faults: 0
    Minor (reclaiming a frame) page faults: 143
    Voluntary context switches: 1
    Involuntary context switches: 2
    ...

# 自定义输出格式(/usr/bin/time 专有)
$ /usr/bin/time -f "时间: %e秒 内存: %M KB" ls /etc
时间: 0.01秒 内存: 2048 KB
```

---

# 4. 环境与效率工具 - command` 与 `dirs`

## 4.1 `command`: 绕过别名与函数的安全调用

在 Bash 中, 命令的查找顺序(优先级从高到低)为: 

```
1. 别名(alias)
2. Shell 函数(function)
3. Shell 内置命令(builtin)
4. $PATH 中的外部可执行文件(external command)
```

当你在脚本中调用 `ls`, Shell 会先检查是否存在 `ls` 的别名(如 `alias ls='ls --color=auto'`)。在自动化脚本中, 这种行为可能导致**预期之外的参数传入**, 埋下隐患。

**`command` 内置命令**正是为此而生——它**跳过别名和函数**, 直接在 `$PATH` 中查找并执行二进制文件, 或执行 Shell 内置命令。

```bash
# 语法
command [-pVv] name [args]

# 选项说明: 
# -p  使用系统默认 PATH(/usr/bin:/bin 等), 忽略用户自定义 PATH
# -v  显示命令的解析结果(类似 which, 但更准确)
# -V  显示命令的详细类型信息
```

### 实战场景一: 脚本中安全调用被覆盖的命令

```bash
# ~/.bashrc 中定义了 ls 别名
alias ls='ls --color=auto -la'

# 普通调用(展开别名)
$ ls /tmp
# 相当于: ls --color=auto -la /tmp

# 使用 command 跳过别名
$ command ls /tmp
# 相当于: /usr/bin/ls /tmp(不带任何额外参数)
```

```bash
# 生产脚本中的安全实践
#!/bin/bash
# 使用 command 确保调用的是真实的 rm, 而非用户定义的安全版本
# alias rm='rm -i'  ← 交互确认, 会导致脚本挂起

command rm -rf /tmp/build_cache_*
```

### 实战场景二: 函数递归调用原始命令

```bash
# 封装 cd 函数, 但仍需调用真实的 cd
cd() {
    # 自定义逻辑: 记录目录跳转历史
    echo "$(date): cd from $PWD to $1" >> ~/.cd_history
    # 调用真实的内置 cd(若写 cd "$1" 会递归调用自身！)
    command cd "$1"
}
```

### 实战场景三: 验证命令是否存在(替代 which)

```bash
# command -v 是判断命令是否可用的最佳实践(POSIX 标准)
if ! command -v docker &> /dev/null; then
    echo "Error: docker is not installed"
    exit 1
fi

# 与 which 的对比: 
# which docker     → 只查 $PATH 中的外部文件, 不识别内置命令
# command -v cd    → 正确返回 "cd"(内置命令)
# which cd         → 通常返回空(找不到外部 cd 二进制)
```

### `command -v` vs `which` vs `type` 对比

```bash
$ alias mygrep='grep -n'
$ function myls() { ls -la; }

$ which mygrep      # 输出: 空(which 不识别别名)
$ command -v mygrep # 输出: alias mygrep='grep -n'
$ type mygrep       # 输出: mygrep is aliased to `grep -n'

$ which cd          # 输出: 空(cd 是内置命令)
$ command -v cd     # 输出: cd
$ type cd           # 输出: cd is a shell builtin
```

**结论**: 在脚本中检测命令是否可用, **`command -v`** 是最符合 POSIX 标准、最全面的方式。

---

## 4.2 `dirs`: 目录栈管理与高效导航

**目录栈(Directory Stack)** 是 Shell 提供的一个 LIFO(后进先出)数据结构, 用于存储访问过的路径。配合 `pushd` 和 `popd`, 可以实现比 `cd` 复杂得多的多目录导航场景。

### 核心命令

```bash
pushd [dir]    # 将 dir 压入栈顶, 并切换到该目录
popd           # 弹出栈顶目录, 并切换到新栈顶目录
dirs           # 显示目录栈内容
```

### `dirs` 命令详解

```bash
# 基本显示(从左到右: 栈顶→栈底)
$ dirs
~/projects/app /var/log /etc/nginx ~

# -v 选项: 带编号的垂直显示(更清晰)
$ dirs -v
 0  ~/projects/app    ← 当前目录(栈顶)
 1  /var/log
 2  /etc/nginx
 3  ~                 ← 最早压入的目录(栈底)

# -l 选项: 展开 ~ 为完整路径
$ dirs -l
/home/user/projects/app /var/log /etc/nginx /home/user

# -p 选项: 每行显示一个路径(方便脚本处理)
$ dirs -p
~/projects/app
/var/log
/etc/nginx
~

# -c 选项: 清空目录栈
$ dirs -c
```

### 使用栈编号直接跳转

```bash
# 通过 ~N 语法直接切换到栈中第 N 个目录
$ pushd ~2      # 切换到编号为 2 的目录, 并将其移到栈顶
$ cd ~1         # 注意: cd 也支持 ~N, 但不修改栈结构
```

### 综合演示: 多组件部署场景

```bash
#!/bin/bash
# 模拟一个需要在多个目录间来回操作的部署脚本

# 初始状态: 在家目录
echo "=== 部署开始, 当前目录: $PWD ==="

# 切换到前端目录并记录
pushd /opt/project/frontend > /dev/null
echo "构建前端..."
npm run build

# 切换到后端目录
pushd /opt/project/backend > /dev/null
echo "构建后端..."
./gradlew jar

# 切换到配置目录
pushd /etc/nginx/sites-available > /dev/null
echo "更新 Nginx 配置..."
cp /opt/project/nginx.conf ./myapp.conf
nginx -t && nginx -s reload

# 查看当前目录栈状态
echo "=== 当前目录栈 ==="
dirs -v
#  0  /etc/nginx/sites-available
#  1  /opt/project/backend
#  2  /opt/project/frontend
#  3  ~

# 返回上一个目录(后端目录)
popd > /dev/null
echo "回到后端目录: $PWD"
ls build/libs/

# 再返回(前端目录)
popd > /dev/null
echo "回到前端目录: $PWD"
ls dist/

# 返回初始目录(家目录)
popd > /dev/null
echo "=== 部署完成, 回到初始目录: $PWD ==="
```

### `pushd` 的"旋转"特性

`pushd` 在没有目录参数时, 会将栈顶两个目录互换——等价于在当前目录和上一个目录之间来回切换: 

```bash
$ dirs -v
 0  /var/log
 1  /opt/myapp

$ pushd   # 无参数: 交换前两个目录
/opt/myapp /var/log

$ pushd   # 再次交换
/var/log /opt/myapp
```

这比 `cd -`(只记录一个"上一个目录")更加灵活, 可在多个目录间轮转。

### `cd` vs `pushd`/`popd`/`dirs` 功能对比

| 功能 | `cd` | `pushd`/`popd`/`dirs` |
|------|------|----------------------|
| 切换目录 | ✅ | ✅ |
| 记录历史 | 仅记录上一个(`cd -`) | 记录完整栈 |
| 回溯多步 | ❌ | ✅ `popd` 逐步退回 |
| 直接跳转任意历史 | ❌ | ✅ `pushd ~N` |
| 查看所有历史路径 | ❌ | ✅ `dirs -v` |
| 脚本中的恢复点 | 需手动保存 `$SAVED_DIR` | 自动通过栈管理 |

---

# 5. 生产环境综合案例

## 案例: 自动化分布式日志收集与分析系统

以下案例模拟一个**生产级的日志处理脚本**, 将本文涉及的多个命令有机串联, 展示它们在真实运维场景中的协作方式。

**场景描述**: 
- 从多台服务器收集日志, 压缩归档
- 在后台运行, 即使 SSH 断开也不中断
- 使用 `at` 安排一次性的紧急分析任务
- 通过 `crontab` 设置定期执行
- 用 `time` 对性能瓶颈进行度量

## 主脚本: `log_collector.sh`

```bash
#!/bin/bash
# =============================================================
# log_collector.sh - 分布式日志收集与分析系统
# 综合使用: sleep, command, pushd/popd/dirs, time, disown
# =============================================================

set -euo pipefail

# ── 配置区 ────────────────────────────────────────────────────
LOG_BASE="/var/log/collection"
ARCHIVE_DIR="/data/log_archives"
SERVERS=("web01" "web02" "app01" "app02" "db01")
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
SCRIPT_LOG="${LOG_BASE}/collector_${TIMESTAMP}.log"
MAX_RETRIES=3
RETRY_INTERVAL=5

# ── 辅助函数 ──────────────────────────────────────────────────
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$SCRIPT_LOG"
}

# 使用 command -v 安全检查依赖工具(跳过别名, 符合 POSIX)
check_dependencies() {
    local deps=("ssh" "rsync" "tar" "gzip" "awk")
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &>/dev/null; then
            log "ERROR: Required command '$dep' not found"
            exit 1
        fi
    done
    log "All dependencies verified."
}

# ── 目录结构初始化(使用 pushd/dirs 管理路径)─────────────────
setup_directories() {
    log "Setting up directory structure..."

    # 使用 pushd 保存当前位置, 进入工作目录
    pushd / > /dev/null
    
    command mkdir -p "${LOG_BASE}" "${ARCHIVE_DIR}"
    
    # 为本次收集创建工作目录
    local work_dir="${LOG_BASE}/run_${TIMESTAMP}"
    command mkdir -p "${work_dir}"/{raw,processed,failed}
    
    pushd "${work_dir}" > /dev/null
    log "Working directory: $PWD"
    
    # 显示当前目录栈(用于 debug)
    log "Directory stack: $(dirs)"
    
    # 返回初始位置(弹出 pushd 压入的两个目录)
    # 注意: 不在这里 popd, 保持 work_dir 为工作目录
}

# ── 从单台服务器收集日志(带重试逻辑)────────────────────────
collect_from_server() {
    local server="$1"
    local dest_dir="$PWD/raw/${server}"
    command mkdir -p "$dest_dir"
    
    local attempt=0
    while [ $attempt -lt $MAX_RETRIES ]; do
        attempt=$((attempt + 1))
        log "Collecting from ${server} (attempt ${attempt}/${MAX_RETRIES})..."
        
        if rsync -az --timeout=30 \
            "${server}:/var/log/app/*.log" \
            "${dest_dir}/" 2>>"$SCRIPT_LOG"; then
            log "SUCCESS: Collected logs from ${server}"
            return 0
        else
            log "WARN: Failed to collect from ${server}, retrying in ${RETRY_INTERVAL}s..."
            sleep $RETRY_INTERVAL   # ← sleep 用于重试间隔控制
        fi
    done
    
    log "ERROR: All retries exhausted for ${server}"
    touch "$PWD/failed/${server}.failed"
    return 1
}

# ── 核心收集流程 ───────────────────────────────────────────────
main_collection() {
    log "=== Starting log collection for ${#SERVERS[@]} servers ==="
    
    local success_count=0
    local fail_count=0
    
    for server in "${SERVERS[@]}"; do
        if collect_from_server "$server"; then
            success_count=$((success_count + 1))
        else
            fail_count=$((fail_count + 1))
        fi
        
        # 每台服务器之间暂停 2 秒, 避免网络风暴(rate limiting)
        sleep 2
    done
    
    log "Collection complete: ${success_count} success, ${fail_count} failed"
    
    # 返回原始目录(弹出 setup_directories 中的 pushd)
    popd > /dev/null
    popd > /dev/null
    log "Returned to: $PWD"
}

# ── 归档压缩(使用 time 测量性能)────────────────────────────
archive_logs() {
    local work_dir="${LOG_BASE}/run_${TIMESTAMP}"
    local archive="${ARCHIVE_DIR}/logs_${TIMESTAMP}.tar.gz"
    
    log "Archiving logs to ${archive}..."
    
    # 使用 time 测量压缩性能, 输出到日志
    {
        /usr/bin/time -f "Compression time: %e seconds, Peak memory: %M KB" \
            tar czf "$archive" -C "${work_dir}/raw" . 2>&1
    } | tee -a "$SCRIPT_LOG"
    
    local archive_size
    archive_size=$(du -sh "$archive" | cut -f1)
    log "Archive created: ${archive} (${archive_size})"
}

# ── 主执行流程 ─────────────────────────────────────────────────
check_dependencies
setup_directories
main_collection
archive_logs

log "=== Log collection completed successfully ==="
```

## 启动脚本: `launch_collector.sh`

```bash
#!/bin/bash
# =============================================================
# launch_collector.sh
# 演示: 后台启动 + disown 保持任务存活
# =============================================================

SCRIPT="/opt/scripts/log_collector.sh"
LOG="/var/log/collection/launcher.log"

echo "[$(date)] Launching log collector..."

# 1. 在后台启动收集脚本, 将 stdout/stderr 重定向到日志
bash "$SCRIPT" >> "$LOG" 2>&1 &

# 2. 获取后台作业的 PID
COLLECTOR_PID=$!
echo "[$(date)] Collector started with PID: $COLLECTOR_PID"

# 3. 检查进程已成功启动(sleep 等待进程初始化)
sleep 2

if kill -0 $COLLECTOR_PID 2>/dev/null; then
    echo "[$(date)] Process is running."
    
    # 4. 使用 jobs 确认作业状态
    echo "Current jobs:"
    jobs -l
    
    # 5. 关键步骤: disown 解除 SIGHUP 绑定
    #    即使此 SSH 会话断开, 收集任务依然继续运行
    disown $COLLECTOR_PID
    
    echo "[$(date)] Process disowned. Safe to close this terminal."
    echo "Monitor progress with: tail -f $LOG"
    echo "Check process with:    ps -p $COLLECTOR_PID"
else
    echo "[$(date)] ERROR: Process failed to start. Check $LOG"
    exit 1
fi
```

## 配套 `crontab` 配置(定期执行)

```bash
# 查看并编辑 crontab
$ crontab -e

# ─── 生产 crontab 配置 ────────────────────────────────────────
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
MAILTO=ops-team@example.com

# 每天凌晨 01:00 执行常规日志收集
0 1 * * * /opt/scripts/launch_collector.sh >> /var/log/collection/cron.log 2>&1

# 每周日凌晨 03:00 执行全量收集(覆盖所有历史日志)
0 3 * * 0 FULL_COLLECTION=true /opt/scripts/launch_collector.sh >> /var/log/collection/cron_weekly.log 2>&1

# 每5分钟检查收集进程健康状态
*/5 * * * * /opt/scripts/health_check.sh
# ─────────────────────────────────────────────────────────────
```

## 紧急分析任务: 使用 `at` 安排一次性操作

```bash
# 场景: 生产告警, 需要在 30 分钟后(等待日志滚动完成)分析错误
$ at now + 30 minutes << 'EOF'
#!/bin/bash
LOG_DIR="/data/log_archives"
REPORT="/tmp/emergency_analysis_$(date +%Y%m%d_%H%M%S).txt"

echo "=== Emergency Log Analysis Report ===" > "$REPORT"
echo "Generated at: $(date)" >> "$REPORT"

# 分析最新归档中的 ERROR 日志
latest_archive=$(ls -t ${LOG_DIR}/*.tar.gz | head -1)
tar xzf "$latest_archive" -O 2>/dev/null | \
    grep "ERROR\|FATAL\|Exception" | \
    awk '{print $1, $2, $NF}' | \
    sort | uniq -c | sort -rn | head -20 >> "$REPORT"

# 将报告发送给运维团队
mail -s "[URGENT] Error Analysis Report" ops-team@example.com < "$REPORT"
echo "Emergency analysis completed: $REPORT"
EOF

job 17 at 2025-07-10 16:30:00

# 确认任务已加入队列
$ atq
17   2025-07-10 16:30:00 a ops_user
```

## 性能基准测试: 使用 `time` 对比压缩算法

```bash
#!/bin/bash
# 对比不同压缩算法的性能, 辅助选择生产方案

TEST_DIR="/var/log/collection/run_latest/raw"
OUTPUT_BASE="/tmp/benchmark"

echo "=== Compression Benchmark ==="
echo "Source: $(du -sh $TEST_DIR | cut -f1)"
echo ""

for algo in "gz" "bz2" "xz"; do
    echo -n "Testing ${algo}... "
    result=$( { /usr/bin/time -f "%e" tar c${algo:0:1}f "${OUTPUT_BASE}.${algo}" \
        -C "$TEST_DIR" . ; } 2>&1 )
    size=$(du -sh "${OUTPUT_BASE}.${algo}" | cut -f1)
    echo "Time: ${result}s  Size: ${size}"
done

# 典型输出: 
# Testing gz...  Time: 4.2s   Size: 45M
# Testing bz2... Time: 18.7s  Size: 38M
# Testing xz...  Time: 62.3s  Size: 31M
# 结论: gz 速度最快, xz 压缩率最高, 根据场景权衡
```

---

# 总结

本文系统梳理了 Linux 任务管理体系的四个维度: 

| 维度 | 核心命令 | 底层机制 |
|------|----------|----------|
| **作业状态控制** | `jobs`, `fg`, `bg`, `Ctrl+Z` | `SIGTSTP`, `SIGCONT`, 进程组 |
| **任务存续保障** | `disown`, `sleep` | `SIGHUP` 传播链, 孤儿进程收养 |
| **时间精度管理** | `at`, `crontab`, `time` | `atd`/`crond` 守护进程, `nanosleep` |
| **环境安全保障** | `command`, `dirs`/`pushd`/`popd` | 命令查找顺序, 目录栈 LIFO 结构 |

掌握这些命令背后的**信号传递机制**和**进程生命周期管理**逻辑, 是从"会用命令"升级为"理解系统"的关键跨越。在生产环境中, 合理组合这些工具, 可以构建出健壮、可追踪、不受会话生命周期约束的自动化运维体系。
