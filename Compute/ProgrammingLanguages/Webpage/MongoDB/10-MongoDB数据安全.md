# MongoDB 生产环境安全架构与高级防护策略深度学习文档

> 目标读者: 资深架构师 / Tech Lead
> 技术基线: MongoDB 6.0+ Enterprise / Node.js 20 LTS / Mongoose 8.x
> 核心理念: 纵深防御 (Defense in Depth) + 最小权限原则 (Principle of Least Privilege)

本篇不再讨论"改端口、设密码"级别的入门话题, 而是从网络边界隔离、身份认证矩阵、代码级注入防御、数据物理加密到合规性审计, 构建一套可以直接落地到金融级生产环境的 MongoDB 安全护城河.

---

## 1. 网络隔离

### 1.1 分片集群物理拓扑隔离

一个生产级分片集群 (Sharded Cluster) 在物理拓扑上天然具备三层结构, 每一层都应该拥有独立的网络可达性边界:

| 层级 | 组件 | 默认端口 | 网络可达性原则 |
|---|---|---|---|
| 路由层 | Mongos | 27017 | 仅允许应用服务器子网访问, 是整个集群唯一对外暴露的入口 |
| 数据层 | Mongod (Shard Replica Set) | 27018 | 仅允许 Mongos 节点与同 Shard 内的其他 Mongod 节点访问, 严禁应用直连 |
| 配置层 | Config Server Replica Set | 27019 | 仅允许 Mongos 与同 Config RS 内节点访问, 是集群元数据 (Chunk 分布, 路由表) 的唯一权威来源, 一旦泄露等同于拿到整个集群的"地图" |

设计原则是: 应用层永远只能看到 Mongos, 永远不应该持有任何 Shard 节点或 Config Server 节点的连接串. 这意味着在 VPC 网络规划阶段, 三层组件应当分别部署在不同的子网 (Subnet) 中, 并通过安全组 (Security Group) 或 NACL 强制单向访问关系: 应用子网 -> Mongos 子网 -> 数据子网, 禁止跳跃式访问与反向访问.

### 1.2 网络微隔离 (Micro-segmentation) 落地

仅有子网级别的隔离粒度太粗, 生产环境必须在主机防火墙层面做到端口级、IP 级的精细管控. 以下给出 `iptables` 与 `firewalld` 两套等价的落地模板.

**iptables 规则模板 (部署在 Mongos 节点):**

```bash
#!/usr/bin/env bash
# 文件名: harden_mongos_firewall.sh
# 用途: 仅放行应用服务器网段访问 27017, 默认拒绝一切

APP_SUBNET="10.20.30.0/24"      # 应用服务器子网
SSH_BASTION_IP="10.20.99.5/32"  # 跳板机单点 IP

# 清空已有规则, 设置默认策略为 DROP
iptables -F
iptables -P INPUT DROP
iptables -P FORWARD DROP

# 放行本地回环与已建立的连接
iptables -A INPUT -i lo -j ACCEPT
iptables -A INPUT -m state --state ESTABLISHED,RELATED -j ACCEPT

# 仅允许跳板机 SSH 访问
iptables -A INPUT -p tcp -s "$SSH_BASTION_IP" --dport 22 -j ACCEPT

# 仅允许应用子网访问 Mongos 27017
iptables -A INPUT -p tcp -s "$APP_SUBNET" --dport 27017 -j ACCEPT

# 显式静默集群内部端口, 任何来源访问 27018/27019 一律丢弃且不返回 RST, 避免端口扫描特征暴露
iptables -A INPUT -p tcp --dport 27018 -j DROP
iptables -A INPUT -p tcp --dport 27019 -j DROP

# 持久化规则 (CentOS/RHEL 系)
service iptables save
```

**firewalld 等价规则模板 (部署在 Mongod 数据节点):**

```bash
#!/usr/bin/env bash
# 文件名: harden_mongod_firewall.sh
# 用途: 数据节点仅信任 Mongos 与同复制集成员, 拒绝一切应用直连

# 创建独立的 zone 用于承载 MongoDB 集群内部流量
firewall-cmd --permanent --new-zone=mongo-internal
firewall-cmd --permanent --zone=mongo-internal --add-port=27018/tcp

# 将集群内部成员 IP 逐一加入信任源
for PEER_IP in 10.20.40.11 10.20.40.12 10.20.40.13 10.20.40.21 10.20.40.22; do
  firewall-cmd --permanent --zone=mongo-internal --add-source="${PEER_IP}/32"
done

# 默认 zone 拒绝一切 27018 流量, 仅 mongo-internal zone 内放行
firewall-cmd --permanent --zone=public --remove-port=27018/tcp 2>/dev/null

firewall-cmd --reload
firewall-cmd --list-all --zone=mongo-internal
```

两套规则共同的设计要点是: 数据节点与配置节点的端口对"非集群成员 IP"必须做到绝对静默, 而不仅仅是拒绝, 静默 (DROP 而非 REJECT) 能够避免攻击者通过 RST 包快速确认端口存活, 从而增加端口扫描与指纹识别的成本.

### 1.3 Service Mesh 拓扑加固

在 Kubernetes 容器化环境下, 直接在 Pod 内维护 iptables 规则的可维护性较差, 更工业化的做法是引入 Istio 等服务网格, 将 mTLS 与七层策略下沉到 Sidecar 代理层:

```yaml
# 文件名: mongodb-peer-authentication.yaml
# 用途: 强制 MongoDB 命名空间内所有流量必须使用 mTLS, 拒绝明文流量
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: mongodb-strict-mtls
  namespace: data-tier
spec:
  selector:
    matchLabels:
      app: mongodb
  mtls:
    mode: STRICT
---
# 七层授权策略: 仅允许携带特定 ServiceAccount 身份的工作负载访问 Mongos
apiVersion: security.istio.io/v1beta1
kind: AuthorizationPolicy
metadata:
  name: mongos-access-control
  namespace: data-tier
spec:
  selector:
    matchLabels:
      app: mongos
  action: ALLOW
  rules:
    - from:
        - source:
            principals: ["cluster.local/ns/app-tier/sa/order-service"]
      to:
        - operation:
            ports: ["27017"]
```

Istio 的 `PeerAuthentication` 在 Sidecar 层为 Pod 间通信自动签发短生命周期证书并强制双向校验身份, 相当于把第 2 章讲解的 mTLS 能力从应用代码中彻底剥离, 由基础设施统一托管, 同时 `AuthorizationPolicy` 提供了比 IP 白名单更细粒度的"身份白名单" — 即使攻击者拿到了某个 Pod 所在网段的 IP, 没有合法的 ServiceAccount 身份签名也无法通过校验.

---

## 2. 身份认证

### 2.1 认证机制对决

| 维度 | SCRAM-SHA-256 (内建) | LDAP (PLAIN) | Kerberos (GSSAPI) |
|---|---|---|---|
| 凭据存储位置 | MongoDB 自身 (盐值哈希) | 外部 LDAP 目录 | 外部 KDC (密钥分发中心) |
| 单点登录 (SSO) | 不支持, 每个数据库独立账号体系 | 部分支持, 依赖企业统一目录 | 原生支持, 票据可跨服务复用 |
| 凭据生命周期管理 | 需手动调用 `updateUser` 轮转 | 由企业 IAM 平台统一管理, 离职自动吊销 | 由 KDC 统一管理票据有效期, 默认数小时级自动过期 |
| 中间人攻击面 | 需配合 TLS 防止哈希重放 | 必须强制 TLS, 否则凭据明文暴露 | 票据本身具备时间戳防重放机制, 安全性更高 |
| 适用场景 | 中小规模、无统一身份平台的独立集群 | 已有企业 AD/LDAP 目录的传统企业 | 已有 Kerberos 域且对票据自动过期有强诉求的金融级场景 |

结论: 在已具备企业级身份平台的组织中, 应当优先选择 LDAP 或 Kerberos 做集中认证, 将凭据生命周期管理的职责从 DBA 转移给 IAM 团队, 这本身就是纵深防御的一环 — 离职流程与数据库权限自动联动, 避免"幽灵账号"长期存活.

### 2.2 双向 TLS 认证 (mTLS)

mTLS 在 MongoDB 中承担两个独立的角色: 应用客户端到 Mongos 的外部认证, 以及复制集成员之间的内部认证 (Internal Authentication).

**内部认证底层机制**: 当 `mongod.conf` 中配置 `security.clusterAuthMode: x509` 时, 复制集成员在建立心跳连接 (Heartbeat) 与 Oplog 同步连接时, 会互相校验对方证书的 Subject 字段是否落在同一个受信任的 CA 签发链下, 且证书的 Subject 中必须包含特定的 OU (Organizational Unit) 字段以标识"集群成员"身份, 任何无法通过该校验的连接请求会在 TLS 握手阶段直接被拒绝, 不会进入到后续的协议层处理, 从而保证即使攻击者拿到了数据节点的网络可达性, 没有合法证书也无法伪装成集群成员发起复制请求.

```ini
# 文件名: mongod.conf (数据节点片段)
# 用途: 启用集群内部 x.509 双向认证

net:
  tls:
    mode: requireTLS
    certificateKeyFile: /etc/mongodb/ssl/node.pem
    CAFile: /etc/mongodb/ssl/ca.pem
    allowInvalidCertificates: false
    allowInvalidHostnames: false

security:
  clusterAuthMode: x509
  authorization: enabled
```

### 2.3 权限矩阵 (RBAC)

严禁在任何业务连接串中使用内置 `root` 角色, 必须为每个微服务按照"该服务实际需要的最小操作集合"单独建立角色:

| 角色 (Role) | 适用服务 | 特权操作 (Privileges) | 作用域 (Resource) |
|---|---|---|---|
| `order_service_rw` | 订单服务 | `find`, `insert`, `update`, `remove` | `db: orders_db, collection: orders` |
| `order_service_readonly` | 订单报表 / BI 服务 | `find` | `db: orders_db, collection: orders` |
| `payment_service_rw` | 支付服务 | `find`, `insert`, `update` (禁止 `remove`, 资金记录不可物理删除) | `db: payment_db, collection: transactions` |
| `audit_log_writer` | 审计日志收集服务 | `insert` only (禁止 `update`/`remove`, 保证日志不可篡改) | `db: audit_db, collection: audit_events` |
| `cluster_monitor` | Prometheus / 监控采集器 | `clusterMonitor` (内建角色, 仅可读集群状态, 无数据访问权限) | `cluster resource` |
| `dba_user_admin` | DBA 团队人工操作账号 | `userAdmin`, `clusterManager` | `db: admin` (仅限堡垒机会话, 强制 MFA) |

```javascript
// 文件名: create-rbac-roles.js
// 用途: 在 mongosh 中创建上述最小权限角色示例 (以订单服务为例)
use admin;

db.createRole({
  role: "order_service_rw",
  privileges: [
    {
      resource: { db: "orders_db", collection: "orders" },
      actions: ["find", "insert", "update", "remove"]
    }
  ],
  roles: []
});

db.createUser({
  user: "svc_order_service",
  pwd: passwordPrompt(),
  roles: [{ role: "order_service_rw", db: "admin" }],
  mechanisms: ["SCRAM-SHA-256"]
});
```

### 2.4 连接池配置 (Node.js + Mongoose)

以下是工业级生产环境的完整连接代码, 包含 mTLS 证书配置、X.509 客户端认证、连接池生命周期事件监听与错误重连逻辑:

```javascript
// 文件名: db-connection.js
// 用途: 生产环境 Mongoose 连接, 启用 mTLS + X.509 客户端认证 + 连接池治理

const mongoose = require("mongoose");
const path = require("path");

const MONGO_URI =
  "mongodb://mongos-01.internal:27017,mongos-02.internal:27017/orders_db" +
  "?replicaSet=false" +
  "&authSource=$external" +
  "&authMechanism=MONGODB-X509" +
  "&tls=true" +
  "&retryWrites=true" +
  "&w=majority";

const connectionOptions = {
  tls: true,
  tlsCAFile: path.resolve(__dirname, "certs", "ca.pem"),
  tlsCertificateKeyFile: path.resolve(__dirname, "certs", "client-order-service.pem"),
  tlsAllowInvalidCertificates: false,
  tlsAllowInvalidHostnames: false,
  authSource: "$external",
  authMechanism: "MONGODB-X509",
  maxPoolSize: 50,
  minPoolSize: 5,
  maxIdleTimeMS: 30000,
  serverSelectionTimeoutMS: 5000,
  socketTimeoutMS: 45000,
  heartbeatFrequencyMS: 10000,
  retryWrites: true,
  retryReads: true,
};

let reconnectAttempts = 0;
const MAX_RECONNECT_ATTEMPTS = 10;
const RECONNECT_BASE_DELAY_MS = 1000;

async function connectWithRetry() {
  try {
    await mongoose.connect(MONGO_URI, connectionOptions);
    reconnectAttempts = 0;
  } catch (error) {
    reconnectAttempts += 1;
    if (reconnectAttempts > MAX_RECONNECT_ATTEMPTS) {
      console.error(
        `[MongoDB] 已达到最大重连次数 ${MAX_RECONNECT_ATTEMPTS}, 终止重连并触发告警`,
        error
      );
      process.exit(1);
    }
    const delay = RECONNECT_BASE_DELAY_MS * Math.pow(2, reconnectAttempts);
    console.error(
      `[MongoDB] 第 ${reconnectAttempts} 次连接失败, ${delay}ms 后重试`,
      error.message
    );
    setTimeout(connectWithRetry, delay);
  }
}

mongoose.connection.on("connected", () => {
  console.log("[MongoDB] 连接已建立, 连接池已就绪");
});

mongoose.connection.on("error", (error) => {
  console.error("[MongoDB] 连接发生错误:", error.message);
});

mongoose.connection.on("disconnected", () => {
  console.warn("[MongoDB] 连接已断开, 启动重连流程");
  connectWithRetry();
});

mongoose.connection.on("reconnectFailed", () => {
  console.error("[MongoDB] 驱动内置重连机制已耗尽");
});

process.on("SIGINT", async () => {
  try {
    await mongoose.connection.close();
    console.log("[MongoDB] 进程终止信号已捕获, 连接池已优雅关闭");
    process.exit(0);
  } catch (error) {
    console.error("[MongoDB] 关闭连接池时发生错误:", error.message);
    process.exit(1);
  }
});

module.exports = { connectWithRetry };
```

**协议握手开销定量分析**: TLS 1.3 相比 TLS 1.2 已将完整握手从 2-RTT 缩短至 1-RTT, 并支持 0-RTT 会话恢复, 但 mTLS 场景下服务端仍需额外校验客户端证书链与吊销状态 (CRL/OCSP), 这一校验环节是 CPU 密集型的非对称加密运算 (通常是 ECDSA P-256 签名验证). 在短连接 (Short-lived Connection) 场景下, 例如 Serverless 函数或未正确复用连接池的脚本任务, 每一次调用都会触发完整握手, 实测在 4 核虚拟机上, 单核每秒可完成的 mTLS 完整握手次数约为 800-1200 次量级 (取决于证书密钥长度与算法), 一旦并发短连接数超过此阈值, CPU 会迅速被握手运算占满, 而非被实际业务查询占满, 这也是为什么 `maxPoolSize`/`minPoolSize` 的合理配置与连接复用比单纯增加机器配置更能从根本上解决该瓶颈.

---

## 3. 注入防御

### 3.1 运算符注入 (Operator Injection)

MongoDB 的查询语言本身就是 BSON/JSON 文档, 这意味着如果应用层未经过滤就把外部输入直接当作 Query Object 的"值"传入, 攻击者传入的不再是一个普通字符串, 而是一个具备查询语义的运算符对象, 这是 NoSQL 注入与传统 SQL 字符串拼接注入在底层原理上的本质区别 — 不需要任何"拼接逃逸", 只需要请求体本身就是合法的 JSON.

**典型脆弱代码 (登录鉴权场景):**

```javascript
// 文件名: vulnerable-login.js (反面示例, 仅用于教学说明, 严禁用于生产)
// 漏洞点: req.body.password 未做类型与结构校验, 直接进入 Query Object

app.post("/login", async (req, res) => {
  const { username, password } = req.body;
  // 当攻击者传入 password = { "$ne": null } 时
  // 实际执行的查询变为: { username: "admin", password: { $ne: null } }
  // 即"密码字段不等于 null"恒为真, 鉴权被彻底绕过
  const user = await UserModel.findOne({ username, password });
  if (user) {
    return res.json({ token: issueToken(user) });
  }
  return res.status(401).json({ error: "Invalid credentials" });
});
```

同理, 在订单查询等场景中, 若时间范围参数未校验类型, 攻击者传入 `{ "$gt": "" }` 可以绕过时间过滤条件批量拉取全表数据, 而通过构造 `{ "$regex": "^A" }` 这类前缀正则并结合响应时间差异, 攻击者甚至可以在不依赖报错信息的情况下, 通过"时间盲注"逐字符猜解出敏感字段 (例如手机号、身份证号) 的真实内容, 这与 SQL 盲注的攻击范式在原理上完全一致, 只是载体从 SQL 语句换成了 BSON 表达式.

### 3.2 JavaScript 注入

`$where` 阶段允许在查询表达式中嵌入任意 JavaScript 代码, 这一特性在 MongoDB 内部的执行路径与普通的 BSON 表达式匹配完全不同: 普通查询运算符 (如 `$eq`, `$gt`) 由 C++ 编写的查询执行引擎直接在原生上下文中比对完成, 而 `$where` 表达式会触发引擎为该次查询单独拉起一个独立的 JavaScript V8 引擎上下文 (Context Switch), 将待匹配的每一篇文档反序列化注入到该上下文中逐条执行脚本求值, 这个上下文切换本身就是重量级操作, 攻击者只需要构造一个包含死循环或高强度运算的 `$where` 脚本, 即可让单次查询请求长时间占满一个 V8 执行线程, 进而引发 CPU 100% 的拒绝服务攻击, 在历史 CVE 记录中, 精心构造的 `$where` 脚本甚至可以逃逸沙箱触发远程代码执行.

**硬核规避手段: 在生产环境直接禁用服务端 JavaScript 执行能力:**

```ini
# 文件名: mongod.conf
# 用途: 彻底关闭 $where / mapReduce 等依赖 JS 引擎的特性, 从协议层杜绝该攻击面

security:
  javascriptEnabled: false
```

该参数生效后, 任何携带 `$where` 或 `db.eval()` 的请求会在查询解析阶段直接被引擎拒绝并返回错误, 而不会进入到 V8 上下文创建流程, 这是性价比最高的防御手段 — 绝大多数业务场景下 `$where` 都可以用标准聚合管道运算符等价替代, 关闭它几乎不影响正常业务.

### 3.3 代码级防御

Mongoose 的强类型 Schema 校验是抵御运算符注入的第一道防线, 其底层原理是: Mongoose 在执行 `find`/`findOne` 前会按照 Schema 声明的字段类型对查询条件做强制转型 (Cast), 如果某个字段被声明为 `String` 类型, 而传入的查询值是一个具备运算符语义的 Object, 类型转换会直接抛出 `CastError` 而非静默放行:

```javascript
// 文件名: secure-login.js
// 用途: 修复 3.1 节漏洞, 强制对外部输入做显式类型校验

const mongoose = require("mongoose");

const UserSchema = new mongoose.Schema({
  username: { type: String, required: true },
  passwordHash: { type: String, required: true },
});
const UserModel = mongoose.model("User", UserSchema);

app.post("/login", async (req, res) => {
  const { username, password } = req.body;

  // 第一道防线: 显式类型断言, 拒绝一切非 string 类型的输入
  if (typeof username !== "string" || typeof password !== "string") {
    return res.status(400).json({ error: "Invalid input type" });
  }

  try {
    // 第二道防线: 永远不要把外部明文密码直接放入 Query Object,
    // 而是先查出用户记录, 再用 bcrypt 等单向哈希算法在应用层比对
    const user = await UserModel.findOne({ username }).lean();
    if (!user) {
      return res.status(401).json({ error: "Invalid credentials" });
    }

    const isMatch = await bcrypt.compare(password, user.passwordHash);
    if (!isMatch) {
      return res.status(401).json({ error: "Invalid credentials" });
    }

    return res.json({ token: issueToken(user) });
  } catch (error) {
    console.error("[Auth] 登录鉴权异常:", error.message);
    return res.status(500).json({ error: "Internal server error" });
  }
});
```

对于原生聚合管道 (Aggregation Pipeline), 由于其不经过 Mongoose Schema 的自动转型流程, 必须对每一个外部传入的标识符做显式类型强转, 尤其是 `_id` 字段:

```javascript
// 文件名: secure-aggregation.js
// 用途: 聚合管道场景下的参数化构建与显式类型强转

const mongoose = require("mongoose");
const { ObjectId } = mongoose.Types;

async function getOrderSummary(rawUserId) {
  // 显式强转, 若 rawUserId 不是合法的 ObjectId 格式会直接抛出异常,
  // 而不是被引擎当作一个具备语义的运算符对象传入管道
  let userId;
  try {
    userId = new ObjectId(rawUserId);
  } catch (error) {
    throw new Error("Invalid userId format");
  }

  const pipeline = [
    { $match: { userId: userId } },
    {
      $group: {
        _id: "$status",
        totalAmount: { $sum: "$amount" },
        count: { $sum: 1 },
      },
    },
  ];

  try {
    return await mongoose.connection
      .collection("orders")
      .aggregate(pipeline)
      .toArray();
  } catch (error) {
    console.error("[Aggregation] 订单汇总查询异常:", error.message);
    throw error;
  }
}

module.exports = { getOrderSummary };
```

---

## 4. 字段加密

### 4.1 CSFLE 核心机制

客户端字段级加密 (Client-Side Field Level Encryption, CSFLE) 的核心逻辑是: 加密与解密动作完全发生在应用进程内部, 数据在离开应用、进入网络传输与落盘存储的整个生命周期中始终以密文形态存在 (BSON Binary Subtype 6), MongoDB Server 端 (无论是 `mongod` 进程本身, 还是拥有最高权限的 Root 账号, 甚至是 Oplog 复制流) 自始至终都只能看到密文, 没有任何途径在数据库侧还原出明文. 这意味着即便发生了 DBA 权限滥用、数据库被脱裤、或 Oplog 被旁路监听, 攻击者拿到的也只是无法解密的密文块.

### 4.2 KMS 组件联动拓扑

完整的加解密链路涉及五个组件的协同:

1. **应用层**: 调用驱动 API 写入/读取被标记为加密字段的文档.
2. **MongoDB 驱动 (Mongoose 底层依赖的 Node.js Driver)**: 识别 Schema 中声明的加密字段, 触发加解密流程.
3. **本地解密守护进程 (`mongocryptd` 或更现代的 `crypt_shared` 共享库)**: 负责解析查询/写入命令, 标注出哪些字段需要加密, 但其自身不持有任何密钥, 仅做"标注"工作.
4. **数据密钥 (Data Encryption Key, DEK)**: 实际用于加解密字段内容的对称密钥, DEK 本身又被主密钥 (Master Key) 加密后存储在专门的密钥库集合中.
5. **外部 KMS (如 AWS KMS / Local Key Provider)**: 持有主密钥, 负责对 DEK 进行包裹 (Wrap) 与解包 (Unwrap), 驱动每次需要使用 DEK 时都要请求 KMS 完成解包操作.

密钥轮转 (Key Rotation) 的标准流程是: 定期生成新的 DEK, 使用新 DEK 重新加密历史数据 (Re-encryption), 并在 KMS 侧将旧的 Master Key 标记为仅可解密、不可再用于加密新 DEK, 整个过程对业务层透明, 不需要修改应用代码.

### 4.3 Mongoose 自动加密

```javascript
// 文件名: csfle-connection.js
// 用途: 配置 Mongoose autoEncryption, 声明字段级加密 Schema

const mongoose = require("mongoose");
const crypto = require("crypto");

// 本地密钥提供方仅用于开发/测试环境演示, 生产环境必须替换为 AWS KMS / GCP KMS
const localMasterKey = crypto.randomBytes(96);

const kmsProviders = {
  local: {
    key: localMasterKey,
  },
};

const keyVaultNamespace = "encryption.__keyVault";

// 声明哪些字段使用何种算法加密:
// social_security_number 使用确定性加密 (Deterministic), 牺牲部分语义安全性换取"可被精确查询"
// 而像备注类自由文本字段则应使用随机加密 (Random), 安全性更高但完全不可被查询匹配
const encryptedFieldsMap = {
  "orders_db.customers": {
    fields: [
      {
        path: "social_security_number",
        bsonType: "string",
        algorithm: "AEAD_AES_256_CBC_HMAC_SHA_512-Deterministic",
        keyId: null, // 实际部署时填入预先创建好的 DEK UUID
      },
      {
        path: "internal_risk_notes",
        bsonType: "string",
        algorithm: "AEAD_AES_256_CBC_HMAC_SHA_512-Random",
        keyId: null,
      },
    ],
  },
};

const connectionOptions = {
  autoEncryption: {
    keyVaultNamespace,
    kmsProviders,
    encryptedFieldsMap,
    extraOptions: {
      // 生产环境推荐使用 crypt_shared 共享库替代独立的 mongocryptd 进程,
      // 降低额外进程管理与跨进程通信开销
      cryptSharedLibPath: "/usr/lib/mongo_crypt/mongo_crypt_v1.so",
    },
  },
  maxPoolSize: 20,
  minPoolSize: 2,
};

async function connectWithEncryption() {
  try {
    await mongoose.connect(
      "mongodb://mongos-01.internal:27017/orders_db",
      connectionOptions
    );
    console.log("[CSFLE] 字段级加密连接已建立");
  } catch (error) {
    console.error("[CSFLE] 加密连接建立失败:", error.message);
    throw error;
  }
}

module.exports = { connectWithEncryption };
```

**确定性加密 vs 随机加密的权衡**: 确定性加密 (Deterministic) 对相同明文始终产出相同密文, 因此可以支持精确匹配查询 (`$eq`) 与建立索引, 但这也意味着攻击者即便拿不到明文, 也可以通过观察密文的重复模式推断出"哪些记录的该字段值相同", 存在一定的频率分析攻击面; 随机加密 (Random) 对相同明文每次产出不同密文, 安全性更高, 但代价是完全无法在数据库侧被查询匹配或建立索引, 任何基于该字段的检索都必须把全部候选记录解密到应用层后再做内存过滤. 工程权衡的基本原则是: 身份证号、卡号这类需要被精确查询命中的高敏感字段使用确定性加密, 而风控备注、自由文本这类只需要存储无需检索的字段使用随机加密.

---

## 5. 静态加密

### 5.1 存储层加密

WiredTiger 存储引擎的透明加密机制工作在 Page 级别: 内存中的数据页在正常工作状态下是明文, 只有当该页因为 Checkpoint 刷盘或内存压力被换出 (Evict) 到磁盘文件时, 才会经过加密层处理, 写入磁盘的始终是密文. 这一机制的价值在于防御物理层面的数据裸奔风险 — 例如服务器硬盘被物理盗取、或云厂商的磁盘快照 (Snapshot) 被违规导出, 攻击者拿到的磁盘镜像在没有主密钥的情况下是不可读的乱码.

### 5.2 方案对比

| 维度 | Enterprise 原生加密 (AES-256-GCM/CBC + KMIP) | 社区版 + Linux LUKS 块设备加密 |
|---|---|---|
| 加密粒度 | WiredTiger Page 级, 引擎感知加密边界 | 整个块设备级, 文件系统层透明加密, 引擎无感知 |
| 性能损耗特征 | 借助 CPU AES-NI 指令集硬件加速, 单次 Page 加解密通常在微秒级, 实测对随机读写 QPS 的损耗约在 3%-8% 区间 (取决于工作集是否能命中内存 Buffer Pool) | LUKS 工作在 Device Mapper 层, 每一次磁盘 I/O 无论是否命中 WiredTiger 自身缓存都要经过一次块设备级加解密, 损耗通常高于原生方案, 在高随机写场景下可达 10%-20% |
| 内存页面抖动 | 加密仅发生在换出/换入边界, 内存 Buffer Pool 内仍是明文, 不额外增加页面抖动 | 块设备层加密对内存页面缓存策略不可见, 操作系统页缓存命中率可能因加密层引入的额外延迟而间接下降 |
| 密钥轮转复杂度 | 支持 KMIP 协议的密钥轮转, 由企业级密钥管理系统统一调度, 轮转粒度可到单个数据库 | LUKS 密钥轮转需要操作系统层介入 (`cryptsetup luksChangeKey`), 通常需要规划停机窗口, 难以做到业务无感 |
| 适用场景 | 金融级、对密钥生命周期管理有强合规诉求的生产集群 | 预算有限、社区版部署且能接受相对粗粒度密钥管理的场景 |

**性能损耗定量分析**: 在开启 AES-NI 硬件加速的现代 CPU 上 (Intel Ice Lake 及更新架构, 或对应代际的 AMD EPYC), AES-256-GCM 单核吞吐量可达 3-5 GB/s 量级, 这意味着对于绝大多数 OLTP 工作负载, 加解密本身的 CPU 开销几乎可以忽略不计, 真正的性能损耗主要来自于"内存 Buffer Pool 命中率下降"这一间接效应 — 当工作集大小超过 `wiredTigerCacheSizeGB` 配置的缓存容量时, 频繁的 Page 换入换出会触发更多次加解密运算, 此时损耗才会从 3% 量级抬升到两位数百分比, 因此控制 WiredTiger Cache 命中率是比单纯关注加密算法本身更关键的性能调优抓手.

### 5.3 内核加固

```bash
#!/usr/bin/env bash
# 文件名: kernel-hardening-for-mongodb.sh
# 用途: 保障物理内存安全与解密凭据不被换出的系统级加固

# 1. 禁用 Transparent Huge Pages (THP)
# 原因: THP 会导致内存碎片整理 (Compaction) 在后台异步触发,
# 这一过程会产生不可预测的延迟尖刺, 且 WiredTiger 官方明确建议关闭 THP 以保证延迟稳定性
echo never > /sys/kernel/mm/transparent_hugepage/enabled
echo never > /sys/kernel/mm/transparent_hugepage/defrag

# 2. 使用 mlock 防止包含解密凭据/主密钥的进程内存被换出到 swap 分区
# 原理: 一旦持有明文密钥的内存页被换出到磁盘 swap 分区,
# 即便上层做了静态加密, swap 文件本身大概率是明文落盘, 等同于密钥裸奔
# mongod 服务的 systemd unit 中应配置:
#   LimitMEMLOCK=infinity
# 并在 mongod.conf 中确认:
#   processManagement.fork: false (由 systemd 接管进程, 避免 fork 后丢失 mlock 属性继承)

# 3. 调整 fs.file-max, 避免高并发连接场景下因文件描述符耗尽引发拒绝服务
sysctl -w fs.file-max=2097152
echo "fs.file-max=2097152" >> /etc/sysctl.conf

sysctl -p
```

---

## 6. 合规审计

### 6.1 安全反模式

最经典的灾难案例是将 `net.bindIp` 错误配置为 `0.0.0.0`, 同时云厂商安全组未配置任何白名单限制, 这意味着 MongoDB 实例直接暴露在公网, 历史上大规模勒索软件曾对全网 27017 端口做自动化扫描, 一旦发现未鉴权的开放实例, 在数分钟内即可完成清空全部集合、写入勒索信文档的自动化攻击链, 整个过程不需要任何漏洞利用, 只是单纯利用了"无认证 + 公网可达"这一配置失误.

正确的拓扑应当是: MongoDB 实例的 `net.bindIp` 仅绑定到内网网卡地址, 集群整体部署在 VPC 私有子网内, 不分配公网 IP, 任何人工运维访问都必须经过跳板机 (Bastion Host), 跳板机自身启用 MFA 与会话审计录像, 且跳板机到数据库的网络路径仍然遵循第 1 章的微隔离原则.

### 6.2 日志与 Oplog 脱敏

将 `systemLog.verbosity` 开到最高级别 (Level 5) 用于排障是常见的运维误操作, 但这一行为存在严重的合规风险: 高 verbosity 级别下, MongoDB 会将完整的查询参数 (包括认证阶段的密码明文、业务请求中的身份证号等敏感 BSON 字段) 原样记录进系统日志文件, 一旦日志文件的访问权限管理不到位, 或日志被采集进集中式日志平台且未做脱敏, 等同于在审计链路之外又开辟了一条敏感数据泄露通道.

```ini
# 文件名: mongod.conf
# 用途: 启用客户端日志脱敏, 防止敏感 BSON 字段被冲刷进物理日志文件

security:
  redactClientLogData: true

systemLog:
  verbosity: 1
  destination: file
  path: /var/log/mongodb/mongod.log
  logRotate: reopen
```

`security.redactClientLogData` 启用后, 日志中原本记录完整查询条件的位置会被替换为脱敏占位符, 仅保留操作类型、耗时、命中索引等不涉及具体业务数据的元信息, 在排障可用性与合规安全性之间取得平衡.

针对 Oplog 侧信道攻击的防御思路是: Oplog 本质上是一份完整的写操作流水, 即便业务字段本身被 CSFLE 加密, 攻击者依然可以通过分析 Oplog 中写操作的时间分布、文档大小变化趋势、集合访问频率指纹, 推断出业务侧的某些行为模式 (例如大促时段的下单峰值), 因此 Oplog 所在的复制集同样必须纳入与主数据节点同等级别的网络隔离与访问审计范围, 不能因为"内容已加密"就放松对 Oplog 访问权限的管控.

### 6.3 审计日志配置

```ini
# 文件名: mongod.conf
# 用途: 启用结构化审计日志, 仅记录关键事件以避免全量审计导致的 I/O 崩溃

auditLog:
  destination: file
  format: JSON
  path: /var/log/mongodb/audit.json
  filter: '{
    "$or": [
      { "atype": "authCheck", "param.command": { "$in": ["dropDatabase", "dropCollection", "createUser", "dropUser", "grantRolesToUser"] } },
      { "atype": "authenticate", "result": { "$ne": 0 } },
      { "atype": { "$in": ["createRole", "updateRole", "dropRole", "grantPrivilegesToRole"] } }
    ]
  }'
```

该过滤表达式的设计原则是: 只捕获三类高价值事件 — 关键 DDL 操作 (删库删表)、认证失败事件 (`result` 不等于 0 即代表登录失败, 是暴力破解的核心信号源)、以及权限体系本身的变更事件, 而对海量的常规 `find`/`insert` 读写操作不做全量审计, 这样既能满足合规审计对"谁在什么时间做了什么高危操作"的追溯诉求, 又避免了全量审计在高 QPS 集群上引发的磁盘 I/O 打满与审计日志文件体积爆炸式增长问题.

---

## 7. 附录

### 7.1 检测指令

```javascript
// 在 mongosh 中执行: 捕获当前正在运行的全表扫描操作
db.currentOp({
  "active": true,
  "secs_running": { "$gte": 3 },
  "planSummary": "COLLSCAN"
});

// 查询 system.profile 集合, 定位历史慢查询中是否存在异常的 SORT_KEY_GENERATOR 阶段
// (该阶段往往意味着排序字段未命中索引, 是注入攻击或恶意扫描的典型副作用特征)
db.system.profile.find({
  "millis": { "$gt": 1000 },
  "execStats.stage": "SORT_KEY_GENERATOR"
}).sort({ ts: -1 }).limit(20);
```

### 7.2 应急脚本

```javascript
// 文件名: incident-response.js
// 用途: 识别异常 client IP/appName 并自动执行 killOp 与防火墙隔离

const { MongoClient } = require("mongodb");
const { exec } = require("child_process");
const util = require("util");
const execAsync = util.promisify(exec);

const ADMIN_URI = "mongodb://admin-svc-account:27017/admin?authSource=$external&authMechanism=MONGODB-X509&tls=true";

// 阈值: 单个来源 IP 在统计窗口内的活跃操作数超过此值视为洪流攻击
const SUSPICIOUS_OP_THRESHOLD = 50;

// 白名单: 已知合法的内部服务 appName, 不在隔离范围内
const TRUSTED_APP_NAMES = new Set(["order-service", "payment-service", "reporting-service"]);

async function isolateMaliciousIp(ip) {
  try {
    // 调用基础设施侧防火墙脚本对该 IP 执行临时封禁, 由运维团队提前部署好对应的脚本入口
    const { stdout, stderr } = await execAsync(`/opt/security/block_ip.sh ${ip}`);
    console.log(`[Isolation] 已隔离恶意 IP ${ip}:`, stdout.trim());
    if (stderr) {
      console.warn(`[Isolation] 隔离脚本产生警告输出:`, stderr.trim());
    }
  } catch (error) {
    console.error(`[Isolation] 隔离 IP ${ip} 失败:`, error.message);
  }
}

async function detectAndMitigate() {
  let client;
  try {
    client = new MongoClient(ADMIN_URI, {
      tls: true,
      authSource: "$external",
      authMechanism: "MONGODB-X509",
    });
    await client.connect();

    const adminDb = client.db("admin");
    const currentOpResult = await adminDb.command({ currentOp: 1, active: true });

    const ipOperationCount = new Map();

    for (const op of currentOpResult.inprog) {
      const clientInfo = op.client || "";
      const appName = op.appName || "unknown";
      const opId = op.opid;

      if (TRUSTED_APP_NAMES.has(appName)) {
        continue;
      }

      const ip = clientInfo.split(":")[0];
      if (!ip) {
        continue;
      }

      const currentCount = ipOperationCount.get(ip) || 0;
      ipOperationCount.set(ip, currentCount + 1);

      if (currentCount + 1 > SUSPICIOUS_OP_THRESHOLD) {
        try {
          await adminDb.command({ killOp: 1, op: opId });
          console.log(`[Mitigation] 已终止来自可疑 IP ${ip} 的操作, opid=${opId}`);
        } catch (killError) {
          console.error(`[Mitigation] 终止操作 ${opId} 失败:`, killError.message);
        }
      }
    }

    for (const [ip, count] of ipOperationCount.entries()) {
      if (count > SUSPICIOUS_OP_THRESHOLD) {
        await isolateMaliciousIp(ip);
      }
    }
  } catch (error) {
    console.error("[Detection] 应急检测流程发生异常:", error.message);
  } finally {
    if (client) {
      await client.close();
    }
  }
}

detectAndMitigate();
```

该脚本的核心逻辑是以 `appName` 白名单作为第一道过滤, 排除已知合法的内部微服务, 再对剩余连接按来源 IP 聚合统计当前活跃操作数, 一旦超过阈值即判定为洪流攻击或暴力破解行为, 依次执行 `killOp` 中断当前恶意操作与调用外部防火墙脚本做 IP 级隔离, 形成"检测 -> 阻断 -> 隔离"的完整应急闭环.
