# 1. 概念大白话

## 1.1 日志双轨制: 为什么有两套系统？

想象你是一家大公司的 IT 主管, 公司有两套记录系统: 

## 1.2 第一套: 纸质档案室(rsyslog → `/var/log`)

> **类比**: 就像传统政府机关的纸质档案室。每天发生的事情, 都被工作人员手动记录在一本本卷宗里, 按类别分类放好, 时间久了就归档封存。

- **特点**: 
  - 日志是**普通文本文件**, 用 `cat`、`grep`、`less` 直接打开就能看
  - 按**功能分类**, 存在不同文件里(安全日志、系统日志、内核日志各一本册子)
  - 历史悠久, 几乎所有 Linux 版本都支持
  - 重启后日志**依然保留**(存在磁盘上)

```
/var/log/
├── syslog        # 综合系统日志(Ubuntu/Debian)
├── messages      # 综合系统日志(CentOS/RHEL)
├── auth.log      # 登录与认证日志(Ubuntu/Debian)
├── secure        # 登录与认证日志(CentOS/RHEL)
├── kern.log      # 内核专属日志
├── dmesg         # 开机时的内核硬件检测日志
├── nginx/        # Nginx 独立目录
│   ├── access.log
│   └── error.log
└── ...
```



## 1.3 第二套: 数字监控录像系统(systemd-journald → `journalctl`)

> **类比**: 就像现代商场的数字监控摄像系统。所有摄像头的画面统一录进一套系统, 你可以按时间、按区域(服务)、按事件类型随意筛选回放, 功能强大得多。

- **特点**: 
  - 日志存储为**二进制格式**(不能直接 `cat`, 必须用 `journalctl` 命令查看)
  - **统一收口**: 所有服务的日志全部汇总到一起, 但可以精准过滤
  - 默认情况下重启后**可能会清空**(取决于配置)
  - 支持丰富的过滤和搜索功能



## 1.4 为什么会有两套？历史原因

```
时间线: 

1980s-2000s: 只有 rsyslog(传统方案)
                ↓
2010s: systemd 兴起, 带来了 journald
                ↓
现在: 两套系统并存
      journald 收集所有日志 → 同时转发给 rsyslog → 写成文件存到 /var/log
```

> **一句话记住**: `journalctl` 功能更强、查询更方便；`/var/log` 下的文件更传统、更通用。**新手先学 journalctl, 再学 /var/log, 两个都会才是满分。**



## 1.5 日志等级制度: 交通信号灯系统

Linux 日志有 **8 个等级**, 从最严重到最轻微, 就像道路上的信号灯和路况提示: 

```
等级编号    名称            交通类比                    含义
─────────────────────────────────────────────────────────────────────
  0        Emergency       🔴 道路完全封闭(事故现场)   系统崩溃, 完全不可用
  1        Alert           🔴 重大事故, 需立即清场       必须立即人工干预
  2        Critical        🔴 严重车祸, 主干道堵死       严重故障, 核心功能失效
  3        Error           🟠 红灯, 禁止通行             出错了, 但系统还能跑
  4        Warning         🟡 黄灯, 注意危险             警告, 需要关注但不紧急
  5        Notice          🟢 绿灯, 但有施工提示         正常但值得注意的事件
  6        Info            🟢 正常绿灯                   普通信息, 一切正常
  7        Debug           ⚪ 道路详细测绘数据           开发者用的超详细调试信息
```



## 1.6 新手重点关注这两个等级: 

**`Error (3)` — 出错了！**
```
含义: 某个功能出问题了, 但系统整体还在运行
例子: Nginx 无法绑定 80 端口(可能被占用了)
行动: 必须处理, 找到原因修复
```

**`Info (6)` — 正常运行日志**
```
含义: 系统在汇报自己的正常动作
例子: 用户 alice 在 14:32 登录成功
行动: 平时不用管, 排查时用来还原"案发经过"
```

> **新手误区**: 很多人看到 `Warning` 就慌了——其实 Warning 只是提醒, 不代表坏掉了。真正需要立刻处理的是 `Error` 及以上级别。

---



# 2. 实战一: 传统的"档案室"

## 2.1 核心日志文件拆解

| 文件名 | 系统 | 记录内容 | 类比 |
|--------|------|----------|------|
| `/var/log/syslog` | Ubuntu/Debian | 大部分系统事件 | 公司综合日报 |
| `/var/log/messages` | CentOS/RHEL | 大部分系统事件 | 公司综合日报 |
| `/var/log/auth.log` | Ubuntu/Debian | 登录、sudo、SSH | 门禁刷卡记录 |
| `/var/log/secure` | CentOS/RHEL | 登录、sudo、SSH | 门禁刷卡记录 |
| `/var/log/kern.log` | 通用 | 内核消息 | 工厂机器运行日志 |
| `/var/log/dmesg` | 通用 | 开机硬件检测 | 开机体检报告 |



## 2.2 查看三剑客: tail + grep + less

### 2.2.1 第一剑: `tail -f`(实时跟踪, 最常用！)

> **类比**: 就像守在监控屏幕前, 日志每出现一行新内容, 屏幕就刷新一行。

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 命令格式: tail [参数] [文件路径]
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 【最常用】实时追踪系统日志(Ubuntu)
tail -f /var/log/syslog
#     ↑
#     -f 是 --follow 的缩写, 意思是"持续跟踪文件末尾"
#     效果: 文件有新内容就立刻显示, 按 Ctrl+C 退出

# 查看最后 50 行(不实时, 只看历史)
tail -n 50 /var/log/syslog
#     ↑
#     -n 是 --lines 的缩写, 后面跟行数

# 【进阶】同时跟踪多个文件(超好用！)
tail -f /var/log/syslog /var/log/auth.log
# 效果: 两个文件的新日志都会实时显示, 并标注来自哪个文件
```



### 2.2.2 第二剑: `grep`(关键词精准搜索)

> **类比**: 在一本 10000 页的档案里, `grep` 是你的搜索引擎, 秒找你要的关键词。

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 命令格式: grep [参数] "关键词" [文件路径]
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 在系统日志里搜索所有包含 "error" 的行
grep "error" /var/log/syslog
#    ↑
#    注意: grep 默认区分大小写, "error" 不等于 "Error"

# 【推荐】忽略大小写搜索(-i 是 --ignore-case 的缩写)
grep -i "error" /var/log/syslog
#     ↑
#     这样 error、Error、ERROR 都能搜到

# 显示匹配行的行号(-n 是 --line-number 的缩写)
grep -n "Failed" /var/log/auth.log
#     ↑
#     输出格式: 行号:内容, 方便定位

# 【重要】显示匹配行及其前后各 3 行(上下文！)
grep -A 3 -B 3 "error" /var/log/syslog
#     ↑   ↑
#     -A 3: After, 匹配行之后 3 行(After 的首字母)
#     -B 3: Before, 匹配行之前 3 行(Before 的首字母)
# 为什么需要？因为出错原因往往在错误行的前后几行！

# 反向搜索: 显示不包含某关键词的行(-v 是 --invert-match 的缩写)
grep -v "INFO" /var/log/syslog
#     ↑
#     过滤掉所有 INFO 级别日志, 只留下更重要的内容
```



### 2.2.3 第三剑: `less`(翻页阅读大文件)

> **类比**: `cat` 是把整本书内容一口气倒给你(屏幕刷太快根本看不了)；`less` 是给你一页一页地翻。

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 命令格式: less [文件路径]
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

less /var/log/syslog

# 进入 less 后的操作快捷键: 
# ─────────────────────────────────────────
#  空格键 / Page Down  → 向下翻一页
#  b / Page Up         → 向上翻一页
#  G(大写)           → 跳到文件末尾(最新日志)
#  g(小写)           → 跳到文件开头
#  /关键词 + 回车       → 向下搜索关键词(按 n 跳下一个)
#  ?关键词 + 回车       → 向上搜索关键词
#  q                   → 退出 less
# ─────────────────────────────────────────
```



### 2.2.4 三剑合璧: 组合使用(威力翻倍)

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 管道符 | 的作用: 把左边命令的输出, 作为右边命令的输入
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 【黄金组合1】搜索关键词, 结果用 less 翻页查看
grep -i "error" /var/log/syslog | less
#                               ↑
#                               管道: 把 grep 的结果交给 less 显示

# 【黄金组合2】实时跟踪, 同时过滤只看 error
tail -f /var/log/syslog | grep -i "error"
# 效果: 屏幕只显示实时出现的 error 行, Info 等噪音全部过滤

# 【黄金组合3】统计某个关键词出现了多少次
grep -i "Failed password" /var/log/auth.log | wc -l
#                                            ↑   ↑
#                                            wc 是 word count(字数统计)
#                                            -l 是 --lines(只统计行数)
```



## 2.3 练习场景: 发现 SSH 暴力破解攻击

> **场景**: 你的服务器突然变慢, 你怀疑有人在尝试暴力破解你的 SSH 密码。

**第一步: 检查登录失败记录**

```bash
# 搜索 auth.log 中所有"密码验证失败"的记录
grep "Failed password" /var/log/auth.log

# 典型输出(每一行代表一次失败尝试): 
# Mar 15 03:21:45 myserver sshd[12453]: Failed password for root from 192.168.1.100 port 54321 ssh2
# Mar 15 03:21:46 myserver sshd[12454]: Failed password for root from 192.168.1.100 port 54322 ssh2
# Mar 15 03:21:47 myserver sshd[12455]: Failed password for root from 192.168.1.100 port 54323 ssh2
# ↑ 注意: 同一个 IP, 每秒都在尝试！这就是暴力破解！
```

**字段解析: **
```
Mar 15 03:21:45  myserver  sshd[12453]  Failed password  for root  from 192.168.1.100  port 54321  ssh2
    ↑               ↑          ↑              ↑             ↑               ↑               ↑          ↑
  时间戳          主机名    服务名[PID]    事件描述      目标用户名      攻击者IP         端口       协议
```

**第二步: 统计这个 IP 攻击了多少次**

```bash
# 统计来自某个 IP 的失败次数
grep "Failed password" /var/log/auth.log | grep "192.168.1.100" | wc -l

# 输出示例: 
# 3847
# 含义: 这个 IP 已经尝试了 3847 次！妥妥的暴力破解
```

**第三步: 查看攻击者都尝试过哪些用户名**

```bash
# 提取攻击者尝试的所有用户名, 并排序统计
grep "Failed password" /var/log/auth.log | \
    awk '{print $9}' | \
    sort | \
    uniq -c | \
    sort -rn | \
    head -10

# 输出示例: 
# 2341 root        ← 最多尝试 root
#  503 admin
#  201 ubuntu
#   98 test
# 说明: 攻击者在用常见用户名字典轮流尝试
```

**第四步: 封禁攻击 IP(防御操作)**

```bash
# 使用防火墙封禁攻击者 IP(需要 root 权限)
sudo iptables -A INPUT -s 192.168.1.100 -j DROP
#              ↑           ↑                ↑
#              -A: Append, 追加一条规则
#              -s: source, 来源 IP
#              -j DROP: 丢弃(拒绝)该 IP 的所有连接
```

> **实战建议**: 生产环境推荐安装 `fail2ban`, 它能自动监控 `auth.log`, 发现暴力破解后自动封 IP, 无需手动操作。

---



# 3. 实战二: 现代的"监控器"

## 3.1 基础查询入门

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# journalctl: systemd 的日志查看工具
# 不加任何参数 = 查看所有日志(从最早到现在)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 查看所有日志(会进入 less 翻页模式)
journalctl

# 查看最新的 50 条日志
journalctl -n 50
#            ↑
#            -n: --lines 的缩写, 后面跟行数

# 实时跟踪最新日志(类似 tail -f)
journalctl -f
#            ↑
#            -f: --follow 的缩写, 持续追踪新日志

# 查看本次开机以来的所有日志
journalctl -b
#            ↑
#            -b: --boot 的缩写(boot = 开机启动)
#            -b 0 = 本次开机；-b -1 = 上次开机；-b -2 = 上上次开机

# 查看上次开机的日志(排查上次宕机原因时超有用！)
journalctl -b -1
```



## 3.2 精准过滤: 三大过滤维度详解

### 3.2.1 按时间段过滤

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# --since 和 --until 支持多种时间格式
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 查看某一天的日志
journalctl --since "2024-03-15"
#           ↑
#           --since: 从这个时间点开始(since = 自从)

# 查看某个时间范围的日志(最实用！)
journalctl --since "2024-03-15 09:00:00" --until "2024-03-15 10:00:00"
#           ↑                              ↑
#           开始时间                       结束时间(until = 直到)

# 使用相对时间(超方便！)
journalctl --since "1 hour ago"     # 过去 1 小时
journalctl --since "2 days ago"     # 过去 2 天
journalctl --since "yesterday"      # 从昨天开始
journalctl --since "today"          # 今天的日志

# 配合服务过滤(组合使用)
journalctl -u nginx --since "1 hour ago"
# 含义: 查看过去 1 小时内, nginx 服务的所有日志
```



### 3.2.2 按特定服务过滤(最常用！)

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 核心参数: -u(--unit 的缩写, unit = 服务单元)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 【命令拆解】journalctl -u nginx
#
#  journalctl   →  日志查看命令
#      -u       →  --unit 的缩写, 指定服务(unit 是 systemd 对服务的称呼)
#    nginx       →  服务名称(对应 /etc/systemd/system/nginx.service 文件)
#
# 等价的完整写法: 
journalctl --unit=nginx

# 常用服务查询示例: 
journalctl -u nginx          # 查看 Nginx(网站服务器)的日志
journalctl -u sshd           # 查看 SSH 服务的日志
journalctl -u mysql          # 查看 MySQL 数据库的日志
journalctl -u docker         # 查看 Docker 服务的日志
journalctl -u cron           # 查看定时任务服务的日志

# 实时追踪某个服务的日志(排障时最常用！)
journalctl -u nginx -f
#           ↑       ↑
#           看 nginx  实时追踪

# 查看某服务最后 100 行日志
journalctl -u nginx -n 100

# 如何知道服务叫什么名字？
systemctl list-units --type=service
# 这个命令列出所有正在运行的服务, 找到你想查的服务名
```



### 3.2.3 按日志等级过滤

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 参数: -p(--priority 的缩写, priority = 优先级/等级)
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

# 只看 Error 及以上级别的日志(最常用！)
journalctl -p err
#            ↑
#            -p: priority(优先级)的缩写
#            err: 等级名称, 也可以用数字 3

# 等价写法: 
journalctl -p 3             # 用数字指定等级
journalctl -p error         # 全名也可以

# 只看 Warning 及以上(包括 warning、error、critical、alert、emergency)
journalctl -p warning

# 【重要理解】
# -p err 的含义: 显示 err(3) 及更严重的日志
# 也就是: Emergency(0) + Alert(1) + Critical(2) + Error(3)
# 这四个级别都会显示, 不是只显示 Error！

# 组合示例: 查看 nginx 服务的所有错误日志
journalctl -u nginx -p err
```



## 3.3 输出格式与实用技巧

```bash
# 输出为纯文本(不进入翻页模式, 方便管道处理)
journalctl -u nginx --no-pager
#                    ↑
#                    --no-pager: 不启用翻页(pager = 翻页器), 
#                    直接把内容输出到终端, 方便用 grep 过滤

# 输出为 JSON 格式(适合编程处理)
journalctl -u nginx -o json-pretty
#                    ↑
#                    -o: --output 的缩写
#                    json-pretty: 格式化的 JSON 输出

# 查看日志占用的磁盘空间
journalctl --disk-usage
# 输出示例: Archived and active journals take up 2.3G on disk.
# 含义: 你的日志目前占用了 2.3GB 磁盘空间
```

---



# 4. 进阶: 日志轮换与空间管理

## 4.1 为什么需要日志轮换？

> **场景模拟**: 假设你的服务器每天产生 50MB 日志……

```
第 1 天: /var/log/syslog = 50MB    ✅ 没问题
第 30 天: 累计 1.5GB               ⚠️ 需要注意了
第 365 天: 累计 18GB               🔴 磁盘快满了
第 2 年: 累计 36GB                 💥 磁盘爆了！所有服务崩溃！
```

**磁盘满了会发生什么？**

```
磁盘爆满
    ↓
日志文件无法继续写入
    ↓
数据库无法写入事务日志
    ↓
Web 服务无法记录访问日志
    ↓
严重时导致所有服务崩溃, 无法正常启动
```

**日志轮换(Logrotate)的解决方案**: 定期把旧日志"归档压缩", 只保留最近 N 份, 自动删除更老的。



## 4.2 Logrotate 配置详解

**配置文件位置: **
```
/etc/logrotate.conf          ← 全局默认配置
/etc/logrotate.d/            ← 各服务的独立配置目录(推荐在这里改)
    ├── nginx
    ├── mysql
    ├── syslog
    └── ...
```

**典型配置文件示例(逐行注释): **

```bash
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# 文件: /etc/logrotate.d/nginx
# 作用: 管理 Nginx 的日志轮换策略
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

/var/log/nginx/*.log {
# ↑ 匹配 nginx 目录下所有 .log 文件(* 是通配符, 代表任意文件名)

    daily
    # ↑ 轮换频率: 每天执行一次
    #   其他选项: weekly(每周)、monthly(每月)、yearly(每年)

    missingok
    # ↑ 如果日志文件不存在, 不报错, 直接跳过
    #   missing = 丢失；ok = 没关系

    rotate 14
    # ↑ 保留最近 14 份历史日志
    #   超过 14 份的旧日志会被自动删除
    #   例如: 今天轮换后, 会有 nginx.log.1 到 nginx.log.14, 第 15 份起自动删

    compress
    # ↑ 压缩归档的日志文件(使用 gzip 压缩)
    #   压缩后文件名变为 nginx.log.1.gz, 体积缩小 70-90%

    delaycompress
    # ↑ 延迟压缩: 最近一份归档(.log.1)先不压缩, 从 .log.2 开始压缩
    #   原因: 某些程序还可能在写 .log.1, 先不压缩避免冲突

    notifempty
    # ↑ 如果日志文件为空(没有内容), 就不轮换
    #   not if empty = 不为空才执行

    create 0640 www-data adm
    # ↑ 轮换后创建新的空日志文件, 并设置: 
    #   0640 = 文件权限(所有者可读写, 同组可读, 其他人无权限)
    #   www-data = 新文件的所有者(Nginx 运行的用户)
    #   adm = 新文件的所属组

    sharedscripts
    # ↑ 即使匹配到多个日志文件, postrotate 脚本只执行一次
    #   而不是每个文件都执行一次(节省资源)

    postrotate
    # ↑ 轮换完成后执行的脚本(post = 之后)
        /bin/kill -USR1 `cat /run/nginx.pid 2>/dev/null` 2>/dev/null || true
        # ↑ 给 Nginx 进程发送 USR1 信号, 让它重新打开日志文件
        #   为什么要这步？因为 Nginx 还在向旧文件名写日志, 
        #   必须通知它"切换到新文件"
    endscript
}
```

**轮换后的文件命名规则: **
```
轮换前: 
nginx.log(当前正在写入的日志)

轮换1次后: 
nginx.log     ← 新的空文件, 继续写入
nginx.log.1   ← 昨天的日志

轮换2次后: 
nginx.log     ← 今天
nginx.log.1   ← 昨天
nginx.log.2.gz ← 前天(已压缩)

轮换14次后(达到上限): 
nginx.log
nginx.log.1
nginx.log.2.gz
...
nginx.log.14.gz  ← 14天前
(下次轮换时, nginx.log.14.gz 会被删除)
```



## 4.3 Journal 日志空间清理

> **安全警告**: 清理日志会**永久删除历史记录**, 如果服务器最近有过故障, 请先把日志备份后再清理！删除后**无法恢复**！

```bash
# 第一步: 先查看当前日志占用空间
journalctl --disk-usage
# 输出示例: Archived and active journals take up 3.8G on disk.

# ─────────────────────────────────────────
# 方法一: 按时间清理(保留最近 N 天)
# ─────────────────────────────────────────
sudo journalctl --vacuum-time=7d
#                ↑
#                --vacuum-time: 按时间清理(vacuum = 吸尘, 清理的意思)
#                7d = 保留最近 7 天；2weeks = 最近 2 周；1month = 最近 1 个月

# ─────────────────────────────────────────
# 方法二: 按空间大小清理(保留不超过 N 大小)
# ─────────────────────────────────────────
sudo journalctl --vacuum-size=500M
#                ↑
#                --vacuum-size: 按大小清理
#                500M = 保留最近的日志直到总大小不超过 500MB

# ─────────────────────────────────────────
# 方法三: 配置永久限制(防止以后再爆)
# ─────────────────────────────────────────
# 编辑 journald 配置文件
sudo vim /etc/systemd/journald.conf

# 在文件中找到或添加以下配置: 
[Journal]
SystemMaxUse=1G          # 日志最多占用 1GB 磁盘
SystemKeepFree=500M      # 磁盘保持至少 500MB 空闲
MaxRetentionSec=2week    # 日志最多保留 2 周
MaxFileSec=1day          # 每天生成一个新的日志文件

# 保存后, 重启 journald 服务让配置生效
sudo systemctl restart systemd-journald
```

---



# 5. 故障排查"特种作战"流程

## 5.1 排查公式: "由表及里, 层层深入"

```
┌─────────────────────────────────────────────────────────────────┐
│                    故障排查标准流程                               │
│                                                                 │
│  👁️ 发现异常                                                     │
│      │  (服务访问不了 / 告警通知 / 用户反馈)                      │
│      ↓                                                          │
│  📋 第一步: systemctl status <服务名>                             │
│      │  (快速看服务状态 + 最后几行日志, 判断是不是挂了)             │
│      ↓                                                          │
│  🔍 第二步: journalctl -u <服务名> -n 100                        │
│      │  (看详细日志轨迹, 找到错误根因)                            │
│      ↓                                                          │
│  🔧 第三步: 根据日志修复问题                                       │
│      │  (修改配置 / 重启服务 / 补充资源)                          │
│      ↓                                                          │
│  👀 第四步: journalctl -u <服务名> -f                             │
│             (实时观察, 验证修复是否成功)                          │
└─────────────────────────────────────────────────────────────────┘
```



## 5.2 实战演练: Nginx 服务无法启动

> **场景**: 用户反馈网站打不开, 你 SSH 登录服务器开始排查。

**第一步: 用 `systemctl status` 看简报**

```bash
systemctl status nginx

# 典型输出: 
# ● nginx.service - A high performance web server and a reverse proxy server
#      Loaded: loaded (/lib/systemd/system/nginx.service; enabled)
#      Active: failed (Result: exit-code) since Tue 2024-03-15 14:23:01 CST
#     Process: 23456 ExecStartPre=/usr/sbin/nginx -t (code=exited, status=1/FAILURE)
# ─────────────────────────────────────────────────────
# 字段解析: 
#   Active: failed       → 服务当前状态: 失败(不是 running)
#   Result: exit-code    → 失败原因: 程序退出时返回了错误码
#   ExecStartPre: ...nginx -t  → 启动前的配置检查失败了
# ─────────────────────────────────────────────────────
# 判断: Nginx 配置文件有语法错误, 导致启动检查失败
```

**第二步: 用 `journalctl -u` 看详细日志**

```bash
journalctl -u nginx -n 50 --no-pager

# 典型输出: 
# Mar 15 14:23:01 myserver nginx[23456]: nginx: [emerg] invalid parameter "worker_processe" in /etc/nginx/nginx.conf:3
# Mar 15 14:23:01 myserver nginx[23456]: nginx: configuration file /etc/nginx/nginx.conf test failed
# ─────────────────────────────────────────────────────
# 发现问题！nginx.conf 第 3 行有个参数拼写错误: 
# "worker_processe" 应该是 "worker_processes"(少了个 s)
```

**第三步: 修复问题**

```bash
# 编辑配置文件, 修正拼写错误
sudo vim /etc/nginx/nginx.conf

# 修复后, 先验证配置语法是否正确
sudo nginx -t
# 输出: nginx: configuration file /etc/nginx/nginx.conf test is successful
# ✅ 语法正确, 可以重启了

# 重启 Nginx
sudo systemctl restart nginx
```

**第四步: 实时观察, 验证是否成功**

```bash
journalctl -u nginx -f

# 正常启动的日志应该显示: 
# Mar 15 14:35:22 myserver systemd[1]: Starting A high performance web server...
# Mar 15 14:35:22 myserver nginx[23789]: nginx: configuration file test is successful
# Mar 15 14:35:22 myserver systemd[1]: Started A high performance web server.
# ✅ 出现 "Started" 说明启动成功！
```



## 5.3 排查场景速查表

| 场景 | 第一个命令 | 深挖命令 |
|------|-----------|---------|
| 服务启动失败 | `systemctl status 服务名` | `journalctl -u 服务名 -n 100` |
| 有人在暴力破解SSH | `grep "Failed password" /var/log/auth.log \| wc -l` | `grep "Failed password" /var/log/auth.log \| awk '{print $11}' \| sort \| uniq -c \| sort -rn` |
| 系统突然变慢 | `journalctl -p err --since "1 hour ago"` | `dmesg \| tail -50` |
| 服务一直崩溃重启 | `systemctl status 服务名` | `journalctl -u 服务名 -b -1`(看上次开机的日志)|
| 磁盘突然满了 | `df -h`(查各分区使用率) | `du -sh /var/log/*`(找最大的日志文件)|

> **命令解析补充: **
> - `df -h`: df = disk free(磁盘空闲), -h = human-readable(显示为人类易读的 GB/MB 单位)
> - `du -sh`: du = disk usage(磁盘使用), -s = summary(只显示总计), -h = 易读单位

---



# 6. 新手三大避坑指南

## 6.1 避坑一: 直接用 `rm` 删除正在使用的日志文件

**错误操作: **
```bash
# 千万不要这样做！
sudo rm /var/log/nginx/access.log
```

**为什么危险？**
```
Linux 文件系统的工作原理: 
程序打开文件时, 拿到的是"文件句柄"(内部指针), 而不是文件名。

rm 删除文件名后: 
  - 文件名消失了, 你用 ls 看不到了
  - 但 Nginx 还拿着旧的"文件句柄", 继续往消失的文件里写日志
  - 新日志进入了"黑洞"——文件名没了, 内容也写不进去
  - 磁盘空间并没有释放！(因为 Nginx 还持有句柄, 系统不会回收)
  - 结果: 空间没省下来, 日志也丢了
```

**正确操作: **

```bash
# 正确方法一: 用 logrotate 管理(推荐！)
sudo logrotate -f /etc/logrotate.d/nginx

# 正确方法二: 清空文件内容, 但保留文件(> 符号清空内容)
sudo truncate -s 0 /var/log/nginx/access.log
#              ↑
#              -s 0: 设置文件大小为 0(清空内容, 但文件还在)

# 正确方法三: 清空后通知 Nginx 重新打开文件
echo "" > /var/log/nginx/access.log
sudo kill -USR1 $(cat /run/nginx.pid)
# USR1 信号告诉 Nginx: 重新打开日志文件
```



## 6.2 避坑二: 排障时只看最后几行, 忽略上下文

**错误行为: **
```bash
# 🚫 只看 error, 忽略了前后的 warning 信息
journalctl -u mysql -p err -n 5
```

**为什么危险？** 很多错误的根本原因在它**前面的几行 Warning** 里, 如果只看 Error, 就像只看犯罪结果不看作案过程, 永远找不到根因。

**正确操作: **
```bash
# ✅ 先看大范围, 再缩小
journalctl -u mysql -n 200 --no-pager | grep -A 5 -B 5 "error"
#                                                ↑     ↑
#                                            出错行后5行 出错行前5行
# 这样能看到错误发生的完整上下文
```



## 6.3 避坑三: 生产环境排障时忘记备份日志就清理

**危险场景: **

```bash
# 磁盘快满了, 慌了, 直接清理
sudo journalctl --vacuum-time=1d
# 结果: 你刚刚删掉了可能正在查的故障证据！
```

**正确操作: **
```bash
# 第一步: 先备份重要日志
sudo cp /var/log/auth.log /tmp/auth.log.backup.$(date +%Y%m%d)
sudo journalctl -u nginx --since "7 days ago" > /tmp/nginx_log_backup.txt

# 第二步: 确认备份成功
ls -lh /tmp/*.backup.*

# 第三步: 再安全清理
sudo journalctl --vacuum-time=7d

# 记住这个原则: 
# "在线保留 7 天, 离线备份 30 天"
# 最近 7 天的日志放服务器上, 30 天内的备份到对象存储或其他服务器
```

---



# 7. Linux 日志常用命令手册

```
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
/var/log 相关命令
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

tail -f /var/log/syslog
→ 实时追踪系统综合日志

tail -f /var/log/syslog | grep -i "error"
→ 实时追踪, 只显示错误

grep "Failed password" /var/log/auth.log | wc -l
→ 统计 SSH 暴力破解失败次数

grep "Failed password" /var/log/auth.log | awk '{print $11}' | sort | uniq -c | sort -rn | head
→ 找出暴力破解来源 IP 排行榜

grep -A 3 -B 3 "error" /var/log/syslog | less
→ 搜索错误并显示前后 3 行上下文

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
journalctl 相关命令
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

journalctl -f
→ 实时查看所有服务的最新日志

journalctl -u nginx -f
→ 实时追踪 nginx 服务日志

journalctl -u nginx -n 100
→ 查看 nginx 最近 100 行日志

journalctl -u nginx -p err
→ 只看 nginx 的 Error 级别及以上日志

journalctl -u nginx --since "1 hour ago"
→ 查看 nginx 过去 1 小时的日志

journalctl -u nginx --since "2024-03-15 09:00" --until "2024-03-15 10:00"
→ 查看 nginx 指定时间段的日志

journalctl -b
→ 查看本次开机以来所有日志

journalctl -b -1
→ 查看上次开机的日志(排查宕机原因)

journalctl --disk-usage
→ 查看日志占用磁盘空间大小

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
日志清理命令
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

sudo journalctl --vacuum-time=7d
→ 删除 7 天前的 journal 日志

sudo journalctl --vacuum-size=500M
→ 保留最近 500MB 以内的 journal 日志

sudo truncate -s 0 /var/log/nginx/access.log
→ 安全清空 nginx 访问日志(保留文件)

sudo logrotate -f /etc/logrotate.d/nginx
→ 手动立即触发 nginx 日志轮换

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
故障排查"四步走"
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1️⃣  systemctl status nginx        → 看服务是否在跑, 状态是什么
2️⃣  journalctl -u nginx -n 100    → 看详细日志轨迹, 找错误根因
3️⃣  (根据日志提示修复问题)
4️⃣  journalctl -u nginx -f        → 实时观察, 确认修复成功
```

