# 1. 服务

在 Linux 系统中, **服务(Service)** 是指长期运行在后台的进程, 通常随系统启动而自动运行, 并提供特定功能(如 Web 服务器、数据库、网络服务等)。服务管理涉及启动、停止、重启、查看状态以及设置开机自启等操作。随着 Linux 的发展, 服务管理工具经历了从传统的 **SysV init** 到现代 **systemd** 的演变。本文将详细介绍这两套体系下的核心命令, 帮助你全面掌握 Linux 服务管理



## 1.1 `systemctl` - systemd 的主控命令

- `systemd` - 现代 Linux 的服务管理器
- 目前大多数主流 Linux 发行版(如 RHEL/CentOS 7+、Fedora、Ubuntu 15.04+、Debian 8+)都采用 **systemd** 作为初始化系统和服务管理器。systemd 不仅管理服务, 还管理挂载点、套接字、定时器等, 统一称为 **单元(unit)**

```bash
systemctl [选项] 命令 [单元名称...]

# 常用选项
-H 或 --host=					# 在远程主机上操作(需 ssh 访问), 格式为 [用户@]主机名
-M 或 --machine=					# 在本地容器中操作, 指定容器名
-t 或 --type=					# 指定单元类型, 如 service、socket、target 等, 可同时指定多个(逗号分隔)
--state=						# 按状态过滤单元(如 running、dead、failed), 常与 list-units 配合
-p 或 --property=				# 显示指定属性(如 -p Names、-p LoadState), 可多次使用
-a 或 --all						# 显示所有已加载单元(包括 inactive 的), 或显示所有属性(与 show 配合)
-l 或 --full						# 不截断输出(显示完整内容)
--no-legend						# 不打印列表的标题行和页脚
--no-pager						# 不使用分页器(直接输出到终端)
--plain							# 以普通列表格式显示(无特殊格式)
-q 或 --quiet					# 安静模式, 抑制多余输出(如 systemctl is-active 只返回状态码)
--no-ask-password				# 不询问密码(需要权限时直接失败)
--kill-who=						# 指定向进程的哪个部分发送信号(如 main、control、all), 与 kill 命令配合
-s 或 --signal=					# 指定发送的信号(如 SIGTERM、SIGKILL), 与 kill 命令配合


# 常用命令
start						# 启动服务
stop						# 停止服务
restart						# 重启服务
reload						# 重新加载配置文件(不中断服务)
status						# 查看服务状态(详细信息)
enable						# 设置服务开机自启
disable						# 禁用服务开机自启
is-enabled					# 检查服务是否开机自启
mask						# 屏蔽服务(禁止手动和自动启动)
unmask						# 解除屏蔽
list-units					# 列出当前已加载的单元
list-unit-files				# 列出所有可用单元文件及其启用状态
list-dependencies			# 显示单元的依赖关系

# 示例
systemctl list-units --type=service --state=running			# 查看所有正在运行的服务
systemctl list-unit-files --type=service					# 查看所有服务单元文件及启用状态
```

- systemd 单元文件位置

  - `/usr/lib/systemd/system/`: 发行版自带的默认单元文件

  - `/etc/systemd/system/`: 系统管理员自定义或覆盖的单元文件(优先级更高)

  - `/run/systemd/system/`: 运行时单元文件(临时)

- **创建自定义服务**: 可在 `/etc/systemd/system/` 下创建 `.service` 文件, 例如 `myapp.service`

```
[Unit]
Description=My Custom Application
After=network.target

[Service]
Type=simple
User=myuser
ExecStart=/usr/local/bin/myapp
Restart=on-failure

[Install]
WantedBy=multi-user.target
```



## 2.1 `journalctl` -  查看 systemd 日志

`journalctl` 是 systemd 日志系统(journald)的日志查看工具, 用于查询和显示系统日志。与传统的文本日志文件不同, systemd 日志以二进制格式存储, 支持结构化查询、多维度过滤和实时监控, 是 Linux 系统管理员排查问题的利器

```bash
journalctl [选项...] [匹配条件...]

# 常用选项
-n N								# 显示最近 N 条日志(默认 10)
-r									# 反向输出(最新的在前)
-f									# 实时跟踪(类似 tail -f)
-e									# 跳转到日志末尾(结合分页器)
-u UNIT								# 显示指定 systemd 单元的日志
-p PRIORITY							# 按优先级过滤(数字 0..7 或名称)
-b [ID|offset]						# 显示特定启动的日志(-b 当前, -b -1 上一次)
-k									# 仅显示内核日志
--since=时间							# 显示指定时间之后的日志
--until=时间							# 显示指定时间之前的日志
-o FORMAT							# 设置输出格式(short、json、cat 等)
-t IDENTIFIER						# 按 syslog 标识符过滤
_PID=1234							# 按 PID 等字段精确匹配
--disk-usage						# 显示日志占用的磁盘空间
--vacuum-size=大小					# 清理旧日志, 保留总大小不超过指定值
--vacuum-time=时间					# 清理超过指定时间的日志
journalctl --vacuum-files=5			# 保留最近 5 个日志文件
--list-boots						# 列出所有启动记录

# 示例
journalctl							# 查看所有日志(按时间倒序)
journalctl -u nginx.service			# 查看指定服务的日志
journalctl -u sshd -f				# 实时跟踪日志(类似 tail -f)
journalctl -b						# 查看本次启动后的日志
journalctl --since "2026-03-18 10:00:00" --until "2026-03-18 12:00:00"		# 查看指定时间段的日志
journalctl -k						# 查看内核日志
```



### 2.1.1 按时间过滤

| `journalctl --since "2025-01-01"`             | 显示 2025-01-01 00:00:00 之后的日志 |
| --------------------------------------------- | ----------------------------------- |
| `journalctl --until "2025-01-02 12:00"`       | 显示 2025-01-02 12:00:00 之前的日志 |
| `journalctl --since yesterday`                | 从昨天 00:00:00 开始                |
| `journalctl --since "1 hour ago"`             | 最近一小时的日志                    |
| `journalctl --since "10 min ago" --until now` | 过去 10 分钟                        |



### 2.1.2 按服务单元(Unit)过滤

| `journalctl -u nginx`           | 查看 nginx 服务日志            |
| ------------------------------- | ------------------------------ |
| `journalctl -u ssh -f`          | 实时跟踪 ssh 日志              |
| `journalctl -u docker -u mysql` | 同时查看多个服务(逻辑 OR)      |
| `journalctl -u 'docker*'`       | 通配符匹配所有 docker 相关单元 |

> 先用 `systemctl list-units --type=service` 确认准确的单元名



### 2.1.3 按优先级(日志级别)过滤

- 日志优先级从高到低为: `emerg` (0)、`alert` (1)、`crit` (2)、`err` (3)、`warning` (4)、`notice` (5)、`info` (6)、`debug` (7)

| 0    | emerg   | 系统不可用 |
| ---- | ------- | ---------- |
| 1    | alert   | 应立即处理 |
| 2    | crit    | 严重条件   |
| 3    | err     | 错误条件   |
| 4    | warning | 警告       |
| 5    | notice  | 正常但重要 |
| 6    | info    | 信息       |
| 7    | debug   | 调试信息   |

- 示例

| `journalctl -p err`             | 显示 error 及以上级别(0-3)      |
| ------------------------------- | ------------------------------- |
| `journalctl -p 3`               | 同上(数字形式)                  |
| `journalctl -p err..warning`    | 显示 error 到 warning 范围(3-4) |
| `journalctl -u nginx -p err -f` | 实时跟踪 nginx 错误日志         |



### 2.1.4 按启动(Boot)过滤

系统每次启动都有一个唯一的 `_BOOT_ID`, 可通过 `-b` 选项筛选特定启动的日志

| `journalctl -b`           | 当前启动的日志                           |
| ------------------------- | ---------------------------------------- |
| `journalctl -b -0`        | 同上(-0 表示最近一次)                    |
| `journalctl -b -1`        | 上一次启动的日志                         |
| `journalctl -b 1`         | 按时间顺序第一次启动的日志               |
| `journalctl --list-boots` | 列出所有启动记录(含偏移量、ID、时间范围) |

> 查看前一次启动日志需确保日志持久化



### 2.1.5 内核日志

`-k` 选项仅显示内核日志, 隐含 `-b`

```bash
journalctl -k                # 当前启动的内核日志
journalctl -k -b -1          # 上一次启动的内核日志
journalctl -k -f             # 实时跟踪内核消息
```



### 2.1.6 按其他字段匹配(高级过滤)

journal 每条日志包含多个结构化字段(如 `_PID`、`_UID`、`_COMM`、`_EXE` 等), 可通过 `FIELD=VALUE` 格式精确匹配。多个条件之间默认 AND, 同一字段多个值 OR, `+` 可连接 OR 组

| `journalctl _PID=1234`             | 查看 PID 1234 的进程日志     |
| ---------------------------------- | ---------------------------- |
| `journalctl _UID=1000`             | 查看 UID 1000 的用户日志     |
| `journalctl _COMM=sshd`            | 查看命令名为 sshd 的日志     |
| `journalctl /usr/bin/nginx`        | 通过可执行文件路径过滤       |
| `journalctl _PID=1234 + _PID=5678` | 查看 PID 1234 或 5678 的日志 |

- **常用字段**(详见 `man systemd.journal-fields`): 

  - `_SYSTEMD_UNIT`: 所属 systemd 单元

  - `_PID`: 进程 ID

  - `_UID`: 用户 ID

  - `_COMM`: 命令名

  - `_EXE`: 可执行文件路径

  - `_BOOT_ID`: 启动 ID



### 2.1.7 按标识符(syslog identifier)过滤

`-t` 选项过滤 syslog 标识符, 常用于区分同一服务内的不同组件

```bash
journalctl -t sudo          # 查看 sudo 命令产生的日志
journalctl -t kernel        # 内核日志(等价于 -k？实际 -k 更准确)
```



### 2.1.8 输出格式控制

`-o` 选项可改变输出格式, 便于阅读或脚本处理

| `short`         | 默认, 类 syslog 格式         |
| --------------- | ---------------------------- |
| `short-iso`     | 时间戳为 ISO 8601 格式       |
| `short-precise` | 微秒级精度                   |
| `verbose`       | 显示所有字段(结构化)         |
| `json`          | 每行一个 JSON 对象           |
| `json-pretty`   | 格式化 JSON, 易于阅读        |
| `cat`           | 仅显示消息内容, 不包含元数据 |

> 示例: journalctl -o json-pretty -u nginx -n 1



### 2.1.9 配置持久化存储

默认情况下, 日志存储在 `/run/log/journal`(重启丢失)。

```bash
# 若要持久保存到 `/var/log/journal`, 编辑 `/etc/systemd/journald.conf`
Storage=persistent

# 然后重启服务
sudo systemctl restart systemd-journald
```



### 2.1.10 总结

`journalctl` 是 Linux 系统管理的瑞士军刀, 掌握它能让你在排查问题时得心应手。核心思路是**先确定过滤维度**(服务、时间、优先级、启动等), 然后**组合使用选项**, 逐步缩小范围定位问题。结合 `-f` 实时监控和适当的输出格式, 无论是日常运维还是故障分析, 都能事半功倍。



## 3.1 `service` - SysV init传统服务管理

- `service` 命令是对 `/etc/init.d/` 脚本的统一封装, 简化操作
- 较老的 Linux 发行版(如 RHEL/CentOS 5/6、Ubuntu 14.04 及更早)使用 SysV init 或 Upstart。服务脚本存放在 `/etc/init.d/` 目录下, 是可直接执行的 shell 脚本

```bash
service 服务名 命令

# 常用命令
sudo service 服务 start      # 启动
sudo service 服务 stop       # 停止
sudo service 服务 restart    # 重启
sudo service 服务 reload     # 重新加载配置
sudo service 服务 status     # 查看状态

# CnetOS7很多服务不能使用service
# 查看能使用service的服务: /etc/rc.d/init.d/服务名 ,发现只有两个服务保留在 service
```



## 4.1 service服务设置开机自启

### 4.1.1 `chkconfig` 命令

```bash
# 语法
sudo chkconfig --list                  # 查看所有服务开机状态
sudo chkconfig 服务 on                 # 设置开机自启
sudo chkconfig 服务 off                 # 禁用开机自启
sudo chkconfig --add 服务               # 添加服务到管理列表

# 开启/关闭 network 服务指定级别的自动启动(不指定级别, 默认2345级别)
chkconfig --level 指定级别 network on
chkconfig --level 指定级别 network off
```



### 4.1.2 直接管理 init 脚本

```bash
# 示例
sudo /etc/init.d/服务名 start
sudo /etc/init.d/服务名 status
```

---



# 2. 用户

在 Linux 中, 每个用户都有唯一的**用户名**和**用户 ID(UID)**, 并属于一个或多个**组(Group)**。用户的主要信息存储在以下文件中: 

- `/etc/passwd`: 用户账户信息(用户名、UID、GID、家目录、shell 等)
- `/etc/shadow`: 用户密码及相关安全信息(加密密码、过期时间等)
- `/etc/group`: 组信息(组名、GID、组成员)

**权限要求**: `useradd`、`usermod`、`userdel` 通常需要 **root 权限**执行(使用 `sudo`)



## 2.1 `useradd` - 创建新用户

- 添加一个新的用户账户。它会创建用户条目到 `/etc/passwd` 和 `/etc/shadow`, 并可选择创建家目录、设置初始密码等
- `useradd` 默认不会设置密码, 新用户无法登录。必须使用 `passwd` 设置密码
- 不同发行版对 `useradd` 的默认行为可能不同(如 Debian/Ubuntu 默认创建家目录并复制 `/etc/skel` 中的文件；RHEL/CentOS 默认不创建家目录)。建议查阅发行版文档或使用 `useradd -D` 查看当前默认值

```bash
useradd [选项] 用户名

# 常用选项
-m					# 创建用户的家目录(默认目录为 /home/用户名)。如果发行版默认不创建家目录(如 RHEL/CentOS), 需加此选项。
-d 目录				# 指定家目录路径(默认 /home/用户名)
-s shell			# 指定登录 shell(如 /bin/bash、/bin/zsh)
-G 组列表				# 指定用户所属的附加组(逗号分隔, 无空格)
-g 组				# 指定用户的主组(可以是组名或 GID)。若不指定, 默认创建与用户同名的组。
-u UID				# 指定用户 ID(必须唯一, 通常 ≥1000)
-e 日期				# 账户过期日期, 格式 YYYY-MM-DD
-f 天数				# 密码过期后多少天禁用账户
-p 密码				# 指定加密后的密码(不推荐, 通常用 passwd 单独设置)
-c 注释				# 添加注释(如用户全名)
-r					# 创建系统用户(UID < 1000, 通常用于运行服务)
-N					# 不创建与用户同名的组, 将用户加入 users 组(或其他默认组)

# 示例
sudo useradd -m alice				# 创建普通用户 alice, 带家目录, 默认 bash shell
sudo useradd -m -d /home/bob -s /bin/bash -G sudo,docker bob		# 创建用户 bob, 指定家目录、shell、附加组 sudo 和 docker
sudo useradd -r -s /sbin/nologin nginx			# 创建系统用户 nginx(用于运行服务), 不创建家目录
sudo useradd -m -u 1500 -e 2026-12-31 carol		# 创建用户 carol, 指定 UID=1500, 设置过期时间为 2026-12-31
```



## 2.2 `usermod` - 修改用户账户属性

- 修改已存在的用户账户信息, 如用户名、家目录、所属组、UID、shell、账户锁定等
- `-aG` 是最安全的添加组方式, 避免误删用户原有组。
- 修改 UID 后, 家目录中的文件所有权不会自动更改, 需手动 `chown`。
- 锁定用户只是禁用密码登录, 但 SSH 密钥等仍可能有效

```bash
usermod [选项] 用户名

# 常用选项
-aG 组列表					# 将用户添加到附加组(常用！必须与 -G 配合使用, 表示追加)
-G 组列表					# 设置用户的附加组列表(会覆盖原有附加组, 除非与 -a 一起用)
-g 组					# 更改用户的主组
-l 新用户名					# 更改用户名
-d 新家目录					# 更改家目录路径(不会移动文件, 需配合 -m)
-m							# 与 -d 一起使用, 将旧家目录内容移动到新家目录
-s shell					# 更改登录 shell
-u UID						# 更改用户 ID
-L							# 锁定用户(在密码前添加 !, 禁用密码登录)
-U							# 解锁用户
-e 日期						# 修改账户过期日期
-f 天数						# 修改密码过期后到禁用的天数
-c 注释						# 修改注释

# 示例
sudo usermod -aG docker alice			# 将用户 alice 添加到 docker 组(保留原有组)
sudo usermod -s /bin/zsh bob			# 更改 bob 的登录 shell 为 zsh
sudo usermod -l charlie carol			# 更改 carol 的用户名为 charlie
sudo usermod -d /data/dave -m dave		# 将用户 dave 的家目录移动到 /data/dave, 并移动内容
sudo usermod -L eve						# 锁定用户 eve(禁止登录)
sudo usermod -U eve						# 解锁用户 eve
sudo usermod -g staff frank				# 将用户 frank 的主组改为 staff
```



## 2.3 `userdel` - 删除用户账户

- 从系统中删除用户账户。默认情况下, 它仅删除用户条目, 不删除家目录和邮件池
- 删除用户前, 建议先终止该用户的所有进程, 并备份重要数据。
- 若不加 `-r`, 家目录会变成“无主”目录, 需手动清理或 `chown` 给其他用户。
- 删除用户不会自动删除其拥有的文件(其他位置), 可通过 `find / -user 用户名` 查找并处理

```bash
userdel [选项] 用户名

# 常用选项
-r								# 同时删除用户的家目录和邮件池(/var/mail/用户名)
-f								# 强制删除(即使用户已登录或仍有进程运行, 谨慎使用)

# 示例
sudo userdel alice				# 删除用户 alice(保留家目录)
sudo userdel -r bob				# 删除用户 bob 及其家目录和邮件
sudo userdel -f -r carol		# 强制删除用户 carol(即使她仍在登录)
```



## 2.4 `passwd` - 更改用户密码

- `passwd` 用于创建、更改或管理用户密码。普通用户可以更改自己的密码, 而 root 用户可以更改任何用户的密码, 并可执行其他管理操作(如锁定、解锁)
- 新用户首次设置密码(`sudo passwd username`)
- 用户定期修改密码(安全策略)
- 锁定临时离职员工的账户
- 强制用户修改初始密码(`passwd -e`)

```bash
# 如果不指定用户名, 则修改当前用户的密码
passwd [选项] [用户名]

# 示例
-S						# 显示用户密码状态摘要
-l						# 锁定用户密码(在 /etc/shadow 密码前添加 !)
-u						# 解锁用户密码(移除 !)
-d						# 删除用户密码(使密码为空, 允许无密码登录, 不安全)
-e						# 强制用户在下次登录时更改密码(使密码立即过期)
-n MIN_DAYS				# 设置密码更改的最短间隔天数(两次更改之间最少天数)
-x MAX_DAYS				# 设置密码最长有效天数(密码过期时间)
-w WARN_DAYS			# 设置密码过期前提前警告的天数
-i INACTIVE_DAYS		# 设置密码过期后账户被禁用的宽限天数
-q						# 安静模式(最小化输出)

# 示例
sudo passwd -S 用户	# 查看用户的密码状态, 输出解释: 用户名、状态(PS=密码已设置)、上次更改日期、最小天数、最大天数、警告天数、不活动天数
sudo passwd -l carol		# 锁定用户 carol 的密码
sudo passwd -u carol		# 解锁用户 carol
sudo passwd -e dave			# 强制用户 dave 下次登录时修改密码
sudo passwd -x 60 -w 7 eve		# 设置用户 eve 的密码最长有效期为 60 天, 过期前7天警告
sudo passwd -d frank			# 删除用户 frank 的密码(不安全, 仅特定场景)
```



## 2.5 `chage` - 更改用户密码过期信息

- `chage` 用于查看和修改用户密码的过期信息, 比 `passwd` 的密码策略选项更全面、更灵活。它是系统管理员实施密码老化策略的主要工具
- 实施密码老化策略(定期修改密码)
- 设置临时账户的过期时间
- 强制用户立即更改密码(`-d 0`)
- 查看账户密码状态以排查登录问题

```bash
chage [选项] 用户名

# 常用选项
-l								# 列出用户的密码过期信息(最常用)
-d 最后日期						# 设置密码最后更改日期(可写为 YYYY-MM-DD 或从 1970-01-01 起的天数)
-E 过期日期						# 设置账户过期日期(账户在此日期后失效, 格式同 -d)
-I 非活动天数					# 设置密码过期后多少天账户被锁定(不活动天数)
-m 最小天数						# 设置密码更改的最小间隔天数
-M 最大天数						# 设置密码最大有效天数
-W 警告天数						# 设置密码过期前提前警告的天数

# 示例
sudo chage -d 0 用户						# 强制用户下次登录更改密码
sudo chage -M 60 -m 5 -W 10 bob				# 设置 bob 的密码最大有效期为 60 天, 最小间隔 5 天, 过期前 10 天警告
sudo chage -E 2026-12-31 carol				# 设置 carol 的账户在 2026-12-31 过期
sudo chage -d 0 dave						# 强制用户 dave 的密码立即过期(下次登录必须更改)
sudo chage -I 5 eve							# 设置用户 eve 的密码过期后 5 天未更改则禁用账户
```



## 2.6 `chpasswd` - 批量更新用户密码

- `chpasswd` 是 Linux 系统中用于批量更新用户密码的工具。它从标准输入或指定文件读取用户名和密码对, 并一次性更新多个用户的密码, 非常适合脚本自动化或批量管理场景
- 批量更改多个用户的密码。可以从标准输入读取 `用户名:密码` 格式的行, 也可以从文件读取, 并支持多种密码加密方式
- **所属软件包**: 通常包含在 `passwd` 包中, 大多数 Linux 发行版默认安装

```bash
chpasswd [选项]

# 常用选项
-e						# 密码已加密(输入的密码是加密后的字符串)
-h						# 显示帮助信息
-c						# 使用 crypt() 加密(默认, 但通常根据系统配置选择更安全的算法)
-m						# 使用 MD5 加密(如果系统支持)
-s						# 使用 SHA256/SHA512 加密(取决于系统配置)
-R CHROOT_DIR			# 在指定的 chroot 目录中操作

# 每行输入格式: 用户名:密码
# 用户名必须已存在于系统中。
# 分隔符可以是冒号 :, 但也可以通过 -s 选项指定其他分隔符(某些版本支持 -s 指定分隔符, 但并非所有版本都有此选项, 建议始终使用冒号)
```

> 如果不加 `-e` 选项, `chpasswd` 默认会使用系统指定的加密算法(通常是 SHA512)对输入的明文密码进行加密后写入 `/etc/shadow`



## 2.7 `id` - 显示用户身份信息

- `id` 命令用于显示当前用户或指定用户的 UID(用户 ID)、GID(主组 ID)以及所属的所有组列表。它是诊断用户权限问题的第一工具

- 确认当前用户身份及所属组。
- 检查用户是否在某个组中(如 sudo 组)。
- 脚本中获取用户的 UID 或组信息

```bash
# 如果不指定用户名, 则显示当前用户的信息
id [选项] [用户名]

# 常用选项
-u						# 仅显示 UID
-g						# 仅显示有效组 ID(通常是主组 ID)
-G						# 显示所有组 ID(包括主组和附加组)
-n						# 显示名称而非数字(需与 -u、-g、-G 配合)
-r						# 显示真实 ID 而非有效 ID(需与 -u、-g、-G 配合)
```



## 2.8 `vipw` - 安全编辑 passwd 和 shadow 文件

- `vipw` 用于安全地编辑 `/etc/passwd` 文件。它会锁定文件以防止并发编辑, 并在保存前进行基本的语法检查。若系统启用了 shadow 密码, 使用 `vipw` 编辑后会自动确保 `/etc/shadow` 文件与之同步(或使用 `vipw -s` 直接编辑 shadow 文件)
- `vipw` 会锁定 `/etc/passwd`(或 `/etc/shadow`), 防止其他程序同时写入。
- 它使用用户指定的编辑器(默认为 `vi`, 可通过 `EDITOR` 环境变量修改)。
- 编辑完成后, `vipw` 会检查文件格式是否正确(例如字段数是否匹配), 若有错误会提示用户修正。
- 对于 passwd 编辑, 若存在 shadow 文件, `vipw` 会确保 shadow 条目与 passwd 一致(如删除用户时也会删除对应 shadow 条目)

```bash
vipw [选项]

# 常用选项
-s	直接编辑 /etc/shadow 文件(而非 passwd)。
-p	指定要使用的编辑器(通过环境变量 EDITOR 或 VISUAL 指定, 也可用此选项覆盖)

# 示例
sudo vipw                # 编辑 /etc/passwd(锁定文件, 防止并发修改)
sudo vipw -s             # 编辑 /etc/shadow
```



## 2.9 `pwck` - 验证 passwd 和 shadow 文件的完整性

- `pwck` 用于检查 `/etc/passwd` 和 `/etc/shadow` 文件的一致性, 报告发现的格式错误、重复条目、缺失的 shadow 条目、无效的家目录或 shell 等问题
- `pwck` 会逐行检查
- 如果不指定文件, 默认检查 `/etc/passwd` 和 `/etc/shadow`

```bash
pwck [选项] [passwd文件 [shadow文件]]

# 常用选项
-q				# 安静模式, 仅报告错误, 不输出正常信息。
-s				# 对 passwd 文件按 UID 排序(不修改文件, 仅输出建议)。
-r				# 以只读模式检查, 不询问修复。
-R				# 在指定的根目录下执行操作(chroot 环境)

# 示例
sudo pwck                		# 检查默认 passwd 和 shadow
sudo pwck -q             			# 只显示错误信息
sudo pwck /etc/passwd /etc/shadow   # 指定文件检查
```



---



# 3. 用户组

- 在 Linux 系统中, **用户组(Group)** 是一种将多个用户集合在一起, 并统一分配文件访问权限或系统资源的操作机制。

- 你可以把用户组想象成一个“部门”: 公司里有财务部、技术部。如果你是技术部的成员, 你就能自动打开“技术部资料库”这扇门, 而不需要管理员为每个技术员单独配一把钥匙。

Linux 是多用户系统, 用户组的存在主要是为了**简化管理**: 

- **权限共享**: 如果 10 个开发人员需要读写同一个项目目录, 只需创建一个 `dev` 组, 给该组读写权限, 然后把这 10 个人加入组即可。
- **资源限制**: 通过用户组, 可以限制某一群人占用的 CPU、内存或磁盘空间。
- **安全隔离**: 确保敏感数据(如财务报表)只有 `finance` 组的成员能看, 其他组无法访问

用户组配置文件: 

- `/etc/group`: 组的基本信息文件
- `/etc/gshadow`: 组的加密信息文件
-  `/etc/login.defs`: 组创建的默认规则



## 3.1 `groupadd` - 创建新组

- 在系统中添加一个新的用户组。创建组后, 可以将用户加入该组以实现权限共享
- 为项目或部门创建共享组。
- 安装某些软件时需要创建对应的系统组

```bash
groupadd [选项] 组名

# 选项
-g GID			# 指定组的 GID(必须是唯一的, 若不指定则自动分配)
-r				# 创建系统组(GID 通常小于 1000, 用于系统服务)
-f				# 如果组已存在, 不报错并正常退出；若与 -g 配合且 GID 已被占用, 则使用其他 GID
-o				# 允许使用重复的 GID(不推荐, 除非特殊需求)


# 示例
sudo groupadd developers			# 创建普通组 developers
sudo groupadd -g 1500 projectx		# 创建指定 GID 的组
sudo groupadd -r nginx				# 创建系统组(用于 nginx 服务)
sudo groupadd -f developers			# 如果组已存在, 不报错
```



## 3.2 `groupmod` - 修改组属性

- 修改现有组的名称或 GID
- 修改 GID 后, 原组 ID 的文件会变成“无主”文件, 需手动 `chown` 更新。
- 重命名组不会影响已加入该组的用户, 但组名在 `/etc/group` 中更新

```bash
groupmod [选项] 组名

# 常用选项
-n 新组名				# 将组重命名
-g 新GID				# 更改组的 GID
-o					# 允许使用重复的 GID(与 -g 配合)
-p					# 设置组密码(不常用, 密码存储在 /etc/gshadow)

# 示例
sudo groupmod -n project-alpha projectx				# 将组 projectx 重命名为 project-alpha
sudo groupmod -g 1600 developers					# 将组 developers 的 GID 改为 1600
```



## 3.3 `groupdel` - 删除组

- 从系统中删除指定的组
- **不能删除任何用户的主组**。如果某个用户的主组是该组, 必须先更改用户的主组或删除该用户。
- 删除组不会影响该组曾拥有的文件, 但这些文件会显示 GID 数字(因为组名已不存在), 可通过 `find / -gid GID` 查找并处理

```bash
groupdel 组名
```



## 3.4 `gpasswd` - 管理组密码和成员

- `gpasswd` 是一个多用途的组管理工具, 用于设置组密码、添加/删除组成员, 以及委派组管理员
- 日常管理组成员时, `gpasswd -a` 和 `-d` 比编辑 `/etc/group` 更安全方便。
- 需要委派组管理权限给普通用户时, 使用 `-A`。
- 组密码允许用户通过 `newgrp` 命令临时切换主组(需输入密码)。
- 实际环境中很少使用组密码, 通常通过 `usermod -aG` 或 `gpasswd -a` 直接添加成员

```bash
# 交互式设置组密码(普通用户若知道组密码可用 newgrp 临时加入组)
gpasswd [选项] 组名

# 选项
-a 用户名						# 将用户添加到组
-d 用户名						# 从组中删除用户
-r								# 删除组密码(使组无密码)
-R								# 禁用组密码访问(组完全不可用密码登录)
-A 用户名,...						# 设置组管理员列表(这些用户可以执行 gpasswd -a 和 -d 操作)
-M 用户名,...						# 直接设置组成员列表(覆盖原有成员)

# 示例
sudo gpasswd -a alice developers			# 将用户 alice 添加到 developers 组
sudo gpasswd -d bob developers				# 从 developers 组删除 bob
sudo gpasswd developers   					# 设置 developers 组的密码,会提示输入密码
sudo gpasswd -r developers					# 删除组密码
sudo gpasswd -A carol developers			# 设置组管理员(允许 carol 管理组成员)
sudo gpasswd -M alice,bob,carol developers	# 直接设置组成员为 alice、bob、carol(原有成员被覆盖)
```



## 3.5 `getent` - 从系统数据库获取条目

- `getent`(get entries)用于从系统数据库(如 `/etc/passwd`、`/etc/group`、`/etc/hosts` 等)中查询条目。它会根据 `/etc/nsswitch.conf` 的配置查询所有数据源(包括本地文件、LDAP、NIS 等), 非常适合在异构环境中检查用户/组信息
- 在管理脚本中安全地检查用户/组是否存在(避免直接解析文件可能遗漏 NIS/LDAP 来源)。
- 快速查看组的所有成员。
- 结合 `cut`、`awk` 等提取信息

```bash
getent 数据库 [键名...]

# 数据库
passwd					# 用户账户信息
group					# 组信息
shadow					# 用户密码信息(需 root)
hosts					# 主机名/IP 映射
services				# 网络服务端口映射

# 键名 就是你想查询的特定对象的标识符, 其具体形式取决于数据库类型: 
# 对于 passwd 数据库: 键名可以是用户名或用户 UID(数字)。
# 对于 group 数据库: 键名可以是组名或组 GID。
# 对于 hosts 数据库: 键名可以是主机名或 IP 地址。
# 对于 services 数据库: 键名可以是服务名或端口号/协议(如 ssh 或 22/tcp)。
# 对于 shadow 数据库: 键名必须是用户名(通常需要 root 权限

# 示例
getent group				# 列出所有组
getent group developers		# 查看 developers 组的信息
getent passwd alice			# 查看用户 alice 的信息
```



## 3.6 `vigr` - 安全编辑 group 和 gshadow 文件

- `vigr` 是 `vipw` 的对应组版本, 用于安全地编辑 `/etc/group` 文件。同样提供文件锁定和基本语法检查。也支持编辑 `/etc/gshadow`
- `vigr` 编辑时同样会锁定文件, 防止并发修改。
- 编辑 group 文件后, 若存在 gshadow, `vigr` 会确保两者同步(如删除组时也会删除 gshadow 中的对应条目)

```bash
vigr [选项]

# 常用选项
-s					# 直接编辑 /etc/gshadow 文件。
-p					# 指定编辑器(同 vipw)

# 示例
sudo vigr                # 编辑 /etc/group
sudo vigr -s             # 编辑 /etc/gshadow
```



## 3.7 `grpck` - 验证 group 和 gshadow 文件的完整性

- `grpck` 是 `pwck` 的组版本, 用于检查 `/etc/group` 和 `/etc/gshadow` 的一致性

```bash
grpck [选项] [group文件 [gshadow文件]]

# 常用选项
-q				# 安静模式, 仅报告错误。
-s				# 对 group 文件按 GID 排序(仅输出建议)。
-r				# 只读模式, 不询问修复。
-R				# 在 chroot 环境中操作。

# 示例
sudo grpck                # 检查默认 group 和 gshadow
sudo grpck -q             # 只显示错误
```

---



# 4. 权限

## 4.1 文件或目录权限

- 结构化拆解图

- 我们将 `-rwxr-xr--` 从左到右划分为四个部分: 

| **位置**   | **字符** | **类别**       | **对应对象**   | **含义**                       |
| ---------- | -------- | -------------- | -------------- | ------------------------------ |
| 第 1 位    | `-`      | **文件类型**   | N/A            | 普通文件 (如果是 `d` 则为目录) |
| 第 2-4 位  | `rwx`    | **所有者权限** | **User (u)**   | 读、写、执行权限全开           |
| 第 5-7 位  | `r-x`    | **所属组权限** | **Group (g)**  | 可读、可执行, 但**不可写**     |
| 第 8-10 位 | `r--`    | **其他人权限** | **Others (o)** |                                |

- 详细位定义

- 第 1 位: 文件类型 (File Type)

  - `-`: 普通文件(文本、二进制、压缩包等)。

  - `d`: 目录 (Directory)。

  - `l`: 软链接 (Link), 指向另一个文件。

  - `c/b`: 字符设备/块设备(硬件驱动相关)。

- 第 2-10 位: 权限三段论 (Permissions)

  - 每一段都由 `r` (Read)、`w` (Write)、`x` (Execute) 组成。如果某个位置是 `-`, 表示没有该权限。

  1. **所有者 (rwx) -> 数字 7**
     - `r` (4) + `w` (2) + `x` (1) = **7**
     - 属主可以对这个文件做任何事。

  2. **所属组 (r-x) -> 数字 5**

     - `r` (4) + `-` (0) + `x` (1) = **5**

     - 组内成员可以运行这个脚本或读取内容, 但不能修改。

  3. **其他人 (r--) -> 数字 4**

     - `r` (4) + `-` (0) + `-` (0) = **4**

     - 系统里的陌生人只能“看”这个文件。

- 译成数字(八进制)
  - 将三段数字组合起来, `-rwxr-xr--` 对应的 `chmod` 数字命令就是:  **`754`**



## 4.2 文件的特殊权限详解 (The Special Bits)

- 这三位权限分别对应不同的数字: **4 (SUID)**, **2 (SGID)**, **1 (SBIT)**。

| **权限名** | **数字** | **英文全称** | **核心作用**                                                 |
| ---------- | -------- | ------------ | ------------------------------------------------------------ |
| **SUID**   | **4**    | Set User ID  | 执行者在运行该文件时, 临时获得**文件所有者**的权限。         |
| **SGID**   | **2**    | Set Group ID | 1. 执行文件时获得属组权限；2. 目录下新建文件自动继承该目录属组。 |
| **SBIT**   | **1**    | Sticky Bit   | **防删位**。在公共目录下, 只有文件所有者或 root 才能删除该文件。 |

- 字母表示法与位置

在 `ls -l` 的输出中, 这些特殊权限会“挤占”原本 `x` 的位置: 

- **SUID**: 出现在属主的 `x` 位。如果是 `s`(小写)表示有 `x` 权限；如果是 `S`(大写)表示原本没有 `x` 权限。
- **SGID**: 出现在属组的 `x` 位。同上, `s` 或 `S`。
- **SBIT**: 出现在其他人的 `x` 位。显示为 `t`(小写)或 `T`(大写)



### 4.2.1 实战场景: 为什么要用它们？

- 场景 A: SUID (4) —— 越权执行

  - **典型案例**: `/usr/bin/passwd`

  - **权限查看**: `-rwsr-xr-x` (注意那个 `s`)

  - **原理**: 普通用户没有权限修改 `/etc/shadow`(存储密码的文件), 但通过 SUID, 用户运行 `passwd` 时会临时变成 root 身份, 从而完成密码修改。

- 场景 B: SGID (2) —— 团队协作

  - **典型案例**: 部门共享目录

  - **操作**: `chmod 2770 /project/dev`

  - **原理**: 任何人在该目录下创建的新文件, 所属组都会自动变成 `dev`。这样团队成员之间就能互相协作, 不需要每次手动改属组。

- 场景 C: SBIT (1) —— 保护公共空间

  - **典型案例**: `/tmp` 目录

  - **权限查看**: `drwxrwxrwt` (注意最后的 `t`)

  - **原理**: `/tmp` 谁都能写, 如果没有 SBIT, 调皮的用户 A 就能删掉用户 B 的临时文件。有了 SBIT, 大家只能删自己的东西



### 4.2.2  四位数字设置示例

- 在 Linux 权限管理中, 当使用 **4 位数字** 进行设置时, 每一位数字都代表了一个特定的**对象层级**和**权限集合**。

- 你可以将其想象成一个从“特殊身份”到“普通身份”的阶梯式结构。

```bash
# 设置 SUID: 让脚本以 root 权限运行(极其危险, 需谨慎)
chmod 4755 my_tool

# 设置 SGID: 用于目录协作
chmod 2775 /shared_data

# 同时设置 SGID 和 SBIT
chmod 3775 /public_folder  # (2+1=3)

# 还原回普通权限(首位设为0)
chmod 0755 my_tool
```

> **不要滥用 SUID！** 如果你给 `vim` 或 `bash` 设置了 SUID (4755), 任何普通用户都可以通过它们直接读取系统任何文件或获得 root shell。黑客入侵后的常用手段就是寻找或创建带 SUID 的后门文件

- 四位数字的位权分布, 从左到右依次定义如下: 

| 位置        | 权限对象                    | 核心作用                   | 设置示例                           |
| ----------- | --------------------------- | -------------------------- | ---------------------------------- |
| **第 1 位** | **特殊权限 (Special Bits)** | 改变执行身份或保护目录     | `4` (SUID), `2` (SGID), `1` (SBIT) |
| **第 2 位** | **所有者 (Owner/User)**     | 文件的创建者或拥有者       | `7` (rwx), `6` (rw-), `4` (r--)    |
| **第 3 位** | **所属组 (Group)**          | 文件关联的用户组           | `5` (r-x), `4` (r--), `0` (---)    |
| **第 4 位** | **其他人 (Others)**         | 系统中不属于前两者的所有人 | `5` (r-x), `4` (r--), `1` (--x)    |



## 4.3 `umask` - 默认权限掩码

- `umask`(user file-creation mode mask)是 Linux 系统中用于控制新创建文件和目录默认权限的重要命令。它通过设置一个掩码, 从默认的完整权限中“屏蔽”掉某些权限位, 从而决定新文件的最终权限。理解 umask 对于系统安全性和多用户协作至关重要

- 每当用户在 Linux 中创建新文件或目录时, 系统会根据一组默认的初始权限减去 umask 值, 得到实际的最终权限

- 例如, umask 为 `022` 时: 

  - 文件最终权限 = 666 - 022 = 644(rw-r--r--)

  - 目录最终权限 = 777 - 022 = 755(rwxr-xr-x)

```bash
# 查看umask值
umask

# 也可以查看umask值的字母
umask -S
# u=rwx,g=rx,o=rx,  所有者权限为 rwx(未屏蔽), 组权限为 r-x(移除了 w), 其他用户权限为 r-x(移除了 w) 

# 修改umask
umask 027          # 设置 umask 为 027
umask 077          # 设置 umask 为 077

# 使用符号模式设置(有些 shell 支持)
# 等价于 027？需要验证: u=rwx,g=rx,o= 表示所有者rwx, 组rx, 其他无, 
# 即移除了组的w和其他所有, 转换为八进制应为 027？
# 实际上 u=rwx,g=rx,o= 的掩码是 g-w,o-rwx => 027 是对的。
umask u=rwx,g=rx,o=


# 久设置(对每个新 shell 生效)
# 对于 Bash: ~/.bashrc 或 ~/.bash_profile
# 对于 Zsh: ~/.zshrc
# 对于全局设置: /etc/profile 或 /etc/bash.bashrc
# 示例, 在 ~/.bashrc 末尾添加, 保存后执行 source ~/.bashrc 或重新登录生效
umask 027
```



### 4.3.1 常用 umask 值及其效果

| umask | 文件权限 (666 - umask) | 目录权限 (777 - umask) | 说明                                  |
| :---- | :--------------------- | :--------------------- | :------------------------------------ |
| `000` | 666 (rw-rw-rw-)        | 777 (rwxrwxrwx)        | 完全开放, 极不安全, 几乎不用          |
| `022` | 644 (rw-r--r--)        | 755 (rwxr-xr-x)        | 常用默认值, 所有者可写, 其他只读/执行 |
| `027` | 640 (rw-r-----)        | 750 (rwxr-x---)        | 组只读, 其他无权限, 适合协作目录      |
| `077` | 600 (rw-------)        | 700 (rwx------)        | 仅所有者可访问, 私密文件              |
| `002` | 664 (rw-rw-r--)        | 775 (rwxrwxr-x)        | 组可写, 适合组内协作(需配合 setgid)   |
| `007` | 660 (rw-rw----)        | 770 (rwxrwx---)        | 组内完全共享, 其他无权限              |

> **注意**: 由于文件默认没有执行权限, 所以 `666 - umask` 计算时如果某位有执行权限(奇数), 实际上文件最终权限不会自动获得执行权限, 需要手动 `chmod +x`。但目录的默认权限包含执行位, 所以计算会保留。



### 4.3.2 umask 对文件和目录的不同影响

- **文件**: 永远**不会**因 umask 而自动获得执行权限。即使默认权限 666 中有执行位(偶数？不, 执行位是 1), umask 也只会移除读写位。所以新文件最终权限始终不含执行位, 除非创建者明确使用 `chmod +x`。
- **目录**: 执行权限(x)决定能否进入目录, 因此 umask 可以屏蔽目录的执行权限, 使目录不可访问(例如 umask 077 创建的目录为 700, 仅所有者可进入)



## 4.4 `chmod` - 更改文件和文件夹的权限

```bash
chmod [选项] [权限] [文件/目录]

# 常用选项
-R	--recursive						# 最常用。递归处理。同时修改目录下所有子目录及文件的权限。
-v	--verbose						# 诊断模式。显示每一个被处理文件的权限修改详情。
-c	--changes						# 类似 -v, 但只在权限确实发生变化时才输出信息。
-f	--silent						# 静默模式。不显示大部分错误信息(如文件不存在或权限不足)。
--reference	--reference=RFILE		# 参考模式。不手动输入数字, 直接让 A 文件的权限变得和 B 文件一模一样。

# 示例, 方式1: 数字法(最常用, 效率高)
chmod 755 script.sh  			# 所有者全开(7), 组和其他人可读可执行(5)
chmod 644 file.txt   			# 所有者读写(6), 组和其他人只读(4) —— 网页/配置文件的标准权限
chmod 600 id_rsa     			# 只有所有者能读写, 极其私密(如 SSH 私钥)

# 示例, 方式2: 符号法(直观, 适合修改单个权限),使用 +(增加)、-(删除)、=(赋予)来操作。
chmod +x tool.sh          		# 给所有人增加执行权限
chmod u+w,g-r report.txt  		# 属主加写权限, 组减去读权限
chmod o=r config.ini      		# 强制设置其他人的权限仅为只读
```

- 进阶特殊参数: 大写 X

```bash
# 这是一个非常聪明的参数, 常用于递归操作。
# x (小写): 强制赋予执行权限。
# X (大写): 条件执行。仅当目标是一个目录, 或者目标文件原本就已经有执行权限时, 才赋予执行权限

# 示例, 如果你想让一个目录下所有的“目录”可以被进入, 但不希望“普通文本文件”变的可执行
chmod -R 755 /data   # 错误: 这会让所有 txt 文件也变的可执行
chmod -R u+rwX,go+rX /data  # 正确: 只给目录加 X, 不破坏文件权限
```

- 注意事项
  - **符号链接**: `chmod` 通常会跟随符号链接并修改**源文件**的权限。如果你想修改链接本身的权限(虽然通常没意义), 需要特定系统支持。
  - **权限溢出**: 如果你设置了 `777`, 虽然方便, 但意味着任何黑客只要进入系统, 就能修改你的程序并植入后门。**生产环境建议最高 `755` (目录) 或 `644` (文件)。**
  - **Root 限制**: 普通用户只能 `chmod` 自己拥有的文件。即使你对某个文件有写权限, 但如果你不是所有者, 你也无法修改它的权限(除非使用 `sudo`)



## 4.5 `chattr` & `lsattr` - 文件扩展属性管理

在 Linux 系统中, 除了标准的文件权限(rwx)之外, 文件系统还支持一组**扩展属性**, 用于更精细地控制文件的行为。`chattr`(change attribute)和 `lsattr`(list attribute)是专门用来管理这些扩展属性的命令, 它们可以设置或查看文件在 ext2/ext3/ext4 等文件系统上的特殊标志, 例如**不可修改**、**仅追加**、**不可删除**等

### 4.5.1 `lsattr`  列出文件扩展属性

- 显示指定文件或目录的扩展属性标志

```bash
lsattr [选项] [文件...]

# 常用选项
-a				# 列出所有文件, 包括以点开头的隐藏文件。
-d				# 如果操作对象是目录, 只显示目录本身的属性, 不显示其内容。
-R				# 递归显示子目录中的文件属性。
-l				# 以长格式显示属性名称(而非缩写)。
-v				# 显示文件的版本号(某些文件系统支持)

# 示例
lsattr file.txt                # 显示 file.txt 的属性
lsattr -a                      # 显示当前目录所有文件(包括隐藏文件)的属性
lsattr -R /etc                 # 递归显示 /etc 下所有文件的属性
```



### 4.5.2 `chattr` - 更改文件扩展属性

- 改文件或目录的扩展属性标志。可以添加、删除或设置特定属性

```bash
chattr [选项] [模式] 文件...

# 常用选项
-R					# 递归处理目录及其内容。
-V					# 显示详细输出(verbose)。
-f					# 忽略大多数错误信息。
-v 版本号			# 设置文件的版本号(某些文件系统支持)。

# 示例
sudo chattr +i file.txt				# 给 file.txt 添加不可变属性
sudo chattr -i file.txt				# 移除不可变属性
sudo chattr +a /var/log/myapp.log		# 给日志文件添加仅追加属性
sudo chattr +ia -e file.txt				# 同时设置多个属性: 添加 i 和 a, 移除 e(如果之前有)
sudo chattr =ia file.txt				# 精确设置属性, 只保留 i 和 a
sudo chattr -R +i /etc/myapp			# 递归给目录及其内容添加不可变属性(慎用)
```

- 模模式由操作符和属性字母组成: 
  - **操作符**: 
    - `+`: 添加属性
    - `-`: 移除属性
    - `=`: 精确设置属性(覆盖原有)

- **属性字母**: 见下方属性列表

| 属性           | 缩写 | 作用                                                         |
| :------------- | :--- | :----------------------------------------------------------- |
| **不可变**     | `i`  | 文件不能被修改、删除、重命名, 也不能创建硬链接。只有 root 或有 `CAP_LINUX_IMMUTABLE` 能力的进程才能设置或清除。 |
| **仅追加**     | `a`  | 文件只能以追加模式写入(常用于日志文件), 不能覆盖或删除已有内容。 |
| **安全删除**   | `s`  | 当文件被删除时, 系统会将其数据块清零(安全删除)。             |
| **不可更新**   | `u`  | 当文件被删除时, 其内容会被保存, 以便后续恢复。               |
| **同步更新**   | `S`  | 文件修改后立即同步写入磁盘(类似 `sync`)。                    |
| **无更新**     | `A`  | 访问文件时不更新 atime(访问时间), 减少磁盘 I/O。             |
| **压缩**       | `c`  | 文件在磁盘上自动压缩(需文件系统支持)。                       |
| **不可变目录** | `i`  | 对于目录, 设置 `i` 属性后, 不能在其中创建、删除、重命名文件。 |
| **仅追加目录** | `a`  | 对于目录, 设置 `a` 后, 只能在其中创建新文件, 但不能删除或重命名已有文件。 |

> **注意**: 并非所有 Linux 文件系统都支持全部属性, 且有些属性需要内核支持。最常用的是 `i` 和 `a`

- 注意事项

  - **权限要求**: 设置或清除 `i` 和 `a` 属性需要 root 权限(或 `CAP_LINUX_IMMUTABLE` 能力)。普通用户无法修改这些属性, 即使文件属于自己。

  - **文件系统支持**: 这些属性主要适用于 ext2/ext3/ext4 文件系统。其他文件系统(如 XFS、Btrfs)可能支持类似功能, 但命令或参数可能不同。

  - **不可变属性与删除**: 即使是 root, 也无法删除或修改设置了 `i` 属性的文件。必须先移除 `i` 属性。

  - **递归操作谨慎**: `chattr -R` 会递归修改目录下所有文件, 可能导致系统文件无法修改, 甚至系统无法启动。务必确认操作范围。
  - **与标准权限的关系**: 扩展属性是对标准权限的补充, 而非替代。例如, 文件即使有 `i` 属性, 其读写执行权限仍然有效, 但修改内容被阻止。

  - **查看属性**: 使用 `lsattr` 查看, 但某些属性(如 `s`、`u`)可能不会在输出中立即显示, 因为需要特定条件才生效。



## 4.6 `su` - 切换用户身份

- `su`(switch user)允许当前用户切换到其他用户账户, 若不指定用户名则默认切换到 root。切换时需要目标用户的密码(root 切换任何用户无需密码)
- `su` 需要目标用户的密码, 这可能导致密码共享, 增加安全风险。
- 切换到 root 后, 所有操作都以 root 权限执行, 需格外谨慎。
- 使用 `-` 选项可以避免环境变量混乱, 推荐使用

```bash
# 直接执行 su , 切换到root, 但不会加载 root 用户的环境
su [选项] [用户名]

# 常用选项
- 或 -l 或 --login					# 以登录 shell 方式切换, 会加载目标用户的环境变量(如家目录、PATH 等), 相当于重新登录。
-c 命令								# 以目标用户身份执行单条命令后立即退出。
-s shell							# 指定要使用的 shell(如 /bin/bash), 而不是默认 shell。
-m 或 -p 或 --preserve-environment	# 保留当前环境变量(不加载目标用户的环境)。
-									# 单独使用 - 表示切换到 root 并加载 root 的环境。

# 示例
su -                 				# 切换到 root, 并加载 root 的环境(需要 root 密码)
su - alice           				# 切换到 alice 用户, 加载 alice 的环境
su -c "systemctl restart nginx"  	# 以 root 执行单条命令(需输入 root 密码)
su -s /bin/zsh bob   				# 以 bob 身份启动 zsh shell
```



## 4.7 `sudo` - 以其他用户身份执行命令

- `sudo`(superuser do)允许授权用户以其他用户(通常是 root)的身份执行命令, 而无需知道 root 密码, 只需输入自己的密码(或配置为免密)。权限由 `/etc/sudoers` 文件精细控制
- `sudo` 会记录所有执行的命令到日志(通常 `/var/log/auth.log` 或 `journalctl`), 便于审计。
- 配置错误可能导致无法获得 root 权限, 务必使用 `visudo` 编辑。
- 默认情况下, `sudo` 会重置环境变量以提高安全性, 可用 `-E` 保留



## 4.8 `visudo` - 安全编辑 sudoers 文件

- `visudo` 是一个专用编辑器, 用于修改 `/etc/sudoers` 文件。它会在保存前检查语法错误, 防止配置错误导致无法使用 `sudo`。如果语法有误, 它会提示并拒绝保存
- **必须使用 `visudo` 编辑 sudoers 文件**, 直接编辑可能因语法错误导致无法执行 `sudo`。
- 默认编辑器由 `EDITOR` 环境变量决定, 可在执行前设置, 如 `sudo EDITOR=nano visudo`。
- 可在 `/etc/sudoers.d/` 目录下创建独立文件, 便于管理, 这些文件会被主配置包含(需确保文件权限正确)。

```bash
visudo [选项]

# 常用选项
-f 文件				# 编辑指定的文件(而非默认的 /etc/sudoers), 可用于编辑片段文件。
-c						# 仅检查指定文件的语法, 不进行编辑。
-q						# 安静模式, 不显示警告。
-s						# 使用严格语法检查

# 示例
sudo visudo                 			# 使用默认编辑器编辑 /etc/sudoers
sudo visudo -f /etc/sudoers.d/custom  # 编辑自定义片段文件
sudo visudo -c              			# 检查 /etc/sudoers 语法
```

- 使用 `visudo` 编辑 `/etc/sudoers` 文件

```bash
# 允许用户 alice 执行所有命令
alice ALL=(ALL) ALL

# 允许组 sudo 的成员执行所有命令
%sudo ALL=(ALL) ALL

# 允许用户 bob 无密码运行 systemctl
bob ALL=(ALL) NOPASSWD: /bin/systemctl

# 允许用户 carol 以 www-data 身份运行特定脚本
carol ALL=(www-data) /usr/local/bin/deploy.sh
```





## 4.9 `chown` - 更改文件所有者和所属组

- `chown`(change owner)用于修改文件或目录的所有者(owner)和/或所属组(group)。通常需要 root 权限
- 修改文件所有者后, 原所有者(如果有)将失去对该文件的控制。
- 普通用户不能将文件所有者改为其他用户, 但可以更改自己文件的组(前提是自己是该组成员)。
- 递归修改时需谨慎, 避免误改系统文件

```bash
chown [选项] 所有者[:组] 文件...

# 常用参数
-R						# 递归修改目录及其内部所有内容。
-v						# 显示详细处理信息。
-c						# 仅显示更改的部分(类似 -v, 但只输出实际更改的)。
--reference=参考文件	# 将文件的所有者和组设置为与参考文件相同。

# 示例
sudo chown alice file.txt                		# 将文件所有者改为 alice
sudo chown :staff file.txt                		# 将所属组改为 staff(等价 chgrp staff file.txt)
sudo chown alice:staff file.txt           		# 同时改所有者和组
sudo chown alice: file.txt                		# 所有者改为 alice, 组改为 alice 的默认组
sudo chown -R alice:staff /home/alice     		# 递归修改目录所有权
sudo chown --reference=template.txt target.txt  # 将 target.txt 的所有权设为与 template.txt 相同
```

- 四种情况
  - `所有者`: 仅更改所有者。
  - `所有者:`: 将所有者更改为指定用户, 并将组更改为该用户的默认组
  - `所有者:组`: 同时更改所有者和所属组。
  - `:组`: 仅更改所属组(等价于 chgrp)。



## 4.10 `chgrp` - 更改文件所属组

- `chgrp`(change group)仅修改文件或目录的所属组。普通用户可以更改自己拥有的文件的组, 但只能改为自己所属的组

- 如果文件所有者不是当前用户, 需要 root 权限才能更改组。
- 更改组后, 该组的成员将获得相应的文件访问权限(如果权限允许)

```bash
chgrp [选项] 组 文件...

# 常用选项
-R						# 递归修改目录及其内部所有内容。
-v						# 显示详细处理信息。
-c						# 仅显示更改的部分(类似 -v, 但只输出实际更改的)。
--reference=参考文件	# 将文件的所有者和组设置为与参考文件相同。

# 示例
chgrp staff file.txt                # 将文件所属组改为 staff
sudo chgrp -R developers /project    # 递归修改目录及其内容的组
chgrp --reference=ref.txt target.txt # 将 target.txt 的组设为与 ref.txt 相同
```



# 5. 关机、注销和登录

## 5.1 `shutdown` - 优雅地关闭或重启系统

- `shutdown` 是最推荐的关机/重启命令, 因为它会**通知所有登录用户**、**正确终止进程**, 并可指定延迟时间

```bash
shutdown [选项] [时间] [警告消息]

# 常用选项
-h					# 关机(halt 或 poweroff)
-r					# 重启(reboot)
-c					# 取消正在进行的关机操作
-k					# 仅发送警告消息, 并不真正关机(演练)
-P					# 关机时切断电源(默认行为)
-H					# 关机时仅停止系统, 不切断电源(halt)

# 时间格式
now				# 立即执行。
+m				# m 分钟后执行(如 +5 表示 5 分钟后)。
hh:mm			# 指定绝对时间(如 23:59)

# 示例
sudo shutdown -h now				# 立即关机
sudo shutdown -r now				# 立即重启
sudo shutdown -r +5 "系统将在5分钟后重启, 请保存工作"		# 5 分钟后重启, 并发送自定义消息
sudo shutdown -c					# 取消已计划的关机
sudo shutdown -h 23:00				# 在 23:00 关机
```



## 5.2 `halt` - 停止系统

- `halt` 命令用于**停止系统**, 但通常**不自动切断电源**(除非指定选项)。它会使系统进入 halt 状态, CPU 停止工作, 但电源可能仍保持

```bash
halt [选项]

# 常用选项
-p				# 停止系统并切断电源(相当于 poweroff)
-f				# 强制关机(不调用 shutdown, 跳过正常流程)
-w				# 仅写 wtmp 日志, 不真正关机(用于测试)

# 示例
sudo halt			# 停止系统(可能保留电源)
sudo halt -p		# 停止并切断电源
sudo halt -f			# 强制停止(不推荐, 可能损坏数据)
```

> **注意**: 在现代 systemd 系统中, `halt` 通常被链接到 `systemctl halt`, 行为可能有所变化(默认可能切断电源)



## 5.3 `poweroff` - 关闭系统并切断电源

- `poweroff` 与 `halt -p` 类似, 会停止系统并切断电源, 使机器彻底断电。

```bash
poweroff [选项]

# 常用选项
-f				# 强制关机, 不调用 shutdown
-w				# 仅写 wtmp 日志, 不真正关机

# 示例
sudo poweroff				# 正常关机并断电
sudo poweroff -f			# 强制断电(危险, 慎用)
```



## 5.4 `reboot` - 重启系统

- `reboot` 用于重新启动系统。同样, 在现代系统上它通常链接到 `systemctl reboot`

```bash
reboot [选项]

# 常用选项
-f					# 强制重启, 不调用 shutdown
-w					# 仅写 wtmp 日志, 不真正重启

# 示例
sudo reboot				# 正常重启
sudo reboot -f			# 强制重启(危险, 可能损坏数据)
```



## 5.5 `logout` - 注销当前登录会话

### 5.5.1 注销操作

- `logout` 用于**退出当前登录的 Shell**, 通常从交互式登录 Shell 中执行(如通过 `ssh` 登录后的会话)。如果当前是登录 Shell, `logout` 会结束该会话；如果不是, 它会报错。在非登录 Shell(如打开的新终端窗口)中, 通常使用 `exit` 退出

```bash
logout

# 示例
logout			# 从远程 SSH 会话中注销
exit			# 在普通终端窗口(非登录 Shell)中, 使用 exit
```

> `logout` 只对登录 Shell 有效, 而 `exit` 可用于任何 Shell(包括子 Shell)。在桌面环境中打开终端, 通常不是登录 Shell, 所以应使用 `exit`



### 5.5.2 注销配置

- 退出（注销）会话时，系统会尝试加载并执行 `~/.bash_logout` 文件

- 触发条件

  - **必须是交互式登录 Shell：** 只有当你通过 SSH 登录、在 TTY 终端登录，或者手动执行 `bash --login` 进入的会话，在退出时才会读取该文件。

  - **文件必须存在且可读：** 如果你的家目录下没有这个文件，Bash 会直接退出而不报错。

  - **正常的退出方式：** 使用 `exit` 命令、`logout` 命令或按下 `Ctrl+D` 都会触发。

- 执行顺序与路径, 当 Bash 进程准备结束时，它会按照以下顺序寻找注销脚本：

  - **`/etc/bash.bash_logout`**（如果存在，这是系统级的全局注销脚本）。

  - **`~/.bash_logout`**（用户个人的注销脚本）。

> **注意：** 并不是所有的发行版都预装了 `/etc/bash.bash_logout`，但 `~/.bash_logout` 在大多数发行版（如 Ubuntu, Debian）的默认用户目录（`/etc/skel`）中都是自带的。

- 常见用途, `~/.bash_logout` 通常用于执行“善后”工作，保持系统整洁：

  - **清理临时文件：** 删除本次会话产生的临时数据。
  - **清理历史命令**: 保护隐私。

  - **清屏（Security）：** 为了安全，退出后自动清空终端屏幕内容，防止下一个使用物理终端的人看到敏感信息。

- 如果你发现 `~/.bash_logout` 没有运行，通常是以下原因：

  - **图形界面终端：** 很多 Linux 发行版的桌面终端（如 GNOME Terminal, Konsole）默认开启的是 **Non-login Shell**。这意味着它们只读取 `.bashrc` 而不读取 `.bash_profile` 或 `.bash_logout`。
  - *解决方法：* 在终端设置中勾选“Run command as a login shell”。

  - **非正常关闭：** 直接点击 X 掉窗口、断电或系统崩溃，Bash 进程被强制杀死（SIGKILL），此时不会执行注销脚本。

- 示例

```bash
# ~/.bash_logout: 当交互式登录 Shell（login shell）退出时，由 bash(1) 执行。

# 场景：当用户离开控制台（Console）时清空屏幕，以增强隐私保护。

# $SHLVL 记录了 Shell 的嵌套层级。
# 只有当 SHLVL 等于 1 时（即退出最外层的登录会话），才执行清理工作。
# 如果你在 shell 里又输入了 bash 开启了一个子 shell，此时 $SHLVL 会变成 2
# 这样可以避免在退出子 Shell（如在终端里手动输入 bash 开启的层级）时误删屏幕内容。
if [ "$SHLVL" = 1 ]; then
    
    # [ -x /usr/bin/clear_console ]：检查 clear_console 程序是否存在且具有可执行权限。
    # &&：如果前面的检查通过，则执行后面的命令。
    # -q：以静默模式运行，彻底重置虚拟终端并清除回滚缓冲区。
    [ -x /usr/bin/clear_console ] && /usr/bin/clear_console -q
    
fi
```



## 5.6 与 systemd 的集成

- 在现代 Linux 发行版(使用 systemd)中, `shutdown`、`halt`、`poweroff`、`reboot` 通常是 systemctl 的符号链接或兼容包装。你也可以直接使用 `systemctl` 命令: 

| 任务       | systemctl 命令           |
| :--------- | :----------------------- |
| 关机并断电 | `systemctl poweroff`     |
| 重启       | `systemctl reboot`       |
| 暂停(halt) | `systemctl halt`         |
| 挂起到内存 | `systemctl suspend`      |
| 挂起到磁盘 | `systemctl hibernate`    |
| 混合休眠   | `systemctl hybrid-sleep` |



## 5.7 终端登录

### 5.7.1 `/etc/issue`: 本地终端的“门面”

这个文件主要用于你在物理机(或者虚拟机控制台)直接操作时看到的欢迎信息。

- **用法: ** 直接使用文本编辑器(如 `nvim` 或 `nano`)修改。

- **特色功能: ** 支持转义序列(Escape Sequences)来动态显示系统信息。

- **常用转义符: **

  - `\n`: 显示主机名
  - `\r`: 显示内核版本
  - `\m`: 显示硬件架构(如 x86_64)
  - `\d`: 显示当前日期

  ```bash
  # 示例
  # 效果: 当你坐在电脑前看到登录提示时, 它会显示: Welcome to my-server (x86_64)...
  Welcome to \n (\m)
  Kernel \r on \t
  ```



### 5.7.2 `/etc/issue.net`: 远程登录的“警示牌”

它专门为 SSH 或 Telnet 等网络登录设计。由于安全原因, 它默认通常是不开启的。

- **用法: **
  1. 编辑 `/etc/issue.net` 写入欢迎词(注意: **不支持** `/etc/issue` 里的那些 `\n` 转义符, 只能用纯文本)。
  2. **关键步骤: ** 修改 SSH 配置文件 `/etc/ssh/sshd_config`。
  3. 找到 `#Banner none`, 修改为 `Banner /etc/issue.net`。
  4. 重启服务: `sudo systemctl restart ssh`。
- **典型用途: ** 很多公司用它来展示“法律警告”, 告知未授权用户禁止访问。



### 5.7.3 `/etc/motd`: 登录后的“每日简报”

`motd` (Message Of The Day) 是在用户**成功输入密码**并进入 Shell 之后显示的内容。

- **用法: **
  - **静态用法: ** 直接在 `/etc/motd` 文件中写入文字。
  - **动态用法(推荐): ** 在 Ubuntu 等系统中, 不要直接改文件, 而是去 `/etc/update-motd.d/` 目录下创建脚本。
- **配置动态脚本: **
  1. 进入 `/etc/update-motd.d/`。
  2. 创建一个以数字开头的脚本, 例如 `99-custom`。
  3. 写入你想显示的内容(比如调用 `uptime` 或 `df -h`)。
  4. 赋予执行权限: `sudo chmod +x 99-custom`。
- **效果: ** 每次你 SSH 登录成功后, 系统会自动汇总这些脚本的输出并展示给你。



### 5.7.4 总结对比

| **配置文件**         | **修改位置**       | **常用命令**            | **生效前提**    |
| -------------------- | ------------------ | ----------------------- | --------------- |
| **`/etc/issue`**     | 文件本身           | `nvim /etc/issue`       | 直接保存生效    |
| **`/etc/issue.net`** | 文件 + sshd_config | `Banner /etc/issue.net` | 需重启 SSH 服务 |
| **`/etc/motd`**      | 文件或脚本目录     | `/etc/update-motd.d/`   | 成功登录后显示  |



# 6. 运行等级

- Linux的运行级别(Runlevel)定义的是系统启动后的不同“状态”或“模式”。每个级别会启动或关闭一组特定的系统服务, 从而实现不同的功能, 比如是进入命令行还是图形界面。你可以把它理解为Windows系统的安全模式、带网络连接的安全模式等不同启动选项
-  Linux 系统中, “运行等级”(Runlevels)是传统 **SysVinit** 系统的核心概念, 而现代系统(如你常用的 Ubuntu)已经全面转向了 **systemd** 的 “目标”(Targets)



## 6.1 (Runlevels) - 传统模式

- 传统的 **SysVinit** 系统有7个运行级别

| 运行级别 | 含义与作用                                       | 说明                                                         |
| :------- | :----------------------------------------------- | :----------------------------------------------------------- |
| 0        | **关机 (Halt)**                                  | 关闭系统。绝对不能把此级别设为系统默认。                     |
| 1        | **单用户模式 (Single-user mode)**                | 主要用于系统维护和修复, 如找回root密码。此模式不启动网络, 只有root权限。 |
| 2        | **多用户模式 (Multi-user mode without network)** | 多用户模式, 但不支持网络(如NFS服务)。在一些系统中与级别3相同。 |
| 3        | **完全多用户模式 (Full multi-user mode)**        | 标准的命令行界面, 支持完整的网络服务。这是许多服务器默认的运行级别。 |
| 4        | **未使用/保留 (Not used/User-definable)**        | 系统保留, 通常不使用, 可留给用户自定义。                     |
| 5        | **图形界面模式 (Multi-user mode with GUI)**      | 多用户模式并进入X11图形界面。这是大多数桌面版Linux的默认级别。 |
| 6        | **重启 (Reboot)**                                | 重启系统。同样不能设为默认级别                               |

```bash
# 使用 runlevel 命令。它会显示两个数字, 第一个是上一次的运行级别, 第二个是当前的级别。
# 如果显示 N 5, 表示没有上一次的运行级别, 当前是级别5
# 或者使用 who -r 命令也能查看
runlevel


# 切换运行级别: 使用 `init` 命令后跟级别数字。这通常需要 `root` 权限
# 这个命令实际上是向 init 进程(PID 1)发送一个切换信号, 让其调整系统状态
sudo init 3						# 切换到命令行模式
sudo init 5						# 切换到图形界面模式
sudo init 6						# 重启系统

# 设置默认运行级别
# 修改 initdefault 行, sudo vi /etc/inittab
# 在文件中找到类似下面的一行(通常在文件开头几行)
# 默认运行级别设置格式为 id:runlevel:action:process
# 将 3 改为 5: 开机进入图形界面 (X11/GUI)。
# 将 5 改为 3: 开机进入完全多用户命令行模式 (Multi-user Console)
id:3:initdefault:

# 危险警告
# 在 /etc/inittab 中, 绝对不能将数字设置为 0 或 6
# 错误示范: 会导致系统无法正常启动或陷入无限重启
id:0:initdefault:  <-- 这种设置会导致开机立刻关机
id:6:initdefault:  <-- 这种设置会导致开机立刻重启
```



## 6.2 (Systemd) - 现代系统

- 现代 Linux 使用 `systemd` 替代了运行等级, 改用 `.target` 文件来定义

| **传统运行等级** | **systemd 目标 (Target)** | **备注**         |
| ---------------- | ------------------------- | ---------------- |
| Runlevel 0       | `poweroff.target`         | 关机             |
| Runlevel 1       | `rescue.target`           | 救援模式         |
| Runlevel 3       | `multi-user.target`       | 字符界面(最常用) |
| Runlevel 5       | `graphical.target`        | 图形界面         |
| Runlevel 6       | `reboot.target`           | 重启             |

```bash
# 查看当前默认目标(即默认运行级别)
systemctl get-default

# 立即切换当前目标
sudo systemctl isolate multi-user.target					# 立即切换到命令行模式
sudo systemctl isolate graphical.target						# 立即切换到图形界面模式

# 设置默认目标
sudo systemctl set-default multi-user.target				# 设置默认进入命令行模式
sudo systemctl set-default graphical.target					# 设置默认进入图形界面模式
```
