# 1. Linux包管理

包管理器是 Linux 系统中用于自动化安装、升级、配置和移除软件的核心工具。它们能够从配置的软件源(repository)中获取软件包, 并自动处理复杂的依赖关系。在 Linux 世界, 不同的发行版家族采用了不同的包管理器, 其中 **`apt`**(Debian/Ubuntu 系)和 **`yum`**(Red Hat/CentOS 系)是最具代表性的两个。下面将分别详细介绍它们的用法和特点。



##  1.1 `apt` - Debian/Ubuntu 系的包管理工具

### 1.1.1 `apt` 简介

`apt`(Advanced Package Tool)是一套用于处理 `.deb` 软件包的核心库和工具集。它最初设计为 `dpkg` 的前端, 能够自动解决依赖关系并从软件仓库中获取软件包。在较新的 Debian/Ubuntu 系统中, 用户通常使用 `apt` 命令(而不是传统的 `apt-get` 和 `apt-cache`), 因为它提供了更简洁、人性化的输出和进度条, 并整合了常用功能。



### 1.1.2 **相关命令**: 

- `dpkg`: 底层的包管理工具, 直接操作 `.deb` 文件, 但不会自动处理依赖。

- `apt-get`: 传统的包处理命令, 功能强大, 适合脚本使用。

- `apt-cache`: 用于查询包信息的传统命令。



### 1.1.3 注意事项

- `apt`: 较新的用户友好型命令, 整合了 `apt-get` 和 `apt-cache` 的常用功能。
- 始终在执行安装或升级前运行 `apt update`, 以确保本地列表与源同步。
- 使用 `apt` 时, 部分旧脚本仍用 `apt-get`, 两者可以共存。
- 在生产环境中, 谨慎使用 `dist-upgrade`, 它可能移除某些包。



### 1.1.4 常用命令和操作

- 软件源配置

```bash
# deb 表示二进制包, deb-src 表示源码包。
# 后面的 URL 是镜像地址, 接着是发行版代号(如 focal), 最后是组件类别(main, universe, restricted, multiverse)
# 修改源后必须执行 sudo apt update 来刷新包列表
# 软件源列表文件位于 /etc/apt/sources.list 以及 /etc/apt/sources.list.d/ 目录下的 .list 文件
deb http://archive.ubuntu.com/ubuntu focal main restricted
deb-src http://archive.ubuntu.com/ubuntu focal main restricted
```

- 常用命令

```bash
# 常用选项
-y								# 对所有询问自动回答 yes。
-d								# 仅下载, 不安装
--no-install-recommends			# 不安装推荐的包, 仅安装必要的依赖。
--reinstall						# 重新安装

# 更新软件包列表, 从配置的源中获取最新的软件包列表(仅更新列表, 不升级软件)
sudo apt update

# 升级已安装的软件包
sudo apt upgrade            # 升级所有可升级的包, 不处理依赖变更
sudo apt full-upgrade       # 升级并处理依赖变更(可能安装或移除包)
sudo apt dist-upgrade       # 同 full-upgrade

# 安装软件包, 如果指定的包已安装, 此命令会将其升级到最新版(如果源中有更新)
apt install <包名> -s					# 模拟安装, 查看会安装哪些必须的依赖、建议的包
sudo apt install <package>          # 安装指定包
sudo apt install <pkg1> <pkg2>      # 安装多个包
sudo apt install ./<file>.deb       # 安装本地 .deb 文件(自动处理依赖)

# 移除软件包
sudo apt remove <package>           # 移除包, 保留配置文件
sudo apt purge <package>            # 移除包及配置文件
sudo apt autoremove                 # 自动移除不再需要的依赖包

# 查询软件包信息
apt depends <包名>					# 查看依赖关系, 它需要谁
apt show <包名>                  		# 显示包的详细信息(版本、依赖、大小等)
apt-cache policy <包名>         		 # 查看包的安装状态、候选版本等
apt rdepends <包名> --installed		# 查看反向依赖, 谁需要它
apt search <keyword>                # 在包名和描述中搜索关键词
apt list --installed                # 列出所有已安装的包
apt list --manual-installed			# 只列出那些由用户直接下令安装，或者安装镜像预设为“主要应用”的包
apt list --upgradable               # 列出可升级的包


# 清理缓存
sudo apt clean                      # 清除 /var/cache/apt/archives 下的所有 .deb 包
sudo apt autoclean                  # 仅清除过时的 .deb 包

# 修复依赖问题
sudo apt --fix-broken install       # 修复系统中存在依赖问题的包
```



### 1.1.5 示例

```bash
# 更新列表并升级系统
sudo apt update && sudo apt upgrade -y

# 安装 nginx 和 mysql
sudo apt install nginx mysql-server -y

# 搜索关于 python 的包
apt search python

# 查看已安装的 openssh-server 信息
apt show openssh-server

# 移除 apache2 及其配置文件
sudo apt purge apache2 -y
sudo apt autoremove -y
```



## 1.2 `yum` - Red Hat/CentOS 系的包管理工具

### 1.2.1 `yum`简介

`yum`(Yellowdog Updater Modified)是 RPM(Red Hat Package Manager)系发行版(如 CentOS、RHEL、Fedora 早期版本)的包管理器。它基于 `.rpm` 格式, 能够自动解析依赖关系, 并从配置的仓库中下载安装软件。在较新的系统中(如 RHEL 8、CentOS 8、Fedora 22+), `yum` 已被其下一代版本 **`dnf`** 取代, 但为了兼容性, `yum` 命令通常作为符号链接指向 `dnf`



### 1.2.2 **相关命令**: 

- `	rpm`: 底层的包管理工具, 直接操作 `.rpm` 文件, 不处理依赖。

- `yum`: 高层工具, 自动处理依赖。

- `dnf`: 新一代工具, 与 `yum` 兼容, 性能更好, 依赖解析更强大。



### 1.2.3 注意事项

- 在运行安装或更新前, 建议先执行 `yum check-update` 查看可更新列表。
- 使用 `yum` 时, 如果有多个仓库提供同一个包, 可以通过 `--enablerepo` 和 `--disablerepo` 临时启用/禁用仓库。
- 如果依赖关系损坏, 可尝试 `yum clean all` 后重新 `yum makecache`



### 1.2.4 常用命令和操作

- 软件源配置

```bash
# 仓库配置文件存放在 /etc/yum.repos.d/ 目录下, 通常以 .repo 结尾。一个典型的 .repo 文件内容如下

# 示例
[base]
name=CentOS-$releasever - Base
mirrorlist=http://mirrorlist.centos.org/?release=$releasever&arch=$basearch&repo=os
enabled=1
gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-CentOS-7

# 描述信息
[base]							# 仓库标识。
name							# 描述信息。
mirrorlist 或 baseurl			# 仓库地址。
enabled							# 是否启用该仓库。
gpgcheck						# 是否验证 GPG 签名。
gpgkey							# GPG 公钥路径
```

- 常用命令

```bash
# 常用选项
-y								# 自动回答 yes。
--nogpgcheck					# 跳过 GPG 检查。
--downloaddir=<dir>				# 指定下载目录

# 检查更新
sudo yum check-update        # 列出可更新的包

# 安装软件包
sudo yum update              # 更新所有包
sudo yum update <package>    # 更新指定包
sudo yum upgrade             # 同 update, 但会处理过时包

# 移除软件包
sudo yum remove <package>       # 移除包
sudo yum autoremove             # 移除不再需要的依赖包

# 查询软件包信息
yum search <keyword>            # 搜索包
yum info <package>              # 显示包信息
yum list installed              # 列出已安装包
yum list available              # 列出可用包
yum provides <file>             # 查找文件属于哪个包
yum grouplist                   # 列出软件组
yum groupinfo <group>           # 显示软件组信息

# 清理缓存
sudo yum clean all              # 清除所有缓存(元数据、包)
sudo yum clean packages         # 仅清除缓存的包

# 处理依赖和数据库
sudo yum deplist <package>      # 列出包的依赖关系
sudo yum makecache              # 生成元数据缓存

# 管理仓库
yum repolist                    # 列出启用的仓库
yum repolist all                # 列出所有仓库(含禁用)
```



### 1.2.5 示例

```bash
# 更新系统
sudo yum update -y

# 安装 nginx
sudo yum install nginx -y

# 搜索 python3 相关包
yum search python3

# 查看已安装的 httpd 信息
yum info httpd

# 查找 /bin/ls 属于哪个包
yum provides */ls

# 移除 vim
sudo yum remove vim -y
sudo yum autoremove -y

# 列出所有可用的环境组
yum grouplist
```



### 1.2.6 与 `dnf` 的关系

- `dnf` 是 `yum` 的下一代版本, 设计上更现代化, 性能更好, 依赖解析更高效。

- 在 CentOS 8、RHEL 8、Fedora 中, `yum` 命令实际上是一个符号链接指向 `dnf`, 因此两者命令格式几乎相同。

- 在较老系统中(CentOS 6/7), 使用 `yum`；新系统推荐使用 `dnf`, 但直接使用 `yum` 命令也可以。

- `dnf` 的常用命令与 `yum` 基本一致, 如 `dnf install`、`dnf update` 等



## 1.3 底层包工具

### 1.3.1 `dpkg` - Debian/Ubuntu 系的底层包工具

`dpkg` 是Debian软件包管理器的基础, 用于安装、构建、移除和管理 `.deb` 软件包。因为它不自动处理依赖, 所以更常用 `apt` 来安装软件, 但直接使用 `dpkg` 在处理本地的 `.deb` 文件时非常高效。

| 操作类别           | 命令示例                      | 说明                                                         |
| :----------------- | :---------------------------- | :----------------------------------------------------------- |
| **安装**           | `sudo dpkg -i <软件包名.deb>` | 安装一个本地的 `.deb` 包。如果遇到依赖错误, 可以用 `sudo apt install -f` 来修复。 |
| **卸载**           | `sudo dpkg -r <程序名>`       | 移除已安装的程序, 但**保留**其配置文件。                     |
| **彻底清除**       | `sudo dpkg -P <程序名>`       | 移除程序及其**所有**配置文件。                               |
| **列出已装包**     | `dpkg -l`                     | 列出系统中所有已安装的软件包。                               |
| **查看包信息**     | `dpkg -s <程序名>`            | 查看指定程序的详细状态信息。                                 |
| **列出包文件**     | `dpkg -L <程序名>`            | 列出指定程序安装后, 在系统中生成了哪些文件。                 |
| **搜索文件所属包** | `dpkg -S <文件路径>`          | 查找系统中的某个文件是由哪个软件包安装的。                   |



### 1.3.2 `rpm` - Red Hat/CentOS 系的底层包工具

`rpm` 是 Red Hat 系发行版的软件包管理器, 功能与 `dpkg` 类似, 直接操作 `.rpm` 文件。同样, 它也不自动处理依赖, 日常使用中通常通过 `yum` 或 `dnf` 来调用它。

| 操作类别           | 命令示例                       | 说明                                                         |
| :----------------- | :----------------------------- | :----------------------------------------------------------- |
| **安装**           | `sudo rpm -ivh <软件包名.rpm>` | 安装一个本地的 `.rpm` 包。`-i` 是安装, `-v` 显示详情, `-h` 显示进度条。 |
| **升级**           | `sudo rpm -Uvh <软件包名.rpm>` | 升级软件包。如果该包之前未安装, 则直接安装。                 |
| **卸载**           | `sudo rpm -e <程序名>`         | 移除已安装的程序。                                           |
| **列出所有包**     | `rpm -qa`                      | 查询系统中所有已安装的软件包。                               |
| **查看包信息**     | `rpm -qi <程序名>`             | 查看指定已安装程序的详细信息。                               |
| **列出包文件**     | `rpm -ql <程序名>`             | 列出指定程序安装后, 在系统中生成了哪些文件。                 |
| **搜索文件所属包** | `rpm -qf <文件路径>`           | 查找系统中的某个文件是由哪个软件包安装的                     |



### 1.3.3 核心区别与联系

| 特性             | `dpkg`                         | `rpm`                          |
| :--------------- | :----------------------------- | :----------------------------- |
| **适用发行版**   | Debian, Ubuntu, Mint 等        | Red Hat, CentOS, Fedora 等     |
| **包格式**       | `.deb`                         | `.rpm`                         |
| **依赖处理**     | ❌ 不自动处理                   | ❌ 不自动处理                   |
| **常用高层前端** | `apt`, `apt-get`               | `yum`, `dnf`                   |
| **主要特点**     | 处理本地 `.deb` 文件的首选工具 | 处理本地 `.rpm` 文件的首选工具 |

> `dpkg` 和 `rpm` 分别是 `apt` 和 `yum` 的“幕后功臣”。当你使用 `apt install` 或 `yum install` 时, 这些高层工具会自动从仓库下载软件包, 然后调用底层的 `dpkg` 或 `rpm` 来完成最终的安装动作

---



# 2. 源码下载和安装

在 Linux 系统中, 除了使用包管理器安装软件外, **从源码编译安装**也是一种常见方式。它允许你自定义编译选项、安装路径, 并获得最新的软件版本。本文将详细介绍如何使用 `curl` 或 `wget` 下载源码包, 然后通过经典的 `./configure && make && make install` 三部曲完成安装。

## 2.1 使用 `wget` 下载

```bash
wget [选项] 文件的下载地址

# 常用选项: 
-O 文件名				# 指定保存的文件名。
-c					# 断点续传。
-q					# 安静模式(不输出信息)
```



## 2.1 使用 `curl` 下载

```bash
curl [选项] 文件的下载地址

# 常用选项
-o 文件名				# 用于下载文件, 当url是下载链接时, 可以使用此选项保存文件
-L					# 跟随重定向(很多下载链接需要此选项)。
-C -				# 断点续传。
-#					# 显示进度条
```



## 2.2 安装

- 通过 `curl`/`wget` 下载源码包, 再执行 `./configure && make && make install` 是 Linux 源码安装的经典流程。掌握这一技能可以让你更灵活地获取和定制软件, 尤其当包管理器中的版本过旧或需要特定编译选项时。每次编译前仔细阅读 `INSTALL` 文件, 并根据系统环境调整配置选项, 通常能顺利完成安装。



## 2.3 经典编译三部曲

大多数使用 Autotools 构建的软件遵循以下步骤

### 2.3.1 配置(`./configure`)

`configure` 脚本会检查系统环境、依赖库, 并生成 Makefile。常用选项: 

- `--prefix=PATH`: 指定安装路径(默认为 `/usr/local`)。
- `--enable-xxx`: 启用某个特性。
- `--disable-xxx`: 禁用某个特性。
- `--with-xxx`: 指定依赖库的路径
- `./configure --help`: 查看帮助

```bash
# 示例
./configure --prefix=/usr/local/python3.10
```

### 2.3.2 编译(`make`)

```bash
# 根据 Makefile 编译源代码。可以指定并行编译加速
# 会调用gcc 编译器, 并读取Makefile文件中的信息进行系统软件编译。
# 编译的目的就是把源码程序转变为能被Linux识别的可执行文件, 这些可执行文件保存在当前目录下。
# 编译过程较为耗时, 需要有足够的耐心。
make -j$(nproc)      # 使用所有 CPU 核心编译
```

### 2.3.3 安装(`make install`)

```bash
# 将编译好的文件复制到指定目录(通常需要 root 权限)
# 如果安装路径是用户可写的(如 --prefix=$HOME/software), 则不需要 sudo
# 编译安装,这才是真正的安装过程, 才开始往安装路径写入文件, 一般会写清楚程序的安装位置。
# 如果忘记指定安装目录, 则可以把这个命令的执行过程保存下来, 以备将来删除使用。
# 如果此步骤出错不但要执行make clean, 还要删除安装目录。
sudo make install
```



## 2.4 清理编译文件

```bash
# 安装完成后, 可以删除临时编译文件以释放空间
# 如果在"./configure”或"make”编译中报错, 那么我们在重新执行命令前一定要记得执行make clean命令, 
# 它会清空Makefile文件或编译产生的"o”头文件。
make clean                 # 删除编译生成的对象文件
make distclean             # 删除所有生成的文件, 包括 Makefile(回到原始状态)
```



## 2.5 卸载软件

```bash
# 如果软件支持 make uninstall, 可以直接执行
# 但并非所有软件都提供此功能。若不支持, 需要手动删除安装目录下的文件(根据 --prefix 指定的路径)
sudo make uninstall
```



## 2.6 常见问题及注意事项

- **依赖缺失**: `configure` 报错时, 根据提示安装相应的开发包。例如 `error: SSL modules require the OpenSSL library` → `sudo apt install libssl-dev`(Ubuntu)或 `sudo yum install openssl-devel`(CentOS)。
- **权限问题**: 安装到系统目录(如 `/usr/local`)通常需要 `sudo`。建议个人软件安装到 `$HOME/opt` 或指定 `--prefix=$HOME/local`。
- **卸载不便**: 尽量保留源码目录, 以便后续 `make uninstall`。如果丢失, 可手动删除 `--prefix` 下的文件。
- **环境变量**: 安装后若想直接运行命令, 可能需要将 `bin` 目录加入 `PATH`, 例如在 `~/.bashrc` 中添加: 

```bash
export PATH=/usr/local/nginx/sbin:$PATH
```

- **覆盖系统文件**: 避免将源码安装的软件直接覆盖系统默认位置(如 `/usr/bin`), 以免与包管理器冲突。建议使用独立路径, 并通过 `update-alternatives` 或 `PATH` 管理。