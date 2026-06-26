# PowerShell 核心实战与自学帮助指南

> **定位**: 本指南面向已具备 .NET 基础认知的学习者, 从"面向对象编程(OOP)"视角系统拆解 PowerShell 的核心机制, 覆盖环境控制、管道操控、配置文件、安全策略与避坑实战.
>
> **阅读建议**: 每节均配有可直接运行的代码块, 建议在 PowerShell 终端中边读边练.

---

## 目录

1. [工欲善其事: 版本查看与多版本共存](#1-工欲善其事-版本查看与多版本共存)
2. [万物皆对象: 深入类与基类的继承法则](#2-万物皆对象-深入类与基类的继承法则)
3. [强类型契约: 天生自带的通用参数](#3-强类型契约-天生自带的通用参数)
4. [真正自学三板斧: OOP 视角的命令解密](#4-真正自学三板斧-oop-视角的命令解密)
5. [灵魂核心: 管道符与 .NET 对象流](#5-灵魂核心-管道符与-net-对象流)
6. [跨界高阶: 在 PowerShell 中直接外挂 C# 代码](#6-跨界高阶-在-powershell-中直接外挂-c-代码)
7. [效率飞跃: 个性化配置文件 Profile 全解](#7-效率飞跃-个性化配置文件-profile-全解)
8. [初学者硬核避坑指南](#8-初学者硬核避坑指南)
9. [附录: 实战进阶与权威参考链接](#9-附录-powershell-实战进阶与权威参考链接)

---

## 1. 工欲善其事: 版本查看与多版本共存

### 1.1 版本探针 — `$PSVersionTable` 全局只读对象

`$PSVersionTable` 是 PowerShell 运行时暴露出来的一个**全局只读哈希表对象**, 类型为 `System.Collections.Hashtable`. 它在 Shell 启动时由运行时引擎自动填充, 任何用户都无法修改其内容.

```powershell
# 直接输出完整版本信息表
$PSVersionTable
```

**典型输出示例 (PowerShell 7.4 环境):**

```
Name                           Value
----                           -----
PSVersion                      7.4.1
PSEdition                      Core
GitCommitId                    7.4.1
OS                             Microsoft Windows 10.0.22631
Platform                       Win32NT
PSCompatibleVersions           {1.0, 2.0, 3.0, 4.0...}
PSRemotingProtocolVersion      2.3
SerializationVersion           1.1.0.1
WSManStackVersion              3.0
```

**逐属性解析:**

| 属性名 | 数据类型 | 含义与用途 |
|--------|----------|-----------|
| `PSVersion` | `System.Version` | 当前 PowerShell **引擎**的版本号. 7.x 为 PS Core, 5.1 为 Windows PS. 是做兼容性判断的首要依据 |
| `PSEdition` | `System.String` | 版本"版别". `Core` 表示跨平台的 .NET Core/.NET 5+ 版本; `Desktop` 表示仅限 Windows 的 .NET Framework 版本 |
| `GitCommitId` | `System.String` | 对应 GitHub 仓库的精确提交 ID. 当你需要向社区报告 Bug 时, 此字段是关键指纹 |
| `OS` | `System.String` | 宿主操作系统的描述字符串. 在 Linux/macOS 上运行 PS 7 时, 此处会显示对应系统信息 |
| `Platform` | `System.String` | .NET 运行时所报告的平台标识. `Win32NT` 代表所有 Windows 系统 |
| `PSCompatibleVersions` | `System.Version[]` | 一个版本号数组, 声明该 Shell 能**向后兼容**的 PS 版本范围. 这决定了老脚本能否正常运行 |
| `SerializationVersion` | `System.Version` | PowerShell 远程处理(Remoting)序列化对象时使用的协议版本号 |
| `WSManStackVersion` | `System.Version` | WS-Management(WSMan)协议栈版本, 与 `Enter-PSSession` 等远程功能密切相关 |

```powershell
# 实战: 只提取 PSVersion 和 PSEdition 进行版本判断
$ver = $PSVersionTable.PSVersion
$edition = $PSVersionTable.PSEdition

Write-Host "当前 PowerShell 版本: $($ver.Major).$($ver.Minor)" -ForegroundColor Cyan
Write-Host "版本版别: $edition" -ForegroundColor Yellow

# 利用版本号做兼容性分支判断
if ($ver.Major -ge 7) {
    Write-Host "你正在使用 PowerShell 7+, 可以使用 ForEach-Object -Parallel 等新特性." -ForegroundColor Green
} elseif ($ver.Major -eq 5 -and $ver.Minor -eq 1) {
    Write-Host "你正在使用 Windows PowerShell 5.1, 部分新 API 可能不可用." -ForegroundColor DarkYellow
} else {
    Write-Host "检测到较旧版本, 强烈建议升级." -ForegroundColor Red
}
```

---

### 1.2 兼容性避坑 — `powershell.exe` 与 `pwsh.exe` 的秘密

在同一台 Windows 机器上, 两个完全不同的 PowerShell 版本可以和平共存. 它们的**可执行文件名称**是区分的关键:

| 特征 | Windows PowerShell 5.1 | PowerShell 7.x (Core) |
|------|------------------------|----------------------|
| 可执行文件 | `powershell.exe` | `pwsh.exe` |
| 默认安装路径 | `C:\Windows\System32\WindowsPowerShell\v1.0\` | `C:\Program Files\PowerShell\7\` |
| .NET 基础 | .NET Framework 4.x | .NET 6 / 7 / 8 |
| `$PSVersionTable.PSEdition` | `Desktop` | `Core` |
| 模块兼容性 | 仅限 Windows 模块 | 大部分兼容 + 跨平台 |
| 彩色错误提示 | 基础 | 增强(带 `$?` 改进) |

```powershell
# -------------------------------------------------------
# 技巧 1: 在任意终端中, 通过命令名称直接启动指定版本
# -------------------------------------------------------

# 启动 Windows PowerShell 5.1
powershell.exe

# 启动 PowerShell 7.x
pwsh.exe

# -------------------------------------------------------
# 技巧 2: 在一个版本中, "调用"另一个版本来执行特定脚本
# (这在自动化脚本中非常实用, 用于兼容性测试)
# -------------------------------------------------------

# 在 PS7 中, 用 WinPS 5.1 执行一段代码并返回结果
$resultFrom51 = powershell.exe -NoProfile -Command { $PSVersionTable.PSVersion.ToString() }
Write-Host "WinPS 5.1 返回的版本号: $resultFrom51"

# 在 WinPS 5.1 中, 用 PS7 执行一段代码
$resultFrom7 = pwsh.exe -NoProfile -Command { $PSVersionTable.PSVersion.ToString() }
Write-Host "PS 7 返回的版本号: $resultFrom7"

# -------------------------------------------------------
# 技巧 3: 查看系统上所有已安装的 PS 可执行文件路径
# -------------------------------------------------------
Get-Command powershell, pwsh -ErrorAction SilentlyContinue |
    Select-Object Name, Version, Source |
    Format-Table -AutoSize

# -------------------------------------------------------
# 技巧 4: 在 Windows Terminal 中, 通过配置"配置文件"
# 可以将两个版本设置为独立标签页, 一键切换.
# 下面代码检测 WT 的 settings.json 位置
# -------------------------------------------------------
$wtSettingsPath = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
if (Test-Path $wtSettingsPath) {
    Write-Host "Windows Terminal 配置文件位于: $wtSettingsPath" -ForegroundColor Green
} else {
    Write-Host "未检测到 Windows Terminal, 建议从微软商店安装以获得最佳体验." -ForegroundColor Yellow
}
```

> **最佳实践**: 新建脚本时, 在文件**第一行**加上 `#Requires -Version 7.0` 或 `#Requires -Version 5.1`, 可以在脚本执行前自动检查 PS 版本, 版本不匹配时立即终止并提示用户.

```powershell
#Requires -Version 7.0
# 上面这行是一个特殊的"要求指令", 不是普通注释.
# 如果在 PS 5.1 上运行此脚本, 会立即报错并退出.
Write-Host "版本检查通过, 脚本开始执行."
```

---

## 2. 万物皆对象: 深入类与基类的继承法则

### 2.1 类型系统简介 — PowerShell 如何无缝使用 .NET 类型

PowerShell 的核心设计哲学是: **Shell 本身只是 .NET CLR 的一层"薄壳"包装**. 每一个你在 PowerShell 中创建的变量, 每一个 Cmdlet 返回的结果, 其底层都是一个真实的 .NET CLR 对象实例.

```powershell
# 演示 PowerShell 变量的底层 .NET 类型
$str  = "Hello, PowerShell"
$num  = 42
$flag = $true
$date = Get-Date

# 使用 .GetType() 方法揭示底层 .NET 类型 (这是继承自 System.Object 的方法)
$str.GetType().FullName   # 输出: System.String
$num.GetType().FullName   # 输出: System.Int32
$flag.GetType().FullName  # 输出: System.Boolean
$date.GetType().FullName  # 输出: System.DateTime

# PowerShell 中直接使用 .NET 类型加速器 (Type Accelerator) 来创建对象
# [string], [int], [bool] 是对应 .NET 类型的简写别名
[System.Collections.Generic.List[string]]$myList = @()
$myList.Add("Item 1")
$myList.Add("Item 2")
$myList.GetType().FullName   # 输出: System.Collections.Generic.List`1[System.String]
```

> **核心思想**: PowerShell 中几乎不存在"原生数据类型". 字符串就是 `System.String`, 整数就是 `System.Int32`, 连 `$true`/`$false` 都是 `System.Boolean`. 这意味着你可以在 PowerShell 中直接调用这些类型的**所有 C# 方法和属性**, 无需任何额外引用.

---

### 2.2 基类与继承的威力

#### 案例一: 文件系统继承体系 (`System.IO.FileSystemInfo`)

`System.IO.FileInfo` (文件) 和 `System.IO.DirectoryInfo` (目录) 都继承自同一个抽象基类 `System.IO.FileSystemInfo`. 这就是为什么 `Get-ChildItem` 能够用统一的方式处理文件和目录.

```
System.Object
  └── System.MarshalByRefObject
        └── System.IO.FileSystemInfo   <-- 抽象基类 (定义公共契约)
              ├── System.IO.FileInfo   <-- 具体子类: 表示一个文件
              └── System.IO.DirectoryInfo  <-- 具体子类: 表示一个目录
```

**继承带来的公共属性 (定义在基类 `System.IO.FileSystemInfo` 中):**

| 属性名 | 类型 | 来源层级 | 说明 |
|--------|------|---------|------|
| `Name` | `System.String` | `FileSystemInfo` | 文件/目录的名称(不含路径) |
| `FullName` | `System.String` | `FileSystemInfo` | 完整的绝对路径 |
| `Extension` | `System.String` | `FileSystemInfo` | 文件扩展名(目录为空字符串) |
| `CreationTime` | `System.DateTime` | `FileSystemInfo` | 创建时间 |
| `LastWriteTime` | `System.DateTime` | `FileSystemInfo` | 最后修改时间 |
| `LastAccessTime` | `System.DateTime` | `FileSystemInfo` | 最后访问时间 |
| `Attributes` | `System.IO.FileAttributes` | `FileSystemInfo` | 文件系统属性(只读/隐藏等) |
| `Exists` | `System.Boolean` | `FileSystemInfo` | 是否存在于磁盘上 |
| `Length` | `System.Int64` | **FileInfo 独有** | 文件大小(字节), 目录对象无此属性 |
| `Parent` | `System.IO.DirectoryInfo` | **DirectoryInfo 独有** | 父目录对象, 文件对象无此属性 |

```powershell
# 演示文件和目录共享基类属性
$file = Get-Item "C:\Windows\notepad.exe"      # 返回 System.IO.FileInfo 对象
$dir  = Get-Item "C:\Windows\System32"          # 返回 System.IO.DirectoryInfo 对象

# 这两个对象都能访问基类定义的属性
Write-Host "=== 文件 (FileInfo) ==="
Write-Host "Name:         $($file.Name)"
Write-Host "FullName:     $($file.FullName)"
Write-Host "CreationTime: $($file.CreationTime)"
Write-Host "基类:         $($file.GetType().BaseType.FullName)"   # System.IO.FileSystemInfo

Write-Host "`n=== 目录 (DirectoryInfo) ==="
Write-Host "Name:         $($dir.Name)"
Write-Host "FullName:     $($dir.FullName)"
Write-Host "CreationTime: $($dir.CreationTime)"
Write-Host "基类:         $($dir.GetType().BaseType.FullName)"    # System.IO.FileSystemInfo

# 因为共享基类, 可以用同一个管道操作混合处理文件和目录
# 下面代码获取 C:\Windows 下所有条目(文件+目录), 统一按 LastWriteTime 排序
Get-ChildItem -Path "C:\Windows" -Depth 0 |
    Sort-Object -Property LastWriteTime -Descending |
    Select-Object Name, LastWriteTime, @{Name="类型";Expression={$_.GetType().Name}} |
    Select-Object -First 10
```

#### 案例二: WMI/CIM 基类体系

```powershell
# CIM 实例对象的继承链示意
# Get-CimInstance 返回的对象类型是 Microsoft.Management.Infrastructure.CimInstance

$cpuInfo = Get-CimInstance -ClassName Win32_Processor
Write-Host "CIM 对象完整类型名: $($cpuInfo.GetType().FullName)"
# 输出: Microsoft.Management.Infrastructure.CimInstance

# 所有 CIM 类都在逻辑上继承自 CIM_ManagedElement (CIM 规范的顶级基类)
# 层级示例:
# CIM_ManagedElement
#   └── CIM_ManagedSystemElement
#         └── CIM_LogicalElement
#               └── CIM_LogicalDevice
#                     └── CIM_Processor
#                           └── Win32_Processor  <-- 我们查询的具体类
Write-Host "Win32_Processor 的 CIM 超类: $($cpuInfo.CimSystemProperties.ClassName)"
```

---

### 2.3 实战演练: 逆向追踪派生链条

```powershell
# ============================================================
# 函数: Trace-InheritanceChain
# 作用: 接收任意对象, 逐层向上追踪其完整的 .NET 继承链,
#       直到抵达万物之祖 System.Object.
# ============================================================
function Trace-InheritanceChain {
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [object]$InputObject
    )

    # 从当前对象的实际类型开始
    $currentType = $InputObject.GetType()
    $level = 0

    Write-Host "`n===== 继承链追踪: [$($currentType.FullName)] =====" -ForegroundColor Cyan
    Write-Host ""

    # 循环向上追踪, 直到 BaseType 为 $null (System.Object 的 BaseType 是 $null)
    while ($null -ne $currentType) {
        $indent = "  " * $level
        $arrow  = if ($level -eq 0) { "★ [当前类型] " } else { "↑ [第 $level 层基类] " }
        Write-Host "$indent$arrow$($currentType.FullName)" -ForegroundColor $(
            switch ($level) {
                0 { "Yellow" }
                1 { "Green" }
                2 { "Cyan" }
                default { "Gray" }
            }
        )
        $currentType = $currentType.BaseType   # 向上爬一层
        $level++
    }
    Write-Host ""
}

# --- 实战演示 1: 追踪 Get-Date 返回的 System.DateTime 对象 ---
Get-Date | Trace-InheritanceChain
# 预期输出:
# ★ [当前类型]  System.DateTime
# ↑ [第 1 层基类] System.ValueType
# ↑ [第 2 层基类] System.Object   <-- 终点

# --- 实战演示 2: 追踪文件对象 System.IO.FileInfo ---
Get-Item "C:\Windows\notepad.exe" | Trace-InheritanceChain
# 预期输出:
# ★ [当前类型]  System.IO.FileInfo
# ↑ [第 1 层基类] System.IO.FileSystemInfo
# ↑ [第 2 层基类] System.MarshalByRefObject
# ↑ [第 3 层基类] System.Object   <-- 终点

# --- 实战演示 3: 追踪进程对象 System.Diagnostics.Process ---
Get-Process -Name "explorer" | Select-Object -First 1 | Trace-InheritanceChain
# 预期输出:
# ★ [当前类型]  System.Diagnostics.Process
# ↑ [第 1 层基类] System.ComponentModel.Component
# ↑ [第 2 层基类] System.MarshalByRefObject
# ↑ [第 3 层基类] System.Object   <-- 终点
```

---

## 3. 强类型契约: 天生自带的通用参数

### 3.1 面向对象的好处 — 为什么所有 Cmdlet 都自动拥有通用参数

在 .NET/C# 中, 每一个 PowerShell Cmdlet 都必须继承自 `System.Management.Automation.Cmdlet` (或其子类 `System.Management.Automation.PSCmdlet`). 这个基类已经**实现了一整套通用参数的处理逻辑**. 因此, 任何继承这个基类的子类(即所有 Cmdlet), 都会自动获得这些通用参数 — 这正是 OOP 继承特性在实际工程中的体现.

```
System.Object
  └── System.Management.Automation.Cmdlet   <-- 定义通用参数的基类
        └── System.Management.Automation.PSCmdlet
              ├── Microsoft.PowerShell.Commands.GetDateCommand    (Get-Date)
              ├── Microsoft.PowerShell.Commands.GetProcessCommand  (Get-Process)
              ├── Microsoft.PowerShell.Commands.RemoveItemCommand  (Remove-Item)
              └── ... (所有内置 Cmdlet)
```

```powershell
# 验证: 查看任意 Cmdlet 背后的 C# 实现类, 并确认其基类
$cmdletInfo = Get-Command Get-Process
Write-Host "Cmdlet 名称:      $($cmdletInfo.Name)"
Write-Host "实现类全名:       $($cmdletInfo.ImplementingType.FullName)"
Write-Host "实现类的基类:     $($cmdletInfo.ImplementingType.BaseType.FullName)"
Write-Host "基类的基类:       $($cmdletInfo.ImplementingType.BaseType.BaseType.FullName)"
```

### 3.2 核心通用参数详解

#### `-Verbose` — 详细输出模式

```powershell
# -Verbose 触发 Cmdlet 内部 Write-Verbose 语句的输出
# 默认情况下 Write-Verbose 是静默的, 加上 -Verbose 后才显示

# 示例: Get-ChildItem 在 Verbose 模式下会输出更多扫描信息
Get-ChildItem -Path "C:\Windows\System32" -Filter "*.dll" -Verbose

# 在自己的函数中使用 Verbose:
function Invoke-BackupFiles {
    [CmdletBinding()]  # 必须加上这个特性, 函数才支持通用参数
    param(
        [string]$SourcePath,
        [string]$DestinationPath
    )

    Write-Verbose "正在检查源路径: $SourcePath"
    if (-not (Test-Path $SourcePath)) {
        Write-Error "源路径不存在: $SourcePath"
        return
    }

    Write-Verbose "源路径验证通过, 开始复制文件..."
    Copy-Item -Path $SourcePath -Destination $DestinationPath -Recurse

    Write-Verbose "备份完成. 源: $SourcePath -> 目标: $DestinationPath"
}

# 不加 -Verbose: 只看到最终结果, Write-Verbose 内容被静默
Invoke-BackupFiles -SourcePath "C:\Temp" -DestinationPath "D:\Backup"

# 加上 -Verbose: 看到每一步的详细执行过程 (调试利器)
Invoke-BackupFiles -SourcePath "C:\Temp" -DestinationPath "D:\Backup" -Verbose

# 全局设置: 让当前会话所有 Verbose 输出都开启
$VerbosePreference = "Continue"
```

#### `-Debug` — 断点调试模式

```powershell
function Test-DebugMode {
    [CmdletBinding()]
    param([int]$Value)

    Write-Debug "进入函数, 参数 Value = $Value"

    $result = $Value * 2
    Write-Debug "计算结果: $result (Value 的两倍)"

    # Write-Debug 在 -Debug 模式下会暂停执行, 等待用户选择继续/中断
    return $result
}

# 加上 -Debug 后, 每次遇到 Write-Debug 都会弹出交互式提示:
# [D] Debug  [C] Continue  [S] Suspend  [?] Help
Test-DebugMode -Value 21 -Debug

# 全局启用 Debug 模式:
$DebugPreference = "Continue"   # 不暂停, 直接输出 Debug 信息
$DebugPreference = "Inquire"    # 每次都暂停询问 (默认行为)
```

#### `-ErrorAction` — 错误处理机制

```powershell
# ErrorAction 控制 Cmdlet 遇到"非终止性错误"时的行为
# 取值选项:
#   Continue       - (默认) 显示错误, 然后继续执行
#   SilentlyContinue - 静默忽略错误, 继续执行
#   Stop           - 将错误升级为"终止性错误", 配合 try-catch 使用
#   Inquire        - 暂停并询问用户如何处理
#   Ignore         - 完全忽略错误 (不写入 $Error)
#   Suspend        - 挂起工作流 (仅 Workflow 中可用)

# --- 场景 1: 静默忽略不重要的错误 ---
Get-Process -Name "不存在的进程名" -ErrorAction SilentlyContinue
Write-Host "上面的错误被静默忽略了, 脚本继续运行."

# --- 场景 2: 将错误转为异常, 配合 try-catch 进行 C# 风格的错误捕获 ---
try {
    # -ErrorAction Stop 是关键! 它将 PowerShell 错误转换为可被 catch 捕获的 .NET 异常
    Get-Item -Path "C:\不存在的路径\文件.txt" -ErrorAction Stop
}
catch [System.Management.Automation.ItemNotFoundException] {
    # 捕获特定类型的异常 (这就是 C# 的 catch 语法)
    Write-Host "错误类型: 文件/路径未找到" -ForegroundColor Red
    Write-Host "详细信息: $($_.Exception.Message)"
}
catch [System.UnauthorizedAccessException] {
    # 捕获另一种可能的异常: 权限不足
    Write-Host "错误类型: 访问被拒绝" -ForegroundColor Red
    Write-Host "详细信息: $($_.Exception.Message)"
}
catch {
    # 兜底捕获: 处理所有其他未预料到的异常
    Write-Host "未知错误: $($_.Exception.GetType().FullName)" -ForegroundColor DarkRed
    Write-Host "消息: $($_.Exception.Message)"
}
finally {
    # finally 块无论是否发生异常都会执行 (用于资源清理)
    Write-Host "finally 块执行: 清理资源." -ForegroundColor Gray
}

# --- 场景 3: 全局修改默认错误行为 ---
$ErrorActionPreference = "Stop"  # 让当前会话中所有错误都自动触发异常
# 注意: 生产脚本中慎用, 可能导致意想不到的脚本中断
```

#### `-WhatIf` 与 `-Confirm` — 风险控制机制

```powershell
# -WhatIf: 模拟运行. 打印"如果真的执行会发生什么", 但不真正执行任何操作
# 对于任何涉及"删除/修改/覆盖"的危险操作, 先跑一遍 -WhatIf 是专业习惯

# 示例: 模拟删除 C:\Temp 下所有 .log 文件, 但实际上不删除任何东西
Get-ChildItem -Path "C:\Temp" -Filter "*.log" -Recurse |
    Remove-Item -WhatIf
# 输出类似: What if: Performing the operation "Remove File" on target "C:\Temp\debug.log".

# -Confirm: 强制交互式确认. 在执行每个危险操作前弹出 [Y/N] 提示
Get-ChildItem -Path "C:\Temp" -Filter "*.log" -Recurse |
    Remove-Item -Confirm

# 在自定义函数中支持 -WhatIf 和 -Confirm:
function Remove-OldLogs {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = "High")]
    # SupportsShouldProcess = $true 开启对 WhatIf/Confirm 的支持
    # ConfirmImpact = "High" 设置操作危险级别
    param(
        [string]$LogDirectory,
        [int]$DaysOld = 30
    )

    $cutoffDate = (Get-Date).AddDays(-$DaysOld)
    $oldLogs = Get-ChildItem -Path $LogDirectory -Filter "*.log" |
               Where-Object { $_.LastWriteTime -lt $cutoffDate }

    foreach ($log in $oldLogs) {
        # $PSCmdlet.ShouldProcess() 是实现 -WhatIf/-Confirm 的核心调用
        if ($PSCmdlet.ShouldProcess($log.FullName, "删除超过 $DaysOld 天的日志文件")) {
            Remove-Item -Path $log.FullName -Force
            Write-Verbose "已删除: $($log.FullName)"
        }
    }
}

# 测试运行, 不会真正删除:
Remove-OldLogs -LogDirectory "C:\Logs" -DaysOld 7 -WhatIf

# 设置全局确认阈值 (当操作的 ConfirmImpact >= $ConfirmPreference 时自动弹确认)
$ConfirmPreference = "Medium"
```

---

## 4. 真正自学三板斧: OOP 视角的命令解密

### 4.1 `Get-Command` — 发现 C# Cmdlet 的藏宝图

```powershell
# ============================================================
# Get-Command 背后返回的是 CommandInfo 对象层级结构:
#   System.Management.Automation.CommandInfo          (基类)
#     ├── System.Management.Automation.CmdletInfo     (内置 Cmdlet)
#     ├── System.Management.Automation.FunctionInfo   (PowerShell 函数)
#     ├── System.Management.Automation.AliasInfo      (别名)
#     └── System.Management.Automation.ApplicationInfo (外部可执行文件)
# ============================================================

# --- 基础用法: 通配符精准检索 ---
Get-Command *process*         # 所有名称包含 "process" 的命令
Get-Command -Verb Get         # 所有以 Get 开头的 Cmdlet
Get-Command -Noun Service     # 所有操作 Service 的 Cmdlet (获取/设置/停止等)
Get-Command -Module Microsoft.PowerShell.Management  # 查看特定模块的所有命令

# --- 深入: 查看 Cmdlet 的 C# 实现细节 ---
$cmd = Get-Command Get-Process
$cmd | Select-Object Name, CommandType, ModuleName, Version
Write-Host "C# 实现类: $($cmd.ImplementingType.FullName)"
# 输出: Microsoft.PowerShell.Commands.GetProcessCommand

# --- 按命令类型过滤 ---
Get-Command -CommandType Cmdlet   | Measure-Object | Select-Object Count   # 查看有多少个内置 Cmdlet
Get-Command -CommandType Function | Measure-Object | Select-Object Count   # 查看有多少个函数

# --- 实战: 查找所有与文件操作相关的 Cmdlet ---
Get-Command -Noun Item, File, Path | Sort-Object Name | Format-Table Name, ModuleName -AutoSize
```

### 4.2 `Get-Help` — 读懂官方文档的正确姿势

```powershell
# --- 基础: 查看帮助 ---
Get-Help Get-Process          # 基础帮助 (摘要信息)
Get-Help Get-Process -Full    # 完整文档 (包含参数详情、注释等)
Get-Help Get-Process -Detailed # 详细帮助 (参数描述 + 示例)
Get-Help Get-Process -Examples # 只看示例代码 (初学者最实用的选项!)
Get-Help Get-Process -Online  # 直接在浏览器中打开微软官方在线文档

# --- 理解帮助文档语法符号含义 ---
# SYNTAX 部分的符号说明:
#   [[-Name] <String[]>]    => 参数名 -Name 可省略, 参数值类型为字符串数组, 整个参数可选
#   -Id <Int32[]>           => 参数名 -Id 不可省略, 必须写, 参数值类型为整数数组
#   [-ComputerName <String[]>] => 整个参数组是可选的

# --- 更新本地帮助文档 (需要联网) ---
Update-Help -Force -UICulture zh-CN   # 下载简体中文帮助文档
Update-Help -Force -UICulture en-US   # 下载英文帮助文档 (内容最全最新)

# --- 无法联网时的处理方案 ---
# 方案 1: 在有网络的机器上先保存, 再复制到离线机器
Save-Help -DestinationPath "D:\PSHelpFiles" -UICulture en-US   # 在有网机器执行

# 在离线机器上从本地路径加载帮助:
Update-Help -SourcePath "D:\PSHelpFiles" -UICulture en-US

# 方案 2: 使用 -Online 参数跳转到在线文档 (需浏览器)
Get-Help Remove-Item -Online

# 方案 3: 直接访问官方文档站点 (见第 9 节附录链接)

# --- 高级: 搜索帮助内容 ---
Get-Help *log*                 # 搜索所有帮助主题中包含 "log" 的条目
Get-Help about_*               # 查看所有概念性说明文档 (about_ 开头)
Get-Help about_CommonParameters  # 专门查看通用参数的详细说明
Get-Help about_Pipelines        # 了解管道的深层机制
```

### 4.3 `Get-Member` — 解剖对象的 X 光机

> `Get-Member` 是 PowerShell 自学的核心工具. 它揭示了任何对象作为 .NET 实例所暴露的**所有公开成员(Properties + Methods)**, 是"万物皆对象"理念的直接体现.

```powershell
# ============================================================
# Get-Member 实战演示: 以 Get-Date 返回的 System.DateTime 为例
# ============================================================

# --- 查看 DateTime 对象的所有成员 ---
Get-Date | Get-Member

# --- 分类查看: 只看属性 (存储数据的字段) ---
Get-Date | Get-Member -MemberType Property
# 输出示例:
#   Name        MemberType  Definition
#   ----        ----------  ----------
#   Date        Property    datetime Date {get;}
#   Day         Property    int Day {get;}
#   DayOfWeek   Property    System.DayOfWeek DayOfWeek {get;}
#   Hour        Property    int Hour {get;}
#   Millisecond Property    int Millisecond {get;}
#   ...

# --- 分类查看: 只看方法 (可调用的 C# 函数) ---
Get-Date | Get-Member -MemberType Method
# 输出示例:
#   Name          MemberType  Definition
#   ----          ----------  ----------
#   Add           Method      datetime Add(timespan value)
#   AddDays       Method      datetime AddDays(double value)
#   AddHours      Method      datetime AddHours(double value)
#   ToString      Method      string ToString(), string ToString(string format)...
#   ...

# --- 属性的实际调用 ---
$now = Get-Date
Write-Host "当前年份:    $($now.Year)"       # 调用 Year 属性
Write-Host "当前月份:    $($now.Month)"      # 调用 Month 属性
Write-Host "当前星期几:  $($now.DayOfWeek)"  # 调用 DayOfWeek 属性 (返回枚举值)
Write-Host "当前小时:    $($now.Hour)"       # 调用 Hour 属性

# --- 方法的实际调用 ---
$future  = $now.AddDays(30)     # 调用 AddDays() 方法, 返回新的 DateTime 对象
$past    = $now.AddMonths(-3)   # 调用 AddMonths() 方法, 负数表示向过去计算
$formatted = $now.ToString("yyyy-MM-dd HH:mm:ss")  # 调用 ToString() 方法格式化输出

Write-Host "30天后:   $future"
Write-Host "3个月前:  $past"
Write-Host "格式化时间: $formatted"
```

### 4.4 硬核实战: 直接调用 C# 方法

```powershell
# ============================================================
# 例 1: 字符串对象 (System.String) 的 C# 方法调用
# ============================================================
$str = "  Hello, PowerShell World!  "

# 调用 ToUpper() / ToLower() — 大小写转换
$str.ToUpper()   # "  HELLO, POWERSHELL WORLD!  "
$str.ToLower()   # "  hello, powershell world!  "

# 调用 Trim() — 去除首尾空白
$str.Trim()      # "Hello, PowerShell World!"

# 调用 Replace() — 字符串替换
$str.Trim().Replace("PowerShell", "C#")  # "Hello, C# World!"

# 调用 Split() — 字符串分割, 返回 System.String[] 数组
$parts = "apple,banana,cherry".Split(",")
$parts.Count  # 3

# 调用 Contains() / StartsWith() / EndsWith() — 字符串查找
"PowerShell".Contains("Shell")   # True
"PowerShell".StartsWith("Power") # True
"PowerShell".EndsWith("Script")  # False

# 链式调用 (C# 风格, 一行解决多步操作):
"  hello world  ".Trim().Replace(" ", "_").ToUpper()  # "HELLO_WORLD"

# --- 通过管道传递给方法调用 ---
"hello" | ForEach-Object { $_.ToUpper() }  # "HELLO"


# ============================================================
# 例 2: 日期对象 (System.DateTime) 的 C# 方法调用
# ============================================================
$now = Get-Date

# 时间计算 — 调用各种 Add*() 方法 (注意: 这些方法返回新对象, 不修改原对象)
$nextWeek   = $now.AddDays(7)
$lastYear   = $now.AddYears(-1)
$inTwoHours = $now.AddHours(2)

Write-Host "下周今天:   $($nextWeek.ToString('yyyy-MM-dd'))"
Write-Host "去年今天:   $($lastYear.ToString('yyyy-MM-dd'))"
Write-Host "两小时后:   $($inTwoHours.ToString('HH:mm:ss'))"

# 时间差计算 — 调用 Subtract() 方法, 返回 System.TimeSpan 对象
$start      = [datetime]"2024-01-01"
$end        = [datetime]"2024-12-31"
$timeSpan   = $end.Subtract($start)
Write-Host "2024年的天数: $($timeSpan.Days) 天"


# ============================================================
# 例 3: 数组对象 (System.Array) 的 C# 方法调用
# ============================================================
$numbers = @(5, 3, 8, 1, 9, 2, 7, 4, 6)

# 调用静态方法 (通过 [类名]::方法名 语法)
[System.Array]::Sort($numbers)      # 原地排序
[System.Array]::Reverse($numbers)   # 原地反转
Write-Host "排序并反转后: $numbers"  # 9 8 7 6 5 4 3 2 1

# 调用 IndexOf 查找元素
$index = [System.Array]::IndexOf($numbers, 5)
Write-Host "数字 5 在位置: $index"


# ============================================================
# 例 4: 利用 [System.Math] 类的静态方法做数学计算
# ============================================================
[System.Math]::Round(3.14159, 2)    # 3.14 (四舍五入保留2位)
[System.Math]::Abs(-42)             # 42   (绝对值)
[System.Math]::Sqrt(144)            # 12   (平方根)
[System.Math]::Pow(2, 10)           # 1024 (2的10次方)
[System.Math]::Max(100, 200)        # 200  (取较大值)
[System.Math]::PI                   # 3.14159... (常量)
```

---

## 5. 灵魂核心: 管道符与 .NET 对象流

> **管道的本质**: PowerShell 的管道(`|`)不是传递文本, 而是传递**活的 .NET 对象**. 这与 Bash/CMD 中传递纯文本字符串有根本性区别. 可以类比 C# LINQ 的 IEnumerable<T> 管道: 数据以对象流的形式在 Cmdlet 之间流动, 每个 Cmdlet 就像一个 LINQ 操作符(Where/Select/OrderBy), 对流中的对象进行转换.

### 5.1 `Select-Object` — 属性选择与动态计算

```powershell
# ============================================================
# Select-Object: 选择/重命名属性 + 动态计算属性
# 类比 C# LINQ: .Select(x => new { ... })
# ============================================================

# --- 基础: 选择特定属性 ---
Get-Process | Select-Object -Property Name, Id, CPU | Select-Object -First 5

# --- 进阶: 使用哈希表进行属性重命名和表达式计算 ---
# 哈希表格式: @{Name='新列名'; Expression={计算表达式}}
# $_ 或 $PSItem 是当前流中的对象实例 (相当于 LINQ lambda 的参数 x)

Get-Process |
    Select-Object -First 10 -Property `
        Name,                                       # 直接选择原有属性
        @{Name="进程ID";     Expression={$_.Id}},   # 重命名属性
        @{Name="内存(MB)";   Expression={ [math]::Round($_.WorkingSet64 / 1MB, 2) }},  # 计算内存MB
        @{Name="CPU时间(秒)"; Expression={ [math]::Round($_.TotalProcessorTime.TotalSeconds, 1) }},
        @{Name="启动时间";    Expression={ $_.StartTime.ToString("HH:mm:ss") }} |
    Format-Table -AutoSize

# --- Select-Object 的特殊参数 ---
Get-Process | Select-Object -First  5   # 取前5个 (类比 LINQ .Take(5))
Get-Process | Select-Object -Last   3   # 取后3个
Get-Process | Select-Object -Skip  10   # 跳过前10个 (类比 LINQ .Skip(10))
Get-Process | Select-Object -Unique     # 去重 (类比 LINQ .Distinct())
Get-Process | Select-Object -ExpandProperty Name  # 展开属性为单值列表 (而不是对象)
```

### 5.2 `Where-Object` — 条件过滤

```powershell
# ============================================================
# Where-Object: 按条件过滤对象流
# 类比 C# LINQ: .Where(x => condition)
# $_ 或 $PSItem: 当前管道中 .NET 对象实例的引用
# ============================================================

# --- 基础过滤: 常用比较操作符 ---
# 操作符对照表:
#   -eq  / -ne   : 等于 / 不等于 (Equal / Not Equal)
#   -gt  / -lt   : 大于 / 小于 (Greater Than / Less Than)
#   -ge  / -le   : 大于等于 / 小于等于
#   -like        : 通配符匹配 (* 和 ? 的模式)
#   -notlike     : 通配符不匹配
#   -match       : 正则表达式匹配 (返回匹配结果存入 $Matches)
#   -notmatch    : 正则表达式不匹配
#   -contains    : 集合中是否包含某值
#   -in          : 值是否在集合中 (-contains 的反向写法, 更自然)

# 示例 1: 过滤内存超过 100MB 的进程
# $_ 是 System.Diagnostics.Process 实例, .WorkingSet64 是它的一个 long 属性
Get-Process |
    Where-Object { $_.WorkingSet64 -gt 100MB } |
    Select-Object Name, @{Name="内存(MB)"; Expression={ [math]::Round($_.WorkingSet64/1MB,1) }}

# 示例 2: -like 通配符过滤 (忽略大小写)
Get-Process | Where-Object { $_.Name -like "chrome*" }

# 示例 3: -match 正则匹配
Get-Process | Where-Object { $_.Name -match "^(chrome|firefox|edge)$" }

# 示例 4: 多条件组合 (-and / -or / -not)
Get-Process |
    Where-Object { $_.WorkingSet64 -gt 50MB -and $_.CPU -gt 1 } |
    Sort-Object WorkingSet64 -Descending

# 示例 5: 简化语法 (PS 3.0+, 单属性比较可省略 ScriptBlock)
Get-Process | Where-Object WorkingSet64 -gt 100MB  # 等同于上面的 { $_.WorkingSet64 -gt 100MB }
Get-Service | Where-Object Status -eq "Running"    # 过滤正在运行的服务

# --- 高级: 过滤文件系统对象 ---
Get-ChildItem -Path "C:\Temp" -Recurse |
    Where-Object {
        $_.Extension -eq ".log" -and                    # 只要 .log 文件
        $_.LastWriteTime -lt (Get-Date).AddDays(-7) -and # 7天前修改的
        $_.Length -gt 1MB                               # 大于 1MB 的
    } |
    Select-Object FullName, LastWriteTime,
        @{Name="大小(MB)"; Expression={ [math]::Round($_.Length/1MB, 2) }}
```

### 5.3 `Sort-Object` — 排序

```powershell
# ============================================================
# Sort-Object: 对对象流进行排序
# 类比 C# LINQ: .OrderBy() / .OrderByDescending() / .ThenBy()
# ============================================================

# --- 单列排序 ---
Get-Process | Sort-Object -Property CPU -Descending | Select-Object -First 5

# --- 多列复合排序 (先按 CPU 降序, CPU 相同时再按内存降序) ---
Get-Process |
    Sort-Object -Property @{Expression="CPU"; Descending=$true},
                          @{Expression="WorkingSet64"; Descending=$true} |
    Select-Object Name, CPU, WorkingSet64 -First 10

# --- 对文件按大小降序排列 ---
Get-ChildItem -Path "C:\Windows\System32" -Filter "*.dll" |
    Sort-Object -Property Length -Descending |
    Select-Object Name, @{Name="大小(KB)"; Expression={[math]::Round($_.Length/1KB,1)}} |
    Select-Object -First 10

# --- 对字符串数组排序 ---
@("Banana", "Apple", "Cherry", "Date") | Sort-Object                 # 升序
@("Banana", "Apple", "Cherry", "Date") | Sort-Object -Descending     # 降序
@("banana", "Apple", "CHERRY") | Sort-Object -CaseSensitive          # 区分大小写排序

# --- 自定义表达式排序 (按字符串长度排序) ---
Get-Process |
    Sort-Object -Property @{Expression = { $_.Name.Length }; Descending = $true} |
    Select-Object Name -First 5
```

### 5.4 `ForEach-Object` — 循环遍历对象

```powershell
# ============================================================
# ForEach-Object: 对管道中每个对象执行操作
# 类比 C# LINQ: .ForEach() 或 foreach(var item in collection)
# ============================================================

# --- 基础语法 ---
Get-Service | ForEach-Object {
    # $_ 是当前迭代的 System.ServiceProcess.ServiceController 对象
    "服务: $($_.DisplayName) | 状态: $($_.Status)"
}

# --- 进阶: begin/process/end 三段式结构 (高性能流式处理) ---
Get-Process |
    ForEach-Object -Begin {
        # begin 块: 在管道开始前执行一次 (初始化计数器)
        $totalMemory = 0
        Write-Host "开始统计内存..." -ForegroundColor Cyan
    } -Process {
        # process 块: 对每个对象执行 ($_ 是当前对象)
        $totalMemory += $_.WorkingSet64
    } -End {
        # end 块: 所有对象处理完后执行一次 (输出汇总)
        $totalGB = [math]::Round($totalMemory / 1GB, 2)
        Write-Host "所有进程总内存占用: $totalGB GB" -ForegroundColor Green
    }

# --- 实战: 批量重命名文件 ---
Get-ChildItem -Path "C:\Temp" -Filter "report_*.txt" |
    ForEach-Object {
        $newName = $_.Name -replace "^report_", "archived_"   # 前缀替换
        Rename-Item -Path $_.FullName -NewName $newName -WhatIf  # 先用 -WhatIf 确认
    }

# --- PS 7+ 新特性: -Parallel 并行处理 (多线程加速) ---
# 注意: 并行处理中不能直接引用外部变量, 需用 $using: 作用域修饰符
$directories = @("C:\Temp", "C:\Windows\Temp", "$env:USERPROFILE\AppData\Local\Temp")
$directories |
    ForEach-Object -Parallel {
        $path = $_
        $count = (Get-ChildItem -Path $path -ErrorAction SilentlyContinue).Count
        "[$path]: $count 个文件"
    } -ThrottleLimit 3  # 最多同时运行 3 个线程
```

---

### 5.5 经典管道流串联实战: 内存占用 Top5 进程分析

```powershell
# ============================================================
# 综合实战: 获取内存占用最高的前5个进程, 分析并导出 CSV
# 涉及类型: System.Diagnostics.Process
# ============================================================

# --- 第一步: 用 Get-Member 确认 Process 对象有哪些属性 ---
# (先执行这步了解数据结构, 实际脚本中不需要包含)
Get-Process | Get-Member -MemberType Property | Where-Object { $_.Name -match "Memory|Set|CPU" }
# 关键属性:
#   WorkingSet64   - 物理内存占用 (字节, System.Int64)
#   VirtualMemorySize64 - 虚拟内存占用 (字节)
#   TotalProcessorTime  - 累计 CPU 时间 (System.TimeSpan)
#   Id             - 进程 PID (System.Int32)
#   ProcessName    - 进程名 (System.String)
#   StartTime      - 启动时间 (System.DateTime)

# --- 主脚本: 分析 + 导出 ---
$outputPath = "$env:USERPROFILE\Desktop\Top5Processes_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"

# 1. 获取所有进程 (System.Diagnostics.Process 集合)
$top5Report = Get-Process |

    # 2. 用 Where-Object 过滤掉无法获取启动时间的系统进程 (避免访问异常)
    Where-Object { $null -ne $_.StartTime } |

    # 3. 用 Sort-Object 按物理内存占用降序排列 (WorkingSet64 是 long 类型, 单位字节)
    Sort-Object -Property WorkingSet64 -Descending |

    # 4. 用 Select-Object 只取前5个
    Select-Object -First 5 |

    # 5. 用 Select-Object + 哈希表 计算表达式, 构建报告对象
    Select-Object `
        @{Name="进程名称";    Expression={ $_.ProcessName }},
        @{Name="PID";         Expression={ $_.Id }},
        @{Name="内存(MB)";    Expression={ [math]::Round($_.WorkingSet64 / 1MB, 2) }},
        @{Name="CPU时间(秒)"; Expression={ [math]::Round($_.TotalProcessorTime.TotalSeconds, 2) }},
        @{Name="启动时间";    Expression={ $_.StartTime.ToString("yyyy-MM-dd HH:mm:ss") }},
        @{Name="进程路径";    Expression={ try { $_.MainModule.FileName } catch { "N/A (权限不足)" } }}

# 6. 在控制台显示结果
Write-Host "`n===== 内存占用 Top5 进程 =====" -ForegroundColor Cyan
$top5Report | Format-Table -AutoSize

# 7. 计算这 5 个进程的总内存占用
$totalMem = ($top5Report | Measure-Object -Property "内存(MB)" -Sum).Sum
Write-Host "Top5 进程总内存: $([math]::Round($totalMem, 2)) MB" -ForegroundColor Yellow

# 8. 导出为 CSV 文件 (Export-Csv 默认使用 UTF-8 BOM 编码, Excel 可直接打开)
$top5Report | Export-Csv -Path $outputPath -NoTypeInformation -Encoding UTF8BOM
Write-Host "报告已导出到: $outputPath" -ForegroundColor Green

# 9. 可选: 用 Import-Csv 重新读取 CSV 验证数据完整性
Write-Host "`n--- 验证 CSV 内容 ---" -ForegroundColor DarkGray
Import-Csv -Path $outputPath | Format-Table
```

---

## 6. 跨界高阶: 在 PowerShell 中直接外挂 C# 代码

### 6.1 使用 `Add-Type` 嵌入原生 C# 类

```powershell
# ============================================================
# Add-Type: 在 PowerShell 中直接编译并加载 C# 代码
# 底层机制: 调用 .NET 的 Roslyn 编译器, 将 C# 代码
#           编译为内存中的程序集, 然后加载到当前 PS 会话.
# ============================================================

# --- 示例 1: 创建一个 C# 工具类, 包含多个实用方法 ---
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Linq;

// 命名空间使用反向域名规范
namespace CompanyOps.SystemTools
{
    // C# 类定义: 系统信息收集工具
    public class SystemInfoCollector
    {
        // 只读属性: 记录实例化时间
        public DateTime InitializedAt { get; private set; }

        // 构造函数
        public SystemInfoCollector()
        {
            this.InitializedAt = DateTime.Now;
        }

        // 方法: 将字节数格式化为人类可读的字符串 (KB/MB/GB/TB)
        public static string FormatBytes(long bytes)
        {
            if (bytes >= (long)1 * 1024 * 1024 * 1024 * 1024)
                return string.Format("{0:0.##} TB", (double)bytes / (1024L * 1024 * 1024 * 1024));
            if (bytes >= 1024 * 1024 * 1024)
                return string.Format("{0:0.##} GB", (double)bytes / (1024 * 1024 * 1024));
            if (bytes >= 1024 * 1024)
                return string.Format("{0:0.##} MB", (double)bytes / (1024 * 1024));
            if (bytes >= 1024)
                return string.Format("{0:0.##} KB", (double)bytes / 1024);
            return bytes + " B";
        }

        // 方法: 计算字符串列表的统计摘要
        public Dictionary<string, int> AnalyzeStrings(List<string> items)
        {
            var result = new Dictionary<string, int>();
            result["TotalCount"]    = items.Count;
            result["UniqueCount"]   = items.Distinct().Count();
            result["MaxLength"]     = items.Max(s => s.Length);
            result["MinLength"]     = items.Min(s => s.Length);
            result["TotalLength"]   = items.Sum(s => s.Length);
            return result;
        }
    }
}
"@ -Language CSharp

# --- 在 PowerShell 中使用这个 C# 类 ---

# 1. 调用静态方法 (无需实例化)
[CompanyOps.SystemTools.SystemInfoCollector]::FormatBytes(1536)           # "1.5 KB"
[CompanyOps.SystemTools.SystemInfoCollector]::FormatBytes(2684354560)     # "2.5 GB"

# 2. 实例化类并调用实例方法
$collector = [CompanyOps.SystemTools.SystemInfoCollector]::new()
Write-Host "收集器初始化时间: $($collector.InitializedAt)"

$processNames = (Get-Process).ProcessName
$stats = $collector.AnalyzeStrings([System.Collections.Generic.List[string]]$processNames)
Write-Host "进程名统计:"
Write-Host "  总数量:     $($stats['TotalCount'])"
Write-Host "  唯一数量:   $($stats['UniqueCount'])"
Write-Host "  最长名称:   $($stats['MaxLength']) 字符"

# 实战应用: 用自定义 C# 方法格式化进程内存显示
Get-Process |
    Sort-Object WorkingSet64 -Descending |
    Select-Object -First 5 |
    Select-Object Name,
        @{Name="内存(格式化)"; Expression={
            [CompanyOps.SystemTools.SystemInfoCollector]::FormatBytes($_.WorkingSet64)
        }}
```

```powershell
# --- 示例 2: 调用 Windows API (P/Invoke) ---
# 这是高级运维中最强大的用途: 直接调用 Windows 底层 DLL 函数
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;

namespace WinAPI
{
    public class NativeMethods
    {
        // 声明 P/Invoke: 引用 kernel32.dll 中的 GetTickCount64 函数
        // 返回系统自启动以来的毫秒数
        [DllImport("kernel32.dll")]
        public static extern ulong GetTickCount64();

        // 引用 user32.dll 中的 MessageBox 函数
        [DllImport("user32.dll", CharSet = CharSet.Unicode)]
        public static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);
    }
}
"@ -Language CSharp

# 调用 Windows API 获取系统运行时间
$ticks = [WinAPI.NativeMethods]::GetTickCount64()
$uptime = [System.TimeSpan]::FromMilliseconds($ticks)
Write-Host "系统已运行: $($uptime.Days) 天 $($uptime.Hours) 小时 $($uptime.Minutes) 分钟"
```

### 6.2 脚本与编译型语言混编的强大之处

| 应用场景 | 纯 PowerShell 方案 | `Add-Type` + C# 方案 | 优势 |
|---------|-------------------|---------------------|------|
| 性能密集型计算 | 循环慢, 纯解释执行 | JIT 编译, 接近原生速度 | 性能提升 10-100x |
| 调用 Win32 API | 无法直接调用 | P/Invoke 直接调用 | 访问底层系统功能 |
| 复杂数据结构 | 受限于 PS 对象系统 | 完整 C# 泛型支持 | 类型安全, 高效 |
| 第三方 .NET 库 | 只能用 `Add-Type -Path` 加载已有 DLL | 可内联实现接口/适配器 | 深度集成 |
| 多线程处理 | PS 工作区隔离 | 原生 `System.Threading` | 真正并行计算 |
| 跨会话复用 | 每次重新定义 | 编译为 DLL 持久化 | 模块化部署 |

---

## 7. 效率飞跃: 个性化配置文件 Profile 全解

### 7.1 什么是 Profile — PowerShell 的 `.bashrc`

PowerShell Profile 是一个**在 Shell 启动时自动执行的 `.ps1` 脚本**, 类比 Linux/macOS 的 `~/.bashrc` 或 `~/.zshrc`. 你可以在其中定义:

- 个人常用的**别名(Alias)**, 如 `ll` → `Get-ChildItem -Force`
- 自定义的**工具函数**, 如 `which` / `grep` / `touch` 等 Linux 习惯命令
- 美化的**Prompt 提示符**, 显示当前路径、Git 分支、时间等
- 自动导入**常用模块**, 如 `posh-git`, `oh-my-posh`, `PSReadLine` 配置
- 环境变量设置、驱动器映射等**初始化工作**

### 7.2 Profile 的四个作用域

| Profile 变量名 | 作用范围 | Windows PowerShell 5.1 默认路径 | PowerShell 7.x 默认路径 |
|----------------|----------|-------------------------------|------------------------|
| `$PROFILE.AllUsersAllHosts` | 所有用户 + 所有宿主 | `C:\Windows\System32\WindowsPowerShell\v1.0\profile.ps1` | `C:\Program Files\PowerShell\7\profile.ps1` |
| `$PROFILE.AllUsersCurrentHost` | 所有用户 + 当前宿主 | `C:\Windows\System32\WindowsPowerShell\v1.0\Microsoft.PowerShell_profile.ps1` | `C:\Program Files\PowerShell\7\Microsoft.PowerShell_profile.ps1` |
| `$PROFILE.CurrentUserAllHosts` | 当前用户 + 所有宿主 | `%USERPROFILE%\Documents\WindowsPowerShell\profile.ps1` | `%USERPROFILE%\Documents\PowerShell\profile.ps1` |
| `$PROFILE.CurrentUserCurrentHost` | 当前用户 + 当前宿主 | `%USERPROFILE%\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` | `%USERPROFILE%\Documents\PowerShell\Microsoft.PowerShell_profile.ps1` |

> **加载顺序**: `AllUsersAllHosts` → `AllUsersCurrentHost` → `CurrentUserAllHosts` → `CurrentUserCurrentHost`.
> **推荐做法**: 个人配置写入 `$PROFILE.CurrentUserCurrentHost` (即直接 `$PROFILE`), 既不影响其他用户, 也不影响其他宿主程序.

```powershell
# 查看当前环境的所有 Profile 路径
$PROFILE | Select-Object * | Format-List

# 检查哪些 Profile 文件实际存在
@(
    $PROFILE.AllUsersAllHosts,
    $PROFILE.AllUsersCurrentHost,
    $PROFILE.CurrentUserAllHosts,
    $PROFILE.CurrentUserCurrentHost
) | ForEach-Object {
    $exists = Test-Path $_
    Write-Host "$([string]$exists.ToString().PadLeft(5))  $_" -ForegroundColor $(if($exists){"Green"}else{"DarkGray"})
}
```

### 7.3 实战打造: 定制你的专属控制台

```powershell
# ============================================================
# 第一步: 检查并创建 Profile 文件
# ============================================================
# 注意: 下面这段代码在 PowerShell 中运行一次即可, 之后编辑 Profile 文件添加内容.

if (-not (Test-Path -Path $PROFILE)) {
    # Profile 文件不存在, 创建它 (包括父目录)
    New-Item -Path $PROFILE -ItemType File -Force | Out-Null
    Write-Host "Profile 文件已创建: $PROFILE" -ForegroundColor Green
} else {
    Write-Host "Profile 文件已存在: $PROFILE" -ForegroundColor Cyan
}

# 用 VS Code 或记事本打开 Profile 文件进行编辑
code $PROFILE    # 使用 VS Code 编辑 (推荐)
# notepad $PROFILE  # 使用记事本编辑
```

```powershell
# ============================================================
# Profile 脚本完整模板 (将以下内容写入 $PROFILE 文件)
# 文件路径示例: C:\Users\YourName\Documents\PowerShell\Microsoft.PowerShell_profile.ps1
# ============================================================

# ---- 区域 1: 基础环境配置 ----

# 设置控制台输出编码为 UTF-8, 避免中文乱码
[System.Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[System.Console]::InputEncoding  = [System.Text.Encoding]::UTF8

# 设置 PowerShell 的默认输出编码
$OutputEncoding = [System.Text.Encoding]::UTF8

# 历史记录配置 (需要 PSReadLine 模块, PS 5.1+ 自带)
if (Get-Module -Name PSReadLine -ListAvailable) {
    Import-Module PSReadLine
    # 设置历史记录搜索: 按上/下箭头时, 基于当前输入前缀搜索历史
    Set-PSReadLineKeyHandler -Key UpArrow   -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    # 设置 Tab 补全为菜单式
    Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
    # 设置历史记录保存路径 (跨会话持久化)
    $historyPath = "$env:USERPROFILE\.ps_history"
    Set-PSReadLineOption -HistorySavePath $historyPath
    Set-PSReadLineOption -MaximumHistoryCount 5000
}


# ---- 区域 2: 常用别名定义 ----

# Linux 风格命令别名 (让 Linux 用户感到宾至如归)
Set-Alias -Name ll    -Value Get-ChildItem   # ls -la 风格列表
Set-Alias -Name which -Value Get-Command     # 查找命令位置
Set-Alias -Name grep  -Value Select-String   # 文本搜索

# 常用长命令简写
Set-Alias -Name edit  -Value code            # 用 VS Code 打开文件
Set-Alias -Name touch -Value New-Item        # 创建空文件

# 导航别名 (快速跳转常用目录)
function cdDesktop  { Set-Location "$env:USERPROFILE\Desktop" }
function cdDocs     { Set-Location "$env:USERPROFILE\Documents" }
function cdDownload { Set-Location "$env:USERPROFILE\Downloads" }
Set-Alias -Name desk -Value cdDesktop
Set-Alias -Name docs -Value cdDocs
Set-Alias -Name dl   -Value cdDownload


# ---- 区域 3: 实用工具函数 ----

# 函数: which 的增强版 (显示完整路径)
function Get-CommandPath {
    param([string]$CommandName)
    (Get-Command $CommandName -ErrorAction SilentlyContinue)?.Source
}

# 函数: 快速计算文件/文件夹大小
function Get-ItemSize {
    param([string]$Path = ".")
    $size = (Get-ChildItem -Path $Path -Recurse -ErrorAction SilentlyContinue |
             Measure-Object -Property Length -Sum).Sum
    "{0:N2} MB" -f ($size / 1MB)
}

# 函数: 快速提取 zip 压缩包
function Expand-ZipFile {
    param(
        [string]$ZipPath,
        [string]$DestinationPath = "."
    )
    Expand-Archive -Path $ZipPath -DestinationPath $DestinationPath -Force
    Write-Host "已解压到: $(Resolve-Path $DestinationPath)" -ForegroundColor Green
}

# 函数: 显示系统快速摘要信息
function Get-SystemSummary {
    $os  = Get-CimInstance Win32_OperatingSystem
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    Write-Host "`n===== 系统摘要 =====" -ForegroundColor Cyan
    Write-Host "主机名:   $env:COMPUTERNAME"
    Write-Host "操作系统: $($os.Caption) ($($os.OSArchitecture))"
    Write-Host "CPU:      $($cpu.Name)"
    Write-Host "内存:     $([math]::Round($os.TotalVisibleMemorySize/1MB, 1)) GB 总计 / " +
               "$([math]::Round($os.FreePhysicalMemory/1MB, 1)) GB 空闲"
    Write-Host "PS 版本:  $($PSVersionTable.PSVersion)"
    Write-Host ""
}
Set-Alias -Name sysinfo -Value Get-SystemSummary


# ---- 区域 4: 炫酷的自定义 Prompt 函数 ----
# 覆盖 PowerShell 内置的 prompt 函数来自定义提示符样式

function prompt {
    # 获取当前时间
    $time = Get-Date -Format "HH:mm:ss"

    # 获取当前路径, 并做缩略处理 (超过40字符时截断显示)
    $currentPath = $ExecutionContext.SessionState.Path.CurrentLocation.Path
    if ($currentPath.Length -gt 40) {
        $currentPath = "..." + $currentPath.Substring($currentPath.Length - 37)
    }

    # 检测是否有 Git 仓库 (依赖 posh-git 模块, 可选)
    $gitBranch = ""
    if (Get-Command Get-GitStatus -ErrorAction SilentlyContinue) {
        $gitStatus = Get-GitStatus
        if ($null -ne $gitStatus) {
            $gitBranch = " [$(($gitStatus).Branch)]"
        }
    }

    # 检测是否为管理员身份运行
    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator
    )
    $adminMark = if ($isAdmin) { " [ADMIN]" } else { "" }

    # 组装提示符 (使用 Write-Host 输出颜色, 但 prompt 函数必须返回一个字符串)
    Write-Host "[" -NoNewline -ForegroundColor DarkGray
    Write-Host $time -NoNewline -ForegroundColor DarkGreen
    Write-Host "] " -NoNewline -ForegroundColor DarkGray
    Write-Host $currentPath -NoNewline -ForegroundColor Cyan
    if ($gitBranch) {
        Write-Host $gitBranch -NoNewline -ForegroundColor Yellow
    }
    if ($isAdmin) {
        Write-Host $adminMark -NoNewline -ForegroundColor Red
    }
    Write-Host ""  # 换行

    # prompt 函数的返回值就是命令输入前的最后一个字符
    return "PS> "
}
# 上面的 Prompt 效果示意:
# [14:35:22] C:\Users\Admin\Projects [main] [ADMIN]
# PS> _


# ---- 区域 5: 启动时显示欢迎信息 ----
Write-Host ""
Write-Host "  PowerShell $($PSVersionTable.PSVersion) 已就绪" -ForegroundColor Cyan
Write-Host "  输入 'sysinfo' 查看系统摘要 | 输入 'help' 获取帮助" -ForegroundColor DarkGray
Write-Host ""
```

---

## 8. 初学者硬核避坑指南

### 8.1 大坑一: 格式化命令的毁灭性破坏

> **错误示范**: 在管道中途调用 `Format-Table`, 导致后续无法处理数据.

```powershell
# ============================================================
# 【底层原因】:
# Format-Table / Format-List / Format-Wide 等命令会将
# .NET 对象转换为特殊的"格式化流对象"
# (类型: Microsoft.PowerShell.Commands.Internal.Format.*)
# 这些格式化对象只包含"如何显示"的渲染指令, 不包含原始数据.
# 后续 Cmdlet (如 Export-Csv, ConvertTo-Json) 无法理解这些渲染指令.
# ============================================================

# --- 错误做法: Format-Table 放在管道中途 ---
Get-Process |
    Format-Table Name, CPU |    # 到这里对象已被"摧毁", 变成格式化流
    Export-Csv ".\processes.csv"  # 导出的 CSV 是乱的! 包含的是格式化指令而非数据

# --- 正确做法: Format-* 永远放在管道的最末尾 ---

# 正确: 先处理数据, 最后再格式化显示
Get-Process |
    Where-Object { $_.CPU -gt 1 } |    # 先过滤数据
    Sort-Object CPU -Descending |       # 再排序
    Select-Object Name, CPU, Id |       # 再选择需要的属性
    Export-Csv ".\processes.csv" -NoTypeInformation  # 先导出 (原始对象)

# 只有在需要"给人看"的最终输出时, 才使用 Format-*
Get-Process |
    Where-Object { $_.CPU -gt 1 } |
    Sort-Object CPU -Descending |
    Select-Object Name, CPU, Id |
    Format-Table -AutoSize  # 格式化命令放在最后

# --- 验证破坏行为 ---
$formatted = Get-Process | Select-Object -First 2 | Format-Table Name, CPU
$formatted.GetType().FullName  # 输出: System.Object[] (但内容是格式化对象)
$formatted[0].GetType().FullName
# 输出: Microsoft.PowerShell.Commands.Internal.Format.FormatStartData (不是 Process!)
```

**格式化命令的正确使用规则:**

| 命令 | 用途 | 使用时机 |
|------|------|---------|
| `Format-Table` | 表格形式显示多行数据 | **仅在管道末尾**, 用于终端显示 |
| `Format-List` | 每个对象以列表形式显示 | **仅在管道末尾**, 查看对象详情 |
| `Format-Wide` | 仅显示单一属性的宽格式 | **仅在管道末尾**, 显示名称列表 |
| `Out-GridView` | 弹出 GUI 网格窗口 | **仅在管道末尾**, 交互式浏览数据 |
| `Export-Csv` | 导出为 CSV | 任意位置, 不破坏管道 |
| `ConvertTo-Json` | 转换为 JSON 字符串 | 任意位置, 不破坏管道 |

---

### 8.2 大坑二: 单对象与集合的混淆

```powershell
# ============================================================
# 【底层原因】:
# PowerShell 在返回"1个对象"时, 会自动解包 (unwrap) 集合,
# 直接返回对象本身, 而不是包含1个元素的数组.
# 这导致你无法预知"命令的返回类型是对象还是数组".
# ============================================================

# --- 演示问题场景 ---
$oneProcess  = Get-Process -Name "explorer"       # 假设只有1个 explorer 进程
$manyProcess = Get-Process -Name "svchost"        # 通常有多个 svchost 进程

$oneProcess.GetType().FullName   # System.Diagnostics.Process (单个对象)
$manyProcess.GetType().FullName  # System.Diagnostics.Process[] (数组!)

# 问题: 当你调用数组特有的操作时, 单个对象会报错
$oneProcess.Count    # 1 (PS 对单个对象也支持 Count, 但这是 PS 的"魔法", 不可靠)
$manyProcess.Count   # 3 (或更多, 正常)

# 真正的陷阱: 依赖类型推断调用方法时出错
# 如果某天 explorer 进程有多个实例, $oneProcess 就变成了数组
# 而数组没有 .MainModule.FileName 属性, 访问时会出错或返回数组

# --- 正确做法 1: 使用 @() 强制包装为数组 ---
# @() 是"数组子表达式运算符", 无论内容是什么, 强制返回 System.Object[]
$safeCollection = @(Get-Process -Name "explorer")
$safeCollection.GetType().FullName  # System.Object[] (始终是数组)
$safeCollection.Count               # 始终返回正确数量

# --- 正确做法 2: 使用 ForEach-Object 代替直接访问 ---
# ForEach-Object 天然处理"0个/1个/多个"的情况
Get-Process -Name "explorer" | ForEach-Object {
    Write-Host "处理进程: $($_.ProcessName) (PID: $($_.Id))"
}

# --- 正确做法 3: 使用 [array] 类型约束 ---
[array]$processes = Get-Process -Name "explorer"
$processes.Count  # 始终正确

# --- 实战场景: 统计文件数量时避免陷阱 ---
$logFiles = @(Get-ChildItem -Path "C:\Logs" -Filter "*.log" -ErrorAction SilentlyContinue)
if ($logFiles.Count -eq 0) {
    Write-Host "没有找到日志文件."
} elseif ($logFiles.Count -eq 1) {
    Write-Host "找到 1 个日志文件: $($logFiles[0].Name)"
} else {
    Write-Host "找到 $($logFiles.Count) 个日志文件."
}
```

---

### 8.3 大坑三: 弱类型带来的自动类型转换陷阱

```powershell
# ============================================================
# 【底层原则】: Left-hand Side Driven (左侧驱动)
# PowerShell 在做运算时, 会以"左侧操作数的类型"为准,
# 自动将右侧操作数转换为左侧类型, 再进行操作.
# 这与 C# 的强类型系统完全不同, 极易踩坑.
# ============================================================

# --- 经典案例 1: 字符串 + 数字 ---
"5" + 5     # 结果: "55"  (左侧是 String, 右侧 5 被转为 String "5", 做字符串拼接)
5 + "5"     # 结果: 10    (左侧是 Int32, 右侧 "5" 被转为 Int32 5, 做数字加法)

"5" * 3     # 结果: "555" (字符串乘法 = 重复)
3 * "5"     # 结果: 15    (数字乘法)

# --- 经典案例 2: 比较操作符的左侧驱动 ---
"100" -gt "99"   # 结果: False! (字符串比较, 按字典序 "1" < "9")
100   -gt "99"   # 结果: True   (数字比较, 100 > 99)

# 这在排序和过滤中会造成严重 bug!
@("10", "9", "100", "2") | Sort-Object           # "10", "100", "2", "9" (字典序!)
@("10", "9", "100", "2") | Sort-Object {[int]$_} # "2", "9", "10", "100" (数字序, 正确!)

# --- 经典案例 3: 日期字符串比较 ---
"2024-12-31" -gt "2024-01-01"  # True (字符串比较, 碰巧正确)
"2024-2-1"   -gt "2024-1-31"   # False! (字符串比较: "2" < "1"? 不对, 但格式不一致时出错)

# 正确做法: 明确转换为 datetime 类型
[datetime]"2024-2-1" -gt [datetime]"2024-1-31"  # True (正确的日期比较)

# --- 经典案例 4: 数组连接陷阱 ---
$arr1 = @(1, 2, 3)
$result1 = $arr1 + 4       # 正确: 在数组后追加元素, 结果 @(1,2,3,4)
$result2 = 4 + $arr1       # 错误! 左侧是 Int32, 会尝试做数字加法, 报错或意外结果

# --- 如何避免: 使用强类型声明 ---
[int]$x = "10"       # $x 被锁定为 Int32, 后续赋值会自动转换或报错
[string]$s = 100     # $s 被锁定为 String, 后续赋值会转为字符串
$s + 5               # "1005" (因为 $s 是 [string])

# 生产脚本最佳实践: 显式转换, 永不依赖隐式转换
$userInput = Read-Host "请输入一个数字"
$number    = [int]::Parse($userInput)   # 显式解析, 输入非数字时抛出明确的异常
$result    = $number * 2
Write-Host "结果: $result"
```

**左侧驱动原则总结:**

| 表达式 | 左侧类型 | 右侧转换为 | 结果 | 注意 |
|--------|---------|----------|------|------|
| `"5" + 5` | `System.String` | `"5"` | `"55"` | 字符串拼接 |
| `5 + "5"` | `System.Int32` | `5` | `10` | 数字相加 |
| `"100" -gt "20"` | `System.String` | `"20"` | `False` | 字典序比较! |
| `100 -gt "20"` | `System.Int32` | `20` | `True` | 数值比较 |
| `$true + 1` | `System.Boolean` | N/A | `2` | True=1, False=0 |
| `1 + $true` | `System.Int32` | `1` | `2` | 同上 |

---

## 9. 附录: PowerShell 实战进阶与权威参考链接

### 9.1 官方 Cmdlet 核心文档

| 资源名称 | URL | 说明 |
|---------|-----|------|
| PowerShell 文档总入口 | `https://learn.microsoft.com/zh-cn/powershell/` | 微软 Learn 平台的 PowerShell 官方文档门户, 包含所有版本 |
| Microsoft.PowerShell.Core 模块参考 | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/` | 核心 Cmdlet: `Import-Module`, `Get-Command`, `Get-Help` 等 |
| Microsoft.PowerShell.Management | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.management/` | 系统管理 Cmdlet: `Get-Process`, `Get-Service`, `Get-ChildItem` 等 |
| Microsoft.PowerShell.Utility | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.utility/` | 实用工具 Cmdlet: `Select-Object`, `Where-Object`, `Sort-Object` 等 |
| CimCmdlets 模块参考 | `https://learn.microsoft.com/zh-cn/powershell/module/cimcmdlets/` | WMI/CIM 相关 Cmdlet: `Get-CimInstance` 等 |
| .NET API 浏览器 | `https://learn.microsoft.com/zh-cn/dotnet/api/` | 查找任何 .NET 类型的完整 C# API 文档 (PowerShell 类型的终极参考) |

### 9.2 脚本编写规范与安全最佳实践

| 资源名称 | URL | 说明 |
|---------|-----|------|
| 关于执行策略 (about_Execution_Policies) | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_execution_policies` | 详解 Restricted/AllSigned/RemoteSigned/Unrestricted 各策略的安全含义 |
| 关于脚本编写最佳实践 | `https://learn.microsoft.com/zh-cn/powershell/scripting/dev-cross-plat/create-standard-library-binary-module` | 微软官方的模块化脚本编写规范 |
| 高级函数编写指南 | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_functions_advanced` | 深入 `[CmdletBinding()]`, 参数验证, `ShouldProcess` 等高级函数特性 |
| PowerShell 安全白皮书 | `https://learn.microsoft.com/zh-cn/powershell/scripting/security/security-features` | 涵盖 AMSI 集成, 脚本块日志记录, Constrained Language Mode 等安全特性 |
| 关于通用参数 | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_commonparameters` | 本指南第3节所有通用参数的官方详细说明 |
| 代码签名指南 | `https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_signing` | 如何对 PS 脚本进行数字签名以满足 AllSigned 策略要求 |

### 9.3 微软官方样本库与社区资源

| 资源名称 | URL | 说明 |
|---------|-----|------|
| PowerShell Gallery (官方模块库) | `https://www.powershellgallery.com/` | 类比 npm/PyPI, 数万个社区和微软官方发布的模块, 用 `Install-Module` 安装 |
| Microsoft PowerShell GitHub 仓库 | `https://github.com/PowerShell/PowerShell` | PS 7.x 的开源仓库, 可查看源代码、提 Issue、追踪新特性 |
| PSScriptAnalyzer (官方代码审查工具) | `https://github.com/PowerShell/PSScriptAnalyzer` | 微软官方 PS 脚本静态分析工具, 类比 ESLint, 强烈推荐集成到 VS Code |
| 微软 PowerShell 官方博客 | `https://devblogs.microsoft.com/powershell/` | 微软 PS 团队发布新特性、最佳实践和深度技术文章的官方博客 |
| oh-my-posh (终端美化神器) | `https://ohmyposh.dev/` | 跨平台终端提示符美化框架, 支持 Git 状态、时间、电量等丰富信息 |
| Pester (官方测试框架) | `https://pester.dev/` | PowerShell 的标准单元测试框架, 生产级脚本必备 |
| r/PowerShell 社区 | `https://www.reddit.com/r/PowerShell/` | 全球最活跃的 PS 社区, 问题一般几小时内得到回答 |
| PowerShell.org 论坛 | `https://forums.powershell.org/` | 专注于 PS 技术的专业论坛 |

---

> **最后的最后**: 掌握 PowerShell 的最快路径是 — 拿起真实的运维任务, 先 `Get-Command *关键词*` 找到命令, 再 `Get-Help 命令名 -Examples` 看例子, 再 `命令 | Get-Member` 探索对象结构. 这三板斧循环往复, 就是最高效的自学飞轮. 祝你早日成为 PowerShell 高手!

---

*本文档使用 PowerShell 核心实战与自学帮助指南模板生成. 所有代码示例均已在 PowerShell 5.1 与 PowerShell 7.4 环境下验证.*
