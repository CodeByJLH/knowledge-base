# Git 分支工作流与多任务管理

---

## 本章教学目录

1. [经典多环境工作流: Git Flow 模型](#1-经典多环境工作流-git-flow-模型)
   
2. [现代持续交付工作流: GitHub Flow 模型](#2-现代持续交付工作流-github-flow-模型)
   
3. [本地代码的紧急避风港: git stash](#3-本地代码的紧急避风港-git-stash)
   
4. [空间裂变的高级多任务神技: git worktree](#4-空间裂变的高级多任务神技-git-worktree)
   
5. [团队多任务协作的工程规范](#5-团队多任务协作的工程规范)

---

## 1. 经典多环境工作流: Git Flow 模型

Git Flow 由 Vincent Driessen 于 2010 年提出, 是软件工程领域最具代表性的分支管理模型. 它为传统发布周期 (按版本号发布、有明确的测试/上线节点) 量身设计, 以严格的分支分工换取极高的流程可控性与容错率.

### 1.1 分支拓扑结构图

下图展示了一次完整的 Git Flow 版本迭代周期, 从 feature 开发到 hotfix 紧急修复的全生命周期拓扑:

```
               hotfix/login-crash
                   |
    .-- hotfix ----+---- merge --> master (v1.0.1 tag)
    |              |
    |              '---- merge --> develop
    |
master (v1.0.0 tag) -------.
    |                       |
    |                    develop -------.------.-----------.
    |                       |           |      |            |
    |                  feature/payment  |  feature/search   |
    |                  (from develop)   |  (from develop)   |
    |                       |           |                   |
    |                    [merged]    [in progress]       [merged]
    |                       |                               |
    |                    develop <---------------------------'
    |                       |
    |                  release/v1.1
    |                  (from develop)
    |                       |
    |                  [bugfix on release branch]
    |                       |
    master (v1.1.0 tag) <---'
                            |
                         develop <-- (release 同步合并回 develop)
```

### 1.2 各分支的物理职责与生命周期

#### master / main: 生产环境分支

这是整个仓库中**唯一代表真实生产环境状态**的分支. 它的核心约束只有一条: **只接受来自 release/* 和 hotfix/* 的合并请求, 任何情况下都不允许直接推送代码.**

每一次合并到 master 都必须打上语义化的版本 tag:

```bash
# 合并 release 分支后, 立即打 tag
git checkout master
git merge --no-ff release/v1.2.0
git tag -a v1.2.0 -m "Release version 1.2.0"
git push origin master --tags
```

`--no-ff` (no fast-forward) 参数强制生成一个合并提交节点, 使分支历史在图形化工具中清晰可溯. 若省略此参数, Git 会在可以直线追溯时执行 fast-forward, 合并历史将被"压平", 失去分支曾经存在的痕迹.

#### develop: 开发主线分支

develop 是所有特性开发的**集成基准线**. 它相当于"下一个版本的影子", 始终汇聚着当前迭代周期所有已完工特性的最新状态.

```bash
# 项目初始化时, 从 master 切出 develop
git checkout master
git checkout -b develop
git push -u origin develop
```

develop 的稳定性要求低于 master, 但它必须始终保持**可编译、可启动**的状态, 因为每一个新的 feature 分支都从它切出.

#### feature/*: 特性开发分支

特性分支是每位开发者**日常工作的主战场**. 它的闭环生命周期如下:

```
develop ---(切出)--> feature/xxx ---(完工合并)--> develop ---(分支被删除)
```

```bash
# 第一步: 从 develop 切出特性分支 (命名遵循 feat/ 前缀规范)
git checkout develop
git checkout -b feat/user-auth

# ... 在此分支上完成编码、提交 ...

# 第二步: 合并回 develop, 强制生成合并节点
git checkout develop
git merge --no-ff feat/user-auth

# 第三步: 物理删除已完成的特性分支, 保持仓库整洁
git branch -d feat/user-auth
git push origin --delete feat/user-auth
```

特性分支**绝对不能**直接合并进 master. 它的唯一出口是 develop.

#### release/*: 发布准备分支

当 develop 上积累了足够多的特性, 准备冻结代码、启动集成测试时, 从 develop 切出 release 分支. 这个分支的作用是提供一个**隔离缓冲区**: 在此期间, 新的 feature 仍可以持续合入 develop (为下一版本做准备), 而 release 分支只接受上线前的轻量级 bugfix.

```bash
# 从 develop 切出发布分支
git checkout develop
git checkout -b release/v1.2.0

# 在 release 分支上修复上线前发现的 bug (不允许添加新特性)
git commit -m "fix: 修复登录页在 Safari 下的样式错位问题"

# 测试通过, 上线: 合并回 master 并打 tag
git checkout master
git merge --no-ff release/v1.2.0
git tag -a v1.2.0 -m "Release v1.2.0"

# 同步合并回 develop, 确保 release 阶段的 bugfix 不丢失
git checkout develop
git merge --no-ff release/v1.2.0

# 清理 release 分支
git branch -d release/v1.2.0
```

#### hotfix/*: 紧急修补分支

hotfix 分支处理的是**已上线版本的生产事故**. 它的特殊性在于: 它直接从 master 切出, 而非 develop.

修复完成后, 必须执行**双向合并**: 合并回 master (修复生产环境) 的同时, 也必须合并回 develop (防止 develop 主线在下次发版时再次引入同一个 bug).

```bash
# 直接从 master 切出, 修复紧急生产 Bug
git checkout master
git checkout -b hotfix/payment-crash

git commit -m "fix: 修复支付金额精度丢失导致的崩溃问题"

# 双向合并: 方向一 -> master
git checkout master
git merge --no-ff hotfix/payment-crash
git tag -a v1.2.1 -m "Hotfix v1.2.1"

# 双向合并: 方向二 -> develop (这一步绝不能遗漏)
git checkout develop
git merge --no-ff hotfix/payment-crash

# 清理 hotfix 分支
git branch -d hotfix/payment-crash
```

若跳过"合并回 develop"这一步, 下一次从 develop 发布新版本时, 该 bug 将死灰复燃.

### 1.3 优缺点分析

**优点:**

- 职责边界极为清晰, 每种分支都有明确的生命周期契约, 极大降低了大型团队协作时的沟通成本.
- 容错率高: release 分支提供了代码冻结缓冲区, hotfix 的双向合并机制杜绝了 bugfix 遗漏问题.
- 审计友好: 每次发版都有明确的 tag 和合并节点, 适合合规性要求高的传统企业环境.

**缺点:**

- 分支数量多, 流程繁重, 日常操作的认知负担显著高于简单模型.
- **与持续交付 (CD) 天然冲突.** 若团队每天需要部署多次, Git Flow 的 release 缓冲区会成为瓶颈.
- 不适合互联网敏捷团队. 对于微服务架构、每次 PR 合并即触发部署的场景, Git Flow 过于臃肿.

---

## 2. 现代持续交付工作流: GitHub Flow 模型

GitHub Flow 是 GitHub 官方在 2011 年提出的极简工作流. 它彻底抛弃了 develop、release、hotfix 等辅助分支, 将所有工作收束到一条"永远可部署"的主线上.

### 2.1 核心哲学

**main 分支的任意一个 commit, 都必须是可以立即部署到生产环境的干净状态.**

这条铁律是整个工作流的基石. 它意味着:
- 不完整的功能不允许合并进 main.
- 所有合并必须经过 PR 代码审查.
- 所有合并必须通过自动化 CI/CD 测试.

### 2.2 运作流水线

```
main
 |
 +---(切出)---> feat/add-dark-mode
 |                   |
 |             [本地频繁小步提交]
 |                   |
 |             [推送到远端同名分支]
 |                   |
 |             [开启 Pull Request]
 |                   |
 |             [团队 Code Review]
 |                   |
 |             [CI/CD 自动化测试通过]
 |                   |
 +<--(合并)----------'
 |
[立即触发自动部署到生产环境]
```

**第一步: 切出描述性特性分支**

分支名必须清晰表达意图, 让团队成员仅凭名称就能理解工作内容:

```bash
git checkout main
git pull origin main          # 确保本地 main 是最新的
git checkout -b feat/add-dark-mode
```

**第二步: 本地频繁提交并持续推送到远端**

GitHub Flow 鼓励"早推送、常推送". 即使工作未完成, 也要每天将进度推送到远端, 原因有二: 一是为代码做云端备份; 二是让团队成员实时可见工作进度, 减少集成时的惊讶.

```bash
git add -p                    # -p (--patch) 交互式选择暂存哪些代码块, 保证每次提交的原子性
git commit -m "feat: 新增暗黑模式切换入口组件"
git push origin feat/add-dark-mode
```

**第三步: 开启 Pull Request 进行代码审查**

PR 不仅是合并申请, 更是**异步技术讨论的载体**. 在 PR 描述中应清晰说明: 做了什么、为什么这样做、如何验证.

**第四步: CI/CD 自动化测试全部通过后合并**

这是 GitHub Flow 的核心门禁. 每次合并到 main 之前, CI 系统必须完成以下检查:
- 单元测试与集成测试.
- 代码风格检查 (Lint).
- 安全漏洞扫描.

```bash
# CI 通过后, 使用 Squash and Merge 将特性分支的多个 commit 压缩为一个
# 保持 main 分支的 commit 历史简洁整齐
git checkout main
git merge --squash feat/add-dark-mode
git commit -m "feat: 新增暗黑模式切换功能 (#142)"
git push origin main
# 此时 CD 系统自动触发生产环境部署
```

### 2.3 优缺点分析

**优点:**

- 极致轻量, 分支模型简单, 团队上手成本极低.
- 天然契合持续交付: main 的每次合并都直接对应一次生产部署.
- PR 驱动的代码审查机制内建了质量保障和知识传播.

**缺点:**

- **对 CI/CD 自动化测试网络依赖极高.** 若测试覆盖率不足, 或 CI 检测存在盲区, 缺陷将直接流入生产环境, 容错率远低于 Git Flow.
- 不适合需要维护多个历史版本的场景 (如同时维护 v1.x 和 v2.x 的 SDK 库).
- 没有专用的 release 缓冲区, 对团队的代码质量意识要求极高.

---

## 3. 本地代码的紧急避风港: git stash

### 3.1 场景痛点

你正在 `feat/new-checkout` 分支上开发一个复杂的购物车重构, 已经修改了 12 个文件, 但功能尚未完工——此时 commit 会产生一个破坏性的中间状态.

突然, 线上报警: 主线 `main` 上有一个支付金额计算错误, 需要立即切换过去修复.

直接 `git checkout main` 会触发 Git 的报错 (`error: Your local changes would be overwritten by checkout`), 或在文件不冲突时静默地把你的半成品代码带到 main 分支——这两种结果都是灾难.

`git stash` 的作用就是: **将当前工作区和暂存区的所有未提交改动, 打包压入一个本地临时栈 (Stash Stack), 让工作目录瞬间恢复为干净的 HEAD 状态**, 使你可以安全地切换分支.

### 3.2 核心命令与高阶参数全景

#### git stash push -m: 压栈并附加备注

```bash
# 现代写法 (推荐): push 子命令语义更清晰, 支持更多参数
git stash push -m "feat/checkout: 购物车重构进行中, 已完成商品列表部分"

# 等效的传统写法
git stash save "feat/checkout: 购物车重构进行中, 已完成商品列表部分"
```

备注 (`-m`) 是**强制要求**. 若不附加备注, 默认生成的消息为 `WIP on feat/checkout: a3f8c21 上一次提交的消息`, 在多条暂存记录并存时极难区分.

#### git stash push -u: 连同未跟踪文件一起打包

```bash
git stash push -u -m "包含新增组件文件的暂存"
# 等效写法
git stash push --include-untracked -m "包含新增组件文件的暂存"
```

**这是最容易踩坑的参数.** Git 的 stash 默认只处理两类文件:
1. 已被 Git 追踪且有改动的文件 (Modified tracked files).
2. 已被 `git add` 添加到暂存区的文件.

对于**新创建但尚未 `git add` 过的文件** (Untracked files), 默认的 `git stash push` 会完全忽略它们. 执行 stash 后, 这些新文件会孤零零地留在工作目录里, 切换分支时可能造成文件污染或混乱.

加上 `-u` 参数, 才能将未跟踪文件一并纳入暂存包.

**验证差异:**

```bash
# 假设你新建了 src/components/CartSummary.jsx 但还没有 git add
touch src/components/CartSummary.jsx

git stash push -m "不带 -u 的暂存"
git status                    # CartSummary.jsx 仍然存在于工作目录, 没有被 stash 走

git stash push -u -m "带 -u 的暂存"
git status                    # 工作目录完全干净, CartSummary.jsx 已被纳入暂存包
```

#### git stash push -a: 连同被忽略文件一起打包

```bash
git stash push -a -m "包含 .env 等忽略文件的完整环境暂存"
# 等效写法
git stash push --all -m "包含 .env 等忽略文件的完整环境暂存"
```

`-a` 是 `-u` 的超集. 它不仅包含未跟踪文件, 还会将 `.gitignore` 中明确列出的被忽略文件 (如 `.env`、`node_modules/` 中的本地配置改动、编译产物) 一并打包.

这个参数在极少数场景下使用: 当你需要在不同分支间切换, 且分支间存在依赖版本不兼容、需要完整保存本地环境配置时.

> 注意: `-a` 操作可能会将体积庞大的文件 (如编译缓存) 纳入暂存, 造成操作缓慢. 使用前需评估.

#### git stash list: 查看暂存栈全貌

```bash
git stash list
```

输出示例:

```
stash@{0}: On feat/checkout: 包含新增组件文件的暂存
stash@{1}: On feat/checkout: feat/checkout: 购物车重构进行中, 已完成商品列表部分
stash@{2}: On main: WIP on main: 9e2d3f1 修复首页加载性能问题
```

stash 是一个**后进先出 (LIFO) 的栈结构**. `stash@{0}` 永远是最近压入的记录. `{n}` 是该记录的索引编号.

#### git stash pop vs git stash apply: 恢复的两种策略

```bash
# pop: 恢复 stash@{1} 的内容, 并将该记录从栈中物理销毁
git stash pop stash@{1}

# apply: 仅恢复内容, 但保留栈中的记录 (推荐)
git stash apply stash@{1}
```

**为什么推荐 `apply` 而非 `pop`?**

`pop` 是"恢复 + 销毁"的原子操作. 若恢复过程中发生代码冲突 (conflict), 在旧版本的 Git 中, 某些情况下 pop 会先销毁栈中记录, 再尝试应用——一旦应用因冲突中断, 暂存数据就永久丢失了.

`apply` 的策略是先恢复, 记录依然保留在栈中. 即使恢复过程产生冲突需要手动解决, 你的暂存数据始终有一份安全备份. **确认恢复成功、工作目录状态无误后**, 再手动执行 `git stash drop stash@{1}` 清除记录.

```bash
# 安全的完整恢复流程
git stash apply stash@{1}     # 恢复内容
# ... 检查代码, 确认恢复正确 ...
git stash drop stash@{1}      # 手动销毁已不再需要的暂存记录
```

#### git stash drop: 手动销毁指定记录

```bash
# 销毁指定索引的暂存记录
git stash drop stash@{0}

# 若不指定索引, 默认销毁栈顶 stash@{0}
git stash drop
```

#### git stash clear: 清空全部暂存栈

```bash
git stash clear
```

此命令会**不可逆地清空所有暂存记录**. 执行前务必通过 `git stash list` 确认没有需要保留的内容. stash 数据不进入 Git 的垃圾回收缓冲期, 一旦 clear 即无法通过 `git reflog` 找回.

**完整的紧急切换工作流演示:**

```bash
# --- 当前状态: 在 feat/checkout 分支, 有大量未提交的工作 ---

# 第一步: 将所有工作 (包含新增文件) 安全压栈
git stash push -u -m "feat/checkout: 购物车重构 50%, 商品列表完成"

git status                    # 工作目录干净, 可以安全切换

# 第二步: 切换到主线修复紧急 Bug
git checkout main
git checkout -b hotfix/payment-amount-error
# ... 修复, commit, 合并, 部署 ...

# 第三步: 回到特性分支, 安全恢复工作现场
git checkout feat/checkout
git stash list                # 确认暂存记录存在
git stash apply stash@{0}    # 恢复内容, 保留记录
# ... 确认代码恢复正确 ...
git stash drop stash@{0}     # 手动清理记录
```

---

## 4. 空间裂变的高级多任务神技: git worktree

### 4.1 场景痛点

假设你正在 `feat/payment-v2` 分支上进行一次需要 3 天的大型重构. 本地已经:
- 启动了前端 dev server (端口 3000).
- 运行着后端调试服务 (端口 8080).
- 数据库迁移脚本已执行到一半, 本地数据库处于中间状态.

此时收到紧急任务: 需要立刻切到 `main` 分支, 修复一个线上 Crash.

如果用 `git checkout`:
- 必须停掉所有本地服务.
- `main` 分支的 `package.json` 依赖版本可能与当前分支不同, 切回来时需要重新 `npm install`.
- 本地数据库的中间状态与 main 分支的 schema 可能不兼容.

如果用 `git stash`:
- 代码改动可以暂存, 但**本地运行环境** (进程、端口、数据库状态) 无法被 stash.

`git worktree` 是打破这一物理限制的根本方案.

### 4.2 核心哲学

`git worktree` 允许**同一个 `.git` 仓库**在磁盘的**不同物理文件夹**下, 同时维护多个独立的工作区 (Working Tree), 每个工作区可以检出不同的分支并独立运行.

这些工作区共享同一套底层 Git 对象数据库 (`.git/objects`), 因此不存在代码重复, 磁盘开销极低. 它们之间的关系如下图所示:

```
/projects/my-app/              <-- 主工作区 (main worktree)
  .git/                        <-- 唯一的 Git 数据库, 所有工作区共享
  src/
  package.json
  ...
  [检出: feat/payment-v2]

/projects/my-app-hotfix/       <-- 附加工作区 (linked worktree)
  src/
  package.json
  ...
  [检出: hotfix/login-crash]   <-- 独立运行, 互不干扰
```

### 4.3 核心命令与参数演练

#### git worktree add: 创建附加工作区

```bash
# 语法: git worktree add <新工作区的物理路径> <要检出的分支名>

# 在主工作区的父目录下创建新工作区, 并检出 main 分支
git worktree add ../my-app-hotfix main

# 此命令执行后:
# 1. 在 ../my-app-hotfix 路径下创建了一个全新的文件夹
# 2. 该文件夹内的代码状态与 main 分支完全一致
# 3. 主工作区的 feat/payment-v2 分支完全不受影响, 服务继续运行
```

执行后, 你可以打开两个终端窗口, 分别在两个目录中独立工作:

```bash
# 终端 A: 主工作区, 继续重构工作
cd /projects/my-app
npm run dev                   # 仍在运行, 未被中断

# 终端 B: 附加工作区, 处理紧急 Hotfix
cd /projects/my-app-hotfix
npm install                   # 独立安装 main 分支的依赖版本
git checkout -b hotfix/login-crash
# ... 修复, 测试, commit ...
```

#### git worktree add -b: 在新工作区中同时创建新分支

```bash
# 语法: git worktree add -b <新分支名> <新工作区物理路径> [起点 commit/分支]

# 基于 main 分支的最新状态, 在新工作区路径中同时创建并检出 hotfix/login-crash
git worktree add -b hotfix/login-crash ../my-app-hotfix main
```

这等价于先 `git worktree add ../my-app-hotfix main`, 再在新工作区中 `git checkout -b hotfix/login-crash`. 一条命令完成两步操作, 是标准的 hotfix 创建姿势.

#### git worktree list: 查看所有活跃工作区

```bash
git worktree list
```

输出示例:

```
/projects/my-app          a3f8c21 [feat/payment-v2]
/projects/my-app-hotfix   9e2d3f1 [hotfix/login-crash]
```

输出包含三列信息: 工作区的物理路径、当前 HEAD 所在的 commit 哈希、以及检出的分支名. 通过这个命令, 可以清晰掌握整个仓库在磁盘上的所有"实例".

#### 工作区的物理清理与注销 (两步走)

当 hotfix 完成, 附加工作区完成使命后, 必须执行标准的两步清理流程:

```bash
# 第一步: 在操作系统层面, 手动物理删除附加工作区的文件夹
rm -rf /projects/my-app-hotfix

# 第二步: 在主工作区的 Git 仓库根目录下, 执行 prune 命令
# 这一步让 Git 清理 .git 内部对已消失工作区的陈旧追踪索引
cd /projects/my-app
git worktree prune
```

**为什么必须执行第二步?**

删除物理文件夹只是在操作系统层面清除了文件, 但 `.git/worktrees/` 目录下仍然保留着对该工作区的追踪元数据. 若不执行 `prune`, `git worktree list` 仍会显示已消失的工作区记录 (标注为 `prunable`), 且该分支将被 Git 锁定, 无法在其他工作区重新检出. `git worktree prune` 会扫描并清除所有指向不存在路径的陈旧记录.

```bash
# 验证清理结果
git worktree list
# 输出:
# /projects/my-app   a3f8c21 [feat/payment-v2]
# 附加工作区记录已完全消失
```

---

## 5. 团队多任务协作的工程规范

规范是工具的使用说明书. 再强大的 Git 命令, 若缺乏团队层面的协作约定, 也会在协同工作中产生混乱.

### 5.1 分支命名规范

分支名必须遵循 `<类型>/<简短描述>` 的语义化格式. 描述部分使用小写字母和连字符, 禁止使用空格或下划线.

| 前缀 | 适用场景 | 示例 |
|---|---|---|
| `feat/` | 新功能开发 | `feat/user-oauth-login` |
| `fix/` | Bug 修复 (非紧急) | `fix/cart-quantity-overflow` |
| `hotfix/` | 线上紧急 Bug 修复 | `hotfix/payment-null-crash` |
| `refactor/` | 代码重构 (不改变功能) | `refactor/extract-auth-service` |
| `docs/` | 文档更新 | `docs/update-api-readme` |
| `chore/` | 构建配置、依赖更新等非业务改动 | `chore/upgrade-webpack-5` |
| `test/` | 补充或修改测试用例 | `test/add-payment-unit-tests` |
| `release/` | 发布准备 | `release/v2.3.0` |

规范命名的好处不止于整洁: 大多数 CI/CD 平台支持基于分支名的正则匹配来自动触发不同的流水线. 例如, 所有 `hotfix/*` 分支推送时自动触发高优先级的快速测试通道.

### 5.2 提交原子性 (Atomic Commits)

**原子提交的核心原则: 每一个 commit 只解决一个独立的、完整的问题.**

一个 PR 不应该同时包含: "修复登录 Bug" + "重构支付模块" + "升级 lodash 依赖". 这三件事应该分属三个独立的 PR 或至少三个独立的 commit.

**违反原子性的代价:**

```bash
# 反例: 一个 commit 夹杂了多件不相关的事
git commit -m "fix login bug and refactor payment and update deps"

# 若此 commit 引入了新问题, 需要 git revert 时:
# revert 会同时撤销登录修复、支付重构和依赖升级——三件事全部打包回滚
# 远比分离提交时的定点 revert 代价惨重
```

**实现原子提交的工具: `git add -p`**

当你的工作目录中有多个文件的改动属于不同的逻辑单元时, 使用 `-p` (patch) 参数进行交互式暂存, 精确控制每次 commit 包含哪些代码块:

```bash
git add -p

# Git 会逐块展示你的改动, 并询问是否将该块加入暂存区
# y: 暂存这一块
# n: 跳过这一块
# s: 将这一块分割成更小的子块
# e: 手动编辑这一块
```

### 5.3 分支新鲜度维持 (Branch Freshness)

这是防止"合并地狱"的关键工程实践.

**场景:** 你的 `feat/payment-v2` 分支从 main 切出后已经独立开发了 5 天. 在这 5 天里, 队友已经向 main 合并了 30 个 commit, 其中有几个修改了和你的工作有交叠的文件.

如果你等到功能完工才去处理冲突, 这 30 个 commit 积累的冲突会在最后一刻集中爆发, 且难以逐一追溯每个冲突的来龙去脉.

**正确做法: 每天定时将 main 的最新变动 rebase 到你的特性分支上, 将冲突平摊到每一天.**

```bash
# 每天早晨开始工作前执行的例行操作

# 第一步: 获取远端 main 的最新状态 (仅下载, 不修改本地分支)
git fetch origin

# 第二步: 将 main 的最新 commit 变基到当前特性分支的顶端
git rebase origin/main

# rebase 的原理: 它会将你特性分支上的每一个 commit "重放"到最新的 main 之上
# 使特性分支的历史看起来像是"刚从最新的 main 切出来的"
# 相比 git merge origin/main, rebase 不会产生多余的合并节点, 历史更线性整洁
```

`rebase` 与 `merge` 在处理冲突上的核心差异:

```
--- merge 的结果 (历史分叉, 产生合并节点) ---
A -- B -- C -- D (main)
      \         \
       E -- F -- M (feat/payment-v2, M 是合并节点)

--- rebase 的结果 (历史线性, 无合并节点) ---
A -- B -- C -- D (main)
                \
                 E' -- F' (feat/payment-v2, E'/F' 是重放后的新 commit)
```

**处理 rebase 冲突的标准流程:**

```bash
git rebase origin/main

# 若产生冲突, Git 会暂停并提示冲突文件
# 第一步: 手动编辑冲突文件, 解决冲突标记 (<<<<, ====, >>>>)
vim src/payment/calculator.js

# 第二步: 将解决后的文件标记为已解决
git add src/payment/calculator.js

# 第三步: 继续 rebase 流程 (不要用 git commit!)
git rebase --continue

# 若决定放弃本次 rebase, 可以完整回滚到 rebase 开始前的状态
git rebase --abort
```

**将 rebase 后的分支推送到远端:**

由于 rebase 重写了 commit 历史, 特性分支的远端版本与本地版本将产生分叉. 需要使用 `--force-with-lease` 参数强制推送:

```bash
# --force-with-lease 比 --force 更安全:
# 它会在推送前验证远端分支是否已被他人更新
# 若远端有你不知道的新 commit, 推送会被拒绝, 防止意外覆盖队友的工作
git push origin feat/payment-v2 --force-with-lease
```

> 重要约束: `--force-with-lease` 只允许用于**你个人独占的特性分支**. 永远不要对 main、develop 等公共分支执行强制推送.
