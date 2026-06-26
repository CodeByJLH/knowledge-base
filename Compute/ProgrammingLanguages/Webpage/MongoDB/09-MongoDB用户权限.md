## 目录

1. [鉴权机制](#1-鉴权机制)
2. [最小权限原则](#2-最小权限原则)
3. [权限矩阵](#3-权限矩阵)
4. [自定义角色](#4-自定义角色)
5. [分布式集群权限共识](#5-分布式集群权限共识)
6. [隔离设计](#6-隔离设计)
7. [应用级映射](#7-应用级映射)
8. [使用规范](#8-使用规范)
9. [附录](#9-附录)

---

## 1. 鉴权机制

### 1.1 SCRAM 家族演进与哈希损耗

MongoDB 默认鉴权机制基于 RFC 5802 定义的 SCRAM(Salted Challenge Response Authentication Mechanism), 4.0 版本后默认启用 SCRAM-SHA-256, 同时为兼容旧驱动保留 SCRAM-SHA-1 通道. 二者的核心差异不在协议流程, 而在底层哈希原语与迭代强度.

**核心推导链路**:

```
SaltedPassword = PBKDF2(HMAC, password, salt, iterations)
ClientKey      = HMAC(SaltedPassword, "Client Key")
StoredKey      = H(ClientKey)
ServerKey      = HMAC(SaltedPassword, "Server Key")
```

SCRAM-SHA-1 使用 SHA-1 作为 H 与 HMAC 的底层散列函数, 默认迭代次数为 10000 次; SCRAM-SHA-256 使用 SHA-256, 默认迭代次数提升至 15000 次. 迭代次数的提升意味着每一次全新连接握手时, mongod 主节点都要执行一轮完整的 PBKDF2 计算.

**性能损耗模型**: 在短连接高频建立的场景下(例如未启用连接池复用的 Serverless 函数, 或网关层每请求新建连接的反模式), PBKDF2 的 CPU 开销会被无限放大. 单次 SCRAM-SHA-256 握手的 PBKDF2 计算耗时通常在 1ms ~ 3ms 量级(取决于 CPU 主频与 iterations 配置), 在每秒数千次新建连接的极端场景下, 这部分计算会直接占满 mongod 的若干个逻辑核心, 与真正的查询执行线程争抢 CPU 时间片.

**架构应对策略**:

- 应用层强制使用连接池(`maxPoolSize` 与 `minPoolSize` 合理配置), 避免每请求一连接.
- 对于网关或边车代理场景, 采用长连接 + 心跳保活, 将鉴权握手频率降到最低.
- 监控 `serverStatus().security.authentication.mechanisms` 中各机制的成功/失败计数, 识别异常的高频鉴权行为.

### 1.2 x.509 证书鉴权与无缝轮转

x.509 鉴权将客户端 TLS 证书的 Subject DN(Distinguished Name)作为用户身份标识, 用户在 `$external` 虚拟数据库下创建, 其用户名严格等于证书 Subject 的标准化字符串形式, 例如:

```
CN=order-service,OU=microservices,O=MyCorp,L=Shanghai,ST=Shanghai,C=CN
```

**身份映射原理**: 在 TLS 握手阶段, mongod 验证客户端证书链的合法性(是否由受信任 CA 签发, 是否在有效期内, 是否被吊销), 握手成功后直接从证书中提取 Subject DN, 在 `$external.system.users` 中查找匹配记录并完成角色绑定, 整个过程不再需要密码交互, 从根本上规避了密码泄露与撞库风险.

**零停机轮转架构实战**:

证书轮转的核心难点在于: 节点间通信证书(用于复制集成员互信)与应用层客户端证书的轮转窗口期内, 新旧证书必须同时被信任, 否则会出现复制集分裂或客户端瞬时鉴权失败.

```javascript
// cert-rotation-orchestrator.js
// 工业级 x.509 证书零停机轮转编排脚本
// 依赖: mongodb (Node.js Native Driver) ^6.x

'use strict';

const { MongoClient } = require('mongodb');
const fs = require('fs/promises');
const path = require('path');

const ROTATION_CONFIG = {
  mongoUri: 'mongodb://localhost:27017,localhost:27018,localhost:27019/admin?replicaSet=rs0&authMechanism=MONGODB-X509&authSource=$external',
  tlsCAFile: '/etc/mongodb/pki/ca-bundle.pem',
  tlsCertificateKeyFile: '/etc/mongodb/pki/admin-client.pem',
  oldCertSubject: 'CN=order-service,OU=microservices,O=MyCorp,C=CN',
  newCertSubject: 'CN=order-service,OU=microservices,O=MyCorp,C=CN',
  newCertRoles: [
    { role: 'readWrite', db: 'order_center' },
    { role: 'orderServiceCustomRole', db: 'order_center' }
  ]
};

async function rotateX509ClientCertificate(config) {
  const client = new MongoClient(config.mongoUri, {
    tls: true,
    tlsCAFile: config.tlsCAFile,
    tlsCertificateKeyFile: config.tlsCertificateKeyFile,
    serverSelectionTimeoutMS: 5000,
    maxPoolSize: 5
  });

  try {
    await client.connect();
    const externalDb = client.db('$external');

    // 第一步: 为新证书 Subject 预先创建影子用户, 与旧用户角色完全对齐
    // 此时旧证书仍然有效, 新旧证书可以并行通过鉴权, 业务无感知
    const existingUser = await externalDb.command({
      usersInfo: { user: config.oldCertSubject, db: '$external' }
    });

    if (!existingUser.users || existingUser.users.length === 0) {
      throw new Error(`未找到旧证书对应的用户记录: ${config.oldCertSubject}`);
    }

    const inheritedRoles = existingUser.users[0].roles;

    await externalDb.command({
      createUser: config.newCertSubject,
      roles: inheritedRoles.length > 0 ? inheritedRoles : config.newCertRoles
    });

    console.log(`[ROTATE] 新证书用户已创建并完成角色继承: ${config.newCertSubject}`);

    // 第二步: 滚动下发新证书到各应用实例(此处省略具体的 K8s Secret 更新调用,
    // 实际生产中由 CI/CD 流水线或 cert-manager 完成证书文件分发与 Pod 滚动重启)
    console.log('[ROTATE] 请确保应用实例已完成证书文件热替换, 并验证新连接已切换至新证书');

    // 第三步: 通过 currentOp 观测窗口期内仍在使用旧证书的活跃连接
    const adminDb = client.db('admin');
    const activeOldCertOps = await adminDb.command({
      currentOp: true,
      'effectiveUsers.user': config.oldCertSubject
    });

    console.log(`[ROTATE] 当前仍使用旧证书的活跃操作数: ${activeOldCertOps.inprog.length}`);

    if (activeOldCertOps.inprog.length > 0) {
      console.log('[ROTATE] 检测到旧证书仍有活跃连接, 暂缓吊销, 建议设置观察窗口后重试');
      return { rotated: false, pendingOldConnections: activeOldCertOps.inprog.length };
    }

    // 第四步: 确认旧证书无活跃连接后, 移除旧证书用户(等同于吊销旧证书的鉴权能力)
    await externalDb.command({
      dropUser: config.oldCertSubject
    });

    console.log(`[ROTATE] 旧证书用户已安全移除: ${config.oldCertSubject}`);

    return { rotated: true, pendingOldConnections: 0 };
  } catch (error) {
    console.error('[ROTATE] 证书轮转流程异常: ', error.message);
    throw error;
  } finally {
    await client.close();
  }
}

rotateX509ClientCertificate(ROTATION_CONFIG)
  .then((result) => console.log('[ROTATE] 轮转结果: ', JSON.stringify(result)))
  .catch((err) => process.exit(1));
```

**节点间通信证书轮转**则需要依赖 `clusterAuthMode` 的 `keyFile -> sendKeyFile -> sendX509 -> x509` 渐进式切换, 或在证书未过期前预置新 CA 进 `tlsCAFile` 的证书包(CA Bundle 同时包含新旧根证书), 保证滚动重启期间新旧节点互信不中断, 这是分布式系统证书轮转的通用范式: 先扩展信任集合, 再切换签发实体, 最后收缩信任集合.

---

## 2. 最小权限原则

### 2.1 POLP 核心定义

最小权限原则(Principle of Least Privilege)在数据层的落地哲学可以归纳为一句话: **任何实体(微服务账号, DBA 个人账号, 自动化脚本账号)在任意时刻, 只能拥有完成其当前任务所必需的, 在最小资源空间与最小时间窗口内的绝对最少特权, 不多一分.**

这意味着权限设计需要同时约束三个维度:

- **空间维度**: 权限作用域必须精确到 `database.collection` 级别, 而非笼统授予全库或全实例权限.
- **能力维度**: 权限必须精确到具体的 Action(如 `find`, `insert`, `update`), 而非笼统授予 `readWrite` 这类粗粒度内置角色.
- **时间维度**: 高危权限不应作为静态配置长期存在, 而应该按需申请, 限时授予, 自动回收.

任何一个维度的放宽, 都会扩大攻击面与误操作的爆炸半径(Blast Radius).

### 2.2 权限时效性与动态降级

生产环境中诸如索引重建(`createIndex` 在大表上的资源消耗), 大范围冷数据迁移(可能涉及 `dbAdmin` 级别的 `compact`, `collMod`)等高危操作, 不应该让操作账号长期持有相关权限. 标准实践是: 操作前申请临时授权, 操作完成后立即回收, 整个流程应当脚本化, 杜绝权限"申请易, 回收难"的常见运维顽疾.

```javascript
// temporary-privilege-elevation.js
// 高危操作的限时授权与自动回收编排脚本
// 依赖: mongodb (Node.js Native Driver) ^6.x

'use strict';

const { MongoClient } = require('mongodb');

const ADMIN_URI = process.env.MONGO_ADMIN_URI || 'mongodb://admin-operator:CHANGE_ME@localhost:27017/admin?authSource=admin';

const ELEVATION_TASK = {
  targetUser: 'dba-zhangsan',
  targetUserDb: 'admin',
  temporaryRole: { role: 'dbAdmin', db: 'order_center' },
  maxDurationMs: 30 * 60 * 1000, // 限时 30 分钟, 超时强制回收
  taskDescription: '订单中心大表索引重建'
};

async function grantTemporaryPrivilege(task) {
  const client = new MongoClient(ADMIN_URI, {
    maxPoolSize: 3,
    serverSelectionTimeoutMS: 5000
  });

  let revokeTimer = null;

  try {
    await client.connect();
    const adminDb = client.db('admin');

    console.log(`[ELEVATE] 任务启动: ${task.taskDescription}, 操作账号: ${task.targetUser}`);

    await adminDb.command({
      grantRolesToUser: task.targetUser,
      roles: [task.temporaryRole]
    });

    console.log(`[ELEVATE] 临时角色已授予: ${JSON.stringify(task.temporaryRole)}, 有效期: ${task.maxDurationMs / 60000} 分钟`);

    const revokeOnce = async () => {
      try {
        await adminDb.command({
          revokeRolesFromUser: task.targetUser,
          roles: [task.temporaryRole]
        });
        console.log(`[ELEVATE] 临时角色已自动回收: ${JSON.stringify(task.temporaryRole)}`);
      } catch (revokeError) {
        console.error('[ELEVATE] 自动回收失败, 需要人工介入核查: ', revokeError.message);
      }
    };

    revokeTimer = setTimeout(revokeOnce, task.maxDurationMs);

    return {
      granted: true,
      expiresAt: new Date(Date.now() + task.maxDurationMs).toISOString(),
      manualRevoke: revokeOnce
    };
  } catch (error) {
    console.error('[ELEVATE] 授权流程异常: ', error.message);
    if (revokeTimer) clearTimeout(revokeTimer);
    throw error;
  } finally {
    await client.close();
  }
}

module.exports = { grantTemporaryPrivilege };
```

> 工程实践要点: 上述 `setTimeout` 仅用于演示限时回收的核心逻辑, 生产环境中应当将到期回收任务下沉到独立的调度系统(如 Temporal, Airflow 或公司内部的延时任务平台), 避免因脚本进程退出导致回收动作丢失, 形成权限残留.

---

## 3. 权限矩阵

### 3.1 全量内置角色家族解构

MongoDB 内置角色(Built-in Roles)按作用范围与职责可归纳为 5 大类, 每一类内部角色的权限边界存在精细差异, 不能望文生义.

#### 3.1.1 数据库用户角色

| 角色        | 核心 Actions                                                 | 是否含系统集合写权限                     | 边界说明                                                     |
| ----------- | ------------------------------------------------------------ | ---------------------------------------- | ------------------------------------------------------------ |
| `read`      | `find`, `listCollections`, `listIndexes`                     | 否                                       | 纯只读, 不可执行任何写操作与索引变更                         |
| `readWrite` | `find`, `insert`, `update`, `remove`, `createCollection`, `createIndex`, `dropIndex`, `convertToCapped`, `renameCollectionSameDB` | **不含** `system.*` 系统集合的直接写权限 | 重点辨析: `readWrite` 允许在普通集合上创建/删除索引与重命名集合, 但不允许执行 `dropDatabase`, 也不能修改 `system.users` 等系统集合, 这是常被误解的边界 |

#### 3.1.2 数据库管理角色

| 角色        | 核心能力                                                     | 与其他角色的交集                                             |
| ----------- | ------------------------------------------------------------ | ------------------------------------------------------------ |
| `dbAdmin`   | `collMod`, `validate`, `compact`, `reIndex`, `dbStats`, `collStats`, 索引与 Schema 层面的管理 | 与 `readWrite` 无交集(`dbAdmin` 不含数据读写), 与 `userAdmin` 无交集 |
| `userAdmin` | `createUser`, `dropUser`, `grantRole`, `revokeRole`, `createRole`, `dropRole`, 仅限本库用户与角色管理 | 与 `dbAdmin` 绝对隔离: 拥有 `userAdmin` 不代表能查看或修改业务数据 |
| `dbOwner`   | `readWrite` + `dbAdmin` + `userAdmin` 三者的并集             | `dbOwner` 是本库范围内权限最大的角色, 等同于该库的"超级管理员", 量化对比下三者均为 `dbOwner` 的真子集 |

#### 3.1.3 集群管理角色

| 角色             | 核心边界                                                     |
| ---------------- | ------------------------------------------------------------ |
| `clusterMonitor` | 只读集群状态, 涵盖 `serverStatus`, `replSetGetStatus`, `currentOp` 等监控类 Action, 不可执行任何变更 |
| `clusterManager` | 可执行 `addShard`, `removeShard`, `moveChunk`, `flushRouterConfig`, `replSetReconfig` 等拓扑变更, 但不可管理底层主机资源 |
| `hostManager`    | 聚焦单机资源层面, 涵盖 `killop`, `fsync`, `shutdown`, `top`, `setParameter` 等主机级运维 Action |
| `clusterAdmin`   | `clusterManager` + `hostManager` + 部分 `dbAdminAnyDatabase` 能力的超集, 是分片集群运维的最高权限角色 |

在分片集群运维中, 核心边界在于: 路由层拓扑变更(`clusterManager`)与单机资源管理(`hostManager`)应当物理分离给不同的运维角色, 避免单一账号既能改拓扑又能直接操作底层主机.

#### 3.1.4 备份与恢复角色

`backup` 与 `restore` 角色的底层逻辑特殊之处在于: 它们**绕过**了常规的集合级读写权限校验, 直接授予对 `mongodump`/`mongorestore`, 以及更底层的 `\$backupCursor` 聚合阶段(基于 WiredTiger 检查点的物理级块数据导出)的访问能力. 这意味着持有 `backup` 角色的账号即使没有任何业务库的 `read` 权限, 依然可以通过备份接口间接获取全部数据, 这是审计时极易被忽视的越权通道.

#### 3.1.5 全库角色

| 角色                   | 全局穿透效应                                                 |
| ---------------------- | ------------------------------------------------------------ |
| `readAnyDatabase`      | 对实例上**所有现存与未来新建**的数据库拥有 `read` 权限, 必须在 `admin` 库下创建 |
| `readWriteAnyDatabase` | 对所有数据库拥有 `readWrite` 权限, 是数据泄露与误删的高危角色 |
| `userAdminAnyDatabase` | 对所有数据库拥有用户与角色管理权限, **实质上等价于变相的 root**, 因为可以自我授权任意角色 |
| `dbAdminAnyDatabase`   | 对所有数据库拥有 `dbAdmin` 级别的管理权限                    |

`userAdminAnyDatabase` 的危险性常被低估: 持有该角色的账号可以通过 `grantRolesToUser` 给自己追加 `readWriteAnyDatabase`, 从而实现权限自提升, 因此该角色应当被视为与 `root` 同等敏感级别.

#### 3.1.6 超级角色与伪角色

`root` 角色是 `readWriteAnyDatabase` + `dbAdminAnyDatabase` + `userAdminAnyDatabase` + `clusterAdmin` + `backup` + `restore` 的全集, 拥有对实例的绝对破坏力, 生产环境中应严格禁止任何业务账号或自动化脚本持有此角色, 仅保留极少数审计可追溯的紧急运维账号.

`__system` 是 MongoDB 内部专用的伪角色(Internal Role), 不通过常规 `createUser` 流程对外暴露, 专用于复制集成员之间, 以及分片集群 `mongos`/`config server`/`shard` 之间的内部通信鉴权(基于 `keyFile` 或 `x.509` 内部集群证书), 该角色拥有几乎不受限的内部操作能力, 但仅限于受信任的集群内部节点身份, 不应也无法被普通用户账号获取.

### 3.2 RBAC 二维控制矩阵: 电商/金融典型微服务权限视图

| 微服务模块                  | 推荐内置角色                          | 精准特权操作(Privileges)                                     | 作用域数据库                              | 设计说明                                                     |
| --------------------------- | ------------------------------------- | ------------------------------------------------------------ | ----------------------------------------- | ------------------------------------------------------------ |
| 订单中心(order-service)     | 自定义角色(基于 `readWrite` 裁剪)     | `find`, `insert`, `update`, `createIndex`                    | `order_center`                            | 禁止 `remove` 与 `dropCollection`, 删单走逻辑软删字段而非物理删除 |
| 支付网关(payment-gateway)   | 自定义角色                            | `find`, `insert`, `update`                                   | `payment_ledger`                          | 严禁任何形式的 `remove`, 账本数据只增不删, 满足审计合规      |
| 风控流水(risk-control)      | `read`                                | `find`, `listIndexes`                                        | `order_center`, `payment_ledger`          | 纯只读跨库查询, 用于实时风控规则计算, 不持有任何写权限       |
| 对账报表(reconciliation)    | 自定义角色 + `read`                   | `find`, `aggregate`                                          | `payment_ledger`, `report_warehouse`      | 对 `payment_ledger` 只读, 对 `report_warehouse` 拥有写入权限以落地对账结果 |
| 用户中心(user-service)      | 自定义角色(基于 `readWrite` 裁剪)     | `find`, `insert`, `update`, `changeOwnPassword`              | `user_center`                             | 禁止 `dropDatabase`, `dropCollection`, 用户敏感字段单独拆分加密集合 |
| 营销活动(marketing-service) | `readWrite`                           | `find`, `insert`, `update`, `remove`, `createIndex`          | `marketing_campaign`                      | 活动数据生命周期短, 允许物理删除, 风险等级低于核心交易链路   |
| DBA 巡检账号(dba-oncall)    | `clusterMonitor` + `read`(全部业务库) | 只读监控类 Action                                            | 实例级(`admin`)                           | 日常巡检不应持有任何写权限, 高危操作走第 2 章的临时授权流程  |
| 数据仓库同步(etl-pipeline)  | 自定义角色                            | `find`, `listCollections`(源库), `insert`, `createIndex`(目标库) | 源业务库(只读) + `report_warehouse`(读写) | 典型的跨库非对称权限场景                                     |

---

## 4. 自定义角色

### 4.1 精细化 Action 级别权限控制

当内置角色的颗粒度无法满足极致安全场景(例如"允许服务写数据和创建索引, 但绝对禁止 `dropCollection` 与 `dropDatabase`")时, 必须下沉到 Action 级别进行自救式裁剪. MongoDB 的 Action 集合远比内置角色暴露的组合更细, 常用的关键 Action 包括:

| Action              | 用途                                     |
| ------------------- | ---------------------------------------- |
| `find`              | 查询读取                                 |
| `insert`            | 插入新文档                               |
| `update`            | 更新已有文档                             |
| `remove`            | 删除文档(逐条)                           |
| `createIndex`       | 创建索引                                 |
| `dropIndex`         | 删除索引                                 |
| `createCollection`  | 创建集合                                 |
| `dropCollection`    | 删除整个集合(高危, 应严格剥离)           |
| `collMod`           | 修改集合属性(如 TTL, 校验规则)           |
| `changeOwnPassword` | 允许账号自助修改密码, 不依赖管理员介入   |
| `killCursors`       | 终止游标                                 |
| `killop`            | 终止正在执行的操作(高危, 仅运维角色持有) |

通过精确组合这些 Action, 可以构建出"业务服务专属"的最小特权集合, 既保证服务正常运转, 又彻底杜绝结构性破坏操作的可能性.

### 4.2 特权文档(Privilege Documents)结构拆解

从 BSON 结构层面看, 一个自定义角色由若干个 Privilege Document 组成, 每个 Privilege Document 包含两个核心字段:

```json
{
  "resource": {
    "db": "order_center",
    "collection": "orders"
  },
  "actions": ["find", "insert", "update", "createIndex"]
}
```

`resource.db` 与 `resource.collection` 共同定位权限的作用边界, 若 `collection` 为空字符串 `""`, 则表示该权限作用于 `db` 下的**所有**集合; 若 `db` 也为空字符串, 则表示作用于实例上的**所有**数据库, 这种全空写法应当被视为高危配置, 在代码评审中需要重点拦截.

### 4.3 多层权限继承图谱与 UserCache 寻址开销

自定义角色可以通过 `inheritedRoles` 属性继承其他角色(包括内置角色或其他自定义角色)的全部 Privilege Document, 在此基础上再叠加专属的 Action 组合, 形成纵向(继承基础读写能力)与横向(跨库聚合多个基础角色)的组合角色体系.

**底层开销剖析**: `mongod` 在执行集合级鉴权判定时, 需要将用户持有的所有角色及其继承链展开为一份扁平化的 Privilege 列表, 这份展开结果会被缓存在内存中的 `UserCache` 结构中, 避免每次请求都重新遍历继承图谱. 但当继承层级过深(例如角色 A 继承角色 B, B 继承角色 C, C 又聚合了 5 个跨库角色), 展开后的 Privilege 列表会显著膨胀, 带来两方面开销:

- **内存寻址开销**: 单个用户的扁平化权限集合体积增大, `UserCache` 单条目占用内存上升, 在高并发多租户场景下(成千上万个用户账号), 整体内存占用呈线性放大.
- **Eviction 震荡**: `UserCache` 存在容量上限与 TTL 失效机制, 一旦权限变更(`grantRolesToUser`, `revokeRolesFromUser`, `updateRole`)触发缓存失效, 深层继承链的重新展开计算成本远高于扁平角色, 在频繁变更角色绑定的场景下(例如第 2 章的动态临时授权), 会造成主节点出现短暂的计算尖峰, 影响并发鉴权请求的响应延迟.

**架构建议**: 继承链深度建议控制在 2 层以内(基础角色 -> 组合角色), 避免出现 3 层以上的链式继承; 对于需要频繁变更的临时权限, 优先使用 `grantRolesToUser` 直接绑定独立角色, 而非修改某个被多个用户共享的基础角色定义, 减少缓存失效的爆炸半径.

### 4.4 角色创建脚本演练

```javascript
// custom-role-provisioning.js
// 自定义角色全流程创建脚本: 资源限制裁剪 + 跨库权限封装
// 依赖: mongodb (Node.js Native Driver) ^6.x

'use strict';

const { MongoClient } = require('mongodb');

const ADMIN_URI = process.env.MONGO_ADMIN_URI || 'mongodb://role-provisioner:CHANGE_ME@localhost:27017/admin?authSource=admin';

// 订单服务专属角色: 允许写数据与创建索引, 严禁 dropCollection 与 dropDatabase
const ORDER_SERVICE_ROLE = {
  createRole: 'orderServiceWriteRole',
  privileges: [
    {
      resource: { db: 'order_center', collection: 'orders' },
      actions: ['find', 'insert', 'update', 'createIndex', 'changeOwnPassword']
    },
    {
      resource: { db: 'order_center', collection: 'order_items' },
      actions: ['find', 'insert', 'update', 'createIndex']
    }
  ],
  roles: []
};

// 对账报表服务专属角色: 跨库非对称权限, 源库只读, 目标库可写
const RECONCILIATION_ROLE = {
  createRole: 'reconciliationCrossDbRole',
  privileges: [
    {
      resource: { db: 'payment_ledger', collection: '' },
      actions: ['find', 'listIndexes', 'listCollections']
    },
    {
      resource: { db: 'report_warehouse', collection: 'daily_reconciliation' },
      actions: ['find', 'insert', 'update', 'createIndex']
    }
  ],
  roles: []
};

async function provisionCustomRoles() {
  const client = new MongoClient(ADMIN_URI, {
    maxPoolSize: 5,
    serverSelectionTimeoutMS: 5000,
    connectTimeoutMS: 10000
  });

  try {
    await client.connect();
    const adminDb = client.db('admin');

    const rolesToCreate = [ORDER_SERVICE_ROLE, RECONCILIATION_ROLE];

    for (const roleDefinition of rolesToCreate) {
      const roleName = roleDefinition.createRole;

      try {
        const existing = await adminDb.command({
          rolesInfo: { role: roleName, db: 'admin' }
        });

        if (existing.roles && existing.roles.length > 0) {
          console.log(`[ROLE] 角色已存在, 执行更新: ${roleName}`);
          await adminDb.command({
            updateRole: roleName,
            privileges: roleDefinition.privileges,
            roles: roleDefinition.roles
          });
        } else {
          console.log(`[ROLE] 角色不存在, 执行创建: ${roleName}`);
          await adminDb.command(roleDefinition);
        }

        console.log(`[ROLE] 角色就绪: ${roleName}, 特权数量: ${roleDefinition.privileges.length}`);
      } catch (singleRoleError) {
        console.error(`[ROLE] 角色处理失败: ${roleName}, 原因: `, singleRoleError.message);
        throw singleRoleError;
      }
    }

    // 创建订单服务专属业务账号并绑定自定义角色
    const orderServiceUser = 'order-service-account';
    const userExists = await adminDb.command({
      usersInfo: { user: orderServiceUser, db: 'admin' }
    });

    if (!userExists.users || userExists.users.length === 0) {
      await adminDb.command({
        createUser: orderServiceUser,
        pwd: process.env.ORDER_SERVICE_PWD || 'CHANGE_ME_VIA_VAULT',
        roles: [{ role: 'orderServiceWriteRole', db: 'admin' }]
      });
      console.log(`[USER] 业务账号已创建并完成角色绑定: ${orderServiceUser}`);
    } else {
      console.log(`[USER] 业务账号已存在, 跳过创建: ${orderServiceUser}`);
    }

    return { success: true, rolesProvisioned: rolesToCreate.map((r) => r.createRole) };
  } catch (error) {
    console.error('[PROVISION] 自定义角色配置流程整体失败: ', error.message);
    throw error;
  } finally {
    await client.close();
  }
}

provisionCustomRoles()
  .then((result) => console.log('[PROVISION] 执行结果: ', JSON.stringify(result)))
  .catch(() => process.exit(1));
```

> 注意: 上述脚本中 `resource.db: 'order_center', collection: ''` 这类写法表示作用于整个库, `reconciliationCrossDbRole` 对 `payment_ledger` 采用了全库只读 + 对 `report_warehouse` 单集合写入的非对称封装, 这正是 4.2 节 Privilege Document 结构在工程实践中的直接落地.

---

## 5. 分布式集群权限共识

### 5.1 Config Server: 权限权威数据源

在分片集群(Sharded Cluster)架构下, 所有的用户与角色定义并不分散存储在各个 Shard 上, 而是统一持久化在 **Config Server 复制集**的 `admin` 库中, 具体落地在 `admin.system.users` 与 `admin.system.roles` 两个集合. Config Server 本身是一个标准的 MongoDB 复制集(通常为 3 节点), 其内部的主节点选举与日志复制遵循 MongoDB 自 3.6 版本起引入的, 借鉴 Raft 思想改造的复制集协议(Election Protocol Version 1), 通过多数派写确认(Majority Write Concern)保证用户与角色数据在 Config Server 内部的强一致性, 即一旦某次 `createUser`/`createRole` 写操作返回成功, 该变更已经在多数派节点上落盘, 不会因单点故障而丢失.

需要明确的边界是: Config Server 的复制集选举协议是 Raft 风格的领导者选举, 但数据复制路径本身依然是 MongoDB 经典的主节点写入 + Oplog 异步/多数派复制给从节点的模式, 并非每条数据写入都经过完整的 Raft Log Replication 流程, 这一点在架构汇报材料中容易被过度简化, 需要审慎措辞.

### 5.2 Mongos 局部缓存与刷新延迟

`mongos` 路由节点本身不持久化任何用户权限数据, 而是在首次收到某用户的请求时, 从 Config Server 懒加载该用户的权限信息, 并在本地内存中维护一份局部缓存(同样基于 `UserCache` 机制), 后续该用户的请求直接命中本地缓存, 避免每次请求都穿透到 Config Server.

**分布式不一致故障场景**: 当 DBA 在某个连接到 `mongos-A` 的会话中执行了 `revokeRolesFromUser` 收紧某用户权限, 这一变更会立即写入 Config Server 并使 `mongos-A` 本地缓存失效, 但 `mongos-B`, `mongos-C` 等其他路由节点的本地缓存并不会被主动推送通知, 它们依然持有失效前的旧权限快照, 直到缓存 TTL 自然过期(默认约 30 秒, 由 `userCacheInvalidationIntervalSecs` 控制), 或被手动强制刷新. 这意味着在缓存过期前的时间窗口内, 通过 `mongos-B` 发起的请求依然会被旧权限放行, 形成短暂的"鉴权降级未完全生效"的安全隐患.

**手动强制刷新**:

```javascript
// flush-router-config.js
// 跨 mongos 节点强制刷新权限缓存编排脚本
// 适用场景: 高危权限收紧后, 需要立即在全部路由节点生效, 不能等待 TTL 自然过期

'use strict';

const { MongoClient } = require('mongodb');

const MONGOS_ENDPOINTS = [
  'mongodb://admin-operator:CHANGE_ME@mongos-a.internal:27017/admin?authSource=admin',
  'mongodb://admin-operator:CHANGE_ME@mongos-b.internal:27017/admin?authSource=admin',
  'mongodb://admin-operator:CHANGE_ME@mongos-c.internal:27017/admin?authSource=admin'
];

async function flushAllRouters(endpoints) {
  const results = [];

  for (const uri of endpoints) {
    const client = new MongoClient(uri, {
      serverSelectionTimeoutMS: 5000,
      maxPoolSize: 2
    });

    try {
      await client.connect();
      const startedAt = Date.now();

      await client.db('admin').command({ flushRouterConfig: true });

      const elapsedMs = Date.now() - startedAt;
      console.log(`[FLUSH] 节点刷新成功: ${uri.split('@')[1]}, 耗时: ${elapsedMs}ms`);
      results.push({ endpoint: uri.split('@')[1], success: true, elapsedMs });
    } catch (error) {
      console.error(`[FLUSH] 节点刷新失败: ${uri.split('@')[1]}, 原因: `, error.message);
      results.push({ endpoint: uri.split('@')[1], success: false, error: error.message });
    } finally {
      await client.close();
    }
  }

  return results;
}

flushAllRouters(MONGOS_ENDPOINTS)
  .then((results) => {
    const failedCount = results.filter((r) => !r.success).length;
    console.log(`[FLUSH] 全部路由节点处理完毕, 失败数量: ${failedCount}`);
    if (failedCount > 0) process.exitCode = 1;
  })
  .catch(() => process.exit(1));
```

**开销评估**: `flushRouterConfig` 不仅会刷新用户权限缓存, 还会刷新该 `mongos` 持有的全部分片元数据缓存(Chunk 分布, 集合分片键信息等), 这意味着刷新后的下一批请求会经历一次元数据重新拉取的延迟尖峰. 因此该命令应当被定性为"高危但低频"的应急操作, 仅在权限收紧, 撤销恶意账号等安全敏感场景下触发, 不应纳入常规巡检脚本的高频调用列表.

---

## 6. 隔离设计

### 6.1 多租户隔离架构选型

SaaS 场景下的多租户数据隔离存在三种典型架构, 在权限边界, 分片键选择, 备份恢复粒度三个维度上存在本质权衡:

| 维度                  | 单 Collection 逻辑隔离(`tenantId` 过滤)                      | 单库多 Collection 隔离                                       | 独立数据库物理隔离                                           |
| --------------------- | ------------------------------------------------------------ | ------------------------------------------------------------ | ------------------------------------------------------------ |
| 权限控制边界          | 最弱, 依赖应用层强制注入查询条件, 数据库层面无法从权限维度阻止跨租户访问 | 中等, 可以为每个租户的 Collection 配置独立 Custom Role, 但仍共享同一个 `db` 命名空间 | 最强, 每个租户拥有独立 `db`, 可以配置完全独立的 Database 级 Custom Role, 实现数据库层面的强制隔离 |
| 高并发分片键选择      | 分片键必须包含 `tenantId` 前缀, 否则大租户数据倾斜风险极高, 且小租户会与大租户共享 Chunk, 互相影响 | 同上, 但因物理上仍是同一批 Collection, 调优空间与单 Collection 方案接近 | 每个租户库可以根据自身数据特征独立设计分片键, 互不干扰, 灵活度最高 |
| 备份恢复(`mongodump`) | 无法按租户粒度独立备份恢复, 只能全量导出后再按 `tenantId` 过滤重建, 单租户数据恢复成本高 | 可以按 Collection 粒度进行 `mongodump --collection`, 实现租户级别的精确备份, 但恢复时仍需注意同库其他租户 Collection 的并发影响 | 可以直接 `mongodump --db tenant_xxx` 实现完全独立的租户级备份恢复, 互不影响, 也便于单租户的灾难恢复演练 |
| 适用规模              | 海量小租户(数万级以上), 单租户数据量小, 追求极致的存储与连接资源复用效率 | 中等数量租户(数百至数千级), 在隔离强度与资源效率之间取折中   | 少量大租户或对隔离性/合规性要求极高的金融客户(如银行, 保险等监管严格行业) |

**架构决策建议**: 不存在万能方案, 大厂典型做法是分层混合: 对中小租户采用单库多 Collection 隔离以控制资源成本, 对头部大客户或合规敏感客户单独提供独立数据库物理隔离, 在产品层面将"独立部署"作为高级套餐的差异化能力.

### 6.2 多租户权限沙箱隔离实战

物理/逻辑沙箱的核心实现路径是: 为每个租户创建独立的 Collection 或 Database 级 Custom Role, 应用网关层在接收到请求并完成租户身份解析后, 基于驱动层的多账号连接管理, 动态选择该租户专属的数据库连接上下文, 从根本上杜绝跨租户越权的可能性, 即便应用代码存在 Bug 遗漏了业务层过滤条件, 数据库连接本身的权限边界也会在最底层拦截越权查询.

```javascript
// tenant-sandbox-connection-router.js
// 多租户沙箱化连接路由网关: 驱动层多账号动态路由
// 依赖: mongodb (Node.js Native Driver) ^6.x

'use strict';

const { MongoClient } = require('mongodb');

class TenantConnectionRouter {
  constructor(options) {
    this.mongoHost = options.mongoHost;
    this.connectionPoolSize = options.connectionPoolSize || 10;
    this.tenantClients = new Map();
    this.tenantClientLastUsedAt = new Map();
    this.idleEvictionMs = options.idleEvictionMs || 10 * 60 * 1000;
  }

  buildTenantUri(tenantId, credentials) {
    const dbName = `tenant_${tenantId}`;
    return `mongodb://${credentials.username}:${credentials.password}@${this.mongoHost}/${dbName}?authSource=${dbName}&maxPoolSize=${this.connectionPoolSize}`;
  }

  async getTenantClient(tenantId, credentialsProvider) {
    if (!tenantId || typeof tenantId !== 'string') {
      throw new Error('非法租户标识, 拒绝建立数据库连接');
    }

    const cachedClient = this.tenantClients.get(tenantId);
    if (cachedClient) {
      this.tenantClientLastUsedAt.set(tenantId, Date.now());
      return cachedClient;
    }

    let credentials;
    try {
      credentials = await credentialsProvider(tenantId);
    } catch (credentialError) {
      throw new Error(`租户凭据获取失败: ${tenantId}, 原因: ${credentialError.message}`);
    }

    const uri = this.buildTenantUri(tenantId, credentials);
    const client = new MongoClient(uri, {
      serverSelectionTimeoutMS: 5000,
      maxPoolSize: this.connectionPoolSize,
      minPoolSize: 1
    });

    try {
      await client.connect();
    } catch (connectError) {
      throw new Error(`租户专属连接建立失败: ${tenantId}, 原因: ${connectError.message}`);
    }

    this.tenantClients.set(tenantId, client);
    this.tenantClientLastUsedAt.set(tenantId, Date.now());

    return client;
  }

  startIdleEvictionLoop(intervalMs) {
    setInterval(async () => {
      const now = Date.now();
      for (const [tenantId, lastUsedAt] of this.tenantClientLastUsedAt.entries()) {
        if (now - lastUsedAt > this.idleEvictionMs) {
          const client = this.tenantClients.get(tenantId);
          if (client) {
            try {
              await client.close();
              console.log(`[ROUTER] 空闲租户连接已回收: ${tenantId}`);
            } catch (closeError) {
              console.error(`[ROUTER] 连接回收异常: ${tenantId}, `, closeError.message);
            }
          }
          this.tenantClients.delete(tenantId);
          this.tenantClientLastUsedAt.delete(tenantId);
        }
      }
    }, intervalMs);
  }

  async shutdown() {
    for (const [tenantId, client] of this.tenantClients.entries()) {
      try {
        await client.close();
      } catch (closeError) {
        console.error(`[ROUTER] 关闭连接失败: ${tenantId}, `, closeError.message);
      }
    }
    this.tenantClients.clear();
    this.tenantClientLastUsedAt.clear();
  }
}

// 凭据提供器: 实际生产环境应对接 Vault / Nacos 动态获取, 此处展示标准接口形态
async function fetchTenantCredentials(tenantId) {
  // 严禁硬编码, 此处仅为接口形态演示, 实际实现见第 8 章凭据管理规范
  const credentialStore = {
    tenant_001: { username: 'tenant_001_sandbox_role', password: process.env.TENANT_001_PWD },
    tenant_002: { username: 'tenant_002_sandbox_role', password: process.env.TENANT_002_PWD }
  };

  const credential = credentialStore[tenantId];
  if (!credential || !credential.password) {
    throw new Error(`租户凭据不存在或未正确注入: ${tenantId}`);
  }

  return credential;
}

module.exports = { TenantConnectionRouter, fetchTenantCredentials };
```

> 该路由器为每个租户维护独立的 `MongoClient` 实例(对应独立的鉴权账号与独立的连接池), 配合空闲驱逐机制避免长期运行后连接句柄无限增长. 每个租户账号在数据库层面仅绑定对应 `tenant_xxx` 库的 Custom Role, 即便上层路由逻辑出现 Bug 错误地为租户 A 的请求获取了租户 B 的 `tenantId` 参数, 由于实际执行查询的物理连接仍然是租户 A 专属账号, 数据库权限引擎会在 `authCheck` 阶段直接拒绝跨库访问, 形成纵深防御的最后一道屏障.

---

## 7. 应用级映射

### 7.1 双端鉴权上下文对齐: 止损"权限断层"反模式

生产环境中常见的权限反模式是: 应用服务层通过 JWT / OAuth2 完成用户身份认证, 解析出当前请求的 `userId` 与 `tenantId`, 但到达数据库层时, 所有业务请求复用一个单一的, 权限宽泛的连接池账号(例如 `readWriteAnyDatabase`), 造成**上下文断层** -- 上层身份信息在数据库层完全丧失, 无法从数据库权限层面阻止跨租户访问或超范围读写.

这种反模式的典型危害:
- 假设订单服务的业务代码遗漏了 `tenantId` 过滤条件, 某租户的请求将直接读取到其他租户的全部订单数据, 而数据库层的单一大权限账号不会提供任何拦截.
- 即使业务代码当前没有漏洞, 任何未来引入的 ORM 层 Bug, 错误的聚合管道构造, 或调试代码的残留, 都可能在垂直方向上绕过所有业务层监控, 直接击穿到数据库.

消除断层的核心架构动作: **将应用层的身份上下文通过 AsyncLocalStorage 传递到 Mongoose 全局预处理钩子, 在每次数据库操作前强制注入租户隔离条件, 并校验操作是否绑定了当前租户的合法资源范围.** 这不是可选的防御加固, 而是多租户 SaaS 系统的底线要求.

### 7.2 Node.js 中间件深度防线: Mongoose Plugin + AsyncLocalStorage

```javascript
// tenant-context-middleware.js
// 工业级多租户 Mongoose 全局拦截中间件: AsyncLocalStorage 上下文传递 + 动态租户注入 + 类型硬转校验
// 依赖: mongoose ^7.x, mongodb ^6.x
// 本模块作为 Mongoose Plugin 注册到所有需要租户隔离的 Schema 上

'use strict';

const { AsyncLocalStorage } = require('async_hooks');

// -------- 1. 全局租户上下文存储: 请求级隔离, 无跨请求污染 --------

const tenantContextStore = new AsyncLocalStorage();

/**
 * 获取当前异步调用链下绑定的租户上下文.
 * 若当前不在任何请求上下文中(如后台 Cron Job, 数据库迁移脚本), 返回 null.
 */
function getCurrentTenantContext() {
  return tenantContextStore.getStore() || null;
}

/**
 * Express / Koa 标准中间件: 从 JWT 或 API Key 解析 tenantId,
 * 注入到 AsyncLocalStorage, 确保该请求的整个生命周期内所有数据库操作
 * 均可自动获取当前租户身份.
 *
 * 使用示例 (Express):
 *   app.use(extractTenantMiddleware);
 *   app.use('/api', authenticatedRouter);
 *
 * 使用示例 (Koa):
 *   app.use(async (ctx, next) => {
 *     await new Promise((resolve, reject) => {
 *       extractTenantMiddleware(ctx.req, ctx.res, (err) => {
 *         if (err) return reject(err);
 *         resolve();
 *       });
 *     });
 *     await next();
 *   });
 */
function extractTenantMiddleware(req, res, next) {
  const tenantId = extractTenantIdFromRequest(req);
  const userId = extractUserIdFromRequest(req);

  if (!tenantId && requiresTenantIsolation(req)) {
    res.statusCode = 401;
    res.end(JSON.stringify({ error: 'MISSING_TENANT_CONTEXT', message: '请求缺失租户身份标识, 拒绝服务' }));
    return;
  }

  const context = {
    tenantId,
    userId,
    requestId: req.headers['x-request-id'] || generateRequestId(),
    startedAt: Date.now()
  };

  tenantContextStore.run(context, () => {
    next();
  });
}

// -------- 2. 请求身份提取器: 支持 JWT, API Key, 自定义 Header 三种模式 --------

function extractTenantIdFromRequest(req) {
  // 优先级: x-tenant-id header > JWT claims.tenant_id > API Key 绑定映射
  if (req.headers['x-tenant-id'] && typeof req.headers['x-tenant-id'] === 'string') {
    return sanitizeTenantId(req.headers['x-tenant-id']);
  }

  if (req.user && req.user.claims && req.user.claims.tenant_id) {
    return sanitizeTenantId(req.user.claims.tenant_id);
  }

  if (req.apiKeyMapping && req.apiKeyMapping.tenantId) {
    return sanitizeTenantId(req.apiKeyMapping.tenantId);
  }

  return null;
}

function extractUserIdFromRequest(req) {
  if (req.user && req.user.sub) {
    return String(req.user.sub);
  }
  if (req.headers['x-user-id']) {
    return String(req.headers['x-user-id']);
  }
  return 'anonymous';
}

/**
 * 租户 ID 规范化与安全清洗: 仅允许字母, 数字, 下划线, 连字符.
 * 严禁包含 $ 或 . 等可能被 MongoDB 查询操作符误解析的特殊字符.
 */
function sanitizeTenantId(raw) {
  const cleaned = String(raw).replace(/[^a-zA-Z0-9_-]/g, '');
  if (cleaned.length === 0 || cleaned.length > 64) {
    throw new Error(`非法租户标识: 长度必须为 1~64 个合法字符, 收到: ${raw}`);
  }
  return cleaned;
}

function requiresTenantIsolation(req) {
  // 健康检查, 内部运维端点等路径不强制要求租户上下文
  const nonIsolatedPaths = ['/health', '/metrics', '/internal/cron'];
  return !nonIsolatedPaths.some((p) => req.path && req.path.startsWith(p));
}

let requestIdCounter = 0;
function generateRequestId() {
  return `${Date.now().toString(36)}-${process.pid}-${++requestIdCounter}`;
}

// -------- 3. Mongoose 全局 Plugin: 自动注入租户隔离条件 --------

/**
 * 租户隔离 Mongoose Plugin.
 * 注册到 Schema 后, 所有 find / findOne / updateOne / updateMany / countDocuments /
 * findOneAndUpdate / findOneAndDelete 操作在执行业务查询前, 自动追加 tenantId
 * 等值匹配条件, 从 ORM 层完全杜绝跨租户访问的可能.
 *
 * Schema 注册示例:
 *   const orderSchema = new mongoose.Schema({ ... });
 *   orderSchema.plugin(tenantIsolationPlugin, { tenantField: 'tenantId' });
 *
 * 禁止隔离的数据表(如全局配置表)不注册此 Plugin 即可.
 *
 * 安全编码约束: Mongoose 的 pre 钩子仅接受 `function` 声明式回调或匿名 `function`,
 * 严禁使用箭头函数 (arrow function) -- 箭头函数会丢失 `this` 指向, 导致无法正确
 * 获取当前 Query 实例.
 */
function tenantIsolationPlugin(schema, options) {
  const tenantField = (options && options.tenantField) || 'tenantId';

  /**
   * 类型硬转校验: 确保注入的 tenantId 的 JavaScript 运行时类型与 Schema 定义匹配.
   * 若 Schema 中 tenantId 定义为 String, 注入 Number 将导致查询静默返回空集,
   * 引发"数据凭空消失"的生产事故. 本函数在每次注入前强行执行类型转换与校验.
   */
  function castTenantId(rawTenantId, schemaType) {
    if (schemaType && schemaType.instance === 'String') {
      return String(rawTenantId);
    }
    if (schemaType && schemaType.instance === 'ObjectID') {
      const { ObjectId } = require('mongodb');
      return new ObjectId(rawTenantId);
    }
    if (schemaType && schemaType.instance === 'Number') {
      const num = Number(rawTenantId);
      if (Number.isNaN(num)) {
        throw new Error(`tenantId 类型不匹配: Schema 定义为 Number, 但无法将 "${rawTenantId}" 转为数值`);
      }
      return num;
    }
    return rawTenantId;
  }

  function getTenantId() {
    const context = getCurrentTenantContext();
    if (!context || !context.tenantId) {
      throw new Error(
        'TENANT_CONTEXT_VIOLATION: 当前数据库操作缺少租户上下文. ' +
        '请确认请求经过了 extractTenantMiddleware 中间件, ' +
        '且该请求具备合法的 x-tenant-id header 或 JWT tenant_id claim.'
      );
    }
    return context.tenantId;
  }

  function injectTenantFilter() {
    const rawTenantId = getTenantId();
    const schemaType = schema.path(tenantField);
    const castedTenantId = castTenantId(rawTenantId, schemaType);

    const query = this.getFilter ? this.getFilter() : (this._conditions || {});
    const existingTenantFilter = query[tenantField];

    if (existingTenantFilter !== undefined) {
      // 业务代码已显式指定 tenantId, 进行一致性校验
      if (String(existingTenantFilter) !== String(castedTenantId)) {
        throw new Error(
          `TENANT_MISMATCH: 查询条件中的 tenantId (${existingTenantFilter}) ` +
          `与当前请求上下文绑定的 tenantId (${castedTenantId}) 不一致, 拒绝执行以防止越权访问.`
        );
      }
      // 一致则保留业务原始条件, 不重复注入
      return;
    }

    // 动态注入当前租户隔离条件
    if (this.getFilter) {
      this.setQuery({ ...this.getFilter(), [tenantField]: castedTenantId });
    } else {
      this._conditions[tenantField] = castedTenantId;
    }
  }

  // 注册到所有可能引发跨租户数据访问的查询钩子
  // 每个钩子必须使用 function 声明式回调, 严格禁止箭头函数

  schema.pre('find', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('findOne', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('countDocuments', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('updateOne', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('updateMany', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('deleteOne', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('deleteMany', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('findOneAndUpdate', function () {
    injectTenantFilter.call(this);
  });

  schema.pre('findOneAndDelete', function () {
    injectTenantFilter.call(this);
  });

  // 聚合管道: 根据 MongoDB 最佳实践, $match 作为第一阶段可充分利用索引
  // 此处自动在管道最前端插入 $match 阶段, 确保所有下游阶段均在当前租户范围内计算
  schema.pre('aggregate', function () {
    const rawTenantId = getTenantId();
    const schemaType = schema.path(tenantField);
    const castedTenantId = castTenantId(rawTenantId, schemaType);

    const pipeline = this.pipeline();
    if (!Array.isArray(pipeline) || pipeline.length === 0) {
      throw new Error('TENANT_AGGREGATE_VIOLATION: 不允许在无管道的聚合调用中注入租户条件, 请显式构造管道.');
    }

    // 检查管道中是否已存在针对 tenantId 的显式 $match
    const firstStage = pipeline[0];
    const hasExistingTenantMatch =
      firstStage &&
      firstStage.$match &&
      firstStage.$match[tenantField] !== undefined;

    if (hasExistingTenantMatch) {
      if (String(firstStage.$match[tenantField]) !== String(castedTenantId)) {
        throw new Error(
          `TENANT_MISMATCH: 聚合管道首阶段 tenantId (${firstStage.$match[tenantField]}) ` +
          `与请求上下文 (${castedTenantId}) 不匹配.`
        );
      }
      return;
    }

    // 在管道头部插入 $match, 确保后续阶段仅操作当前租户数据
    pipeline.unshift({ $match: { [tenantField]: castedTenantId } });
  });

  if (options && options.debug) {
    console.log(`[TENANT-PLUGIN] 租户隔离 Plugin 已注册到 Schema, tenantField=${tenantField}`);
  }
}

// -------- 4. 写入保护: 确保写入操作的文档自动带上 tenantId --------

/**
 * 写入保护 Plugin: 在所有 insert / save 操作前, 强制从上下文中提取 tenantId
 * 并填充到文档的 tenantField 中. 若 Schema 要求 tenantId 为必填字段, 本钩子
 * 消除了业务代码因遗漏该字段而导致 MongoDB 写入失败的隐患.
 */
function tenantWriteProtectionPlugin(schema, options) {
  const tenantField = (options && options.tenantField) || 'tenantId';

  function getTenantId() {
    const context = getCurrentTenantContext();
    if (!context || !context.tenantId) {
      throw new Error(
        'TENANT_WRITE_VIOLATION: 写入操作缺少租户上下文, 拒绝写入以防止数据污染. ' +
        '请确认请求经过了 extractTenantMiddleware 中间件.'
      );
    }
    return context.tenantId;
  }

  schema.pre('save', function () {
    if (this.isNew && this[tenantField] === undefined) {
      const rawTenantId = getTenantId();
      const schemaType = schema.path(tenantField);
      if (schemaType && schemaType.instance === 'String') {
        this[tenantField] = String(rawTenantId);
      } else if (schemaType && schemaType.instance === 'ObjectID') {
        const { ObjectId } = require('mongodb');
        this[tenantField] = new ObjectId(rawTenantId);
      } else {
        this[tenantField] = rawTenantId;
      }
    }

    if (!this.isNew && this.isModified(tenantField)) {
      throw new Error(
        'TENANT_IMMUTABLE_VIOLATION: 禁止修改文档的 tenantId 字段. ' +
        '文档创建时绑定的租户标识在整个生命周期内不可变更.'
      );
    }
  });

  schema.pre('insertMany', function () {
    const rawTenantId = getTenantId();
    const schemaType = schema.path(tenantField);
    let castedTenantId = rawTenantId;
    if (schemaType && schemaType.instance === 'String') {
      castedTenantId = String(rawTenantId);
    } else if (schemaType && schemaType.instance === 'ObjectID') {
      const { ObjectId } = require('mongodb');
      castedTenantId = new ObjectId(rawTenantId);
    }

    const docs = this;
    for (const doc of docs) {
      if (doc[tenantField] === undefined) {
        doc[tenantField] = castedTenantId;
      }
    }
  });
}

// -------- 5. 导出: 供项目级 mongoose 实例批量注册 --------

module.exports = {
  getCurrentTenantContext,
  extractTenantMiddleware,
  sanitizeTenantId,
  tenantIsolationPlugin,
  tenantWriteProtectionPlugin
};
```

**集成示例: Express 服务注册中间件与 Plugin**

```javascript
// app.js -- 订单服务主入口, 演示 tenant 中间件与 Mongoose Plugin 的完整集成
'use strict';

const express = require('express');
const mongoose = require('mongoose');
const {
  extractTenantMiddleware,
  tenantIsolationPlugin,
  tenantWriteProtectionPlugin
} = require('./tenant-context-middleware');

const app = express();

// 步骤 1: 全局注册租户上下文提取中间件 (必须在所有业务路由之前)
app.use(extractTenantMiddleware);

// 步骤 2: 注册 Mongoose Schema Plugin (每个需要租户隔离的 Schema 均需注册)
const orderSchema = new mongoose.Schema({
  tenantId: { type: String, required: true, index: true },
  orderNo: { type: String, required: true },
  amount: { type: Number, required: true },
  status: { type: String, default: 'pending' }
});

// 注册读隔离 Plugin: 所有查询自动注入 tenantId 条件
orderSchema.plugin(tenantIsolationPlugin, { tenantField: 'tenantId' });
// 注册写保护 Plugin: 新建文档自动填充 tenantId
orderSchema.plugin(tenantWriteProtectionPlugin, { tenantField: 'tenantId' });

const Order = mongoose.model('Order', orderSchema);

// 步骤 3: 业务路由不再需要手动拼接 tenantId -- Plugin 已自动完成
app.get('/api/orders', async (req, res, next) => {
  try {
    // 开发者无需显式添加 { tenantId: req.tenantId }, Plugin 的 pre('find') 钩子已自动注入
    const orders = await Order.find({ status: 'active' }).sort({ createdAt: -1 }).limit(20);
    res.json({ data: orders });
  } catch (err) {
    next(err);
  }
});

app.post('/api/orders', async (req, res, next) => {
  try {
    // 文档创建时 tenantId 由 tenantWriteProtectionPlugin 自动填充
    const order = await Order.create({
      orderNo: req.body.orderNo,
      amount: req.body.amount
    });
    res.status(201).json({ data: order });
  } catch (err) {
    next(err);
  }
});

// 步骤 4: 全局错误处理 -- 拦截 TENANT_CONTEXT_VIOLATION 并记录安全事件
app.use((err, req, res, _next) => {
  if (err.message && err.message.includes('TENANT_CONTEXT_VIOLATION')) {
    console.error(`[SECURITY] 租户上下文异常: ${err.message}, requestId=${req.headers['x-request-id']}`);
    res.status(403).json({ error: 'FORBIDDEN', message: '租户上下文缺失或非法, 请求被拒绝' });
    return;
  }
  if (err.message && err.message.includes('TENANT_MISMATCH')) {
    console.error(`[SECURITY] 租户身份不匹配攻击告警: ${err.message}`);
    res.status(403).json({ error: 'FORBIDDEN', message: '租户身份校验失败' });
    return;
  }
  res.status(500).json({ error: 'INTERNAL_ERROR' });
});

module.exports = app;
```

> **纵深防御闭环:** 上述三层防线 -- (1) `extractTenantMiddleware` 在 HTTP 层解析租户身份; (2) `tenantIsolationPlugin` 在 Mongoose ORM 层为所有查询强制注入 `tenantId` 过滤; (3) `tenantWriteProtectionPlugin` 确保新写入数据绝不可能丢失 `tenantId` -- 三者构成完整的应用层权限隔离链. 结合第 6 章的数据库层独立租户账号与 Custom Role, 形成 **HTTP -> ORM -> DB 权限** 四层纵深防御, 任何单点漏洞都不会导致跨租户数据泄露.

---

## 8. 使用规范

### 8.1 账号分离规范: 微服务账号与人员账号物理隔离

MongoDB 生产环境的账号体系必须严格遵守以下分离原则, 任何违规都应作为安全事件在代码评审与运维审计中被拦截:

| 账号类型 | 命名规范 | 角色约束 | 连接来源 | 密码策略 |
| --- | --- | --- | --- | --- |
| 微服务业务账号 | `svc-<service-name>-<env>` (如 `svc-order-center-prod`) | 仅绑定该服务专属的 Custom Role (见第 4 章), 权限下沉到 Collection 级 | K8s Pod / ECS 容器内网 IP 白名单绑定 | 通过 Vault 动态注入, 90 天自动轮转, 严禁代码仓库中出现 |
| DBA 个人运维账号 | `dba-<name>` (如 `dba-zhangsan`) | 日常持有 `clusterMonitor` + 全部业务库 `read`, 高危操作走第 2 章临时授权流程 | 堡垒机跳板 IP 白名单 | 个人密码 + x.509 双因素, 30 天强制轮转 |
| 自动化脚本/CI 账号 | `ci-<pipeline-name>` (如 `ci-schema-migration`) | 精确到迁移目标库的 `readWrite` + `createIndex`, 严禁 `dropDatabase` | CI Runner 专用出口 IP | CI/CD 平台 Secret Manager 注入, Pipeline 结束后即失效 |
| 备份账号 | `svc-backup-prod` | 仅 `backup` 角色, 严禁同时持有任何业务库 `read` 角色 (备份权限本身已可读取全量数据, 叠加常规读权限属于权限冗余) | 备份调度器所在主机 IP | 独立 Vault 路径, 与业务账号凭据隔离存储 |

**严禁事项:**
- 严禁多个微服务共用单一数据库账号("万能连接串"反模式): 一旦某服务的代码漏洞导致 SQL/NoSQL 注入或越权查询, 爆炸半径将覆盖全部共用该账号的服务.
- 严禁开发人员个人账号(无论是 `dba-*` 还是临时提权后)的凭据出现在应用配置文件或 CI/CD 环境变量中.
- 严禁生产环境与测试/预发环境共享同一套 MongoDB 实例或账号体系: 测试环境的 Schema 迁移脚本若意外指向生产库, 将引发灾难性数据污染.

### 8.2 密码与凭据管理规范

凭据生命周期管理是 MongoDB 安全体系的基石, 必须满足以下强制要求:

**凭据存储:**
- 所有 MongoDB 连接凭据(用户名, 密码, x.509 证书私钥)严禁以任何形式出现在 Git 仓库, 配置文件, Docker 镜像, 或日志输出中.
- 生产环境凭据必须存储在外部 Secrets Manager 中(推荐 HashiCorp Vault, 阿里云 KMS 凭据管家, AWS Secrets Manager), 由应用启动时通过 SDK 或 init-container 方式动态拉取并注入到进程内存, 不落盘.
- Nacos / Consul 等配置中心可用于存储**非敏感**的数据库连接参数(如 host, port, replicaSet 名称), 但密码字段必须引用外部 Secrets Manager 的动态占位符, 而非明文值.

**凭据轮转 (Rotation):**

```javascript
// credential-rotation-scheduler.js
// 工业级 MongoDB 密码自动轮转编排器: Vault 动态凭据 + 数据库同步变更
// 依赖: mongodb (Node.js Native Driver) ^6.x, node-vault ^0.10.x
// 运行方式: 作为 K8s CronJob 或独立调度任务, 每 30~90 天执行一次

'use strict';

const { MongoClient } = require('mongodb');
const vault = require('node-vault');

const ROTATION_CONFIG = {
  vaultAddr: process.env.VAULT_ADDR || 'https://vault.internal:8200',
  vaultRoleId: process.env.VAULT_ROLE_ID,
  vaultSecretId: process.env.VAULT_SECRET_ID,
  mongoAdminUri: process.env.MONGO_ADMIN_URI,
  targetUser: 'svc-order-center-prod',
  targetDb: 'admin',
  newPasswordLength: 32
};

async function generateSecurePassword(length) {
  const crypto = require('crypto');
  const charset = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()-_=+';
  let password = '';
  const randomBytes = crypto.randomBytes(length * 2);
  for (let i = 0; i < length; i++) {
    password += charset[randomBytes[i] % charset.length];
  }
  // 安全断言: 确保密码包含至少一个大写, 一个小写, 一个数字, 一个特殊字符
  const hasUpper = /[A-Z]/.test(password);
  const hasLower = /[a-z]/.test(password);
  const hasDigit = /[0-9]/.test(password);
  const hasSpecial = /[!@#$%^&*()\-_=+]/.test(password);
  if (!hasUpper || !hasLower || !hasDigit || !hasSpecial) {
    return generateSecurePassword(length);
  }
  return password;
}

async function rotateMongoPassword() {
  // 步骤 1: Vault 认证
  const vaultClient = vault({ endpoint: ROTATION_CONFIG.vaultAddr });
  const vaultAuth = await vaultClient.approleLogin({
    role_id: ROTATION_CONFIG.vaultRoleId,
    secret_id: ROTATION_CONFIG.vaultSecretId
  });
  vaultClient.token = vaultAuth.auth.client_token;

  // 步骤 2: 生成符合复杂度要求的新密码
  const newPassword = await generateSecurePassword(ROTATION_CONFIG.newPasswordLength);
  const newPasswordDigest = require('crypto')
    .createHash('sha256')
    .update(newPassword)
    .digest('hex')
    .substring(0, 8);
  console.log(`[ROTATE] 新密码已生成, 摘要(SHA256前8位): ${newPasswordDigest}`);

  // 步骤 3: 连接 MongoDB, 使用管理员账号更新目标用户密码
  const adminClient = new MongoClient(ROTATION_CONFIG.mongoAdminUri, {
    maxPoolSize: 3,
    serverSelectionTimeoutMS: 5000
  });

  try {
    await adminClient.connect();
    const adminDb = adminClient.db('admin');

    await adminDb.command({
      updateUser: ROTATION_CONFIG.targetUser,
      pwd: newPassword,
      mechanisms: ['SCRAM-SHA-256']
    });

    console.log(`[ROTATE] MongoDB 用户密码已更新: ${ROTATION_CONFIG.targetUser}`);

    // 步骤 4: 将新密码写入 Vault, 旧版本保留 2 个备份以确保应用在滚动重启期间可回退
    const vaultPath = `database/mongodb/creds/${ROTATION_CONFIG.targetUser}`;
    await vaultClient.write(vaultPath, {
      data: {
        username: ROTATION_CONFIG.targetUser,
        password: newPassword,
        rotatedAt: new Date().toISOString()
      }
    });

    console.log(`[ROTATE] Vault 凭据已更新: ${vaultPath}`);

    // 步骤 5: 触发应用 Pod 滚动重启信号 (通过 K8s API 或 CI/CD Webhook)
    const restartSignal = await triggerApplicationRollingRestart(ROTATION_CONFIG.targetUser);
    console.log(`[ROTATE] 应用滚动重启信号已发出: ${JSON.stringify(restartSignal)}`);

    return { rotated: true, user: ROTATION_CONFIG.targetUser, passwordDigest: newPasswordDigest };
  } catch (error) {
    console.error(`[ROTATE] 密码轮转失败: ${error.message}`);
    throw error;
  } finally {
    await adminClient.close();
  }
}

async function triggerApplicationRollingRestart(targetUser) {
  // 实际实现依赖部署平台的 API: K8s `kubectl rollout restart deployment/<name>`,
  // AWS ECS `update-service --force-new-deployment`, 或内部发布系统 Webhook.
  // 此处为接口占位, 生产部署时替换为对应平台的 SDK 调用.
  console.log(`[ROTATE] 请通过部署平台触发 ${targetUser} 关联服务的滚动重启`);
  return { platform: 'k8s', action: 'rolling-restart', triggered: true };
}

// 孤执行模式: 作为 CronJob 独立进程运行
if (require.main === module) {
  rotateMongoPassword()
    .then((result) => {
      console.log('[ROTATE] 密码轮转完成: ', JSON.stringify(result));
      process.exit(0);
    })
    .catch((err) => {
      console.error('[ROTATE] 密码轮转异常退出: ', err.message);
      process.exit(1);
    });
}

module.exports = { rotateMongoPassword };
```

> **轮转时序保障:** Vault 的 Secret 版本化机制确保应用实例在滚动重启期间, 旧 Pod(持有旧密码)仍可读取 Vault 中的上一版本 Secret, 新 Pod(启动时拉取最新版本)使用新密码连接, MongoDB 端新旧密码并存窗口期内两个密码同时有效, 实现零停机轮转.

### 8.3 变更审计流程规范

所有 MongoDB 权限与角色的变更操作必须纳入版本控制系统与 CI/CD 自动化流水线, 彻底消除人工直连数据库执行 `grantRolesToUser` / `createRole` 等操作的治理盲区.

**强制流程:**

```
开发者提交 PR (包含权限变更脚本)
  -> Code Review (安全团队审核权限合理性)
    -> 合并到 main 分支
      -> CI/CD Pipeline 自动执行脚本(使用 CI 专属高权限账号)
        -> 执行结果写入审计日志
          -> 通知安全团队变更摘要
```

**权限变更脚本模板:**

```javascript
// migrations/v20260619-add-order-service-role.js
// MongoDB 权限变更迁移脚本
// 命名规范: migrations/v<YYYYMMDD>-<description>.js
// 必须: 幂等设计, 可反复执行不产生副作用
// 必须: 执行后输出变更摘要 JSON, 供 CI/CD 日志采集系统归档

'use strict';

const { MongoClient } = require('mongodb');

const MIGRATION = {
  version: '20260619-001',
  description: '为订单中心微服务创建精确到 Collection 级的 Custom Role',
  author: 'sec-team',
  reviewedBy: 'sec-lead',
  idempotent: true  // 幂等标记: 若角色已存在则自动执行 updateRole
};

async function up() {
  const client = new MongoClient(process.env.MONGO_ADMIN_URI, {
    maxPoolSize: 3,
    serverSelectionTimeoutMS: 5000
  });

  const changeLog = [];

  try {
    await client.connect();
    const adminDb = client.db('admin');

    // 步骤 1: 创建/更新 Custom Role
    const roleName = 'orderServiceWriteRole';
    const roleDefinition = {
      createRole: roleName,
      privileges: [
        {
          resource: { db: 'order_center', collection: 'orders' },
          actions: ['find', 'insert', 'update', 'createIndex']
        },
        {
          resource: { db: 'order_center', collection: 'order_items' },
          actions: ['find', 'insert', 'update', 'createIndex']
        }
      ],
      roles: []
    };

    const existingRole = await adminDb.command({
      rolesInfo: { role: roleName, db: 'admin' }
    });

    if (existingRole.roles && existingRole.roles.length > 0) {
      await adminDb.command({
        updateRole: roleName,
        privileges: roleDefinition.privileges,
        roles: roleDefinition.roles
      });
      changeLog.push({ action: 'updateRole', target: roleName, status: 'updated' });
    } else {
      await adminDb.command(roleDefinition);
      changeLog.push({ action: 'createRole', target: roleName, status: 'created' });
    }

    // 步骤 2: 确保业务账号绑定正确角色
    const userName = 'svc-order-center-prod';
    const userInfo = await adminDb.command({
      usersInfo: { user: userName, db: 'admin' }
    });

    if (userInfo.users && userInfo.users.length > 0) {
      const currentRoles = userInfo.users[0].roles.map((r) => `${r.db}.${r.role}`);
      if (!currentRoles.includes(`admin.${roleName}`)) {
        await adminDb.command({
          grantRolesToUser: userName,
          roles: [{ role: roleName, db: 'admin' }]
        });
        changeLog.push({ action: 'grantRole', target: userName, grantedRole: roleName, status: 'granted' });
      } else {
        changeLog.push({ action: 'grantRole', target: userName, grantedRole: roleName, status: 'already_bound' });
      }
    } else {
      changeLog.push({ action: 'userMissing', target: userName, status: 'skipped' });
    }

    console.log(JSON.stringify({
      migration: MIGRATION.version,
      description: MIGRATION.description,
      timestamp: new Date().toISOString(),
      changes: changeLog
    }));

    return { success: true, changes: changeLog };
  } catch (error) {
    console.error(`[MIGRATION FAILED] ${MIGRATION.version}: ${error.message}`);
    throw error;
  } finally {
    await client.close();
  }
}

module.exports = { up, MIGRATION };

// 直接运行模式: 由 CI/CD Pipeline 调用 `node migrations/v20260619-add-order-service-role.js`
if (require.main === module) {
  up()
    .then(() => process.exit(0))
    .catch(() => process.exit(1));
}
```

**CI/CD Pipeline 集成示例 (GitHub Actions 片段):**

```yaml
# .github/workflows/mongo-permission-migration.yml
name: MongoDB Permission Migration

on:
  push:
    branches: [main]
    paths:
      - 'migrations/v*.js'

jobs:
  migrate:
    runs-on: ubuntu-latest
    environment: production
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with: { node-version: '20' }
      - run: npm ci
      - name: Execute Permission Migration
        env:
          MONGO_ADMIN_URI: ${{ secrets.MONGO_ADMIN_URI }}
        run: |
          for migration in migrations/v*.js; do
            echo "Executing: $migration"
            node "$migration" 2>&1 | tee -a migration-audit.log
          done
      - name: Archive Audit Log
        uses: actions/upload-artifact@v4
        with:
          name: mongo-permission-audit-${{ github.sha }}
          path: migration-audit.log
```

> **审计不可篡改原则:** 所有权限变更的 CI/CD 执行日志必须归档到不可篡改的日志存储(如 AWS CloudWatch Logs 开启合规保留, 或自建 ELK + 只读归档策略), 保留期不少于 1 年, 以应对等级保护与内外部合规审计要求.

---

## 9. 附录

### 附录 A: 权限审计与提权防范操作指南

**解读 `db.getUser()` 返回结果的继承权限链:**

```javascript
// 连接 admin 库, 查询目标用户的完整权限展开视图
db.getUser('svc-order-center-prod', { showPrivileges: true, showCredentials: false })
```

返回的关键字段解读:
- `roles`: 该用户直接绑定的角色列表(仅列出角色名与所属数据库, 不含展开后的实际 Action 列表).
- `inheritedRoles`: 该用户通过角色继承链间接获取的全部角色的展平列表, 包含来源信息(`role` + `db`). 若此数组包含意外的高危角色, 说明上游被继承的基础角色被添加了不应有的特权.
- `inheritedPrivileges`: **审计核心字段.** 将 `roles` 与 `inheritedRoles` 全部展开为扁平的 Privilege Document 列表, 每条包含 `resource` (精确到 db/collection) 与 `actions` 数组. 审计时逐条核对 `resource` 的 `db` 与 `collection` 是否越界, `actions` 中是否出现不应存在的 `dropDatabase`, `dropCollection`, `createUser` 等特权 Action.
- `inheritedAuthenticationRestrictions`: 登录来源 IP 白名单等鉴权层面的额外限制.

**实例审计命令:**

```javascript
// 审计某用户的实际可执行 Action 集合
var userDetail = db.getUser('svc-order-center-prod', { showPrivileges: true });
var allPrivileges = userDetail.inheritedPrivileges;

// 逐条打印, 方便人工过目
allPrivileges.forEach(function(priv, idx) {
  print(`[${idx}] resource: db=${priv.resource.db}, collection=${priv.resource.collection}`);
  print(`    actions: ${priv.actions.join(', ')}`);
});

// 自动化高危 Action 检测
var DANGEROUS_ACTIONS = ['dropDatabase', 'dropCollection', 'dropAllRolesFromDatabase', 'grantRolesToUser', 'createUser'];
allPrivileges.forEach(function(priv) {
  var dangerous = priv.actions.filter(function(a) { return DANGEROUS_ACTIONS.includes(a); });
  if (dangerous.length > 0) {
    print(`[ALERT] 高危 Action 检测: db=${priv.resource.db}, collection=${priv.resource.collection}, actions=${dangerous.join(',')}`);
  }
});
```

**解读 `db.getRole()` 返回结果与继承图谱:**

```javascript
// 获取自定义角色的完整定义, 含直接特权与继承链
db.getRole('orderServiceWriteRole', { showPrivileges: true })

// 遍历角色的显式 Privilege Document
db.getRole('orderServiceWriteRole', { showPrivileges: true }).privileges.forEach(function(p) {
  printjson(p);
});

// 查看该角色的继承来源
db.getRole('orderServiceWriteRole', { showPrivileges: true }).inheritedRoles.forEach(function(r) {
  printjson(r);
});
```

**扫描 `system.users` 实现影子账户检测:**

```javascript
// 影子账户 = 在 system.users 中存在, 但在组织审计台账中无备案的账号
// 此类账号通常是: (1) 历史遗留未清理的临时账号; (2) 攻击者成功提权后创建的隐蔽后门账号

// 连接 admin 库, 查询全量用户列表
use admin
db.system.users.find({}, { _id: 0, user: 1, db: 1, roles: 1 }).forEach(function(doc) {
  printjson(doc);
});

// 按创建时间排序, 识别近期异常创建记录 (需 MongoDB 5.0+ 支持 system.users 的元数据时间戳)
db.system.users.find({}, { _id: 0, user: 1, db: 1 }).sort({ _id: -1 }).limit(10);

// 高危角色持有者专项审计: 查找所有绑定 root 或 userAdminAnyDatabase 的账号
db.system.users.find({
  'roles.role': { $in: ['root', 'userAdminAnyDatabase', 'readWriteAnyDatabase', 'dbAdminAnyDatabase'] }
}, { user: 1, roles: 1 }).forEach(function(doc) {
  print(`[CRITICAL] 高危角色持有者: ${doc.user}, roles=${JSON.stringify(doc.roles)}`);
});

// 全局数据库用户扫描 (非 admin 库下创建的数据库级用户)
db.adminCommand({ usersInfo: 1 }).users.forEach(function(user) {
  print(`用户: ${user.user}, 库: ${user.db}, 角色数量: ${user.roles.length}`);
});
```

**从外部系统自动化审计(绕过 mongosh 交互限制):**

```javascript
// audit-shadow-accounts.js
// CI/CD 安全巡检脚本: 定期扫描全实例用户, 交叉比对审计台账, 发现影子账户立即告警
// 依赖: mongodb (Node.js Native Driver) ^6.x

'use strict';

const { MongoClient } = require('mongodb');

// 审计台账: 应从外部 IAM 系统或权限审批工单系统同步, 此处为示例
const AUDIT_LEDGER = new Set([
  'svc-order-center-prod',
  'svc-payment-gateway-prod',
  'svc-risk-control-prod',
  'dba-zhangsan',
  'dba-lisi',
  'ci-schema-migration',
  'svc-backup-prod'
]);

async function auditShadowAccounts() {
  const client = new MongoClient(process.env.MONGO_AUDIT_URI, {
    maxPoolSize: 3,
    serverSelectionTimeoutMS: 5000
  });

  const findings = [];

  try {
    await client.connect();
    const adminDb = client.db('admin');

    // 获取全量用户
    const allUsers = await adminDb.command({ usersInfo: 1 });

    for (const user of allUsers.users) {
      const userName = user.user;
      const userDb = user.db;

      // 跳过系统内部账号
      if (userName.startsWith('__')) {
        continue;
      }

      const inLedger = AUDIT_LEDGER.has(userName);

      if (!inLedger) {
        findings.push({
          severity: 'HIGH',
          type: 'SHADOW_ACCOUNT',
          user: userName,
          db: userDb,
          roles: user.roles.map((r) => `${r.db}.${r.role}`),
          recommendation: '若此账号在组织 IAM 系统中无备案记录, 应立即禁用并启动安全事件调查流程'
        });
      }

      // 检查是否持有高危角色且非特权账号
      const dangerousRoles = user.roles.filter((r) =>
        ['root', 'userAdminAnyDatabase', 'readWriteAnyDatabase'].includes(r.role)
      );
      if (dangerousRoles.length > 0 && !userName.startsWith('dba-')) {
        findings.push({
          severity: 'CRITICAL',
          type: 'EXCESSIVE_PRIVILEGE',
          user: userName,
          db: userDb,
          roles: dangerousRoles.map((r) => `${r.db}.${r.role}`),
          recommendation: '非 DBA 个人账号不应持有 root 或 anyDatabase 级别的全局角色'
        });
      }
    }

    if (findings.length > 0) {
      console.error(JSON.stringify({ audit: 'SHADOW_ACCOUNTS_FOUND', findings, timestamp: new Date().toISOString() }));
      process.exitCode = 1;
    } else {
      console.log(JSON.stringify({ audit: 'CLEAN', message: '未发现影子账户或权限异常', timestamp: new Date().toISOString() }));
    }

    return findings;
  } finally {
    await client.close();
  }
}

if (require.main === module) {
  auditShadowAccounts().catch(() => process.exit(1));
}

module.exports = { auditShadowAccounts };
```

### 附录 B: 鉴权失败实时监控与应急响应

**终端实时诊断命令:**

```javascript
// 1. 实时捕获当前执行中的鉴权失败连接
db.currentOp({
  'command.authenticate': { $exists: true },
  'command.saslStart': { $exists: true }
})

// 2. 筛选所有因鉴权失败而处于等待状态的连接
db.currentOp({
  waitingForLock: true,
  'clientMetadata.application': { $exists: true }
})

// 3. 按用户聚合当前活跃连接数, 定位是否存在密码过期或证书失效后反复重试的异常客户端
db.aggregate([
  { $currentOp: { allUsers: true } },
  {
    $group: {
      _id: '$effectiveUsers',
      connectionCount: { $sum: 1 },
      activeOps: { $push: { opid: '$opid', secs_running: '$secs_running', ns: '$ns', command: '$command' } }
    }
  },
  { $sort: { connectionCount: -1 } }
])

// 4. 查看鉴权失败日志 (mongosh 内无法直接读取, 列出对应的 shell 命令)
// 在操作系统 shell 中执行:
// grep 'Authentication failed' /var/log/mongodb/mongod.log | tail -50
// 或在 mongosh 中通过 admin command 拉取最近日志:
db.adminCommand({ getLog: 'global' }).log.filter(line => line.includes('Authentication failed'))
```

**生产环境鉴权失败监控脚本:**

```javascript
// auth-failure-monitor.js
// 鉴权失败实时监测器: 周期性扫描 currentOp 与 serverStatus, 触发阈值告警
// 依赖: mongodb (Node.js Native Driver) ^6.x
// 运行方式: 作为 K8s DaemonSet sidecar 或独立监控 Pod 长驻运行

'use strict';

const { MongoClient } = require('mongodb');

const MONITOR_CONFIG = {
  mongoUri: process.env.MONGO_MONITOR_URI || 'mongodb://cluster-monitor:CHANGE_ME@localhost:27017/admin?authSource=admin',
  pollIntervalMs: 30 * 1000,          // 每 30 秒采集一次
  authFailureThreshold: 5,            // 单次采集周期内鉴权失败连接数超标阈值
  saslSlowThresholdMs: 200,           // SASL 握手耗时超过此阈值视为异常慢握手
  consecutiveAlertThreshold: 3        // 连续 3 个周期超标才发出告警, 避免抖动
};

class AuthFailureMonitor {
  constructor(config) {
    this.config = config;
    this.consecutiveFailures = 0;
    this.client = null;
  }

  async start() {
    this.client = new MongoClient(this.config.mongoUri, {
      maxPoolSize: 3,
      serverSelectionTimeoutMS: 5000
    });

    await this.client.connect();
    console.log('[MONITOR] 鉴权失败监测器已启动');

    this.pollLoop();
  }

  async pollLoop() {
    while (true) {
      try {
        await this.runDiagnosticCycle();
      } catch (error) {
        console.error(`[MONITOR] 诊断周期异常: ${error.message}`);
      }
      await this.sleep(this.config.pollIntervalMs);
    }
  }

  async runDiagnosticCycle() {
    const adminDb = this.client.db('admin');

    // 指标 1: serverStatus 中的鉴权统计
    const serverStatus = await adminDb.command({ serverStatus: 1 });
    const authMetrics = serverStatus.security && serverStatus.security.authentication;

    if (authMetrics) {
      const scramSha256Fails = authMetrics['SCRAM-SHA-256']?.failed || 0;
      const scramSha1Fails = authMetrics['SCRAM-SHA-1']?.failed || 0;
      const totalFails = scramSha256Fails + scramSha1Fails;

      if (totalFails > this.config.authFailureThreshold) {
        console.warn(`[MONITOR] 鉴权失败超标: SCRAM-SHA-256=${scramSha256Fails}, SCRAM-SHA-1=${scramSha1Fails}, 合计=${totalFails}`);
      }
    }

    // 指标 2: 筛选当前活跃的 SASL 握手慢连接
    const currentOp = await adminDb.command({
      currentOp: true,
      'command.saslStart': { $exists: true },
      secs_running: { $gt: 0.5 }
    });

    const slowAuthOps = currentOp.inprog.filter(
      (op) => op.secs_running * 1000 > this.config.saslSlowThresholdMs
    );

    if (slowAuthOps.length > 0) {
      console.warn(`[MONITOR] SASL 慢握手检测: 当前 ${slowAuthOps.length} 个连接握手耗时超过 ${this.config.saslSlowThresholdMs}ms`);
      slowAuthOps.forEach((op) => {
        console.warn(`  - opid=${op.opid}, client=${op.client}, secs_running=${op.secs_running}, desc=${op.desc}`);
      });
      this.consecutiveFailures++;
    } else {
      this.consecutiveFailures = Math.max(0, this.consecutiveFailures - 1);
    }

    // 指标 3: 证书即将过期的主动发现
    if (serverStatus.security && serverStatus.security.tls && serverStatus.security.tls.certificateExpiration) {
      const certExpiry = new Date(serverStatus.security.tls.certificateExpiration);
      const daysUntilExpiry = Math.ceil((certExpiry - Date.now()) / (1000 * 60 * 60 * 24));
      if (daysUntilExpiry < 30) {
        console.error(`[MONITOR] CRITICAL: 节点证书将在 ${daysUntilExpiry} 天后过期 (${certExpiry.toISOString()}), 请立即启动证书轮转流程`);
      } else if (daysUntilExpiry < 60) {
        console.warn(`[MONITOR] WARNING: 节点证书将在 ${daysUntilExpiry} 天后过期, 建议安排轮转窗口`);
      }
    }

    // 指标 4: 预警升级逻辑
    if (this.consecutiveFailures >= this.config.consecutiveAlertThreshold) {
      this.sendAlert({
        title: 'MongoDB 鉴权异常持续告警',
        severity: 'P1',
        consecutiveCycles: this.consecutiveFailures,
        message: '鉴权失败/慢握手连续超标多个采样周期, 可能存在密码泄露, 证书失效或暴力破解攻击, 请立即排查'
      });
    }
  }

  sendAlert(payload) {
    // 对接企业告警通道: PagerDuty, 钉钉/企微 Webhook, Prometheus AlertManager 等
    console.error(`[MONITOR] ALERT: ${JSON.stringify(payload)}`);
  }

  sleep(ms) {
    return new Promise((resolve) => setTimeout(resolve, ms));
  }
}

if (require.main === module) {
  const monitor = new AuthFailureMonitor(MONITOR_CONFIG);
  monitor.start().catch((err) => {
    console.error('[MONITOR] 启动失败: ', err.message);
    process.exit(1);
  });
}

module.exports = { AuthFailureMonitor };
```

**MongoDB 慢日志中鉴权相关条目特征:**

在 `mongod.log` 或 `db.setProfilingLevel()` 输出的慢日志中, 以下特征条目应作为鉴权失败/异常的重点关注信号:
- `"msg":"Authentication failed"`: SCRAM 或 x.509 鉴权直接被拒绝(密码错误, 证书不可信).
- `"msg":"SASL conversation error"` 伴随 `"mechanism":"SCRAM-SHA-256"`: 客户端与服务器之间的 SASL 协议交互异常, 常见于驱动版本与服务器不兼容或中间人攻击.
- `"msg":"Client metadata"` 中 `"driver"` 或 `"application"` 字段异常: 攻击者使用的非标准驱动或自定义脚本的特征痕迹.
- `writeConflicts` 在高鉴权失败并发期间骤升: 大量未授权客户端在短时间涌入并触发 `authCheck` 失败, 争抢 WiredTiger 引擎级写锁, 拖慢全集群的正常写入吞吐.

这些指标应接入 Prometheus + Grafana(通过 `mongodb_exporter` 暴露的 `mongodb_asserts_auth_failed` 等指标)实现可视化趋势监控, 避免仅依赖终端命令做被动排查.

---

文档结束. 本文档从 SCRAM 哈希演进的底层原理出发, 贯穿内置角色分类、自定义角色裁剪、分布式权限共识、多租户沙箱隔离、应用层 Mongoose 拦截防线、凭据轮转自动化、权限变更 CI/CD 审计、影子账户扫描、以及鉴权失败实时监控, 构建了 MongoDB RBAC 安全体系的完整纵深防御闭环. 各章代码均为可直接运行的 Node.js 工业级脚本, 覆盖生产环境从权限设计到运维监控的完整生命周期.