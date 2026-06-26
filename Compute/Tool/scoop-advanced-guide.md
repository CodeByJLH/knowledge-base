# Scoop 进阶实战: 从底层原理到自定义配置

> **作者视角**: 本指南以"系统洁癖 DevOps 工程师"的视角撰写。Scoop 不只是一个安装工具——它是一套在 Windows 上实践 Linux 包管理哲学的完整方案。读完本文, 你将理解每一个设计决策背后的"为什么"。

---

## 目录

1. [核心架构与"铁三角"协作逻辑](#1-核心架构与铁三角协作逻辑)
2. ["手术刀"解包工具的底层原理](#2-手术刀解包工具的底层原理)
3. [基础语法与高效操作清单](#3-基础语法与高效操作清单)
4. [高频报错与故障排查](#4-高频报错与故障排查)
5. [进阶: 手搓自定义配置与私有仓库](#5-进阶手搓自定义配置与私有仓库)

---

## 1. 核心架构与"铁三角"协作逻辑

Scoop 的根目录(默认为 `%USERPROFILE%\scoop`)下的三个核心目录——`apps`、`buckets`、`shims`——并非简单的文件夹, 而是一套经过精密设计的协作体系。理解它们的运作逻辑, 是掌握 Scoop 一切高级操作的前提。

```
~/scoop/
├── apps/          ← 物理存放地(二进制仓库)
├── buckets/       ← 图纸仓库(安装元数据)
├── shims/         ← 透明入口(PATH 代理层)
├── cache/         ← 下载缓存
└── persist/       ← 持久化用户数据
```

---

### 1.1 `apps` — 物理存放地

#### 目录结构剖析

安装任意一个应用后, `apps` 目录的结构如下: 

```
apps/
└── neovim/
    ├── 0.9.5/          ← 版本号目录(物理文件)
    │   ├── bin/
    │   │   └── nvim.exe
    │   └── ...
    ├── 0.10.0/         ← 另一个版本(多版本共存)
    │   └── ...
    └── current/        ← Symbolic Link, 指向当前激活版本
        └── ...         (实际上是 0.10.0 的镜像入口)
```

#### Symbolic Link 机制: 为什么这样设计？

`current` 是一个 **NTFS 目录符号链接(Junction / Symlink)**, 而非文件拷贝。当你运行 `scoop install neovim` 时, Scoop 实际执行了以下步骤: 

```powershell
# Scoop 内部等效逻辑(简化)
New-Item -ItemType Directory -Path "apps\neovim\0.10.0"
# ... 解压文件到版本目录 ...
# 创建/更新符号链接
cmd /c mklink /J "apps\neovim\current" "apps\neovim\0.10.0"
```

这个设计带来了三个关键能力: 

| 能力 | 实现原理 |
|------|----------|
| **多版本共存** | 每个版本独占自己的物理目录, 互不干扰 |
| **秒级版本切换** | `scoop reset app@version` 本质是**重定向符号链接**, 无需拷贝文件 |
| **shims 解耦** | shims 只需指向 `current/bin/`, 版本升级时 shims 无需更新 |

#### 版本切换的底层操作

```powershell
scoop reset neovim@0.9.5
# 等效于: 
# 1. 删除 current 符号链接
# 2. 重建: mklink /J current 0.9.5
# 3. 耗时: < 100ms(无文件 I/O)
```

> **洁癖注记**: 版本目录之间完全隔离, 不存在"升级覆盖"导致的文件残留问题。旧版本目录在 `scoop cleanup` 之前始终完整保留。

---

### 1.2 `buckets` — 图纸仓库

#### 本质: Git 仓库 + JSON Manifest 集合

`buckets` 目录下的每一个子目录都是一个完整的 **Git 仓库**: 

```
buckets/
├── main/              ← 官方主仓库(git clone 自 GitHub)
│   ├── .git/
│   └── bucket/
│       ├── git.json
│       ├── neovim.json
│       └── ...        ← 每个 .json 文件是一份"安装图纸"
├── extras/            ← 官方扩展仓库
└── my-private-bucket/ ← 自定义私有仓库
```

#### 安装流的数据驱动过程

当你执行 `scoop install neovim` 时, Scoop 的内部流程完全由 JSON 驱动: 

```
执行命令
   │
   ▼
遍历所有 bucket 目录, 查找 neovim.json
   │
   ▼
解析 JSON: 获取 download URL、hash、bin 路径、依赖
   │
   ▼
下载 → 校验 hash → 解包 → 创建版本目录
   │
   ▼
建立 current 符号链接 → 生成 shims
   │
   ▼
执行 pre_install / post_install 钩子脚本
```

#### Manifest 驱动安装的核心价值

- **可审计**: 安装逻辑完全明文, 无黑盒脚本
- **可版本控制**: 通过 `git log bucket/neovim.json` 追溯任意版本的安装记录
- **可离线复现**: 固定 bucket 的 git commit, 可精确复现历史环境

---

### 1.3 `shims` — 透明入口(核心设计精华)

这是 Scoop 中最具工程美感的设计, 也是它区别于"绿色软件解压党"的本质所在。

#### 传统做法的问题: PATH 环境变量的熵增

传统软件安装模式(或手动管理工具)通常向 `PATH` 中追加路径: 

```
PATH = C:\tools\git\bin;
       C:\tools\nodejs\;
       C:\tools\python312\;
       C:\tools\python310\;   ← 多版本冲突
       C:\tools\neovim\bin;
       ... (50+ 条目后变成维护噩梦)
```

**问题一览: **
- PATH 条目过多导致命令解析变慢
- 多版本工具的 bin 目录相互覆盖
- 卸载后残留 PATH 条目(注册表污染)
- 跨用户/跨机器迁移困难

#### Scoop 的解法: Shim = 统一代理层

Scoop 只向 PATH 添加**一个目录**: `~/scoop/shims`。  
该目录下为每个已安装的可执行文件生成一个"垫片"。

```
shims/
├── nvim.exe        ← shim 可执行文件(~2KB)
├── nvim.shim       ← shim 配置文件(纯文本)
├── git.exe
├── git.shim
└── node.exe
    node.shim
```

`.shim` 文件内容示例(`nvim.shim`): 

```ini
path = C:\Users\you\scoop\apps\neovim\current\bin\nvim.exe
args =
```

#### Shim 的运行转发逻辑

```
用户在终端输入: nvim myfile.txt
        │
        ▼
Shell 在 PATH 中找到: ~/scoop/shims/nvim.exe
        │
        ▼
nvim.exe 读取同目录下的 nvim.shim
        │
        ▼
执行真实路径: apps\neovim\current\bin\nvim.exe myfile.txt
        │
        ▼
(进程替换, 用户无感知)
```

`shim.exe` 本质上是一个极轻量的 **进程启动器(Process Launcher)**, 使用 `CreateProcess` API 将控制权转交给真实可执行文件, 并完整传递所有参数和环境变量。

#### 版本切换时 Shim 的行为

```
scoop reset neovim@0.9.5 执行时: 

1. apps/neovim/current → 重定向到 0.9.5/
2. shims/nvim.shim 内容不变(仍指向 current/bin/nvim.exe)
3. current 已指向 0.9.5, 故 shim 自动生效旧版本

整个过程: shim 文件零修改, 路径动态解析
```

> **设计哲学总结**: Shim 层将"逻辑路径"与"物理路径"解耦。`PATH` 只需知道 shims 目录存在, 其余一切由符号链接和 shim 配置文件在运行时动态解析。这与 Linux 的 `update-alternatives` 机制在哲学上高度同构。

---

## 2. "手术刀"解包工具的底层原理

Windows 软件安装包格式复杂多样——`.zip`、`.7z`、`.msi`、`.exe`(Inno Setup / NSIS / WiX)……  
Scoop 通过引入专业解包工具链, 将这些格式"外科手术式"地拆解为纯文件, 从而绕过安装程序本身。

---

### 2.1 7-Zip — 基础压缩包处理

**工具定位**: Scoop 的"标准件", 处理 `.zip`、`.7z`、`.tar.gz`、`.tar.xz` 等通用格式。

**Scoop 内部调用方式**: 
```powershell
# Scoop 等效逻辑
& "$env:SCOOP\apps\7zip\current\7z.exe" x "downloaded.7z" -o"apps\app\version\" -y
```

**为什么不用 Windows 内置解压？**  
Windows 内置的 `Expand-Archive` 只支持 `.zip`, 且速度显著慢于 7-Zip。Scoop 将 7-Zip 作为自举依赖(安装 Scoop 本体时最先安装), 确保后续所有解包操作一致可靠。

---

### 2.2 `innounp` — 拆解 Inno Setup 格式的 `.exe`

**背景**: 大量 Windows 软件(如 IrfanView、Notepad++)使用 **Inno Setup** 打包, 安装程序是一个自解压 `.exe`, 正常双击会触发 UAC 并写入注册表。

**innounp 的工作原理**: 

Inno Setup 的 `.exe` 文件内嵌了一个结构化数据段(`{app}` 压缩块), `innounp` 通过解析该格式的内部结构, 直接提取其中的文件, 完全**绕过安装程序的执行逻辑**: 

```powershell
# innounp 解包等效命令
innounp.exe -x installer.exe -d output_dir\

# 输出结构示例: 
# output_dir/
# ├── {app}/
# │   ├── program.exe
# │   └── lib/
# └── {tmp}/
```

Scoop Manifest 中的声明方式: 
```json
{
  "installer": {
    "script": ["innounp -x -d \"$dir\" \"$fname\""]
  }
}
```

**安全价值**: innounp 是纯文件解析器, 不执行任何安装程序逻辑, 因此: 
- 不写注册表
- 不触发 UAC
- 不执行 `[Run]` 段中定义的安装后脚本

---

### 2.3 `dark`(WiX Toolset)— 反编译 `.msi` 数据库

**背景**: `.msi` 是 Windows Installer 数据库格式(本质是 COM 结构化存储), 企业软件(如 SQL Server 工具、各种 SDK)大量使用此格式。标准安装需要 `msiexec.exe`, 会深度修改系统状态。

**`dark` 的工作原理**: 

`dark` 是 WiX Toolset 的反编译工具, 能将 `.msi` 文件当作**数据库**来读取, 提取其中的 `File` 表, 将所有二进制文件 Cabinet(`.cab`)解压出来: 

```powershell
# dark 解包等效命令
dark.exe -x output_dir installer.msi

# 输出结构示例: 
# output_dir/
# └── File/
#     ├── program.exe
#     ├── helper.dll
#     └── ...
```

`.msi` 文件的内部结构(简化): 
```
MSI Database
├── File Table        ← dark 提取此表对应的二进制数据
├── Registry Table    ← Scoop 忽略(不执行注册表写入)
├── Shortcut Table    ← Scoop 忽略(不创建快捷方式)
└── CustomAction Table← Scoop 忽略(不执行自定义动作)
```

---

### 2.4 综合分析: 为什么能绕过 UAC 和系统污染？

```
传统安装流: 
用户双击 → UAC 弹窗(需管理员权限)→ 安装程序运行
  → 写 C:\Program Files\(需管理员)
  → 写 HKLM 注册表(需管理员)
  → 写 C:\Windows\System32\(需管理员)

Scoop 安装流: 
下载文件 → [7zip/innounp/dark] 纯文件解析
  → 写 %USERPROFILE%\scoop\apps\(用户目录, 无需权限)
  → 写 %USERPROFILE%\scoop\shims\(用户目录, 无需权限)
  → 修改 HKCU PATH(用户级注册表, 无需权限)
```

**关键洞察**: UAC 的存在是因为安装程序**需要执行代码**来完成系统级操作。Scoop 通过解包工具将"安装"退化为纯粹的"文件复制", 彻底消除了执行安装程序代码的必要性——没有执行, 就没有权限需求。

---

## 3. 基础语法与高效操作清单

### 3.1 核心命令速查表

#### 基础管理

| 命令 | 说明 |
|------|------|
| `scoop search <keyword>` | 在所有已添加的 bucket 中搜索应用(支持模糊匹配) |
| `scoop install <app>` | 安装应用(自动处理依赖) |
| `scoop install <bucket>/<app>` | 从指定 bucket 安装, 解决同名冲突 |
| `scoop install <app>@<version>` | 安装指定历史版本(需 bucket 中有对应记录) |
| `scoop uninstall <app>` | 卸载应用(保留 persist 数据) |
| `scoop uninstall -p <app>` | 卸载并**同时删除** persist 持久化数据 |
| `scoop update` | 更新 Scoop 本体及所有 bucket 的 git 索引 |
| `scoop update <app>` | 更新指定应用到最新版本 |
| `scoop update *` | 更新所有已安装的应用 |
| `scoop status` | 检查哪些已安装应用有可用更新(对比本地版本与 bucket 索引) |
| `scoop list` | 列出所有已安装应用及其版本 |
| `scoop info <app>` | 显示应用的详细元数据(来源 bucket、版本、主页、依赖等) |
| `scoop home <app>` | 在浏览器中打开应用的官方主页 |

#### 维护与清理

| 命令 | 说明 |
|------|------|
| `scoop checkup` | 全面环境体检, 检测符号链接支持、依赖工具、Windows Defender 排除项等 |
| `scoop cache show` | 查看下载缓存列表及占用空间 |
| `scoop cache rm <app>` | 删除指定应用的下载缓存 |
| `scoop cache rm *` | **清空所有**下载缓存(释放空间必备) |
| `scoop cleanup <app>` | 删除指定应用的旧版本目录(仅保留 current) |
| `scoop cleanup *` | 清理所有应用的旧版本目录 |
| `scoop cleanup -k <app>` | 清理旧版本时同时删除对应的已下载缓存 |
| `scoop cleanup -k *` | 清理所有旧版本及其缓存(最彻底的空间回收) |

#### 版本管理

| 命令 | 说明 |
|------|------|
| `scoop reset <app>` | 重建指定应用的 shim 和符号链接(修复损坏时使用) |
| `scoop reset <app>@<version>` | 将应用**回滚**到指定版本(重定向 current 符号链接) |
| `scoop reset *` | 重建所有应用的 shim, 用于批量修复环境 |
| `scoop hold <app>` | **锁定**应用版本, `update *` 时跳过此应用 |
| `scoop unhold <app>` | 解锁应用版本, 恢复自动更新 |

#### Bucket 管理

| 命令 | 说明 |
|------|------|
| `scoop bucket list` | 列出所有已添加的 bucket 及其来源 URL |
| `scoop bucket add <name> <url>` | 添加自定义 bucket |
| `scoop bucket add extras` | 添加官方 extras bucket(快捷方式) |
| `scoop bucket rm <name>` | 移除 bucket(不影响已安装应用) |
| `scoop bucket known` | 列出所有 Scoop 官方认可的 bucket |

#### 配置管理

| 命令 | 说明 |
|------|------|
| `scoop config` | 查看所有当前配置项 |
| `scoop config <key> <value>` | 设置配置项 |
| `scoop config rm <key>` | 删除配置项(恢复默认值) |
| `scoop config proxy 127.0.0.1:7890` | 设置代理(见故障排查章节) |
| `scoop config aria2-enabled true` | 启用 aria2 多线程下载 |
| `scoop config show-update-log false` | 关闭 `update *` 时的详细 git 日志(减少噪音) |

---

### 3.2 进阶组合操作

```powershell
# 一键全量更新并清理旧版本(推荐定期执行)
scoop update * && scoop cleanup * -k

# 查看某应用安装了哪些版本(ls apps/<app> 等效)
Get-ChildItem "$env:SCOOP\apps\neovim"

# 批量安装开发环境(幂等操作, 已安装的会跳过)
scoop install git neovim nodejs python gcc

# 导出已安装列表(用于新机器复现环境)
scoop export > scoop-export.json

# 从导出文件恢复环境(新机器导入)
scoop import scoop-export.json

# 检查单个应用的 manifest 内容
cat "$env:SCOOP\buckets\main\bucket\neovim.json" | ConvertFrom-Json | Format-List
```

---

## 4. 高频报错与故障排查

### 4.1 权限警告: `Windows Developer Mode is not enabled`

#### 问题背景

在 Windows 上创建**真正的符号链接(Symlink)**(非 Junction)默认需要管理员权限或开发者模式。Scoop 优先使用 Junction, 但某些场景(如文件级符号链接)需要更高权限。

**风险说明**: 若不开启开发者模式, Scoop 会回退使用 Junction(目录级软链接), 大多数场景下可正常工作。但部分应用的 `link` 类型安装会失败。

#### 解决方案

**方式一(推荐): 开启开发者模式**
```
设置 → 系统 → 开发者选项 → 开发者模式 → 开
```
或通过 PowerShell(需管理员): 
```powershell
# Windows 10/11
Set-ItemProperty `
  -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AppModelUnlock" `
  -Name "AllowDevelopmentWithoutDevLicense" `
  -Value 1
```

**方式二: 以管理员权限运行 PowerShell**  
不推荐, 违背 Scoop 的无特权设计原则。

---

### 4.2 依赖缺失

#### `Git is required for Scoop to work`

Git 是 Scoop 的核心依赖(用于 `git pull` 更新 bucket)。

```powershell
# 修复方案一: 通过 winget 安装 Git(无 Scoop 可用时的引导)
winget install Git.Git

# 修复方案二: 确认 Git 已在 PATH 中
git --version
# 若无输出, 说明 Git 未正确添加到 PATH
# 检查 Scoop 是否已安装 Git
scoop list | Select-String "git"
# 若未安装, 执行
scoop install git
# 安装后刷新环境变量
$env:PATH = [System.Environment]::GetEnvironmentVariable("PATH","User")
```

#### `innounp is required` / `dark is required`

```powershell
# 一次性安装所有常用解包依赖
scoop install innounp dark lessmsi

# 安装 Scoop 推荐的完整依赖套件
scoop install 7zip git innounp dark

# 验证是否正确安装
innounp     # 应显示版本信息
dark --help  # 应显示帮助信息
```

---

### 4.3 网络障碍

#### 配置代理

```powershell
# 设置 HTTP/HTTPS 代理(格式: host:port 或 user:password@host:port)
scoop config proxy 127.0.0.1:7890

# 设置认证代理
scoop config proxy username:password@proxy.corp.com:8080

# 验证配置
scoop config proxy

# 删除代理配置(恢复直连)
scoop config rm proxy
```

> **注意**: 此配置仅影响 Scoop 的下载行为, 不影响 git 操作。若 bucket 更新(`scoop update`)也走代理, 需额外配置 git: 
> ```powershell
> git config --global http.proxy http://127.0.0.1:7890
> git config --global https.proxy http://127.0.0.1:7890
> ```

#### aria2 多线程下载

aria2 可将大文件拆分为多段并行下载, 对大型安装包(如 JDK、Android SDK)效果显著。

```powershell
# 安装 aria2
scoop install aria2

# 启用(安装 aria2 后 Scoop 自动检测, 也可手动开启)
scoop config aria2-enabled true

# 配置分段数(默认 5, 可设为 16 以最大化利用带宽)
scoop config aria2-max-connection-per-server 16
scoop config aria2-split 16
scoop config aria2-min-split-size 1M

# 遇到某些服务器不支持断点续传时, 禁用 aria2
scoop config aria2-enabled false

# 查看 aria2 完整配置
scoop config | Where-Object { $_ -match "aria2" }
```

> **踩坑提示**: 部分 CDN(如 GitHub Releases 的某些镜像)不支持多段下载, 会返回 416 错误。若遇到下载失败, 优先尝试禁用 aria2。

---

### 4.4 持久化失效: 升级后配置丢失

#### `persist` 目录的设计逻辑

```
~/scoop/
└── persist/
    └── neovim/          ← 与 apps/neovim 平行
        └── share/
            └── nvim/
                └── init.lua  ← 用户配置文件(永久保存)
```

当 Manifest 中声明了 `persist` 字段时, Scoop 在安装时会: 

1. 在 `~/scoop/persist/<app>/` 下创建对应目录
2. 在 `apps/<app>/current/<config_path>` 处创建**指向 persist 目录的符号链接**

这意味着: 无论 `current` 指向哪个版本, 配置路径最终都解析到 `persist` 目录下的真实文件。

#### 升级后配置丢失的排查流程

```powershell
# 步骤 1: 确认 persist 目录是否存在
ls "$env:SCOOP\persist\<appname>"

# 步骤 2: 确认符号链接是否正确建立
# 以 neovim 为例, 检查配置路径是否是链接
(Get-Item "$env:SCOOP\apps\neovim\current\share\nvim").LinkType
# 期望输出: "Junction" 或 "SymbolicLink"
# 若输出为空, 说明符号链接未建立

# 步骤 3: 手动修复——重置应用以重建符号链接
scoop reset neovim

# 步骤 4: 若 persist 目录内容为空, 检查升级前是否执行了 scoop uninstall -p
# -p 参数会删除 persist 数据, 误用后无法自动恢复(需从备份还原)
```

#### 最佳实践: 持久化目录备份策略

```powershell
# 将 persist 目录纳入版本控制或云同步
# 推荐: 使用 Robocopy 定期备份
robocopy "$env:SCOOP\persist" "D:\Backup\scoop-persist" /MIR /Z /LOG:backup.log

# 或将 persist 目录通过符号链接指向 OneDrive/同步盘
# (此方案需谨慎, 符号链接套符号链接可能引发问题)
```

---

## 5. 进阶: 手搓自定义配置与私有仓库

这是 Scoop 最强大、最体现"代码即基础设施"哲学的部分。掌握 Manifest 编写, 意味着任何软件都可以被纳入 Scoop 的管理体系。

---

### 5.1 JSON Manifest 完整模板解析

以下是一个功能完备的 Manifest 示例, 涵盖了 80% 的常见使用场景: 

```json
{
  "version": "2.1.0",
  "description": "示例工具: 一个跨平台的命令行实用程序",
  "homepage": "https://example.com/mytool",
  "license": "MIT",

  "architecture": {
    "64bit": {
      "url": "https://github.com/example/mytool/releases/download/v2.1.0/mytool-2.1.0-win64.zip",
      "hash": "sha256:a3b4c5d6e7f8...",
      "bin": "mytool.exe"
    },
    "32bit": {
      "url": "https://github.com/example/mytool/releases/download/v2.1.0/mytool-2.1.0-win32.zip",
      "hash": "sha256:f1e2d3c4b5a6...",
      "bin": "mytool.exe"
    }
  },

  "bin": [
    "mytool.exe",
    ["mytool.exe", "mt"]
  ],

  "shortcuts": [
    ["mytool.exe", "My Tool", "--gui"]
  ],

  "persist": [
    "config",
    "data/profiles"
  ],

  "env_add_path": "bin",

  "env_set": {
    "MYTOOL_HOME": "$dir",
    "MYTOOL_CONFIG": "$persist_dir\\config"
  },

  "pre_install": [
    "Write-Host '正在准备安装环境...'",
    "New-Item -ItemType Directory -Force -Path \"$dir\\config\" | Out-Null"
  ],

  "post_install": [
    "Write-Host '安装完成, 配置文件位于: $persist_dir\\config'"
  ],

  "checkver": {
    "github": "https://github.com/example/mytool"
  },

  "autoupdate": {
    "architecture": {
      "64bit": {
        "url": "https://github.com/example/mytool/releases/download/v$version/mytool-$version-win64.zip"
      },
      "32bit": {
        "url": "https://github.com/example/mytool/releases/download/v$version/mytool-$version-win32.zip"
      }
    }
  }
}
```

#### 字段详解

**核心标识字段**

| 字段 | 类型 | 说明 |
|------|------|------|
| `version` | string | 当前版本号, 必须与下载 URL 中的版本一致 |
| `description` | string | 应用简介, 显示在 `scoop info` 输出中 |
| `homepage` | string | 官方主页, `scoop home <app>` 会打开此 URL |
| `license` | string/object | 许可证标识符(SPDX 格式)或包含 url 的对象 |

**`bin` 字段**

```json
// 简单形式: 直接暴露可执行文件
"bin": "mytool.exe"

// 数组形式: 暴露多个可执行文件
"bin": ["mytool.exe", "mytool-helper.exe"]

// 别名形式: [原文件, 别名] — 为 shim 创建额外的命名入口
"bin": [["mytool.exe", "mt"], ["mytool.exe", "mytool2"]]

// 带默认参数: [原文件, 别名, 参数]
"bin": [["python.exe", "python3", "--version"]]
```

**`hash` 字段**

```json
// 默认为 SHA256
"hash": "a3b4c5d6..."

// 显式指定算法
"hash": "sha512:a3b4c5d6..."
"hash": "md5:a3b4c5d6..."    // 不推荐, 仅兼容老旧来源
```

**`checkver` 字段** — 自动版本检测的配置

```json
// 方式一: GitHub Release(最简洁)
// 自动检测最新 Release Tag
"checkver": {
  "github": "https://github.com/owner/repo"
}

// 方式二: 从网页正则提取版本号
"checkver": {
  "url": "https://example.com/download",
  "regex": "Version ([\\d.]+)"
}

// 方式三: 从 JSON API 提取
"checkver": {
  "url": "https://api.example.com/version",
  "jsonpath": "$.latest.version"
}

// 方式四: 复合查询(先获取主版本, 再获取构建号)
"checkver": {
  "github": "https://github.com/owner/repo",
  "regex": "v([\\d.]+)-build(\\d+)",
  "replace": "${1}+${2}"
}
```

**`autoupdate` 字段** — 自动更新 URL 模板

```json
// 基础: 版本号替换
"autoupdate": {
  "url": "https://example.com/download/app-$version.zip"
}

// 进阶: 多架构 + 哈希自动更新
"autoupdate": {
  "architecture": {
    "64bit": {
      "url": "https://example.com/app-$version-x64.zip",
      // hash 字段可省略, checkver 工具会自动抓取
    }
  },
  // 指定从哪里获取新版本的哈希值
  "hash": {
    "url": "https://example.com/checksums.txt",
    "regex": "([a-fA-F0-9]{64})\\s+app-$version-x64.zip"
  }
}

// $version 变量在 autoupdate 中的变体: 
// $version          → 完整版本号(如 2.1.0)
// $underscoreVersion → 2_1_0(下划线分隔)
// $dashVersion       → 2-1-0(连字符分隔)
// $majorVersion      → 2
// $minorVersion      → 1
```

---

### 5.2 本地测试流

开发 Manifest 时, 无需发布到 bucket, 可直接从本地文件安装测试: 

```powershell
# 假设你的 manifest 文件为 D:\dev\mytool.json

# 方式一: 直接路径安装(最常用)
scoop install D:\dev\mytool.json

# 方式二: 相对路径
cd D:\dev
scoop install .\mytool.json

# 卸载(用于反复测试安装/卸载流程)
scoop uninstall mytool

# 调试技巧: 查看 Scoop 的详细执行日志
$env:SCOOP_DEBUG = 1
scoop install .\mytool.json
```

#### 常见 Manifest 验证错误

```powershell
# 错误: hash mismatch
# 原因: 下载文件的实际 hash 与 manifest 中声明的不符
# 解决: 重新计算 hash
(Get-FileHash "D:\downloads\mytool.zip" -Algorithm SHA256).Hash.ToLower()

# 错误: File not found in archive
# 原因: bin 字段中指定的路径在解压后不存在
# 解决: 手动解压 zip, 确认 exe 的实际路径后更新 bin 字段

# 错误: Could not find app.json in any bucket
# 原因: 从路径安装时文件名(去掉.json)就是 app 名, 需与 version 字段存在
scoop install .\my-app-name.json  # ← app 名为 my-app-name
```

---

### 5.3 构建私有 Bucket

#### 步骤一: 创建 GitHub 仓库

1. 在 GitHub 创建新仓库, 命名建议: `scoop-<你的名称>-bucket`
2. 仓库结构要求: 

```
your-bucket/
├── bucket/              ← 所有 manifest 必须放在此目录
│   ├── mytool.json
│   ├── company-cli.json
│   └── internal-app.json
└── README.md            (可选, 但推荐)
```

> **重要**: `bucket/` 子目录是硬性要求, Scoop 只会扫描此目录下的 `.json` 文件。

#### 步骤二: 推送 Manifest

```bash
git clone https://github.com/yourname/scoop-private-bucket
cd scoop-private-bucket
mkdir bucket

# 复制已编写的 manifest
cp D:\dev\mytool.json bucket/mytool.json

git add .
git commit -m "feat: add mytool v2.1.0"
git push
```

#### 步骤三: 本地集成

```powershell
# 添加私有 bucket(公开仓库)
scoop bucket add private-tools https://github.com/yourname/scoop-private-bucket

# 添加私有 bucket(需要 SSH 认证的私有仓库)
scoop bucket add private-tools git@github.com:yourname/scoop-private-bucket.git

# 验证 bucket 已添加
scoop bucket list

# 安装私有 bucket 中的应用
scoop install private-tools/mytool

# 更新 bucket(获取最新 manifest)
scoop update
```

#### 步骤四: 维护自动化(可选)

利用 `checkver` 和 Scoop 的 CI 工具自动检测上游版本更新: 

```yaml
# .github/workflows/update.yml
name: Update Manifests

on:
  schedule:
    - cron: '0 8 * * *'  # 每天 UTC 8:00 检查
  workflow_dispatch:

jobs:
  update:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - name: Setup Scoop
        run: |
          Set-ExecutionPolicy RemoteSigned -Scope CurrentUser
          irm get.scoop.sh | iex
          scoop install scoop-search  # 可选

      - name: Run Checkver
        run: |
          # 使用 Scoop 官方的 checkver 脚本
          # (需从 scoop 仓库获取 bin/checkver.ps1)
          .\bin\checkver.ps1 * -Update

      - name: Commit updates
        run: |
          git config user.email "bot@example.com"
          git config user.name "Scoop Bot"
          git diff --quiet || (git add bucket/ && git commit -m "chore: auto-update manifests")
          git push
```

---

## 附录: 配置文件参考

### Scoop 全量配置项

```powershell
# 查看所有配置(配置文件位于 ~/.config/scoop/config.json)
scoop config

# 常用配置速查
scoop config proxy                    # 查看代理
scoop config last_update              # 上次更新时间
scoop config scoop_branch             # 使用的 scoop 分支(默认 master)
scoop config scoop_repo               # scoop 本体仓库地址(可改为镜像)
scoop config aria2-enabled            # aria2 开关
scoop config aria2-max-connection-per-server  # aria2 每服务器最大连接数
scoop config aria2-split              # aria2 分段数
scoop config aria2-min-split-size     # aria2 最小分段大小
scoop config show-update-log          # 是否显示 update 的 git 日志
scoop config use_lessmsi              # 优先使用 lessmsi 处理 .msi 文件
```

### 推荐的 Scoop 初始化脚本

```powershell
# 以下适合新机器的 Scoop 环境初始化(假设 Scoop 已安装)

# 1. 添加常用 bucket
scoop bucket add extras
scoop bucket add versions  # 用于安装历史版本
scoop bucket add nerd-fonts # 开发者字体

# 2. 安装核心工具链
scoop install git 7zip innounp dark aria2

# 3. 配置 aria2 加速
scoop config aria2-max-connection-per-server 16
scoop config aria2-split 16
scoop config aria2-min-split-size 1M

# 4. 关闭 update 时的冗余日志
scoop config show-update-log false

# 5. 执行环境体检
scoop checkup

# 6. 安装开发常用工具
scoop install neovim python nodejs gcc make
```

---

> **结语**: Scoop 的设计哲学可以用一句话总结: **将状态消除在安装过程中, 而非安装之后**。每一个文件夹、每一个符号链接、每一个 shim, 都在服务这同一个目标。当你真正理解了"铁三角"的协作逻辑, 你就会发现 Scoop 不只是一个包管理器——它是 Windows 上最接近"不可变基础设施"理念的实践方案。

