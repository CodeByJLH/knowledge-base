# 远程协作与同步

---

## 本章教学目录

1. [远程协作的分层指针模型](#1-远程协作的分层指针模型)
2. [仓库克隆与远程源管理](#2-仓库克隆与远程源管理)
3. [远程数据拉取命令: git fetch](#3-远程数据拉取命令-git-fetch)
4. [远程数据合并命令: git pull](#4-远程数据合并命令-git-pull)
5. [远程数据推送命令: git push](#5-远程数据推送命令-git-push)
6. [非快进式拒绝的产生与解决](#6-非快进式拒绝的产生与解决)
7. [远程标签的管理与流转](#7-远程标签的管理与流转)

---

## 1. 远程协作的分层指针模型

在触碰任何一条远程命令之前, 必须先在脑海中建立起一张清晰的三维地图. 所有远程协作的混乱与误操作, 根源都是对"哪个指针在哪里, 谁能移动它"这件事没有清醒的认知.

Git 的远程协作体系由三级指针物理分层构成. 它们分别存在于不同的物理位置, 服从不同的修改权限, 并通过特定的命令触发同步.

```
============================================================
  LEVEL 3 : 远程服务器  (GitHub / GitLab 云端磁盘)
============================================================
  refs/heads/main  ──>  [Commit F]  <── 同事刚推送的新提交
                          |
                    (网络 I/O 边界)
                          |
============================================================
  LEVEL 2 : 本地远程追踪分支  (.git/refs/remotes/origin/main)
============================================================
  origin/main      ──>  [Commit D]  <── 只读镜像, 上次 fetch 后的快照
                          |
               (git merge / git rebase 整合边界)
                          |
============================================================
  LEVEL 1 : 本地分支  (.git/refs/heads/main)
============================================================
  main             ──>  [Commit E]  <── 你在本地 commit 的可写指针
============================================================
```

理解这张图的关键在于三条铁律:

**铁律一: 本地分支 (Local Branch) 是你的工作指针.**
它物理存储于 `.git/refs/heads/main`. 每次你执行 `git commit`, 这个指针就向前挪动一格, 指向你新建的提交对象. 它完全属于你, 你可以随意操控.

**铁律二: 远程追踪分支 (Remote-Tracking Branch) 是只读的本地镜像缓存.**
`origin/main` 物理存储于 `.git/refs/remotes/origin/main`. 它不是远端的"直播", 而是一张"截图" — 记录的是你上一次与远端通信时, 远端 `main` 分支所在的提交位置. 这个指针不受你的 `git commit` 影响, 你永远无法直接在它上面提交代码. 它的唯一移动时机, 是当你执行 `git fetch` 或 `git pull` 时, 由 Git 系统自动将其更新至远端的最新位置.

**铁律三: 远程服务器分支是真实数据的权威来源.**
它物理存在于 GitHub 或 GitLab 的服务器磁盘上, 你无法直接操纵它的指针. 你与它交互的唯一合法通道是 `git push`(向它写入) 和 `git fetch`(从它读取).

---

## 2. 仓库克隆与远程源管理

### 2.1 git clone 基础与内部四步动作

`git clone` 是你加入一个已有项目时执行的第一条命令. 它的表面功能是"复制远程仓库", 但在这个动作背后, Git 内部串行执行了四个隐式步骤, 每一步都至关重要.

```bash
git clone <url> [local_dir]

# 示例: 将远端仓库克隆到当前目录下的 my-project 子目录
git clone https://github.com/org/repo.git my-project
```

**Git 内部的四步隐式动作:**

**第一步: 初始化本地空仓库.**
Git 在目标目录下执行等价于 `git init` 的操作, 创建完整的 `.git/` 目录结构, 包括 `objects/`, `refs/`, `HEAD` 等骨架文件. 此时仓库是空的.

**第二步: 自动将远端 URL 注册为别名 `origin`.**
Git 将你提供的 URL 写入 `.git/config` 文件, 并将其命名为 `origin`. 这是一个约定俗成的默认名称, 代表"这个项目的主要远端来源". 这也是你后续执行 `git push origin` 或 `git fetch origin` 时, `origin` 这个词的物理来源.

**第三步: 全量下载历史对象.**
Git 通过 Smart HTTP 或 SSH 协议, 与远端服务器握手协商, 将远端仓库中的全部 commit 对象, tree 对象和 blob 对象(即完整的历史数据)下载到本地 `.git/objects/` 目录中. 对于历史悠久的大型仓库, 这一步消耗的时间最长.

**第四步: 在本地物理创建远程追踪分支, 并自动切出本地工作分支.**
Git 根据下载到的远端引用数据, 在 `.git/refs/remotes/origin/` 下创建所有远程追踪分支(如 `origin/main`, `origin/develop` 等). 随后, Git 检查远端的默认分支(通常是 `main`), 在 `.git/refs/heads/main` 下创建同名本地分支, 将其指针与 `origin/main` 对齐, 并自动执行 `checkout`, 将你的工作区切换到 `main` 分支上.

---

### 2.2 git clone 进阶参数

#### `--depth <depth>`: 浅克隆

```bash
git clone --depth 1 https://github.com/torvalds/linux.git
```

**动作原理:** `--depth 1` 指令 Git 仅下载最新一次提交的快照数据, 以及构成该快照所需的 tree 和 blob 对象. 所有更早的历史提交链都被截断, 不下载到本地. 对于一个拥有数十年历史, 体积高达数 GB 的巨型代码库(如 Linux 内核), 普通克隆可能耗时数十分钟, 而 `--depth 1` 可将下载时间压缩到数十秒内. 这在 CI/CD 流水线中极其常见, 因为持续集成环境通常只需要最新的代码快照来编译和测试.

**历史断层限制:** 浅克隆的代价是历史不完整. 由于早期 commit 对象根本不在本地, 你将无法执行 `git log` 查看完整历史, 无法 `git bisect` 进行历史二分排查, 也无法基于任意旧 commit 创建分支.

**通过 `--unshallow` 恢复全量历史:**

```bash
# 在浅克隆仓库中执行此命令, Git 会补充下载全部缺失的历史对象
git fetch --unshallow
```

执行后, 本地仓库将从浅克隆状态升级为完整的标准仓库, 拥有全部历史数据.

---

#### `--single-branch`: 单分支克隆

```bash
git clone --single-branch --branch develop https://github.com/org/repo.git
```

**动作原理:** 默认的 `git clone` 会下载远端所有分支的对象数据, 并在本地创建对应的全套远程追踪分支. `--single-branch` 参数告知 Git, 只需下载 `--branch` 所指定的那一条分支的历史对象, 其他分支的数据一律拒绝下载. 这对于分支数量众多的大型项目非常有用, 可以显著减少克隆时间和本地磁盘占用.

`--single-branch` 通常与 `--depth` 联合使用, 以达到最大化的下载速度:

```bash
git clone --depth 1 --single-branch --branch main https://github.com/org/repo.git
```

---

### 2.3 git remote 远程源管理

`git remote` 是管理本地仓库与远端服务器之间"通信录"的专用命令. 每一条远程源记录, 本质上都是 `.git/config` 文件中一段 `[remote "name"]` 配置块.

#### `git remote -v` / `git remote --verbose`: 查看所有远程源

```bash
git remote -v
```

**输出示例:**

```
origin  https://github.com/my-org/repo.git (fetch)
origin  https://github.com/my-org/repo.git (push)
upstream  https://github.com/original-author/repo.git (fetch)
upstream  https://github.com/original-author/repo.git (push)
```

`-v` 参数(即 `--verbose`)会展示每个远程源别名对应的 Fetch URL 和 Push URL. 注意它们默认是同一个地址, 但 Git 允许将它们设置为不同的地址(后文将介绍). 括号内的 `(fetch)` 和 `(push)` 是标注这条 URL 用于哪种操作的标签, 并非两条独立记录.

---

#### `git remote add <name> <url>`: 手动绑定新远程源

```bash
git remote add upstream https://github.com/original-author/repo.git
```

**双远程源架构的工程场景:**

在开源项目协作中, 标准工作模式是: 先将原作者的官方仓库(upstream)Fork 一份到自己的 GitHub 账号下(origin), 再克隆自己的 Fork 到本地. 此时本地仓库只有 `origin` 一个远程源, 指向自己的 Fork.

为了能随时同步原作者发布的新代码, 需要手动添加第二个远程源:

```bash
# 克隆自己的 Fork (origin 自动建立)
git clone https://github.com/my-account/repo.git

# 手动绑定原作者的官方库为 upstream
git remote add upstream https://github.com/original-author/repo.git

# 验证双远程源已建立
git remote -v
```

此后, 你的工作流变为: 从 `upstream` 拉取官方最新进展, 在本地整合后推送到自己的 `origin`, 再通过 Pull Request 向 `upstream` 贡献代码.

---

#### `git remote rename <old> <new>`: 为远程源更换别名

```bash
# 将 origin 重命名为 github
git remote rename origin github
```

**底层动作:** Git 修改 `.git/config` 中的 `[remote "origin"]` 配置块头部, 将其改写为 `[remote "github"]`, 同时将 `.git/refs/remotes/origin/` 目录整体重命名为 `.git/refs/remotes/github/`. 所有相关的上游追踪配置也会自动更新.

---

#### `git remote set-url [--push] <name> <new_url>`: 修改远程源 URL

```bash
# 将 origin 的 Fetch 和 Push URL 统一修改为新地址
git remote set-url origin https://github.com/new-org/repo.git

# 仅修改 Push URL, 保持 Fetch URL 不变
git remote set-url --push origin git@github.com:new-org/repo.git
```

**分离 Fetch/Push 权限通道的工程意义:**

在某些企业安全架构中, 代码的读取通道和写入通道需要使用不同的协议或凭证. 例如, CI 构建节点只需要 Fetch 权限, 使用 HTTPS + 只读 Token 即可; 而开发者的推送操作需要更高权限, 使用 SSH Key. 通过 `--push` 参数, 可以单独为 Push 操作配置一个不同的 URL, 实现读写通道的权限分离.

```bash
# Fetch 使用 HTTPS (只读 Token)
git remote set-url origin https://readonly-token@github.com/org/repo.git

# Push 使用 SSH (写入权限)
git remote set-url --push origin git@github.com:org/repo.git
```

---

## 3. 远程数据拉取命令: git fetch

### 3.1 基础用法

```bash
# 从指定远程源拉取所有最新改动
git fetch origin

# 只拉取指定远程源的某一条具体分支
git fetch origin main
```

`git fetch origin` 的动作是: 联网连接 `origin` 对应的 URL, 询问远端"有哪些 commit 对象是我本地还没有的", 将这些缺失的对象下载到本地 `.git/objects/` 中, 然后将本地的远程追踪分支指针(如 `origin/main`)向前移动到远端当前的最新位置.

---

### 3.2 核心进阶参数

#### `--all`: 一次性拉取所有远程源

```bash
git fetch --all
```

如果你的本地仓库配置了多个远程源(例如 `origin` 和 `upstream`), 执行 `git fetch --all` 会依次与每一个远程源通信, 将所有源的最新数据全部下载到本地, 并更新对应的全套远程追踪分支. 这在"同步上游官方进展"的工作流中非常常用.

---

#### `-p` / `--prune`: 清除本地过期的远程追踪分支

```bash
git fetch -p
git fetch --prune
# 两条命令完全等价
```

**过期分支的产生机制:**

想象这样一个场景: 你的同事在 GitHub 网页上完成了 feature/login 分支的代码合并, 随手点击了"Delete branch"按钮, 将这个分支从远端服务器上删除了. 此时你在本地执行 `git branch -r` 查看远程追踪分支列表, 会发现 `origin/feature/login` 仍然赫然在目.

**为什么本地还能看到它?** 因为 `origin/feature/login` 这个只读镜像是一个存储在 `.git/refs/remotes/origin/feature/login` 文件中的本地指针. 远端删除分支这一事件根本不会主动通知你的本地 Git. 你本地的镜像文件在没有人主动清理的情况下会永久残留.

`git fetch -p` 的作用是: 在执行正常的对象下载和指针更新的同时, 对比远端服务器当前实际存在的分支列表与本地 `.git/refs/remotes/` 中记录的分支列表, 找出那些"在远端已经消亡, 但本地镜像仍然存在"的过期追踪分支, 将其对应的本地文件物理删除.

执行完毕后, 终端会明确告知你哪些过期分支被清除:

```
x [deleted]         origin/feature/login
x [deleted]         origin/hotfix/bug-123
```

---

### 3.3 fetch 的安全哲学底层

`git fetch` 是 Git 远程命令体系中最安全的一条, 没有之一. 理解它的安全边界, 是建立良好协作纪律的基础.

`fetch` 的操作范围被严格限定在以下两件事:

1. 从网络下载远端新增的历史对象, 写入 `.git/objects/` 目录.
2. 将对应的远程追踪分支指针(如 `origin/main`)向前移动到远端的最新提交位置.

它绝对不会做的事情:

- 不会修改你的工作区中的任何文件.
- 不会修改暂存区(Index)的任何内容.
- 不会移动任何本地分支指针(如 `main`).
- 不会触发任何形式的合并或变基操作.

这意味着, 无论远端发生了多么剧烈的变化, 执行 `git fetch` 之后, 你的工作区看起来和执行前完全一样. 你可以安心地在执行 `fetch` 后, 通过 `git log origin/main` 查看同事的新提交内容, 通过 `git diff main origin/main` 对比自己与远端的差异, 然后再理性地决定是否以及如何将这些远端更新整合到自己的本地分支中. 整个过程没有任何"意外"发生的风险.

```
fetch 之前:
  main         ──> [Commit D] <- [Commit E]  (你的本地工作)
  origin/main  ──> [Commit D]               (上次 fetch 的快照)

fetch 之后:
  main         ──> [Commit D] <- [Commit E]  (完全未动)
  origin/main  ──> [Commit F] <- [Commit G]  (更新到远端最新)
```

工作区文件没有任何变化. `main` 指针没有移动. 唯一改变的是 `origin/main` 这个只读镜像被推进到了远端的最新位置.

---

## 4. 远程数据合并命令: git pull

### 4.1 底层行为公式

`git pull` 的本质并非一条原子命令, 而是两步操作的顺序组合:

```
git pull  =  git fetch  +  隐式整合操作
```

它先执行 `git fetch`, 将远端的新对象下载到本地并更新远程追踪分支; 然后立即对当前所在的本地分支执行一次整合操作, 将刚才拉取到的远端更新并入当前工作分支. 整合策略的不同, 决定了产出的历史形态完全不同.

---

### 4.2 默认三方合并模式

```bash
git pull
# 等价于: git pull --no-rebase
```

当本地 `main` 分支与远端 `origin/main` 分支的历史发生了"分叉" — 即双方都在共同的基点之上各自产生了新的提交, 默认的 `git pull` 会触发三方合并 (Three-way Merge).

**历史分叉场景:**

```
          [Commit C] <- [Commit D]   origin/main (远端: 同事的工作)
         /
[Commit B]
         \
          [Commit E]                 main (本地: 你的工作)
```

**执行 `git pull` 后的结果:**

```
          [Commit C] <- [Commit D]
         /                          \
[Commit B]                           [Merge Commit M]  <- main
         \                          /
          [Commit E]
```

Git 以 `Commit B`(最近的共同祖先)、`Commit D`(远端最新)和 `Commit E`(本地最新)作为三方输入, 自动执行合并, 产生一个新的 Merge Commit `M`. 这条 Merge Commit 本身没有任何业务价值, 它的存在纯粹是为了记录"在这个时间点发生了一次合并". 当这种操作在团队中频繁发生时, 项目的 `git log --graph` 会呈现出密密麻麻的交叉网状结构, 极难阅读和追溯.

---

### 4.3 线性变基模式 (企业级首选)

```bash
git pull --rebase
```

`--rebase` 参数将整合策略从三方合并替换为变基. 其底层流转过程可以拆解为精确的四个物理动作:

**第一步: 执行 fetch.**
Git 先连网下载远端的新提交对象, 并将 `origin/main` 指针更新到远端最新位置(假设为 `Commit D`).

```
origin/main ──> [Commit D]   (刚 fetch 到的远端最新状态)
main        ──> [Commit E]   (你本地尚未推送的提交)
```

**第二步: 摘下本地提交.**
Git 将当前分支 `main` 上所有"在 `origin/main` 之后产生的、尚未推送到远端的本地提交"(即 `Commit E`)从历史链上物理"摘下来", 暂存到内部的 patch 队列中. 此时 `main` 指针被临时重置到与 `origin/main` 相同的位置(`Commit D`).

```
origin/main ──> [Commit D]
main        ──> [Commit D]   (临时对齐到远端最新)
[Commit E]  在内存 patch 队列中等待嫁接
```

**第三步: 推进本地分支指针.**
`main` 现在与 `origin/main` 完全对齐, 工作区内容更新为远端最新状态.

**第四步: 嫁接本地提交.**
Git 将 patch 队列中的本地提交(`Commit E`)重新逐一应用到 `Commit D` 的后面. 这个过程会为 `Commit E` 生成一个新的提交对象(`Commit E'`), 因为它的父提交已经从原来的 `Commit B` 变成了 `Commit D`. 提交内容(代码变更)不变, 但提交的 SHA-1 哈希值会改变.

```
最终结果:
[Commit B] <- [Commit C] <- [Commit D] <- [Commit E']
                                           ^
                                           main (一条干净的直线)
```

整个历史线呈现为绝对干净的一条直线, 没有任何多余的 Merge Commit 节点. 对于追求清晰线性历史的团队, `git pull --rebase` 是工程实践的标准首选.

**配置默认使用 rebase:**

如果不希望每次都手动追加 `--rebase` 参数, 可以通过以下命令将其设置为全局默认行为:

```bash
git config --global pull.rebase true
```

配置后, 执行裸 `git pull` 时将默认采用变基策略.

---

## 5. 远程数据推送命令: git push

### 5.1 完整语法规范

`git push` 的完整显式语法如下:

```bash
git push <remote> <local_branch>:<remote_branch>
```

冒号左边是本地分支名, 冒号右边是目标远端分支名. 这个语法明确声明了"将哪条本地分支的内容, 推送到哪条远端分支上". 大多数情况下两者同名, 因此简写形式被广泛使用:

```bash
# 完整显式写法: 将本地 main 推送到远端 main
git push origin main:main

# 简写形式: 当本地与远端分支同名时, 可省略冒号后半部分
git push origin main

# 最简形式: 当当前分支已经设置了上游追踪关系时
git push
```

---

### 5.2 核心进阶参数

#### `-u` / `--set-upstream`: 建立永久上游追踪绑定

```bash
git push -u origin main
```

**`-u` 的物理意义:**

`-u` 参数在执行正常推送的同时, 额外做了一件关键的事: 在本地配置文件 `.git/config` 中, 将当前本地分支 `main` 与远端分支 `origin/main` 建立永久的上游追踪 (upstream tracking) 绑定关系.

执行后, `.git/config` 中会新增如下配置:

```ini
[branch "main"]
    remote = origin
    merge = refs/heads/main
```

这条配置的意思是: "当我在 `main` 分支上执行 `git push` 或 `git pull` 时, 默认操作的远程源是 `origin`, 默认操作的远端分支是 `main`."

绑定建立后的效果: 在 `main` 分支上, 你只需输入 `git push` 或 `git pull`, 无需再重复指定 `origin main` 这些参数, Git 会自动从配置中读取目标.

`-u` 通常只在第一次向远端推送一条新分支时使用. 此后该分支的推拉操作均无需再附加 `-u`.

---

#### `--all`: 推送所有本地分支

```bash
git push origin --all
```

该参数会遍历本地 `.git/refs/heads/` 目录下的所有分支指针, 并将所有本地分支一次性推送到 `origin` 远端. 适用于初次将一个本地多分支仓库全量同步到新建的空远端仓库的场景.

---

#### `-d` / `--delete`: 删除远端分支

```bash
git push origin -d feature/login
git push origin --delete feature/login
```

**底层动作:** 该命令向远端服务器发送一个"删除指令", 告知服务器注销并物理删除 `feature/login` 这条远端分支指针. 执行后, 远端服务器上该分支的 `refs/heads/feature/login` 文件被删除.

注意: 该命令只删除远端分支, 本地同名分支不受任何影响. 若同时需要清理本地分支, 需另行执行:

```bash
git branch -d feature/login
```

---

## 6. 非快进式拒绝的产生与解决

### 6.1 报错场景还原

你在本地完成了一个功能开发, 信心满满地执行 `git push origin main`, 却得到了如下的红色报错:

```
To https://github.com/org/repo.git
 ! [rejected]        main -> main (non-fast-forward)
error: failed to push some refs to 'https://github.com/org/repo.git'
hint: Updates were rejected because the remote contains work that you do
hint: not have locally. Integrate the remote changes (e.g.
hint: 'git pull ...') before pushing again.
hint: See the 'Note about fast-forwards' in 'git push --help' for details.
```

关键词是 `rejected` 和 `non-fast-forward`.

---

### 6.2 底层原因解剖

"非快进式拒绝"的工程本质是一道安全保护机制, 它的触发条件是: **远端 `main` 分支的当前指针位置, 不是你本地 `main` 分支的直接祖先.**

时间线还原如下:

```
T1: 你上次 fetch 时的状态
    main        ──> [Commit C]
    origin/main ──> [Commit C]   (双方对齐)

T2: 在 T1 到 T2 期间, 你和同事各自独立工作
    你的本地 main     ──> [Commit C] <- [Commit E]   (你写了新代码并 commit)
    远端 main (实际)  ──> [Commit C] <- [Commit F]   (同事已抢先 push 了新代码)
    origin/main (本地镜像仍停留在旧位置) ──> [Commit C]

T3: 你执行 git push 时, Git 对比本地 main 与远端实际状态:
    本地 main 的最新提交是 [Commit E], 其父是 [Commit C].
    但远端 main 的最新提交已经是 [Commit F], 其父也是 [Commit C].
    远端的 [Commit F] 不在你的历史链中.
```

如果 Git 允许你直接推送, `[Commit E]` 会强行成为远端 `main` 的新指针, 而 `[Commit F]` 将从远端历史链中永久消失, 同事的代码被无声地抹除. Git 为了防止这种灾难, 立即拒绝你的推送, 并抛出非快进式错误.

所谓"快进式 (fast-forward)" 推送, 是指远端分支的当前指针恰好是你本地最新提交的直接祖先 — 换言之, 你的本地提交可以无歧义地"接在"远端历史的末尾. 只有这种情况下, Git 才会无条件允许推送.

---

### 6.3 标准团队自救流水线

**第一步: 拉取远端新代码并变基.**

```bash
git pull --rebase
```

这条命令先 fetch 远端的 `[Commit F]`, 将 `origin/main` 更新到最新; 然后将你的本地 `[Commit E]` 从 `[Commit C]` 之后摘下, 重新嫁接到 `[Commit F]` 的后面, 生成 `[Commit E']`.

完成后的历史线:

```
[Commit C] <- [Commit F] <- [Commit E']
                              ^
                              main (本地)
```

此时本地历史线已经"顺直", `main` 的最新提交 `[Commit E']` 是远端 `main` 最新提交 `[Commit F]` 的直接后继.

---

**第二步: 处理变基冲突 (若存在).**

如果你的 `[Commit E]` 和同事的 `[Commit F]` 恰好修改了同一文件的同一区域, 变基过程会暂停并报告冲突:

```
CONFLICT (content): Merge conflict in src/app.js
error: could not apply a1b2c3d... your commit message
hint: Resolve all conflicts manually, mark them as resolved with
hint: "git add/rm <conflicted_files>", then run "git rebase --continue".
```

按照第六章的冲突解决流程处理:

```bash
# 第一步: 用编辑器打开冲突文件, 手动删除 <<<<<<< / ======= / >>>>>>> 冲突标记, 保留正确代码

# 第二步: 将解决后的文件标记为已解决
git add src/app.js

# 第三步: 告知 Git 继续推进变基流程, 处理队列中剩余的提交
git rebase --continue
```

如果变基过程中有多个本地提交需要逐一嫁接, 每个提交都可能独立触发冲突. 重复上述三步直至 `git rebase --continue` 执行后不再报告新的冲突.

如果你评估后认为当前变基过于复杂, 希望放弃整个变基过程并回到变基开始前的状态:

```bash
git rebase --abort
```

---

**第三步: 历史线顺直后, 安全推送.**

```bash
git push
```

此时本地历史相对于远端已满足快进条件, 推送将顺利完成.

---

### 6.4 强制覆盖参数对比

#### `--force` / `-f`: 危险的强制推送

```bash
# 极度危险: 切勿在共享的公共分支上执行
git push --force
git push -f
```

`--force` 的行为是无条件用你的本地历史覆盖远端历史. 它不做任何保护性检查, 直接将远端分支指针强制移动到你指定的位置. 远端在你上次 fetch 之后新增的所有提交将从分支的可达历史中彻底消失, 如同从未存在过.

在多人协作的共享分支(如 `main`, `develop`)上执行 `--force` 是一种极具破坏性的操作, 会导致团队成员的本地仓库与远端产生无法调和的历史分裂. 工程界的通用准则是: **永远不要在公共分支上使用 `--force`.**

---

#### `--force-with-lease`: 带租约的安全强制推送

```bash
git push --force-with-lease
```

`--force-with-lease` 是 `--force` 的安全替代方案. 它引入了一个"租约 (lease)"机制, 在执行强制覆盖前增加了一道关键的保护性检查:

**检查逻辑:** 在执行推送时, Git 会将远端分支的当前实际指针位置, 与你本地记录的 `origin/main` 远程追踪分支的指针位置进行比对.

- 如果两者一致, 说明自你上次 fetch 以来, 没有任何其他人向远端推送过新代码. 此时 Git 认为"你持有的租约是有效的", 允许强制推送.
- 如果两者不一致, 说明在你上次 fetch 之后, 有其他人已经向远端推送了新提交. 远端的指针已经超前于你的本地镜像. 此时 Git 认为"你的租约已失效, 你没有资格覆盖你不知道的内容", 立即拒绝推送并报错.

`--force-with-lease` 的典型应用场景是: 个人功能分支上执行了 `git rebase` 整理历史后, 需要用改写后的历史更新远端同名分支. 由于变基会改变 commit 的 SHA-1, 标准的 `git push` 会因"非快进式"而拒绝. 此时使用 `--force-with-lease` 可以安全地完成推送, 同时保留了"万一有人同时在这条分支上工作"的防护网.

```bash
# 标准的个人分支整理后推送流程
git rebase -i HEAD~3         # 整理最近 3 条 commit
git push --force-with-lease  # 安全地用整理后的历史更新远端
```

---

## 7. 远程标签的管理与流转

### 7.1 标签推送的特殊性

Git 的标签(Tag)与分支一样, 都是存储在 `.git/refs/tags/` 下的本地指针. 然而, 标签在推送行为上有一条极容易踩坑的特殊设计:

**`git push` 默认不会推送任何标签.**

当你执行 `git push origin main` 或 `git push` 时, Git 只会推送分支引用. 本地 `.git/refs/tags/` 目录下存储的所有标签, 无论是轻量标签还是附注标签, 都不会被携带推送到远端. 这是一个有意为之的设计: 标签通常用于标记正式的发布节点, 应该由开发者显式地、有意识地推送, 而非随着日常 `git push` 自动流出.

---

### 7.2 推送与删除远端标签

#### 推送单个标签

```bash
git push origin v1.2.0
```

这条命令将本地 `v1.2.0` 标签对应的 refs 对象推送到远端 `origin`, 在远端的 `refs/tags/v1.2.0` 下创建对应记录.

---

#### 一键推送所有本地标签

```bash
git push origin --tags
```

该参数会遍历本地 `.git/refs/tags/` 目录下的所有标签引用, 将远端尚未拥有的标签全量推送到 `origin`. 适用于项目初次建立时将已有标签批量同步到远端, 或确认本地与远端标签完全对齐的场景.

---

#### 删除远端标签: 现代标准命令

```bash
git push origin -d v1.2.0
git push origin --delete v1.2.0
```

与删除远端分支的语法完全一致, `-d` 参数同样适用于标签. 该命令向远端服务器发送删除指令, 注销远端 `refs/tags/v1.2.0` 引用.

---

#### 删除远端标签: 经典兼容命令

```bash
git push origin :refs/tags/v1.2.0
```

这条命令来自早期 Git 版本, 在 `--delete` 参数尚未引入之前的历史产物. 理解它的底层逻辑有助于深入掌握 `git push` 的 refspec 语法.

**语法解析:**

回顾 `git push` 的完整语法: `git push <remote> <local_ref>:<remote_ref>`.

冒号 `:` 的左边是本地引用, 右边是远端引用. 这条命令中, 冒号左边是空字符串 — 这在 refspec 语法中的含义是"向远端推送一个空内容". 将"空内容"推送到 `refs/tags/v1.2.0` 这个远端引用上, 效果等同于用空覆盖它, 即物理删除这个远端引用.

两条命令的执行效果完全等价:

```bash
# 现代语法 (推荐)
git push origin -d v1.2.0

# 经典语法 (等价, 理解 refspec 底层原理用)
git push origin :refs/tags/v1.2.0
```

同理, 这个"冒号左边为空"的技巧也可以用于删除远端分支, 尽管在 `-d` 参数普及后几乎不再使用:

```bash
# 等价于 git push origin -d feature/login
git push origin :feature/login
```

---

> **章节小结**
>
> 本章从三级指针模型的物理分层出发, 系统讲解了 Git 远程协作的完整命令体系. 核心认知链路是: `git clone` 建立初始连接; `git remote` 管理通信录; `git fetch` 安全地同步远端镜像; `git pull --rebase` 以线性历史整合远端更新; `git push -u` 建立追踪绑定并推送代码; 遭遇非快进拒绝时, 以 `pull --rebase` + `push` 的流水线闭环解决; 强制推送场景下, 以 `--force-with-lease` 替代裸 `--force`; 标签管理中, 记住显式推送的特殊性以及 refspec 冒号语法的删除含义.
