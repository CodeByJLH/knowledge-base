# 第五章: 权限管理、所有权与安全加固

---

## 目录

1. [用户身份识别与会话查询](#1-用户身份识别与会话查询)
2. [权限模型底层原理](#2-权限模型底层原理)
3. [身份与所有权管理](#3-身份与所有权管理)
4. [特殊权限位](#4-特殊权限位)
5. [进阶访问控制](#5-进阶访问控制)
6. [系统安全配置文件与审计](#6-系统安全配置文件与审计)
7. [多维度对比表格](#7-多维度对比表格)
8. [附录: 本章技术溯源归纳](#8-附录-本章技术溯源归纳)

---

## 1. 用户身份识别与会话查询

### 1.1 底层原理: 身份数据从哪里来?

Linux 内核为每个进程维护一组凭证 (Credential) 结构体, 定义于内核源码 `include/linux/cred.h`。
用户空间工具通过以下两种方式读取身份信息:

| 数据来源 | 工具示例 | 说明 |
|---|---|---|
| `getuid()` / `getgid()` 系统调用 (System Call) | `id`, `whoami` | 直接读取当前进程的 UID/GID 凭证结构 |
| `/var/run/utmp` 二进制文件 | `who`, `w`, `users` | 记录已登录用户的会话 (Session) 快照 |
| `/proc/self/status` | 调试工具 | 内核通过 procfs 暴露进程凭证 |

### 1.2 `id` — 完整身份核验

`id` 通过 `getuid()`, `getgid()`, `getgroups()` 等系统调用获取当前进程或指定用户的 UID/GID 信息。

```bash
# 语法: id [选项] [用户名]

# --- 基础用法 ---

id
# 输出示例: uid=1000(alice) gid=1000(alice) groups=1000(alice),27(sudo),1001(docker)
# uid  : 实际用户 ID (Real UID, RUID) — 登录时分配, 代表"你是谁"
# gid  : 主组 ID (Primary GID) — 新建文件时默认归属的组
# groups: 补充组 (Supplementary Groups) — 该用户所属的全部组列表

id root
# 查询指定用户 root 的身份信息, 底层读取 /etc/passwd 和 /etc/group

# --- 选项参数 ---

id -u               # 仅输出 UID 数字, 常用于脚本判断: if [ $(id -u) -eq 0 ]; then ...
id -u alice         # 输出指定用户 alice 的 UID

id -g               # 仅输出主 GID 数字
id -G               # 输出所有组的 GID 数字列表 (空格分隔)
id -n -u            # -n: 输出名称而非数字; 与 -u/-g/-G 配合使用
id -n -G alice      # 输出 alice 所属所有组的名称

id -r -u            # -r: 输出实际 ID (Real ID) 而非有效 ID (Effective ID)
                    # 在 SUID 程序中, RUID != EUID, 此参数可区分两者

id -Z               # -Z: 输出 SELinux 安全上下文 (Security Context)
                    # 示例输出: unconfined_u:unconfined_r:unconfined_t:s0-s0:c0.c1023
                    # 格式: user:role:type:sensitivity:categories
```

### 深度思考: RUID vs EUID vs SUID (Saved UID)

Linux 内核为每个进程维护三种用户 ID, 这是理解 `sudo`, `su`, SUID 程序的基础:

| ID 类型 | 全称 | 含义 | 变化时机 |
|---|---|---|---|
| **RUID** | Real User ID (实际用户 ID) | "你实际是谁" — 登录时由 `login` 设置 | `setuid()` 仅 root 可修改 |
| **EUID** | Effective User ID (有效用户 ID) | "内核用哪个 ID 做权限校验" | 执行 SUID 程序时变为文件所有者 UID |
| **SUID** | Saved Set-User-ID (保存的用户 ID) | EUID 的历史备份, 允许进程在特权/非特权间切换 | `execve()` 时由内核保存 |

```bash
# 查看当前进程的三种 UID:
cat /proc/self/status | grep -E "^[RUSE][Ue]?[Ia]?[Dl]?[0-9]?:"
# 关键行示例:
# Uid: 1000  1000  1000  1000   (RUID EUID SUID FSUID)
# Gid: 1000  1000  1000  1000   (RGID EGID SGID FSGID)

# 当普通用户执行 /usr/bin/passwd (SUID root 程序) 时:
# RUID=1000 (alice), EUID=0 (root), SUID=0
# 内核用 EUID=0 校验权限, 允许写 /etc/shadow
```

### 1.3 `whoami` — 极简有效用户查询

```bash
# 语法: whoami

whoami
# 输出: alice
# 原理: 等价于 id -un, 返回 EUID 对应的用户名
# 注意: 在 SUID 程序内执行 whoami 会返回文件所有者名, 而非调用者名
```

### 1.4 `logname` — 查询登录原始用户名

```bash
# 语法: logname

logname
# 原理: 读取 /var/run/utmp 中的登录记录, 或环境变量 $LOGNAME
# 与 whoami 的区别: sudo su - root 后, whoami=root, logname=alice (原始登录用户不变)
# 这在审计场景下至关重要: logname 追踪的是"谁登录的", 而非"当前是谁"
```

### 1.5 `groups` — 组成员查询

```bash
# 语法: groups [用户名...]

groups                  # 输出当前用户所属组名列表
groups alice bob        # 同时查询多个用户的组成员关系
# 输出示例: alice : alice sudo docker
```

### 1.6 `who` — 会话详情查询

`who` 解析 `/var/run/utmp` (或 `/var/log/wtmp`) 二进制数据库, 显示当前登录会话。

```bash
# 语法: who [选项] [文件]

who                     # 列出当前已登录用户: 用户名, 终端, 登录时间, 来源 IP
who -a                  # -a: 等价于 -b -d -l -p -r -t -T -u, 显示所有可用信息
who -b                  # -b: 显示系统最后一次启动 (boot) 时间
who -r                  # -r: 显示当前运行级别 (run-level)
who -T                  # -T: 显示终端的可写状态 (+可写, -不可写, ?不确定)
who -u                  # -u: 显示空闲时间 (idle time) 和进程 ID (PID)
who -H                  # -H: 显示列标题
who -q                  # -q: 仅输出用户名和登录数量 (quick 模式)
who am i                # 显示当前终端的登录信息 (等价于 who -m)
who /var/log/wtmp       # 从历史日志文件读取, 查询历史登录记录
```

### 1.7 `users` — 极简登录用户列表

```bash
# 语法: users [文件]

users                   # 输出所有当前登录用户名 (空格分隔, 含重复登录)
# 原理: 同样读取 /var/run/utmp
```

### 1.8 `w` — 登录用户与系统负载综合视图

```bash
# 语法: w [选项] [用户名]

w
# 输出示例:
#  13:45:01 up 5 days, 3:12, 2 users, load average: 0.15, 0.22, 0.18
# USER     TTY      FROM             LOGIN@   IDLE JCPU   PCPU WHAT
# alice    pts/0    192.168.1.10     10:00    2:10  0.05s  0.02s bash
# bob      pts/1    192.168.1.20     11:30    0.00s 0.10s  0.01s w
#
# 字段说明:
# TTY   : 终端设备文件名
# FROM  : 来源主机名或 IP
# LOGIN@: 登录时间
# IDLE  : 该终端最后活动后的空闲时长
# JCPU  : 该终端上所有进程消耗的 CPU 时间总和
# PCPU  : 当前进程 (WHAT 列) 消耗的 CPU 时间

w -h                    # -h: 不显示标题行 (useful for scripting)
w -s                    # -s: 短格式输出, 省略 JCPU 和 FROM 列
w -f                    # -f: 切换是否显示 FROM 字段
w alice                 # 只显示用户 alice 的会话信息
w -i                    # -i: 显示 IP 地址而非主机名
```

---

## 2. 权限模型底层原理

### 2.1 UGO 模型与位掩码 (Bitmask) 存储

Linux 文件权限存储在 **索引节点 (Inode)** 中, 使用 16 位整数表示:

```
Bit 15-12: 文件类型 (File Type)  — 4 bits
Bit 11:    SUID
Bit 10:    SGID
Bit  9:    Sticky Bit
Bit  8-6:  所有者权限 (User)      — rwx
Bit  5-3:  所属组权限 (Group)     — rwx
Bit  2-0:  其他用户权限 (Others)  — rwx
```

```bash
# 通过 stat 查看 inode 中存储的原始权限值:
stat /etc/passwd
# 关键输出:
# File: /etc/passwd
# Access: (0644/-rw-r--r--)  Uid: (0/root)  Gid: (0/root)
# 0644 即八进制权限值, 对应二进制: 110 100 100

# 八进制权限 (Octal Permission) 与符号法 (Symbolic Notation) 对照:
# rwx = 4+2+1 = 7
# rw- = 4+2+0 = 6
# r-x = 4+0+1 = 5
# r-- = 4+0+0 = 4
# --- = 0+0+0 = 0
```

### 2.2 内核权限校验流 (Kernel Permission Check Flow)

当进程尝试访问文件时, 内核 VFS (Virtual File System) 层按以下**严格顺序**执行校验, 一旦匹配立即停止:

```
进程发起文件操作 (read/write/exec)
         │
         ▼
┌─────────────────────────────────────────┐
│ Step 1: 进程 EUID == 0 (root)?          │
│         是 → 跳过所有权限检查, 直接允许  │
│         (少数例外: exec 需要至少一个 x 位)│
└─────────────────────────────────────────┘
         │ 否
         ▼
┌─────────────────────────────────────────┐
│ Step 2: 进程 EUID == 文件 UID?          │
│         是 → 使用 User (所有者) 权限位   │
│         校验通过则允许, 失败则拒绝       │
│         (不继续检查 Group/Others)        │
└─────────────────────────────────────────┘
         │ 否
         ▼
┌─────────────────────────────────────────┐
│ Step 3: 进程 EGID 或任一补充组          │
│         == 文件 GID?                    │
│         是 → 使用 Group 权限位校验      │
└─────────────────────────────────────────┘
         │ 否
         ▼
┌─────────────────────────────────────────┐
│ Step 4: 使用 Others 权限位校验          │
└─────────────────────────────────────────┘
```

**关键陷阱**: 若文件所有者的权限位比 Others 更严格 (如 `---rwxrwx`), 所有者反而无法访问自己的文件, 因为内核在匹配 Step 2 后立即停止, 不回退到 Others 检查。

```bash
# 演示上述陷阱:
touch /tmp/trap_demo
chmod 066 /tmp/trap_demo   # 所有者无权限, 组和其他用户有 rw 权限
ls -l /tmp/trap_demo       # 输出: ----rw-rw- 1 alice alice ...
cat /tmp/trap_demo          # 若以 alice (所有者) 身份执行: Permission denied
                            # 内核匹配 EUID==UID, 应用 --- 规则, 直接拒绝
```

### 2.3 `umask` — 默认权限掩码

`umask` (User File Creation Mask) 定义了新建文件/目录时**从最大权限中减去**的位掩码。

**计算公式**:

$$\text{实际权限} = \text{最大权限} \;\&\; \sim\text{umask}$$

| 对象 | 最大权限 | umask 022 | 实际权限 |
|---|---|---|---|
| 文件 (File) | 666 (`rw-rw-rw-`) | 022 | 644 (`rw-r--r--`) |
| 目录 (Directory) | 777 (`rwxrwxrwx`) | 022 | 755 (`rwxr-xr--`) |

**原因**: 文件最大权限为 666 而非 777 — 内核在 `open()` 系统调用中强制清除可执行位 (x), 防止新建文本文件意外具备执行权限。

```bash
# 查看当前 umask 值:
umask                   # 输出八进制掩码, 如: 0022
umask -S                # -S: 输出符号格式, 如: u=rwx,g=rx,o=rx (表示保留的权限)

# 临时修改 umask (仅当前 shell 会话有效):
umask 027               # 新文件: 640 (rw-r-----), 新目录: 750 (rwxr-x---)
                        # 27 的含义: 组屏蔽 2(w), 其他用户屏蔽 7(rwx)

# 验证效果:
umask 027
touch newfile.txt && mkdir newdir
ls -ld newfile.txt newdir
# newfile.txt: -rw-r----- (644 & ~027 = 640)
# newdir:      drwxr-x--- (777 & ~027 = 750)

# 永久修改 umask (全系统默认值):
# /etc/profile 或 /etc/bashrc (bash 用户) 中添加: umask 027
# /etc/login.defs 中的 UMASK 参数控制登录时的初始 umask

# 查看 /etc/login.defs 中的默认值:
grep UMASK /etc/login.defs
```

---

## 3. 身份与所有权管理

### 3.1 用户管理

#### `useradd` — 创建用户

```bash
# 语法: useradd [选项] <用户名>

useradd alice
# 默认行为: 读取 /etc/default/useradd 和 /etc/login.defs 中的配置
# 创建: /etc/passwd 条目, /etc/shadow 条目, 主组 alice, 家目录 /home/alice

useradd -u 1500 alice           # -u: 指定 UID (User ID), 必须唯一
useradd -g staff alice          # -g: 指定主组 (Primary Group), 可用组名或 GID
useradd -G sudo,docker alice    # -G: 指定补充组 (Supplementary Groups), 逗号分隔
useradd -s /bin/bash alice      # -s: 指定登录 Shell (Login Shell)
useradd -d /data/alice alice    # -d: 指定家目录 (Home Directory) 路径
useradd -m alice                # -m: 创建家目录 (若 /etc/default/useradd 中 CREATE_HOME=no 时需显式指定)
useradd -M alice                # -M: 不创建家目录
useradd -c "Alice Smith" alice  # -c: 设置 GECOS 注释字段 (通常是全名)
useradd -e 2026-12-31 alice     # -e: 设置账户过期日期 (YYYY-MM-DD), 写入 /etc/shadow 第 8 字段
useradd -f 30 alice             # -f: 密码过期后账户禁用的宽限天数, 写入 /etc/shadow 第 7 字段
useradd -r alice                # -r: 创建系统账户 (System Account), UID < 1000, 无家目录, 无密码
useradd -N alice                # -N: 不创建同名用户组, 使用 /etc/login.defs 中 USERGROUPS_ENAB=no 的默认组
useradd -U alice                # -U: 显式创建同名用户组 (默认行为)
useradd -k /etc/skel2 alice     # -k: 指定骨架目录 (Skeleton Directory), 替代默认 /etc/skel
useradd -D                      # -D: 显示 useradd 的当前默认配置
useradd -D -s /bin/zsh          # -D 与选项结合: 修改默认配置 (仅修改 /etc/default/useradd)
```

#### `usermod` — 修改用户属性

```bash
# 语法: usermod [选项] <用户名>

usermod -l newname alice        # -l: 重命名用户 (Login Name), 同步修改 /etc/passwd
usermod -u 1600 alice           # -u: 修改 UID, 加 -o 允许非唯一 UID
usermod -g staff alice          # -g: 修改主组
usermod -G sudo,docker alice    # -G: 覆盖 (Replace) 补充组列表
usermod -aG wheel alice         # -a: 追加 (Append) 模式, 必须与 -G 配合, 防止意外覆盖组成员关系
usermod -s /bin/zsh alice       # -s: 修改登录 Shell
usermod -d /newhome alice       # -d: 修改家目录路径 (不移动文件)
usermod -d /newhome -m alice    # -d -m: 修改并移动 (Move) 家目录内容
usermod -c "New Comment" alice  # -c: 修改 GECOS 注释
usermod -e 2027-06-01 alice     # -e: 修改账户过期日期
usermod -L alice                # -L: 锁定 (Lock) 账户, 在 /etc/shadow 密码字段前加 '!'
usermod -U alice                # -U: 解锁 (Unlock) 账户, 移除密码字段前的 '!'
usermod -p 'hashed_pw' alice    # -p: 直接设置已哈希的密码字符串 (不推荐, 密码暴露在进程列表)
```

#### `userdel` — 删除用户

```bash
# 语法: userdel [选项] <用户名>

userdel alice                   # 删除 /etc/passwd 和 /etc/shadow 条目, 保留家目录
userdel -r alice                # -r: 同时删除家目录 (/home/alice) 和邮件假脱机文件 (/var/mail/alice)
userdel -f alice                # -f: 强制删除, 即使用户当前已登录或文件正在使用中 (危险!)
userdel -Z alice                # -Z: 删除用户的 SELinux 用户映射
```

### 3.2 组管理

#### `groupadd` / `groupmod` / `groupdel`

```bash
# groupadd: 创建组
groupadd devteam                # 创建组 devteam, 自动分配 GID
groupadd -g 2000 devteam        # -g: 指定 GID
groupadd -r devteam             # -r: 创建系统组 (GID < 1000)
groupadd -f devteam             # -f: 若组已存在则正常退出 (不报错)

# groupmod: 修改组
groupmod -n newname devteam     # -n: 重命名组
groupmod -g 2001 devteam        # -g: 修改 GID, 注意已有文件的 GID 不会自动更新
groupmod -p 'hashed_pw' devteam # -p: 设置组密码 (极少使用)

# groupdel: 删除组
groupdel devteam                # 删除组; 若该组是某用户的主组则拒绝删除
```

#### `gpasswd` — 管理组成员与组密码

```bash
# 语法: gpasswd [选项] <组名>

gpasswd devteam                 # 为 devteam 设置组密码 (允许 newgrp 切换时使用)
gpasswd -a alice devteam        # -a: 将 alice 添加 (Add) 到 devteam
gpasswd -d alice devteam        # -d: 将 alice 从 devteam 中移除 (Delete)
gpasswd -A alice devteam        # -A: 设置 alice 为 devteam 的管理员 (Administrator)
gpasswd -M alice,bob devteam    # -M: 覆盖式设置组成员列表
gpasswd -r devteam              # -r: 移除组密码
gpasswd -R devteam              # -R: 限制 (Restrict) 访问, 只有组成员可用 newgrp 切换
```

### 3.3 密码管理

#### `passwd` — 修改密码

```bash
# 语法: passwd [选项] [用户名]

passwd                          # 修改当前用户密码
passwd alice                    # root 修改 alice 的密码
passwd -l alice                 # -l: 锁定账户 (Lock), 同 usermod -L
passwd -u alice                 # -u: 解锁账户 (Unlock)
passwd -d alice                 # -d: 删除密码, 允许无密码登录 (极度危险!)
passwd -e alice                 # -e: 强制 (Expire) 密码立即过期, 下次登录强制修改
passwd -n 7 alice               # -n: 设置密码最短使用天数 (Minimum days)
passwd -x 90 alice              # -x: 设置密码最长使用天数 (Maximum days)
passwd -w 14 alice              # -w: 设置密码过期前警告天数 (Warning days)
passwd -i 30 alice              # -i: 密码过期后账户禁用的宽限天数 (Inactive days)
passwd -S alice                 # -S: 显示账户密码状态 (Status)
# 输出示例: alice P 2025-01-01 7 90 14 30
# 字段: 用户名 状态(P=有密码,L=锁定,NP=无密码) 最后修改日 最短天数 最长天数 警告天数 宽限天数
```

#### `chage` — 密码时效精细控制

`chage` 直接读写 `/etc/shadow` 的时效字段 (第 4-8 字段)。

```bash
# 语法: chage [选项] <用户名>

chage -l alice                  # -l: 列出 (List) alice 的密码时效信息

chage -m 7 alice                # -m: 最短使用天数 (Minimum), 写入 shadow 第 4 字段
chage -M 90 alice               # -M: 最长使用天数 (Maximum), 写入 shadow 第 5 字段
chage -W 14 alice               # -W: 过期前警告天数 (Warning), 写入 shadow 第 6 字段
chage -I 30 alice               # -I: 过期后宽限天数 (Inactive), 写入 shadow 第 7 字段
chage -E 2026-12-31 alice       # -E: 账户绝对过期日期 (Expiration), 写入 shadow 第 8 字段
chage -E -1 alice               # -E -1: 移除过期日期限制 (账户永不过期)
chage -d 0 alice                # -d: 将最后修改日设为 epoch 0, 强制下次登录修改密码
chage -d $(date +%Y-%m-%d) alice # -d: 将最后修改日更新为今天 (重置倒计时)

# 交互式模式 (逐字段询问):
chage alice
```

### 3.4 所有权操作

#### `chown` — 修改所有者和所属组

```bash
# 语法: chown [选项] [所有者][:[组]] <文件...>

chown alice file.txt            # 修改所有者为 alice, 组不变
chown alice:staff file.txt      # 同时修改所有者和所属组
chown :staff file.txt           # 仅修改所属组 (等价于 chgrp staff)
chown alice: file.txt           # 修改所有者为 alice, 组改为 alice 的主组

chown -R alice:staff /data/     # -R: 递归 (Recursive) 修改目录树下所有文件和子目录

# --reference: 参照另一文件的所有权 (常用于修复权限)
chown --reference=/etc/passwd /tmp/newfile
# 将 /tmp/newfile 的所有者/组设置成与 /etc/passwd 相同

# --from: 仅修改匹配特定所有者/组的文件 (原子性过滤)
chown --from=olduser:oldgroup newuser:newgroup file.txt
# 只有当 file.txt 当前所有者是 olduser 且所属组是 oldgroup 时才修改
chown --from=olduser newuser file.txt
# 只过滤所有者, 不过滤组

chown -h alice symlink.txt      # -h: 修改符号链接 (Symlink) 本身的所有者, 而非目标文件
chown --no-dereference alice sl # 同 -h

chown -v alice file.txt         # -v: 详细 (Verbose) 输出每个被修改的文件
chown -c alice file.txt         # -c: 仅在发生变更时输出 (Change only)
```

#### `chgrp` — 修改所属组

```bash
# 语法: chgrp [选项] <组> <文件...>

chgrp staff file.txt            # 修改所属组为 staff
chgrp -R staff /project/        # -R: 递归修改
chgrp --reference=/etc/group /tmp/file  # 参照文件设置所属组
chgrp -h staff symlink          # -h: 修改符号链接本身的组
```

#### `chmod` — 修改权限位

```bash
# 语法: chmod [选项] <模式> <文件...>

# --- 八进制模式 (Octal Mode) ---
chmod 755 script.sh             # rwxr-xr-x: 所有者全权, 组和其他只读+执行
chmod 644 config.txt            # rw-r--r--: 所有者读写, 其他只读
chmod 600 private.key           # rw-------: 仅所有者读写, 常用于私钥文件
chmod 1777 /tmp/shared/         # 1xxx: 设置 Sticky Bit, 同时 rwxrwxrwx

# --- 符号模式 (Symbolic Mode) ---
# 操作符: + (添加), - (移除), = (精确设置)
# 目标:   u (user/owner), g (group), o (others), a (all)

chmod u+x script.sh             # 为所有者添加执行权限
chmod g-w file.txt              # 移除组的写权限
chmod o=r file.txt              # 将 others 权限精确设置为只读
chmod a+r file.txt              # 为所有人添加读权限
chmod u+x,g-w,o=r file.txt      # 多操作组合, 逗号分隔

chmod ug=rw,o= file.txt         # 所有者和组设为 rw, others 清零
chmod +x script.sh              # 等价于 a+x: 为所有人添加执行权限
chmod -x script.sh              # 移除所有人的执行权限

# --- 特殊权限位符号设置 ---
chmod u+s program               # 设置 SUID: 执行时以文件所有者身份运行
chmod g+s dir/                  # 设置 SGID: 目录下新建文件继承目录组
chmod +t /tmp/shared/           # 设置 Sticky Bit

# --- 参数选项 ---
chmod -R 755 /var/www/          # -R: 递归修改
chmod -v 644 file.txt           # -v: 详细输出变更信息
chmod -c 644 file.txt           # -c: 仅在发生变更时输出
chmod --reference=ref.txt target.txt  # 参照 ref.txt 的权限设置 target.txt
chmod -f 644 file.txt           # -f: 静默 (Force) 模式, 抑制错误信息
```

### 3.5 特权切换

#### `su` — 切换用户身份

```bash
# 语法: su [选项] [-] [用户名]

su                              # 切换到 root, 不加载 root 的环境变量 (Non-login shell)
su -                            # 切换到 root 并加载完整 root 环境 (Login shell, 推荐)
su alice                        # 切换到 alice (Non-login shell, 保留当前环境变量)
su - alice                      # 切换到 alice (Login shell, 加载 alice 的完整环境)

su -c "whoami" alice            # -c: 以 alice 身份执行单条命令后退出
su -s /bin/sh alice             # -s: 指定切换后使用的 Shell (覆盖 /etc/passwd 中的设置)
su -l alice                     # -l: 等价于 su - alice (Login shell)
su -m alice                     # -m: 不修改环境变量 (保持当前用户环境)
su -p alice                     # -p: 同 -m
```

#### `sudo` — 以其他身份执行单条命令

```bash
# 语法: sudo [选项] <命令>

sudo apt update                 # 以 root 身份执行 apt update
sudo -u alice ls /home/alice    # -u: 以指定用户 alice 身份执行
sudo -g staff touch /data/file  # -g: 以指定组身份执行

sudo -i                         # -i: 模拟完整 root 登录 (Login shell), 类似 su -
sudo -s                         # -s: 启动 root Shell (Non-login), 保留部分当前环境
sudo -l                         # -l: 列出当前用户被授权的命令
sudo -l -U alice                # -l -U: 列出 alice 被授权的命令 (需要 root)
sudo -v                         # -v: 刷新 sudo 凭证缓存 (延长 15 分钟免密窗口)
sudo -k                         # -k: 立即使 sudo 凭证缓存失效 (强制下次重新认证)
sudo -K                         # -K: 彻底移除凭证缓存文件
sudo -e /etc/hosts              # -e: 以安全方式编辑文件 (sudoedit 的等价形式)
sudo -b sleep 60                # -b: 在后台 (Background) 执行命令
sudo -H apt update              # -H: 将 HOME 环境变量设置为目标用户的家目录
sudo -E env | grep PATH         # -E: 保留 (Preserve) 调用者的环境变量 (需 sudoers 中 env_keep 配置)
sudo !!                         # !! 为 bash 历史替换, 以 sudo 重新执行上一条命令
```

#### `/etc/sudoers` 配置解析

```bash
# 查看 /etc/sudoers (只读, 必须通过 visudo 编辑):
# visudo 在保存前进行语法检查, 防止配置错误导致 sudo 失效

# --- 别名 (Alias) 系统 ---

# 主机别名 (Host_Alias)
Host_Alias  WEBSERVERS = web1, web2, 192.168.1.0/24

# 用户别名 (User_Alias)
User_Alias  ADMINS = alice, bob
User_Alias  DEVELOPERS = %devteam     # % 前缀表示组名

# 命令别名 (Cmnd_Alias)
Cmnd_Alias  NETWORKING = /sbin/ip, /sbin/ss, /usr/bin/netstat
Cmnd_Alias  SERVICES   = /usr/bin/systemctl start *, /usr/bin/systemctl stop *

# Runas 别名 (Runas_Alias): 允许以哪些用户身份执行
Runas_Alias DBUSERS = postgres, mysql

# --- 规则语法 ---
# 格式: 用户/组  主机=(Runas用户:Runas组)  [选项:] 命令

# alice 在所有主机上可以 root 身份执行所有命令 (不推荐)
alice   ALL=(ALL:ALL) ALL

# ADMINS 组成员可在 WEBSERVERS 上执行 NETWORKING 命令, 无需密码
ADMINS  WEBSERVERS=(root) NOPASSWD: NETWORKING

# bob 只能以 postgres 身份执行 psql
bob     ALL=(postgres) /usr/bin/psql

# 允许 %devteam 组成员以任意用户身份执行命令, 但禁止执行 shell
%devteam ALL=(ALL) ALL, !/bin/bash, !/bin/sh

# 禁止通过 sudo 提权到 root shell 的完整配置:
Cmnd_Alias SHELLS = /bin/bash, /bin/sh, /bin/zsh, /usr/bin/bash
ADMINS ALL=(ALL) ALL, !SHELLS

# --- Defaults 选项 ---
Defaults    env_reset                    # 重置环境变量
Defaults    secure_path="..."            # 限制 sudo 可执行文件的搜索路径
Defaults    logfile=/var/log/sudo.log    # 日志文件
Defaults    lecture=always               # 每次使用前显示安全提示
Defaults:alice !authenticate             # alice 无需认证即可 sudo (谨慎使用)
Defaults    passwd_timeout=2             # 输入密码超时时间 (分钟)
Defaults    timestamp_timeout=5          # 凭证缓存有效期 (分钟, 0=每次都验证)

# --- 包含外部文件 (推荐的模块化管理方式) ---
# /etc/sudoers.d/ 目录下的文件会被自动包含
# 文件名不能包含 '.' 或 '~'
@includedir /etc/sudoers.d
```

---

## 4. 特殊权限位

### 4.1 SUID (Set User ID) — 执行时提升身份

**机制**: 可执行文件设置 SUID 后, 进程的 EUID 在执行期间变为文件所有者的 UID, 而非调用者的 UID。

**核心案例**: `/usr/bin/passwd` 的 SUID 机制允许普通用户修改自己的密码 (需写入 `/etc/shadow`, 该文件属于 root)。

```bash
# SUID 在 ls -l 中的显示: s 替换 x 位 (所有者执行位)
ls -l /usr/bin/passwd
# -rwsr-xr-x 1 root root ... /usr/bin/passwd
#    ^ s 表示 SUID 已设置

# 设置 SUID:
chmod u+s /path/to/program       # 符号法
chmod 4755 /path/to/program      # 八进制法: 4xxx (最高位 4 = SUID)

# 移除 SUID:
chmod u-s /path/to/program
chmod 0755 /path/to/program

# SUID 在目录上无意义 (Linux 忽略目录的 SUID 位)

# 验证 SUID 效果 (追踪 EUID 变化):
# 编译一个测试程序: cat > /tmp/show_ids.c
# #include <stdio.h>
# #include <unistd.h>
# int main() { printf("RUID=%d EUID=%d\n", getuid(), geteuid()); return 0; }
# gcc -o /tmp/show_ids /tmp/show_ids.c
# sudo chown root:root /tmp/show_ids && sudo chmod 4755 /tmp/show_ids
# /tmp/show_ids  # 普通用户执行: RUID=1000 EUID=0
```

**安全风险**: 定期审计系统中的 SUID 文件是安全加固的必要步骤。

```bash
# 查找所有设置了 SUID 的文件:
find / -perm -4000 -type f -ls 2>/dev/null
# -perm -4000: 匹配 SUID 位被设置的文件 (-perm /4000 用于"至少匹配一位")
# -type f: 仅文件 (非目录、链接等)
# -ls: 等价于 ls -dils 格式输出, 显示完整属性
# 2>/dev/null: 忽略无权限访问目录的错误信息

# 建立基线并对比变更 (生产环境推荐实践):
find / -perm -4000 -type f -ls 2>/dev/null | sort > /root/suid_baseline.txt
# 定期执行并 diff 对比, 发现新增 SUID 文件
```

### 4.2 SGID (Set Group ID) — 组身份继承

**双重功能**:
1. **可执行文件上**: 执行时 EGID 变为文件所属组的 GID。
2. **目录上**: 目录内新建的文件和子目录自动继承该目录的所属组 (而非创建者的主组)。

```bash
# SGID 在 ls -l 中的显示:
ls -ld /usr/bin/write /var/project/
# -rwxr-sr-x 1 root tty ... /usr/bin/write       (可执行文件上的 SGID)
# drwxrwsr-x 2 root devteam ... /var/project/     (目录上的 SGID)
#       ^ s 在组执行位 (Group x 位)

# 设置 SGID:
chmod g+s /var/project/          # 目录上设置 SGID
chmod 2755 /var/project/         # 八进制法: 2xxx (最高位 2 = SGID)

# 演示目录 SGID 的组继承效果:
sudo groupadd devteam
sudo mkdir /var/project
sudo chown root:devteam /var/project
sudo chmod 2775 /var/project     # rwxrwsr-x + SGID

sudo usermod -aG devteam alice
sudo usermod -aG devteam bob

# alice 在 /var/project 下创建文件:
su - alice -c "touch /var/project/alice_file.txt"
ls -l /var/project/alice_file.txt
# -rw-rw-r-- 1 alice devteam ... alice_file.txt
#                    ^^^^^^^ 自动继承父目录的所属组 devteam, 而非 alice 的主组

# bob 也可以访问该文件 (因为属于 devteam 组)
su - bob -c "cat /var/project/alice_file.txt"  # 成功
```

### 4.3 Sticky Bit — 公共目录保护

**机制**: 设置在**目录**上时, 即使目录对所有人可写, 每个用户只能删除自己拥有的文件 (或 root 可删除任意文件)。

```bash
# 经典案例: /tmp 目录
ls -ld /tmp
# drwxrwxrwt 20 root root ... /tmp
#           ^ t 在 Others 执行位: Sticky Bit 已设置 (T = Sticky 但 others 无 x 权限)

# 设置 Sticky Bit:
chmod +t /shared/                # 符号法
chmod 1777 /shared/              # 八进制法: 1xxx (最高位 1 = Sticky)

# 演示 Sticky Bit 保护效果:
sudo mkdir /shared
sudo chmod 1777 /shared

su - alice -c "touch /shared/alice_file"
su - bob -c "rm /shared/alice_file"
# rm: cannot remove '/shared/alice_file': Operation not permitted
# bob 无法删除 alice 的文件, 即使目录权限是 777

su - root -c "rm /shared/alice_file"  # root 不受 Sticky Bit 限制

# 注意: Sticky Bit 在可执行文件上的历史含义 (将程序驻留内存) 在现代 Linux 内核中已被忽略
```

### 4.4 特殊权限位汇总

```bash
# 用 stat 一次性查看所有特殊位:
stat /usr/bin/passwd
# Access: (4755/-rwsr-xr-x)  <- 4xxx 表示 SUID

# 用八进制快速设置多个特殊位:
# 最高位: 4=SUID, 2=SGID, 1=Sticky, 可叠加
chmod 6755 file    # 4+2=6: 同时设置 SUID 和 SGID
chmod 7777 /tmp2   # 4+2+1=7: 三者全设 (极少使用)
chmod 3775 dir/    # 2+1=3: SGID + Sticky

# 显示为小写 s/t: 底层 x 位已设置
# 显示为大写 S/T: 底层 x 位未设置 (特殊位设置了但无执行权限, 通常是配置错误)
```

### 4.5 `chattr` / `lsattr` — 文件系统级属性保护

这些属性存储于文件系统 (ext4/xfs) 的 inode 扩展字段中, **即使是 root 也受到限制** (除非先移除属性)。

```bash
# 语法: chattr [+|-|=]<属性> <文件...>
# 语法: lsattr [选项] <文件...>

# --- 核心属性 ---

# i (Immutable, 不可变位): 文件不可被修改、删除、重命名、创建硬链接
sudo chattr +i /etc/resolv.conf  # 防止 DHCP 客户端覆盖 DNS 配置
echo "nameserver 1.1.1.1" >> /etc/resolv.conf
# bash: /etc/resolv.conf: Operation not permitted

sudo chattr -i /etc/resolv.conf  # 移除不可变保护后才能修改

# a (Append-only, 只增位): 文件只能追加写入, 不能覆盖或删除
# 常用于日志文件保护:
sudo chattr +a /var/log/audit.log
echo "new log" >> /var/log/audit.log  # 成功 (追加)
echo "overwrite" > /var/log/audit.log # 失败 (覆盖被拒绝)
sudo rm /var/log/audit.log            # 失败 (删除被拒绝)

# e (Extent-based, 范围属性): 文件使用 ext4 的 extent 映射存储 (ext4 默认, 通常自动设置)
# 这是一个状态标志, 不应手动修改

# s (Secure deletion, 安全删除): 删除时用零字节覆盖磁盘块
# (注意: 在现代 SSD/RAID 上效果不保证)
sudo chattr +s sensitive_file.txt

# u (Undeletable): 删除后数据保留在磁盘 (允许恢复)
sudo chattr +u important_data.bin

# c (Compressed): 内核自动压缩文件内容 (ext4 不支持, btrfs/zstd 支持)
# d (No dump): 使用 dump 备份工具时跳过该文件
# D (Synchronous directory updates): 目录修改同步写入磁盘
# S (Synchronous updates): 文件修改同步写入磁盘 (绕过 page cache)
# t (No tail-merging): 禁止尾部合并 (tail merging)
# T (Top of directory hierarchy): 标记为目录树顶端 (Orlov allocator 提示)

# --- 查看属性 ---
lsattr /etc/resolv.conf         # 显示单个文件属性
# 输出: ----i--------e-- /etc/resolv.conf

lsattr -R /etc/                 # -R: 递归列出目录下所有文件属性
lsattr -a /etc/                 # -a: 包含隐藏文件 (以 . 开头)
lsattr -d /etc/                 # -d: 显示目录本身的属性 (而非目录内容)
lsattr -v /etc/resolv.conf      # -v: 同时显示文件版本号 (version number)

# --- 安全检查: 查找设置了不可变属性的文件 (审计用) ---
lsattr -R / 2>/dev/null | grep "^....i"
# 过滤 i 位出现在第 5 个字符位置 (属性字符串的第 5 位对应 i 标志)
```

---

## 5. 进阶访问控制

### 5.1 ACL (Access Control List) — 细粒度权限控制

标准 UGO 模型只允许为一个用户、一个组、其他人设置权限。ACL 允许为任意数量的用户和组设置独立权限。

**前提**: 文件系统挂载时需开启 ACL 支持 (ext4 和 xfs 默认启用)。

```bash
# 验证文件系统是否支持 ACL:
tune2fs -l /dev/sda1 | grep "Default mount options"
# 或查看挂载选项:
mount | grep "acl"
```

#### `getfacl` — 查看 ACL

```bash
# 语法: getfacl [选项] <文件...>

getfacl /var/project/file.txt
# 输出示例:
# # file: var/project/file.txt        <- 文件名
# # owner: alice                       <- 文件所有者
# # group: devteam                     <- 文件所属组
# user::rw-                            <- 所有者权限 (UGO 的 u 位)
# user:bob:r--                         <- 为用户 bob 单独设置的 ACL 权限
# group::r--                           <- 所属组权限 (UGO 的 g 位)
# group:security:rw-                   <- 为组 security 单独设置的 ACL 权限
# mask::rw-                            <- 有效权限掩码 (ACL mask)
# other::---                           <- 其他用户权限 (UGO 的 o 位)

getfacl -a /var/project/        # -a: 仅显示文件 ACL (不含默认 ACL)
getfacl -d /var/project/        # -d: 仅显示默认 ACL (Default ACL)
getfacl -e /var/project/file.txt # -e: 显示有效权限 (effective rights, 结合 mask 计算)
getfacl -n /var/project/file.txt # -n: 以数字形式显示用户/组 ID
getfacl -R /var/project/        # -R: 递归显示目录树的 ACL
getfacl -p /var/project/file.txt # -p: 不剥离绝对路径前缀 (用于备份恢复)
```

#### `setfacl` — 设置 ACL

```bash
# 语法: setfacl [选项] [规则...] <文件...>

# --- 设置 (修改或新增) ACL 条目 ---

# 为特定用户设置权限:
setfacl -m u:bob:rw /var/project/file.txt      # -m: modify; 给 bob 设置 rw 权限
setfacl -m u:1001:r-- /var/project/file.txt   # 可用 UID 代替用户名

# 为特定组设置权限:
setfacl -m g:security:rw /var/project/file.txt # 给 security 组设置 rw 权限

# 修改 mask (有效权限上限):
setfacl -m m::r-- /var/project/file.txt        # ACL 中所有命名条目的权限不超过 r--

# 同时设置多个条目:
setfacl -m u:bob:rw,g:security:r-- /var/project/file.txt

# --- 移除 ACL 条目 ---

setfacl -x u:bob /var/project/file.txt         # -x: 移除 bob 的 ACL 条目
setfacl -x g:security /var/project/file.txt    # 移除 security 组的 ACL 条目
setfacl -b /var/project/file.txt               # -b: 移除所有 ACL 条目 (回退到 UGO)
setfacl -k /var/project/                       # -k: 移除默认 ACL (保留文件 ACL)

# --- 默认 ACL (Default ACL): 目录下新建文件/子目录自动继承 ---

# 'default:' 或 'd:' 前缀表示设置的是默认 ACL:
setfacl -m d:u:bob:rw /var/project/            # 目录下新建文件将自动给 bob 设置 rw ACL
setfacl -m d:g:security:rx /var/project/       # 新建子目录自动给 security 组 rx 权限
setfacl -m d:o::--- /var/project/              # 新建文件 others 无权限

# 验证默认 ACL 继承效果:
touch /var/project/newfile.txt
getfacl /var/project/newfile.txt
# user:bob:rw- 条目会自动出现

# --- 递归操作 ---

setfacl -R -m u:bob:rw /var/project/           # -R: 递归设置目录树中所有文件
setfacl -R -m d:u:bob:rw /var/project/         # 递归设置默认 ACL

# --- 从文件批量恢复 ACL ---

# 备份:
getfacl -R --absolute-names /var/project > acl_backup.txt

# 恢复 (--restore):
setfacl --restore=acl_backup.txt               # 从备份文件批量恢复 ACL
# 等价于: setfacl --restore acl_backup.txt

# --- 测试模式 ---
setfacl --test -m u:bob:rwx /var/project/file.txt  # --test: 不实际修改, 仅预览效果
```

**ACL Mask 机制说明**:

```bash
# mask 定义了所有 "命名" ACL 条目 (named user/group ACL) 的权限上限:
# 实际有效权限 = ACL 权限 & mask

# 例如:
# user:bob:rwx  mask::r--  => bob 的有效权限为 r-- (rwx & r-- = r--)
# 这是 ACL 与 UGO 交互的关键: chmod g+w 会更新 mask, 影响所有命名 ACL 条目

# 查看有效权限:
getfacl -e /var/project/file.txt
# user:bob:rwx            #effective:r--
```

### 5.2 Linux Capabilities — 拆分 root 特权

传统 Linux 的特权模型是二元的: 普通用户或超级用户 (root)。**Linux Capabilities (能力)** 将 root 特权细分为约 40 个独立能力单元, 允许程序只获取所需的最小特权, 而无需完整的 root 权限。

| 能力 (Capability) | 含义 |
|---|---|
| `CAP_NET_ADMIN` | 网络管理 (配置接口, 路由等) |
| `CAP_NET_RAW` | 使用原始套接字 (raw socket), `ping`, `tcpdump` 需要 |
| `CAP_SYS_ADMIN` | 广泛的系统管理操作 (挂载, 修改主机名等) |
| `CAP_DAC_OVERRIDE` | 绕过 (Override) 文件读写权限检查 |
| `CAP_CHOWN` | 修改文件所有者 |
| `CAP_SETUID` | 修改进程 UID |
| `CAP_SYS_PTRACE` | 追踪任意进程 (ptrace) |
| `CAP_KILL` | 向任意进程发送信号 |

```bash
# --- getcap: 查看文件的 Capabilities ---

# 语法: getcap [选项] <文件...>

getcap /usr/bin/ping
# /usr/bin/ping cap_net_raw=ep
# ep 的含义: e=Effective (有效), p=Permitted (允许)

getcap -r /usr/bin/           # -r: 递归搜索目录下所有具有 capability 的文件
getcap -r / 2>/dev/null       # 扫描全系统 capability 文件 (审计用)

# --- setcap: 为文件设置 Capabilities ---

# 语法: setcap <capability>=<标志集> <文件>
# 标志: e=Effective, i=Inheritable, p=Permitted

# 为 ping 设置原始套接字能力 (现代 Linux 的标准配置, 替代 SUID root):
sudo setcap cap_net_raw+ep /usr/bin/ping
# +ep: 添加到 Effective 和 Permitted 集合
# 普通用户现在无需 root 即可执行 ping

# 为 tcpdump 设置网络捕获能力:
sudo setcap cap_net_raw,cap_net_admin+eip /usr/bin/tcpdump
# 普通用户可运行 tcpdump 进行网络抓包, 无需 sudo

# 移除文件的所有 Capabilities:
sudo setcap -r /usr/bin/tcpdump   # -r: remove (移除所有 capability)

# 为 Python 解释器设置能力 (谨慎操作!):
sudo setcap cap_net_bind_service+ep /usr/bin/python3
# 允许 Python 绑定 1024 以下端口, 无需 root

# --- 进程能力集 (Process Capability Sets) ---

# 查看当前进程的能力集:
cat /proc/self/status | grep "^Cap"
# CapInh: 0000000000000000  (Inheritable 集合)
# CapPrm: 0000000000000000  (Permitted 集合)
# CapEff: 0000000000000000  (Effective 集合)
# CapBnd: 000001ffffffffff  (Bounding 集合: 能力上限)
# CapAmb: 0000000000000000  (Ambient 集合: 非特权可继承)

# 解码能力位掩码:
capsh --decode=0000003fffffffff
# 工具 capsh 来自 libcap2-bin 包
```

**安全建议**: 赋予 Capabilities 的文件若被攻击者控制, 可直接被利用提权, 需纳入安全审计范围。

---

## 6. 系统安全配置文件与审计

### 6.1 核心身份数据库文件

#### `/etc/passwd` — 用户账户数据库

```bash
# 格式 (7 个冒号分隔字段):
# 用户名:密码占位符:UID:GID:GECOS注释:家目录:登录Shell

# 示例:
# root:x:0:0:root:/root:/bin/bash
# alice:x:1000:1000:Alice Smith:/home/alice:/bin/bash
# nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin
# www-data:x:33:33:www-data:/var/www:/usr/sbin/nologin

# 字段详解:
# 字段 1: 用户名 (Login Name)
# 字段 2: 'x' 表示密码已迁移至 /etc/shadow; '*' 表示账户锁定; 空表示无密码
# 字段 3: UID; 0=root, 1-999=系统账户, 1000+=普通用户 (依 /etc/login.defs)
# 字段 4: 主组 GID
# 字段 5: GECOS 字段 (注释/全名, 可包含逗号分隔的多个字段)
# 字段 6: 家目录绝对路径
# 字段 7: 登录 Shell (/usr/sbin/nologin 或 /bin/false 表示禁止交互登录)

# 解析工具:
getent passwd alice             # 通过 NSS 查询 (支持 LDAP/NIS 等后端)
awk -F: '$3 >= 1000 {print $1}' /etc/passwd  # 列出所有普通用户
```

#### `/etc/shadow` — 密码与时效数据库

```bash
# 格式 (9 个冒号分隔字段):
# 用户名:加密密码:最后修改日:最短天数:最长天数:警告天数:宽限天数:过期日:保留字段

# 示例:
# alice:$6$salt$hashed_password:19723:7:90:14:30:19900::
#
# 字段详解:
# 字段 1: 用户名
# 字段 2: 密码哈希 (格式: $id$salt$hash)
#          $1$ = MD5 (已废弃), $5$ = SHA-256, $6$ = SHA-512, $y$ = yescrypt
#          '!' 前缀 = 账户锁定; '!!' = 从未设置密码; '*' = 不允许密码登录
# 字段 3: 最后修改日 (从 1970-01-01 起的天数)
# 字段 4: 密码最短使用天数 (0=随时可改)
# 字段 5: 密码最长使用天数 (99999=永不过期)
# 字段 6: 过期前警告天数
# 字段 7: 过期后宽限天数 (-1=无限制)
# 字段 8: 账户绝对过期日 (从 1970-01-01 起的天数, 空=永不过期)
# 字段 9: 保留字段 (未使用)

# 查看 shadow 文件 (需要 root 权限):
sudo cat /etc/shadow
# 安全: /etc/shadow 权限通常为 640 root:shadow 或 000 root:root
ls -la /etc/shadow              # 验证权限配置
```

#### `/etc/group` 与 `/etc/gshadow`

```bash
# /etc/group 格式 (4 字段):
# 组名:密码占位符:GID:成员列表(逗号分隔)
# 示例: devteam:x:2000:alice,bob,carol

# /etc/gshadow 格式 (4 字段):
# 组名:加密密码:管理员列表:成员列表
# 示例: devteam:!:alice:alice,bob,carol
# '!' 或 '!!' 表示无组密码 (不能通过 newgrp 使用密码加入)

# 查看工具:
getent group devteam
getent gshadow devteam          # 查询 gshadow (需 root)

# 验证用户/组数据库的一致性:
pwck                            # 验证 /etc/passwd 和 /etc/shadow 的完整性
grpck                           # 验证 /etc/group 和 /etc/gshadow 的完整性
```

### 6.2 PAM (Pluggable Authentication Modules) 简介

PAM 是 Linux 身份验证的抽象层, 允许在不修改应用程序的情况下替换认证策略。

```bash
# PAM 配置文件位置:
ls /etc/pam.d/                  # 每个服务一个配置文件
cat /etc/pam.d/sudo             # sudo 的 PAM 认证配置
cat /etc/pam.d/sshd             # SSH 的 PAM 认证配置
cat /etc/pam.d/common-auth      # Debian/Ubuntu: 通用认证规则 (被其他文件 @include)

# PAM 配置行格式:
# 类型(type) 控制标志(control) 模块(module) [参数...]
#
# 类型:
#   auth     : 身份认证 (验证用户是谁)
#   account  : 账户检查 (账户是否允许访问, 如是否过期)
#   password : 密码管理 (修改密码时调用)
#   session  : 会话管理 (登录/注销时执行)
#
# 控制标志:
#   required   : 必须成功, 失败继续执行但最终返回失败
#   requisite  : 必须成功, 失败立即终止返回失败
#   sufficient : 成功则跳过后续 required/sufficient, 失败继续
#   optional   : 可选, 通常不影响最终结果

# 常见 PAM 模块:
# pam_unix.so      : 传统 Unix 密码认证 (/etc/shadow)
# pam_limits.so    : 资源限制 (读取 /etc/security/limits.conf)
# pam_faillock.so  : 账户锁定 (连续认证失败后锁定)
# pam_google_auth.so: Google Authenticator TOTP 二次验证

# 示例: 配置 sudo 连续 3 次失败后锁定账户
# /etc/pam.d/sudo:
# auth required pam_faillock.so preauth silent deny=3 unlock_time=900
# auth required pam_unix.so
# auth [default=die] pam_faillock.so authfail deny=3 unlock_time=900
```

### 6.3 `nsswitch.conf` — 名称服务查找顺序

```bash
# /etc/nsswitch.conf 控制系统查找用户/组信息的来源和顺序:
cat /etc/nsswitch.conf

# 典型配置:
# passwd:   files systemd  <- 先查 /etc/passwd, 再查 systemd-homed
# group:    files systemd  <- 先查 /etc/group
# shadow:   files          <- 仅查 /etc/shadow
# hosts:    files dns      <- 先查 /etc/hosts, 再查 DNS

# 在集成了 LDAP/AD 的环境中可能是:
# passwd:   files ldap     <- 本地优先, LDAP 兜底
# group:    files ldap

# 手动测试 NSS 查询:
getent passwd alice             # 通过 NSS 查询 alice 的信息 (包括 LDAP)
getent group devteam            # 查询组信息
getent hosts example.com        # 通过 NSS 解析主机名 (遵循 nsswitch.conf 顺序)
```

---

## 7. 多维度对比表格

### 7.1 `su` vs `su -` vs `sudo` 环境变量继承差异

| 维度 | `su` (Non-login) | `su -` (Login) | `sudo` | `sudo -i` | `sudo -s` |
|---|---|---|---|---|---|
| **Shell 类型** | Non-login shell | Login shell | Non-login shell | Login shell | Non-login shell |
| **`HOME`** | 目标用户 | 目标用户 | 保留调用者 (默认) | 目标用户 | 目标用户 |
| **`PATH`** | 目标用户 | 目标用户 (完整) | `sudo` 的 secure_path | 目标用户 (完整) | 目标用户 |
| **`USER`/`LOGNAME`** | 保留调用者 | 目标用户 | 目标用户 | 目标用户 | 目标用户 |
| **`SHELL`** | 保留调用者 | 目标用户 | 保留调用者 | 目标用户 | 目标用户 |
| **读取 `.profile`** | 否 | 是 | 否 | 是 | 否 |
| **工作目录** | 不变 | 目标用户家目录 | 不变 | 目标用户家目录 | 不变 |
| **需要目标用户密码** | 是 | 是 | 否 (调用者密码) | 否 | 否 |
| **审计日志** | PAM 日志 | PAM 日志 | `/var/log/auth.log` | `/var/log/auth.log` | `/var/log/auth.log` |

### 7.2 `umask` 在文件 vs 目录上的表现

| 维度 | 文件 (File) | 目录 (Directory) |
|---|---|---|
| **最大初始权限** | 666 (`rw-rw-rw-`) | 777 (`rwxrwxrwx`) |
| **原因** | 内核强制清除新文件的执行位 | 目录需要 x 位才能进入 |
| **umask=022 结果** | 644 (`rw-r--r--`) | 755 (`rwxr-xr-x`) |
| **umask=027 结果** | 640 (`rw-r-----`) | 750 (`rwxr-x---`) |
| **umask=077 结果** | 600 (`rw-------`) | 700 (`rwx------`) |
| **计算公式** | `666 & ~umask` | `777 & ~umask` |

### 7.3 `/etc/passwd` vs `/etc/shadow` 字段对照

| 字段 | `/etc/passwd` | `/etc/shadow` |
|---|---|---|
| **用户名** | 字段 1 | 字段 1 |
| **密码** | `x` (占位) | 字段 2 (哈希, 带算法前缀) |
| **UID** | 字段 3 | — |
| **GID** | 字段 4 | — |
| **注释 (GECOS)** | 字段 5 | — |
| **家目录** | 字段 6 | — |
| **登录 Shell** | 字段 7 | — |
| **最后修改日** | — | 字段 3 (epoch 天数) |
| **最短使用天数** | — | 字段 4 |
| **最长使用天数** | — | 字段 5 |
| **警告天数** | — | 字段 6 |
| **宽限天数** | — | 字段 7 |
| **账户过期日** | — | 字段 8 (epoch 天数) |
| **文件权限** | `-rw-r--r-- root:root` (644) | `-rw-r----- root:shadow` (640) 或 `000` |

### 7.4 八进制权限 vs 符号权限映射

| 八进制 | 二进制 | 符号 | 含义 |
|---|---|---|---|
| `7` | `111` | `rwx` | 读 + 写 + 执行 |
| `6` | `110` | `rw-` | 读 + 写 |
| `5` | `101` | `r-x` | 读 + 执行 |
| `4` | `100` | `r--` | 只读 |
| `3` | `011` | `-wx` | 写 + 执行 |
| `2` | `010` | `-w-` | 只写 |
| `1` | `001` | `--x` | 只执行 |
| `0` | `000` | `---` | 无权限 |
| **特殊位** | | | |
| `4xxx` | | `--s------` (u+s) | SUID |
| `2xxx` | | `-----s---` (g+s) | SGID |
| `1xxx` | | `--------t` (+t) | Sticky Bit |

### 7.5 常规权限 vs ACL 优先级与交互

| 维度 | 标准 UGO 权限 | ACL 权限 |
|---|---|---|
| **存储位置** | Inode 权限位 (16 bits) | Inode 扩展属性 (xattr) |
| **覆盖范围** | 所有者, 主组, 其他人 | 任意用户/组 (命名条目) |
| **优先级** | 低 | 高 (有 ACL 条目时优先使用) |
| **内核检查顺序** | owner → group → others | owner → 命名 user ACL → 命名 group ACL (受 mask 限制) → others |
| **`ls -l` 显示** | 完整权限字符串 | 末尾显示 `+` 标志 (如 `-rw-r--r--+`) |
| **`chmod` 交互** | 直接修改 | `chmod g+x` 会同时更新 ACL mask |
| **文件系统支持** | 所有 Linux 文件系统 | ext4, xfs, btrfs (需挂载选项支持) |
| **默认继承** | 无 (由 umask 控制) | 通过 default ACL (`d:`) 实现目录继承 |

### 7.6 SUID vs SGID vs Sticky Bit 对比

| 维度 | SUID (4xxx) | SGID (2xxx) | Sticky Bit (1xxx) |
|---|---|---|---|
| **作用对象 — 可执行文件** | 执行时 EUID = 文件所有者 UID | 执行时 EGID = 文件所属组 GID | 在文件上无现代意义 |
| **作用对象 — 目录** | 无意义 (Linux 忽略) | 新建文件/目录继承父目录 GID | 仅文件所有者或 root 可删除文件 |
| **`ls -l` 符号 (x 位已设)** | `rws------` (所有者 x 位变 s) | `----rws--` (组 x 位变 s) | `-------rwt` (others x 位变 t) |
| **`ls -l` 符号 (x 位未设)** | `rwS------` (大写 S = 警告) | `----rwS--` (大写 S = 警告) | `-------rwT` (大写 T = 警告) |
| **典型应用场景** | `/usr/bin/passwd`, `/usr/bin/sudo` | `/var/project/` 协作目录 | `/tmp/`, `/var/tmp/` |
| **设置八进制** | `chmod 4755 file` | `chmod 2755 dir/` | `chmod 1777 dir/` |
| **潜在安全风险** | 若程序存在漏洞可被利用提权 | 较低 (需结合组权限滥用) | 低 (保护性设计) |

---

## 8. 附录: 本章技术溯源归纳

### 8.1 权限相关系统调用 (System Calls) 速查

| 系统调用 | 功能 | 对应命令/库函数 |
|---|---|---|
| `stat(2)` / `fstat(2)` | 获取文件 inode 信息 (含权限) | `ls -l`, `stat` |
| `chmod(2)` / `fchmod(2)` | 修改文件权限位 | `chmod` |
| `chown(2)` / `fchown(2)` | 修改文件所有者/组 | `chown`, `chgrp` |
| `access(2)` | 检查调用进程对文件的访问权限 (用 RUID) | 安全性有争议 (TOCTOU) |
| `faccessat(2)` | `access` 的目录描述符变体 (更安全) | 现代替代 `access(2)` |
| `getuid(2)` / `geteuid(2)` | 获取 RUID / EUID | `id`, `whoami` |
| `setuid(2)` / `seteuid(2)` | 设置 RUID / EUID (root 专属或降权) | SUID 程序内部使用 |
| `getgroups(2)` | 获取补充组列表 | `id -G`, `groups` |
| `umask(2)` | 设置/获取文件创建掩码 | `umask` |
| `capget(2)` / `capset(2)` | 获取/设置进程 capability 集合 | `capsh`, 内核直接调用 |

### 8.2 `/etc/shadow` 9 字段快速参考

| 字段 | 名称 | 示例值 | 含义 |
|---|---|---|---|
| 1 | 用户名 | `alice` | 与 `/etc/passwd` 对应 |
| 2 | 密码哈希 | `$6$salt$hash...` | `$6$`=SHA-512; `!`=锁定; `*`=无密码登录 |
| 3 | 最后修改日 | `19723` | 从 1970-01-01 起的天数 |
| 4 | 最短使用天数 | `7` | 修改密码后需等待的天数; `0`=随时可改 |
| 5 | 最长使用天数 | `90` | 超过后强制修改; `99999`=永不过期 |
| 6 | 警告天数 | `14` | 过期前提前警告的天数 |
| 7 | 宽限天数 | `30` | 过期后允许登录的天数; `-1`=无限; `0`=立即禁用 |
| 8 | 账户过期日 | `20000` | 从 1970-01-01 起的天数; 空=永不过期 |
| 9 | 保留 | (空) | 未使用, 为未来功能预留 |

### 8.3 常见 sudo 权限模板 (最小权限原则)

```bash
# /etc/sudoers.d/ 下的文件示例

# --- 01-webadmin: Web 运维人员, 只能管理 nginx 服务 ---
Cmnd_Alias NGINX_CMDS = /usr/bin/systemctl start nginx, \
                         /usr/bin/systemctl stop nginx, \
                         /usr/bin/systemctl restart nginx, \
                         /usr/bin/systemctl reload nginx, \
                         /usr/bin/systemctl status nginx
%webadmin ALL=(root) NOPASSWD: NGINX_CMDS

# --- 02-dba: DBA 只能以 postgres 身份执行 psql ---
%dba ALL=(postgres) /usr/bin/psql

# --- 03-auditor: 审计人员只读访问系统日志 ---
Cmnd_Alias AUDIT_CMDS = /usr/bin/journalctl, \
                         /bin/cat /var/log/*, \
                         /usr/bin/last, \
                         /usr/bin/lastlog
%auditor ALL=(root) NOPASSWD: AUDIT_CMDS

# --- 04-developer: 开发者可以重启特定应用服务 ---
Cmnd_Alias APP_SERVICES = /usr/bin/systemctl restart myapp, \
                           /usr/bin/systemctl restart celery
alice ALL=(root) NOPASSWD: APP_SERVICES

# --- 05-防止通过 sudo 获取交互 shell (防提权) ---
Cmnd_Alias SHELLS = /bin/bash, /bin/sh, /bin/zsh, /usr/bin/fish, /usr/bin/tmux, /usr/bin/screen
%sudo ALL=(ALL) ALL, !SHELLS
```

### 8.4 权限掩码速查表

| 权限值 | 符号表示 | 典型应用场景 |
|---|---|---|
| `755` | `rwxr-xr-x` | 可执行文件, Web 目录, 普通目录 |
| `644` | `rw-r--r--` | 普通配置文件, 静态文本文件 |
| `600` | `rw-------` | 私钥文件 (`~/.ssh/id_rsa`), 密码文件 |
| `700` | `rwx------` | 用户家目录, 私有脚本目录 |
| `750` | `rwxr-x---` | 组协作目录 (组成员可读执行) |
| `640` | `rw-r-----` | 组共享配置文件 (组成员只读) |
| `400` | `r--------` | 只读备份文件, 公钥 (`~/.ssh/authorized_keys` 建议 600) |
| `1777` | `rwxrwxrwt` | 公共临时目录 (`/tmp`, `/var/tmp`) |
| `2755` | `rwxr-sr-x` | 组协作目录 (SGID, 新文件继承组) |
| `4755` | `rwsr-xr-x` | SUID 可执行文件 (`/usr/bin/passwd`) |
| `4750` | `rwsr-x---` | SUID 可执行文件, 限制组内执行 (更安全) |
| `0000` | `----------` | 完全锁定 (如 `/etc/shadow` 在某些发行版) |

### 8.5 安全自检清单: 审计脚本片段

```bash
#!/bin/bash
# 文件: security_audit.sh
# 用途: Linux 权限安全自检脚本 (以 root 身份运行)

echo "========================================"
echo "  Linux 权限安全审计报告"
echo "  $(date '+%Y-%m-%d %H:%M:%S')"
echo "========================================"

# --- 1. 扫描 SUID 文件 ---
echo ""
echo "[*] SUID 文件扫描 (潜在提权路径):"
find / -perm -4000 -type f -ls 2>/dev/null | \
    awk '{print $3, $5, $6, $11}' | \
    column -t
# 对比基线: diff <(find / -perm -4000 -type f 2>/dev/null | sort) suid_baseline.txt

# --- 2. 扫描 SGID 文件 ---
echo ""
echo "[*] SGID 文件扫描:"
find / -perm -2000 -type f -ls 2>/dev/null | \
    awk '{print $3, $5, $6, $11}' | \
    column -t

# --- 3. 扫描无主文件 (所有者已被删除的文件) ---
echo ""
echo "[*] 无主文件扫描 (孤儿文件, Orphaned Files):"
find / -nouser -o -nogroup 2>/dev/null | head -20
# 无主文件可能被攻击者利用: 恢复已删除用户并接管其文件

# --- 4. 扫描全局可写文件 (world-writable) ---
echo ""
echo "[*] 全局可写文件扫描 (Others 有写权限):"
find / -perm -0002 -type f -not -path "/proc/*" -not -path "/sys/*" -ls 2>/dev/null | \
    grep -v "^/tmp\|^/var/tmp" | head -20
# 全局可写的非临时目录文件是严重安全风险

# --- 5. 扫描全局可写目录 (不含 Sticky Bit) ---
echo ""
echo "[*] 全局可写目录 (无 Sticky Bit 保护):"
find / -perm -0002 -type d -not -perm -1000 \
    -not -path "/proc/*" -not -path "/sys/*" -ls 2>/dev/null

# --- 6. 检查空密码账户 ---
echo ""
echo "[*] 空密码账户检查:"
awk -F: '($2 == "" || $2 == "::") {print "警告: 用户", $1, "无密码"}' /etc/shadow 2>/dev/null || \
    echo "需要 root 权限读取 /etc/shadow"

# --- 7. 检查 UID=0 的非 root 账户 ---
echo ""
echo "[*] UID=0 账户检查 (除 root 外):"
awk -F: '($3 == 0 && $1 != "root") {print "危险: UID=0 账户:", $1}' /etc/passwd

# --- 8. 检查 Capabilities 文件 ---
echo ""
echo "[*] 具有 Capabilities 的文件:"
getcap -r / 2>/dev/null

# --- 9. 检查可疑的 chattr 不可变文件 ---
echo ""
echo "[*] 可疑的不可变文件 (chattr +i):"
lsattr -R / 2>/dev/null | grep "^....i" | grep -v "^/proc\|^/sys"

echo ""
echo "========================================"
echo "  审计完成。请人工核查上述结果。"
echo "========================================"
```

---

> **Security Note**: 以上脚本中的 `find / ...` 操作在大型文件系统上耗时较长。建议在非生产时段运行, 或使用 `-xdev` 参数限制扫描范围 (仅当前文件系统, 不跨挂载点), 并将输出重定向至安全的审计日志文件。生产环境建议结合 AIDE、auditd 或 Lynis 等专业工具进行持续监控。
