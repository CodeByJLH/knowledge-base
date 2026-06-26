# 1. MS-DOS简介

DOS(Disk Operating System, 磁盘操作系统)是早期个人电脑上最主流的操作系统。虽然现在我们大多使用图形化的 Windows 界面, 但 DOS 命令依然隐藏在"命令提示符"(CMD)中, 是系统维护、自动化脚本和极客玩家手中的"手术刀"。

---



# 2. 文件与目录管理

## 2.1 `DIR` (Directory) - 查看目录内容

```cmd
:: 用于显示目录中的文件和子目录列表
:: 基本语法
DIR [drive:][path][filename] [/P] [/W] [/A[[:]attributes]] [/S]

:: 常用参数
/P          :: 分页显示, 当屏幕满时暂停, 按任意键继续。
/W          :: 宽列表格式, 只显示文件名和目录名, 分多列显示。
/A          :: 显示具有指定属性的文件。
               (属性包含: D 目录, R 只读, H 隐藏, A 存档, S 系统)
               例如: dir /ah (只显示隐藏文件)
/S          :: 显示指定目录及所有子目录中的文件。
/O          :: 按指定顺序对文件列表进行排序。
               (N 名称, S 大小, E 扩展名, D 日期/时间)

:: 示例
dir C:\ /s /p   :: 分页查看C盘及所有子目录下的文件
```



## 2.2 `CD` /`CHDIR`(Change Directory) - 切换目录

```cmd
:: 用于显示当前目录名或改变当前目录
:: 基本语法
CD [/D] [drive:][path]

:: 常用参数
/D          :: 强制更改当前驱动器(跨盘符切换时必须加此参数)。
..          :: 返回上一级目录。
\           :: 返回当前驱动器的根目录。

:: 示例
cd \            :: 回到根目录
cd ..           :: 回到上一级目录
cd /d D:\Test   :: 跨盘符切换到 D 盘的 Test 目录
```



## 2.3 `MD` / `MKDIR` (Make Directory) - 创建目录

```cmd
:: 用于新建一个文件夹
:: 基本语法
MD [drive:]path

:: 说明
如果开启了命令扩展(默认开启), MD 会自动创建路径中所需的所有中间目录。

:: 示例
md C:\Test\NewFolder   :: 如果Test目录不存在, 会自动一并创建
```



## 2.4 `RD` / `RMDIR` (Remove Directory) - 删除目录

```cmd
:: 用于删除一个空文件夹。配合参数可删除非空文件夹
:: 基本语法
RD [/S] [/Q] [drive:]path

:: 常用参数
/S          :: 除目录本身外, 还将删除指定目录下的所有子目录和文件。用于删除非空目录树。
/Q          :: 安静模式, 带 /S 删除目录树时不要求确认。

:: 示例
rd C:\Test /s /q       :: 强制、无提示地删除 Test 目录及其内部所有内容(危险操作, 慎用！)
```



## 2.5 `COPY` - 复制文件

```cmd
:: 将一份或多份文件复制到另一个位置
:: 基本语法
COPY [/Y | /-Y] source [destination]

:: 常用参数
/Y          :: 取消提示以确认要覆盖现有目标文件。
/-Y         :: 提示以确认要覆盖现有目标文件。

:: 示例
copy C:\file.txt D:\   :: 将 file.txt 复制到 D 盘根目录
copy *.txt D:\text\    :: 将当前目录下所有 txt 文件复制到 D 盘 text 文件夹
```



## 2.6 `DEL` / `ERASE` - 删除文件

```cmd
:: 删除一个或多个文件(不能直接删除文件夹)
:: 基本语法
DEL [/P] [/F] [/S] [/Q] [/A[[:]attributes]] names

:: 常用参数
/P          :: 删除每一个文件之前提示确认。
/F          :: 强制删除只读文件。
/S          :: 从所有子目录删除指定文件。
/Q          :: 安静模式。删除全局通配符时, 不要求确认。
/A          :: 根据属性选择要删除的文件。

:: 示例
del *.bak /s /q /f     :: 强制、无提示地删除当前目录及子目录下所有的 .bak 文件
```



## 2.7 `REN` / `RENAME` - 重命名文件或目录

```cmd
:: 更改文件或目录的名称
:: 基本语法
REN [drive:][path]filename1 filename2

:: 说明
不能为目标文件 (filename2) 指定新的驱动器或路径。

:: 示例
ren oldname.txt newname.txt  :: 将 oldname.txt 改名为 newname.txt
ren *.txt *.bak              :: 将当前目录下所有 txt 的后缀改为 bak
```





## 2.8 `TYPE` - 显示文本内容

```cmd
:: 在命令提示符窗口中直接读取并显示文本文件的内容
:: 基本语法
TYPE [drive:][path]filename

:: 详细注释
:: 1. TYPE 命令通常不带参数, 其输出内容不可编辑。
:: 2. 如果文件很长, 建议配合管道符 | 和 MORE 命令使用。

:: 示例
type C:\config.ini                 :: 查看 config.ini 的内容
type readme.txt | more             :: 分页查看长文本内容
```



## 2.9 `MOVE` - 移动与重命名

```cmd
:: 用于将一个或多个文件从一个目录移动到另一个目录, 也可用于重命名目录
:: 基本语法
MOVE [/Y | /-Y] [drive:][path]filename1[,...] destination

:: 常用参数
/Y          :: 覆盖已存在的目标文件时, 不进行确认提示。
/-Y         :: 覆盖已存在的目标文件时, 进行确认提示(默认设置)。

:: 详细注释
:: 1. 如果移动的是单个文件, 且目标路径包含新文件名, 则相当于"移动并重命名"。
:: 2. 移动目录时只能在同一驱动器内进行。

:: 示例
move C:\test.txt D:\Backup\        :: 将文件移动到 D 盘 Backup 文件夹
move C:\OldName D:\NewName         :: 将 OldName 文件夹重命名或移动为 NewName [cite: 5]
```



## 2.10 `REPLACE` - 替换文件

```cmd
:: 用源目录中的同名文件替换目标目录中的文件
:: 基本语法
REPLACE [drive1:][path1]filename [drive2:][path2] [/A] [/P] [/R] [/S] [/W] [/U]

:: 常用参数
/A          :: 把新文件加入目标目录。不能与 /S 或 /U 命令行开关搭配使用。
/P          :: 替换文件或加入源文件之前提示您进行确认。
/R          :: 替换只读文件以及未受保护的文件。
/S          :: 替换目标目录中所有子目录中的文件。不能与 /A 搭配使用。
/U          :: 只替换日期早于源文件日期的文件。

:: 示例
replace D:\update\*.dll C:\System /s  :: 替换 System 及其所有子目录下的同名 dll 文件
```



## 2.11 `MKLINK` - 创建符号链接

```cmd
:: 在文件系统中创建符号链接、硬链接或目录联接
:: 基本语法
MKLINK [[/D] | [/H] | [/J]] Link Target

:: 常用参数
/D          :: 创建目录符号链接(默认为文件符号链接)。
/H          :: 创建硬链接(Hard Link)而非符号链接。
/J          :: 创建目录联接(Directory Junction)。

:: 详细注释
:: 1. 符号链接(软链接)类似于快捷方式, 但更底层, 程序会将其视为真实路径。
:: 2. 硬链接只能在同一分区内创建, 不能跨磁盘。

:: 示例
mklink /D C:\Soft D:\Programs      :: 在 C 盘创建一个指向 D 盘程序的目录链接
```



## 2.12 `TREE` - 图形化显示目录结构

```cmd
:: 以树状图的形式直观地列出驱动器或路径的文件夹结构
:: 基本语法
TREE [drive:][path] [/F] [/A]

:: 常用参数
/F          :: 显示每个文件夹中的文件名(不加此参数则只显示文件夹)。 [cite: 7]
/A          :: 使用文本字符(ASCII)而非图形字符(用于不支持图形线的打印机)。

:: 示例
tree C:\Windows /f | more          :: 以树状图分页查看 Windows 目录下的所有文件
tree D:\Project > list.txt         :: 将项目目录树结构保存到文本文件中
```

---



# 3. 文件处理与备份

## 3.1 `XCOPY` - 扩展复制

```cmd
:: 用于复制文件和目录树, 是传统 COPY 命令的增强版, 能够保留文件夹结构
:: 基本语法
XCOPY source [destination] [/S] [/E] [/H] [/Y] [/I]

:: 常用参数
/S          :: 复制目录和子目录, 不包括空目录。
/E          :: 复制目录和子目录, 包括空目录。
/H          :: 也复制隐藏文件和系统文件。
/I          :: 如果目标不存在且复制多个文件, 则假定目标为目录。
/Y          :: 覆盖现有文件时不提示确认。
/T          :: 只创建目录结构(子目录树), 而不复制文件。

:: 详细注释
:: 1. 相比 COPY, XCOPY 能够通过 /E 参数快速备份整个文件夹层级。
:: 2. 常用于简单的增量备份脚本。

:: 示例
xcopy C:\Work D:\Backup /E /H /Y   :: 将 Work 文件夹下所有内容(含隐藏、空目录)备份到 D 盘
```



## 3.2 `ROBOCOPY` - 强大文件复制实用程序

```cmd
:: 意为 "Robust File Copy"(可靠文件复制), 是 Windows 提供的最强大的目录备份和同步工具
:: 基本语法
ROBOCOPY source destination [file [file]...] [options]

:: 常用参数
/MIR        :: 镜像目录树(等同于 /E 加上 /PURGE), 会删除目标中源目录不存在的内容。
/Z          :: 在可重新启动模式下复制文件(断点续传)。
/MT[:n]     :: 使用多线程进行复制(默认 n=8, 最高支持 128), 极大提高复制大量小文件的速度。
/LOG:file   :: 将状态输出到日志文件(不显示在屏幕上)。
/R:n        :: 失败后的重试次数(默认 100 万次, 建议手动设置如 /R:3)。
/W:n        :: 两次重试之间的等待时间(默认 30 秒)。

:: 详细注释
:: 1. 这是运维人员最常用的工具, 比 XCOPY 更稳定, 支持网络中断后继续。
:: 2. /MIR 参数非常危险, 因为它会同步删除目标目录的文件, 使用前务必确认。

:: 示例
robocopy D:\Data E:\Backup /MIR /MT:16  :: 开启 16 线程镜像同步两个目录
```



## 3.3 `ATTRIB` - 属性操作

```cmd
:: 用于显示或更改文件属性 , 如只读、隐藏、系统等
:: 基本语法
ATTRIB [+R | -R] [+A | -A] [+S | -S] [+H | -H] [drive:][path][filename] [/S [/D]]

:: 常用参数
+ / -       :: + 设置属性, - 清除属性。
R           :: 只读文件属性。
H           :: 隐藏文件属性。
S           :: 系统文件属性。
A           :: 存档文件属性。
/S          :: 处理当前文件夹及其所有子目录中的匹配文件。
/D          :: 也处理文件夹本身。

:: 示例
attrib +h +s C:\Secret              :: 将文件夹设为"隐藏+系统", 增加防误删级别
attrib -r -s -h D:\Files\*.* /s /d  :: 批量解除某目录下所有文件和文件夹的特殊属性
```



## 3.4 `COMP` & `FC` - 文件比较

```cmd
::这两者都用于比较两个或两套文件的内容
:: COMP常用参数
/D          :: 以十六进制格式显示差异。
/A          :: 以 ASCII 字符显示差异。
/L          :: 显示不同的行数。

:: 示例
comp C:\file1.txt D:\file1.txt      :: 快速比较两个同名文件是否完全一致


:: FC常用参数
/B          :: 执行二进制比较(逐字节对照), 常用于图片或可执行程序。
/C          :: 比较时不区分大小写。
/N          :: 在 ASCII 比较中显示行号。

:: 示例
fc /b song1.mp3 song2.mp3           :: 二进制对比两个音频文件是否有差异
```



## 3.5 `RECOVER` - 恢复信息

```cmd
:: 从损坏的磁盘中恢复可读信息
:: 基本语法
RECOVER [drive:][path]filename

:: 详细注释
:: 1. 该命令尝试逐扇区读取文件。如果某个扇区损坏, 它会跳过并继续, 将能读出的部分合并成新文件。
:: 2. 它不能修复物理损伤, 但在处理有坏道的硬盘数据时是最后的救命稻草。

:: 示例
recover D:\damaged_photo.jpg        :: 尝试修复并导出损坏的图片文件
```

---



# 4. 磁盘与文件系统管理

## 4.1 `CHKDSK` - 磁盘检查

```cmd
:: 检查磁盘并显示状态报告 。它可以修复逻辑文件系统错误, 并扫描物理磁盘坏道
:: 基本语法
CHKDSK [volume[[path]filename]]] [/F] [/V] [/R] [/X] [/I] [/C] [/L[:size]] [/B]

:: 常用参数
/F          :: 修复磁盘上的错误。
/R          :: 找到坏扇区并恢复可读信息(隐含 /F)。
/X          :: 如果必要, 强制卸卷。所有打开的句柄都会失效(隐含 /F)。
/V          :: 在 FAT/FAT32 上: 显示磁盘上每个文件的完整路径和名称。

:: 详细注释
:: 1. 运行此命令通常需要管理员权限。
:: 2. 如果检查的是系统盘(如 C 盘), 系统会提示你在下次重启时执行检查。

:: 示例
chkdsk D: /f /r          :: 检查并修复 D 盘, 同时扫描坏扇区
```



## 4.2 `CHKNTFS` - 启动时磁盘检查

```cmd
:: 显示或修改启动时间磁盘检查 。主要用于查看磁盘是否"脏"(即非正常关机导致的异常)
:: 基本语法
CHKNTFS volume [...]
CHKNTFS /D
CHKNTFS /X volume [...]
CHKNTFS /C volume [...]

:: 常用参数
/X          :: 将卷排除在启动时的默认检查之外。
/C          :: 安排在下次重启时对该卷进行检查。
/D          :: 还原计算机默认设置(启动时检查所有卷)。

:: 示例
chkntfs /x C:            :: 告诉 Windows 启动时不要检查 C 盘(即使它被标记为脏)
```



## 4.3. `DISKPART` - 磁盘分区工具

```cmd
:: 显示或配置磁盘分区属性 。这是一个极其强大的交互式命令行工具
:: 基本语法
DISKPART

:: 常用内部指令 (进入 diskpart 环境后输入)
LIST DISK               :: 列出所有物理磁盘。
SELECT DISK n           :: 选中编号为 n 的磁盘。
LIST PARTITION          :: 列出选中磁盘上的分区。
CLEAN                   :: 擦除磁盘上的所有分区和数据(慎用！)。
CREATE PARTITION PRIMARY :: 创建主分区。
ASSIGN LETTER=Z         :: 为分区分配驱动器号 Z。

:: 详细注释
:: 这是一个"子 shell"环境, 输入 exit 才能退回到普通 CMD。

:: 示例
(进入 diskpart 后)
list disk
select disk 1
list partition
```



## 4.4 `FORMAT` - 格式化磁盘

```
:: 格式化磁盘以供 Windows 使用 。**执行此操作将删除目标磁盘上的所有数据！**
:: 基本语法
FORMAT volume [/FS:file-system] [/V:label] [/Q] [/A:size]

:: 常用参数
/FS:filesystem :: 指定文件系统类型(如 FAT32, NTFS, exFAT)。
/V:label    :: 指定卷标(磁盘名称)。
/Q          :: 执行快速格式化。
/A:size     :: 设置簇大小。

:: 示例
format E: /fs:ntfs /q /v:WorkDrive :: 将 E 盘快速格式化为 NTFS, 卷标设为 WorkDrive
```



## 4.5  `VOL` & `LABEL` - 卷标操作

```
:: VOL显示磁盘卷标和序列号 
vol C:                   :: 查看 C 盘的卷标和 ID

:: LABEL创建、更改或删除磁盘的卷标 
label D: DataDisk        :: 将 D 盘的名称改为 DataDisk
```



## 4.6 `CONVERT` - 文件系统转换

```
:: 将 FAT 卷转换为 NTFS 
:: 基本语法
CONVERT volume /FS:NTFS [/V] [/C]

:: 详细注释
:: 1. 这是"单向"转换, 无法直接从 NTFS 转换回 FAT32。
:: 2. 转换当前驱动器(如 C 盘)需要重启。

:: 示例
convert E: /fs:ntfs      :: 将 E 盘从 FAT32 无损转换为 NTFS
```



## 4.7 `COMPACT` - NTFS 压缩

```
:: 显示或更改 NTFS 分区上文件的压缩 
:: 基本语法
COMPACT [/C | /U] [/S[:dir]] [/A] [/I] [/F] [filename [...]]

:: 常用参数
/C          :: 压缩指定的文件或目录。
/U          :: 解压缩指定的文件或目录。
/S          :: 对指定目录及其子目录中的文件执行操作。

:: 示例
compact /c /s:D:\Log     :: 压缩 D 盘 Log 文件夹及其所有子文件
```



## 4.8  `FSUTIL` - 文件系统实用程序

```
:: 显示或配置文件系统属性 。这是一个专业级工具
:: 常用子命令
fsutil volume diskfree C: :: 查看 C 盘剩余空间。
fsutil file createnew test.dat 1048576 :: 创建一个 1MB 的空文件(用于测试)。
fsutil fsinfo drives      :: 列出电脑中所有的驱动器。

:: 示例
fsutil volume diskfree D: :: 查看 D 盘详细的可用空间情况
```

---



# 5. 系统信息、进程与服务

## 5.1 `SYSTEMINFO` - 系统配置信息

```cmd
:: 显示关于计算机及其操作系统的详细配置信息, 包括修补程序、内存、网卡等
:: 基本语法
SYSTEMINFO [/S system [/U username [/P [password]]]] [/FO format]

:: 常用参数
/FO format  :: 指定输出格式。有效值: "TABLE" (表格), "LIST" (列表), "CSV" (逗号分隔)。
/S system   :: 指定要连接的远程系统。

:: 示例
systeminfo /fo list                :: 以列表形式详细显示系统所有信息
systeminfo | findstr "初始安装日期"   :: 仅查看系统安装时间(过滤显示)
```



## 5.2 `TASKLIST` - 查看当前进程

```cmd
:: 显示当前在本地或远程计算机上运行的所有进程列表。
:: 基本语法
TASKLIST [/S system [/U username [/P [password]]]] [/M [module] | /SVC | /V] [/FI filter]

:: 常用参数
/V          :: 显示详细任务信息(如状态、窗口标题)。
/SVC        :: 显示每个进程中托管的服务。
/M [module] :: 列出引用了特定 DLL 模块的所有进程。
/FI filter  :: 筛选进程(例如: "status eq running", "memusage gt 50000")。

:: 示例
tasklist /svc                      :: 查看进程对应的服务(排查顽固软件必用)
tasklist /fi "memusage gt 102400"  :: 列出内存占用大于 100MB 的进程
```



## 5.3 `TASKKILL` - 结束进程

```cmd
:: 按照进程 ID (PID) 或映像名称终止任务
:: 基本语法
TASKKILL [/S system [/U username [/P [password]]]] { [/FI filter] [/PID processid | /IM imagename] } [/T] [/F]

:: 常用参数
/F          :: 强制终止进程。
/IM name    :: 指定要终止的映像名称(支持通配符 *)。
/PID id     :: 指定要终止的进程 ID。
/T          :: 终止指定的进程和由它启用的所有子进程。

:: 示例
taskkill /f /im notepad.exe        :: 强制关闭所有记事本程序
taskkill /f /pid 1234 /t           :: 强制结束 PID 为 1234 的进程及其派生出的所有进程
```



## 5.4 `SC` - 服务控制

```cmd
:: 用于与服务控制管理器和服务进行通信。这是管理 Windows 后台服务最核心的命令
:: 基本语法
SC [server] [command] [service name] [option= value]

:: 常用子命令
query       :: 查询服务状态。
start/stop  :: 启动或停止服务。
config      :: 更改服务的配置(如设置自动启动)。
delete      :: 删除服务(从注册表中删除)。

:: 详细注释
:: option= 后面必须有一个空格。例如: start= auto

:: 示例
sc query wuauserv                  :: 查询 Windows Update 服务状态
sc config wuauserv start= disabled :: 禁用 Windows Update 服务
```



## 5.5 `DRIVERQUERY` - 驱动程序查询

```cmd
:: 显示当前设备驱动程序状态和属性
:: 基本语法
DRIVERQUERY [/S system] [/FO format] [/V] [/SI]

:: 常用参数
/V          :: 显示详细信息。
/SI         :: 显示有关已签署驱动程序的信息(查看数字签名状态)。

:: 示例
driverquery /si                    :: 查看已签署的驱动列表
driverquery /fo csv > drivers.csv  :: 将驱动清单导出为 CSV 表格文件
```



## 5.6 `VER` - 查看 Windows 版本

```cmd
:: 显示当前运行的 Windows 操作系统的内部版本号
:: 示例
ver                                :: 返回如 [版本 10.0.19045.xxxx]
```



## 5.7 `WMIC` - Windows 管理规范命令行

```cmd
:: 这是一个极其强大的底层管理工具, 可以获取几乎所有的硬件和系统状态
:: (注: 较新版本 Windows 建议转向 PowerShell, 但 CMD 中依然可用)

:: 常用操作
wmic cpu get Name                  :: 查看 CPU 型号
wmic diskdrive get model,size      :: 查看硬盘型号和容量
wmic process list brief            :: 简要列出进程信息
wmic product get name              :: 列出电脑上安装的所有软件清单

:: 示例
wmic bios get serialnumber         :: 获取电脑主板序列号(查出厂编号)
```



## 5.8 `GPRESULT` - 组策略结果

```cmd
:: 基本语法
GPRESULT [/S system] [/U username [/P [password]]] [/SCOPE scope] [/V] [/R]

:: 常用参数
/R          :: 显示概要数据(最常用)。
/V          :: 显示详细信息。

:: 示例
gpresult /r                        :: 查看当前用户应用了哪些组策略对象
```



## 5.9 `SHUTDOWN` - 关机与重启

```cmd
:: 允许您关闭、重新启动或注销本地或远程计算机
:: 基本语法
SHUTDOWN [/i | /l | /s | /r | /g | /a | /p | /h | /e | /o] [/t xxx]

:: 常用参数
/s          :: 关闭计算机。
/r          :: 关闭并重新启动计算机。
/a          :: 中止系统关闭(在倒计时内有效)。
/t xxx      :: 设置关闭前的超时为 xxx 秒(默认 30 秒)。
/h          :: 休眠本地计算机。

:: 示例
shutdown /s /t 3600                :: 设置 1 小时后自动关机
shutdown /a                        :: 取消已经设置的关机计划
```

---



# 6. 环境、网络与配置

## 6.1 `ASSOC` & `FTYPE` - 文件关联管理

```cmd
::这两个命令通常配合使用, 用于查看或修改某种后缀名文件由哪个程序打开。

ASSOC: 显示或修改文件扩展名关联。
:: ASSOC 示例
assoc .txt                         :: 查看 .txt 后缀对应什么文件类型 (通常返回 txtfile)
assoc .txt=htmlfile                :: 将 .txt 后缀强行关联为网页文件类型


FTYPE: 显示或修改在文件扩展名关联中使用的文件类型(即打开方式命令行)
:: FTYPE 示例
ftype txtfile                      :: 查看 txtfile 类型具体由哪个程序打开
ftype txtfile="C:\Windows\notepad.exe" "%1" :: 设置文本文件默认用记事本打开
```



## 6.2 `CHCP` - 活动代码页设置

```cmd
:: 显示或设置活动代码页编号(常用于解决 CMD 中文乱码问题)
:: 常见代码页
:: 936   - 简体中文 GBK (默认)
:: 65001 - UTF-8 (万国码, 解决大多数乱码)
:: 437   - 美国英语

:: 示例
chcp 65001                         :: 将当前窗口切换为 UTF-8 编码
```



## 6.3 `MODE` - 配置系统设备

```cmd
:: 配置系统设备(串口、并口、显示器模式等)
:: 常用操作
mode con cols=100 lines=30         :: 设置 CMD 窗口宽度为 100 字符, 高度 30 行
mode /status                       :: 显示所有设备的当前状态
```



## 6.4 `PROMPT` - 更改命令提示符

```cmd
:: 自定义左侧那一串 C:\> 的显示内容
:: 常用转义符
:: $P - 当前路径；$G - 大于号 >；$T - 当前时间；$D - 当前日期

:: 示例
prompt $T $P$G                     :: 让提示符显示当前时间, 例如 [10:00:00 C:\>]
```



## 6.5 `PATH` - 搜索路径管理

```cmd
:: 显示或设置可执行文件的搜索路径。如果在当前文件夹找不到某个命令, Windows 会去 PATH 里的路径挨个寻找

:: 示例
path                               :: 查看当前所有的环境变量路径
path %path%;D:\MyTools             :: 临时在当前窗口将 D:\MyTools 加入搜索路径
```



## 6.6 `SUBST` - 路径挂载为驱动器

```cmd
:: 将一个复杂的文件夹路径关联为一个虚拟的驱动器号(虚拟硬盘)
:: 基本语法
SUBST [drive1: [drive2:]path] [/D]

:: 示例
subst Z: D:\Work\Project\Common    :: 将深度目录挂载为 Z 盘, 方便直接访问
subst Z: /d                        :: 删除 Z 盘的挂载关系
```



## 6.7 `CACLS` & `ICACLS` - 权限管理

```cmd
:: ICACLS 常用参数
/grant      :: 授予用户访问权限。
/deny       :: 拒绝用户访问权限。
/reset      :: 还原默认权限。
/t          :: 递归处理子文件夹。

:: 示例
icacls C:\Secret /grant Administrator:F /t :: 授予管理员对该文件夹的完全控制权限 (F)
icacls C:\Secret /deny Guest:R             :: 拒绝 Guest 用户的读取权限
```



## 6.8 `OPENFILES` - 共享文件管理

```cmd
:: 显示远程用户为了文件共享而打开的文件
:: 详细注释
:: 该命令需要启用"系统全局对象列表"标志。首次使用可能需要执行 openfiles /local on 并重启。

:: 示例
openfiles /query                   :: 列出所有被远程连接打开的本地文件
openfiles /disconnect /id 1        :: 强制断开 ID 为 1 的文件连接
```



## 6.9 `SCHTASKS` - 计划任务

```cmd
:: 比早期的 AT 命令更强大, 用于安排命令和程序在指定时间或周期运行
:: 常用操作
/Create     :: 创建新任务。
/Delete     :: 删除任务。
/Query      :: 查询任务。
/Run        :: 立即运行任务。

:: 常用参数
/sc         :: 计划频率 (MINUTE, HOURLY, DAILY, WEEKLY, ONLOGON 等)。
/st			:: 时间
/tn         :: 任务名称。
/tr         :: 运行的程序路径。

:: 示例
:: 每天 12:00 自动运行清理脚本
schtasks /create /sc daily /tn "MyClean" /tr "C:\clean.bat" /st 12:00
schtasks /delete /tn "MyClean" /f   :: 强制删除名为 MyClean 的任务
```

---



# 7. 辅助与界面操作

## 7.1 `CLS` & `EXIT` & `HELP` - 基础辅助

- **`CLS`**: 清除屏幕上的所有文字, 使光标回到左上角。

- **`EXIT`**: 退出当前 CMD 窗口或结束当前的批处理脚本。使用 `/B` 参数可仅退出脚本而不关闭窗口。

- **`HELP`**: 查看命令帮助。格式: `HELP [命令名]`, 等同于 `[命令名] /?`, 
  - 建议使用`[命令名] /?`, 因为很多命令只能这么查询, 比如 `reg /?`

- `TITLE`: 窗口标题, 更改 CMD 窗口顶部显示的标题文字, 方便在打开多个窗口时区分, `title 标题名字`



## 7.2 `COLOR` - 控制台颜色

```cmd
:: 设置命令提示符窗口的前景(文字)和背景颜色
:: 基本语法
COLOR [attr]

:: 属性说明
:: 第一位是背景色, 第二位是前景色。颜色代码: 
:: 0=黑, 1=蓝, 2=绿, 3=浅绿, 4=红, 5=紫, 6=黄, 7=白, 8=灰, 9=淡蓝, A=淡绿...

:: 示例
color 0A                           :: 黑底绿字(黑客帝国风格)
color 70                           :: 白底黑字
```



## 7.3 `TIME` & `DATE` - 时间日期

```cmd
:: 显示或修改系统的时间与日期
:: 示例
time /t                            :: 仅查看当前时间
date /t                            :: 仅查看当前日期
time 12:00:00                      :: 修改系统时间(需要管理员权限)
```



## 7.4 `SORT` & `MORE` - 输出处理

```cmd
:: SORT: 对文本输入进行排序
type names.txt | sort              :: 将文件内容按字母顺序排序输出

:: MORE: 逐屏显示输出内容, 按空格翻页
help | more                        :: 分页查看帮助信息
```



## 7.5 `START` - 启动程序

```cmd
:: 在一个单独的窗口中运行指定的程序或命令
:: 常用参数
/MAX / MIN  :: 窗口最大化或最小化运行。
/B          :: 在当前窗口运行(不开启新窗口)。
/WAIT       :: 启动应用程序并等待它终止后再继续。

:: 示例
start notepad.exe                  :: 打开记事本
start /max https://www.google.com  :: 最大化浏览器并打开网页
```



## 7.6 `FIND` & `FINDSTR` - 文本搜索

```cmd
:: 用于在文件或输出中查找特定的字符串。FINDSTR 支持正则表达式, 功能更强
:: FIND 示例
find "Error" C:\log.txt            :: 在日志中查找包含 Error 的行

:: FINDSTR 常用参数
/I          :: 搜索时不区分大小写。
/S          :: 在当前目录和所有子目录中搜索。
/R          :: 将搜索字符串作为正则表达式。

:: 示例
ipconfig | findstr "IPv4"          :: 仅显示 IP 地址行
findstr /s /i "password" *.txt     :: 在当前及子目录下所有 txt 中忽略大小写搜索密码
```



## 7.7 `BREAK` & `VERIFY` - 检查与验证

- **`BREAK`**: 在 DOS 系统中用于设置 CTRL+C 检查。在现代 Windows 中已无实际用途, 仅为兼容性保留。

- **`VERIFY`**: 设置是否验证文件写入磁盘。`verify on` 开启, `verify off` 关闭。



## 7.8 `PUSHD` & `POPD` - 目录栈操作

```cmd
:: PUSHD: 记住当前目录, 并进入新目录(支持直接进入网络路径)。
:: POPD: 瞬间跳回到上一次 PUSHD 记录的路径。

:: 示例
C:\> pushd D:\Work\Project         :: 记录 C 盘, 进入 D 盘项目目录
D:\Work\Project> popd              :: 直接回到 C:\
```



## 7.9 `BCDEDIT` - 启动配置管理

```cmd
:: 用于修改启动配置数据 (BCD) 存储, 控制 Windows 的启动加载项
:: 注意: 操作此命令具有风险, 建议先备份 BCD
:: 示例
bcdedit /enum                      :: 列出当前的启动配置
bcdedit /set {default} bootmenupolicy legacy :: 开启 F8 旧版启动菜单
```



## 7.10 `PRINT` - 打印文件

```cmd
:: 将文本文件发送到指定的打印设备
:: 示例
print /d:LPT1 C:\test.txt          :: 通过并行端口 LPT1 打印文件
```

