# MongoDB 索引体系操作速查指南

> 定位说明: 本文档为纯粹的 mongosh 终端命令速查手册, 不涉及 WiredTiger 底层内存结构或 B-Tree 内核实现原理, 所有示例均可直接在 mongosh 中复制执行. 全文术语保留英文原词, 标点统一使用半角符号.

---

## 1. 10 种索引类型终端创建与使用规格

### 1.1 单键索引 (Single Field Index)

MongoDB 会为每个集合的 `_id` 字段自动创建唯一的单键索引, 该索引无法被删除, 是查询兜底的最后保障.

```javascript
// 查看集合现有索引, 可见 _id_ 索引默认存在
db.users.getIndexes()

// 对普通顶层字段创建单键索引
db.users.createIndex({ age: 1 })

// 对嵌套文档路径创建单键索引, 使用点号语法定位子字段
db.users.createIndex({ "address.city": 1 })

// 验证嵌套路径索引是否生效
db.users.find({ "address.city": "Shanghai" }).explain("queryPlanner")

// 单键索引支持任意方向排序, 升序索引可高效支撑降序排序 (反向扫描即可)
db.users.find().sort({ age: -1 }).explain("executionStats")
// 即使 age 索引为升序 {age:1}, 降序排序仍可命中 IXSCAN (方向为 backward)
```

### 1.2 复合索引 (Compound Index) 与 ESR 黄金法则

复合索引用于支撑多条件组合查询, 字段顺序决定了索引的实际可用范围.

#### 1.2.1 最左匹配原则 (Leftmost Prefix Rule)

```javascript
// 创建三字段复合索引
db.users.createIndex({ age: 1, status: 1, score: -1 })

// 以下查询均可命中该索引 (满足最左前缀):
db.users.find({ age: 25 })                                              // 使用 age
db.users.find({ age: 25, status: "active" })                            // 使用 age + status
db.users.find({ age: 25, status: "active", score: { $gt: 80 } })        // 使用全部三字段

// 以下查询无法命中该索引 (跳过最左字段):
db.users.find({ status: "active" })                                     // 跳过 age, 全表扫描
db.users.find({ score: { $gt: 80 } })                                   // 跳过 age + status, 全表扫描
db.users.find({ status: "active", score: { $gt: 80 } })                 // 跳过 age, 全表扫描
```

#### 1.2.2 ESR (Equality-Sort-Range) 黄金次序原则

复合索引字段排列应遵循 **Equality 字段在前, Sort 字段居中, Range 字段在后** 的顺序, 以最大化索引利用率并避免内存排序.

```javascript
// 查询模式: 等值 status, 排序 createdAt, 范围 score
// 正确 ESR 顺序:
db.orders.createIndex({ status: 1, createdAt: 1, score: 1 })

db.orders.find({ status: "active", score: { $gt: 60 } })
  .sort({ createdAt: 1 })
  .explain("executionStats")
// winningPlan 中无 SORT 阶段, 索引完美覆盖查询

// 错误顺序: Range 字段 score 提前, Sort 字段 createdAt 置后
db.orders.createIndex({ status: 1, score: 1, createdAt: 1 })

db.orders.find({ status: "active", score: { $gt: 60 } })
  .sort({ createdAt: 1 })
  .explain("executionStats")
// score 范围扫描截断索引有序性, createdAt 无法继续依赖索引顺序
// 执行计划中出现 SORT 阶段 (内存排序惩罚)

// 多 Range 场景: 先等值, 再多范围字段中选选择性最高的排前
db.orders.createIndex({ status: 1, price: 1, qty: 1 })
```

ESR 适用条件速判:

| 情况 | 处理方式 |
| --- | --- |
| 查询无 Sort | E, R 字段按选择性高低排列即可 |
| 查询有 Sort | 严格 ESR: Sort 字段必须置于所有 Range 字段之前 |
| 多等值字段 | 选择性最高的等值字段排在复合索引最前, 以最大程度缩小扫描范围 |
| 多范围字段 | 选择性最高的范围字段排在复合索引最前 |
| Sort 方向混合 | 索引方向必须与 Sort 完全一致或完全相反, 否则索引无法用于排序 |

#### 1.2.3 Sort 方向与索引方向匹配规则

```javascript
// 索引定义: { age: 1, score: -1 }
db.users.createIndex({ age: 1, score: -1 })

// 完全一致: age 升序 + score 降序, 可走索引排序
db.users.find({ age: 25 }).sort({ age: 1, score: -1 })

// 完全取反: age 降序 + score 升序, 索引反向扫描可覆盖
db.users.find({ age: 25 }).sort({ age: -1, score: 1 })

// 混合方向: age 升序 + score 升序, 索引方向不一致 -> SORT 内存排序
db.users.find({ age: 25 }).sort({ age: 1, score: 1 }).explain("executionStats")
```

#### 1.2.4 复合索引中 Sort 字段的 Range 陷阱

```javascript
// 索引: { status: 1, age: 1, score: 1 }
db.users.createIndex({ status: 1, age: 1, score: 1 })

// 正确: status 等值, age 范围, score 排序 -> age 范围后 score 排序无法走索引
db.users.find({ status: "active", age: { $gt: 25 } })
  .sort({ score: 1 })
  .explain("executionStats")
// 出现 SORT 阶段! 因为 age 的范围查询截断了索引对 score 的有序性

// 修正方案: 将 score 移到 age 之前, 或拆分索引
db.users.createIndex({ status: 1, score: 1, age: 1 })
```

### 1.3 多键索引 (Multikey Index)

对数组字段创建索引时, MongoDB 会自动转换为 Multikey Index, 为数组中每个元素单独建立索引条目.

```javascript
// tags 字段为数组, 创建索引后自动识别为 multikey
db.products.createIndex({ tags: 1 })

// 验证 multikey 属性
db.products.find({ tags: "electronics" }).explain("executionStats")
// 关注 winningPlan.inputStage.isMultiKey 字段是否为 true

// 检测索引是否为 multikey: 通过 $indexStats 查看
db.products.aggregate([{ $indexStats: {} }])

// 复合多键索引的核心限制: 一个复合索引中最多只能有一个字段为数组类型
// 原因: 若两字段均为数组, 索引条目将产生笛卡尔积爆炸
db.products.createIndex({ tags: 1, categories: 1 })
// MongoServerError: cannot index parallel arrays [tags] and [categories]

// 合法: 一个数组字段 + 多个标量字段的复合多键索引
db.products.createIndex({ tags: 1, price: 1, stock: 1 })
// tags 数组中每个元素与 price, stock 组成独立索引条目

// 行为细节: 一旦某次插入/更新将索引字段变为数组, 该索引将永久标记为 multikey
// 即使后续将数组清空或改为标量, multikey 标记也不会回退, 且不支持 Covered Query
```

**Multikey 索引与 Covered Query 的互斥关系:**

```javascript
// Multikey 索引永远无法实现 Covered Query (索引覆盖查询)
// 原因: MongoDB 需检查数组中其余元素的索引条目以确认结果完整性
db.products.createIndex({ tags: 1, name: 1 })

db.products.find(
  { tags: "electronics" },
  { _id: 0, tags: 1, name: 1 }
).explain("executionStats")
// 即使查询字段与投影完全被索引覆盖, totalDocsExamined 也不为 0
// multikey 索引的天然限制, 无法绕过
```

### 1.4 全文索引 (Text Index)

```javascript
// 创建复合 text 索引, 多字段共享同一份倒排索引
db.articles.createIndex({ title: "text", content: "text" })

// 一个集合只能存在一个 text 索引, 重复创建将报错
db.articles.createIndex({ summary: "text" })
// IndexOptionsConflict: only one text index per collection allowed

// 创建时显式指定字段权重 (weight), 影响最终 textScore 计算
db.articles.createIndex(
  { title: "text", content: "text", tags: "text" },
  { weights: { title: 10, content: 5, tags: 3 }, name: "fulltext_idx" }
)
// title 中出现的匹配词得分权重大于 content 与 tags

// 指定索引的默认语言, 影响分词与停用词策略
db.articles.createIndex(
  { content: "text" },
  { default_language: "english" }
)
// english 语言采用英语词干提取 (stemming), "running" 可匹配 "run"

// language_override: 允许每个文档通过某字段覆盖默认语言设置
db.articles.createIndex(
  { content: "text" },
  { default_language: "english", language_override: "lang" }
)
db.articles.insertOne({ content: "Bonjour le monde", lang: "french" })
// 此文档按法语规则分词

// 查看支持的完整语言列表
db.articles.aggregate([{ $listSearchIndexes: {} }])
// 常用: "english", "french", "german", "spanish", "chinese", "none" (关闭词干提取)
```

**文本检索命令:**

```javascript
// 使用 $text 配合 $search 进行全文检索
db.articles.find({ $text: { $search: "mongodb performance" } })

// 短语精确检索 (双引号包裹)
db.articles.find({ $text: { $search: "\"sharding strategy\"" } })

// 关键词排除 (减号前缀)
db.articles.find({ $text: { $search: "mongodb -mysql" } })

// 结合 textScore 元数据对结果按相关度排序
db.articles.find(
  { $text: { $search: "mongodb performance" } },
  { score: { $meta: "textScore" } }
).sort({ score: { $meta: "textScore" } })

// 聚合管道中 $text 必须位于 $match 第一阶段
db.articles.aggregate([
  { $match: { $text: { $search: "replica set" } } },
  { $sort: { score: { $meta: "textScore" } } },
  { $project: { title: 1, score: { $meta: "textScore" } } }
])

// 中文分词提示: 默认 text 索引按空格与标点切词, 无法正确切分连续中文
// 如需中文分词, 需引入外部方案 (Atlas Search 自带 CJK 分词器, 自建集群需第三方插件)
// 将 default_language 设为 "none" 可禁用词干提取, 仅做简单分词 + 停用词过滤
```

### 1.5 地理空间索引 (Geospatial Index)

#### 1.5.1 2dsphere 球面索引 (GeoJSON)

```javascript
db.places.createIndex({ location: "2dsphere" })

// 支持的全部 GeoJSON 几何体类型:

// Point (点) -- 经度在前, 纬度在后
db.places.insertOne({
  name: "Coffee Shop",
  location: { type: "Point", coordinates: [121.47, 31.23] }
})

// LineString (线)
db.routes.insertOne({
  name: "Bus Route 1",
  path: { type: "LineString", coordinates: [[121.40, 31.20], [121.45, 31.22], [121.50, 31.25]] }
})

// Polygon (多边形) -- 首尾坐标必须闭合
db.zones.insertOne({
  name: "Downtown",
  area: {
    type: "Polygon",
    coordinates: [[[121.40, 31.20], [121.50, 31.20], [121.50, 31.30], [121.40, 31.30], [121.40, 31.20]]]
  }
})

// MultiPoint / MultiLineString / MultiPolygon / GeometryCollection 同理
```

**2dsphere 查询命令全集:**

```javascript
// $near: 按距离由近到远排序, 可指定 maxDistance
db.places.find({
  location: {
    $near: {
      $geometry: { type: "Point", coordinates: [121.47, 31.23] },
      $maxDistance: 5000,
      $minDistance: 100     // 可选: 排除指定半径内的结果
    }
  }
})

// $geoNear 聚合阶段: 比 $near 更强大, 可返回计算距离, 支持更多选项
db.places.aggregate([
  {
    $geoNear: {
      near: { type: "Point", coordinates: [121.47, 31.23] },
      distanceField: "distance",        // 距离值写入此字段 (单位: 米)
      maxDistance: 5000,
      minDistance: 100,
      spherical: true,
      query: { category: "cafe" },      // 额外过滤条件
      includeLocs: "location",          // 输出中保留坐标
      key: "location"                   // 指定使用的 2dsphere 索引字段
    }
  }
])

// $geoWithin: 查询落在指定几何体内的文档 (不排序, 不返回距离)
db.places.find({
  location: {
    $geoWithin: {
      $geometry: {
        type: "Polygon",
        coordinates: [[[121.40, 31.20], [121.50, 31.20], [121.50, 31.30], [121.40, 31.30], [121.40, 31.20]]]
      }
    }
  }
})

// $geoWithin + $centerSphere: 圆形区域检索 (简化写法, 半径以弧度计)
db.places.find({
  location: {
    $geoWithin: {
      $centerSphere: [[121.47, 31.23], 10 / 6378100]
      // 第二个参数 = 半径(米) / 地球半径(米), 结果单位为弧度
    }
  }
})

// $geoIntersects: 查询几何体与给定几何体相交的文档 (适用于线, 多边形等)
db.routes.find({
  path: {
    $geoIntersects: {
      $geometry: { type: "Polygon", coordinates: [...] }
    }
  }
})
```

**$near 与 $geoNear 的关键差异:**

| 特性 | $near (查询操作符) | $geoNear (聚合阶段) |
| --- | --- | --- |
| 返回距离 | 不返回 | 返回 (写入 distanceField) |
| 额外过滤 | 仅限同一 find() 条件 | 支持 query 子句 |
| 管道位置 | N/A (find 层面) | 必须为聚合管道第一阶段 |
| 结果数量限制 | 默认 100 (可调) | 可通过 limit 精确控制 |
| 支持 $minDistance | 是 | 是 |

#### 1.5.2 2d 平面索引 (Legacy)

```javascript
db.legacyPlaces.createIndex({ coord: "2d" })

// 2d 索引仅存储单对坐标 [x, y], 不支持 GeoJSON
db.legacyPlaces.insertOne({ name: "Point A", coord: [121.47, 31.23] })

// $near 平面检索
db.legacyPlaces.find({ coord: { $near: [121.47, 31.23] } })

// $geoWithin + $center (平面圆形, 半径与坐标系单位一致)
db.legacyPlaces.find({
  coord: { $geoWithin: { $center: [[121.47, 31.23], 5] } }
})

// $geoWithin + $box (矩形)
db.legacyPlaces.find({
  coord: { $geoWithin: { $box: [[121.40, 31.20], [121.50, 31.30]] } }
})

// 2d 索引高级选项
db.legacyPlaces.createIndex(
  { coord: "2d" },
  {
    min: -1000,     // 坐标最小值边界
    max: 1000,      // 坐标最大值边界
    bits: 32        // 精度位深 (默认 26, 增大提升精度但增加索引体积)
  }
)
```

**2dsphere vs 2d 选择决策:**

| 考量 | 2dsphere | 2d |
| --- | --- | --- |
| 坐标系 | WGS84 球面 (经纬度) | 平面笛卡尔 |
| 几何类型 | GeoJSON (Point / LineString / Polygon 等) | 仅点坐标 |
| 地球曲率 | 自动考虑 | 不适用 |
| 典型场景 | 地图, 导航, LBS | 游戏网格, 自定义平面坐标 |

### 1.6 哈希索引 (Hashed Index)

```javascript
// 对字段值进行哈希运算后建立索引, 索引条目均匀分布
db.events.createIndex({ user_id: "hashed" })

// 哈希索引仅支持等值查询, 范围查询无法利用该索引
db.events.find({ user_id: "u_1001" }).explain("queryPlanner")
// winningPlan.stage: IXSCAN

db.events.find({ user_id: { $gt: "u_1001" } }).explain("queryPlanner")
// winningPlan.stage: COLLSCAN (哈希值已打乱原始排序关系)

// 主要应用场景: 配合 shardCollection 实现哈希分片, 写入压力均匀分散
sh.enableSharding("mydb")
sh.shardCollection("mydb.events", { user_id: "hashed" })

// 哈希碰撞说明: MongoDB 使用 MD5 派生哈希, 碰撞概率极低
// 即使是碰撞, 索引条目仅在同一 bucket 内以链表形式解决, 不影响查询正确性
```

### 1.7 通配符索引 (Wildcard Index)

```javascript
// 针对动态 schema 场景, 对未知子字段集合统一建立兜底索引
db.dynamicForms.createIndex({ "customFields.$**": 1 })

// 任意 customFields 下的子路径查询均可命中该索引
db.dynamicForms.find({ "customFields.referralCode": "A100" }).explain("queryPlanner")

// 对整个文档的所有字段建立通配符索引, 代价极高, 仅建议用于探索阶段
db.dynamicForms.createIndex({ "$**": 1 })

// Wildcard 索引的高级限定选项
db.dynamicForms.createIndex(
  { "$**": 1 },
  {
    wildcardProjection: {               // 限定通配符覆盖的字段范围
      customFields: 1,                  // 仅对 customFields 子树建立索引
      _id: 0                            // 排除 _id
    }
  }
)

// Wildcard 索引与复合索引组合
db.dynamicForms.createIndex(
  { tenantId: 1, "customFields.$**": 1 }  // tenantId 固定键 + 动态键
)

// 性能提示: wildcard index 为每个文档的每个字段路径生成独立索引条目
// 写入放大效应明显, 索引体积与字段数量呈正相关, 不建议在高写入吞吐集合上长期使用
// 索引选择性也低于针对性设计的普通索引
```

### 1.8 TTL 索引 (Time-To-Live Index)

```javascript
// 基础 TTL: createdAt 为 Date 类型, 文档 60 秒后过期
db.sessions.createIndex({ createdAt: 1 }, { expireAfterSeconds: 60 })

// 验证写入与过期
db.sessions.insertOne({ createdAt: new Date(), token: "abc123" })

// 使用数组字段实现精确过期时刻 (数组中任一 Date 值过期即删除文档)
db.notifications.createIndex({ expireAt: 1 }, { expireAfterSeconds: 0 })
db.notifications.insertOne({
  message: "Limited offer",
  expireAt: [ISODate("2026-06-19T12:00:00Z")]
})

// 机制说明:
// 1. TTL 删除由后台 TTLMonitor 线程驱动, 每隔 60 秒扫描一次过期索引
// 2. 实际删除延迟 = 过期时间 + 0~60 秒扫描间隔, 不适用于强实时过期场景
// 3. TTL 索引字段必须为 Date 类型或包含 Date 元素的数组
// 4. 复合 TTL 索引: expireAfterSeconds 仅对第一个字段生效
db.sessions.createIndex({ createdAt: 1, userId: 1 }, { expireAfterSeconds: 3600 })

// 查看 TTL 索引的过期配置
db.sessions.getIndexes().filter(i => i.expireAfterSeconds !== undefined)
```

### 1.9 部分索引 (Partial Index)

```javascript
// 仅对 status 为 active 的文档建立索引, 减少索引体积
db.orders.createIndex(
  { customerId: 1 },
  { partialFilterExpression: { status: "active" } }
)

// 查询条件必须显式包含 partialFilterExpression 中的过滤条件
db.orders.find({ customerId: "c001", status: "active" }).explain("queryPlanner")
// 命中 partial index

db.orders.find({ customerId: "c001" }).explain("queryPlanner")
// 优化器无法确认是否覆盖全部目标文档 -> 不选该索引 -> COLLSCAN

// Partial Index 与 Unique 组合: 唯一性约束仅对已索引的子集生效
db.users.createIndex(
  { email: 1 },
  {
    unique: true,
    partialFilterExpression: { email: { $exists: true } }
  }
)
// 多文档可以同时缺少 email 字段, 不违反唯一约束 (缺失字段不在索引中)
// 但任意两个拥有 email 字段的文档, email 值必须唯一

// Partial Index 高价值场景:
// 1. 某状态仅占总量 5%, 但占据 90% 查询 -- 索引体积缩减 95%
// 2. 历史数据归档后极少访问字段 -- 仅对近期活跃数据建索引
// 3. 结合 sparse + partial 实现精细化的选择性索引策略
db.orders.createIndex(
  { shippedDate: 1 },
  {
    partialFilterExpression: {
      status: { $in: ["shipped", "delivered"] },
      shippedDate: { $exists: true }
    }
  }
)
```

### 1.10 稀疏索引 (Sparse Index)

```javascript
// 仅对存在 phone 字段的文档建立索引条目
db.users.createIndex({ phone: 1 }, { sparse: true })

// Sparse 与 Unique 组合: 允许多个文档同时缺失索引字段
db.users.createIndex({ phone: 1 }, { unique: true, sparse: true })
// 多个文档不包含 phone 字段 -> 不违反唯一约束
// 多个文档 phone = null (显式 null) -> 违反唯一约束 (null 仍然有值, 会被索引入库)

// 行为陷阱一: Sparse 索引不能保证统计完整性
// 以下 count 在使用该索引时, 不包含未设置 phone 字段的文档
db.users.find({ phone: { $exists: true } }).count()

// 行为陷阱二: sort 时缺失字段的文档被排除
db.users.find().sort({ phone: 1 })
// 若查询优化器选择了 sparse 索引来满足排序, 则缺少 phone 的文档不会出现在结果中

// 行为陷阱三: Sparse 索引无法用于 $exists: false 查询
db.users.find({ phone: { $exists: false } })
// 不会使用 sparse 索引 (因为不存在的字段不在索引中)
// 始终退化为 COLLSCAN
```

**Sparse vs Partial 选择决策:**

| 考量 | Sparse | Partial |
| --- | --- | --- |
| 索引条件 | 仅判断字段是否存在 | 支持任意复杂过滤表达式 |
| Unique 组合 | 允许多文档缺字段 | 允许多文档不满足 partialFilter |
| 典型场景 | 可选字段 (如 phone) | 业务状态子集 (如 active 订单) |
| 推荐 | Partial 逐渐取代 Sparse (表达能力更强) | 优先使用 |

---

## 2. 索引属性精细控制命令

### 2.1 唯一索引 (Unique)

```javascript
// 强制 email 字段值在集合内唯一
db.users.createIndex({ email: 1 }, { unique: true })

// 插入重复值验证约束
db.users.insertOne({ email: "test@example.com" })
db.users.insertOne({ email: "test@example.com" })
// E11000 duplicate key error collection

// 复合唯一索引: 组合值唯一 (每个用户在每个组中只有一条记录)
db.memberships.createIndex({ userId: 1, groupId: 1 }, { unique: true })

// 唯一索引 + 部分索引: 仅对满足条件的子集施加唯一约束
db.users.createIndex(
  { deletedAt: 1, email: 1 },
  { unique: true, partialFilterExpression: { deletedAt: { $exists: false } } }
)
// 未删除的文档 email 必须唯一; 已删除的文档可重复使用同一 email

// 唯一索引允许 null 值, 但多个文档的 null 值视为重复 (违反唯一约束)
// 解决方法: 结合 sparse 或 partial 排除 null
db.users.createIndex({ optionalEmail: 1 }, { unique: true, sparse: true })
```

### 2.2 大小写不敏感索引 (Collation)

```javascript
// strength 参数说明:
// 1: 忽略大小写 + 忽略重音符号 (Primary)
// 2: 忽略大小写, 保留重音区分 (Secondary)
// 3: 区分大小写 + 区分重音 (Tertiary, 默认)

// 创建 collation 索引
db.users.createIndex(
  { name: 1 },
  { collation: { locale: "en", strength: 2 } }
)

// 查询时必须显式指定相同 collation, 否则无法命中该索引
db.users.find({ name: "alice" }).collation({ locale: "en", strength: 2 })

// 未指定 collation 的查询, 优化器会跳过 collation 索引
db.users.find({ name: "alice" })
// 使用默认二进制比较索引 (如有) 或 COLLSCAN

// locale 支持的值: "en", "zh", "fr", "de", "ja", "ko", "simple" (ICU locale 规范)
// "simple" 使用 Unicode 标准排序, 不附加任何语言特定的规则

// 复合索引中混合 collation 与非 collation 字段
db.users.createIndex(
  { status: 1, name: 1 },
  { collation: { locale: "en", strength: 1 } }
)
// 整个索引共享同一 collation, 不可能对 status 用默认排序对 name 用 collation
```

### 2.3 隐藏索引 (Hidden)

```javascript
// 创建时直接指定为 hidden, 索引继续维护但优化器不可见
db.orders.createIndex({ status: 1 }, { hidden: true })

// 对已存在索引动态隐藏 (下线前安全验证)
db.orders.hideIndex("status_1")

// 观察隐藏后查询计划是否退化为 COLLSCAN
db.orders.find({ status: "shipped" }).explain("queryPlanner")

// 确认无影响后正式删除 (比直接 drop 安全)
db.orders.dropIndex("status_1")

// 若发现业务异常, 快速恢复
db.orders.unhideIndex("status_1")

// 隐藏索引的运维工作流:
// 1. hideIndex -> 观察业务指标 (延迟, 错误率)
// 2. 观察期 (建议 >= 1 个完整业务周期, 如 24 小时)
// 3. 确认无影响 -> dropIndex
// 4. 发现异常 -> unhideIndex 瞬间恢复, 无需重建
```

### 2.4 自定义索引名称与构建选项

```javascript
// 显式指定索引名称 (不指定则 MongoDB 自动拼接: field1_direction_field2_direction)
db.orders.createIndex(
  { status: 1, priority: -1, createdAt: 1 },
  { name: "idx_orders_esr" }
)

// 索引名称长度上限 127 字符, 超出自动截断

// 构建模式: foreground (阻塞, 默认) vs background (非阻塞, 旧版本显式指定)
db.orders.createIndex({ priority: 1 }, { background: true })
// MongoDB 4.2+: 索引构建默认为非阻塞式, background 选项保留但无实际作用

// 多个索引并行构建 (比逐个 createIndex 更高效, 仅需一次全表扫描)
db.orders.createIndexes([
  { key: { status: 1 }, name: "idx_status" },
  { key: { priority: -1 }, name: "idx_priority" },
  { key: { createdAt: 1 }, name: "idx_created" }
])

// createIndexes 是推荐的批量创建方式, 多个索引共享一次全集合扫描
```

---

## 3. Explain 深度分析与性能调优指标

### 3.1 三种 Explain 模式深度诊断

```javascript
// queryPlanner: 仅展示优化器选定计划, 不执行查询, 速度最快
db.orders.find({ status: "active" }).explain("queryPlanner")

// executionStats: 实际执行并采集统计, 包含扫描数与耗时
db.orders.find({ status: "active" }).explain("executionStats")

// allPlansExecution: 在 executionStats 基础上展示全部候选计划的部分执行情况
db.orders.find({ status: "active" }).explain("allPlansExecution")
```

### 3.2 关键执行阶段 (Stages) 全览

```javascript
// IXSCAN: 索引扫描 (Index Scan) -- 命中索引
// 关注字段: indexName (使用的索引), direction (forward/backward), indexBounds
db.orders.find({ status: "active" }).explain("executionStats")
// winningPlan.inputStage.stage === "IXSCAN"

// COLLSCAN: 全表扫描 (Collection Scan) -- 性能恶化信号
db.orders.find({ remark: "test" }).explain("executionStats")
// winningPlan.stage === "COLLSCAN"

// FETCH: 根据索引条目回表抓取完整文档
// totalDocsExamined 反映回表的文档数
db.orders.find({ status: "active", remark: "test" }).explain("executionStats")

// SORT: 内存排序 (Sort) -- 无法依赖索引顺序时的惩罚
// 32MB 内存上限, 超出则查询失败
db.orders.find({ status: "active" }).sort({ remark: 1 }).explain("executionStats")

// SORT_KEY_GENERATOR: 逐文档提取排序键, 输入给 SORT 阶段

// SORT_MERGE: 合并多个已排序的输入流

// PROJECTION_DEFAULT / PROJECTION_COVERED:
// PROJECTION_COVERED 表示完全由索引覆盖, 无需 FETCH (Covered Query)

// SHARD_MERGE / SHARDING_FILTER: (分片集群) 合并各分片返回的结果

// LIMIT / SKIP: 限制返回条数 / 跳过

// TEXT: 全文检索阶段

// GEO_NEAR_2D / GEO_NEAR_2DSPHERE: 地理空间邻近检索阶段
```

### 3.3 核心报表字段深度解码

```javascript
db.orders.find({ status: "active" }).explain("executionStats")
```

| 字段 | 含义 | 理想值 |
| --- | --- | --- |
| `nReturned` | 最终返回给客户端的文档数 | 与查询预期一致 |
| `totalKeysExamined` | 索引扫描阶段检查的索引键总数 | 尽量接近 nReturned |
| `totalDocsExamined` | 为完成查询而实际读取的物理文档总数 | 尽量接近 nReturned (理想: Covered Query = 0) |
| `executionTimeMillis` | 查询总执行耗时 (毫秒) | 越低越好 |
| `executionStages.executionTimeMillisEstimate` | 该阶段估算耗时 | 定位瓶颈所在阶段 |
| `executionStages.works` | 该阶段执行的工作单元数 | 与扫描规模呈正相关 |
| `executionStages.advanced` | 该阶段传递给父阶段的结果数 | ≈ nReturned |
| `executionStages.needTime` | "索取下一批"但尚无结果的次数 | 高位高值提示 IO 等待 |
| `executionStages.saveState` / `restoreState` | yield 次数 (释放引擎给其他操作) | 频繁 yield 提示资源竞争 |
| `executionStages.isEOF` | 该阶段是否已遍历完毕 | 1 表示已完成 |
| `executionStages.docsExamined` | 该阶段检查的文档数 (适用 FETCH/COLLSCAN) | 尽量小 |
| `executionStages.keysExamined` | 该阶段检查的索引键数 (适用 IXSCAN) | 尽量接近 advanced |
| `docsExamined / nReturned` | 无效扫描比 | 越接近 1.0 越好; > 100 需优化 |
| `totalKeysExamined / nReturned` | 索引无效扫描比 | 越接近 1.0 越好; > 100 需优化 |

**性能劣化与索引问题的核心诊断公式:**

```javascript
// 扫描效率 = nReturned / totalDocsExamined
// < 0.01 (即扫描 > 100 条才返回 1 条): 索引选择性极差, 须立即优化

// 索引覆盖度 = (totalKeysExamined - totalDocsExamined) 的差值
// 差值为 0 且 totalDocsExamined = 0: Covered Query, 最优
// 差值小: 索引过滤能力强, 回表少
// 差值大: 索引无法有效过滤 -> 需重新设计字段组合
```

### 3.4 评估淘汰计划 (rejectedPlans)

```javascript
db.orders.find({ status: "active", priority: 1 }).explain("allPlansExecution")
```

`rejectedPlans` 数组展示优化器评估过但未采用的候选计划. 当集合上存在多个可能匹配的索引时, 优化器并行运行各候选计划的少量样本, 根据效率表现选出 `winningPlan`, 其余进入 `rejectedPlans`.

关键诊断信息:
- 若 `rejectedPlans` 中某计划的 `totalKeysExamined` 显著低于 `winningPlan`, 可能暗示统计信息过时或索引选择偏差
- 若 `winningPlan` 为 COLLSCAN 而 `rejectedPlans` 中存在 IXSCAN, 需排查索引的可用性

### 3.5 索引覆盖查询 (Covered Query)

Covered Query 指查询所需全部字段被索引完全覆盖, 无需回表 FETCH 文档, 是查询性能的最高形态.

```javascript
// 条件: 查询字段 + 投影字段全部被索引覆盖, 且 _id 必须显式排除
db.orders.createIndex({ status: 1, priority: 1, createdAt: 1 })

// Covered Query 示例: 全部字段均在索引中
db.orders.find(
  { status: "active" },
  { _id: 0, status: 1, priority: 1 }
).explain("executionStats")

// 验证是否 Cover:
// 1. winningPlan.stage 直接为 PROJECTION_COVERED (无 FETCH 阶段)
// 2. totalDocsExamined === 0

// 非 Covered 情况一: 投影包含 _id (除非 _id 也被索引覆盖)
db.orders.find(
  { status: "active" },
  { status: 1, priority: 1 }    // 未排除 _id, 需回表获取
).explain("executionStats")
// totalDocsExamined > 0

// 非 Covered 情况二: 投影字段不在索引中
db.orders.find(
  { status: "active" },
  { _id: 0, status: 1, remark: 1 }  // remark 不在索引中
).explain("executionStats")

// 非 Covered 情况三: Multikey 索引 (见 1.3 节说明)

// 非 Covered 情况四: 查询条件包含 $exists: true (某些版本中无法 Cover)
```

### 3.6 索引交集 (Index Intersection)

MongoDB 可以在某些场景下自动交集两个或多个索引来满足一个查询, 而无需为每种条件组合创建专门的复合索引.

```javascript
// 独立创建两个单字段索引
db.orders.createIndex({ status: 1 })
db.orders.createIndex({ priority: 1 })

// 以下查询可能触发 Index Intersection
db.orders.find({ status: "active", priority: { $gt: 5 } }).explain("executionStats")
// 若 winningPlan.stage === "AND_SORTED" 或 "AND_HASH"
// 代表优化器同时对 status 索引与 priority 索引扫描, 然后交集合并

// Index Intersection 的两种算法:
// AND_SORTED: 两个索引结果按 _id 排序后, 归并取交集
// AND_HASH: 将较小索引的结果构建哈希表, 另一个索引的结果逐条查表匹配

// 适用条件:
// 1. 每个条件字段都有独立索引
// 2. 无合适的复合索引可用
// 3. 优化器估算交集代价低于 COLLSCAN

// 局限性:
// 1. 始终不如专门设计的复合索引高效
// 2. 交集需要额外的内存/CPU 开销 (哈希表构建或归并)
// 3. 不能代替 Sort, 若需要排序则复合索引仍是唯一解

// 建议: 将 Index Intersection 视为"兜底方案", 不应作为主动设计目标
// 高频查询始终应创建针对性的复合索引
```

### 3.7 查询计划缓存 (Plan Cache) 管理

```javascript
// 查看指定查询 shape 的缓存计划
db.orders.aggregate([{ $planCacheStats: {} }])

// 清除整个集合的查询计划缓存 (索引变更后推荐操作)
db.orders.getPlanCache().clear()

// 清除特定查询 shape 的缓存
db.orders.getPlanCache().clearPlansByQuery(
  { status: "active" },
  { sort: { priority: -1 } }
)

// 查看当前缓存的计划数量与总大小
db.orders.aggregate([
  { $planCacheStats: {} },
  { $group: { _id: null, count: { $sum: 1 } } }
])

// 手动设置索引过滤器 (Index Filter), 强制优化器对特定 shape 使用指定索引
db.orders.getPlanCache().setFilter(
  { status: "active" },
  { status: 1, priority: 1 },      // 指定的索引 key pattern
  { sort: { priority: -1 } }       // 可选的 sort/projection
)

// 查看所有已设置的 Index Filter
db.orders.getPlanCache().listFilters()

// 清除所有 Index Filter
db.orders.getPlanCache().clearFilters()
```

> **注意事项:** `$planCacheStats` 与 `getPlanCache()` 方法在 MongoDB 4.2+ 中可用, 具体语法因版本略有差异. Index Filter 是强力工具, 应仅在必要时使用, 避免掩盖优化器真实问题.

---

## 4. 索引运维管理与审计命令

### 4.1 索引使用率审计 ($indexStats)

```javascript
// 审计集合下所有索引的访问情况
db.orders.aggregate([{ $indexStats: {} }])

// 输出字段解读:
// name: 索引名称
// key: 索引键定义
// host: 报告节点 (副本集各节点独立统计)
// accesses.ops: 自统计起始以来该索引被查询使用的累计次数
// accesses.since: 统计起始时间 (mongod 启动时刻或上次统计重置时刻)

// 提取关键字段快速比对
db.orders.aggregate([
  { $indexStats: {} },
  { $project: { name: 1, ops: "$accesses.ops", since: "$accesses.since" } },
  { $sort: { ops: 1 } }
])

// 僵尸索引识别规则:
// 1. ops 长期为 0 (需配合监控系统持续观测数天)
// 2. 确认无 MapReduce / $lookup / 后台任务依赖
// 3. hideIndex 后再观察 -> 确认安全 -> dropIndex

// 注意: $indexStats 自 mongod 启动时开始累计, 重启后归零
// 建议配合外部监控系统 (如 Prometheus + mongodb_exporter) 长期记录趋势
```

### 4.2 强制索引 (hint) 与查询调优

```javascript
// hint 强制查询引擎使用指定索引, 跳过优化器自主选择
db.orders.find({ status: "active" }).hint({ status: 1 })

// 通过索引名称指定 hint
db.orders.find({ status: "active" }).hint("status_1")

// hint 的危险用法: 强制使用不合适的索引
db.orders.find({ priority: { $gt: 5 } }).hint({ status: 1 })
// status 索引中 priority 信息无序, 相当于在索引上 COLLSCAN (效率可能更低)

// 生产环境慎用 hint:
// 1. 索引变更后 hint 可能指向已删除的索引 -> 查询失败
// 2. 数据分布变化后, 曾经最优的 hint 可能变为次优
// 3. 优先使用 Index Filter (planCacheSetFilter) 替代 hint, 便于集中管理
```

### 4.3 索引空间统计与成本核算

```javascript
// 查看集合各索引占用的物理空间 (bytes)
db.orders.stats().indexSizes
// { _id_: 123456, status_1: 45678, "status_1_priority_-1": 98765 }

// 查看集合索引占用的总空间
db.orders.totalIndexSize()
// 返回数值, 单位 bytes

// 索引体积预估: 粗略公式
// 单键索引体积 ≈ 平均键长 × 文档数 × 1.5 (B-Tree 节点开销)
// 可通过插入少量测试文档后查看 indexSizes 变化, 线性外推全量体积

// 查看数据库级别所有集合的索引总空间
db.getCollectionNames().forEach(function(coll) {
  var stats = db[coll].stats();
  print(`${coll}: indexSize=${stats.indexSize}, indexCount=${stats.nindexes}`);
})
```

### 4.4 索引删除, 重建与在线维护

```javascript
// 按名称删除指定索引
db.orders.dropIndex("status_1")

// 按定义删除索引 (需精确匹配 key pattern)
db.orders.dropIndex({ status: 1, priority: -1 })

// 一键清除当前集合上所有非 _id 索引 (高危操作, 务必确认)
db.orders.dropIndexes()

// reIndex: 删除集合并全部索引, 按当前定义重新构建
// 通常用于修复索引损坏场景 (极罕见)
db.orders.reIndex()

// 查看当前正在执行的索引构建任务
db.currentOp({ "command.createIndexes": { $exists: true } })

// 查看索引构建进度消息
db.currentOp({ "msg": /Index Build/ })

// 取消正在进行中的索引构建任务 (需配合 opid)
db.killOp(<opid>)

// 单个集合最多支持 64 个索引, 超出上限将在创建时直接报错
db.orders.getIndexes().length
```

### 4.5 索引碎片整理 (compact)

```javascript
// compact: 重整集合数据文件与索引的物理存储, 回收碎片空间
db.runCommand({ compact: "orders" })

// compact 对索引的影响:
// 1. 重建索引的 B-Tree 物理结构, 消除页内碎片
// 2. 不会改变索引逻辑定义
// 3. 执行期间占用显著磁盘 IO, 建议在低峰期对 secondary 节点执行

// 副本集安全执行方案:
// 1. 在 secondary 上执行 db.runCommand({ compact: "orders" })
// 2. 等待完成, stepDown primary, 原 primary 变为 secondary
// 3. 在新 secondary (原 primary) 上重复 compact
// 4. 全程不中断服务
```

---

## 5. 索引设计原则与生产决策

### 5.1 ESR 黄金法则 (Equality - Sort - Range)

(详见 1.2.2 节, 此处不再重复)

ESR 法则的底层层逻辑:
- **E (Equality)** 字段前置可最大程度缩小索引扫描的起始-终止区间
- **S (Sort)** 字段紧接其后, 在等值字段限定的区间内天然有序, 无需额外排序
- **R (Range)** 字段最后, 其范围扫描不影响前方 Sort 字段的已排序状态

### 5.2 索引选择性与基数评估

```javascript
// 字段基数 (Cardinality) 评估: 集合内某字段不同取值的数量
db.orders.distinct("status")
// ["active", "pending", "shipped", "cancelled"] -> 基数 = 4 (低)

db.orders.distinct("userId")
// 100000+ 个不同值 -> 高基数

// 索引选择性 (Selectivity) = 等值查询返回的文档数 / 集合总文档数
// 选择性越高 (比值越小), 该字段越适合放在复合索引前列

// 量化评估: 抽样计算各候选字段的选择性
var total = db.orders.estimatedDocumentCount();
["status", "priority", "userId"].forEach(function(f) {
  var query = {};
  query[f] = db.orders.findOne({}, { _id: 0 })[f];
  var match = db.orders.countDocuments(query);
  print(`${f}: selectivity = ${match}/${total} = ${(match/total*100).toFixed(2)}%`);
})

// 索引设计决策矩阵:
// 选择性 < 1% (极高)    -> 优先放在复合索引第一位
// 选择性 1% ~ 5% (高)   -> 适合复合索引前列
// 选择性 5% ~ 20% (中)  -> 适合复合索引中后位置
// 选择性 > 20% (低)     -> 可能不适合单独索引, 考虑与其他字段组合
```

### 5.3 写入放大与索引成本权衡 (ROI 分析)

```javascript
// 每一个索引都会增加写入 (insert/update/delete) 的延迟
// 写入放大因子 ≈ 1 + (索引个数 × 0.1) (经验值, 依字段长度差异波动)

// 索引 ROI (Return On Investment) 判定流程:
// 1. 识别哪些查询是"热路径": 高频 (> 100 QPS) 或 p99 延迟敏感
// 2. 仅为热路径查询创建索引
// 3. 定期审计 $indexStats, 找出 ops=0 的僵尸索引
// 4. hideIndex -> 观察 -> dropIndex

// 折衷策略:
// 写多读少 (如日志/事件采集): 尽量少建索引, 甚至仅保留 _id 索引
// 读多写少 (如内容/配置): 可针对高频查询建多个索引, 写入成本可接受
// 读写均衡: 严格遵守 ESR, 避免冗余与重叠索引

// 重叠索引检测: 以下两个索引存在冗余
db.orders.createIndex({ status: 1 })
db.orders.createIndex({ status: 1, priority: 1 })
// { status: 1 } 的所有查询均可被 { status: 1, priority: 1 } 覆盖 (最左前缀)
// { status: 1 } 是冗余索引, 建议删除
```

---

## 6. 技术附录

### 附录 A: createIndex / createIndexes 完整选项清单

| 选项 | 类型 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `unique` | boolean | false | 是否创建唯一索引 |
| `sparse` | boolean | false | 是否仅对存在该字段的文档创建索引条目 |
| `name` | string | 自动生成 | 自定义索引名称 (上限 127 字符) |
| `background` | boolean | true (4.2+) | 是否后台构建 (旧版本默认 false) |
| `hidden` | boolean | false | 索引是否对优化器隐藏 |
| `expireAfterSeconds` | number | - | TTL 过期秒数 (仅对 Date 字段) |
| `partialFilterExpression` | document | - | 部分索引的过滤条件 |
| `collation` | document | - | 排序规则定义 |
| `weights` | document | - | text 索引的字段权重 |
| `default_language` | string | "english" | text 索引的默认语言 |
| `language_override` | string | "language" | text 索引的语言覆盖字段名 |
| `wildcardProjection` | document | - | wildcard 索引的字段投影限定 |
| `2dsphereIndexVersion` | number | 3 | 2dsphere 索引版本 (一般无需手动指定) |
| `min` | number | - | 2d 索引的坐标最小值边界 |
| `max` | number | - | 2d 索引的坐标最大值边界 |
| `bits` | number | 26 | 2d 索引的精度位深 |
| `bucketSize` | number | - | geoHaystack 索引的桶大小 (已废弃) |

### 附录 B: 自检遗漏命令补齐专区

**覆盖索引创建后的验证**

```javascript
// 确保 Covered Query 生效的关键验证步骤
db.orders.createIndex({ status: 1, priority: 1, createdAt: 1 })

var explain = db.orders.find(
  { status: "active", priority: { $gt: 0 } },
  { _id: 0, status: 1, priority: 1, createdAt: 1 }
).explain("executionStats")

// 三重验证:
// 1. explain.executionStats.totalDocsExamined === 0
// 2. explain.executionStats.executionStages.stage 不含 FETCH
// 3. 检查是否存在 PROJECTION_COVERED 子阶段
printjson({
  totalDocsExamined: explain.executionStats.totalDocsExamined,
  stage: explain.executionStages.stage,
  inputStage: explain.executionStages.inputStage?.stage
})
```

**索引构建对副本集的影响观察**

```javascript
// 副本集滚动构建索引的安全流程
// 1. 先在 secondary 节点上构建 (需直接连接 secondary)
db.orders.createIndex({ newField: 1 })

// 2. 观察 secondary 的复制延迟 (连接 primary)
rs.printSecondaryReplicationInfo()

// 3. secondary 构建完成且延迟追平后, stepDown primary
rs.stepDown()

// 4. 原 primary (现 secondary) 上重复构建
// 5. 全程集合读写不中断
```

**分片集群中的索引行为**

```javascript
// 分片集群中, createIndex 命令会被 mongos 路由到所有 shard 独立执行
// 不需要显式遍历各个 shard

// 关键限制: 分片集合的唯一索引必须包含 shard key
sh.shardCollection("mydb.orders", { tenantId: 1 })
db.orders.createIndex({ orderId: 1 }, { unique: true })
// 报错: unique index must include the shard key

// 正确: 唯一索引包含 shard key
db.orders.createIndex({ tenantId: 1, orderId: 1 }, { unique: true })
// 合法, 因为 shard key 确保唯一性在各 shard 上可独立校验
```

**内存排序 32MB 上限的终端验证**

```javascript
// 演示: 超大数据量排序触发内存上限报错
// (需要足够多的测试数据, 此处仅为命令示例)
db.orders.find({}).sort({ largeTextField: 1 }).explain("executionStats")
// 当 SORT 阶段 sortPattern 所需内存超过 32MB, 查询将直接报错:
// Sort exceeded memory limit of 33554432 bytes

// 解决方案:
// 1. 创建覆盖排序的复合索引 (最优)
// 2. 添加 allowDiskUse() 允许借用磁盘 (性能下降明显)
db.orders.find({}).sort({ largeTextField: 1 }).allowDiskUse()
```

---

文档结束. 以上全部命令均可在 `mongosh` 终端环境中直接验证, 建议结合自有测试集合逐条执行, 加深对 MongoDB 索引体系的实操记忆.
