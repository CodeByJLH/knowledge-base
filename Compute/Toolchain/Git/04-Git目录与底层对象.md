# .git 目录与底层对象

---

## 本章教学目录

1. [配置级别与物理路径](#1-配置级别与物理路径)
2. [内容寻址键值对数据库](#2-内容寻址键值对数据库)
3. [四大核心对象](#3-四大核心对象)
4. [串联底层](#4-串联底层)
5. [指针文件与位置追踪](#5-指针文件与位置追踪)
6. [本章小结](#6-本章小结)

---

## 1. 配置级别与物理路径

### 进入隐藏目录

任何一个由 `git init` 初始化的项目根目录下, 都会存在一个名为 `.git` 的隐藏目录. 这个目录是 Git 的神经中枢, 所有版本历史、对象数据、配置信息都物理存储于此. 在 Linux 或 macOS 终端中, 可以通过以下命令查看其内容:

```bash
ls -a        # 确认 .git 目录存在
ls -la .git  # 查看 .git 目录下的完整内容
```

在 Windows 的 PowerShell 中等价命令为:

```powershell
Get-ChildItem -Force .git
```

### .git 目录核心骨架

一个标准的 `.git` 目录结构如下所示:

```
.git/
|-- HEAD
|-- config
|-- index
|-- objects/
|   |-- info/
|   `-- pack/
|-- refs/
|   |-- heads/
|   `-- tags/
`-- hooks/
    |-- pre-commit.sample
    `-- commit-msg.sample
```

各节点的物理职责如下:

| 路径 | 物理职责 |
|------|----------|
| `HEAD` | 一个纯文本文件, 记录当前工作区所在的分支引用或直接指向某个 commit 哈希, 是 Git 定位"当前位置"的唯一入口. |
| `config` | 仓库级别的配置文件, 以 INI 格式存储 remote 地址、用户信息、分支追踪关系等本地配置, 其优先级高于全局配置 `~/.gitconfig`. |
| `index` | 也称为"暂存区(Staging Area)", 是一个二进制格式的索引文件, 记录了下一次 commit 将要打包进去的所有文件的路径、权限以及对应的 blob 对象哈希. |
| `objects/` | Git 的核心数据仓库, 以内容寻址的方式存储所有 blob、tree、commit、tag 四种底层对象的压缩二进制数据. |
| `refs/` | 存放所有"具名指针"的目录, `refs/heads/` 下每一个文件对应一个本地分支, `refs/tags/` 下每一个文件对应一个标签. |
| `hooks/` | 存放钩子脚本的目录, Git 在执行特定操作(如 commit、push)前后会自动调用其中的可执行脚本, 以 `.sample` 后缀结尾的文件为示例, 默认不激活. |

---

## 2. 内容寻址键值对数据库

### Git 的本质

在表层, Git 呈现为一个版本控制工具. 但剥开这层外壳, Git 在底层实现上是一个精妙的**内容寻址键值对数据库(Content-Addressable Key-Value Database)**. 理解这一点, 是真正理解 Git 所有行为的钥匙.

所谓"键值对数据库", 是指 Git 的每一次数据存储操作, 本质上都是一次 `put(key, value)`:

- **Value(值)**: 任何要被 Git 追踪的内容——文件的原始字节流、目录结构的描述信息、一次提交的元数据.
- **Key(键)**: 由该内容本身通过 SHA-1 算法计算出的一个唯一哈希值, 与文件名、路径、时间等任何外部因素无关.

这意味着, Git 中没有任何数据是通过"文件名"来寻址的. 一切检索, 皆通过内容的哈希.

### 哈希密码: SHA-1 的运作方式

当任何内容被存入 Git 时, Git 会按照以下固定格式构造一个字符串:

```
"blob" + " " + 内容字节长度 + "\0" + 文件原始内容
```

随后对这整个字符串执行 SHA-1 算法, 生成一个 **40 位十六进制字符串**, 即该内容的唯一标识符. 例如:

```bash
# 手动模拟 Git 计算 blob 哈希的方式
echo -n "hello world" | git hash-object --stdin
# 输出: 95d09f2b10159347eece71399a7e2e907ea3df4f
```

SHA-1 的数学性质保证了两个不同内容极难(概率上趋近于不可能)产生相同的哈希值. 反之, **相同的内容必然永远产生相同的哈希值**. 这一特性是 Git 去重与完整性校验的基石.

> Git 正在逐步向 SHA-256 迁移(即 `git init --object-format=sha256`), 以应对 SHA-1 的理论碰撞风险. 但当前绝大多数仓库仍使用 SHA-1.

### 物理藏匿方式: 40 位哈希如何映射到磁盘

Git 并不会将所有对象文件都堆放在 `objects/` 目录的根层. 面对一个大型项目可能存在的数十万个对象, 这将导致操作系统在单一目录下检索文件时性能急剧下降(这是大多数文件系统的固有瓶颈).

Git 的解决方案是**对哈希值进行两段式拆分**:

- 取 40 位哈希的**前 2 位**作为 `objects/` 下的**子目录名**.
- 取**后 38 位**作为该子目录下的**文件名**.

以哈希值 `95d09f2b10159347eece71399a7e2e907ea3df4f` 为例, 其物理存储路径为:

```
.git/objects/95/d09f2b10159347eece71399a7e2e907ea3df4f
```

这种设计将理论上最多约 2^160 个对象分散到最多 256 个子目录中(`00` 到 `ff`), 每个子目录下的文件数量被均匀分摊, 从而将单目录文件检索的时间复杂度压制在可控范围内.

此外, 对象文件本身以 **zlib 压缩**格式存储, 进一步减少磁盘占用.

---

## 3. 四大核心对象

`.git/objects/` 目录中存储的所有对象, 按类型只有四种. 它们是 Git 整个版本历史的物理载体. 理解它们各自的职责边界, 是读懂 Git 行为的前提.

### 3.1 blob 对象——数据快照

**blob(Binary Large Object)** 是最基础的存储单元.

**它存什么**: 文件在某一时刻的**原始字节内容**, 仅此而已.

**它不存什么**: 文件名、文件路径、目录层级、文件权限. 这些元数据一概不在 blob 对象内部.

这一设计产生了一个至关重要的推论: **两个内容完全相同的文件, 在 Git 中只占用一份物理空间.** 因为 SHA-1 是内容的函数——相同内容产生相同哈希, Git 不会重复写入. 无论这两个文件叫什么名字、放在哪个目录下.

```
blob 对象内部结构 (逻辑示意):
+---------------------------+
| header: "blob <size>\0"   |
+---------------------------+
| 文件的原始字节内容          |
+---------------------------+
```

可以用以下底层命令验证一个 blob 对象的内容:

```bash
# 查看一个 blob 对象的类型与内容
git cat-file -t 95d09f2b  # 输出: blob
git cat-file -p 95d09f2b  # 输出: 文件的原始内容
```

### 3.2 tree 对象——目录树

如果说 blob 是一个个孤立的文件内容快照, 那么 **tree 对象**就是把这些快照重新组织成完整目录结构的"目录表".

**它存什么**: 某个目录在某一时刻的**完整元数据列表**. 每一条记录包含:
- 文件模式(Unix 权限位, 如 `100644` 表示普通文件, `040000` 表示子目录)
- 对象类型(`blob` 或 `tree`)
- 指向该条目的 **SHA-1 哈希指针**
- **真正的文件名或子目录名**(文件名存放在 tree 对象中, 而非 blob 中)

**它不存什么**: 文件的原始内容(内容由 blob 负责).

tree 对象可以嵌套引用其他 tree 对象(即子目录), 从而递归地描述任意深度的目录结构.

```
tree 对象内部结构 (逻辑示意):
+-----------------------------------------------+
| 100644 blob a8c3f...  README.md               |
| 100644 blob 4b825...  main.go                 |
| 040000 tree 9daeaf... src/                    |
+-----------------------------------------------+
            |                         |
            v                         v
      (blob 对象)               (另一个 tree 对象,
      README.md 的内容           描述 src/ 子目录)
```

```bash
# 查看一个 tree 对象的内容
git cat-file -p HEAD^{tree}
# 输出类似:
# 100644 blob a8c3f...  README.md
# 040000 tree 9daeaf... src
```

### 3.3 commit 对象——提交记录

**commit 对象**是 Git 历史叙事的核心载体. 每一次 `git commit` 都会在 `objects/` 目录中写入一个新的 commit 对象.

**它存什么**:

| 字段 | 说明 |
|------|------|
| `tree` | 指向**顶层 tree 对象**的 SHA-1 哈希, 代表本次提交时整个工作区的完整目录快照 |
| `parent` | 指向**父 commit 对象**的 SHA-1 哈希(首次提交无此字段; 合并提交有两个 parent)|
| `author` | 作者姓名、邮箱及操作时间戳 |
| `committer` | 提交者姓名、邮箱及提交时间戳(rebase 时与 author 不同)|
| `commit message` | 提交说明文本 |

**parent 字段**是 Git 构建版本历史的核心机制. 每个 commit 通过 parent 指针指向前一个 commit, 从而在所有 commit 对象之间形成一条**有向无环图(DAG, Directed Acyclic Graph)**. 这条链就是我们通过 `git log` 看到的历史.

```
commit 对象链 (DAG 示意):

  C1 <-- C2 <-- C3 <-- C4 (HEAD -> main)
  |       |      |      |
  tree1  tree2  tree3  tree4
```

```bash
# 查看一个 commit 对象的原始内容
git cat-file -p HEAD
# 输出:
# tree   4b825dc642cb6eb9a060e54bf8d69288fbee4904
# parent 9fceb0222e3a5b...
# author  Zhang San <zhang@example.com> 1720000000 +0800
# committer Zhang San <zhang@example.com> 1720000000 +0800
#
# feat: add initial implementation
```

### 3.4 tag 对象——附注标签

**tag 对象**是四种对象中唯一专门为"版本里程碑标注"而设计的类型. 它对应 `git tag -a` 创建的**附注标签(Annotated Tag)**.

**它存什么**:

| 字段 | 说明 |
|------|------|
| `object` | 所标记目标(通常是某个 commit)的 SHA-1 哈希 |
| `type` | 所指向对象的类型(通常为 `commit`)|
| `tag` | 标签名称(如 `v1.0.0`)|
| `tagger` | 签名者姓名、邮箱及时间戳 |
| `tag message` | 独立的标签说明文本, 与 commit message 完全分离 |

tag 对象的关键特性在于它是一个**独立的物理对象**, 有自己的 SHA-1 哈希. 它不是简单地在 refs 文件中写入一个 commit 哈希(那是轻量标签的做法), 而是在 `objects/` 中创建一个额外的 tag 对象层, 再由 refs 文件指向该 tag 对象. 这使得 tag 对象可以携带额外的元数据和 GPG 签名信息.

```bash
# 创建一个附注标签
git tag -a v1.0.0 -m "Release version 1.0.0"

# 查看 tag 对象的原始内容
git cat-file -p v1.0.0
# 输出:
# object 9fceb02...
# type   commit
# tag    v1.0.0
# tagger Zhang San <zhang@example.com> 1720000000 +0800
#
# Release version 1.0.0
```

---

## 4. 串联底层

前三节建立了对象模型的静态认知. 本节将这些概念串联为动态流程, 还原每一次 `add` 和 `commit` 操作背后, 物理磁盘上真正发生的事情.

### 第一步: `git add` 时 Git 做了什么

假设你在项目根目录下新建了一个文件 `hello.txt`, 内容为 `hello world`, 然后执行 `git add hello.txt`.

Git 在磁盘上按顺序完成以下动作:

**1. 读取文件内容, 计算 SHA-1 哈希.**

Git 读取 `hello.txt` 的原始字节, 拼接 blob 头部信息, 计算出 SHA-1 哈希值, 例如 `95d09f2b...`.

**2. 创建 blob 对象, 写入 objects/ 目录.**

Git 将 `hello.txt` 的内容以 zlib 压缩后, 写入:

```
.git/objects/95/d09f2b10159347eece71399a7e2e907ea3df4f
```

此时, 文件内容已被永久保存. 即使你随后删除了 `hello.txt`, 这份数据仍在 `objects/` 中安全存档.

**3. 更新 index 文件(暂存区).**

Git 在 `.git/index` 这个二进制文件中新增一条记录, 将文件路径 `hello.txt`、文件权限 `100644` 与刚刚生成的 blob 哈希 `95d09f2b...` 三者绑定在一起.

index 文件此时的逻辑内容类似于:

```
100644 95d09f2b...  hello.txt
```

这就是"暂存区"的物理本质——它是一张登记了"下一次 commit 应该包含哪些文件以及其对应 blob 哈希"的索引表.

### 第二步: `git commit` 时 Git 做了什么

执行 `git commit -m "init"` 后, Git 按顺序完成以下动作:

**1. 将 index 的结构打包成 tree 对象.**

Git 读取 `.git/index` 中当前暂存的所有记录, 按目录层级递归生成 tree 对象. 根目录对应的顶层 tree 对象(例如哈希为 `4b825d...`)被写入 `objects/` 目录.

**2. 创建 commit 对象.**

Git 构造一个新的 commit 对象, 其内容包含:
- 指向刚创建的顶层 tree 对象的哈希 `4b825d...`
- 指向父 commit 的哈希(若为首次提交则无此字段)
- 当前的 `user.name`、`user.email` 以及时间戳
- 提交说明 `"init"`

这个 commit 对象(例如哈希为 `a1b2c3...`)被写入 `objects/` 目录.

**3. 更新分支指针与 HEAD.**

Git 找到当前分支对应的 refs 文件(例如 `.git/refs/heads/main`), 将其内容更新为新 commit 的哈希 `a1b2c3...`. 由于 `HEAD` 文件指向的是 `refs/heads/main` 这个引用, 所以 HEAD 也随之间接指向了最新的 commit.

整个流程如下图所示:

```
执行 git add 后:
  磁盘:  objects/95/d09f2b... (blob: "hello world")
  index: 100644 95d09f2b... hello.txt

执行 git commit 后:
  磁盘:  objects/4b/825d...   (tree -> 95d09f2b... "hello.txt")
         objects/a1/b2c3...   (commit -> tree:4b825d..., msg:"init")
  refs:  .git/refs/heads/main = a1b2c3...
  HEAD:  ref: refs/heads/main  (间接指向 a1b2c3...)
```

---

## 5. 指针文件与位置追踪

对象数据库记录的是"有什么", 而指针文件回答的是"现在在哪里". 二者共同构成 Git 完整的状态模型.

### HEAD 文件: 当前位置的唯一入口

`HEAD` 是 `.git/` 目录下最重要的单个文件. 可以直接查看其内容:

```bash
cat .git/HEAD
# 正常状态下的输出:
# ref: refs/heads/main
```

这一行文本揭示了 `HEAD` 的物理本质: 它**不是**一个直接指向 commit 哈希的指针, 而是一个**指向某个分支引用的符号引用(Symbolic Reference)**. Git 先通过 `HEAD` 找到活动分支(如 `main`), 再通过该分支的 refs 文件找到最新的 commit 哈希. 这是一种两级间接寻址.

#### 头指针分离状态(Detached HEAD)

当执行 `git checkout <commit-hash>` 或 `git checkout <tag>` 直接切换到某个历史 commit 时, `HEAD` 文件的内容会变成一个裸露的 40 位哈希, 而不再是分支引用:

```bash
cat .git/HEAD
# Detached HEAD 状态下的输出:
# 9fceb02214d4e3f2831f7ccd04ed51b25b66f5a0
```

这就是**头指针分离状态(Detached HEAD State)**. 此时 HEAD 直接指向一个具体的 commit 对象, 与任何分支完全脱钩. 在此状态下新建的 commit 不属于任何分支, 一旦切回其他分支, 这些 commit 将因为没有任何引用指向它们而随时面临被垃圾回收的风险(除非及时创建新分支来保存它们).

### refs/ 目录: 具名指针的物理家园

`refs/` 目录是所有"有名字的指针"的存放地. 其核心子目录为:

- **`refs/heads/`**: 存放所有本地分支. 每个分支对应一个文件, 文件名即分支名, 文件内容为该分支当前指向的 commit 哈希. 例如:

```bash
cat .git/refs/heads/main
# 输出: a1b2c3d4e5f6...  (一个 40 位的 commit 哈希)
```

- **`refs/tags/`**: 存放所有标签的引用. 具体内容因标签类型而不同(详见下文).

- **`refs/remotes/`**: 存放远程跟踪分支(执行 `git fetch` 后生成), 如 `refs/remotes/origin/main`.

每个 refs 文件都极为精简——在未压缩的情况下, 它就是一个仅含 41 个字节(40 位哈希 + 换行符)的纯文本文件.

### 关键对比: 轻量标签与附注标签的物理差异

这是 Git 初学者最容易混淆的概念之一. 二者在物理磁盘上的存储方式有根本性的区别.

#### 轻量标签(Lightweight Tag)

```bash
git tag v0.9  # 创建轻量标签
cat .git/refs/tags/v0.9
# 输出: a1b2c3d4e5f6...  (直接是某个 commit 的哈希)
```

轻量标签在物理上**仅仅是一个 refs 文件**, 其内容直接是某个 commit 对象的 40 位哈希值. 它与一个普通的本地分支文件在结构上**没有任何区别**, 唯一的差异是它存放在 `refs/tags/` 而非 `refs/heads/`. 磁盘上**不会**为轻量标签创建任何新的对象文件.

#### 附注标签(Annotated Tag)

```bash
git tag -a v1.0.0 -m "Release version 1.0.0"  # 创建附注标签
cat .git/refs/tags/v1.0.0
# 输出: 7e8f9a0b1c2d...  (这不是 commit 的哈希! 这是 tag 对象的哈希)
```

附注标签在 `objects/` 目录中创建了一个**独立的 tag 对象**(详见第 3.4 节). `refs/tags/` 下对应的引用文件指向的是这个 **tag 对象**的哈希, 而非直接指向 commit.

这形成了一条更长的间接链:

```
HEAD
  |
  v
refs/heads/main  -->  commit 对象
                           ^
refs/tags/v1.0.0  -->  tag 对象  --+
                                    |
                                    +-->  commit 对象(被标记的提交)
```

两种标签的物理差异对比总结如下:

| 对比维度 | 轻量标签 | 附注标签 |
|----------|----------|----------|
| 是否创建新对象 | 否 | 是(在 objects/ 中创建 tag 对象)|
| refs 文件指向 | 直接指向 commit 哈希 | 指向 tag 对象哈希 |
| 携带元数据 | 无 | 有(签名者、时间戳、标签说明)|
| 支持 GPG 签名 | 否 | 是 |
| 磁盘占用 | 极小(仅 refs 文件)| 略大(refs 文件 + tag 对象文件)|
| 适用场景 | 本地临时标记、私有书签 | 正式发布版本、需要追责的里程碑 |

理解了这一差异, 就能解释为何 `git describe` 默认只识别附注标签(因为附注标签在对象数据库中有物理实体), 以及为何在执行 `git push --tags` 时两种标签的推送行为完全相同(因为二者都有 refs 条目).

---

## 6. 本章小结

本章从物理文件系统的视角, 系统拆解了 `.git` 目录的完整结构. 核心结论可归纳为三点:

1. **Git 的本质是内容寻址数据库.** 所有数据以 SHA-1 哈希为键, 以 zlib 压缩的对象文件为值, 存储在 `objects/` 的两级目录结构下.

2. **四种对象各司其职, 协同构建版本历史.** blob 管内容, tree 管结构, commit 管历史(DAG), tag 管里程碑. 它们通过哈希指针相互串联, 形成一张完整的有向无环图.

3. **指针文件是轻量的状态索引.** `HEAD`、`refs/heads/*`、`refs/tags/*` 都是纯文本文件, 其内容是 40 位哈希或符号引用. Git 的所有"当前状态"都由这几个文件决定.

掌握了这些底层机制, 后续章节中涉及的分支合并、变基、冲突解决等表层操作, 都将有迹可循.
