# Linux GPG 工业级实战全手册

> 版本：v1.0 | 作者：资深 Linux 系统架构师与网络安全专家 | 适用环境：Linux (Debian/Ubuntu/RHEL/Arch)

---

## 目录

1. [探索、求助与版本管理（入门基石）](#1-探索求助与版本管理入门基石)
2. [基础入门：密钥增删改查（核心操作篇）](#2-基础入门密钥增删改查核心操作篇)
3. [底层原理与现代算法（理论深度篇）](#3-底层原理与现代算法理论深度篇)
4. [Linux 环境加固与配置（系统工程篇）](#4-linux-环境加固与配置系统工程篇)
5. [工业级管理：主密钥与子密钥架构（安全专家篇）](#5-工业级管理主密钥与子密钥架构安全专家篇)
6. [全场景应用实战（生产应用篇）](#6-全场景应用实战生产应用篇)

---

## 1. 探索、求助与版本管理（入门基石）

### 1.1 内置帮助系统

GPG 提供多层次的帮助体系，掌握这些工具可以让你在无网络环境下自给自足。

#### 快速概览帮助

```bash
gpg --help
# 输出所有顶层命令和常用选项的摘要
# 适合快速查阅某个标志的基本用途
```

```bash
gpg --help 2>&1 | less
# 将帮助内容通过管道传给 less 进行分页阅读
# 按 / 可以在 less 中搜索关键词，按 q 退出
```

#### 针对特定子命令获取即时帮助

GPG 的部分子命令（尤其是交互式编辑模式）支持独立的帮助入口：

```bash
gpg --edit-key --help
# 显示 --edit-key 交互模式的专属帮助
# 该模式下可执行：sign, trust, expire, revuid, addkey 等操作
```

```bash
gpg --card-edit --help
# 显示智能卡编辑模式的帮助
# 用于操作 YubiKey 等硬件安全密钥
```

```bash
gpg --export --help
# 查看导出操作的所有可用选项
```

[最佳实践] 进入 `--edit-key` 交互模式后，直接输入 `help` 并回车，可获得该模式下所有可用子命令的列表，这是最快的参考方式：

```bash
gpg --edit-key your@email.com
# 进入交互模式后执行：
# gpg> help
# 将列出 sign, lsign, trust, expire, addkey, delkey 等所有可用命令
```

---

### 1.2 手册阅读指南

`man gpg` 是最权威的参考文档，但其体量庞大，掌握定向阅读技巧至关重要。

```bash
man gpg
# 打开 GPG 完整手册页
# 按 / 进入搜索模式，按 n 跳转到下一个匹配项
# 按 N 跳转到上一个匹配项，按 q 退出
```

#### 关键章节速查

| 章节名称 | 内容描述 | 快速跳转方式 |
|---|---|---|
| NAME | 命令名称与一句话描述 | 文档开头 |
| SYNOPSIS | 命令语法格式总览 | /^SYNOPSIS |
| DESCRIPTION | 功能概述与工作原理 | /^DESCRIPTION |
| COMMANDS | 所有主命令详细说明 | /^COMMANDS |
| OPTIONS | 所有选项的完整说明（最重要） | /^OPTIONS |
| EXAMPLES | 实用示例（入门必读） | /^EXAMPLES |
| FILES | 配置文件和密钥环的路径说明 | /^FILES |
| BUGS | 已知问题与限制 | /^BUGS |

```bash
man gpg | grep -n "EXAMPLES" | head -5
# 快速定位 EXAMPLES 章节所在行号
# -n 显示行号，head -5 取前5个匹配项
```

```bash
# 直接跳转到 OPTIONS 章节阅读特定选项
man gpg | grep -A 10 "\-\-armor"
# -A 10 表示显示匹配行之后的 10 行内容
# 用于快速查阅 --armor 选项的完整说明
```

[最佳实践] 对于 GPG2（现代 Linux 默认版本），还应同时阅读 `gpgv(1)` 和 `gpg-agent(1)` 的手册页，因为验签和代理功能已拆分到独立命令：

```bash
man gpgv          # 专门用于签名验证的轻量工具手册
man gpg-agent     # 密钥代理守护进程的完整配置手册
man gpg-connect-agent  # 与 gpg-agent 交互的命令行工具手册
```

---

### 1.3 版本与算法查询

在部署 GPG 方案之前，必须确认当前环境支持所需的算法，尤其是现代 ECC 算法。

```bash
gpg --version
# 输出 GPG 版本号、编译选项、以及支持的算法列表
# 这是兼容性检查的第一步
```

典型输出如下（以 GnuPG 2.2.x / 2.4.x 为例）：

```
gpg (GnuPG) 2.4.3
libgcrypt 1.10.2
Copyright (C) 2023 g10 Code GmbH
...
Pubkey: RSA, ELG, DSA, ECDH, ECDSA, EDDSА       <-- 公钥算法
Cipher: IDEA, 3DES, CAST5, BLOWFISH, AES, AES192, AES256, TWOFISH, CAMELLIA128, CAMELLIA192, CAMELLIA256
Hash:   SHA1, RIPEMD160, SHA256, SHA384, SHA512, SHA224
Compression: Uncompressed, ZIP, ZLIB, BZIP2
```

#### 解读算法列表

```
Pubkey 行说明：
  RSA      -- 经典非对称算法，支持 1024-4096 位（1024位已不安全，应使用4096）
  ELG      -- ElGamal，仅用于加密（旧算法，不推荐新用）
  DSA      -- 数字签名算法（旧版，已不推荐）
  ECDH     -- 基于椭圆曲线的密钥交换算法（用于加密子密钥）
  ECDSA    -- 椭圆曲线数字签名（NIST 曲线，如 P-256）
  EDDSA    -- Edwards 曲线数字签名，包含 Ed25519（最推荐的现代签名算法）
```

#### 确认 ECC 算法支持

```bash
gpg --version | grep -i "Pubkey"
# 在输出的 Pubkey 行中查找 ECDH 和 EDDSA
# 若两者均存在，则当前环境完整支持 ECC 算法体系
```

```bash
gpg --version | grep -E "(ECDH|ECDSA|EDDSA|Ed25519)"
# 更精确地过滤 ECC 相关算法关键词
# 若无任何输出，说明此 GPG 编译版本不支持 ECC（极罕见，通常见于嵌入式系统）
```

[避坑指南] GnuPG 版本低于 2.1.0 时不支持 ECC。在 CentOS 7 等老旧系统上，默认安装的可能是 GnuPG 1.x，此时必须通过以下方式确认：

```bash
gpg --version | head -1
# 输出第一行包含版本号
# 若显示 "gpg (GnuPG) 1.x.x"，则需要手动安装 GnuPG2

which gpg2
# 部分 Linux 发行版同时安装了 gpg（1.x）和 gpg2（2.x）
# 应优先使用 gpg2 命令，或将 gpg 链接指向 gpg2
```

---

## 2. 基础入门：密钥增删改查（核心操作篇）

### 2.1 密钥生成

#### 快捷生成（适合日常使用）

```bash
gpg --gen-key
# 快捷生成向导，仅询问姓名和邮件地址
# 算法和密钥大小使用默认值（GnuPG 2.2+ 默认为 RSA 3072 位）
# 有效期默认为永不过期（不推荐，生产环境应设置过期时间）
```

交互过程示例：
```
Real name: Zhang San          <-- 输入你的姓名（英文或中文均可）
Email address: zs@example.com <-- 输入邮件地址（必填）
You selected this USER-ID:
    "Zhang San <zs@example.com>"

Change (N)ame, (E)mail, or (O)kay/(Q)uit? O   <-- 确认后按 O 回车
```

#### 专业级完整生成（生产环境推荐）

```bash
gpg --full-gen-key
# 完整生成向导，提供对算法、密钥大小、有效期的完全控制
# 适合需要精确配置安全参数的场景
```

完整交互流程与推荐选项：

```
Please select what kind of key you want:
   (1) RSA and RSA
   (2) DSA and Elgamal
   (3) DSA (sign only)
   (4) RSA (sign only)
   (9) ECC (sign and encrypt) *default*
  (10) ECC (sign only)
  (14) Existing key from card
Your selection? 9
# 选择 9（ECC），生成基于椭圆曲线的密钥对（推荐）

Please select which elliptic curve you want:
   (1) Curve 25519 *default*
   (4) NIST P-384
   (6) Brainpool P-256
Your selection? 1
# 选择 1（Curve 25519），即 Ed25519/X25519 算法组合（最推荐）

Please specify how long the key should be valid.
         0 = key does not expire
      <n>  = key expires in n days
      <n>w = key expires in n weeks
      <n>m = key expires in n months
      <n>y = key expires in n years
Key is valid for? 2y
# 输入 2y（2年），生产环境强烈建议设置有效期

Key expires at Sat 01 Apr 2028 ...
Is this correct? (y/N) y
# 确认有效期

Real name: Zhang San
Email address: zs@example.com
Comment:                          <-- Comment 可留空，或填写用途说明如 "Work Key"
You selected this USER-ID:
    "Zhang San <zs@example.com>"

Change (N)ame, (C)omment, (E)mail or (O)kay/(Q)uit? O
# 确认 User ID 信息

Enter passphrase: ****
# 输入强密码保护私钥（至少20字符，混合大小写、数字、符号）
```

[最佳实践] 在生产环境中，强烈推荐使用 `--full-gen-key` 并按以下参数组合：
- 算法：ECC / Curve 25519
- 有效期：1-2 年（过期可续期，不会丢失已加密数据）
- Passphrase：使用密码管理器生成的高熵随机密码

---

### 2.2 密钥查看

#### 列出公钥

```bash
gpg --list-keys
# 列出公钥环中所有公钥（简短格式）
# 等价于 gpg -k

gpg -k
# --list-keys 的简写形式

gpg -k zs@example.com
# 按邮件地址过滤，只显示匹配的公钥
# 也可以按姓名、Key ID 或指纹过滤

gpg -k --keyid-format LONG
# 显示完整的64位 Key ID（默认只显示32位短 ID）
# 短 Key ID 存在碰撞风险，生产环境应始终使用长 ID 或完整指纹
```

典型输出解读：
```
pub   ed25519 2024-04-01 [SC] [expires: 2026-04-01]
      A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0  <-- 40字节完整指纹（160位）
uid           [ultimate] Zhang San <zs@example.com>
sub   cv25519 2024-04-01 [E] [expires: 2026-04-01]

# pub  -- 主公钥行
# ed25519 -- 算法类型
# [SC] -- 该密钥具备 Sign（签名）和 Certify（认证）能力
# uid  -- 用户标识信息
# [ultimate] -- 信任等级（本人密钥自动设为 ultimate）
# sub  -- 子密钥行
# cv25519 -- 加密算法（Curve25519 的 ECDH 变体）
# [E] -- 该子密钥仅用于 Encrypt（加密）
```

#### 列出私钥

```bash
gpg --list-secret-keys
# 列出私钥环中所有私钥
# 等价于 gpg -K

gpg -K --keyid-format LONG
# 以长格式显示私钥的 Key ID

gpg -K zs@example.com
# 按邮件地址过滤私钥
```

[避坑指南] 在子密钥架构中，`-K` 的输出中可能出现 `sec#` 而非 `sec`，其中 `#` 表示主私钥不在本机（已移除），只有子密钥存根（stub）存在。这是工业级安全实践的正常状态：

```
sec#  ed25519 2024-04-01 [C]   <-- # 号表示主私钥已从此机器移除（已离线保存）
      A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0
uid           [ultimate] Zhang San <zs@example.com>
ssb   ed25519 2024-04-01 [S]   <-- 签名子密钥（存在于本机）
ssb   cv25519 2024-04-01 [E]   <-- 加密子密钥（存在于本机）
```

#### 显示指纹

```bash
gpg --fingerprint zs@example.com
# 显示完整的40字节指纹（推荐格式）
# 指纹是密钥的唯一标识符，用于安全地确认密钥身份

gpg --fingerprint --fingerprint zs@example.com
# 使用两次 --fingerprint 标志
# 同时显示主密钥和所有子密钥的完整指纹
```

指纹输出示例：
```
pub   ed25519 2024-04-01 [SC]
      A1B2 C3D4 E5F6 A7B8 C9D0  E1F2 A3B4 C5D6 E7F8 A9B0
uid           [ultimate] Zhang San <zs@example.com>
sub   cv25519 2024-04-01 [E]

# 指纹以4字节一组的形式显示，共10组，便于人工核对
# 验证密钥时，应通过安全的带外渠道（如电话、面对面）核对指纹
```

---

### 2.3 基础维护

#### 修改 Passphrase

[危险] 修改 Passphrase 会直接修改本地私钥文件，操作前请确保有完整备份。

```bash
gpg --passwd zs@example.com
# 启动修改 Passphrase 的向导
# 依次要求：输入旧密码 -> 输入新密码 -> 确认新密码
# 操作完成后私钥文件会立即以新密码重新加密
```

或者通过 `--edit-key` 交互模式：

```bash
gpg --edit-key zs@example.com
# 进入编辑模式

# gpg> passwd
# 输入 passwd 命令修改密码

# gpg> save
# 保存更改并退出
```

[最佳实践] 在以下情况下必须立即更换 Passphrase：
- 怀疑密码泄露
- 更换密码管理器
- 人员离职后密钥需继续使用（应生成新密钥，不应复用）

#### 修改过期时间

密钥过期并不意味着密钥失效或数据无法解密。更新过期时间是密钥生命周期管理的常规操作：

```bash
gpg --edit-key zs@example.com
# 进入密钥编辑模式
```

```
# 在交互模式中执行以下操作：

gpg> expire
# 修改主密钥的过期时间
# 系统将显示当前过期时间并提示输入新的时间值

Changing expiration time for the primary key.
Key is valid for? (0) 2y
# 输入 2y 将过期时间延长为当前时间起 2 年

Is this correct? (y/N) y

# 若需要修改子密钥的过期时间，先选中子密钥：
gpg> key 1
# 选中第一个子密钥（key 1 表示第一个子密钥，默认未选中任何子密钥）
# 被选中的子密钥前会出现 * 号标记

gpg> expire
# 现在修改的是已选中子密钥的过期时间

gpg> key 1
# 再次执行取消选中（第二次执行会反选）

gpg> save
# 保存所有更改，退出编辑模式
```

[最佳实践] 将过期时间更新后的公钥重新发布到 Keyserver 或通知相关人员，以确保他人使用你的最新公钥。

---

### 2.4 安全删除

[危险] 删除操作不可逆。在执行删除之前，必须确认：
1. 你确实不再需要此密钥解密任何数据
2. 已保存撤销证书（如需公告此密钥已作废）
3. 已做好完整备份（如需在其他机器上继续使用）

#### 正确的删除顺序：必须先删私钥，再删公钥

[避坑指南] 若先删除公钥，GPG 将无法再正确删除私钥（因为 GPG 需要公钥信息来定位私钥记录）。正确顺序如下：

```bash
# 第一步：删除私钥
gpg --delete-secret-key zs@example.com
# 系统会要求多次确认，防止误操作
# 输出：
# Delete this key from the keyring? (y/N) y
# This is a secret key! - really delete? (y/N) y
```

```bash
# 第二步：删除公钥
gpg --delete-key zs@example.com
# 确认删除公钥
# 输出：
# Delete this key from the keyring? (y/N) y
```

```bash
# 一步删除公私钥（不推荐，风险较高）
gpg --delete-secret-and-public-key zs@example.com
# 同时删除私钥和公钥，需要两次确认
# 仅在测试环境或确认无需备份时使用
```

```bash
# 验证删除结果
gpg -K zs@example.com
# 若输出为空，私钥已成功删除

gpg -k zs@example.com
# 若输出为空，公钥已成功删除
```

---

## 3. 底层原理与现代算法（理论深度篇）

### 3.1 加解密逻辑流

#### 非对称加密体系的核心设计

非对称加密基于这样一个数学事实：某些操作在一个方向上极易计算，反向几乎不可能在有效时间内完成（称为"单向陷门函数"）。

**密钥对的角色分工：**

```
+------------------+     +------------------+
|    公钥（Public） |     |   私钥（Private）  |
|                  |     |                  |
|  可公开分发       |     |  绝密保管         |
|  加密数据         |     |  解密数据         |
|  验证签名         |     |  生成签名         |
+------------------+     +------------------+
```

#### 场景一：加密与解密流程

```
发送方（Alice）                          接收方（Bob）
     |                                       |
     | 1. 获取 Bob 的公钥                     | 持有自己的私钥
     |                                       |
     | 2. 使用 Bob 的公钥加密消息              |
     |    明文 + Bob的公钥 -> 密文             |
     |                                       |
     |-------- 通过不安全信道传输密文 -------->|
     |                                       |
     |                                       | 3. 使用自己的私钥解密
     |                                       |    密文 + Bob的私钥 -> 明文
     |                                       |
     |                               只有持有私钥的 Bob 能解密

数学关系：
  加密：C = Encrypt(M, PubKey_Bob)
  解密：M = Decrypt(C, PrivKey_Bob)
  其中：只有当 PubKey_Bob 和 PrivKey_Bob 配对时，等式才成立
```

**GPG 实际加密命令对照：**

```bash
# 加密（使用接收者公钥）
gpg --encrypt \          # 执行加密操作
    --recipient zs@example.com \   # --recipient 或 -r：指定接收者（其公钥用于加密）
    --armor \            # 输出 ASCII 格式（便于邮件传输）
    plaintext.txt
# 生成 plaintext.txt.asc（加密后的密文文件）
# 只有 zs@example.com 持有的私钥才能解密此文件

# 解密（使用自己的私钥）
gpg --decrypt \          # 执行解密操作
    --output plaintext.txt \  # 指定解密后的输出文件名
    plaintext.txt.asc
# GPG 自动使用密钥环中匹配的私钥进行解密
# 会提示输入私钥的 Passphrase
```

#### 场景二：签名与验签流程

```
签名方（Alice）                           验证方（任何人）
     |                                        |
     | 持有自己的私钥                          | 持有 Alice 的公钥（公开）
     |                                        |
     | 1. 计算文件的哈希值（摘要）               |
     |    文件内容 -> SHA-256 哈希              |
     |                                        |
     | 2. 用私钥对哈希值加密生成签名              |
     |    哈希 + Alice的私钥 -> 签名数据         |
     |                                        |
     |------- 分发：文件 + 签名文件 ---------->|
     |                                        |
     |                                        | 3. 用 Alice 的公钥解密签名
     |                                        |    得到原始哈希值
     |                                        |
     |                                        | 4. 独立计算收到文件的哈希值
     |                                        |
     |                                        | 5. 对比两个哈希值
     |                                        |    相同 -> 签名有效（文件未被篡改）
     |                                        |    不同 -> 签名无效（文件已被篡改）

数学关系：
  签名：S = Sign(Hash(M), PrivKey_Alice)
  验签：Hash(M) == Verify(S, PubKey_Alice)  -> 签名有效
  
  核心保证：
  - 完整性：任何对文件的修改都会导致哈希值变化，从而使签名失效
  - 不可否认性：只有持有私钥的人才能生成有效签名
```

**GPG 实际签名命令对照：**

```bash
# 生成分离签名（推荐，不修改原文件）
gpg --detach-sign \      # 生成分离签名文件（不将签名嵌入原文件）
    --armor \            # ASCII 格式输出，生成 .asc 文件
    document.pdf
# 生成 document.pdf.asc 签名文件，可与原文件一起分发

# 验证签名
gpg --verify \           # 执行验证操作
    document.pdf.asc \   # 签名文件
    document.pdf         # 原始文件
# GPG 自动查找签名者的公钥并验证
# 输出 "Good signature" 表示验证通过
```

---

### 3.2 现代算法深度对比：Ed25519 vs RSA 4096

#### RSA 4096 的工作原理

RSA 基于"大整数质因数分解难题"：将两个巨大的质数相乘极易，但将乘积反向分解为质因数极难。

```
安全参数：
  私钥 = (p, q)  -- 两个各约2048位的大质数（秘密）
  公钥 = (n, e)  -- n=p*q（公开），e 为公开指数
  
  加密：C = M^e mod n
  解密：M = C^d mod n  （其中 d 由 p,q 计算得出）
  
  安全假设：已知 n 无法在多项式时间内分解出 p 和 q
```

#### Ed25519 的工作原理

Ed25519 基于"椭圆曲线离散对数难题"：在特定椭圆曲线上，已知基点 G 和点 kG，无法在有效时间内求出 k。

```
安全参数（Curve 25519）：
  曲线方程：-x² + y² = 1 - (121665/121666)x²y²
  私钥 k = 256位随机数
  公钥 K = k * G（椭圆曲线上的点乘运算）
  
  签名过程：
  1. 生成确定性随机数 r = Hash(PrivKey || Message)
  2. 计算 R = r * G
  3. 计算 s = (r + Hash(R || PubKey || Message) * k) mod l
  签名 = (R, s)
  
  安全假设：已知 G 和 K=k*G，无法在多项式时间内求出 k
```

#### 综合对比分析

| 维度 | RSA 4096 | Ed25519 |
|---|---|---|
| 算法基础 | 整数质因数分解 | 椭圆曲线离散对数 |
| 私钥大小 | 约 3232 字节 | 32 字节 |
| 公钥大小 | 约 550 字节 | 32 字节 |
| 签名大小 | 512 字节 | 64 字节 |
| 签名速度 | 慢（复杂模幂运算） | 极快（约 RSA 的 20-100 倍） |
| 验签速度 | 相对快 | 极快 |
| 密钥生成 | 慢（需要大质数筛选） | 极快（毫秒级） |
| 安全级别 | 约 140 位安全强度 | 约 128 位安全强度 |
| 量子抵抗 | 不抵抗（Shor算法可破解） | 不抵抗（Shor算法可破解） |
| 随机数依赖 | 高（随机数质量影响安全性） | 低（签名使用确定性随机数） |
| 侧信道攻击 | 存在风险 | 抵抗力更强 |
| 标准兼容性 | 极广（几乎所有系统支持） | 良好（现代系统均支持） |

#### 为什么在 Linux 环境下推荐 Ed25519

**1. 抗攻击性更优**

```
RSA 的弱点：
  - 随机数质量问题可能导致私钥泄露
    （历史上曾发现大量 RSA 密钥因随机数缺陷被破解）
  - 侧信道攻击（timing attack）更容易针对 RSA 实施
  
Ed25519 的优势：
  - 签名使用确定性随机数（由私钥和消息哈希推导），
    彻底消除了随机数质量对签名安全性的影响
  - 常数时间实现，天然防止 timing attack
  - Curve 25519 的设计本身规避了多类已知的椭圆曲线攻击
```

**2. 计算开销大幅降低**

```
实测对比（典型 x86 服务器，单核）：
  
  RSA 4096 签名速度：    约  300 次/秒
  Ed25519 签名速度：     约 9000 次/秒  (快 30 倍)
  
  RSA 4096 密钥生成：    约  2-5 秒
  Ed25519 密钥生成：     约  0.1 毫秒  (快 10000 倍)
  
  在 CI/CD 自动化、Git 签名等高频场景下，
  Ed25519 的性能优势尤为显著
```

**3. 密钥尺寸的实践价值**

```
密钥尺寸对比的实际影响：
  
  RSA 4096：
  - 公钥约 550 字节，在系统日志、配置文件中显得臃肿
  - ~/.ssh/authorized_keys 中每行更长
  - 网络传输（Keyserver 查询、签名验证）开销更大
  
  Ed25519：
  - 公钥仅 32 字节（base64 编码后约 68 字符）
  - 便于人工核对和备份
  - SSH 公钥极短：ssh-ed25519 AAAAC3NzaC1lZDI1NTE5...（仅一行）
```

[最佳实践] 在 2024 年及以后的新部署中，无特殊兼容性要求的情况下，始终选择 Ed25519 作为签名算法，X25519（cv25519）作为加密算法。只有在需要与 GPG 1.x 或不支持 ECC 的旧系统互操作时，才考虑 RSA 4096。

---

### 3.3 信任模型：Web of Trust 深度解析

GPG 的信任体系基于"去中心化"设计，与 HTTPS 证书的"中心化 CA 体系"形成鲜明对比。

#### Trust（信用）与 Validity（有效性）的本质区别

这是理解 GPG 信任体系最核心、也最容易混淆的概念：

```
+-------------------------------------------+
|  Trust（信用 / ownertrust）                |
|                                           |
|  你对"密钥所有者的认证能力"的信任程度       |
|                                           |
|  本质问题：                               |
|  "我是否相信 Alice，如果她签署了           |
|   某密钥，那个密钥就真的属于声称的那个人？"  |
|                                           |
|  这是一个主观判断，只有你自己能设置         |
|  其他人看不到你的 ownertrust 设置          |
+-------------------------------------------+

+-------------------------------------------+
|  Validity（有效性 / key validity）         |
|                                           |
|  GPG 根据信任网计算出的"密钥确实属于       |
|  声称的 UID 所有者"的置信度               |
|                                           |
|  本质问题：                               |
|  "这个公钥确实属于 Bob <bob@example.com>  |
|   的概率有多大？"                          |
|                                           |
|  这是 GPG 的自动计算结果                  |
|  基于信任链（Trust Path）推导得出          |
+-------------------------------------------+
```

#### 信任等级说明

| 等级 | 代号 | 含义 |
|---|---|---|
| Unknown | -（未知） | 从未设置，默认状态 |
| Undefined | q | 有密钥但信任状态未定义 |
| Never | n | 明确不信任此人的认证能力 |
| Marginal | m | 有限信任（需要 3 个 marginal 签名才能确认一个密钥有效） |
| Full | f | 完全信任此人的认证能力（1 个 full 签名即可确认密钥有效） |
| Ultimate | u | 终极信任（仅用于自己的密钥，GPG 自动设置） |

#### Validity 的计算规则（Web of Trust 算法）

```
你的密钥 (ultimate trust)
     |
     |-- 你直接签署了 Alice 的密钥
     |   Alice 的 ownertrust = full
     |        |
     |        |-- Alice 签署了 Bob 的密钥
     |            Bob 的密钥 Validity = full   [Bob 的密钥被认为有效]
     |
     |-- 你直接签署了 Carol 的密钥
     |   Carol 的 ownertrust = marginal
     |
     |-- 你直接签署了 Dave 的密钥
         Dave 的 ownertrust = marginal
              |
              Carol 和 Dave 都签署了 Eve 的密钥
              Eve 的密钥 Validity = full        [两个 marginal 等于一个 full]

规则总结：
  - 1 个 full trust 的签名 -> 被签密钥 Validity = full
  - 2-3 个 marginal trust 的签名 -> 被签密钥 Validity = full（可配置）
  - 0 个已知信任路径 -> 密钥 Validity = unknown 或 undefined
```

#### 手动设置信任等级

```bash
gpg --edit-key bob@example.com
# 进入 Bob 密钥的编辑模式
```

```
gpg> trust
# 执行 trust 命令设置信任等级

Please decide how far you trust this user to correctly verify other users' keys

  1 = I don't know or won't say          <-- Unknown，不确定
  2 = I do NOT trust                     <-- Never，明确不信任
  3 = I trust marginally                 <-- Marginal，有限信任
  4 = I trust fully                      <-- Full，完全信任
  5 = I trust ultimately                 <-- Ultimate，终极信任（仅用于自己的密钥）
  m = back to the main menu

Your decision? 4
# 输入 4 设置为 Full Trust

gpg> quit
# 退出并保存
```

```bash
# 查看所有密钥的信任状态
gpg --list-keys --with-colons | grep "^pub\|^uid\|^tru"
# --with-colons 以机器可读的冒号分隔格式输出
# 适合脚本解析信任状态

# 更直观的查看方式
gpg --list-keys --with-colons zs@example.com | \
  awk -F: '/^pub/{print "Key:", $5} /^uid/{print "UID:", $10, "Validity:", $2}'
# 提取密钥 ID、UID 和有效性状态
```

[避坑指南] 信任等级（Trust）是本地私密数据，不会随公钥导出分发。当你将密钥导入新机器时，必须重新设置信任等级，否则所有从该密钥推导出的有效性判断都会失效。

---

## 4. Linux 环境加固与配置（系统工程篇）

### 4.1 文件系统权限

GPG 对 `~/.gnupg` 目录的权限极为敏感。权限过于宽松会导致 `gpg-agent` 拒绝启动，或出现安全警告。

#### 标准权限要求

```bash
# 查看当前权限状态
ls -la ~/.gnupg/
ls -la ~/.gnupg/private-keys-v1.d/
```

| 路径 | 类型 | 所需权限 | 含义 |
|---|---|---|---|
| `~/.gnupg/` | 目录 | 700 | 仅所有者可读写执行 |
| `~/.gnupg/pubring.kbx` | 文件 | 600 | 公钥环，仅所有者可读写 |
| `~/.gnupg/trustdb.gpg` | 文件 | 600 | 信任数据库，仅所有者可读写 |
| `~/.gnupg/gpg.conf` | 文件 | 600 | 配置文件，仅所有者可读写 |
| `~/.gnupg/gpg-agent.conf` | 文件 | 600 | 代理配置，仅所有者可读写 |
| `~/.gnupg/private-keys-v1.d/` | 目录 | 700 | 私钥存储目录，严格保护 |
| `~/.gnupg/private-keys-v1.d/*.key` | 文件 | 600 | 私钥文件，最高级别保护 |
| `~/.gnupg/S.gpg-agent` | socket | 自动 | gpg-agent 的 Unix socket |

#### 一键修复权限脚本

```bash
# 修复 .gnupg 目录及所有内部文件的权限
chmod 700 ~/.gnupg
# 设置目录权限为 700（rwx------）

chmod 700 ~/.gnupg/private-keys-v1.d
# 私钥目录同样需要 700 权限

chmod 600 ~/.gnupg/*.conf 2>/dev/null
# 修复所有配置文件权限为 600（rw-------）
# 2>/dev/null 抑制"文件不存在"的错误信息

chmod 600 ~/.gnupg/*.gpg 2>/dev/null
# 修复 .gpg 数据文件权限

chmod 600 ~/.gnupg/*.kbx 2>/dev/null
# 修复密钥环文件权限

find ~/.gnupg/private-keys-v1.d/ -name "*.key" -exec chmod 600 {} \;
# 递归修复所有私钥文件权限
# find + -exec 确保处理所有现有及未来生成的私钥文件

chown -R $(whoami) ~/.gnupg/
# 确保所有文件的所有者是当前用户
# 在从 root 切换到普通用户后尤其重要
```

[危险] 如果 `~/.gnupg` 或其父目录（如 `~`）被其他用户可写，GPG 会拒绝使用该目录，并报告错误 `unsafe permissions on homedir`. 这是 GPG 的安全保护机制。

```bash
# 检查权限问题的诊断命令
gpg --debug-level basic --list-keys 2>&1 | grep -i "unsafe\|permission\|error"
# --debug-level basic 开启基础调试输出
# 可以发现权限相关的错误信息
```

---

### 4.2 配置文件自动化

#### gpg.conf 优化模板

创建 `~/.gnupg/gpg.conf`：

```bash
cat > ~/.gnupg/gpg.conf << 'EOF'
# =============================================================================
# GPG 主配置文件 - 工业级安全配置模板
# 路径: ~/.gnupg/gpg.conf
# 最后更新: 2024
# =============================================================================

# --- 密钥服务器配置 ---

# 指定默认的 Keyserver（密钥服务器）
# keys.openpgp.org 是目前最推荐的选择：
#   1. 支持 HTTPS（防止中间人攻击）
#   2. 验证邮件地址后才公开 UID（隐私保护）
#   3. 支持密钥撤销的及时同步
keyserver hkps://keys.openpgp.org

# 备用 Keyserver（当主 Keyserver 不可用时）
# keyserver hkps://keyserver.ubuntu.com

# --- 密钥获取行为 ---

# 当遇到未知密钥的签名时，自动从 Keyserver 获取对应公钥
# 方便验证来自不同用户的签名
keyserver-options auto-key-retrieve

# 将 Keyserver 的 URL 嵌入导出的公钥中
# 使他人知道从哪里获取你的密钥更新
keyserver-options include-revoked

# 搜索密钥时通过 Keyserver 获取最新版本
# 防止使用已撤销或已过期的旧版公钥
auto-key-locate keyserver

# --- 显示格式配置 ---

# 始终以长格式（64位）显示 Key ID
# 短 Key ID（32位）存在碰撞攻击风险，不应依赖短 ID 来标识密钥
keyid-format LONG

# 列出密钥时同时显示完整指纹
# 指纹是唯一可靠的密钥标识符，便于安全核对
with-fingerprint

# 显示密钥有效期
# 帮助及时发现即将过期的密钥
list-options show-uid-validity
verify-options show-uid-validity

# --- 加密算法偏好 ---

# 设置个人优先使用的对称加密算法列表（从高到低优先级）
# AES256: 美国联邦标准，广泛验证，256位密钥
# AES192/AES128: AES 系列降级备选
personal-cipher-preferences AES256 AES192 AES128

# 设置个人优先使用的哈希算法列表
# SHA512: 目前最安全的 SHA 变体
# SHA384/SHA256: 降级备选（均属 SHA-2 家族，安全可靠）
# 注意：SHA1 不在列表中，因其已被证明不安全
personal-digest-preferences SHA512 SHA384 SHA256

# 设置个人优先使用的压缩算法
# ZLIB: 压缩率高于 ZIP，兼容性好
# ZIP: 传统格式，兼容性最广
# Uncompressed: 某些特殊场景下禁用压缩（防止 CRIME 类攻击）
personal-compress-preferences ZLIB ZIP Uncompressed

# 当加密给没有显式算法偏好的密钥时，使用以下默认算法
# 确保即使目标没有配置偏好，也使用强加密
default-preference-list SHA512 SHA384 SHA256 AES256 AES192 AES128 ZLIB ZIP Uncompressed

# --- 行为控制 ---

# 不在加密文件中包含发送者的 Key ID（增强发送方匿名性）
# 缺点：接收者需要尝试所有私钥解密（通常不影响性能）
# 可选配置，按需启用：
# throw-keyids

# 操作成功时不输出版本信息横幅
# 使输出更简洁，适合脚本环境
no-greeting

# 默认使用 ASCII 装甲格式（便于在纯文本环境中传输密钥和签名）
# armor

# 当生成签名时，同时验证生成的签名是否正确
# 防止因软件缺陷生成无效签名
verify-options show-uid-validity

# 不输出版本注释到 ASCII 装甲头部（减少信息泄露）
no-emit-version

# 不输出 "Comment:" 行到 ASCII 装甲头部
no-comments

# --- 信任模型配置 ---

# 信任模型：pgp（标准 Web of Trust，默认）
# 其他选项：classic（经典模式）、direct（直接信任模式）、tofu（首次使用信任）
trust-model pgp

EOF
chmod 600 ~/.gnupg/gpg.conf
# 设置配置文件为仅所有者可读写
```

#### gpg-agent.conf 优化模板

创建 `~/.gnupg/gpg-agent.conf`：

```bash
cat > ~/.gnupg/gpg-agent.conf << 'EOF'
# =============================================================================
# GPG Agent 配置文件 - 工业级安全配置模板
# 路径: ~/.gnupg/gpg-agent.conf
# gpg-agent 负责：私钥缓存、Passphrase 对话框、SSH 密钥代理
# =============================================================================

# --- Passphrase 缓存策略 ---

# 默认缓存时间（秒）：最后一次使用后多久清除缓存
# 600 秒 = 10 分钟
# 根据安全需求调整：高安全场景建议 300（5分钟）
# 低频操作场景可适当延长至 1800（30分钟）
default-cache-ttl 600

# 最大缓存时间（秒）：Passphrase 被缓存的绝对上限时间
# 即使持续使用，超过此时间也必须重新输入 Passphrase
# 7200 秒 = 2 小时
max-cache-ttl 7200

# SSH 密钥的默认缓存时间（与 enable-ssh-support 配合使用）
default-cache-ttl-ssh 600

# SSH 密钥的最大缓存时间
max-cache-ttl-ssh 7200

# --- PIN Entry（密码输入对话框）配置 ---

# 指定 Passphrase 输入程序
# pinentry-curses: 终端模式，适合 SSH 远程会话和无桌面环境
# pinentry-gtk-2: GTK 图形界面（需要 DISPLAY 环境变量）
# pinentry-qt: Qt 图形界面
# pinentry-gnome3: GNOME 优化版
# 推荐：在服务器上使用 pinentry-curses，桌面环境使用对应图形版本
pinentry-program /usr/bin/pinentry-curses

# --- SSH 代理功能（可选）---

# 启用 gpg-agent 的 SSH 代理模式
# 启用后，gpg-agent 可以替代 ssh-agent 工作
# GPG 认证子密钥（[A] 功能）可用作 SSH 私钥
# 启用后需要将 SSH_AUTH_SOCK 指向 gpg-agent 的 socket
# 详见第6章 SSH 替代配置
enable-ssh-support

# --- 日志配置（可选）---

# 日志文件路径（不设置则输出到 syslog）
# log-file /tmp/gpg-agent.log

# 日志级别：none, basic, advanced, expert, guru
# 生产环境使用 basic，调试时使用 advanced
# log-level basic

# --- 高级安全选项 ---

# 忽略缓存中已有的 Passphrase，每次都要求重新输入
# 最高安全级别，适合高敏感操作（如签署密钥、撤销密钥）
# 通常不启用，按需在命令行中临时使用 --no-symkey-cache
# ignore-cache-for-signing

# 在无法获取 Passphrase 时不降级处理，直接报错
# 防止在无人值守脚本中意外降级到不安全的操作
# no-grab

EOF
chmod 600 ~/.gnupg/gpg-agent.conf
# 设置代理配置文件权限

# 重启 gpg-agent 使配置生效
gpgconf --kill gpg-agent
# 终止当前运行的 gpg-agent 实例

gpg-agent --daemon
# 以守护进程方式重新启动 gpg-agent
# 后续的 GPG 操作会自动连接到此代理

# 或者使用以下命令重载（某些系统支持热重载）
gpgconf --reload gpg-agent
# 尝试热重载配置而不终止代理（不是所有版本都支持）
```

---

### 4.3 熵池优化

在虚拟机、容器或新安装的最小化服务器上生成密钥时，常见的问题是：

```
Not enough random bytes available.
Please do some other work to give the OS a chance to collect more entropy!
```

这是因为系统熵池（`/dev/random` 的可用熵值）不足，导致密钥生成阻塞卡死。

#### 诊断熵池状态

```bash
cat /proc/sys/kernel/random/entropy_avail
# 查看当前可用熵值（以比特为单位）
# 正常值应高于 200，低于 100 时密钥生成可能会阻塞
# 现代内核（5.x+）通常不会出现此问题，因为已改用更好的随机数架构

# 实时监控熵池变化
watch -n 1 cat /proc/sys/kernel/random/entropy_avail
# 每秒刷新一次熵值显示，观察熵池补充速度
```

#### 解决方案一：安装 rng-tools（硬件随机数生成器支持）

```bash
# Debian/Ubuntu 系统
sudo apt-get install -y rng-tools
# 安装随机数生成工具包

sudo systemctl enable rngd
# 设置开机自启动

sudo systemctl start rngd
# 立即启动 rngd 守护进程

# RHEL/CentOS/Rocky Linux 系统
sudo yum install -y rng-tools
sudo systemctl enable rngd
sudo systemctl start rngd

# 验证 rngd 效果
cat /proc/sys/kernel/random/entropy_avail
# 安装 rng-tools 后，熵值应显著上升（通常达到 3000+ 比特）
```

#### 解决方案二：安装 haveged（软件熵增强器）

```bash
# 安装 haveged（推荐用于虚拟机，因为 VM 通常没有真正的硬件随机数设备）
sudo apt-get install -y haveged   # Debian/Ubuntu

sudo yum install -y haveged       # RHEL/CentOS（需要 EPEL 仓库）

sudo systemctl enable haveged
sudo systemctl start haveged
# 启动 haveged 服务，它通过监测 CPU 指令缓存的不确定性来生成熵

# 验证 haveged 运行状态
sudo systemctl status haveged
# 正常运行时应显示 active (running)
```

#### 解决方案三：使用 /dev/urandom（不推荐生产环境）

[避坑指南] GPG 2.1+ 默认已改用 `getrandom()` 系统调用（等价于非阻塞的 `/dev/urandom`），通常不再有阻塞问题。以下方案仅用于 GPG 1.x 的老旧环境：

```bash
# 仅针对 GPG 1.x 的紧急解决方案
# 将 /dev/random 软链接到 /dev/urandom（会降低随机数质量）
# [危险] 此操作会影响整个系统的随机数质量，不推荐在生产服务器上执行
# sudo mv /dev/random /dev/random.bak
# sudo ln -s /dev/urandom /dev/random
```

[最佳实践] 对于运行 Linux 内核 5.6 及以上版本的系统，`/dev/random` 已不再会永久阻塞，上述问题基本不复存在。如使用较新的 Linux 发行版，可忽略此节。

---

## 5. 工业级管理：主密钥与子密钥架构（安全专家篇）

### 5.1 Master/Subkey 架构设计

#### 架构原理

```
工业级 GPG 密钥架构

+=========================================+
|         主密钥（Master Key）              |
|   功能标记: [C] (Certify / 认证)          |
|   算法: Ed25519                          |
|   存储位置: 离线冷备份介质（USB/纸张）     |
|   用途: 签署/撤销子密钥，签署他人公钥      |
+=========================================+
         |              |              |
         v              v              v
+----------------+ +----------------+ +------------------+
| 签名子密钥      | | 加密子密钥      | | 认证子密钥（可选） |
| [S] Sign       | | [E] Encrypt    | | [A] Authenticate  |
| 算法: Ed25519   | | 算法: cv25519   | | 算法: Ed25519     |
| 存储: 日常设备  | | 存储: 日常设备  | | 存储: 日常设备    |
| 用途: 文件/Git  | | 用途: 加密文件  | | 用途: SSH 登录    |
|      消息签名   | |      邮件加密   | |                  |
+----------------+ +----------------+ +------------------+

安全价值：
  - 日常设备上只有子密钥（即使设备被入侵，主密钥安全）
  - 子密钥泄露/到期：从冷存储恢复主密钥，撤销旧子密钥，签发新子密钥
  - 主密钥安全：不需要撤销整个身份，声誉（签名历史）得以保全
```

#### 第一步：创建仅用于认证的主密钥

```bash
gpg --expert --full-gen-key
# --expert 模式：解锁所有算法和功能组合选项
# 在 expert 模式下，可以单独指定密钥的功能位

# 按照以下交互流程操作：
```

```
Please select what kind of key you want:
   (1) RSA and RSA
   (2) DSA and Elgamal
   (3) DSA (sign only)
   (4) RSA (sign only)
   (7) DSA (set your own capabilities)
   (8) RSA (set your own capabilities)
   (9) ECC (sign and encrypt) *default*
  (10) ECC (sign only)
  (11) ECC (set your own capabilities)    <-- 选择 11：ECC，自定义功能
  (13) Existing key
  (14) Existing key from card
Your selection? 11

Possible actions for this ECC key: Sign Certify Authenticate 
Current allowed actions: Sign Certify 
   (S) Toggle the sign capability
   (A) Toggle the authenticate capability
   (Q) Finished

Your selection? S
# 输入 S 取消 Sign 功能
# 主密钥应只有 Certify，不用于日常签名

# 当前允许的功能变为：Certify（仅认证）
Your selection? Q
# 按 Q 完成功能选择

Please select which elliptic curve you want:
   (1) Curve 25519 *default*
Your selection? 1
# 选择 Curve 25519

Key is valid for? 0
# 主密钥设置为永不过期（子密钥有各自的过期时间）
# 主密钥的安全通过离线存储和密码保护来保证，而非过期时间

Is this correct? (y/N) y

Real name: Zhang San
Email address: zs@example.com
Comment: Master Key
You selected this USER-ID:
    "Zhang San (Master Key) <zs@example.com>"

Change (N)ame, (C)omment, (E)mail or (O)kay/(Q)uit? O
# 确认

# 设置强 Passphrase（主密钥的 Passphrase 应是你所有密码中最强的一个）
```

#### 第二步：添加签名子密钥

```bash
gpg --expert --edit-key zs@example.com
# 进入主密钥的编辑模式
```

```
gpg> addkey
# 添加新子密钥

Please select what kind of key you want:
   (3) DSA (sign only)
   (4) RSA (sign only)
   (7) DSA (set your own capabilities)
   (8) RSA (set your own capabilities)
  (10) ECC (sign only)
  (11) ECC (set your own capabilities)
  (12) ECC (encrypt only)
  (13) Existing key
  (14) Existing key from card
Your selection? 10
# 选择 10：ECC（仅签名），生成签名专用子密钥

Please select which elliptic curve you want:
   (1) Curve 25519
Your selection? 1

Key is valid for? 2y
# 子密钥设置 2 年有效期

Is this correct? (y/N) y
Really create? (y/N) y
# 需要输入主密钥的 Passphrase 以授权此操作
```

#### 第三步：添加加密子密钥

```
# 继续在同一 --edit-key 会话中

gpg> addkey
# 继续添加加密子密钥

Your selection? 12
# 选择 12：ECC（仅加密），生成加密专用子密钥
# 加密子密钥使用 X25519 算法（与 Ed25519 配套）

Key is valid for? 2y
Is this correct? (y/N) y
Really create? (y/N) y
```

#### 第四步：添加认证子密钥（SSH 用途）

```
gpg> addkey
# 添加认证子密钥（用于 SSH 登录）

Your selection? 11
# 选择 11：ECC，自定义功能

Possible actions for this ECC key: Sign Certify Authenticate 
Current allowed actions: Sign Certify 

Your selection? S
# 取消 Sign

Your selection? A
# 启用 Authenticate（认证）功能

Your selection? Q
# 确认功能选择（当前：Authenticate 仅认证）

Please select which elliptic curve you want:
   (1) Curve 25519
Your selection? 1

Key is valid for? 2y
Is this correct? (y/N) y
Really create? (y/N) y

gpg> save
# 保存所有更改
```

验证最终密钥结构：

```bash
gpg -K --with-keygrip zs@example.com
# --with-keygrip 显示每个密钥的 Keygrip（内部唯一标识）
# 用于配置 SSH 代理时指定认证子密钥

# 期望输出结构：
# sec   ed25519 2024-04-01 [C]           <-- 主密钥：仅 Certify
#       Keygrip = AAAA1111...
#       A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0
# uid           [ultimate] Zhang San (Master Key) <zs@example.com>
# ssb   ed25519 2024-04-01 [S] [expires: 2026-04-01]  <-- 签名子密钥
#       Keygrip = BBBB2222...
# ssb   cv25519 2024-04-01 [E] [expires: 2026-04-01]  <-- 加密子密钥
#       Keygrip = CCCC3333...
# ssb   ed25519 2024-04-01 [A] [expires: 2026-04-01]  <-- 认证子密钥
#       Keygrip = DDDD4444...
```

---

### 5.2 离线冷备份与主密钥移除

这是整个架构的核心步骤。目标：导出主私钥到安全介质，从日常工作机器上移除主私钥。

#### 导出完整密钥备份

```bash
# 创建安全的备份目录（假设已挂载加密 USB 驱动器到 /mnt/secure_backup）
mkdir -p /mnt/secure_backup/gpg_backup_$(date +%Y%m%d)
# 以日期命名备份目录，方便管理多个备份版本

BACKUP_DIR="/mnt/secure_backup/gpg_backup_$(date +%Y%m%d)"
# 将备份路径存入变量，后续引用更便捷

# 导出主私钥（包含主密钥和所有子密钥的完整私钥）
gpg --armor \                     # ASCII 格式，便于打印和长期保存
    --export-secret-keys \        # 导出私钥（完整版）
    zs@example.com \              # 指定要导出的密钥
    > "$BACKUP_DIR/master_secret_key.asc"
# 此文件包含你的完整密钥，是最高机密，必须加密保存

# 导出公钥
gpg --armor \
    --export \                    # 导出公钥
    zs@example.com \
    > "$BACKUP_DIR/public_key.asc"

# 导出撤销证书（详见 5.3）
gpg --armor \
    --gen-revoke \                # 生成撤销证书
    zs@example.com \
    > "$BACKUP_DIR/revocation_cert.asc"
# 在此步骤中会询问撤销原因，选择 "No reason specified" 即可

# 仅导出子密钥的私钥部分（用于日常设备的秘密存储恢复）
gpg --armor \
    --export-secret-subkeys \     # 仅导出子密钥（不含主私钥）
    zs@example.com \
    > "$BACKUP_DIR/subkeys_only.asc"
# 此文件用于在新机器上恢复子密钥存根

chmod 600 "$BACKUP_DIR"/*.asc
# 设置所有备份文件为严格权限

ls -la "$BACKUP_DIR"/
# 确认所有文件已正确创建和设置权限
```

#### 从日常机器移除主私钥

[危险] 执行此操作前，请再次确认：
1. 备份文件已成功导出并验证
2. 备份介质已安全保存在离线位置
3. 子密钥仍然存在（确认 `ssb` 记录）

```bash
# 查找主密钥的完整指纹（用于精确删除）
gpg --list-secret-keys --keyid-format LONG zs@example.com
# 记录输出中 sec 行的完整指纹（40字节十六进制字符串）
# 例如：A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0

# 删除主私钥（使用完整指纹 + ! 符号精确指定主密钥）
gpg --delete-secret-key "A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0!"
# ! 号表示精确匹配此密钥，不删除子密钥
# 在确认提示中输入 y 确认删除

# 注意：此命令会删除整个主私钥，包括其对应子密钥的主私钥部分
# 然后需要重新导入子密钥的私钥部分

# 重新导入仅含子密钥的私钥（从之前导出的 subkeys_only.asc）
gpg --import "$BACKUP_DIR/subkeys_only.asc"
# 导入子密钥存根，这样日常加密/签名操作仍然可用

# 验证最终状态（主私钥已移除，子密钥仍存在）
gpg -K zs@example.com
# 期望看到 sec# 而非 sec（# 号表示主私钥不在本机）
```

期望的验证输出：

```
sec#  ed25519 2024-04-01 [C]      <-- # 号：主密钥已从本机移除
      A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6E7F8A9B0
uid           [ultimate] Zhang San (Master Key) <zs@example.com>
ssb   ed25519 2024-04-01 [S] [expires: 2026-04-01]  <-- 子密钥仍在
ssb   cv25519 2024-04-01 [E] [expires: 2026-04-01]
ssb   ed25519 2024-04-01 [A] [expires: 2026-04-01]
```

---

### 5.3 撤销证书

撤销证书（Revocation Certificate）是你向外界宣告"此密钥已作废，请停止使用"的手段。必须提前生成并安全保存。

#### 生成撤销证书

[最佳实践] 在密钥生成后立即生成撤销证书，并与主私钥备份一起离线保存。

```bash
gpg --armor \                    # 以 ASCII 格式输出（便于打印存档）
    --output revocation_cert.asc \  # 指定输出文件名
    --gen-revoke \               # 生成撤销证书
    zs@example.com               # 指定要为哪个密钥生成撤销证书
```

交互过程：

```
sec  ed25519/A1B2C3D4 2024-04-01 Zhang San (Master Key) <zs@example.com>

Create a revocation certificate for this key? (y/N) y
Please select the reason for the revocation:
  0 = No reason specified
  1 = Key has been compromised
  2 = Key is superseded
  3 = Key is no longer used
  Q = Cancel
(Probably you want to select 1 here)
Your decision? 0
# 选择 0（不指定原因）
# 生成通用撤销证书，日后使用时可以补充具体说明

Enter an optional description; end it with an empty line:
> 
# 可以留空

Reason for revocation: No reason specified
(No description given)
Is this okay? (y/N) y

ASCII armored output written to revocation_cert.asc
```

```bash
# 安全保存撤销证书
chmod 600 revocation_cert.asc
# 设置严格权限（错误的撤销可能永久损害密钥声誉）

cp revocation_cert.asc /mnt/secure_backup/gpg_backup_$(date +%Y%m%d)/
# 复制到离线备份介质
```

#### 使用撤销证书

当密钥被盗、丢失或不再使用时：

```bash
# 第一步：导入撤销证书（使密钥在本地标记为已撤销）
gpg --import revocation_cert.asc
# 执行后本地密钥环中该密钥将标记为 [revoked]

# 第二步：将已撤销的公钥上传到 Keyserver（通知所有人）
gpg --keyserver hkps://keys.openpgp.org \  # 指定 Keyserver
    --send-keys zs@example.com             # 发送包含撤销记录的公钥
# 撤销信息会随公钥一起分发
# 撤销一旦上传到 Keyserver，无法撤回（这是设计如此，防止密钥被强制复活）

# 验证撤销状态
gpg -k zs@example.com
# 已撤销的密钥会显示 [revoked] 标记
```

[危险] 撤销证书一旦被导入 GPG 密钥环并上传到 Keyserver，该撤销是永久性的，无法在 Keyserver 网络中取消。请将撤销证书视为与主私钥同等级别的机密来保管。

---

## 6. 全场景应用实战（生产应用篇）

### 6.1 文件安全实战

#### 大文件流式加密

GPG 的标准加密流程对大文件同样适用，GPG 内部会自动使用对称密钥加密文件内容，仅将对称密钥用接收者公钥加密（混合加密模式）：

```bash
# 加密大文件（流式处理，内存友好）
gpg --encrypt \                          # 执行加密操作
    --recipient zs@example.com \         # 指定接收者（可多次使用 -r 指定多个接收者）
    --recipient backup@example.com \     # 第二个接收者（两人都能解密）
    --compress-algo ZLIB \               # 加密前先压缩（对于已压缩的文件如视频，可省略）
    --cipher-algo AES256 \              # 明确指定对称加密算法（默认已是 AES256）
    --output encrypted_backup.gpg \     # 指定输出文件名（不使用 --armor 则输出二进制文件，更高效）
    large_file.tar
# 大文件建议不加 --armor（ASCII 格式会增加约 33% 的文件大小）

# 加密后验证（不解密）
gpg --list-packets encrypted_backup.gpg
# 查看加密文件的数据包结构，确认加密算法和接收者信息
# 注意：此操作不会泄露文件内容，只显示元数据

# 解密大文件
gpg --decrypt \                          # 解密操作
    --output large_file_restored.tar \   # 指定解密输出路径
    encrypted_backup.gpg
# GPG 自动使用密钥环中对应的私钥解密
```

#### 分离签名（Detached Signature）

分离签名不修改原文件，签名和文件分开存放，是发布软件包时的标准做法：

```bash
# 生成分离签名
gpg --detach-sign \                      # 生成分离签名（不修改原文件）
    --armor \                            # ASCII 格式输出签名文件
    --local-user zs@example.com \        # 指定用于签名的密钥（有多个私钥时需要指定）
    software_v1.2.3.tar.gz
# 生成 software_v1.2.3.tar.gz.asc 签名文件
# 分发时同时提供 .tar.gz 和 .asc 两个文件

# 验证签名（需要先导入签名者的公钥）
gpg --verify \                           # 验证操作
    software_v1.2.3.tar.gz.asc \        # 签名文件（第一个参数）
    software_v1.2.3.tar.gz              # 被签名的原始文件（第二个参数）
# 正常输出：
# gpg: Good signature from "Zhang San (Master Key) <zs@example.com>"
# gpg: WARNING: This key is not certified with a trusted signature!
# （此警告表示你尚未亲自信任签名者的密钥，不代表签名无效）
```

```bash
# 批量验证目录中的所有签名文件
for asc_file in *.asc; do
    original_file="${asc_file%.asc}"   # 去掉 .asc 后缀得到原始文件名
    echo "--- 验证: $original_file ---"
    gpg --verify "$asc_file" "$original_file" 2>&1
    # 逐一验证每个签名文件
done
```

---

### 6.2 Git 联动：让提交显示 Verified

#### 配置 Git 使用 GPG 签名

```bash
# 第一步：确认签名密钥的 Key ID
gpg --list-secret-keys --keyid-format LONG
# 找到你用于签名的密钥的长 Key ID（即签名子密钥的 Key ID）
# 例如输出中 ssb [S] 行的 ID 部分：ed25519/AABBCCDD11223344

# 第二步：配置 Git 全局签名密钥
git config --global user.signingkey AABBCCDD11223344
# 将签名子密钥的 Key ID 配置为 Git 默认签名密钥

git config --global user.email "zs@example.com"
# 确保 Git 的邮件地址与 GPG 密钥的 UID 邮件地址完全一致
# 这是 GitHub/GitLab 验证的关键

git config --global user.name "Zhang San"
# 配置用户名

# 第三步：配置 GPG 程序路径（多数系统需要明确指定）
git config --global gpg.program gpg
# 或者如果系统中 GPG2 以 gpg2 命名：
# git config --global gpg.program gpg2

# 第四步：配置自动签名
git config --global commit.gpgsign true
# 使所有 commit 自动进行 GPG 签名（推荐）

git config --global tag.gpgsign true
# 使所有 tag 自动进行 GPG 签名（推荐）
```

#### 手动签名特定提交

```bash
# 单次签名 commit（未开启全局自动签名时使用）
git commit -S -m "feat: add user authentication module"
# -S 标志触发 GPG 签名
# 系统会提示输入私钥的 Passphrase（若未缓存）

# 签名 tag
git tag -s v1.2.3 -m "Release version 1.2.3"
# -s 表示创建已签名的 tag

# 验证本地 commit 签名
git log --show-signature -1
# 显示最新 commit 的签名信息
# 有效签名会显示 "Good signature from ..."

git verify-commit HEAD
# 专门验证指定 commit 的签名

git verify-tag v1.2.3
# 验证 tag 的签名
```

#### 在 GitHub 上设置显示 Verified

```bash
# 导出公钥（需要将此公钥添加到 GitHub 账户）
gpg --armor --export zs@example.com
# 输出的 ASCII 公钥文本（从 -----BEGIN PGP PUBLIC KEY BLOCK----- 开始）
# 复制全部内容

# 然后在 GitHub 操作：
# 1. 进入 Settings -> SSH and GPG keys -> New GPG key
# 2. 粘贴上面复制的公钥内容
# 3. 点击 Add GPG key
#
# 之后通过此密钥签名的 commit 和 tag 会在 GitHub 上显示绿色 "Verified" 标签
```

[避坑指南] 以下情况会导致 GitHub 显示 "Unverified" 或不显示 Verified：
- Git `user.email` 与 GPG 密钥中的 UID 邮件地址不一致
- 添加到 GitHub 的是过期的公钥
- 使用了没有 `[S]` 功能的密钥进行签名
- 密钥已在 GitHub 账户中撤销

---

### 6.3 SSH 替代：gpg-agent 模拟 ssh-agent

通过将 GPG 的认证子密钥（[A]）用作 SSH 私钥，可以实现：一把 GPG 密钥管理所有 SSH 登录，统一密码保护。

#### 配置流程

```bash
# 第一步：确认 gpg-agent.conf 中已启用 SSH 支持
grep "enable-ssh-support" ~/.gnupg/gpg-agent.conf
# 若无输出，执行：
echo "enable-ssh-support" >> ~/.gnupg/gpg-agent.conf

# 第二步：重启 gpg-agent
gpgconf --kill gpg-agent
# 杀死旧的 gpg-agent 实例，下次 GPG 操作时会自动重启

# 第三步：配置 Shell 环境变量（添加到 ~/.bashrc 或 ~/.zshrc）
cat >> ~/.bashrc << 'EOF'

# GPG Agent 替代 SSH Agent 配置
# 将 SSH_AUTH_SOCK 指向 gpg-agent 的 SSH socket
# 这样 ssh 命令会使用 gpg-agent 而非标准 ssh-agent
export SSH_AUTH_SOCK=$(gpgconf --list-dirs agent-ssh-socket)

# 确保 gpg-agent 已启动
gpgconf --launch gpg-agent

# 更新 GPG TTY（确保 pinentry 知道在哪个终端显示密码输入框）
export GPG_TTY=$(tty)
gpg-connect-agent updatestartuptty /bye > /dev/null 2>&1

EOF

source ~/.bashrc
# 立即使配置生效
```

```bash
# 第四步：获取认证子密钥的 Keygrip
gpg --list-secret-keys --with-keygrip zs@example.com
# 找到 [A] 行对应的 Keygrip 值
# 例如：Keygrip = DDDD4444EEEE5555FFFF6666AAAA7777BBBB8888CCCC9999

# 第五步：将认证子密钥的 Keygrip 注册到 gpg-agent 的 SSH 支持
echo "DDDD4444EEEE5555FFFF6666AAAA7777BBBB8888CCCC9999" >> ~/.gnupg/sshcontrol
# sshcontrol 文件告诉 gpg-agent 哪些 GPG 密钥可以用于 SSH

# 验证注册结果
cat ~/.gnupg/sshcontrol
# 应显示刚才添加的 Keygrip

# 第六步：导出 SSH 格式的公钥（需要添加到目标服务器）
ssh-add -L
# 列出 gpg-agent 管理的所有 SSH 公钥
# 输出格式类似：ssh-ed25519 AAAAC3NzaC1lZDI1NTE5... (GPG)

ssh-add -L >> ~/.ssh/authorized_keys_new
# 保存到文件，然后将其内容复制到目标服务器的 ~/.ssh/authorized_keys
```

```bash
# 第七步：将公钥复制到目标服务器
ssh-copy-id -f -i <(ssh-add -L | head -1) user@remote-server.example.com
# -f 强制复制（即使已存在）
# -i 指定公钥（从 gpg-agent 动态获取）
# 需要目标服务器的密码（或其他现有认证方式）进行首次部署

# 测试 SSH 登录
ssh user@remote-server.example.com
# 系统会弹出 pinentry 对话框要求输入 GPG 私钥的 Passphrase
# 之后 Passphrase 会被 gpg-agent 缓存，在 TTL 期限内无需重复输入
```

[避坑指南] 如果 SSH 登录时提示 "Permission denied (publickey)"：

```bash
# 诊断步骤一：确认 SSH_AUTH_SOCK 指向 gpg-agent
echo $SSH_AUTH_SOCK
# 应显示类似 /run/user/1000/gnupg/S.gpg-agent.ssh 的路径

# 诊断步骤二：确认 gpg-agent 正在监听此 socket
ls -la $SSH_AUTH_SOCK
# 文件存在且类型为 socket (srwxrwxrwx)

# 诊断步骤三：确认 ssh-add 能看到密钥
ssh-add -L
# 若输出 "The agent has no identities"，说明 sshcontrol 文件未正确配置

# 诊断步骤四：开启详细 SSH 日志
ssh -vvv user@remote-server.example.com 2>&1 | grep -A2 "Offering\|Accepted\|denied"
# -vvv 最详细的调试输出，观察 SSH 握手过程
```

---

### 6.4 自动化脚本：批处理模式

在 CI/CD 管道、定时任务等无人值守场景中使用 GPG 时，需要特殊处理。

#### 批处理加密脚本

```bash
#!/bin/bash
# =============================================================================
# 文件名: gpg_batch_encrypt.sh
# 用途: 批量加密指定目录中的文件，适用于备份自动化场景
# 使用方法: ./gpg_batch_encrypt.sh /path/to/source /path/to/encrypted recipient@example.com
# =============================================================================

set -euo pipefail
# -e: 任何命令失败立即退出脚本
# -u: 使用未定义变量时报错退出
# -o pipefail: 管道命令中任一失败则整体失败

# --- 参数验证 ---
if [[ $# -ne 3 ]]; then
    echo "用法: $0 <源目录> <加密输出目录> <接收者邮件>"
    echo "示例: $0 /data/backup /data/encrypted backup@example.com"
    exit 1
fi

SOURCE_DIR="$1"       # 源文件目录
DEST_DIR="$2"         # 加密文件输出目录
RECIPIENT="$3"        # 接收者的 GPG 邮件地址
LOG_FILE="/var/log/gpg_encrypt.log"   # 日志文件路径

# --- 前置检查 ---
if [[ ! -d "$SOURCE_DIR" ]]; then
    echo "错误: 源目录不存在: $SOURCE_DIR" >&2
    exit 1
fi

mkdir -p "$DEST_DIR"
# 确保输出目录存在，-p 在父目录不存在时一并创建

# 验证接收者公钥存在
if ! gpg --list-keys "$RECIPIENT" > /dev/null 2>&1; then
    echo "错误: 找不到接收者 $RECIPIENT 的公钥，请先导入" >&2
    exit 1
fi

# --- 批量加密函数 ---
encrypt_file() {
    local source_file="$1"                          # 源文件路径（局部变量）
    local filename=$(basename "$source_file")        # 提取文件名（不含路径）
    local dest_file="$DEST_DIR/${filename}.gpg"      # 目标加密文件路径

    # 使用 --batch 模式避免任何交互提示
    gpg --batch \                    # 批处理模式：禁用所有交互提示，出错时立即失败
        --yes \                      # 自动确认覆盖现有文件（否则会询问）
        --trust-model always \       # 信任所有密钥（批处理环境中使用，避免因信任问题中断）
        --encrypt \                  # 执行加密
        --recipient "$RECIPIENT" \   # 指定接收者
        --output "$dest_file" \      # 指定输出文件
        "$source_file"               # 输入文件
    
    local exit_code=$?               # 捕获上一命令的退出码
    
    if [[ $exit_code -eq 0 ]]; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') [SUCCESS] 已加密: $filename" | tee -a "$LOG_FILE"
        # tee -a 同时输出到屏幕和追加到日志文件
    else
        echo "$(date '+%Y-%m-%d %H:%M:%S') [FAILURE] 加密失败: $filename (退出码: $exit_code)" | tee -a "$LOG_FILE"
        return 1    # 返回失败状态，但不退出脚本（继续处理其他文件）
    fi
}

# --- 主循环 ---
echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] 开始批量加密..." | tee -a "$LOG_FILE"
echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] 源目录: $SOURCE_DIR" | tee -a "$LOG_FILE"
echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] 目标目录: $DEST_DIR" | tee -a "$LOG_FILE"
echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] 接收者: $RECIPIENT" | tee -a "$LOG_FILE"

success_count=0   # 成功计数器
failure_count=0   # 失败计数器

while IFS= read -r -d '' file; do
    # IFS= 防止路径中的空格被分割
    # -r 防止反斜杠被解释
    # -d '' 使用 null 字符作为分隔符（配合 find 的 -print0）
    
    if encrypt_file "$file"; then
        ((success_count++))    # 成功计数递增
    else
        ((failure_count++))    # 失败计数递增
    fi
done < <(find "$SOURCE_DIR" -maxdepth 1 -type f -print0)
# find -maxdepth 1: 仅处理直接子文件，不递归
# -type f: 仅处理普通文件（跳过目录、符号链接等）
# -print0: 用 null 字符分隔文件名（安全处理含空格的文件名）

echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] 加密完成. 成功: $success_count, 失败: $failure_count" | tee -a "$LOG_FILE"

# 若有失败，以非零状态退出（方便 CI/CD 系统检测失败）
if [[ $failure_count -gt 0 ]]; then
    exit 1
fi
```

#### 批处理签名验证脚本

```bash
#!/bin/bash
# =============================================================================
# 文件名: gpg_batch_verify.sh
# 用途: 批量验证目录中的 GPG 签名，适用于软件发布管道
# 使用方法: ./gpg_batch_verify.sh /path/to/release/directory
# =============================================================================

set -euo pipefail

RELEASE_DIR="${1:?请指定发布目录}"
# :? 表示若参数未提供，输出错误信息并退出

VERIFY_RESULT=0   # 0=成功，1=有失败

echo "正在验证目录: $RELEASE_DIR"
echo "================================================"

for asc_file in "$RELEASE_DIR"/*.asc; do
    # 遍历目录中所有 .asc 签名文件
    
    if [[ ! -f "$asc_file" ]]; then
        echo "警告: 目录中未找到 .asc 签名文件"
        break
    fi
    
    original_file="${asc_file%.asc}"   # 去掉 .asc 后缀获得原文件名

    if [[ ! -f "$original_file" ]]; then
        echo "[SKIP] 原始文件不存在: $(basename "$original_file")"
        continue    # 跳过，继续下一个
    fi
    
    # 执行签名验证
    if gpg --batch \               # 批处理模式
           --verify \              # 验证模式
           "$asc_file" \           # 签名文件
           "$original_file" \      # 原始文件
           2>&1 | grep -q "Good signature"; then
        echo "[PASS] $(basename "$original_file") - 签名有效"
    else
        echo "[FAIL] $(basename "$original_file") - 签名无效或验证失败"
        VERIFY_RESULT=1   # 标记有验证失败
    fi
done

echo "================================================"
if [[ $VERIFY_RESULT -eq 0 ]]; then
    echo "结果: 所有签名验证通过"
else
    echo "结果: 存在验证失败的签名，请检查！"
fi

exit $VERIFY_RESULT
# 以验证结果作为退出码，方便 CI/CD 系统判断
```

#### 密钥导入与信任设置的批处理

```bash
#!/bin/bash
# =============================================================================
# 文件名: import_and_trust_key.sh
# 用途: 在自动化环境中导入并设置密钥信任（如 CI/CD 初始化）
# [危险] 自动设置完全信任级别，仅在可信环境中使用
# =============================================================================

KEY_FILE="${1:?请指定公钥文件路径}"
TRUST_LEVEL="${2:-4}"   # 默认信任级别 4（full），可传参覆盖

# 导入公钥
KEY_FINGERPRINT=$(gpg --batch \           # 批处理模式
    --import \                             # 导入操作
    "$KEY_FILE" 2>&1 | \
    grep "key " | \
    grep -oE "[0-9A-F]{16}" | head -1)    # 提取导入的密钥 ID
# grep -oE 只输出匹配部分，[0-9A-F]{16} 匹配16位十六进制 Key ID

echo "已导入密钥: $KEY_FINGERPRINT"

# 获取完整指纹用于信任设置
FULL_FINGERPRINT=$(gpg --fingerprint "$KEY_FINGERPRINT" 2>/dev/null | \
    grep -E "^      [0-9A-F ]{49}$" | \
    tr -d ' ')   # 去除空格获得40字节的连续指纹字符串

# 使用 --batch --import-ownertrust 设置信任级别
# 格式：<指纹>:<信任级别>:
echo "${FULL_FINGERPRINT}:${TRUST_LEVEL}:" | \
    gpg --batch \                    # 批处理模式
        --import-ownertrust          # 导入信任数据
# 此命令直接设置指定密钥的 ownertrust 值
# 信任级别：2=never, 3=marginal, 4=full, 5=ultimate

echo "已设置密钥 $KEY_FINGERPRINT 的信任级别为: $TRUST_LEVEL"

# 验证信任设置
gpg --list-keys --with-colons "$KEY_FINGERPRINT" | \
    awk -F: '/^pub/{print "信任级别:", $9}'
# $9 字段表示 ownertrust
# 对应值：u=ultimate, f=full, m=marginal, n=never, q=unknown
```

---

## 附录：常用命令速查表

### 密钥操作

| 操作 | 命令 |
|---|---|
| 快速生成密钥 | `gpg --gen-key` |
| 完整生成密钥 | `gpg --full-gen-key` |
| 专家模式生成 | `gpg --expert --full-gen-key` |
| 列出公钥 | `gpg -k --keyid-format LONG` |
| 列出私钥 | `gpg -K --keyid-format LONG` |
| 显示指纹 | `gpg --fingerprint --fingerprint <email>` |
| 修改 Passphrase | `gpg --passwd <email>` |
| 修改过期时间 | `gpg --edit-key <email>` 然后 `expire` |
| 删除私钥 | `gpg --delete-secret-key <email>` |
| 删除公钥 | `gpg --delete-key <email>` |
| 生成撤销证书 | `gpg --armor --output rev.asc --gen-revoke <email>` |
| 导入撤销证书 | `gpg --import rev.asc` |

### 加解密与签名

| 操作 | 命令 |
|---|---|
| 加密文件 | `gpg -e -r <recipient> -o out.gpg in.file` |
| 解密文件 | `gpg -d -o out.file in.gpg` |
| 分离签名 | `gpg --detach-sign --armor -u <email> file` |
| 验证签名 | `gpg --verify file.asc file` |
| 加密并签名 | `gpg -se -r <recipient> file` |

### 密钥导入导出

| 操作 | 命令 |
|---|---|
| 导出公钥 | `gpg --armor --export <email> > pub.asc` |
| 导出私钥 | `gpg --armor --export-secret-keys <email> > sec.asc` |
| 仅导出子密钥 | `gpg --armor --export-secret-subkeys <email> > sub.asc` |
| 导入密钥 | `gpg --import key.asc` |
| 发送到 Keyserver | `gpg --keyserver hkps://keys.openpgp.org --send-keys <email>` |
| 从 Keyserver 获取 | `gpg --keyserver hkps://keys.openpgp.org --recv-keys <fingerprint>` |
| 搜索 Keyserver | `gpg --keyserver hkps://keys.openpgp.org --search-keys <email>` |

### 系统维护

| 操作 | 命令 |
|---|---|
| 重启 gpg-agent | `gpgconf --kill gpg-agent && gpgconf --launch gpg-agent` |
| 查看 agent 信息 | `gpgconf --list-dirs` |
| 修复目录权限 | `chmod 700 ~/.gnupg && chmod 600 ~/.gnupg/*` |
| 检查版本支持 | `gpg --version` |
| 查看密钥数据包 | `gpg --list-packets file.gpg` |

---

*手册到此结束。如需针对特定场景（如 Smartcard/YubiKey 集成、TOFU 信任模型、Kleopatra 图形界面操作）的扩展内容，请参考 `man gpg` 及 GnuPG 官方文档：https://gnupg.org/documentation/manuals.html*
