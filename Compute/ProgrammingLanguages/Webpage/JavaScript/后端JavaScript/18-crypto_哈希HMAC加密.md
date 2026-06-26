# 第十八章: Node.js 密码学内核与流式加解密安全沙箱

> 本文档基于 **Node.js LTS (v20/v22) `crypto` 模块源码架构** 与 **OpenSSL 3.x 标准密码学行为** 进行严密推导。所有示例代码默认运行于严格模式。

---

## 目录

1. [密码学核心引擎与堆外内存开销](#1)
2. [单向散列与消息认证码的工程防线](#2)
3. [对称加解密块的分组模式与安全熔断](#3)
4. [密码高强度慢速哈希与工业级防爆破策略](#4)
5. [操作系统内核级真随机数阵列](#5)
6. [Web Crypto API 与原生 Crypto 的环境分野](#6)
7. [综合实战演练——抗篡改 API 签名验证与大文件 AES-256-GCM 加密流水线](#7)
8. [技术附录](#8)

---

## 1. 密码学核心引擎与堆外内存开销 {#1}

### 1.1 OpenSSL C++ 绑定向 JavaScript 层的升维映射

当 Node.js 应用执行 `require('crypto')` 时, 其触发链路并非简单的 JavaScript 模块加载。整个过程涉及三个物理层次的垂直穿透。

**第一层——JavaScript 模块接口层**

Node.js 源码中的 `lib/crypto.js` 是面向开发者的 JavaScript 薄接口层。它本身不执行任何密码学运算, 仅负责参数校验、类型封装以及向下委托。

**第二层——原生 C++ 绑定层 (Bindings)**

`lib/crypto.js` 通过 `internalBinding('crypto')` 这一内部调用, 穿透 V8 引擎边界, 直接映射到 Node.js 源码中的 `src/node_crypto.cc`。该文件是一个标准的 **Node-API / V8 C++ 扩展**, 其核心职责是将 OpenSSL 的 C 语言函数签名封装成 V8 可调用的 `FunctionTemplate`。

**第三层——OpenSSL 物理动态链接库**

`node_crypto.cc` 在运行时通过操作系统的动态链接器 (Dynamic Linker) 调用 OpenSSL 的共享库 (`libssl.so` / `libcrypto.dll`)。所有密集型的分组密码变换 (Block Cipher Transform)、椭圆曲线点乘 (ECC Point Multiplication)、大整数模幂运算 (Modular Exponentiation) 均在此层发生。

完整的调用拓扑如下:

```
JavaScript (lib/crypto.js)
    │
    │  internalBinding('crypto')
    ▼
C++ Bindings (src/node_crypto.cc)  ← V8 外部, 原生堆空间
    │
    │  OpenSSL C API (EVP_*, AES_*, HMAC_*, ...)
    ▼
OpenSSL 3.x (libcrypto.so)         ← 操作系统物理动态链接库
    │
    ▼
CPU 指令集 (AES-NI, AVX2, ...)     ← 硬件加速层
```

---

### 1.2 堆外内存与零拷贝数据透传

**V8 堆内存 vs. 堆外内存的物理边界**

V8 引擎管理的 JavaScript 堆 (JS Heap) 是一块受 GC (垃圾回收) 托管的内存区域, 其生命周期由引擎自动控制。而 OpenSSL 的 EVP (Envelope) 上下文结构体 (`EVP_CIPHER_CTX`, `HMAC_CTX` 等) 则分配在 V8 引擎管辖范围**之外**的原生 C++ 堆 (Native Heap) 上——这就是所谓的**堆外内存 (External Memory)**。

当执行 `crypto.createCipheriv(...)` 时, Node.js 并不在 V8 堆上分配任何存放密钥材料的空间, 而是在 C++ 层通过 `EVP_CIPHER_CTX_new()` 申请一块原生内存, 并将指向该上下文的 C++ 对象包裹为一个 JavaScript `Cipher` 对象返回。这一包裹关系使得 V8 的 GC 能够在 `Cipher` 对象被回收时, 通过析构函数触发 `EVP_CIPHER_CTX_free()`, 但密码学运算本身始终在堆外发生。

**`Buffer` 与 `ArrayBuffer` 实现零拷贝透传**

Node.js 的 `Buffer` 类继承自 `Uint8Array`, 底层使用 `ArrayBuffer` 作为内存载体。`ArrayBuffer` 的核心特性是其底层存储可以直接指向一块**非 V8 托管**的原生内存地址。

当调用 `cipher.update(buffer)` 时, Node.js C++ 绑定层通过 `buffer.data()` 直接获取 `ArrayBuffer` 指向的原始字节指针, 无需将数据从 V8 堆拷贝到 C++ 堆, 即可将其传入 `EVP_EncryptUpdate(ctx, out, &outl, in, inl)`。这一机制消除了 JavaScript 层与 C++ 层之间的内存拷贝开销——**即零拷贝 (Zero-Copy) 数据透传**。

```
JavaScript Buffer (Uint8Array)
    └── ArrayBuffer
            └── 底层字节指针 (void*)
                    │
                    │  直接传入, 无拷贝
                    ▼
            EVP_EncryptUpdate(ctx, out, &outl, IN_PTR, inl)
                    │
                    ▼
            OpenSSL AES-256-GCM 运算 (堆外内存)
```

`Note`: *`Buffer.allocUnsafe()` 直接从预分配的 `ArrayBuffer` 切片中取用内存, 刻意绕过零值填充以换取性能, 但其内容不可预测。在密码学场景中应优先使用 `Buffer.alloc()` 或 `crypto.randomBytes()` 保证内容可控。*

---

## 2. 单向散列与消息认证码的工程防线 {#2}

### 2.1 createHash 的单步更新与大文件流式完整性校验

**灾难级写法的根本缺陷**

以下写法在生产环境中是不可接受的:

```js
// 反面教材——将 4GB 文件一次性读入内存
const hash = crypto.createHash('sha256');
hash.update(fs.readFileSync('/path/to/4gb.iso'));
console.log(hash.digest('hex'));
```

`fs.readFileSync` 会将整个文件阻塞式地读入 V8 堆内存, 一个 4GB 的 ISO 文件将直接触发 Node.js 的 OOM (Out-of-Memory) 进程崩溃。更根本的缺陷在于: SHA-256 的内部状态机 (State Machine) 本质上是**增量式 (Incremental)** 的——`openssl/sha.h` 中的 `SHA256_CTX` 结构体仅维护当前的 256 位中间摘要状态与一个 64 字节的块缓冲区。将数据分块注入与一次性注入, 产出**完全相同**的最终哈希值。强行将整个文件载入内存毫无数学必要性, 纯属工程灾难。

**基于 Readable Stream 的流式校验链路**

```js
const crypto = require('crypto');
const fs = require('fs');

// 返回 Promise<string>, 对任意大小的文件执行流式 SHA-256 校验
// 堆外内存中的 SHA256_CTX 状态机将随每个 chunk 进行单步递增更新
function hashFileStream(filePath) {
  return new Promise((resolve, reject) => {
    // createHash 在 C++ 层调用 EVP_DigestInit_ex(), 初始化堆外 SHA256_CTX
    // SHA256_CTX 结构体仅占 ~112 字节, 与文件大小完全无关
    const hash = crypto.createHash('sha256');

    // 创建可读流, highWaterMark 控制单次 chunk 大小 (64KB)
    // 每次 'data' 事件携带的 chunk 均为 Buffer (ArrayBuffer 零拷贝透传)
    const stream = fs.createReadStream(filePath, { highWaterMark: 64 * 1024 });

    stream.on('data', (chunk) => {
      // C++ 层: EVP_DigestUpdate(ctx, chunk.data(), chunk.length())
      // OpenSSL 内部将 chunk 填充进 64 字节块缓冲区, 每满 512 位触发一轮压缩函数
      // 主线程内存水位不会因文件大小而增长——这是状态机增量更新的核心价值
      hash.update(chunk);
    });

    stream.on('end', () => {
      // C++ 层: EVP_DigestFinal_ex(), 处理最后一个不满块 (PKCS#7 填充)
      // 返回 32 字节 (256 位) 的最终摘要, 以十六进制字符串形式输出
      resolve(hash.digest('hex'));
    });

    stream.on('error', reject);
  });
}
```

SHA-256 的压缩函数 (Compression Function) 接受一个 512 位 (64 字节) 的消息块与当前 256 位的内部状态, 输出新的 256 位状态。这一纯函数结构天然支持增量处理——`hash.update(chunk)` 的每次调用, 在 OpenSSL 内部等价于向这个状态机注入新的字节序列, 其计算结果与将所有数据拼接后一次性注入**在数学上完全等价**。

---

### 2.2 HMAC 消息认证码与 API 签名防篡改架构

**纯哈希的致命弱点——长度扩展攻击**

对于 Merkle-Damgård 结构的哈希算法 (MD5, SHA-1, SHA-256 等), 存在一种被称为**长度扩展攻击 (Length Extension Attack)** 的数学漏洞。攻击者在已知 `hash(secret || message)` 与 `secret` 长度的前提下, 无需知晓 `secret` 的具体内容, 即可构造出合法的 `hash(secret || message || padding || extension)`, 从而向消息末尾追加任意内容并通过服务端校验。

**HMAC 如何物理截断此攻击**

HMAC 的数学定义 (`RFC 2104`) 如下:

```
HMAC(K, m) = H((K' XOR opad) || H((K' XOR ipad) || m))
```

其中 `K'` 是经过长度规范化处理的密钥, `opad` 与 `ipad` 为固定填充常量。双重哈希嵌套的关键作用在于: 内层哈希 `H((K' XOR ipad) || m)` 的输出作为外层哈希的**输入消息**, 而非内部状态的延续。攻击者即使对内层输出实施长度扩展, 其产物也必须再经过外层哈希与密钥的结合运算, 而外层密钥 `K' XOR opad` 是攻击者**无法获知**的。这从根本上切断了长度扩展攻击的数学路径。

**开放 API 签名防篡改架构实现**

```js
const crypto = require('crypto');

// 客户端——构造携带 HMAC 签名的请求头
function buildSignedRequest(secret, body) {
  // 生成毫秒级时间戳, 用于服务端重放攻击检测 (5 分钟时间窗口)
  const timestamp = Date.now().toString();

  // crypto.randomBytes(16) 调用 OS 内核熵池生成 16 字节随机 Nonce
  // toString('hex') 输出 32 字符十六进制字符串, 防止并发请求重放
  const nonce = crypto.randomBytes(16).toString('hex');

  // 拼接待签名字符串: 时间戳 + Nonce + 请求体 (顺序必须严格约定)
  const signatureInput = `${timestamp}.${nonce}.${body}`;

  // createHmac 在 C++ 层调用 HMAC_Init_ex(), 初始化堆外 HMAC_CTX
  // 'sha256' 指定内层与外层哈希均使用 SHA-256
  // secret 为服务端与客户端共享的对称密钥材料
  const hmac = crypto.createHmac('sha256', secret);

  // C++ 层: HMAC_Update(ctx, signatureInput, length)
  // 将待签名字符串注入 HMAC 双重哈希状态机
  hmac.update(signatureInput);

  // C++ 层: HMAC_Final(ctx, digest, &len)
  // 产出 32 字节 HMAC-SHA256 摘要, 以十六进制字符串编码携带于请求头
  const signature = hmac.digest('hex');

  return { timestamp, nonce, signature };
}

// 服务端——重算 HMAC 并执行恒定时间比较
function verifySignature(secret, body, timestamp, nonce, receivedSig) {
  // 重放攻击检测: 拒绝超过 5 分钟时间窗口的请求
  const age = Date.now() - parseInt(timestamp, 10);
  if (age > 5 * 60 * 1000) return false;

  // 服务端使用完全相同的拼接顺序重算 HMAC
  const signatureInput = `${timestamp}.${nonce}.${body}`;
  const hmac = crypto.createHmac('sha256', secret);
  hmac.update(signatureInput);
  const expectedSig = hmac.digest('hex');

  // timingSafeEqual 执行恒定时间的字节级比较
  // 防止攻击者通过测量服务端响应时间推断签名的正确前缀长度 (时序攻击)
  // 两个 Buffer 必须等长, 否则 timingSafeEqual 本身会抛出 ERR_CRYPTO_INVALID_KEYLEN
  const a = Buffer.from(expectedSig, 'hex');
  const b = Buffer.from(receivedSig, 'hex');

  // 长度不等时直接返回 false, 避免 timingSafeEqual 因参数校验路径差异泄露信息
  if (a.length !== b.length) return false;

  // C++ 层: CRYPTO_memcmp(), 无论比较结果如何, 循环次数恒定
  return crypto.timingSafeEqual(a, b);
}
```

`Note`: *`crypto.timingSafeEqual` 是防御时序攻击 (Timing Attack) 的关键。普通的 `===` 字符串比较在 V8 中会在第一个不匹配字符处提前返回, 导致比较耗时随签名正确前缀的长度而线性变化, 攻击者可通过统计大量请求的响应时间差推断正确签名的逐字节内容。`timingSafeEqual` 的 C++ 实现通过 `CRYPTO_memcmp` 强制遍历全部字节, 从根本上消灭这一信息泄露渠道。*

---

## 3. 对称加解密块的分组模式与安全熔断 {#3}

### 3.1 createCipheriv 与 AES-256-GCM 双端校验硬规范

**从 ECB 到 GCM——分组模式的安全迁移**

AES 算法本质上是一个**块密码 (Block Cipher)**, 每次仅处理固定 128 位 (16 字节) 的数据块。分组模式 (Mode of Operation) 决定了如何将多个块串联起来以处理任意长度的数据。

`AES-128-ECB (Electronic Codebook)` 是最原始的分组模式——每个明文块独立加密, 完全不受其他块的影响。其致命缺陷在于: **相同的明文块必定产生相同的密文块**。这意味着加密后的数据仍然保留了原始数据的**统计规律与结构信息**。最著名的演示就是将 Linux 企鹅 Tux 的位图用 ECB 加密后, 仍能从密文中清晰辨认出企鹅轮廓。

`AES-256-GCM (Galois/Counter Mode)` 解决了 ECB 的所有根本缺陷:

1. **混淆性 (Diffusion)**: 基于 CTR 模式, 每个块的加密依赖递增的计数器与 IV, 消灭了明文块到密文块的确定性映射。
2. **认证性 (Authentication)**: 内建 GHASH 函数生成 128 位的**认证标签 (Auth Tag)**, 对密文与附加数据 (AAD) 进行完整性保护。任何一个比特的篡改都将导致解密时认证标签验证失败, 实现了**认证加密 (AEAD, Authenticated Encryption with Associated Data)** 的完整语义。
3. **密钥长度**: 256 位密钥提供 256 位的安全强度 (对称密钥), 抵御量子计算机 Grover 算法后实际安全强度为 128 位, 目前仍被视为足够安全。

**IV 的物理语义与生成规范**

IV (Initialization Vector, 初始向量) 在 GCM 模式中直接参与计数器块 (`J0`) 的构造。GCM 标准推荐 IV 长度为 **96 位 (12 字节)**, 原因在于此长度下 IV 可直接拼接 32 位计数器形成 128 位计数器块, 无需额外的 GHASH 预处理。

**IV 的核心约束**: 同一密钥下, IV **绝对不能重复使用**。若同一密钥下两条消息使用相同的 IV, 攻击者可通过对两段密文执行 XOR 操作, 直接消除密钥流 (Keystream) 的影响, 从而在无需密钥的情况下分析明文的差异关系, 造成灾难性的密钥流重用 (Keystream Reuse) 攻击。因此 IV 必须通过 `crypto.randomBytes(12)` 从 OS 内核熵池动态生成。

**AES-256-GCM 加解密完整实现**

```js
const crypto = require('crypto');

const ALGORITHM = 'aes-256-gcm';
const KEY_LENGTH = 32;  // 256 位密钥 = 32 字节
const IV_LENGTH  = 12;  // GCM 推荐 IV 长度 = 96 位 = 12 字节
const TAG_LENGTH = 16;  // GCM 认证标签长度 = 128 位 = 16 字节

// 加密函数——返回 { iv, ciphertext, authTag } 三元组
function encryptGCM(key, plaintext) {
  // 从 OS 内核熵池 (/dev/urandom) 生成 12 字节随机 IV
  // 每次调用必须生成全新 IV——相同密钥下复用 IV 将导致密钥流重用攻击
  const iv = crypto.randomBytes(IV_LENGTH);

  // createCipheriv 在 C++ 层调用 EVP_EncryptInit_ex(ctx, EVP_aes_256_gcm(), ...)
  // 将 key 与 iv 载入堆外 EVP_CIPHER_CTX 结构体
  // key 必须严格为 32 字节——长度不符将触发 ERR_CRYPTO_INVALID_KEYLEN
  const cipher = crypto.createCipheriv(ALGORITHM, key, iv);

  // cipher.update() 对应 EVP_EncryptUpdate()
  // 输入 plaintext 的字节流, GCM 在 CTR 模式下以流式方式产出等长密文
  // 最后一个参数 'utf8' 指定输入编码, 'hex' 指定输出编码 (此处改为 Buffer 保留二进制)
  const encrypted = Buffer.concat([
    cipher.update(Buffer.from(plaintext, 'utf8')),
    // cipher.final() 对应 EVP_EncryptFinal_ex()
    // 在 GCM/CTR 模式下无填充, final() 通常返回空 Buffer
    // 但必须调用以触发 OpenSSL 内部状态机的最终化流程
    cipher.final(),
  ]);

  // getAuthTag() 必须在 final() 之后调用
  // 此时 OpenSSL 已完成 GHASH 运算, 产出 16 字节认证标签
  // 认证标签必须与密文一起传输给解密端
  const authTag = cipher.getAuthTag();

  return { iv, ciphertext: encrypted, authTag };
}

// 解密函数——setAuthTag 必须在 final() 之前调用
function decryptGCM(key, iv, ciphertext, authTag) {
  // createDecipheriv 初始化解密方向的 EVP_CIPHER_CTX
  const decipher = crypto.createDecipheriv(ALGORITHM, key, iv);

  // setAuthTag 必须在 final() 之前显式调用——这是 GCM 解密的强制约束
  // OpenSSL 将 authTag 存入上下文, 待 final() 时执行 GHASH 校验
  // 若不调用 setAuthTag 直接执行 final(), Node.js 将抛出 ERR_CRYPTO_INVALID_STATE
  decipher.setAuthTag(authTag);

  let decrypted;
  try {
    decrypted = Buffer.concat([
      // decipher.update() 对应 EVP_DecryptUpdate(), 产出解密字节流
      // 此时认证标签尚未校验——GCM 认证发生在 final() 阶段
      decipher.update(ciphertext),
      // decipher.final() 对应 EVP_DecryptFinal_ex()
      // OpenSSL 在此执行 GHASH 校验: 将计算出的标签与 setAuthTag 提供的标签比对
      // 若密文或 authTag 任何一个字节被篡改, 此处抛出 'Unsupported state' 错误
      // 严格模式下 V8 将此错误物化为 Error 对象并沿调用栈传播
      decipher.final(),
    ]);
  } catch (err) {
    // 捕获 GCM 认证失败异常, 物理销毁已解密的中间数据
    // 绝不将认证失败的明文暴露给上层调用者
    decrypted = null;
    throw new Error(`GCM authentication tag verification failed: ${err.message}`);
  }

  return decrypted;
}
```

`Note`: *调用 `final()` 之后, OpenSSL 内部的 `EVP_CIPHER_CTX` 状态机被标记为已终结 (finalized)。若此后继续向同一实例调用 `update()`, V8 运行时将捕获 OpenSSL 的 `EVP_R_UPDATE_ERROR` 并将其映射为 Node.js 级别的 `ERR_CRYPTO_INVALID_STATE` 异常。在严格模式下该异常会立即终止当前执行上下文, 无法被简单的 `if` 逻辑吞噬。*

---

## 4. 密码高强度慢速哈希与工业级防爆破策略 {#4}

### 4.1 禁止存储明文密码与禁止自行设计哈希算法

**明文存储的灾难性后果**

数据库存储明文密码的工程风险是绝对的——任何一次 SQL 注入、备份文件泄露或内部人员窃取都将导致全量用户密码直接暴露。更危险的是密码复用现象: 攻击者可立即将泄露的明文密码用于攻击其他平台 (撞库攻击, Credential Stuffing)。

**快速哈希算法在密码存储场景的根本失效**

许多开发者将明文存储替换为 `SHA-256(password)` 认为已足够安全, 这是对密码学工程学的严重误解。SHA-256 被设计为**高速哈希函数**, 其单次计算耗时约为 **0.001 毫秒**。现代消费级 GPU (如 NVIDIA RTX 4090) 每秒可执行约 **200 亿次** SHA-256 运算。这意味着攻击者可以在数小时内穷举覆盖绝大多数 8 位以下的密码空间。

**彩虹表 (Rainbow Table) 的预计算攻击**

彩虹表是一种以空间换时间的预计算攻击手段——攻击者预先计算海量 `(password, hash)` 键值对并存储为查询表。当获取到密码哈希时, 只需一次查询即可逆向还原明文。**加盐 (Salt)** 是抵御彩虹表的根本手段: 为每个用户生成唯一的随机盐值, 使攻击者无法使用同一份彩虹表同时攻击多个账户。

---

### 4.2 pbkdf2 与 scrypt 的线程池异步隔离

**慢速哈希的工程本质**

慢速哈希算法 (Slow Hash / Password Hash) 的设计目标与通用哈希算法相反——其刻意通过大量迭代或内存占用, **将单次密码哈希的计算时间拉高至 100~1000 毫秒量级**, 使 GPU 并行暴力破解的成本高至不可接受。

**PBKDF2 (Password-Based Key Derivation Function 2)**

PBKDF2 的核心机制是通过 `iterations` 参数控制 HMAC 的迭代次数。Node.js LTS 建议在当前硬件条件下迭代次数不低于 **600,000 次** (`NIST SP 800-132` 的最新建议)。

```js
const crypto = require('crypto');

// PBKDF2 异步版本——libuv 将计算委托给工作线程池 (Worker Pool)
// 避免数十万次 HMAC 迭代阻塞主线程事件循环
function hashPasswordPBKDF2(password) {
  return new Promise((resolve, reject) => {
    // crypto.randomBytes(32) 为每个用户生成 256 位唯一随机盐值
    // 盐值必须与哈希结果一同持久化存储, 用于后续验证时重建哈希
    const salt = crypto.randomBytes(32);

    // crypto.pbkdf2(password, salt, iterations, keylen, digest, callback)
    // iterations=600000: NIST SP 800-132 当前建议的最低迭代次数
    // keylen=64: 输出 512 位 (64 字节) 派生密钥, 提供充足的哈希空间
    // 'sha512': 内层 HMAC 使用 SHA-512 (比 SHA-256 更宽的内部状态)
    // libuv 将此调用转发至线程池中的工作线程, 主线程立即返回继续处理其他事件
    crypto.pbkdf2(password, salt, 600_000, 64, 'sha512', (err, derivedKey) => {
      if (err) return reject(err);

      // 将盐值与派生密钥拼接后以 hex 编码存储
      // 验证时须从存储值中分离出 salt 与 hash 两部分
      resolve(`${salt.toString('hex')}:${derivedKey.toString('hex')}`);
    });
  });
}
```

**scrypt——内存硬化慢速哈希**

`scrypt` (Colin Percival, 2009) 在 PBKDF2 的基础上增加了**内存硬化 (Memory-Hard)** 约束。其核心参数 `N` (CPU/内存代价因子) 决定了算法需要占用的内存量。通过强制算法消耗大量 RAM, `scrypt` 使得 ASIC 定制硬件的攻击成本大幅提升 (因为 ASIC 芯片上的 SRAM 面积极为昂贵)。

```js
const crypto = require('crypto');

function hashPasswordScrypt(password) {
  return new Promise((resolve, reject) => {
    // 为每用户生成 32 字节唯一随机盐值, 消灭彩虹表攻击可能性
    const salt = crypto.randomBytes(32);

    // crypto.scrypt(password, salt, keylen, options, callback)
    // N=32768 (2^15): CPU/内存代价因子, 每次调用分配约 32MB RAM
    // r=8: 块大小因子, 控制内存访问的局部性
    // p=1: 并行化因子
    // 以上参数共同决定: 攻击者每次暴力猜测需消耗 ~32MB 内存 + ~100ms 计算时间
    // libuv 线程池在后台工作线程中执行密集计算, 主线程零阻塞
    crypto.scrypt(password, salt, 64, { N: 32768, r: 8, p: 1 }, (err, derivedKey) => {
      if (err) return reject(err);
      resolve(`${salt.toString('hex')}:${derivedKey.toString('hex')}`);
    });
  });
}

// 验证密码——从存储值中重建 scrypt 哈希并执行恒定时间比较
function verifyPasswordScrypt(password, storedHash) {
  return new Promise((resolve, reject) => {
    const [saltHex, hashHex] = storedHash.split(':');
    const salt = Buffer.from(saltHex, 'hex');
    const storedKey = Buffer.from(hashHex, 'hex');

    // 使用相同参数重算 scrypt——参数不一致将产出不同的派生密钥
    crypto.scrypt(password, salt, 64, { N: 32768, r: 8, p: 1 }, (err, derivedKey) => {
      if (err) return reject(err);

      // timingSafeEqual 防止时序攻击——即使密码错误, 比较耗时也恒定不变
      resolve(crypto.timingSafeEqual(derivedKey, storedKey));
    });
  });
}
```

`Note`: *`libuv` 的默认线程池大小为 4 个工作线程 (可通过 `UV_THREADPOOL_SIZE` 环境变量调整至最大 1024)。高并发场景下, 若同时有大量 `scrypt` / `pbkdf2` 请求涌入, 所有计算任务将排队等待线程池中的空闲线程——这是使用限流 (Rate Limiting) 保护密码验证接口的重要原因之一。*

---

## 5. 操作系统内核级真随机数阵列 {#5}

### 5.1 randomBytes, randomUUID 与 randomInt 的熵源解析

**伪随机数与 CSPRNG 的物理断层**

`Math.random()` 在 V8 中的实现使用的是 `xorshift128+` 算法——一种以固定种子驱动的确定性伪随机数生成器 (PRNG, Pseudo-Random Number Generator)。其输出序列在理论上是完全可预测的: 给定相同的初始种子, 序列完全重现。在密码学场景中使用 `Math.random()` 是灾难性的错误——攻击者可以通过观察少量输出值逆向还原内部状态, 进而预测未来所有输出。

密码学安全伪随机数生成器 (CSPRNG, Cryptographically Secure PRNG) 的物理熵源来自操作系统内核:

- **Linux/macOS**: `/dev/urandom` 接口——内核熵池 (Entropy Pool) 由硬件中断时序、网络数据包到达时序、磁盘 I/O 抖动等**真实物理不确定性事件**持续注入熵值。`/dev/urandom` 在内核熵池初始化后提供无阻塞的高质量随机字节流。
- **Windows**: `CryptGenRandom` / `BCryptGenRandom` API——底层同样采集硬件事件熵源。

`crypto.randomBytes()` 直接桥接至上述系统调用, 绕过 V8 完全在 C++ 层执行, 产出的字节序列在计算意义上不可预测。

---

**`crypto.randomBytes(size)`——原始熵块**

```js
const crypto = require('crypto');

// randomBytes(32) 直接系统调用: getrandom(2) / /dev/urandom
// 返回 32 字节 (256 位) 物理级随机 Buffer, 适用于密钥材料、IV、Salt 等场景
// 同步版本会短暂阻塞当前执行单元 (通常 < 1μs), 高频调用建议使用回调版本
const key = crypto.randomBytes(32);
const iv  = crypto.randomBytes(12);
```

---

**`crypto.randomUUID()`——RFC 4122 Version 4 标识符**

```js
// randomUUID() 内部调用 randomBytes(16) 获取 128 位熵源
// 按 RFC 4122 v4 规范将特定位固定 (version=4, variant=10xx)
// 产出格式: xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx
// 消灭分布式节点间的标识符碰撞风险 (128 位熵空间下碰撞概率约为 1/2^122)
const uuid = crypto.randomUUID();
// 示例输出: '110e8400-e29b-41d4-a716-446655440000'
```

---

**`crypto.randomInt([min,] max)`——无偏安全整数**

传统取模运算 `(Math.random() * n) | 0` 存在**鸽巢原理偏向 (Pigeonhole Principle Bias)** 问题。由于 `Math.random()` 的输出范围通常是 `[0, 2^53)` 这一不能被目标范围 `n` 整除的区间, 简单取模后某些输出值的出现概率略高于其他值。虽然偏差极小, 但在密码学场景 (如 OTP 生成) 中不可接受。

`crypto.randomInt` 使用**拒绝采样 (Rejection Sampling)** 算法: 若采样值落入不均匀区间的余数段, 则重新采样, 直至输出落入精确均匀区间为止。

```js
// randomInt(min, max) 在 [min, max) 区间内生成均匀分布的安全整数
// 内部使用拒绝采样消灭取模偏向, 基于 OS 熵池驱动
// 适用场景: OTP 验证码生成, 随机令牌索引, 安全抽样
const otp = crypto.randomInt(100_000, 1_000_000);  // 生成 6 位数 OTP
```

---

## 6. Web Crypto API 与原生 Crypto 的环境分野 {#6}

### 6.1 W3C 标准规范与 OpenSSL 原生绑定的底层对垒

Node.js v15+ 在全局作用域引入了 `globalThis.crypto`, 提供符合 W3C Web Cryptography API 规范 (`https://www.w3.org/TR/WebCryptoAPI/`) 的标准实现。这使得 Node.js 与浏览器之间首次拥有了一套统一的密码学编程接口。

**两套 API 的核心架构差异**

| 维度 | 原生 `require('crypto')` | `globalThis.crypto` (Web Crypto) |
|------|--------------------------|----------------------------------|
| **规范来源** | Node.js 私有 API, OpenSSL 直接暴露 | W3C WebCryptoAPI 标准 |
| **内存模型** | `Buffer` (Node.js 特有) | `ArrayBuffer` / `TypedArray` (浏览器标准) |
| **调用模型** | 同步/回调/Promise 混合 | 全异步 `Promise` |
| **运行环境** | Node.js 后端专属 | Node.js + 浏览器 + Edge Runtime 通用 |
| **底层实现** | OpenSSL 直接绑定 | Node.js 内部通过 OpenSSL 实现 W3C 接口 |

**Web Crypto API 的 Promise 异步模型**

```js
// Web Crypto API 全部基于 Promise——无任何同步变体
// 使用 globalThis.crypto.subtle 访问底层密码学操作
// subtle 命名来自 W3C 规范, 暗示其操作需要正确的密码学理解

async function webCryptoDemo() {
  // subtle.generateKey 生成不可导出的密钥对象
  // 注意参数格式: 对象字面量描述算法, 非字符串
  // 返回 CryptoKey 对象——W3C 规范中密钥材料被封装为不透明对象, 无法直接读取原始字节
  const key = await globalThis.crypto.subtle.generateKey(
    { name: 'AES-GCM', length: 256 },
    true,        // extractable: 是否允许通过 exportKey 导出原始密钥材料
    ['encrypt', 'decrypt'],  // keyUsages: 声明该密钥的允许用途
  );

  // 生成 12 字节随机 IV——Web Crypto API 使用 Uint8Array 而非 Buffer
  const iv = globalThis.crypto.getRandomValues(new Uint8Array(12));

  const plaintext = new TextEncoder().encode('Hello, Web Crypto API');

  // subtle.encrypt 返回 Promise<ArrayBuffer>——底层仍经由 OpenSSL 执行 AES-256-GCM
  // 输入输出均为 ArrayBuffer / TypedArray, 与 Buffer 不兼容
  const ciphertext = await globalThis.crypto.subtle.encrypt(
    { name: 'AES-GCM', iv },
    key,
    plaintext,
  );

  // ArrayBuffer 不能直接与 Node.js Buffer 互操作
  // 若需与原生 crypto 模块交互, 须通过 Buffer.from(arrayBuffer) 显式转换
  const decrypted = await globalThis.crypto.subtle.decrypt(
    { name: 'AES-GCM', iv },
    key,
    ciphertext,
  );

  return new TextDecoder().decode(decrypted);
}
```

**跨平台同构代码的工程价值**

Web Crypto API 的核心价值在于**同构密码学 (Isomorphic Cryptography)**。以下代码可在 Node.js 后端、Cloudflare Workers Edge Runtime、Deno 运行时以及现代浏览器中**无修改运行**:

```js
// 同构密码学函数——无任何环境特定依赖
async function isomorphicHMAC(key, message) {
  // TextEncoder/TextDecoder 是 W3C 标准, 所有上述运行时均原生支持
  const enc = new TextEncoder();

  const cryptoKey = await globalThis.crypto.subtle.importKey(
    'raw',
    enc.encode(key),
    { name: 'HMAC', hash: 'SHA-256' },
    false,          // 不可导出
    ['sign', 'verify'],
  );

  // subtle.sign 返回 Promise<ArrayBuffer> 形式的 HMAC 签名
  const signature = await globalThis.crypto.subtle.sign(
    'HMAC',
    cryptoKey,
    enc.encode(message),
  );

  // 将 ArrayBuffer 转为十六进制字符串 (跨平台方式, 不依赖 Buffer)
  return Array.from(new Uint8Array(signature))
    .map(b => b.toString(16).padStart(2, '0'))
    .join('');
}
```

`Note`: *在 Node.js 后端项目中, 若代码仅运行于服务端, 优先使用原生 `require('crypto')` 模块——其 API 更灵活、性能更高、与 Node.js 生态 (`Buffer`, `Stream`) 集成更深。若需构建在多运行时上通用的密码学工具库 (如 npm 包同时发布 Node.js 与 Cloudflare Workers 版本), 则应优先选择 Web Crypto API。*

---

## 7. 综合实战演练——抗篡改 API 签名验证与大文件 AES-256-GCM 加密流水线 {#7}

以下代码构建一个零第三方依赖的企业级密码学安全沙箱, 综合运用前述全部底层机制。

```js
const crypto = require('crypto');
const fs     = require('fs');
const path   = require('path');
const stream = require('stream');

// ─────────────────────────────────────────────────────────────────────────────
// 模块 1: 大文件 SHA-256 流式完整性校验
// ─────────────────────────────────────────────────────────────────────────────

/**
 * 对指定路径的文件执行流式 SHA-256 完整性校验
 * 堆外内存中的 SHA256_CTX 状态机随每个 chunk 单步递增更新
 * 主线程内存占用恒定, 与文件大小完全无关
 * @param {string} filePath 文件路径
 * @returns {Promise<string>} SHA-256 十六进制摘要
 */
function computeFileHash(filePath) {
  return new Promise((resolve, reject) => {
    // EVP_DigestInit_ex() 在堆外内存分配并初始化 SHA256_CTX (~112 字节)
    const hash = crypto.createHash('sha256');

    // highWaterMark=65536 控制单次 'data' 事件携带的字节数
    // 64KB 是 L1/L2 缓存行友好的分块大小, 最大化 OpenSSL 内部缓冲效率
    const readable = fs.createReadStream(filePath, { highWaterMark: 65536 });

    readable.on('data', (chunk) => {
      // EVP_DigestUpdate(): 将 chunk 的字节指针直接传入堆外状态机
      // 内部每积累 64 字节触发一轮 SHA-256 压缩函数变换
      hash.update(chunk);
    });

    readable.on('end', () => {
      // EVP_DigestFinal_ex(): 处理最后不满 64 字节的尾块, 执行 MD 填充
      // 返回最终 32 字节 (256 位) 摘要的十六进制字符串表示
      resolve(hash.digest('hex'));
    });

    readable.on('error', reject);
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 模块 2: 开放 API 签名校验网关 (HMAC + 恒定时间比较)
// ─────────────────────────────────────────────────────────────────────────────

/**
 * 服务端 API 签名校验网关
 * 通过 HMAC-SHA256 + timingSafeEqual 抵御中间人篡改与时序攻击
 * @param {string} secret     服务端与客户端共享的 HMAC 密钥
 * @param {string} body       请求体原始字符串
 * @param {string} timestamp  客户端时间戳 (毫秒)
 * @param {string} nonce      客户端随机 Nonce (十六进制)
 * @param {string} signature  客户端提交的 HMAC 签名 (十六进制)
 * @returns {{ valid: boolean, reason?: string }}
 */
function verifyAPISignature(secret, body, timestamp, nonce, signature) {
  // 重放攻击防御: 请求时间戳超出 ±5 分钟窗口则直接拒绝
  // 此检查使用普通不等号——时间戳比较不涉及密钥材料, 不存在时序攻击面
  const drift = Math.abs(Date.now() - parseInt(timestamp, 10));
  if (drift > 5 * 60 * 1000) {
    return { valid: false, reason: 'timestamp_expired' };
  }

  // 服务端按照与客户端完全相同的顺序重建待签名字符串
  // 顺序错误将导致 HMAC 输出不同——这是 API 契约的一部分
  const payload = `${timestamp}.${nonce}.${body}`;

  // HMAC_Init_ex(): 在堆外内存初始化 HMAC_CTX, 载入 secret 密钥材料
  const hmac = crypto.createHmac('sha256', secret);

  // HMAC_Update(): 将 payload 字节流注入双重哈希状态机
  hmac.update(payload);

  // HMAC_Final(): 完成外层哈希运算, 输出 32 字节 HMAC-SHA256 摘要
  const expected = hmac.digest('hex');

  // 将两个签名转换为等长 Buffer 以满足 timingSafeEqual 的前置约束
  const expectedBuf = Buffer.from(expected, 'hex');
  const receivedBuf = Buffer.from(signature, 'hex');

  // 长度不等直接拒绝——避免因参数长度校验路径差异引入额外时序信息泄露
  if (expectedBuf.length !== receivedBuf.length) {
    return { valid: false, reason: 'signature_length_mismatch' };
  }

  // CRYPTO_memcmp(): 无论字节是否匹配, 均遍历全部 32 字节
  // 消灭因提前返回导致的响应时间差异——这是防御时序攻击的物理保障
  const valid = crypto.timingSafeEqual(expectedBuf, receivedBuf);
  return valid ? { valid: true } : { valid: false, reason: 'signature_mismatch' };
}

// ─────────────────────────────────────────────────────────────────────────────
// 模块 3: scrypt 密钥派生 + AES-256-GCM 大文件流式加解密
// ─────────────────────────────────────────────────────────────────────────────

/**
 * 从用户密码通过 scrypt 派生 AES-256-GCM 所需的 32 字节密钥
 * libuv 线程池在后台执行计算, 主线程事件循环零阻塞
 * @param {string} password 用户密码
 * @param {Buffer} salt     32 字节随机盐值
 * @returns {Promise<Buffer>} 32 字节派生密钥
 */
function deriveKeyFromPassword(password, salt) {
  return new Promise((resolve, reject) => {
    // scrypt(N=32768, r=8, p=1): 约消耗 32MB RAM + ~100ms 计算时间
    // keylen=32: 输出 256 位密钥材料, 与 AES-256 的密钥长度精确匹配
    // libuv 将此高内存占用任务转发至工作线程, 不干扰主线程 I/O 处理
    crypto.scrypt(password, salt, 32, { N: 32768, r: 8, p: 1 }, (err, derivedKey) => {
      if (err) return reject(err);
      resolve(derivedKey);
    });
  });
}

/**
 * 对输入文件执行 AES-256-GCM 流式加密
 * 输出格式: [4字节 salt 长度][salt][12字节 IV][密文][16字节 GCM 认证标签]
 * @param {string} inputPath   明文文件路径
 * @param {string} outputPath  密文输出路径
 * @param {string} password    加密密码
 * @returns {Promise<void>}
 */
async function encryptFile(inputPath, outputPath, password) {
  // 从 OS 内核熵池生成 32 字节随机盐值——每次加密必须唯一
  const salt = crypto.randomBytes(32);

  // scrypt 异步派生密钥——在 libuv 线程池中执行, 不阻塞主线程
  const key = await deriveKeyFromPassword(password, salt);

  // 从 OS 内核熵池生成 12 字节 IV——GCM 模式推荐长度
  // 同一密钥下 IV 绝对不能重复: 重复 IV 将导致密钥流重用, 完全破坏保密性
  const iv = crypto.randomBytes(12);

  // EVP_EncryptInit_ex(): 在堆外内存初始化 AES-256-GCM EVP_CIPHER_CTX
  const cipher = crypto.createCipheriv('aes-256-gcm', key, iv);

  const input  = fs.createReadStream(inputPath);
  const output = fs.createWriteStream(outputPath);

  // 将盐值与 IV 写入输出文件头部——解密时须先读取这两个字段
  // salt 固定 32 字节, IV 固定 12 字节, 无需额外长度字段
  output.write(salt);
  output.write(iv);

  await new Promise((resolve, reject) => {
    // pipe() 建立背压感知的流式管道: input → cipher → output
    // 每个 chunk 经由 EVP_EncryptUpdate() 处理后立即写入 output
    // 主线程内存占用与文件大小无关——背压机制确保 input 不会超前于 output
    input.pipe(cipher).pipe(output);
    cipher.on('error', reject);
    output.on('error', reject);
    output.on('finish', () => {
      // cipher.final() 已由 pipe 机制在 input 'end' 时自动触发
      // getAuthTag() 须在 final() 之后调用——此时 GHASH 运算已完成
      const authTag = cipher.getAuthTag();

      // 将 16 字节 GCM 认证标签追加至输出文件尾部
      // 解密时须先从文件尾读取 authTag 并通过 setAuthTag() 灌入解密器
      fs.appendFile(outputPath, authTag, resolve);
    });
  });
}

/**
 * 对加密文件执行 AES-256-GCM 流式解密
 * 读取文件头部 salt + IV, 文件尾部 authTag, 中间为密文
 * @param {string} inputPath   密文文件路径
 * @param {string} outputPath  明文输出路径
 * @param {string} password    解密密码
 * @returns {Promise<void>}
 */
async function decryptFile(inputPath, outputPath, password) {
  // 使用同步读取读取 salt (32字节) + IV (12字节) 文件头
  // 这两个字段总计 44 字节, 相对整体文件极小, 同步读取可接受
  const fd = fs.openSync(inputPath, 'r');
  const header = Buffer.alloc(44);
  fs.readSync(fd, header, 0, 44, 0);
  fs.closeSync(fd);

  const salt = header.slice(0, 32);
  const iv   = header.slice(32, 44);

  // 读取文件尾部 16 字节 GCM 认证标签
  const stats = fs.statSync(inputPath);
  const tagFd = fs.openSync(inputPath, 'r');
  const authTag = Buffer.alloc(16);
  fs.readSync(tagFd, authTag, 0, 16, stats.size - 16);
  fs.closeSync(tagFd);

  // 使用相同 salt 通过 scrypt 重建密钥——参数必须与加密时完全一致
  const key = await deriveKeyFromPassword(password, salt);

  // EVP_DecryptInit_ex(): 初始化解密方向的 EVP_CIPHER_CTX
  const decipher = crypto.createDecipheriv('aes-256-gcm', key, iv);

  // setAuthTag 必须在 decipher.final() 之前调用——这是 GCM 解密的强制约束
  // OpenSSL 将 authTag 存入上下文, 待 final() 时执行 GHASH 校验
  decipher.setAuthTag(authTag);

  // 创建密文可读流, 跳过 44 字节头部, 读取至倒数第 16 字节 (不含 authTag)
  const ciphertextStart = 44;
  const ciphertextEnd   = stats.size - 16 - 1;  // createReadStream end 为包含端点
  const input  = fs.createReadStream(inputPath, { start: ciphertextStart, end: ciphertextEnd });
  const output = fs.createWriteStream(outputPath);

  await new Promise((resolve, reject) => {
    input.pipe(decipher).pipe(output);

    decipher.on('error', (err) => {
      // EVP_DecryptFinal_ex() 认证失败时触发此错误 ('Unsupported state' / 'bad decrypt')
      // 立即删除已写入的不可信明文文件, 防止污染数据向上层传播
      output.destroy();
      fs.unlink(outputPath, () => {});  // 物理销毁不可信输出文件
      reject(new Error(`GCM authentication failed — ciphertext may be tampered: ${err.message}`));
    });

    output.on('finish', resolve);
    output.on('error', reject);
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// 沙箱入口——集成演示全部安全机制
// ─────────────────────────────────────────────────────────────────────────────

async function runSecuritySandbox() {
  const PASSWORD  = 'ultra-secret-passphrase-2025';
  const PLAINTEXT = path.join('/tmp', 'sandbox_plain.txt');
  const ENCRYPTED = path.join('/tmp', 'sandbox_enc.bin');
  const DECRYPTED = path.join('/tmp', 'sandbox_dec.txt');

  // 1. 创建测试文件
  fs.writeFileSync(PLAINTEXT, 'Node.js Cryptography Security Sandbox — Test Payload\n'.repeat(1000));

  // 2. 流式 SHA-256 完整性基准
  const originalHash = await computeFileHash(PLAINTEXT);
  console.log(`[HASH]    Original SHA-256: ${originalHash}`);

  // 3. HMAC API 签名验证演示
  const secret    = crypto.randomBytes(32).toString('hex');
  const body      = JSON.stringify({ action: 'transfer', amount: 9999 });
  const timestamp = Date.now().toString();
  const nonce     = crypto.randomBytes(16).toString('hex');
  const hmac      = crypto.createHmac('sha256', secret);
  hmac.update(`${timestamp}.${nonce}.${body}`);
  const sig = hmac.digest('hex');

  const result = verifyAPISignature(secret, body, timestamp, nonce, sig);
  console.log(`[HMAC]    Signature valid: ${result.valid}`);

  // 4. AES-256-GCM 流式加密
  await encryptFile(PLAINTEXT, ENCRYPTED, PASSWORD);
  console.log(`[ENCRYPT] File encrypted to ${ENCRYPTED}`);

  // 5. AES-256-GCM 流式解密
  await decryptFile(ENCRYPTED, DECRYPTED, PASSWORD);
  console.log(`[DECRYPT] File decrypted to ${DECRYPTED}`);

  // 6. 验证解密后文件哈希与原始一致
  const decryptedHash = await computeFileHash(DECRYPTED);
  console.log(`[VERIFY]  Integrity match: ${originalHash === decryptedHash}`);

  // 7. 模拟 GCM 认证失败——篡改密文中的一个字节
  const encBuffer = fs.readFileSync(ENCRYPTED);
  encBuffer[100] ^= 0xFF;  // 翻转第 100 字节的所有比特
  fs.writeFileSync(ENCRYPTED, encBuffer);

  try {
    await decryptFile(ENCRYPTED, DECRYPTED, PASSWORD);
  } catch (err) {
    // 应捕获 GCM 认证失败异常, 进程保持运行——沙箱安全熔断机制生效
    console.log(`[TAMPER]  Expected error caught: ${err.message}`);
  }
}

runSecuritySandbox().catch(console.error);
```

---

## 8. 技术附录 {#8}

### 8.1 crypto 核心方法与 Web Crypto 映射矩阵

| 原生 `crypto` 方法 | Web Crypto 对应 | 核心作用 | 触发时机 |
|---|---|---|---|
| `crypto.createHash(alg)` | `subtle.digest(alg, data)` | 单向哈希摘要生成 | 数据完整性校验, 指纹计算 |
| `crypto.createHmac(alg, key)` | `subtle.sign('HMAC', key, data)` | 带密钥消息认证码 | API 签名, 请求防篡改 |
| `crypto.createCipheriv(alg, key, iv)` | `subtle.encrypt(params, key, data)` | 对称加密状态机初始化 | 数据加密, 文件加密 |
| `crypto.createDecipheriv(alg, key, iv)` | `subtle.decrypt(params, key, data)` | 对称解密状态机初始化 | 数据解密, 密文还原 |
| `crypto.randomBytes(n)` | `crypto.getRandomValues(typedArray)` | OS 熵池原始随机字节块 | 密钥生成, IV/Salt 生成 |
| `crypto.randomUUID()` | `crypto.randomUUID()` | RFC 4122 v4 唯一标识符 | 分布式节点 ID 生成 |
| `crypto.randomInt(min, max)` | *(无直接对应)* | 均匀分布安全整数 | OTP 生成, 安全采样 |
| `crypto.timingSafeEqual(a, b)` | *(无直接对应)* | 恒定时间字节比较 | 签名验证, 密钥比对 |
| `crypto.pbkdf2(pw, salt, iter, len, alg, cb)` | `subtle.deriveBits('PBKDF2', ...)` | 迭代式密钥派生 | 密码哈希, 密钥拉伸 |
| `crypto.scrypt(pw, salt, keylen, opts, cb)` | *(无直接对应)* | 内存硬化密钥派生 | 高安全密码存储 |

---

### 8.2 规范术语定义矩阵

| 术语 | 类别 | 定义 | 在 Node.js 中的体现 |
|---|---|---|---|
| **CSPRNG Entropy Pool** | 随机数安全 | 密码学安全伪随机数生成器的物理熵源——由操作系统内核从硬件不确定性事件 (中断时序, I/O 抖动) 持续采集熵值构成的内核数据结构 | `crypto.randomBytes()` 直接桥接至 Linux `/dev/urandom` 或 Windows `BCryptGenRandom` |
| **HMAC Length Extension** | 哈希攻击 | 针对 Merkle-Damgård 结构哈希算法的数学攻击——攻击者在已知 `H(secret\|\|msg)` 与 `secret` 长度的前提下, 无需知晓 `secret` 即可构造有效的 `H(secret\|\|msg\|\|ext)` | HMAC 的双重哈希嵌套结构从数学上截断此攻击路径 |
| **Pigeonhole Principle Bias** | 随机数安全 | 当随机数输出空间不能被目标区间整除时, 简单取模运算导致某些结果的概率高于其他结果的统计偏向 | `crypto.randomInt()` 通过拒绝采样算法消灭此偏向 |
| **Web Crypto API Syntax** | API 标准 | W3C WebCryptography API 规范定义的基于 `Promise` 的异步密码学接口, 使用 `ArrayBuffer` / `TypedArray` 替代 `Buffer` | `globalThis.crypto.subtle.*` 系列方法 |
| **AEAD GCM Tag** | 加密认证 | GCM 模式通过 GHASH 函数对密文与 AAD 计算出的 128 位认证标签——任何篡改均导致标签校验失败 | `cipher.getAuthTag()` / `decipher.setAuthTag()` |
| **EVP_CIPHER_CTX** | OpenSSL 内部 | OpenSSL 的通用加密上下文结构体——在 Node.js 堆外内存中存储当前加密状态机的密钥材料, IV, 已处理字节数等运行时状态 | `createCipheriv()` 返回的 `Cipher` 对象内部维护此结构体的指针 |
| **Timing Attack** | 侧信道攻击 | 通过测量密码学操作的执行时间差异推断内部密钥材料或秘密数据的侧信道攻击手段 | `crypto.timingSafeEqual()` 通过 `CRYPTO_memcmp()` 实现恒定时间比较防御 |
| **Rejection Sampling** | 算法技术 | 拒绝采样——若随机采样值落入不均匀区间则丢弃并重新采样, 直至输出落入精确均匀区间, 保证输出分布的统计均匀性 | `crypto.randomInt()` 内部实现机制 |
| **Memory-Hard Function** | 密码学设计 | 刻意要求算法执行时占用大量内存的密码学函数设计范式——使 ASIC/GPU 因片上 SRAM 面积限制而无法大规模并行 | `crypto.scrypt()` 的 `N` 参数控制内存占用量 |
| **Zero-Copy Transparent Transmission** | 内存架构 | Node.js `Buffer` 底层 `ArrayBuffer` 的字节指针直接传入 OpenSSL C API, 消除 JavaScript 层与 C++ 层之间的内存拷贝 | `cipher.update(buffer)` 内部实现路径 |

---

### 8.3 随机数安全性对比矩阵

| 随机数来源 | 类型 | 熵源 | 密码学安全 | 典型用途 |
|---|---|---|---|---|
| `Math.random()` | PRNG | V8 `xorshift128+` 确定性算法 | **否** | 动画, 非安全随机排序 |
| `crypto.randomBytes(n)` | CSPRNG | OS 内核熵池 (硬件物理不确定性) | **是** | 密钥, IV, Salt, Token |
| `crypto.randomUUID()` | CSPRNG | OS 内核熵池 + RFC 4122 v4 规范 | **是** | 分布式唯一标识符 |
| `crypto.randomInt(min, max)` | CSPRNG | OS 内核熵池 + 拒绝采样 | **是** | OTP, 安全索引, 抽样 |
| `globalThis.crypto.getRandomValues()` | CSPRNG | OS 内核熵池 (W3C 标准接口) | **是** | 跨平台密钥/IV 生成 |

---

*文档基于 Node.js v22 LTS (OpenSSL 3.x) 推导, 所有 API 行为以官方文档 `https://nodejs.org/api/crypto.html` 为准。*
