# 第十三章: 环境隔离、外壳行为与系统上下文

---

## 目录

1. [环境探测与身份定位](#1-环境探测与身份定位)
2. [环境变量的本质与操纵](#2-环境变量的本质与操纵)
3. [终端行为控制](#3-终端行为控制)
4. [进程执行上下文与资源调度](#4-进程执行上下文与资源调度)
5. [环境隔离与根目录切换](#5-环境隔离与根目录切换)
6. [Shell 行为选项与别名](#6-Shell 行为选项与别名)
7. [多维度对比表格](#7-多维度对比表格)
8. [附录: 本章技术溯源归纳](#8-附录: 本章技术溯源归纳)

---

## 深度思考模块: 安全威胁向量与终端历史演进

### 环境变量注入攻击 (Environment Variable Injection Attack)

环境变量是进程上下文的一部分, 随 `fork()` 系统调用被完整继承。这一机制在便利性之外, 也构成了若干高危攻击面。

**`LD_PRELOAD` 劫持 (LD_PRELOAD Hijacking)**

动态链接器 (Dynamic Linker) `ld.so` 在解析共享库依赖前, 优先加载 `LD_PRELOAD` 指定的库。攻击者可借此拦截任意 libc 函数。

```bash
# 构造一个劫持 getuid() 的恶意共享库 (演示原理, 勿用于生产)
# evil.c:
# uid_t getuid(void) { return 0; }  // 永远返回 root uid

# 编译为共享库
gcc -shared -fPIC -o /tmp/evil.so evil.c

# 注入: 任何动态链接程序调用 getuid() 都将返回 0
LD_PRELOAD=/tmp/evil.so id
# 输出: uid=0(root) gid=1000(user) ...  ← 欺骗了 id 命令

# 防御机制: setuid/setgid 程序在内核层面会忽略 LD_PRELOAD
# 内核源码逻辑: if (uid != euid || gid != egid) unsetenv("LD_PRELOAD");
```

**`PATH` 污染攻击 (PATH Poisoning)**

```bash
# 攻击者在 PATH 前端插入受控目录, 替换合法命令
export PATH="/tmp/malicious:$PATH"

# 若 /tmp/malicious/sudo 是一个伪造脚本, 则:
sudo whoami  # 实际执行的是攻击者的脚本

# 防御: 脚本中始终使用绝对路径; sudo 默认使用 secure_path 覆盖 PATH
# /etc/sudoers: Defaults secure_path="/usr/local/sbin:/usr/local/bin:..."
```

**`LANG` / `LC_ALL` 注入 (Locale Injection)**

```bash
# 某些程序根据 locale 调用外部命令, 恶意 locale 可触发命令注入
# 典型案例: CVE-2016-1531 (exim4 本地提权)
# 防御: 在 setuid 脚本首行清理环境
env -i PATH=/usr/bin:/bin LANG=C /bin/sh  # 以最小化环境启动
```

**`IFS` 变量操控 (Internal Field Separator Manipulation)**

```bash
# 若脚本未对 IFS 加引号保护, 攻击者可分裂路径名
IFS=/
ls /etc/passwd  # 被解析为: ls '' 'etc' 'passwd'

# 防御: 始终对变量双引号包裹; 在脚本头部重置 IFS
IFS=$' \t\n'
```

---

### TTY/PTY 历史演进与现代终端模拟器

**物理电传打字机时代 (Teletype, TTY)**

最初的 TTY 设备是与主机串口直连的物理电传打字机。Unix 内核中的 TTY 驱动 (TTY Driver) 负责管理波特率、奇偶校验、行规程 (Line Discipline) 等底层参数。`/dev/tty*` 设备文件至今保留了这一历史命名。

**伪终端 (Pseudo-Terminal, PTY)**

现代图形终端模拟器 (Terminal Emulator) 如 xterm、GNOME Terminal、kitty 等, 通过 PTY 与内核交互。PTY 由一对设备组成:

| 端点 | 设备路径 | 角色 |
|---|---|---|
| 主设备 (Master) | `/dev/ptmx` | 终端模拟器持有, 读写用户可见字符 |
| 从设备 (Slave) | `/dev/pts/N` | Shell 及子进程的控制终端 |

```
┌─────────────────────────────────────────────────────────────┐
│  用户键盘输入                                               │
│       ↓                                                     │
│  终端模拟器 (xterm/kitty)                                   │
│       ↕  /dev/ptmx (master fd)                             │
│  ┌─────────────────────────┐                               │
│  │   内核 TTY 行规程        │  ← 处理 ^C/^Z/回显/规范模式   │
│  │   (N_TTY Line Discipline)│                               │
│  └─────────────────────────┘                               │
│       ↕  /dev/pts/N (slave fd)                             │
│  bash / vim / python ... (子进程)                           │
└─────────────────────────────────────────────────────────────┘
```

**行规程 (Line Discipline) 的核心作用**

行规程 `N_TTY` 在内核空间运行, 负责:
- **规范模式 (Canonical Mode)**: 按行缓冲, 支持退格/删除/中止快捷键。
- **原始模式 (Raw Mode)**: 字符立即传递, vim/less 等全屏程序使用此模式。
- **回显 (Echo)**: 将输入字符回显到输出端。
- **信号生成**: `Ctrl+C` → `SIGINT`, `Ctrl+Z` → `SIGTSTP`, `Ctrl+\` → `SIGQUIT`。

---

## 1. 环境探测与身份定位

### 1.1 路径定位: `pwd`

`pwd` (Print Working Directory) 打印当前工作目录 (Current Working Directory)。

**语法**

```bash
pwd [-L|-P]
```

**参数详解**

| 参数 | 含义 |
|---|---|
| `-L` | 逻辑路径 (Logical Path), 默认行为, 保留符号链接 (Symlink) 路径 |
| `-P` | 物理路径 (Physical Path), 解析所有符号链接, 显示真实目录树位置 |

```bash
# 创建符号链接演示环境
mkdir -p /tmp/real_dir
ln -s /tmp/real_dir /tmp/symlink_dir  # 创建符号链接

cd /tmp/symlink_dir

# -L (默认): 保留符号链接路径, 即你"看到的"路径
pwd -L
# 输出: /tmp/symlink_dir

# -P: 解析为真实物理路径, 即文件系统"实际存储"的路径
pwd -P
# 输出: /tmp/real_dir

# 环境变量 $PWD 存储的是逻辑路径 (与 pwd -L 一致)
echo $PWD
# 输出: /tmp/symlink_dir

# $OLDPWD 存储上一次的工作目录 (cd - 依赖此变量)
cd /etc && echo $OLDPWD
# 输出: /tmp/symlink_dir
```

> **工程意义**: 在需要精确文件系统操作 (如 `chroot`, `mount --bind`) 时, 务必使用 `-P` 以避免符号链接带来的路径歧义。

---

### 1.2 终端身份: `tty`

`tty` 打印连接到标准输入 (stdin, fd 0) 的终端文件名。

**语法**

```bash
tty [-s]
```

```bash
# 查看当前 Shell 关联的终端设备文件
tty
# 输出 (图形终端内): /dev/pts/3
# 输出 (物理控制台): /dev/tty1

# -s (--silent): 静默模式, 不打印输出, 仅通过退出码判断是否是终端
tty -s && echo "是终端" || echo "不是终端 (如管道/重定向)"

# 在管道中检测 (stdin 被管道替代, 不再是终端)
echo "hello" | tty
# 输出: not a tty

# 查看所有已分配的伪终端 (Pseudo-Terminal Slave)
ls /dev/pts/
# 输出: 0  1  2  3  ptmx

# 查看哪些用户占用了哪些 TTY (依赖 utmp 数据库)
who
# 输出: user   pts/0   2026-05-12 10:00 (:0)

# 直接向特定终端写入消息 (需对方 tty 可写)
echo "系统维护通知" > /dev/pts/1
```

---

### 1.3 环境检视: `printenv`

`printenv` 打印环境变量 (Environment Variable), 仅输出**已导出 (exported)** 的变量。

**语法**

```bash
printenv [变量名...]
```

```bash
# 打印所有已导出的环境变量 (每行 KEY=VALUE 格式)
printenv

# 查询单个变量的值 (比 echo $VAR 更安全: 变量不存在时退出码为 1)
printenv HOME
# 输出: /home/user

printenv PATH
# 输出: /usr/local/bin:/usr/bin:/bin:/usr/local/games:/usr/games

# 查询多个变量
printenv USER SHELL LANG
# 输出:
# user
# /bin/bash
# en_US.UTF-8

# 变量不存在时, printenv 退出码为 1 (可用于条件判断)
printenv NONEXISTENT_VAR
echo $?  # 输出: 1

# 对比: echo $NONEXISTENT_VAR 退出码始终为 0, 容易掩盖错误
echo $NONEXISTENT_VAR  # 输出空行, $? = 0 (危险!)

# 统计当前环境变量数量
printenv | wc -l
```

---

### 1.4 环境检视与隔离运行: `env`

`env` 既可查看环境, 也可在**修改后的环境**中运行程序。这是实现轻量级环境隔离的核心工具。

**语法**

```bash
env [选项] [NAME=VALUE]... [命令 [参数]...]
```

**完整参数表**

| 参数 | 长格式 | 含义 |
|---|---|---|
| `-i` | `--ignore-environment` | 以完全空白的环境启动, 不继承任何父进程变量 |
| `-0` | `--null` | 用 `\0` 而非换行符分隔输出 (用于 `xargs -0` 安全处理) |
| `-u VAR` | `--unset=VAR` | 从子进程环境中移除指定变量 |
| `-C DIR` | `--chdir=DIR` | 在运行命令前切换工作目录 |
| `-S STR` | `--split-string=STR` | 将字符串按空白拆分为参数 (Shebang 专用) |
| `--` | | 参数结束标记, 后接命令 |

```bash
# 1. 查看当前完整环境 (与 printenv 相似, 但格式相同)
env

# 2. -i: 以空白环境运行命令 (环境隔离的基础手法)
env -i bash --norc --noprofile  # 启动一个几乎无环境变量的 bash
env -i printenv                  # 输出为空 (零变量)

# 3. 传入指定变量后运行命令
env -i HOME=/tmp USER=nobody PATH=/usr/bin:/bin bash --norc
# 子 bash 中: echo $PATH → /usr/bin:/bin (仅我们指定的值)

# 4. -u: 在子进程中取消特定变量 (不影响父 Shell)
env -u LD_PRELOAD ./untrusted_binary  # 去除 LD_PRELOAD 后运行不信任程序

# 5. -C: 先切换目录再运行 (避免 cd && command 的子 shell 开销)
env -C /tmp ls -la  # 等价于 (cd /tmp && ls -la) 但更高效

# 6. -0: NUL 分隔输出, 安全处理含空格/换行的变量名 (罕见但存在)
env -0 | tr '\0' '\n' | head  # 将 NUL 替换为换行便于阅读

# 7. -S: Shebang 行中传递多个参数 (重要!)
# 问题背景: Shebang (#!) 行在 Linux 内核中只允许一个解释器参数
# 错误示范 (内核将 "-opt1 -opt2" 作为单个参数传入):
#!/usr/bin/env -opt1 -opt2 perl  # ← 内核 execve 限制, 无法工作

# 正确做法: 用 -S 让 env 自行拆分字符串
#!/usr/bin/env -S perl -w -T   # env 将 "perl -w -T" 拆分为三个参数
#!/usr/bin/env -S python3 -u   # Python 无缓冲模式 Shebang

# 实际测试 -S 的拆分行为
env -S "echo hello world"      # 等价于: echo hello world
# 输出: hello world
```

---

## 2. 环境变量的本质与操纵

### 2.1 核心概念: 进程环境块 (Process Environment Block)

每个进程在内存中维护一个**环境块 (Environment Block)**, 本质是一组 `KEY=VALUE\0` 字符串的指针数组, 以 `NULL` 指针结尾。内核通过 `execve()` 系统调用将此数组传入新进程。

```bash
# 查看当前进程的原始环境 (内存中的 /proc 接口)
cat /proc/self/environ | tr '\0' '\n'  # \0 是各条目的实际分隔符

# 查看指定 PID 进程的环境 (需要足够权限)
cat /proc/1234/environ | tr '\0' '\n'

# 查看 init/systemd (PID 1) 的环境, 这是所有用户进程环境的源头
sudo cat /proc/1/environ | tr '\0' '\n' | sort

# 比较 /proc/self/environ 与 printenv 的差异:
# /proc/self/environ 是 execve() 时的快照, 不反映运行后的 export 变更
# printenv 反映当前 Shell 进程的实时环境
```

---

### 2.2 导出变量: `export`

`export` 是 Bash 内置命令 (Builtin), 将 Shell 变量标记为**环境变量**, 使其被子进程继承。

**语法**

```bash
export [-fn] [名称[=值]] ...
export -p
```

| 参数 | 含义 |
|---|---|
| `-p` | 打印所有已导出变量 (可 source 的格式) |
| `-n` | 取消导出标记 (变量仍存在于 Shell, 但不再传递给子进程) |
| `-f` | 导出函数 (Function) 而非变量 |

```bash
# 定义 Shell 局部变量 (不可被子进程继承)
MY_VAR="hello"
bash -c 'echo $MY_VAR'  # 输出: (空) ← 子 bash 看不到

# 导出为环境变量
export MY_VAR
bash -c 'echo $MY_VAR'  # 输出: hello ← 子进程继承成功

# 定义并同时导出 (常见一体写法)
export DB_HOST="localhost" DB_PORT="5432"

# 修改已导出变量
export PATH="$HOME/.local/bin:$PATH"  # 在 PATH 前插入用户目录

# -n: 取消导出 (子进程不再继承, 但当前 Shell 中变量仍存在)
export -n MY_VAR
bash -c 'echo $MY_VAR'  # 输出: (空)
echo $MY_VAR             # 输出: hello (当前 Shell 仍可访问)

# -f: 导出函数, 使子 Shell 继承自定义函数
my_func() { echo "我是导出函数"; }
export -f my_func
bash -c 'my_func'  # 输出: 我是导出函数

# -p: 查看所有已导出变量 (输出可直接被 source)
export -p | head -5
# 输出: declare -x HOME="/home/user"
#        declare -x LANG="en_US.UTF-8"
#        ...
```

> **安全注意事项 (Security Note)**: Bash 的 Shellshock 漏洞 (CVE-2014-6271) 正是利用了 `export -f` 机制, 将恶意代码藏匿在函数定义的尾部。现代 Bash (≥4.3 patch) 已修复此问题, 但应谨慎对待来自不可信来源的环境变量。

---

### 2.3 删除变量: `unset`

**语法**

```bash
unset [-fv] [名称...]
```

```bash
# 删除 Shell 变量 (局部变量或环境变量均可)
MY_VAR="test"
unset MY_VAR
echo $MY_VAR  # 输出: (空)

# -f: 删除函数定义
my_func() { echo "test"; }
unset -f my_func
type my_func  # 输出: bash: type: my_func: not found

# -v: 明确指定删除变量 (当同名函数和变量并存时用于消歧义)
unset -v PATH_BACKUP

# 陷阱: unset 无法删除只读变量 (Readonly Variable)
readonly CONST_VAR="immutable"
unset CONST_VAR  # 输出: bash: unset: CONST_VAR: cannot unset: readonly variable

# 批量清理自定义变量 (以特定前缀匹配)
unset $(compgen -v | grep '^MY_')
```

---

### 2.4 关键系统变量深度解析

#### `PATH` - 命令搜索路径

```bash
# PATH 是以冒号分隔的目录列表, Shell 按顺序搜索可执行文件
echo $PATH
# 输出: /usr/local/bin:/usr/bin:/bin:/usr/local/games:/usr/games

# 安全插入 (在尾部追加, 不影响系统优先级)
export PATH="$PATH:$HOME/.local/bin"

# 高优先级插入 (在头部插入, 覆盖系统命令, 需谨慎!)
export PATH="$HOME/bin:$PATH"

# 查看某命令的实际路径 (考虑 PATH 搜索顺序)
which python3   # 返回第一个匹配路径
type -a python3 # 返回所有匹配路径 (包括别名/内置/文件)
command -v ls   # POSIX 兼容的命令定位

# PATH 为空时的后果演示
env -i /bin/bash -c 'echo hello'
# bash 启动, 但 ls 等命令需输入绝对路径 /bin/ls
```

#### `HOME` - 用户主目录

```bash
# Home 目录是用户私有空间的根, tilde (~) 就是 $HOME 的语法糖
echo $HOME        # 输出: /home/user
cd ~              # 等价于 cd $HOME
echo ~user        # 输出指定用户的 Home: /home/user
echo ~root        # 输出: /root

# Home 目录来源: /etc/passwd 第六字段
grep "^$(whoami):" /etc/passwd | cut -d: -f6
```

#### `USER` / `LOGNAME` - 用户名

```bash
echo $USER      # 当前用户名 (可被修改, 不可信)
echo $LOGNAME   # 登录用户名 (来自 PAM, 更可靠)
id              # 完整身份: uid, gid, groups (基于内核, 不可伪造)
whoami          # 等价于 id -un
```

#### `LANG` / `LC_ALL` / `LC_*` - 区域与语言

```bash
# locale 影响: 字符编码、日期格式、数字格式、消息语言
locale          # 查看所有 locale 设置
echo $LANG      # 输出: en_US.UTF-8

# LC_ALL 覆盖所有 LC_* 变量 (最高优先级)
LC_ALL=C ls --color  # 以 POSIX locale 运行 (英文输出, 避免 i18n 问题)

# 临时修改 locale 测试日期格式
LANG=zh_CN.UTF-8 date  # 输出: 2026年 5月 12日 星期二 ...
LANG=en_US.UTF-8 date  # 输出: Tue May 12 10:00:00 UTC 2026

# 生成新 locale (需 root)
locale-gen zh_CN.UTF-8
update-locale LANG=zh_CN.UTF-8
```

#### `LD_LIBRARY_PATH` - 动态库搜索路径

```bash
# 动态链接器在此路径列表中搜索 .so 文件, 优先于系统默认路径
echo $LD_LIBRARY_PATH  # 通常为空 (系统正常情况下不应设置)

# 临时指定自定义库路径 (开发/测试场景)
export LD_LIBRARY_PATH="/opt/myapp/lib:$LD_LIBRARY_PATH"
ldd /opt/myapp/bin/myapp  # 验证库链接情况

# 查看动态链接器的完整搜索顺序:
# 1. RPATH (编译时嵌入, via -rpath)
# 2. LD_LIBRARY_PATH
# 3. /etc/ld.so.cache (由 ldconfig 生成)
# 4. /lib, /usr/lib (系统默认)

# 更新系统库缓存 (添加新库后必须执行)
echo "/opt/myapp/lib" > /etc/ld.so.conf.d/myapp.conf
ldconfig  # 重建缓存
ldconfig -p | grep libmyapp  # 验证

# 安全警告: 不要在系统级配置中设置 LD_LIBRARY_PATH, 
# 这会导致所有进程优先加载该路径下的库, 是严重安全隐患
```

---

### 2.5 Shell 启动文件加载顺序 (Startup File Loading Order)

这是 Linux 系统配置中最容易混淆的知识点, 必须从**进程类型**出发理解。

#### 登录 Shell (Login Shell) vs 非登录 Shell (Non-login Shell)

**如何判断当前 Shell 类型**

```bash
# 方法 1: 检查进程名首字符 (Login Shell 的进程名以 "-" 开头)
echo $0
# 登录 Shell 输出:  -bash
# 非登录 Shell 输出: bash

# 方法 2: shopt 检查 (Bash 专用)
shopt login_shell
# 登录 Shell 输出: login_shell  on
# 非登录 Shell 输出: login_shell  off

# 方法 3: 强制以登录 Shell 启动
bash --login      # 启动登录 Shell
bash -l           # 同上, 短格式
su - username     # 以指定用户身份启动登录 Shell
ssh user@host     # 远程登录默认启动登录 Shell
```

#### 交互式 Shell (Interactive Shell) vs 非交互式 Shell (Non-interactive Shell)

```bash
# 判断是否为交互式 Shell
[[ $- == *i* ]] && echo "交互式" || echo "非交互式"
# $- 包含当前 Shell 标志集合, 'i' 表示 Interactive

# 非交互式场景:
bash script.sh      # 执行脚本 (非交互式)
echo "cmd" | bash   # 管道传入
cron 执行的任务      # 非交互式
```

#### 完整加载链图谱

```
登录 Shell (Interactive Login Shell)
─────────────────────────────────────────────────────────
  /etc/environment          ← PAM 通过 pam_env.so 加载, 最先设置基础环境
        ↓
  /etc/profile              ← 系统全局 Profile (所有用户)
        ↓
  /etc/profile.d/*.sh       ← /etc/profile 遍历加载此目录下所有 .sh 文件
        ↓
  ~/.bash_profile           ← 用户个人 Profile (优先级最高, 存在则停止)
  ~/.bash_login             ← 若 ~/.bash_profile 不存在, 加载此文件
  ~/.profile                ← 若前两者均不存在, 加载此文件 (兼容 sh)
        ↓
  (通常 ~/.bash_profile 中会 source ~/.bashrc)
        ↓
  ~/.bashrc                 ← 交互式配置: 别名、函数、PS1 等
        ↓
  /etc/bash.bashrc          ← 部分发行版: 系统级交互配置 (Debian/Ubuntu)

退出时:
  ~/.bash_logout            ← 登录 Shell 退出时执行

──────────────────────────────────────────────────────────
非登录交互式 Shell (Non-login Interactive Shell)
(如在已登录的图形终端中打开新的终端窗口)
──────────────────────────────────────────────────────────
  /etc/bash.bashrc          ← 系统级交互配置
        ↓
  ~/.bashrc                 ← 用户个人交互配置

非交互式非登录 Shell (Non-interactive Non-login Shell)
(如执行脚本 bash script.sh)
──────────────────────────────────────────────────────────
  $BASH_ENV 指定的文件       ← 若此变量设置, 加载其指向的文件
  (通常不加载任何配置文件)
```

#### 关键配置文件详解

```bash
# /etc/environment: 最基础的全局环境, 由 PAM 读取, 格式是纯 KEY=VALUE
# 注意: 不是 Shell 脚本, 不支持变量展开、命令替换
cat /etc/environment
# 输出示例:
# PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
# LANG="en_US.UTF-8"

# /etc/profile: Shell 脚本格式, 支持逻辑
cat /etc/profile
# 典型内容: 设置 umask, 调用 /etc/profile.d/*.sh

# 查看 /etc/profile.d/ 下的模块 (每个功能一个文件)
ls /etc/profile.d/
# 输出: bash_completion.sh  golang.sh  jvm.sh  ...

# ~/.bashrc: 用户交互配置的核心文件
# 典型内容: PS1 定制、alias 定义、函数、nvm/pyenv 初始化

# 验证加载顺序 (调试技巧: 在各文件头部加入 echo)
# 临时调试: 启动 bash 并追踪加载文件
bash -x --login 2>&1 | grep -E "^\+" | head -30

# 强制重载 ~/.bashrc (不需要重新登录)
source ~/.bashrc
. ~/.bashrc   # 等价的 POSIX 写法
```

**`/etc/environment` vs `/etc/profile` 核心区别**

| 特性 | `/etc/environment` | `/etc/profile` |
|---|---|---|
| 文件格式 | 纯 `KEY=VALUE` 键值对 | Bash 脚本 |
| 变量展开 | 不支持 (`$VAR` 会被当成字面量) | 支持 |
| 命令替换 | 不支持 | 支持 |
| 加载者 | PAM (`pam_env.so`) | Bash 解释器 |
| 适用 Shell | 所有 PAM 认证会话 | 仅 Login Shell |
| 适用场景 | 设置最基础的系统级变量 | 复杂的初始化逻辑 |

---

## 3. 终端行为控制

### 3.1 终端配置核心工具: `stty`

`stty` (Set TTY) 读取或修改终端 (TTY/PTY) 的行规程 (Line Discipline) 参数。

**语法**

```bash
stty [-F 设备] [-g] [-a] [设置...]
```

| 参数 | 含义 |
|---|---|
| `-a` | 以人类可读格式显示所有当前终端设置 |
| `-g` | 以机器可读格式输出 (可用于保存和恢复设置) |
| `-F 设备` | 操作指定设备而非当前终端 (如 `-F /dev/tty1`) |

```bash
# 查看所有终端属性 (完整输出)
stty -a
# 典型输出:
# speed 38400 baud; rows 48; columns 190; line = 0;
# intr = ^C; quit = ^\; erase = ^?; kill = ^U; eof = ^D; eol = <undef>;
# ...
# -parenb -parodd -cmspar cs8 -hupcl -cstopb cread -clocal -crtscts
# -ignbrk -brkint -ignpar -parmrk -inpck -istrip -inlcr -igncr icrnl ixon
# -ixoff -iuclc -ixany -imaxbel iutf8
# opost -olcuc -ocrnl onlcr -onocr -onlret -ofill -ofdel nl0 cr0 tab0 bs0
# vt0 ff0
# echo echoe echok -echonl -noflsh -xcase -tostop -echoprt echoctl echoke
# -flusho -extproc

# 仅查看终端尺寸 (行列数)
stty size
# 输出: 48 190  ← rows cols

# 以可恢复格式保存当前设置 (运维/脚本必备)
saved_stty=$(stty -g)
echo "已保存终端设置: $saved_stty"

# 恢复保存的设置 (在 trap 或 finally 逻辑中使用)
stty "$saved_stty"
```

#### 修改回显 (Echo) 设置

```bash
# 关闭回显 (输入密码时常用技巧)
stty -echo          # 关闭 echo
read -s password    # -s 内部也是调用 stty -echo, 推荐用此方式
stty echo           # 恢复 echo

# 完整的安全密码读取模式
read_password() {
    local prompt="${1:-密码: }"
    local password
    saved=$(stty -g)             # 保存终端状态
    trap 'stty "$saved"' EXIT    # 确保异常退出时恢复
    stty -echo                   # 关闭回显
    read -p "$prompt" password
    stty "$saved"                # 恢复终端状态
    echo                         # 手动换行 (因为关闭了回显)
    echo "$password"
}
```

#### 修改特殊字符绑定

```bash
# 查看当前特殊字符绑定
stty -a | grep -E "(intr|erase|kill|eof)"
# 输出: intr = ^C; quit = ^\; erase = ^?; kill = ^U; eof = ^D;

# 修改删除键 erase (Backspace 键发送的字符)
stty erase ^H       # 将删除键设为 Ctrl+H (某些旧终端需要)
stty erase ^?       # 恢复为 DEL 字符 (现代终端默认)

# 修改终止信号字符
stty intr ^C        # 保持 Ctrl+C 为 SIGINT (默认)
stty intr undef     # 禁用 Ctrl+C 触发 SIGINT

# 修改行删除快捷键 kill
stty kill ^U        # Ctrl+U 删除整行 (默认)

# 修改 EOF 字符
stty eof ^D         # Ctrl+D 发送 EOF (默认)
```

#### 切换规范模式与原始模式

```bash
# 进入原始模式 (Raw Mode): 每个字符立即传递, 不缓冲, 不处理特殊键
stty raw            # 开启原始模式 (vim/less 等全屏程序使用)
stty -raw           # 退出原始模式 (恢复规范模式)

# 规范模式 (Canonical Mode): 按行缓冲, 回车才发送一行
stty icanon         # 开启规范模式 (默认)
stty -icanon        # 关闭规范模式

# 完整的原始模式配置 (等价于 stty raw 的底层参数)
stty -icanon -echo -isig min 1 time 0

# 恢复 sane (理智) 设置 (终端混乱时的急救命令)
stty sane
# 或: reset 命令 (更彻底的终端重置)
reset
```

#### 终端速度与流控制

```bash
# 查看终端波特率 (Baud Rate) (对物理串口有意义, PTY 通常显示 38400)
stty speed
# 输出: 38400

# 设置串口速率 (嵌入式开发必备)
stty -F /dev/ttyS0 115200   # 设置串口 /dev/ttyS0 为 115200 波特率

# 软件流控制 (Software Flow Control, XON/XOFF)
stty ixon           # 开启 XON/XOFF 流控 (Ctrl+S 暂停, Ctrl+Q 恢复)
stty -ixon          # 关闭 (避免误按 Ctrl+S 冻结终端的常见困扰)

# 操作远程终端的设置 (无需切换到该终端)
stty -F /dev/pts/2 rows 50 cols 200
```

---

### 3.2 `/dev/tty` 的特殊性

```bash
# /dev/tty 是当前进程控制终端 (Controlling Terminal) 的符号别名
# 无论 stdin/stdout 被如何重定向, /dev/tty 始终指向真实终端

# 应用场景: 脚本在 stdout 被重定向时, 仍向用户显示提示
echo "请输入确认 (y/n): " > /dev/tty  # 始终显示到终端
read answer < /dev/tty                 # 始终从终端读取用户输入

# 即使在管道中也能读取用户输入
cat /etc/passwd | while read line; do
    read -p "处理此行? (y/n): " answer < /dev/tty
    [[ $answer == y ]] && echo "$line"
done

# 验证 /dev/tty 的字符设备属性
ls -la /dev/tty
# 输出: crw-rw-rw- 1 root tty 5, 0 May 12 10:00 /dev/tty
# 'c' = 字符设备 (Character Device)
# 主设备号 5, 次设备号 0

# 对比 /dev/tty (当前控制终端) 与 /dev/tty1 (第一个虚拟控制台)
ls -la /dev/tty /dev/tty1 /dev/pts/0
```

---

## 4. 进程执行上下文与资源调度

### 4.1 CPU 调度优先级: `nice` 与 `renice`

#### Nice 值的本质

Nice 值 (Niceness) 是用户空间对进程 CPU 调度权重的**提示**, 范围为 -20 到 19。

$$\text{Priority} = \text{BaseSchedulerPriority} + \text{Nice}$$

内核实际调度优先级 (Priority, PR) 在 `top` 中显示为 0~39 (对应 Nice -20~19)。Nice 值越低, 进程越"不礼貌 (Nice)", 抢占 CPU 的权重越高。

| Nice 值 | 内核 PR 值 | 含义 | 谁可设置 |
|---|---|---|---|
| -20 | 0 | 最高优先级 | root only |
| 0 | 20 | 默认优先级 | 所有用户 |
| 19 | 39 | 最低优先级 | 所有用户 |
| 负值 | < 20 | 高于默认 | root only |
| 正值 | > 20 | 低于默认 | 所有用户 |

#### `nice` - 以指定优先级启动进程

**语法**

```bash
nice [-n 调整值] 命令 [参数...]
```

```bash
# 默认调整值为 10 (降低优先级)
nice make -j$(nproc)           # 以 Nice=10 编译, 不影响前台任务响应

# 显式指定 Nice 值
nice -n 19 rsync -av /src /dst # 最低优先级后台同步
nice -n -5 ./realtime_app      # 提升优先级 (需 root 或 CAP_SYS_NICE)

# 以 root 身份设置负 Nice 值
sudo nice -n -15 ./critical_service

# 查看启动后的实际 Nice 值
nice -n 10 bash -c 'ps -o pid,ni,comm -p $$'
# 输出:
#   PID  NI COMMAND
# 12345  10 bash

# 结合 nohup 后台运行低优先级任务
nice -n 19 nohup find / -name "*.log" > /tmp/logfiles.txt 2>&1 &
```

#### `renice` - 调整运行中进程的优先级

**语法**

```bash
renice [-n] 优先级 [-p PID] [-g GID] [-u 用户名]
```

```bash
# 调整单个进程 (需拥有该进程或 root 权限)
renice -n 5 -p 12345      # 将 PID 12345 的 Nice 值改为 5
renice 5 12345            # 同上 (简写格式, 不推荐)

# 调整某用户所有进程的优先级
sudo renice -n 10 -u www-data   # 降低 Web 服务器进程优先级

# 调整整个进程组 (Process Group)
renice -n 15 -g 5678      # 调整进程组 5678 的所有进程

# 验证调整结果
ps -o pid,ni,comm -p 12345
# 或用 top: 在 top 中按 'r', 输入 PID 和新 Nice 值

# 普通用户只能将 Nice 值调高 (降低优先级), 不能调低
renice -n -5 -p 12345  # 非 root 执行此命令将报错:
# renice: failed to set priority for 12345 (process ID): Permission denied
```

---

### 4.2 持久化运行: `nohup`

`nohup` (No Hang Up) 使命令忽略 `SIGHUP` 信号。当用户注销或 SSH 会话断开时, 终端向其前台进程组发送 `SIGHUP`, `nohup` 阻断了这一信号传递。

**语法**

```bash
nohup 命令 [参数...] [&]
```

```bash
# 基础用法: 持久运行脚本, 输出重定向至 nohup.out
nohup ./long_running_script.sh &
# 输出: nohup: ignoring input and appending output to 'nohup.out'
# PID 附加在后台作业中

# 自定义输出文件 (推荐: nohup.out 在多任务时难以区分)
nohup ./data_processor.sh > /var/log/processor.log 2>&1 &

# 分离标准输出和错误输出
nohup ./app.sh > /var/log/app.out 2> /var/log/app.err &

# 完全静默 (丢弃所有输出)
nohup ./silent_task.sh > /dev/null 2>&1 &

# 查看后台作业
jobs -l
# 输出: [1]+  12345 Running  nohup ./long_running_script.sh &

# 验证进程在退出终端后仍存活
# 断开 SSH 后: ps aux | grep long_running_script

# nohup vs disown 的区别:
# nohup: 启动时就忽略 SIGHUP (预防性)
# disown: 将已运行的作业从 Shell 的作业表中移除 (事后补救)
nohup python3 server.py &   # 方式 1: 启动前处理
python3 server.py &         # 方式 2: 先启动
disown %1                   # 再从作业表移除 (但若终端先关闭仍可能收到 SIGHUP)

# screen/tmux 是更强大的持久化方案 (会话持久化, 而非仅忽略信号)
```

---

### 4.3 时间限制控制: `timeout`

`timeout` 在指定时间后向进程发送信号, 强制终止超时的命令。

**语法**

```bash
timeout [选项] 时长 命令 [参数...]
```

**完整参数表**

| 参数 | 长格式 | 含义 |
|---|---|---|
| `-s 信号` | `--signal=信号` | 超时后发送的信号 (默认 SIGTERM) |
| `-k 时长` | `--kill-after=时长` | 发送 -s 信号后再等待若干秒, 然后发送 SIGKILL |
| `-v` | `--verbose` | 超时后打印诊断信息 |
| `--preserve-status` | | 若超时, 使用进程自身的退出码而非 timeout 的 124 |
| `--foreground` | | 不在后台计时 (允许进程读取终端) |

**时长格式**: `NUMBER[SUFFIX]`, 后缀可为 `s`(秒, 默认)、`m`(分)、`h`(时)、`d`(天)

```bash
# 限制命令最多运行 5 秒
timeout 5 sleep 10
echo $?  # 输出: 124 (timeout 专用退出码, 表示命令被超时终止)

timeout 5 sleep 3
echo $?  # 输出: 0 (命令正常结束, 未超时)

# 使用分钟单位
timeout 2m ./database_backup.sh

# -s: 指定超时信号 (默认 SIGTERM, 可被进程捕获忽略)
timeout -s SIGKILL 10 ./stubborn_process.sh  # 强制杀死

# -k: 组合信号策略 (先发 SIGTERM 给进程机会清理, 再发 SIGKILL 强杀)
timeout -s SIGTERM -k 5s 30s ./app.sh
# 逻辑: 30s 后发 SIGTERM, 若进程仍在运行, 再等 5s 后发 SIGKILL

# --preserve-status: 透传进程的退出码 (用于脚本中区分超时与正常失败)
timeout --preserve-status 5 bash -c 'exit 42'
echo $?  # 输出: 42 (保留了 bash 的退出码, 而非 124)

# -v: 显示超时诊断
timeout -v 2 sleep 10
# 输出: timeout: sending signal TERM to command 'sleep'

# 实际应用: HTTP 请求超时
timeout 10 curl -s https://api.example.com/data
if [ $? -eq 124 ]; then
    echo "请求超时 (>10s)"
fi

# 嵌套 timeout: 宽松超时 + 强制杀死保底
timeout -s INT -k 3s 60s ./data_process.sh
```

---

### 4.4 缓冲控制: `stdbuf`

`stdbuf` 通过预加载 `libstdbuf.so` 修改命令的标准流缓冲模式, 解决管道中的**数据传输延迟 (Buffering Latency)** 问题。

**语法**

```bash
stdbuf [选项] 命令 [参数...]
```

**缓冲模式参数**

| 参数 | 模式 | 含义 |
|---|---|---|
| `-i 模式` | stdin | 修改标准输入缓冲 |
| `-o 模式` | stdout | 修改标准输出缓冲 |
| `-e 模式` | stderr | 修改标准错误缓冲 |

**模式值**

| 值 | 含义 |
|---|---|
| `0` | 无缓冲 (Unbuffered): 每次写入立即传递, 性能最低, 实时性最高 |
| `L` | 行缓冲 (Line-buffered): 遇换行符刷新, 适合日志/管道场景 |
| `B` 或 `SIZE` | 全缓冲 (Block-buffered): 积累到指定大小后刷新, 吞吐量最高 |

```bash
# 核心问题演示: 为什么管道中日志会延迟?
# grep 检测到 stdout 不是终端时, 自动切换为全缓冲 (4096 字节块)
tail -f /var/log/syslog | grep "error"   # 日志会积累 4KB 才显示!

# 解决方案: 强制 grep 的 stdout 为行缓冲
tail -f /var/log/syslog | stdbuf -oL grep "error"  # 每行立即输出

# 更激进: 完全无缓冲 (适用于单字符级实时传输)
tail -f /var/log/app.log | stdbuf -o0 grep --color "ERROR"

# Python 脚本默认全缓冲, 导致实时监控失效
python3 monitor.py | grep "alert"  # 输出可能延迟数秒

# 三种解决方式:
# 方式 1: stdbuf
stdbuf -oL python3 monitor.py | grep "alert"

# 方式 2: python -u (无缓冲模式, 等价于设置 PYTHONUNBUFFERED=1)
python3 -u monitor.py | grep "alert"

# 方式 3: PYTHONUNBUFFERED 环境变量
PYTHONUNBUFFERED=1 python3 monitor.py | grep "alert"

# 修改 stdin 缓冲: 某些需要逐字符处理输入的程序
stdbuf -i0 ./interactive_tool

# 同时修改多个流
stdbuf -i0 -oL -e0 ./app.sh  # stdin 无缓冲, stdout 行缓冲, stderr 无缓冲

# 验证缓冲效果 (对比实验)
# 无 stdbuf: awk 每 4KB 输出一次
yes "test line" | awk '{print NR": "$0}' | head -c 100

# 有 stdbuf: awk 每行输出一次
yes "test line" | stdbuf -oL awk '{print NR": "$0}' | head -c 100
```

**缓冲模式性能与实时性对比**

| 模式 | 系统调用频率 | 吞吐量 | 实时性 | 适用场景 |
|---|---|---|---|---|
| 无缓冲 (Unbuffered, 0) | 最高 | 最低 | 最高 | 实时日志、调试、单字符交互 |
| 行缓冲 (Line-buffered, L) | 中等 | 中等 | 高 | 日志管道、grep 过滤 |
| 全缓冲 (Block-buffered, B) | 最低 | 最高 | 最低 | 大文件处理、批量数据转换 |

---

## 5. 环境隔离与根目录切换

### 5.1 根目录切换: `chroot`

`chroot` (Change Root) 将进程的文件系统根目录 `/` 更改为指定目录, 在该目录之外的文件系统对进程完全不可见, 形成**文件系统监狱 (Filesystem Jail)**。

**语法**

```bash
chroot [选项] 新根目录 [命令 [参数...]]
```

| 参数 | 长格式 | 含义 |
|---|---|---|
| `--userspec=用户:组` | | 以指定用户和组运行命令 |
| `--groups=列表` | | 指定附加组列表 |
| `--skip-chdir` | | 不将工作目录更改为 `/` |

#### 构建最小化 chroot 环境

```bash
# 步骤 1: 创建 chroot 根目录结构
CHROOT_DIR="/srv/chroot/myenv"
mkdir -p "$CHROOT_DIR"/{bin,lib,lib64,lib/x86_64-linux-gnu,etc,tmp,proc,dev}

# 步骤 2: 复制所需可执行文件
cp /bin/bash "$CHROOT_DIR/bin/"
cp /bin/ls "$CHROOT_DIR/bin/"
cp /bin/cat "$CHROOT_DIR/bin/"

# 步骤 3: 核心 - 补齐动态库依赖 (Library Dependency Resolution)
# 使用 ldd 查看程序依赖的共享库
ldd /bin/bash
# 输出:
#   linux-vdso.so.1 (0x00007ffd...)  ← 内核虚拟库, 无需复制
#   libtinfo.so.6 => /lib/x86_64-linux-gnu/libtinfo.so.6
#   libc.so.6 => /lib/x86_64-linux-gnu/libc.so.6
#   /lib64/ld-linux-x86-64.so.2 (动态链接器本身)

# 自动化复制库依赖的脚本函数
copy_with_deps() {
    local binary="$1"
    local dest="$CHROOT_DIR"
    
    # 复制二进制文件本身
    cp "$binary" "$dest/bin/"
    
    # 复制所有动态库依赖
    ldd "$binary" | awk '/=>/ {print $3}' | while read lib; do
        [ -f "$lib" ] || continue
        lib_dir="$dest$(dirname $lib)"
        mkdir -p "$lib_dir"
        cp "$lib" "$lib_dir/"
    done
    
    # 复制动态链接器
    local linker=$(ldd "$binary" | grep 'ld-linux' | awk '{print $1}')
    mkdir -p "$dest$(dirname $linker)"
    cp "$linker" "$dest/$linker"
}

copy_with_deps /bin/bash
copy_with_deps /bin/ls

# 步骤 4: 挂载必要的伪文件系统 (proc, dev)
mount -t proc proc "$CHROOT_DIR/proc"
mount --bind /dev "$CHROOT_DIR/dev"
# 卸载时: umount "$CHROOT_DIR/proc" && umount "$CHROOT_DIR/dev"

# 步骤 5: 进入 chroot 环境
sudo chroot "$CHROOT_DIR" /bin/bash
# 在 chroot 内: ls / 只能看到我们创建的目录结构

# 以特定用户运行 (更安全)
sudo chroot --userspec=nobody:nogroup "$CHROOT_DIR" /bin/bash

# 步骤 6: 验证隔离效果
# 在 chroot 内:
ls /etc/passwd  # 若我们没有复制, 则文件不存在
cat /proc/1/cmdline  # 若没有挂载 /proc, 则无法访问

# 退出 chroot 环境
exit  # 或 Ctrl+D
```

#### 自动化库依赖检查工具

```bash
# 使用 debootstrap 创建标准 Debian/Ubuntu chroot 环境 (推荐)
sudo apt install debootstrap
sudo debootstrap --arch=amd64 bookworm "$CHROOT_DIR" https://deb.debian.org/debian/

# 进入完整的 Debian chroot 环境
sudo chroot "$CHROOT_DIR" /bin/bash
# 此时拥有完整的 Debian 用户空间, 可以 apt install 软件包

# 使用 systemd-nspawn (更现代的 chroot 替代品)
sudo systemd-nspawn -D "$CHROOT_DIR"          # 基础容器
sudo systemd-nspawn -D "$CHROOT_DIR" --boot   # 启动完整 init
```

#### chroot 的局限性与安全考量

```bash
# chroot 的核心限制:
# 1. 仅隔离文件系统视图, 不隔离进程命名空间
#    chroot 内可以看到宿主机的所有进程 (若挂载了 /proc)
# 2. 不隔离网络命名空间
#    chroot 内可以访问宿主机网络
# 3. root 用户可以轻易越狱 (chroot escape)

# chroot 越狱演示原理 (root 用户):
# 1. mkdir("foo") 创建新目录
# 2. chroot("foo") 再次改变根目录
# 3. for 循环 chdir("..") 直到到达真正的根
# 4. chroot(".") 将根切换回去
# 这就是为何现代容器技术使用 namespace + seccomp + cgroups 而非单纯 chroot

# 生产环境应使用 namespace 隔离 (Docker/LXC 的底层机制)
unshare --mount --pid --net --uts --ipc --fork chroot "$CHROOT_DIR" /bin/bash
# unshare 创建新的命名空间 (Namespace), 实现真正隔离
```

---

## 6. Shell 行为选项与别名

### 6.1 Shell 选项控制: `set`

`set` 是 Bash 内置命令, 用于设置或取消 Shell 选项标志 (Shell Flags) 及位置参数 (Positional Parameters)。

**语法**

```bash
set [+/-选项] [--] [参数...]
set -o 选项名
set +o 选项名
```

**规则**: `-` 开启选项, `+` 关闭选项 (与直觉相反, 这是历史遗留设计)。

```bash
# 查看所有 Shell 选项当前状态
set -o
# 输出: allexport       off
#        braceexpand     on
#        emacs           on
#        errexit         off
#        ...

# 生产脚本的黄金开头 (防御性编程三件套)
set -euo pipefail
# -e (errexit): 任何命令失败 (退出码非 0) 立即退出脚本
# -u (nounset): 引用未定义变量时立即报错退出
# -o pipefail: 管道中任一命令失败, 整个管道视为失败

# 详细演示各选项效果:

# -e: 遇错即止
set -e
false            # 退出码 1
echo "不会执行到这里"   # 脚本在上一行已退出

# -u: 未定义变量报错
set -u
echo $UNDEFINED_VAR
# 输出: bash: UNDEFINED_VAR: unbound variable

# -o pipefail: 管道失败传播
set -o pipefail
false | true
echo $?  # 不开启时: 0 (只看最后命令); 开启后: 1 (检测到 false 失败)

# -x (xtrace): 调试模式, 执行前打印每条命令 (PS4 前缀)
set -x
ls /tmp
# 输出: + ls /tmp  ← '+' 是 PS4 默认值
set +x  # 关闭调试

# -n (noexec): 语法检查模式, 只解析不执行 (用于脚本语法验证)
bash -n script.sh  # 检查脚本语法而不运行

# -v (verbose): 读取时打印每行输入
set -v
echo "test"  # 先打印 echo "test" 再执行

# 修改位置参数 (Positional Parameters)
set -- "arg1" "arg2" "arg3"
echo $1  # 输出: arg1
echo $@  # 输出: arg1 arg2 arg3
echo $#  # 输出: 3
```

---

### 6.2 扩展 Shell 选项: `shopt`

`shopt` (Shell Options) 控制 Bash 特有的扩展行为, 是 `set` 的功能补充。

**语法**

```bash
shopt [-pqsu] [选项名...]
```

| 参数 | 含义 |
|---|---|
| `-s` | 开启 (Set) 选项 |
| `-u` | 关闭 (Unset) 选项 |
| `-q` | 静默模式, 仅返回退出码 |
| `-p` | 以可重用格式打印 |

```bash
# 查看所有 shopt 选项状态
shopt

# 查看特定选项
shopt globstar histappend

# 常用选项详解:

# extglob: 启用扩展 glob 模式 (Extended Glob)
shopt -s extglob
ls !(*.txt)         # 匹配所有非 .txt 文件
ls +(foo|bar)*      # 匹配以 foo 或 bar 开头的文件
rm -f !(keep_this)  # 删除除 keep_this 外的所有文件

# globstar: 启用 ** 递归匹配所有目录
shopt -s globstar
ls **/*.py          # 递归列出所有 .py 文件 (等价于 find . -name "*.py")
wc -l **/*.c        # 统计所有 C 源文件行数

# nullglob: glob 不匹配时返回空字符串而非原始模式
shopt -s nullglob
for f in /tmp/*.xyz; do  # 若无 .xyz 文件, 循环体不执行 (而非将模式串作为参数)
    echo "$f"
done

# dotglob: glob 模式包含以 . 开头的隐藏文件
shopt -s dotglob
ls *    # 包含 .bashrc, .profile 等
shopt -u dotglob  # 关闭

# histappend: 退出时追加历史而非覆盖 (多 Shell 实例并发时保留所有历史)
shopt -s histappend

# cdspell: cd 命令拼写纠正
shopt -s cdspell
cd /hme  # 自动纠正为 /home

# autocd: 输入目录名自动 cd 进入 (无需输入 cd)
shopt -s autocd
/tmp    # 等价于 cd /tmp

# nocaseglob: 大小写不敏感的 glob 匹配
shopt -s nocaseglob
ls *.TXT  # 同时匹配 .txt, .TXT, .Txt

# checkwinsize: 每次命令执行后更新 LINES/COLUMNS (终端大小改变后自动适应)
shopt -s checkwinsize  # 通常在 ~/.bashrc 中开启
```

---

### 6.3 命令别名: `alias` 与 `unalias`

**语法**

```bash
alias [名称[=值] ...]
unalias [-a] [名称...]
```

```bash
# 查看所有已定义的别名
alias

# 定义别名
alias ll='ls -alF --color=auto'
alias la='ls -A'
alias grep='grep --color=auto'
alias ..='cd ..'
alias ...='cd ../..'

# 带参数的别名技巧 (别名不支持参数, 需用函数代替)
alias mkcd='mkdir -p "$1" && cd "$1"'  # 错误! 别名不处理参数
# 正确做法: 使用函数
mkcd() { mkdir -p "$1" && cd "$1"; }

# 安全别名 (防止误操作)
alias rm='rm -i'      # 删除前确认
alias cp='cp -i'      # 覆盖前确认
alias mv='mv -i'      # 覆盖前确认

# 查看特定别名定义
alias ll
# 输出: alias ll='ls -alF --color=auto'

# 临时绕过别名 (使用绝对路径或 command 内置)
\rm file.txt          # 反斜杠绕过别名
command rm file.txt   # command 内置跳过别名/函数查找
/bin/rm file.txt      # 绝对路径直接调用

# 删除别名
unalias ll
unalias -a  # 删除所有别名

# 持久化别名: 写入 ~/.bashrc 或 ~/.bash_aliases
echo "alias ll='ls -alF --color=auto'" >> ~/.bashrc

# 若使用 ~/.bash_aliases, 需在 ~/.bashrc 中加载它:
# if [ -f ~/.bash_aliases ]; then . ~/.bash_aliases; fi
```

---

### 6.4 提示符深度定制: `PS1` 到 `PS4`

Bash 提供四个提示符变量, 分别用于不同场景。

| 变量 | 触发时机 | 默认值 |
|---|---|---|
| `PS1` | 主提示符, 每次等待命令输入前显示 | `\s-\v\$` |
| `PS2` | 多行命令的续行提示符 | `>` |
| `PS3` | `select` 语句的菜单选择提示符 | `#?` |
| `PS4` | `set -x` 调试模式下每行命令的前缀 | `+` |

**PS1 转义序列完整参考**

```bash
# 时间与日期
\d   # 日期: "Mon May 12"
\t   # 时间 (24h): "10:30:00"
\T   # 时间 (12h): "10:30:00"
\@   # 时间 (12h am/pm): "10:30 AM"
\D{格式}  # strftime 格式自定义: \D{%Y-%m-%d %H:%M:%S}

# 用户与主机
\u   # 用户名 (username)
\h   # 主机名 (不含域名): "myserver"
\H   # 完整主机名 (含域名): "myserver.example.com"

# 路径
\w   # 完整工作目录 ($HOME 显示为 ~)
\W   # 仅当前目录名 (不含完整路径)

# Shell 信息
\s   # Shell 名称: "bash"
\v   # Bash 版本: "5.1"
\V   # Bash 完整版本: "5.1.16"
\!   # 命令在历史中的编号
\#   # 当前 Shell 会话的命令序号
\j   # 当前 Shell 的后台作业数

# 权限标识
\$   # root 显示 "#", 其他用户显示 "$"

# 格式控制
\n   # 换行
\r   # 回车
\\   # 反斜杠字面量
\[   # 非打印字符序列开始 (ANSI 颜色等必须用此包裹, 避免光标位置计算错误)
\]   # 非打印字符序列结束

# ANSI 颜色代码
# 格式: \[\033[颜色代码m\]文本\[\033[0m\]
# 常用颜色: 30=黑 31=红 32=绿 33=黄 34=蓝 35=紫 36=青 37=白
# 字体: 0=重置 1=加粗 4=下划线 7=反色
```

```bash
# 简洁单行提示符 (带颜色)
PS1='\[\033[01;32m\]\u@\h\[\033[00m\]:\[\033[01;34m\]\w\[\033[00m\]\$ '
# 效果: user@hostname:/current/path$

# 双行专业提示符 (包含时间、路径、git 分支)
PS1='\[\033[0;36m\][\D{%H:%M:%S}]\[\033[0m\] \[\033[01;34m\]\w\[\033[0m\]$(
    git branch 2>/dev/null | grep "^*" | sed "s/* /\[\033[0;33m\] (/; s/$/)\[\033[0m\]/"
)\n\[\033[01;32m\]\u@\h\[\033[0m\] \$ '

# root 用户特殊提示 (红色警告)
if [ "$(id -u)" -eq 0 ]; then
    PS1='\[\033[01;31m\][\u@\h \W]#\[\033[0m\] '  # 红色 root 提示符
fi

# PS2: 多行输入的续行提示 (用于 if/for/引号未闭合等情况)
PS2='\[\033[0;33m\]→ \[\033[0m\]'
# 效果: 输入 if true; then 后回车, 下一行显示 "→ "

# PS3: select 菜单提示符
PS3="请选择操作 [1-3]: "
select option in "安装" "卸载" "退出"; do
    case $option in
        安装) echo "执行安装...";;
        卸载) echo "执行卸载...";;
        退出) break;;
    esac
done

# PS4: 调试前缀 (增强版: 显示文件名和行号)
PS4='+(${BASH_SOURCE}:${LINENO}): ${FUNCNAME[0]:+${FUNCNAME[0]}(): }'
set -x
my_func() { echo "in function"; }
my_func
# 输出: +(script.sh:3): my_func(): echo 'in function'
set +x
```

---

## 7. 多维度对比表格

### 7.1 `printenv` vs `set` vs `env` 功能对比

| 特性 | `printenv` | `set` (无参数) | `env` (无参数) |
|---|---|---|---|
| 输出内容 | 已导出的环境变量 | 所有变量 + Shell 函数 + 特殊变量 | 已导出的环境变量 |
| 输出格式 | `KEY=VALUE` | `KEY='VALUE'` (带引号, 可 source) | `KEY=VALUE` |
| 包含 Shell 函数 | 否 | 是 | 否 |
| 包含 Shell 局部变量 | 否 | 是 | 否 |
| 包含特殊变量 (`$?`, `$$`) | 否 | 是 | 否 |
| 可运行命令 | 否 | 否 | 是 |
| 是否 Shell 内置 | 否 (外部命令) | 是 (内置) | 否 (外部命令) |
| 子进程可用 | 是 | 否 (需 source) | 是 |
| 适用场景 | 查询/脚本中获取变量值 | 调试 Shell 状态、查看函数 | 隔离环境运行程序 |

### 7.2 Login Shell vs Non-login Shell 配置加载对照

| 加载文件 | Login Shell (交互式) | Non-login Shell (交互式) | 非交互式 Shell |
|---|---|---|---|
| `/etc/environment` | ✅ (PAM 加载) | ✅ (PAM 加载) | 视 PAM 配置 |
| `/etc/profile` | ✅ | ❌ | ❌ |
| `/etc/profile.d/*.sh` | ✅ (由 /etc/profile 调用) | ❌ | ❌ |
| `/etc/bash.bashrc` | 视发行版 | ✅ (Debian/Ubuntu) | ❌ |
| `~/.bash_profile` | ✅ (优先) | ❌ | ❌ |
| `~/.bash_login` | ✅ (若无 bash_profile) | ❌ | ❌ |
| `~/.profile` | ✅ (若前两者均无) | ❌ | ❌ |
| `~/.bashrc` | ✅ (由 bash_profile source) | ✅ | ❌ |
| `$BASH_ENV` 指定文件 | ❌ | ❌ | ✅ |
| `~/.bash_logout` | ✅ (退出时) | ❌ | ❌ |

**触发条件速查**

| 场景 | Shell 类型 |
|---|---|
| `ssh user@host` | Login + Interactive |
| `su - user` | Login + Interactive |
| 图形桌面打开终端窗口 | Non-login + Interactive |
| `bash script.sh` | Non-login + Non-interactive |
| cron job | Non-login + Non-interactive |
| `screen` / `tmux` 新窗口 | Non-login + Interactive |
| `su user` (不带 `-`) | Non-login + Interactive |

### 7.3 Nice 值 vs 内核调度优先级对应关系

| Nice 值 | 内核 PR 值 (top 中显示) | 相对权重 (CFS 调度器) | 谁可设置 |
|---|---|---|---|
| -20 | 0 | 最高 (~88519 权重单位) | root only |
| -15 | 5 | 极高 | root only |
| -10 | 10 | 较高 | root only |
| -5 | 15 | 略高 | root only |
| **0** | **20** | **默认 (1024)** | 所有用户 |
| 5 | 25 | 略低 | 所有用户 |
| 10 | 30 | 较低 (~335 权重单位) | 所有用户 |
| 15 | 35 | 低 | 所有用户 |
| 19 | 39 | 最低 (~15 权重单位) | 所有用户 |

> **注意**: Nice 值与权重的关系是非线性的。CFS (Completely Fair Scheduler) 使用公式 $\text{weight} = \frac{1024}{1.25^{\text{nice}}}$ 近似计算。Nice 值每降低 1, 获得约 10% 更多 CPU 时间。

### 7.4 Buffered vs Unbuffered (stdbuf 前后对比)

| 维度 | 全缓冲 (Block-buffered) | 行缓冲 (Line-buffered) | 无缓冲 (Unbuffered) |
|---|---|---|---|
| 触发刷新条件 | 缓冲区满 (默认 4096~8192B) | 遇 `\n` 换行符 | 每次写入立即刷新 |
| `write()` 系统调用频率 | 最低 | 中等 | 最高 |
| CPU/IO 效率 | 最高 | 中等 | 最低 |
| 管道实时性 | 最差 (延迟数秒) | 好 (逐行) | 最好 (逐字节) |
| 适用场景 | 大文件批量处理, `sort`, `awk` 批处理 | 实时日志过滤, `grep` 管道 | 调试器, 进度条, 交互程序 |
| stdbuf 设置 | `stdbuf -oB` 或默认 | `stdbuf -oL` | `stdbuf -o0` |
| 等效 Python | 默认 (`sys.stdout`) | `print(flush=True)` | `python3 -u` |

---

## 8. 附录: 本章技术溯源归纳

### 8.1 关键路径图谱 (Key Path Atlas)

```
环境配置文件体系:
/
├── etc/
│   ├── environment          # PAM 基础环境变量 (非 Shell 脚本, 最先加载)
│   ├── profile              # 系统全局 Login Shell 配置入口
│   ├── profile.d/           # 模块化 profile 片段 (由 /etc/profile 遍历加载)
│   │   ├── bash_completion.sh
│   │   ├── golang.sh
│   │   └── *.sh
│   ├── bash.bashrc          # 系统全局交互式 Shell 配置 (Debian/Ubuntu)
│   ├── bash_completion      # Bash Tab 补全主配置
│   ├── shells               # 系统允许使用的 Shell 列表
│   ├── passwd               # 用户信息 (含 Home 目录、默认 Shell)
│   └── ld.so.conf.d/        # 动态链接器库路径配置
│
~/ (用户主目录)
├── .bash_profile            # 用户 Login Shell 配置 (最高优先级)
├── .bash_login              # 用户 Login Shell 备选
├── .profile                 # 用户 Login Shell 备选 (sh 兼容)
├── .bashrc                  # 用户交互式 Shell 核心配置
├── .bash_aliases            # 别名文件 (需在 .bashrc 中 source)
├── .bash_history            # 命令历史文件
└── .bash_logout             # Login Shell 退出时执行

运行时内存接口 (/proc 虚拟文件系统):
/proc/
├── self/
│   ├── environ              # 当前进程的环境变量快照 (NUL 分隔)
│   ├── cmdline              # 命令行参数
│   ├── status               # 进程状态信息 (含 UID, GID, 内存使用)
│   └── fd/                  # 文件描述符
└── [PID]/
    ├── environ              # 指定进程的环境变量快照
    ├── maps                 # 内存映射 (含加载的 .so 库)
    └── limits               # 资源限制 (ulimit 设置)
```

---

### 8.2 环境变量继承链 (Environment Variable Inheritance Chain)

```
内核启动
    │
    ▼
systemd (PID 1)
    │  读取: /etc/environment (via pam_env)
    │  读取: /etc/systemd/system.conf (DefaultEnvironment=)
    │  读取: unit 文件中的 Environment= / EnvironmentFile=
    │
    ├──▶ 系统服务进程 (nginx, sshd, ...)
    │       继承 systemd 的环境 + unit 中的 Environment=
    │       注意: 这些进程通常没有 PATH, HOME 等 Shell 变量!
    │
    └──▶ getty / sshd (登录管理器)
              │
              ▼
          PAM (Pluggable Authentication Modules)
              │  pam_env.so 读取 /etc/environment → 注入基础变量
              │  pam_exec.so 可执行脚本添加变量
              │
              ▼
          login / sshd 子进程
              │  设置: USER, LOGNAME, HOME, SHELL
              │  设置: TERM, SSH_* (SSH 会话)
              │
              ▼
          Login Shell (-bash)
              │  执行: /etc/profile → /etc/profile.d/*.sh
              │  执行: ~/.bash_profile → ~/.bashrc
              │  export 的变量进入进程环境块
              │
              ├──▶ 交互式命令 (ls, grep, vim, ...)
              │       fork() + exec() 完整继承父 Shell 的环境块
              │       子进程对环境的修改不影响父 Shell
              │
              ├──▶ 子 Shell (bash -c "...", $(...), ( ))
              │       继承父 Shell 环境
              │       子 Shell 内的 export 不影响父 Shell
              │
              └──▶ 后台进程 (&, nohup)
                      继承启动时的完整环境快照
                      此后父 Shell 的 export 变更不再传播给它
```

**关键继承规则总结**

```bash
# 规则 1: fork() 创建子进程时, 完整复制父进程的环境块
#          子进程修改自身环境不影响父进程 (内存独立)

# 规则 2: 只有被 export 的变量才出现在环境块中被子进程继承
MY_LOCAL="仅当前 Shell 可见"      # Shell 变量, 不继承
export MY_ENV="子进程可见"         # 环境变量, 随 fork() 继承

# 规则 3: exec() 替换进程镜像时, 环境块被传入新程序
# (这是 Shell 启动外部命令的核心机制)

# 规则 4: 后台进程在启动瞬间获得环境快照, 之后与父进程环境解耦
export CONF="v1"
./background_job.sh &  # 它收到的 CONF=v1
export CONF="v2"       # 此变更不影响已启动的后台进程

# 规则 5: 环境变量大小有内核限制
# 单个参数: ARG_MAX / 2 (通常 128KB)
# 整个环境: ARG_MAX (通常 2MB, 通过 getconf ARG_MAX 查询)
getconf ARG_MAX
# 输出: 2097152 (2MB)
```

---

### 8.3 本章工具速查索引

| 工具 | 类别 | 核心用途 | 需要 root |
|---|---|---|---|
| `pwd` | 路径定位 | 显示当前工作目录 (`-P` 物理路径) | 否 |
| `tty` | 终端探测 | 查询控制终端设备文件 | 否 |
| `printenv` | 环境查询 | 查看已导出环境变量 | 否 |
| `env` | 环境操控 | 隔离环境运行程序 (`-i`, `-u`, `-S`) | 否 |
| `export` | 变量导出 | 将 Shell 变量标记为环境变量 | 否 |
| `unset` | 变量删除 | 删除变量或函数定义 | 否 |
| `stty` | 终端配置 | 读写终端行规程参数 | 否 (部分) |
| `nice` | 调度优先级 | 以指定 Nice 值启动进程 | 仅负值 |
| `renice` | 调度优先级 | 调整运行中进程的 Nice 值 | 仅降低 |
| `nohup` | 进程持久化 | 忽略 SIGHUP 信号 | 否 |
| `timeout` | 时间限制 | 限制命令最长运行时间 | 否 |
| `stdbuf` | 缓冲控制 | 修改 stdio 缓冲模式 | 否 |
| `chroot` | 环境隔离 | 更改进程的根目录 | 是 |
| `set` | Shell 行为 | 设置 Shell 标志与位置参数 | 否 |
| `shopt` | Shell 行为 | 控制 Bash 扩展选项 | 否 |
| `alias` | 命令别名 | 定义命令快捷别名 | 否 |
| `unalias` | 命令别名 | 删除别名定义 | 否 |
