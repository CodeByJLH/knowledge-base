# 1. 基础概念

## 1.1 IP 地址 - 你家的门牌号

快递员送货, 必须知道你家地址, 比如"北京市朝阳区 xx 小区 3 号楼 201 室"。

**IP 地址就是你的服务器在网络世界里的"门牌号"**, 例如 `192.168.1.100`。

- 每台联网设备都必须有一个 IP 地址(就像每户人家都有门牌号)
- IP 地址分为**公网 IP**(全球唯一, 相当于你的省市区地址)和**私网 IP**(局域网内用, 相当于小区内部的楼层房间号)

> **名词解释**: 常见私网地址段有三个: `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`。你在家里路由器下看到的 `192.168.x.x` 就是私网地址, 外网是看不到的。



## 1.2 子网掩码 - 你家属于哪个小区

有了门牌号还不够。快递员需要知道: 你是属于"朝阳区"这个大片区, 还是"某某小区"这个小片区？

**子网掩码(Subnet Mask)就是划定"小区范围"的规则**, 告诉计算机: 哪些 IP 和我是"一个小区的邻居", 哪些是"外区人"。

| 表示方式 | 示例 |
|---|---|
| 传统写法 | `255.255.255.0` |
| 现代简写(CIDR) | `/24`(最常用, 等价于上面那个) |

**直白理解**: `/24` 表示 IP 地址前 24 位是"小区地址", 后 8 位是"房间号"。所以 `192.168.1.0/24` 这个网段里, 可以住 254 台设备(`192.168.1.1` ~ `192.168.1.254`)。

> **名词解释**: CIDR(Classless Inter-Domain Routing, 无类别域间路由), 就是用 `/数字` 来表示子网掩码的一种简洁写法, `/24` 比 `255.255.255.0` 短多了。



## 1.3 网关(Gateway)- 小区的大门保安

你住在小区里, 要去外面买东西, 必须经过小区大门, 大门口的保安会放你出去, 并告诉你怎么走出去。

**网关就是你的服务器"出小区"的必经之路**, 通常是路由器的 IP 地址, 比如 `192.168.1.1`。

- 给"小区内的邻居"发数据: 不需要经过网关, 直接投递
- 给"小区外的陌生人"发数据: **必须先交给网关**, 网关再帮你转发

```
你的服务器 (192.168.1.100)
    ↓ 要访问 8.8.8.8(谷歌DNS, 外网)
    ↓
网关 (192.168.1.1)  ← 小区大门, 帮你出去
    ↓
互联网
    ↓
8.8.8.8
```



## 1.4 DNS - 快递公司的"地址本查询台"

你想给朋友寄快递, 你只知道他叫"张三", 不知道他家地址。你打电话给快递公司总台, 总台翻查数据库, 告诉你"张三住在北京市 xx 路 xx 号"。

**DNS(域名系统)就是这个"查询台"**: 你输入 `www.baidu.com`, DNS 告诉你它对应的 IP 是 `220.181.38.148`, 然后你的电脑才能真正发出请求。

```
你输入 www.baidu.com
    ↓
询问 DNS 服务器(比如 8.8.8.8): 这个域名的 IP 是多少？
    ↓
DNS 回答: 220.181.38.148
    ↓
你的浏览器去访问 220.181.38.148
```

> **常用公共 DNS**: 
>
> - `8.8.8.8` / `8.8.4.4`(Google DNS, 全球最知名)
> - `114.114.114.114`(国内常用)
> - `1.1.1.1`(Cloudflare, 速度快)



## 1.5 Linux 两大阵营的"性格"差异

Linux 发行版众多, 但在网络管理上, 主要分两大派系: 

| 特性 | Ubuntu(Debian 系) | Rocky / CentOS(RHEL 系) |
|---|---|---|
| **默认网络管理工具** | Netplan(新版)| NetworkManager |
| **配置文件格式** | YAML | INI 风格(`ifcfg` 文件)|
| **配置文件路径** | `/etc/netplan/*.yaml` | `/etc/sysconfig/network-scripts/ifcfg-*` |
| **应用配置命令** | `netplan apply` | `nmcli connection reload` 或重启服务 |
| **底层驱动** | systemd-networkd 或 NetworkManager | NetworkManager |
| **适合人群** | 桌面用户、云服务器新手 | 企业生产环境 |

**一句话总结**: 
- Ubuntu 像个**爱用新科技的年轻人**, 配置文件用 YAML, 简洁但对格式要求极严
- Rocky/CentOS 像个**稳重保守的老工程师**, 配置文件用 INI, 啰嗦但不容易犯格式错误

---



# 2. 跨发行版配置哲学

## 2.1 YAML vs INI 格式深度对比

###  YAML(Netplan)- Ubuntu 的配置方式

**什么是 YAML？** 一种用缩进来表示层级关系的配置语言。就像一棵树, 主干 → 枝干 → 叶子, 层层嵌套。

> **最重要的规则(新手必看)**: 
>
> - **严禁使用 Tab 键缩进**, 只能用空格
> - 每层级统一用 **2 个或 4 个空格**缩进(全文保持一致)
> - 缩进错了, 整个配置就会失效, 但报错信息往往很难看懂

**静态 IP 配置完整示例(Ubuntu 22.04+)**: 

```yaml
# For Ubuntu — 文件路径: /etc/netplan/00-installer-config.yaml
# 注意: 文件名可能不同, 用 ls /etc/netplan/ 查看你的实际文件名

network:                          # 顶级关键字, 固定写法, 不能改
  version: 2                      # Netplan 配置版本号, 目前固定写 2
  renderer: networkd              # 使用 systemd-networkd 作为底层渲染器
                                  # 也可以写 NetworkManager, 云服务器通常用 networkd

  ethernets:                      # 声明要配置以太网接口(有线网卡)
    ens33:                        # 网卡名称, 改成你的实际网卡名(用 ip link 查看)
      dhcp4: false                # 关闭 DHCP 自动获取 IPv4 地址(false = 用静态IP)
                                  # 如果改成 true, 下面的 addresses/routes/nameservers 可删除

      addresses:                  # 配置静态 IP 地址(可配多个)
        - 192.168.1.100/24        # 你的服务器 IP + 子网掩码(CIDR 写法)
                                  # /24 等同于 255.255.255.0

      routes:                     # 路由配置(路由 = 告诉数据包该往哪走)
        - to: default             # "default" 表示默认路由, 即"去任何地方都走这条路"
          via: 192.168.1.1        # 网关地址, 也就是你的路由器 IP

      nameservers:                # DNS 服务器配置
        addresses:                # DNS 服务器的 IP 列表
          - 8.8.8.8               # 主 DNS(优先使用)
          - 114.114.114.114       # 备用 DNS(主 DNS 不可用时自动切换)
        search:                   # 搜索域(可选), 用于补全短域名
          - example.com           # 比如你 ping myserver, 会自动尝试 myserver.example.com
```

**应用配置**: 

```bash
# For Ubuntu — 先验证配置语法是否正确, 再应用
sudo netplan generate            # 生成底层配置(检查语法)
sudo netplan apply               # 应用配置(立即生效, 不需要重启)

# 如果配置出错, 网络断了, 用以下命令回滚(需要在超时前执行)
sudo netplan try                 # 推荐！先试用120秒, 如果没手动确认则自动回滚
```



### INI(NetworkManager)- Rocky/CentOS 的配置方式

**什么是 INI 格式？** 扁平化的键值对, 用 `[节名]` 分组, 每行一个 `KEY=VALUE`。不需要缩进, 不会踩缩进的坑。

**静态 IP 配置完整示例(Rocky Linux 8/9、CentOS 7/8)**: 

```ini
# For Rocky/CentOS — 文件路径: /etc/sysconfig/network-scripts/ifcfg-ens33
# 文件名中的 ens33 是网卡名, 改成你的实际网卡名

TYPE=Ethernet                    # 连接类型, 有线网卡填 Ethernet
PROXY_METHOD=none                # 不使用代理
BROWSER_ONLY=no                  # 不限浏览器使用
BOOTPROTO=none                   # 启动协议: none 表示静态IP, dhcp 表示自动获取
                                  # 重点: 静态IP必须填 none, 不能填 static(老版本才用)
DEFROUTE=yes                     # 是否使用此接口作为默认路由, yes 表示是
IPV4_FAILURE_FATAL=no            # IPv4 配置失败时是否认为是致命错误(一般填 no)
IPV6INIT=yes                     # 是否初始化 IPv6
IPV6_AUTOCONF=yes                # IPv6 是否自动配置
IPV6_DEFROUTE=yes                # IPv6 是否使用默认路由
IPV6_FAILURE_FATAL=no            # IPv6 配置失败是否致命
NAME=ens33                       # 连接的名字, 与文件名对应
UUID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx  # 唯一标识符, 可用 uuidgen 生成
DEVICE=ens33                     # 实际网卡设备名(与 NAME 保持一致)
ONBOOT=yes                       # 开机是否自动启用此网络接口, 必须填 yes！
                                  # 新手常见错误: 填了 no 导致重启后网络消失

IPADDR=192.168.1.100             # 静态 IP 地址
PREFIX=24                        # 子网掩码位数(24 = 255.255.255.0)
GATEWAY=192.168.1.1              # 默认网关(路由器 IP)
DNS1=8.8.8.8                     # 主 DNS 服务器
DNS2=114.114.114.114             # 备用 DNS 服务器
```

**应用配置(方式一: 重新加载配置文件)**: 

```bash
# For Rocky/CentOS — 修改 ifcfg 文件后, 重启网络连接
sudo nmcli connection reload                    # 重新加载所有配置文件
sudo nmcli connection up ens33                  # 激活 ens33 这个连接
# 或者(等效)
sudo systemctl restart NetworkManager           # 重启 NetworkManager 服务
```

**应用配置(方式二: 直接用 nmcli 命令行配置, 不需要编辑文件)**: 

```bash
# For Rocky/CentOS — 用 nmcli 命令直接配置静态 IP(对新手更友好, 不容易犯格式错误)

# 第一步: 添加静态 IP 地址
sudo nmcli connection modify ens33 ipv4.addresses "192.168.1.100/24"

# 第二步: 设置网关
sudo nmcli connection modify ens33 ipv4.gateway "192.168.1.1"

# 第三步: 设置 DNS(多个 DNS 用逗号分隔)
sudo nmcli connection modify ens33 ipv4.dns "8.8.8.8,114.114.114.114"

# 第四步: 关闭 DHCP, 改为手动(manual)模式
sudo nmcli connection modify ens33 ipv4.method manual

# 第五步: 应用并激活
sudo nmcli connection up ens33

# 查看当前连接的详细信息
sudo nmcli connection show ens33
```



### YAML vs INI 三维对比表

| 维度 | YAML(Netplan / Ubuntu) | INI(ifcfg / Rocky、CentOS) |
|---|---|---|
| **可读性** | ⭐⭐⭐ 层级结构清晰, 一眼看出父子关系 | ⭐⭐ 扁平键值对, 项目多时略显混乱 |
| **易错点** | 🔴 缩进敏感！Tab 键是大坑, 空格数不一致就出错 | 🟡 格式宽松, 但 `ONBOOT=no` 这类逻辑错误难察觉 |
| **存放路径** | `/etc/netplan/*.yaml` | `/etc/sysconfig/network-scripts/ifcfg-*` |
| **应用命令** | `netplan apply` | `nmcli connection reload && nmcli connection up <name>` |
| **可视化工具** | 无内置 GUI | `nmtui`(终端图形界面, 新手友好) |
| **多网卡配置** | 同一文件内扩展 | 每块网卡一个独立文件 |



### 新手迁移避坑指南(从 Ubuntu 切换到 Rocky 或反过来)

**从 Ubuntu → Rocky 时的陷阱**: 

```
❌ 陷阱1: 在 ifcfg 文件里用空格缩进或对齐
   错误写法: IPADDR = 192.168.1.100  (等号两边有空格！)
   正确写法: IPADDR=192.168.1.100

❌ 陷阱2: 忘记改 BOOTPROTO
   如果留着 BOOTPROTO=dhcp, 你配的静态IP完全不生效

❌ 陷阱3: ONBOOT=no
   重启服务器后网络不起来, SSH 连不上, 欲哭无泪
```

**从 Rocky → Ubuntu 时的陷阱**: 

```
❌ 陷阱1: 用 Tab 键缩进 YAML 文件
   YAML 严格禁止 Tab, 必须全用空格
   建议: 用 vim 时, 先 :set expandtab, 把 Tab 自动转为空格

❌ 陷阱2: addresses 下面忘记加 /24
   错误写法: - 192.168.1.100
   正确写法: - 192.168.1.100/24
   不加子网掩码, 路由会全部混乱

❌ 陷阱3: routes 写法不对(Ubuntu 22.04+ 语法有变化)
   新版正确写法: 
     routes:
       - to: default
         via: 192.168.1.1
   旧版写法(已废弃): 
     gateway4: 192.168.1.1
```

---



# 3. 现代化工具链

## 3.1 告别老命令, 拥抱新工具

| 旧命令(已弃用)| 新命令(推荐)| 原因 |
|---|---|---|
| `ifconfig` | `ip addr` / `ip link` | ifconfig 已从大多数发行版移除 |
| `netstat` | `ss` | ss 速度更快, 信息更详细 |
| `route` | `ip route` | 更强大, 支持策略路由 |
| `arp` | `ip neigh` | 统一在 iproute2 工具包内 |



## 3.2 深度拆解 `ip addr show` 输出结果

**执行命令**: 

```bash
ip addr show
# 或简写
ip a
# 只看特定网卡
ip addr show ens33
```

**典型输出示例**: 

```
1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN group default qlen 1000
    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00
    inet 127.0.0.1/8 scope host lo
       valid_lft forever preferred_lft forever

2: ens33: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP group default qlen 1000
    link/ether 00:0c:29:ab:cd:ef brd ff:ff:ff:ff:ff:ff
    inet 192.168.1.100/24 brd 192.168.1.255 scope global dynamic ens33
       valid_lft 86391sec preferred_lft 86391sec
    inet6 fe80::20c:29ff:feab:cdef/64 scope link
       valid_lft forever preferred_lft forever
```

**逐行解析**: 

```
行①: 2: ens33: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP group default qlen 1000
│    │  │       │                                  │        │              │
│    │  │       └─ 网卡标志位(见下方详解)          │        │              └─ 发送队列长度(一般不用管)
│    │  └─ 网卡名称                                 │        └─ 网卡当前物理状态: 
│    └─ 接口编号(lo 永远是1, 其他从2开始)            │           UP = 网卡已启用且物理连接正常
└─ 序号                                             └─ MTU(最大传输单元)= 1500字节
                                                       这是以太网的标准值, 不用改

标志位详解: 
  BROADCAST   - 支持广播(以太网网卡标配)
  MULTICAST   - 支持多播
  UP          - 网卡已被软件启用(ifup 之后)
  LOWER_UP    - 物理层已连接(网线已插上, 或无线已关联)
  如果你看到 NO-CARRIER: 说明网线没插好或物理断开

行②: link/ether 00:0c:29:ab:cd:ef brd ff:ff:ff:ff:ff:ff
      │           │                  │
      │           │                  └─ 广播 MAC 地址(固定值, 不用管)
      │           └─ 你网卡的 MAC 地址(物理地址, 全球唯一, 烧录在网卡芯片里)
      └─ 链路类型: ether = 以太网

行③: inet 192.168.1.100/24 brd 192.168.1.255 scope global dynamic ens33
      │    │                 │                 │     │      │
      │    │                 │                 │     │      └─ 这个 IP 是动态获取的(DHCP)
      │    │                 │                 │     │         如果是静态配置, 这里没有 dynamic
      │    │                 │                 │     └─ global = 全局可路由(正常IP)
      │    │                 │                 │        link  = 仅本地链路有效(169.254.x.x 自动配置IP)
      │    │                 │                 │        host  = 仅主机内部(127.0.0.1 就是这个)
      │    │                 │                 └─ scope(范围): 这个IP的使用范围
      │    │                 └─ brd = broadcast(广播地址)
      │    │                    192.168.1.255 = 这个网段内的广播地址(向所有设备喊话用)
      │    └─ 你的 IP 地址 + 子网掩码
      └─ inet = IPv4 地址(inet6 = IPv6 地址)

行④: valid_lft 86391sec preferred_lft 86391sec
              │                        │
              │                        └─ 首选生命期: 在此时间内优先使用此 IP
              └─ valid_lft(有效生命期): DHCP 租约剩余秒数
                 forever = 静态 IP, 永久有效
                 86391sec ≈ 24小时(DHCP 租约快到期需要续租)
```



## 3.3 深度拆解 `ss -ntulp` 输出结果

`ss` 是查看网络连接状态的利器, 替代了老旧的 `netstat`。

**参数拆解**: 

```bash
ss -ntulp

参数说明: 
  -n  -  不解析域名, 直接显示 IP 数字(速度快, 避免 DNS 查询卡顿)
  -t  -  显示 TCP 连接
  -u  -  显示 UDP 连接
  -l  -  只显示正在监听(Listening)的端口
  -p  -  显示占用端口的进程名和 PID(需要 sudo 才能看到所有进程)

常用变体: 
  ss -ntulp          # 查看所有监听端口(最常用)
  ss -ntp            # 查看所有已建立的 TCP 连接(不含监听)
  ss -ntp state ESTABLISHED  # 只看已建立的连接
  ss -s              # 连接统计摘要
```

**典型输出示例**: 

```
Netid  State    Recv-Q  Send-Q  Local Address:Port  Peer Address:Port  Process
udp    UNCONN   0       0       127.0.0.53%lo:53    0.0.0.0:*          users:(("systemd-resolve",pid=632,fd=13))
udp    UNCONN   0       0       0.0.0.0:68          0.0.0.0:*          users:(("dhclient",pid=891,fd=6))
tcp    LISTEN   0       128     0.0.0.0:22          0.0.0.0:*          users:(("sshd",pid=1023,fd=3))
tcp    LISTEN   0       511     0.0.0.0:80          0.0.0.0:*          users:(("nginx",pid=1456,fd=6))
tcp    ESTAB    0       0       192.168.1.100:22    192.168.1.50:54321 users:(("sshd",pid=2012,fd=4))
```

**逐列解析**: 

```
列①: Netid - 协议类型
  tcp    = TCP 协议(可靠传输, 有握手, 适合 HTTP、SSH 等)
  udp    = UDP 协议(快速但不可靠, 适合 DNS、视频流等)

列②: State - 连接状态(重点！)
  LISTEN   = 正在监听, 等待客户端连接(服务器状态)
  ESTAB    = ESTABLISHED, 连接已建立(双方正在通信)
  UNCONN   = UDP 特有, 表示未连接状态(UDP 不需要建连接)
  TIME-WAIT = 连接关闭中, 等待确保对方收到关闭消息
  CLOSE-WAIT = 对方已关闭, 本端等待关闭
  SYN-SENT = 正在发起连接(客户端状态)
  SYN-RECV = 收到连接请求, 正在握手(服务器状态)

列③④: Recv-Q / Send-Q - 接收队列 / 发送队列
  正常情况都应该是 0
  如果 Recv-Q 持续很大: 说明应用程序处理不过来(性能瓶颈)
  如果 Send-Q 持续很大: 说明网络拥堵或对方接收慢

列⑤: Local Address:Port - 本机地址和端口
  0.0.0.0:22   = 监听所有网卡的 22 端口(任何来源都能连)
  127.0.0.53:53 = 只监听本机回环地址的 53 端口(外部无法访问)
  :::80         = IPv6 的 0.0.0.0 写法(同时监听 IPv4 和 IPv6)

列⑥: Peer Address:Port - 对端(连接过来的客户端)地址和端口
  0.0.0.0:*    = 任意地址(LISTEN 状态下固定是这个)
  192.168.1.50:54321 = 具体连进来的客户端 IP 和端口

列⑦: Process - 占用该端口的进程
  users:(("sshd",pid=1023,fd=3))
              │       │       └─ fd = 文件描述符编号(不重要)
              │       └─ PID = 进程ID, 可用 kill 1023 终止进程
              └─ 进程名
```

**实战查询技巧**: 

```bash
# 查看 80 端口被哪个进程占用
sudo ss -ntulp | grep :80

# 查看与某个 IP 的所有连接
ss -ntp | grep 192.168.1.50

# 查看系统有多少个 ESTABLISHED 连接(衡量服务器繁忙程度)
ss -ntp state ESTABLISHED | wc -l

# 查看路由表(数据包怎么走)
ip route show
# 输出示例: 
# default via 192.168.1.1 dev ens33 proto dhcp  ← 默认路由(去任何地方走网关)
# 192.168.1.0/24 dev ens33 proto kernel          ← 直连路由(本网段直接发送)
```

---



# 4. 安全防护

## 4.1 极简防火墙操作

防火墙就是你家的"门卫", 规定哪些人(端口)可以进来, 哪些不行。



## 4.2 Ubuntu 的 `ufw`(Uncomplicated Firewall, 简单防火墙)

```bash
# ============================================================
# For Ubuntu — ufw 防火墙基础操作
# ============================================================

# 警告: 在开启防火墙之前, 务必先放行 SSH(22端口)！
# 否则你开启防火墙后, 自己也进不来了！

# 第一步(救命操作): 先允许 SSH
sudo ufw allow 22/tcp            # 允许 TCP 协议的 22 端口(SSH)
# 或者更简洁的写法: 
sudo ufw allow ssh               # 效果相同, ufw 知道 ssh = 22端口

# 第二步: 开启防火墙
sudo ufw enable                  # 启用防火墙(之后默认拒绝所有入站连接)

# 查看防火墙状态和规则
sudo ufw status verbose          # 显示详细状态

# 常用放行命令
sudo ufw allow 80/tcp            # 放行 HTTP(网站)
sudo ufw allow 443/tcp           # 放行 HTTPS(加密网站)
sudo ufw allow 3306/tcp          # 放行 MySQL 数据库
sudo ufw allow from 192.168.1.0/24 to any port 22  # 只允许内网 IP 访问 SSH

# 删除规则
sudo ufw delete allow 80/tcp     # 删除对 80 端口的放行规则

# 禁用防火墙(谨慎！)
sudo ufw disable
```



## 4.3 Rocky/CentOS 的 `firewalld`

```bash
# ============================================================
# For Rocky/CentOS — firewalld 防火墙基础操作
# ============================================================

# 查看防火墙状态
sudo systemctl status firewalld

# 启动并设为开机自启
sudo systemctl start firewalld
sudo systemctl enable firewalld

# 救命操作: 先确认 SSH 已放行！
sudo firewall-cmd --list-all     # 查看当前所有规则
# 正常情况下 ssh 应该在 services 那行里, 如果没有: 
sudo firewall-cmd --permanent --add-service=ssh   # 永久放行 SSH

# 常用放行命令
sudo firewall-cmd --permanent --add-service=http       # 放行 HTTP
sudo firewall-cmd --permanent --add-service=https      # 放行 HTTPS
sudo firewall-cmd --permanent --add-port=3306/tcp      # 放行 MySQL

# 重新加载规则(--permanent 的规则需要 reload 后才生效)
sudo firewall-cmd --reload

# 查看已放行的服务
sudo firewall-cmd --list-services

# 删除规则
sudo firewall-cmd --permanent --remove-service=http
sudo firewall-cmd --reload
```

> **名词解释**: `--permanent` 参数表示"永久生效"(重启后不丢失)。不加这个参数的规则只在本次运行生效, 重启 firewalld 后消失。**生产环境请务必加 `--permanent`！**



## 4.4 保命指南: 防止自己被锁在服务器外面

> **危险操作提示**: 这是新手最容易犯的致命错误！配置防火墙时, 如果不小心封掉了 22 端口, SSH 就再也连不进去了, 如果是云服务器, 只能通过控制台的"VNC 连接"补救, 非常麻烦。

**操作安全顺序**(请务必按此顺序！): 

```
第①步: 查看当前 SSH 连接是否正常 → 确认你现在能登录
第②步: 先添加放行 SSH 的规则 → 再开启防火墙
第③步: 开启防火墙 → 立即测试 SSH 连接是否还能进来
第④步: 确认没问题后 → 再逐步封锁其他端口

(类比: 先确认你有备用钥匙, 再换门锁, 换完立即测试新钥匙, 没问题再收好旧钥匙)
```

**如果真的被锁了, 怎么办？**

```bash
# 云服务器救援步骤: 
# 1. 登录云服务商控制台(阿里云、腾讯云、AWS 等)
# 2. 找到服务器实例 → "远程连接" / "VNC 控制台"
# 3. 通过 VNC 登录系统后执行: 

# Ubuntu 救援: 
sudo ufw disable                 # 临时关闭防火墙
sudo ufw allow 22/tcp            # 重新放行 SSH
sudo ufw enable                  # 重新启用

# Rocky/CentOS 救援: 
sudo firewall-cmd --add-service=ssh --permanent
sudo firewall-cmd --reload
```



## 4.5 内核微调: `/etc/sysctl.conf` 防攻击配置

`sysctl` 是 Linux 内核的"调节旋钮", 通过修改配置可以增强服务器安全性。

```bash
# For Ubuntu & Rocky/CentOS(通用配置)
# 编辑文件
sudo vim /etc/sysctl.conf

# 在文件末尾添加以下配置(附带注释说明): 
```

```ini
# ============================================================
# 网络安全加固配置 - 添加到 /etc/sysctl.conf 末尾
# ============================================================

# === 防止 Ping 攻击(ICMP Flood)===
# 将此值设为 1 后, 服务器不再响应 ping 请求
# 适合不需要被探测的生产服务器(改了后你自己 ping 这台机器也 ping 不通)
net.ipv4.icmp_echo_ignore_all = 1

# === 防止 SYN Flood 攻击 ===
# SYN Flood 是最常见的 DDoS 攻击, 攻击者发大量 SYN 请求耗尽服务器资源
# 开启 SYN Cookie: 当连接队列满时, 用数学方法验证客户端合法性
net.ipv4.tcp_syncookies = 1

# === 防止 IP 欺骗(Spoofing)===
# 开启反向路径过滤: 检查数据包的来源是否合理
# 1 = 严格模式(推荐), 2 = 宽松模式
net.ipv4.conf.all.rp_filter = 1
net.ipv4.conf.default.rp_filter = 1

# === 禁止响应广播 ping(Smurf 攻击防护)===
net.ipv4.icmp_echo_ignore_broadcasts = 1

# === 不接受 ICMP 重定向(防中间人攻击)===
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0

# === 不发送 ICMP 重定向 ===
net.ipv4.conf.all.send_redirects = 0
net.ipv4.conf.default.send_redirects = 0

# === 不接受 IP Source Routing(源路由攻击防护)===
net.ipv4.conf.all.accept_source_route = 0
net.ipv4.conf.default.accept_source_route = 0

# === 增大 TCP 连接队列, 提升抗攻击能力 ===
net.core.somaxconn = 65535
net.ipv4.tcp_max_syn_backlog = 8192
```

```bash
# 保存文件后, 执行以下命令使配置立即生效(不需要重启): 
sudo sysctl -p

# 验证配置是否生效(以 SYN Cookie 为例): 
sudo sysctl net.ipv4.tcp_syncookies
# 输出 net.ipv4.tcp_syncookies = 1 表示已生效
```

---



# 5. 故障排查

## 5.1 排查思路图: 由近及远

```
【排查顺序(从近到远, 一步步缩小范围)】

  ┌─────────────────────────────────────────────────────────┐
  │  第一关: 本机网卡是否正常？                                │
  │  命令: ip addr show                                      │
  │  检查: 网卡是否 UP？IP 是否正确？                          │
  └─────────────────────────┬───────────────────────────────┘
                             │ 网卡正常 ↓
  ┌─────────────────────────▼───────────────────────────────┐
  │  第二关: 能否 ping 通网关(路由器)？                       │
  │  命令: ping 192.168.1.1(换成你的实际网关)                │
  │  能 ping 通 → 本机网络配置正常                             │
  │  ping 不通 → 检查网线/网关地址/子网掩码                    │
  └─────────────────────────┬───────────────────────────────┘
                             │ 网关可达 ↓
  ┌─────────────────────────▼───────────────────────────────┐
  │  第三关: 能否 ping 通外网 IP？                             │
  │  命令: ping 8.8.8.8                                      │
  │  能 ping 通 → 网络出口正常, 问题在 DNS                     │
  │  ping 不通 → 检查路由/防火墙规则                           │
  └─────────────────────────┬───────────────────────────────┘
                             │ 外网 IP 可达 ↓
  ┌─────────────────────────▼───────────────────────────────┐
  │  第四关: DNS 是否正常？                                    │
  │  命令: nslookup www.baidu.com                            │
  │  能解析 → DNS 正常, 检查具体服务                           │
  │  解析失败 → 检查 /etc/resolv.conf 里的 DNS 配置            │
  └─────────────────────────────────────────────────────────┘
```



## 5.2 `ping` - 测试基本连通性

```bash
# 基本用法
ping 192.168.1.1               # ping 网关
ping 8.8.8.8                   # ping 外网 IP
ping www.baidu.com             # ping 域名(同时测试 DNS)

# 常用参数
ping -c 4 8.8.8.8              # 只 ping 4 次就停止(默认无限 ping)
ping -i 0.2 8.8.8.8            # 每 0.2 秒发一次(默认 1 秒)
ping -s 1400 8.8.8.8           # 发送 1400 字节的大包(测试 MTU 问题)
ping -W 1 8.8.8.8              # 每次等待超时时间为 1 秒

# 读懂 ping 输出: 
# 64 bytes from 8.8.8.8: icmp_seq=1 ttl=117 time=25.3 ms
#                                          │           │
#                                          │           └─ 往返时延(越小越好)
#                                          └─ TTL(生存时间): 数据包最多经过多少个路由器
#                                             TTL 大概能反映距离: 117 ≈ 还有很多跳
# 
# 丢包率(packet loss): 
#   0% 丢包 = 网络稳定
#   >5% 丢包 = 网络质量差
#   100% 丢包 = 完全不通(或对方禁 ping)
```



## 5.3 `mtr` - 比 traceroute 更强大的路由追踪

> **名词解释**: `mtr`(My Traceroute)结合了 ping 和 traceroute 的功能, 实时显示数据包经过每一个路由器节点的延迟和丢包情况。

```bash
# 安装 mtr
sudo apt install mtr -y         # Ubuntu
sudo dnf install mtr -y         # Rocky/CentOS

# 基本用法
mtr 8.8.8.8                    # 实时追踪到 8.8.8.8 的路径(按 q 退出)
mtr --report 8.8.8.8           # 运行 10 次后输出报告(适合截图给运维看)
mtr --report --report-cycles 20 8.8.8.8  # 运行 20 次再出报告

# 读懂 mtr 输出: 
# HOST                  Loss%   Snt   Last   Avg  Best  Wrst StDev
# 1. 192.168.1.1         0.0%    10    1.2   1.3   1.1   1.8   0.2
# 2. 10.0.0.1            0.0%    10    5.4   5.6   5.2   6.1   0.3
# 3. ???                 100.0%  10    ---   ---   ---   ---   ---  ← 中间节点禁 ping(正常)
# 4. 8.8.8.8             0.0%    10   25.3  25.1  24.9  25.7   0.2
#
# 关键指标: 
#   Loss% = 该节点的丢包率
#   Avg   = 平均延迟(ms)
#   StDev = 延迟抖动(越小越稳定)
#
# 诊断技巧: 
#   某一跳开始 Loss% 升高, 之后又正常 → 该节点禁 ping, 不是真正丢包
#   某一跳开始 Loss% 升高, 之后持续高 → 该节点之后的路径有问题
#   延迟突然大幅升高的那一跳 → 网络瓶颈所在
```



## 5.4 `nslookup` - DNS 查询调试

```bash
# 基本用法
nslookup www.baidu.com          # 查询域名对应的 IP
nslookup www.baidu.com 8.8.8.8 # 指定用 8.8.8.8 这个 DNS 服务器查询

# 读懂输出: 
# Server:    127.0.0.53         ← 你正在使用的 DNS 服务器(本机缓存)
# Address:   127.0.0.53#53      ← DNS 服务器的 IP:端口
#
# Non-authoritative answer:     ← 这是缓存结果, 不是权威 DNS 的直接答复(正常)
# Name:   www.baidu.com
# Address: 220.181.38.148       ← 解析到的 IP 地址(可能有多个, 表示负载均衡)

# 常用诊断场景: 
# 场景1: 怀疑 DNS 被污染(解析到错误 IP)
nslookup www.google.com 8.8.8.8       # 用谷歌 DNS 解析
nslookup www.google.com 114.114.114.114  # 用国内 DNS 解析
# 如果两个结果不一样, 很可能有 DNS 污染

# 场景2: 查询域名的邮件服务器(MX记录)
nslookup -type=MX gmail.com

# 场景3: 反向解析(IP → 域名)
nslookup 8.8.8.8

# 更强大的替代工具 dig(推荐): 
dig www.baidu.com                      # 基本查询
dig @8.8.8.8 www.baidu.com            # 指定 DNS 服务器
dig www.baidu.com +short               # 只输出 IP 地址(简洁版)
```

---

# 6. 速查表

## 6.1 查看信息类

| 命令 | 一句话说明 |
|---|---|
| `ip addr show` | 查看所有网卡的 IP 地址 |
| `ip addr show ens33` | 只看 ens33 这块网卡 |
| `ip link show` | 查看网卡状态(只看二层, 不含IP) |
| `ip route show` | 查看路由表(数据包怎么走) |
| `ip neigh show` | 查看 ARP 缓存表(邻居 IP → MAC 对应关系) |
| `ss -ntulp` | 查看所有监听中的端口和对应进程 |
| `ss -ntp` | 查看所有已建立的 TCP 连接 |
| `ss -s` | 显示连接统计摘要 |
| `cat /etc/resolv.conf` | 查看当前 DNS 配置 |
| `nmcli connection show` | 查看所有网络连接配置(Rocky/CentOS) |
| `nmcli device status` | 查看网卡设备状态(Rocky/CentOS) |



## 6.2 配置操作类

| 命令 | 一句话说明 |
|---|---|
| `sudo netplan apply` | 应用 Netplan 配置(Ubuntu) |
| `sudo netplan try` | 试用 Netplan 配置, 120秒内自动回滚(Ubuntu, 更安全) |
| `sudo nmcli connection reload` | 重载所有网络配置文件(Rocky/CentOS) |
| `sudo nmcli connection up ens33` | 激活 ens33 网络连接(Rocky/CentOS) |
| `sudo nmcli connection down ens33` | 停用 ens33 网络连接(Rocky/CentOS) |
| `ip link set ens33 up` | 启用网卡(临时, 重启失效) |
| `ip link set ens33 down` | 禁用网卡(临时, 重启失效) |
| `sudo ip addr add 192.168.1.200/24 dev ens33` | 临时添加 IP 地址(重启失效) |
| `sudo sysctl -p` | 重新加载 sysctl.conf 内核参数 |



## 6.3 防火墙类(Ubuntu ufw)

| 命令 | 一句话说明 |
|---|---|
| `sudo ufw status verbose` | 查看防火墙状态和所有规则 |
| `sudo ufw enable` | 启用防火墙 |
| `sudo ufw disable` | 禁用防火墙 |
| `sudo ufw allow ssh` | 放行 SSH(22端口), 救命第一步 |
| `sudo ufw allow 80/tcp` | 放行 HTTP |
| `sudo ufw allow 443/tcp` | 放行 HTTPS |
| `sudo ufw delete allow 80/tcp` | 删除 80 端口的放行规则 |
| `sudo ufw allow from 1.2.3.4` | 只允许来自 1.2.3.4 的所有流量 |



## 6.4 防火墙类(Rocky/CentOS firewalld)

| 命令 | 一句话说明 |
|---|---|
| `sudo firewall-cmd --list-all` | 查看当前防火墙所有规则 |
| `sudo firewall-cmd --permanent --add-service=ssh` | 永久放行 SSH |
| `sudo firewall-cmd --permanent --add-service=http` | 永久放行 HTTP |
| `sudo firewall-cmd --permanent --add-port=8080/tcp` | 永久放行 8080 端口 |
| `sudo firewall-cmd --permanent --remove-service=http` | 永久删除 HTTP 放行 |
| `sudo firewall-cmd --reload` | 重载防火墙规则(使 --permanent 生效) |



## 6.5 网络诊断类

| 命令 | 一句话说明 |
|---|---|
| `ping -c 4 8.8.8.8` | 测试与 8.8.8.8 的连通性, 发4次 |
| `ping -c 4 192.168.1.1` | 测试与网关的连通性 |
| `mtr --report 8.8.8.8` | 路由追踪+丢包分析, 生成报告 |
| `nslookup www.baidu.com` | 查询域名对应的 IP |
| `nslookup www.baidu.com 8.8.8.8` | 用指定 DNS 服务器查询域名 |
| `dig www.baidu.com +short` | 简洁版 DNS 查询(只返回 IP) |
| `curl -I https://www.baidu.com` | 测试 HTTP/HTTPS 是否能访问, 显示响应头 |
| `traceroute 8.8.8.8` | 追踪路由路径(需要安装 traceroute) |



## 6.6 重要文件路径速查

| 文件/目录 | 发行版 | 说明 |
|---|---|---|
| `/etc/netplan/*.yaml` | Ubuntu | Netplan 网络配置目录 |
| `/etc/sysconfig/network-scripts/ifcfg-*` | Rocky/CentOS | 网络接口配置文件 |
| `/etc/resolv.conf` | 通用 | DNS 服务器配置(通常自动生成, 不要手动改) |
| `/etc/hosts` | 通用 | 本地域名解析(优先于 DNS) |
| `/etc/sysctl.conf` | 通用 | 内核参数配置 |
| `/etc/hostname` | 通用 | 服务器主机名 |
| `/var/log/syslog` | Ubuntu | 系统日志(含网络相关日志) |
| `/var/log/messages` | Rocky/CentOS | 系统日志 |

