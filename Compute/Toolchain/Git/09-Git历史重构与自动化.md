# Git 历史重构与自动化规范

---

## 本章教学目录

1. [交互式变基](#1-交互式变基)
2. [历史数据清洗](#2-历史数据清洗)
3. [客户端自动化卡点](#3-客户端自动化卡点)
4. [物理存储垃圾回收](#4-物理存储垃圾回收)
5. [企业级代码合规管理守则](#5-企业级代码合规管理守则)

---

## 1. 交互式变基

### 1.1 核心概念

`git rebase -i` (Interactive Rebase) 是 Git 提供的一把外科手术刀, 允许开发者在将本地提交推送到远端之前, 对历史提交序列进行任意粒度的物理重构. 其本质是: 将指定范围内的每一个 commit 对象, 按照开发者声明的指令, 依次在一个临时游离分支上重新应用, 最终生成一批全新的 commit 哈希替换原有节点.

**核心语法:**

```bash
# 从当前 HEAD 向上回溯 n 个提交, 进入交互式编辑界面
git rebase -i HEAD~n

# 指定某个 commit_id, 对其之后的所有提交进行重构
# 注意: <commit_id> 本身不参与重构, 它是"基底"
git rebase -i <commit_id>
```

执行上述命令后, Git 会打开一个文本编辑器 (默认为系统 `$EDITOR`), 展示一份交互脚本. 该脚本按从旧到新的顺序列出所有待重构的提交, 每行格式为:

```
<指令> <commit_hash> <commit_message>
```

开发者修改并保存该脚本后, Git 便会按照脚本内容自动执行对应的物理动作.

---

### 1.2 交互指令矩阵详解

#### `pick` - 原样保留

```
pick a1b2c3d feat: add user login module
```

**物理动作:** 不对该提交做任何改动, 将其原封不动地应用到新的基底之上. 最终产生的 commit 哈希会因父节点变化而改变, 但内容 (tree 对象) 完全一致. 这是所有指令的默认状态.

---

#### `reword` - 仅修改提交信息

```
reword a1b2c3d feat: add user login module
```

**物理动作:** 保留该提交引入的全部代码变动 (diff), 但在应用时暂停, 弹出编辑器让开发者重新填写 Commit Message. 保存退出后, Git 基于原有的 tree 对象与新的 message 生成一个新的 commit 对象 (哈希改变).

**适用场景:** 提交信息拼写错误, 或需要补充 issue 编号等元数据.

---

#### `edit` - 暂停并允许修改内容

```
edit a1b2c3d feat: add user login module
```

**物理动作:** 应用该提交后立即暂停变基进程, 将工作区与暂存区恢复到该提交点的状态. 此时开发者可以:

1. 修改代码文件;
2. 执行 `git add` 将修改加入暂存区;
3. 执行 `git commit --amend` 将修改追加到当前提交;
4. 或执行 `git reset HEAD~1` 将提交炸开, 再通过多次 `git add` + `git commit` 将一个大提交物理拆分为多个细粒度提交.

完成所有操作后, 执行 `git rebase --continue` 继续后续节点的处理.

```bash
# 暂停后拆分提交的标准操作流
git reset HEAD~1              # 将该提交还原为未暂存的工作区变动
git add src/auth/login.js     # 只暂存第一部分
git commit -m "feat: add login form UI"
git add src/auth/validator.js # 暂存第二部分
git commit -m "feat: add login input validation"
git rebase --continue         # 继续变基
```

---

#### `squash` - 合并提交并合并信息

```
pick   a1b2c3d feat: add user login module
squash b2c3d4e fix: typo in login form
squash c3d4e5f chore: clean up login styles
```

**物理动作:** 将标注 `squash` 的提交, 向上合并到它紧邻的上一个提交中. 二者的代码变动 (diff) 在底层合并为同一个 tree 对象, 同时弹出编辑器, 将两者的 Commit Message 合并展示, 让开发者编辑最终的提交信息.

**适用场景:** 将一个功能开发过程中的多次"过程性提交"在推送前合并为一次语义完整的提交, 保持主干历史的线性与整洁.

---

#### `fixup` - 合并提交并丢弃当前信息

```
pick   a1b2c3d feat: add user login module
fixup  b2c3d4e fix: typo in login form
```

**物理动作:** 与 `squash` 完全相同, 将当前提交合并到上一个提交. 区别在于: `fixup` 会物理丢弃当前提交的 Commit Message, 直接沿用上一个提交的信息, 不打开编辑器进行确认. 这是 `squash` 的"静默"版本.

---

#### `drop` - 物理删除提交

```
drop   a1b2c3d feat: add experimental broken feature
```

**物理动作:** 从历史有向无环图 (DAG) 中彻底移除该提交节点. Git 不会应用该提交引入的任何代码变动 (diff). 该提交关联的 commit 对象、以及因此变得无人引用的 tree/blob 对象, 均会在后续 `git gc` 时被物理清除.

> **警告:** `drop` 会丢失代码变更. 若后续提交依赖被 drop 的代码, 变基过程中必然产生冲突, 需要手动解决.

---

### 1.3 变基中断控制流

当变基过程中遭遇代码冲突时, Git 会暂停并输出冲突信息, 等待开发者介入. 标准处理命令如下:

#### `git rebase --continue` - 解决冲突后继续推进

```bash
# 手动编辑冲突文件, 解决所有 <<<< ==== >>>> 标记后:
git add <resolved_file>
git rebase --continue   # 告知 Git 当前节点冲突已解决, 推进到下一个节点
```

**物理动作:** Git 以当前暂存区的状态生成新的 commit 对象, 然后继续处理脚本中的下一条指令.

---

#### `git rebase --skip` - 跳过当前冲突节点

```bash
git rebase --skip
```

**物理动作:** 完全放弃应用当前产生冲突的提交, 跳过该节点, 直接处理下一个提交. 其效果等同于对当前节点执行了 `drop`. 仅在确认该提交的变更已被其他提交覆盖、完全无需保留时使用.

---

#### `git rebase --abort` - 无损退出变基

```bash
git rebase --abort
```

**物理动作:** 彻底放弃本次变基操作. Git 读取变基前保存在 `.git/rebase-merge/` 或 `.git/rebase-apply/` 目录中的原始 HEAD 引用, 将 `HEAD`、工作区、暂存区全部无损恢复到执行 `git rebase -i` 之前的精确状态. 变基的中间状态文件被完全清除.

---

## 2. 历史数据清洗

### 2.1 场景定义: 为何事后修改文件无济于事

假设某开发者将包含腾讯云 SecretKey 的 `config.json` 文件误提交并推送到远端, 此后又继续演进了数十个提交. 此时, 即便开发者立即删除该文件并再次提交:

```bash
rm config.json
git add config.json
git commit -m "chore: remove secret config"
```

**密钥依然暴露.** 原因在于 Git 的内容寻址存储机制: 旧 commit 对象直接引用了包含密钥明文的 blob 对象. 该 blob 对象的 SHA-1 哈希不变, 它仍然完整地物理存储在 `.git/objects/` 目录中. 任何拥有仓库访问权限的人, 均可通过 `git checkout <old_commit_id> -- config.json` 或直接检出历史版本来还原密钥内容.

彻底清除敏感数据, 必须对整条历史链执行**重写操作**, 强制替换每一个 commit 所关联的 tree 对象.

---

### 2.2 工具选型: 抛弃 git filter-branch

官方文档已明确标注 `git filter-branch` 为**不推荐使用 (deprecated)** 的工具. 其主要缺陷包括:

- **性能极差:** 对每个提交均需 fork 子进程, 在大型仓库 (数万次提交) 上运行时间可达数小时;
- **安全缺陷:** 存在多个已知的边缘情况会导致洗库不彻底, 遗漏部分对象;
- **行为模糊:** 默认在处理完成后保留备份引用 (`refs/original/`), 容易造成开发者误判清洗已完成.

**现代官方推荐替代工具: `git filter-repo`**

`git filter-repo` 由 Git 官方贡献者 Elijah Newren 主导开发, 现已被 Git 官方文档明确推荐为 `filter-branch` 的替代品. 安装方式:

```bash
# macOS (Homebrew)
brew install git-filter-repo

# pip (跨平台)
pip3 install git-filter-repo
```

---

### 2.3 核心洗库命令实战

#### 物理抹除指定文件

```bash
git filter-repo --path config.json --invert-paths
```

**参数解析:**

| 参数 | 含义 |
|---|---|
| `--path config.json` | 将操作目标锁定为路径匹配 `config.json` 的文件 |
| `--invert-paths` | 反转路径过滤逻辑: 保留所有"不匹配"该路径的文件, 删除所有"匹配"该路径的文件 |

**底层物理动作 (全链路):**

1. `git filter-repo` 从初始 commit 开始, 遍历整条 DAG 历史链上的每一个 commit 对象;
2. 对于每一个 commit, 它读取其关联的 tree 对象, 递归移除所有名为 `config.json` 的 blob 条目;
3. 基于修改后的 tree 对象内容, 重新计算并生成一个全新的 tree 对象 (SHA-1 哈希改变);
4. 基于新 tree 哈希、原 commit 的 author/committer/message 信息, 重新生成一个全新的 commit 对象 (哈希改变);
5. 由于每个 commit 对象的内容包含其父 commit 的哈希, 一旦早期提交的哈希改变, 其后所有提交的哈希均会**级联改变**, 形成一条全新的历史链;
6. 所有指向旧 commit 哈希的 branch/tag 引用被强制更新为指向新链上对应位置的 commit.

操作完成后, 包含 `config.json` blob 对象的旧 commit 对象及其 tree 对象, 不再被任何引用指向, 成为悬空对象 (dangling objects), 等待 `git gc` 物理清除.

---

#### 精准文本内容替换

适用于需要保留文件结构, 但要抹除文件内容中的明文密钥的场景.

**第一步: 创建替换规则文件 `expressions.txt`**

```
# 格式: literal:<需要替换的明文>==><替换后的内容>
# 也支持 regex: 前缀使用正则表达式

literal:AKID1234567890ABCDEF==>***REMOVED***
literal:secretKey_abc123xyz==>***REMOVED***
```

**第二步: 执行替换**

```bash
git filter-repo --replace-text expressions.txt
```

**底层物理动作:** `git filter-repo` 遍历所有历史提交中的每一个 blob 对象 (文件快照). 对于每一个 blob, 它将文件的二进制内容载入内存, 按规则文件逐条执行字符串/正则替换. 若内容发生变化, 则重新计算新 blob 的 SHA-1 哈希, 写入对象库, 并更新所有引用了旧 blob 的 tree 对象, 从而触发上述同样的级联哈希重算流程.

---

### 2.4 灾后重建守则 (强制执行)

执行 `git filter-repo` 后, 本地及远端的历史哈希已**全面改变**, 与所有团队成员本地的克隆产生了根本性的历史分叉. 此时若有成员执行 `git pull`, 将会触发合并操作, 将新旧两条历史线混合在一起, 导致被清洗的敏感数据通过合并提交重新混入历史, 洗库工作前功尽弃.

**必须严格执行以下步骤, 无一例外:**

```bash
# 1. 强制推送清洗后的历史到远端 (需临时解除保护分支限制)
git push origin --force --all
git push origin --force --tags

# 2. (可选但推荐) 立即吊销并轮换已泄露的密钥/凭证
#    无论洗库是否完成, 已推送到远端的密钥必须视为已泄露

# 3. 团队内部发出强制通知:
#    所有成员必须删除本地旧克隆, 重新执行 git clone
#    严禁在旧克隆上执行 git pull
```

> **原则:** 历史重写操作是仓库层面的"地基重建", 没有任何增量同步路径是安全的. 重新 clone 是唯一正确的恢复方式.

---

## 3. 客户端自动化卡点

### 3.1 物理存储与激活机制

Git hooks 是 Git 在特定生命周期节点自动调用的可执行脚本. 它们物理存储在每个仓库的 `.git/hooks/` 目录下.

```bash
ls .git/hooks/
# 输出示例:
# applypatch-msg.sample  pre-applypatch.sample   pre-push.sample
# commit-msg.sample      pre-commit.sample       prepare-commit-msg.sample
# ...
```

所有内置示例脚本均带有 `.sample` 后缀, Git 不会执行带该后缀的文件. **激活一个 hook 需要两个步骤:**

```bash
# 步骤 1: 去掉 .sample 后缀, 使 Git 能识别该钩子
cp .git/hooks/pre-commit.sample .git/hooks/pre-commit

# 步骤 2: 赋予该脚本可执行权限, 否则操作系统无法运行它
chmod +x .git/hooks/pre-commit
```

钩子脚本可以用任何可执行的脚本语言编写 (Bash, Python, Node.js 等), 只需在文件首行声明正确的 shebang (`#!/bin/bash`, `#!/usr/bin/env python3`).

**钩子的拦截原理:** 任何 hook 脚本若以**非零状态码**退出 (`exit 1`), Git 便会中止当前的操作; 若以零状态码退出 (`exit 0`), Git 则正常继续.

---

### 3.2 核心生命周期钩子与脚本实例

#### pre-commit - 提交前代码质量拦截

**触发时机:** 在 Git 生成 commit 对象之前. 此时暂存区 (index) 已准备好, 但 commit 尚未创建. 这是执行代码风格检查、单元测试、敏感信息扫描的最佳位置.

**示例: 调用 ESLint 对暂存的 JS 文件进行静态检查**

```bash
#!/bin/bash

# 获取本次暂存的所有 .js 文件列表
STAGED_JS_FILES=$(git diff --cached --name-only --diff-filter=ACM | grep '\.js$')

# 若没有 JS 文件被暂存, 直接通过
if [ -z "$STAGED_JS_FILES" ]; then
  exit 0
fi

echo "Running ESLint on staged files..."

# 对每个暂存的 JS 文件执行 ESLint
echo "$STAGED_JS_FILES" | xargs ./node_modules/.bin/eslint

# ESLint 检测到错误时退出码为非 0, Git 将在此处被物理阻断
if [ $? -ne 0 ]; then
  echo ""
  echo "ESLint failed. Commit aborted. Please fix the errors above."
  exit 1
fi

exit 0
```

当 ESLint 报告任何 error 级别的问题时, 脚本以 `exit 1` 退出, Git 的提交流程被**物理中断**, 新的 commit 对象不会被创建.

---

#### commit-msg - 提交信息规范拦截

**触发时机:** 在 commit 对象即将被写入对象库之前. Git 将包含开发者所填 Commit Message 的**临时文件路径**作为第一个参数 (`$1`) 传入该脚本.

**示例: 强制校验 Angular Commit Message 规范**

Angular 规范要求 Commit Message 第一行必须符合以下格式:

```
<type>(<scope>): <subject>

# type 枚举: feat, fix, docs, style, refactor, perf, test, chore, revert
```

```bash
#!/bin/bash

# Git 将 commit message 的临时文件路径作为 $1 传入
COMMIT_MSG_FILE=$1
COMMIT_MSG=$(cat "$COMMIT_MSG_FILE")

# 定义符合 Angular 规范的正则表达式
# type 为必填, scope 为可选, subject 为必填
ANGULAR_REGEX='^(feat|fix|docs|style|refactor|perf|test|chore|revert)(\(.+\))?: .{1,}'

if ! echo "$COMMIT_MSG" | grep -qE "$ANGULAR_REGEX"; then
  echo ""
  echo "ERROR: Invalid commit message format."
  echo "Expected format: <type>(<scope>): <subject>"
  echo "Example: feat(auth): add OAuth2 login support"
  echo "Allowed types: feat, fix, docs, style, refactor, perf, test, chore, revert"
  echo ""
  # 以非零退出码物理阻断提交
  exit 1
fi

exit 0
```

---

### 3.3 团队共享方案: 将 hooks 纳入版本控制

`.git/` 目录是 Git 的元数据目录, 它本身不会被 Git 跟踪, 因此 `.git/hooks/` 中的脚本**无法提交到远端仓库**. 这意味着上述 hooks 脚本只存在于本地, 无法强制团队所有成员执行, 失去了卡点的工程意义.

**工业级解决方案: 自定义 hooks 目录**

```bash
# 第一步: 在项目根目录创建一个受版本控制的 hooks 目录
mkdir .githooks

# 第二步: 将 hooks 脚本存放在此目录并提交
cp .git/hooks/pre-commit .githooks/pre-commit
cp .git/hooks/commit-msg .githooks/commit-msg
git add .githooks/
git commit -m "chore: add team git hooks"

# 第三步: 将 Git 的 hooks 查找路径从默认的 .git/hooks/ 重定向到 .githooks/
git config core.hooksPath .githooks
```

**强制团队执行 (推荐方案):** 在项目的 `package.json` 或 `Makefile` 中加入初始化脚本, 确保每个新克隆仓库的开发者在执行 `npm install` 或 `make setup` 时自动完成 `core.hooksPath` 的配置:

```json
// package.json
{
  "scripts": {
    "prepare": "git config core.hooksPath .githooks && chmod +x .githooks/*"
  }
}
```

`npm install` 会自动触发 `prepare` 脚本, 无需开发者手动配置.

---

## 4. 物理存储垃圾回收

### 4.1 悬空对象的产生机制

Git 对象库中的每一个对象 (blob, tree, commit, tag) 都是不可变的 (immutable). 所谓"修改"历史, 实质上是**创建新对象**, 而非修改旧对象. 当执行以下操作后:

- **`git commit --amend`:** 生成一个新的 commit 对象替换旧的, 旧 commit 对象不再被当前分支引用;
- **`git rebase`:** 生成一批新的 commit 对象构成新历史链, 旧链上的所有 commit 对象不再被任何 ref (分支/标签) 直接或间接引用;
- **`git filter-repo`:** 重写整条历史链, 所有旧 commit、旧 tree 对象均失去引用.

这些失去所有引用指向的对象被称为**悬空对象 (Dangling Objects)**. 它们依然物理存在于 `.git/objects/` 目录的松散文件中, 占用磁盘空间, 但已无法被 Git 的正常操作访问到.

---

### 4.2 底层物理排查: git fsck

```bash
git fsck --lost-found
```

**物理动作:** 该命令扫描 `.git/objects/` 中的全部对象, 并从所有已知引用 (branches, tags, stash, reflogs) 出发, 遍历整个对象图 (object graph). 凡是在对象库中存在, 却无法从任何引用出发到达的对象, 均被报告为悬空对象:

```
dangling commit 7a3f8c2...
dangling blob   1d9e4b5...
dangling tree   a2c6d8e...
```

同时, 该命令会将可恢复的悬空 commit 的内容写入 `.git/lost-found/commit/` 目录, 为误操作后的数据恢复提供最后的机会.

---

### 4.3 垃圾回收命令全参数详解

#### 标准回收: `git gc`

```bash
git gc
```

**物理动作 (完整流程):**

1. **松散对象打包:** 扫描 `.git/objects/` 目录下的零散松散对象 (loose objects), 将它们打包压缩成 `.pack` 文件, 存入 `.git/objects/pack/` 目录. 打包时采用 Delta 压缩: 对于内容相近的对象 (如同一文件的多个版本), 只存储"基础对象 + 差量数据", 大幅缩减物理体积;
2. **Reflog 过期处理:** 清理 reflog 中超过默认过期时间 (默认 90 天) 的旧条目;
3. **悬空对象清理:** 删除已超过默认保护期 (默认 **2 周**) 且不被任何引用指向的松散悬空对象;
4. **索引更新:** 生成新的 `.idx` 索引文件与 `.pack` 文件配套, 供后续对象查找使用.

**设计意图:** 2 周的保护期是 Git 的安全缓冲机制. 若开发者在 2 周内意识到误操作 (如误 rebase), 仍可通过 `git reflog` 找回旧 commit 哈希并恢复.

---

#### 激进彻底清理: `git gc --prune=now --aggressive`

```bash
git gc --prune=now --aggressive
```

**参数详解:**

**`--prune=now`**

覆盖默认的 2 周保护期, 将截止时间设置为"当前时刻". 这意味着: **所有**悬空对象, 无论是 5 分钟前还是 2 年前产生的, 只要此刻没有引用指向它们, 就会被**立即物理抹除**. 执行后, 这些对象从磁盘上彻底消失, 无法恢复.

**`--aggressive`**

开启更深度的优化模式. 常规 `git gc` 在打包时为了速度, 只对近期新增的松散对象执行 Delta 压缩, 不重新处理已在 pack 文件中的对象. `--aggressive` 标志会强制 Git:

1. 对**所有对象** (包括已在 pack 文件中的旧对象) 重新执行一轮更耗时但压缩率更高的 Delta 压缩算法;
2. 增加 Delta 压缩的窗口大小和深度参数, 寻找更优的压缩基底.

**适用场景:** 在执行了 `git filter-repo` 等大规模历史重写操作后, 使用 `git gc --prune=now --aggressive` 进行彻底的磁盘清理, 确保所有旧历史的物理痕迹被完全抹除, 并将仓库体积压缩到最优状态.

> **注意:** `--aggressive` 模式的运行时间在大型仓库上可能非常长 (数十分钟至数小时), 且其压缩收益在日常使用中并不总是显著. 仅在特定场景 (洗库后、归档前) 使用.

---

## 5. 企业级代码合规管理守则

### 5.1 提交签名验证: git commit -S

#### 工程意义

在默认配置下, Git 的提交者身份 (`author` 和 `committer`) 完全基于本地配置的 `user.name` 和 `user.email`, **任何人都可以伪造**:

```bash
git config user.name  "Linus Torvalds"
git config user.email "torvalds@linux-foundation.org"
git commit -m "feat: definitely wrote this myself"
```

这在企业环境中是严重的安全隐患. GPG/SSH 提交签名通过**密码学**解决了这一问题.

#### 操作流程 (GPG 签名)

**第一步: 生成 GPG 密钥对**

```bash
gpg --full-generate-key
# 选择 RSA and RSA, 密钥长度 4096 位
# 填写与 Git 配置一致的姓名与邮箱

# 查看已生成的密钥 ID
gpg --list-secret-keys --keyid-format=long
# 输出示例:
# sec   rsa4096/3AA5C34371567BD2 2024-01-15 [SC]
#       Key ID 为: 3AA5C34371567BD2
```

**第二步: 配置 Git 使用该密钥签名**

```bash
# 告知 Git 使用指定 Key ID 进行签名
git config --global user.signingkey 3AA5C34371567BD2

# 开启全局自动签名 (所有提交均自动附带签名, 无需每次加 -S 参数)
git config --global commit.gpgsign true
```

**第三步: 将公钥上传至 GitHub**

```bash
# 导出 GPG 公钥的 ASCII Armor 格式
gpg --armor --export 3AA5C34371567BD2
# 将输出内容粘贴到 GitHub -> Settings -> SSH and GPG keys -> New GPG key
```

**第四步: 签名提交**

```bash
# 若未开启全局自动签名, 使用 -S 参数手动签名
git commit -S -m "feat: add payment gateway integration"
```

#### 底层原理

签名时, Git 将 commit 对象的完整内容 (包括 tree hash、parent hash、author、message 等) 作为待签名数据, 使用开发者的 GPG 私钥进行 RSA 签名, 将签名结果嵌入 commit 对象的 `gpgsig` 字段.

GitHub 收到该 commit 后, 使用开发者上传的**公钥**对签名进行验证: 若公钥能成功解密并还原出与 commit 内容一致的哈希, 则确认签名有效, 在 UI 上显示绿色 **Verified** 标志. 由于私钥仅由开发者本人持有, 第三方无法伪造有效签名, 实现了**提交者身份不可伪造**的工程保证.

---

### 5.2 保护分支策略: Protected Branches

#### 策略定义

在企业中央仓库 (GitHub/GitLab/Gitee) 中, 将 `main`、`master`、`release/*` 等核心分支配置为**保护分支 (Protected Branches)**. 保护规则在服务端 (remote) 强制执行, 无论客户端如何配置, 均无法绕过.

**GitHub 配置路径:**

```
Repository -> Settings -> Branches -> Branch protection rules -> Add rule
```

**核心防护规则矩阵:**

| 规则 | 说明 | 工程意义 |
|---|---|---|
| Require a pull request before merging | 禁止直接 push, 所有变更必须通过 PR/MR | 强制代码审查流程 |
| Require approvals (N reviewers) | PR 必须获得 N 位 reviewer 批准方可合入 | 防止单人操控代码库 |
| Require status checks to pass | 合入前必须通过指定的 CI 检查 (如单元测试、lint) | 保证主干代码质量 |
| Require linear history | 禁止合并提交 (merge commit), 强制使用 rebase 或 squash | 保持主干历史线性, 便于 bisect 和回滚 |
| **Do not allow force pushes** | **硬性禁止 `git push --force`** | **防止历史被单方面重写, 保护所有人的历史完整性** |
| Do not allow deletions | 禁止删除保护分支 | 防止误操作或恶意删除生产分支 |

#### Force Push 禁令的工程意义

`git push --force` 是历史重构操作 (rebase, filter-repo) 后推送到远端的必要手段. 但在团队协作中, 若任何成员均可对 `main` 分支执行强推, 则意味着:

1. 任意历史节点可被单方面、不经审查地抹除;
2. 其他成员本地与远端的历史产生分叉, 无法正常 `git pull`;
3. CI/CD 系统中基于 commit hash 的部署引用可能失效, 引发生产事故.

保护分支的 "Do not allow force pushes" 规则从**服务端**层面物理拦截此类操作, 确保 `main` 分支的历史具备不可篡改性, 是企业级 Git 工作流的最后一道物理防线.
