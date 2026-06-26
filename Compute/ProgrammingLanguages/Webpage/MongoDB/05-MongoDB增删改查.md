# MongoDB 增删改查(CRUD)操作速查指南

本文档为纯粹高密度的 mongosh 终端命令速查手册, 覆盖数据库管理基础 / Create / Read / Update / Delete / BulkWrite / Aggregation 七大核心操作以及技术附录. 全文 100% 使用 mongosh 原生 JavaScript 命令与内部操作符, 无任何编程语言驱动 API.

---

## 1. 终端航向与数据库管理基础命令

### 1.1 环境探索与上下文切换

```javascript
// 查看当前实例下的所有数据库
show dbs
// 等价写法
show databases
```

```javascript
// 切换至目标数据库(数据库不存在时, MongoDB 不会立即物理创建)
use test_db
```

> **关键机制:** MongoDB 采用 Lazy Creation 策略 -- 执行 `use <db>` 后该数据库仅在终端上下文中注册; 只有当向其中插入第一条文档时, 数据库及其对应的物理存储文件才会真正落盘.

```javascript
// 查看当前终端所处的数据库上下文
db
```

### 1.2 集合与空间状态查看

```javascript
// 查看当前数据库下所有集合(Collection)
show collections

// 查看当前数据库下所有视图(View)与集合(部分版本支持)
show tables

// 查看当前实例下所有用户(admin 库下执行)
show users
```

```javascript
// 查看当前数据库的元数据与存储统计信息: 大小, 索引数, 集合数等
db.stats()

// 查看指定集合的详细空间占用, 文档数, 平均对象大小, 索引大小等
db.collection_name.stats()

// 查看指定集合的存储规模(数据+索引占用空间, 单位 bytes)
db.collection_name.stats().size
db.collection_name.stats().storageSize
```

---

## 2. BSON 原生类型与 Create(增)终端命令规格

### 2.1 核心 BSON 类型在终端的构造与解析

```javascript
// ========== ObjectId ==========

// 生成一个全新的 ObjectId(由 4 字节 Unix 时间戳 + 5 字节随机值 + 3 字节计数器构成)
ObjectId()

// 基于指定十六进制字符串构造 ObjectId
ObjectId("64f1a2b3c4d5e6f7a8b9c0d1")

// 基于指定 Unix 时间戳(秒级)反向构造 ObjectId -- 常用于按时间范围精准筛选 _id
ObjectId.createFromTime(1700000000)

// 基于 JavaScript Date 对象推导时间戳构造
ObjectId.createFromTime(Math.floor(new Date("2024-01-01").getTime() / 1000))

// 从已有 ObjectId 实例中解析出其内嵌的创建时间戳
let oid = ObjectId("65432109876543210fedcba9")
oid.getTimestamp()
// 返回 ISODate 对象, 直接可读


// ========== 日期类型 ==========

// ISODate 构造(推荐, mongosh 原生扩展)
ISODate("2024-01-15T08:30:00Z")

// Date 构造(标准 JavaScript, 两种写法等价)
new Date("2024-01-15T08:30:00Z")
new Date()

// 日期对象可参与比较运算
db.collection_name.find({ createdAt: { $gte: ISODate("2024-01-01") } })


// ========== Decimal128 高精度数字 ==========

// 避免 IEEE 754 双精度浮点误差, 常用于货币/金融金额字段
NumberDecimal("19.99")
NumberDecimal("9999999999999999.9999")


// ========== Binary 二进制数据 ==========

// 参数1: subtype(0-255, 0 为通用二进制), 参数2: base64 编码字符串
BinData(0, "SGVsbG8gV29ybGQ=")


// ========== Timestamp 内部时间戳 ==========

// 仅供 MongoDB 内部使用(如 oplog), 由 32 位 Unix 时间戳(秒) + 32 位递增序数构成
// 参数1: 递增序数(ordinal), 参数2: Unix 时间戳(秒)
Timestamp(1, 1700000000)

// 取当前时间构造一个全新 Timestamp
new Timestamp()
```

### 2.2 单文档插入(insertOne)

```javascript
db.collection_name.insertOne(
  {
    name: "Alice",
    age: 28,
    status: "active",
    createdAt: new Date()
  },
  {
    writeConcern: { w: "majority", wtimeout: 5000, j: true },
    bypassDocumentValidation: false
  }
)
```

参数说明:
- `writeConcern.w`: 写确认级别. 取值 `1`(默认, 仅主节点确认) / `"majority"`(多数节点确认) / 具体数字(指定确认的节点数).
- `writeConcern.wtimeout`: 写确认超时毫秒数, 超时未达成确认则报错.
- `writeConcern.j`: 是否要求写入 journal 日志后才确认, `true` 牺牲部分性能换取最高持久性.
- `bypassDocumentValidation`: `true` 时跳过集合的 Schema Validation 校验规则, 默认 `false`.

### 2.3 批量插入(insertMany)与 ordered 控制

```javascript
db.collection_name.insertMany(
  [
    { name: "Bob", age: 31 },
    { name: "Carol", age: 26 }
  ],
  {
    ordered: true,
    writeConcern: { w: "majority", j: false, wtimeout: 3000 }
  }
)
```

**ordered: true(默认) vs ordered: false 行为对比:**

```javascript
// ordered: true -- 按数组顺序串行写入, 第一条 _id 冲突发生后立即中断, 后续文档全部不被插入
db.collection_name.insertMany(
  [
    { _id: 1, name: "A" },
    { _id: 2, name: "B" },
    { _id: 2, name: "C" },  // DuplicateKeyError, 在此中断
    { _id: 3, name: "D" }   // 不会被插入
  ],
  { ordered: true }
)
// writeErrors 中仅报告第一条冲突错误; insertedCount 仅含出错前成功插入的文档数


// ordered: false -- 服务器并发尝试插入所有文档, 单条冲突被跳过, 其余文档继续执行
db.collection_name.insertMany(
  [
    { _id: 1, name: "A" },
    { _id: 2, name: "B" },
    { _id: 2, name: "C" },  // 此条报错, 但不会中断
    { _id: 3, name: "D" }   // 仍会被成功插入
  ],
  { ordered: false }
)
// writeErrors 数组汇总所有失败条目的 index 与错误详情; 成功条目正常统计
```

### 2.4 自定义 _id 策略

```javascript
// 字符串类型 _id
db.collection_name.insertOne({ _id: "user_1001", name: "自定义字符串ID" })

// 数字类型 _id
db.collection_name.insertOne({ _id: 1001, name: "自定义数字ID" })

// 内嵌文档类型 _id(不推荐用于生产, 但 MongoDB 语法支持)
db.collection_name.insertOne({ _id: { region: "CN", seq: 10001 }, name: "复合ID" })
```

---

## 3. Find(查)终端命令, 选择器与游标控制规格

### 3.1 比较操作符

```javascript
db.collection_name.find({ price: { $eq: 100 } })
db.collection_name.find({ price: { $ne: 100 } })
db.collection_name.find({ price: { $gt: 50 } })
db.collection_name.find({ price: { $gte: 50 } })
db.collection_name.find({ price: { $lt: 200 } })
db.collection_name.find({ price: { $lte: 200 } })
db.collection_name.find({ category: { $in: ["电子", "家电", "数码"] } })
db.collection_name.find({ category: { $nin: ["食品", "服饰"] } })
```

### 3.2 逻辑操作符

```javascript
// $and: 所有条件同时满足(多条件可省略 $and 直接逗号分隔, 但对同一字段多次过滤时必须显式 $and)
db.collection_name.find({
  $and: [
    { price: { $gt: 50 } },
    { stock: { $gt: 0 } }
  ]
})

// $or: 任一条件满足
db.collection_name.find({
  $or: [
    { category: "电子" },
    { price: { $lt: 20 } }
  ]
})

// $not: 对条件取反
db.collection_name.find({ price: { $not: { $gt: 1000 } } })

// $nor: 所有条件均不满足(逻辑 NOR)
db.collection_name.find({
  $nor: [
    { status: "banned" },
    { age: { $lt: 18 } }
  ]
})
```

### 3.3 元素操作符

```javascript
// $exists: 字段是否存在
db.collection_name.find({ deletedAt: { $exists: false } })
db.collection_name.find({ middleName: { $exists: true } })

// $type: 按 BSON 类型过滤(支持类型别名字符串)
db.collection_name.find({ price: { $type: "double" } })
db.collection_name.find({ tags: { $type: "array" } })
db.collection_name.find({ createdAt: { $type: "date" } })
db.collection_name.find({ quantity: { $type: "int" } })
```

### 3.4 数组查询操作符

```javascript
// $all: 数组字段必须同时包含给定的所有元素
db.collection_name.find({ tags: { $all: ["mongodb", "nosql"] } })

// $elemMatch: 数组中至少存在一个元素同时满足括号内的多个条件
db.collection_name.find({
  reviews: {
    $elemMatch: { score: { $gte: 4 }, verified: true }
  }
})

// $size: 数组长度精确匹配
db.collection_name.find({ tags: { $size: 3 } })
```

### 3.5 正则表达式

```javascript
// $regex 操作符写法
db.collection_name.find({ name: { $regex: "^小米", $options: "i" } })

// 字面量正则写法, 与 $regex 等价
db.collection_name.find({ name: /手机$/m })

// 无 $options 时可直接使用字面量
db.collection_name.find({ email: /@gmail\.com$/i })
```

`$options` 常用修饰符:
- `i`: Case Insensitive, 不区分大小写
- `m`: Multiline, 多行模式, `^` 与 `$` 匹配行首行尾而非字符串首尾
- `x`: Extended, 忽略模式中的未转义空白字符与注释
- `s`: Dot All, 使 `.` 匹配换行符 `\n`

### 3.6 `$expr` 字段间比较

```javascript
// 比较同一文档内两个字段的大小关系
db.collection_name.find({
  $expr: { $gt: ["$spent", "$budget"] }
})

// 配合 $cond / $eq 等聚合表达式使用
db.collection_name.find({
  $expr: { $eq: ["$currentQty", "$targetQty"] }
})
```

### 3.7 嵌套文档与点路径(Dot Notation)查询

```javascript
// 精确匹配整个内嵌文档(不推荐: 字段顺序敏感, 缺少任一字段也会不匹配)
db.users.find({ address: { city: "Shanghai", street: "Nanjing Rd" } })

// 推荐: 点路径语法精确检索内嵌文档的特定属性(字段顺序无关, 健壮)
db.users.find({ "address.city": "Shanghai" })
db.users.find({ "address.city": "Shanghai", "address.zip": "200000" })

// 深层嵌套
db.orders.find({ "customer.profile.vipLevel": "gold" })

// 数组内嵌文档的点路径过滤
db.orders.find({ "items.sku": "A100" })
db.orders.find({ "items.0.sku": "A100" })  // 精确匹配数组第 0 号元素
```

### 3.8 字段投影(Projection)

```javascript
// 基础包含/排除: 1 包含, 0 排除(_id 除外, 非 _id 字段不可混用 1/0)
db.collection_name.find(
  { category: "电子" },
  { name: 1, price: 1, _id: 0 }
)

// 进阶: $elemMatch 投影 -- 仅返回数组中满足条件的第一个内嵌文档元素
db.products.find(
  { category: "电子" },
  {
    name: 1,
    reviews: { $elemMatch: { score: { $gte: 4 } } }
  }
)

// 进阶: $slice 投影 -- 对返回的数组进行数量截取
db.products.find(
  { category: "电子" },
  { name: 1, reviews: { $slice: 2 } }       // 只返回数组前 2 个元素
)

db.products.find(
  { category: "电子" },
  { reviews: { $slice: -2 } }                // 只返回数组末尾 2 个元素
)

db.products.find(
  { category: "电子" },
  { reviews: { $slice: [3, 5] } }            // 跳过前 3 个, 取 5 个(分页式数组截取)
)

// 进阶: 全文检索场景的 $meta textScore 投影
db.articles.find(
  { $text: { $search: "mongodb tutorial" } },
  { title: 1, score: { $meta: "textScore" } }
).sort({ score: { $meta: "textScore" } })
```

### 3.9 游标链式控制与迭代

```javascript
// 链式组合: sort + skip + limit + hint + maxTimeMS
db.collection_name.find({ status: "active" })
  .sort({ age: -1, name: 1 })   // 多字段排序: 1 升序, -1 降序
  .skip(20)                     // 跳过前 20 条
  .limit(10)                    // 限制返回 10 条
  .hint({ age: 1 })             // 强制使用指定索引, 跳过查询优化器
  .maxTimeMS(2000)              // 服务端执行硬超时(毫秒)

// count(): 对游标结果计数
db.collection_name.find({ status: "active" }).count()

// forEach(): 手动迭代游标
db.collection_name.find({ status: "active" }).forEach(doc => {
  print(`Name: ${doc.name}, Age: ${doc.age}`);
})

// batchSize(): 控制每批次从服务器拉取的文档数量
db.collection_name.find({ status: "active" })
  .batchSize(50)
  .forEach(doc => { printjson(doc); })

// allowDiskUse(): 允许排序操作在超限时借用磁盘临时空间(默认仅用内存)
db.collection_name.find({ status: "active" })
  .sort({ largeField: -1 })
  .allowDiskUse()
  .limit(100)
```

---

## 4. Update(改)终端命令与复杂数组操作符规格

### 4.1 基础更新命令(updateOne / updateMany)

```javascript
db.collection_name.updateOne(
  { _id: 1001 },
  { $set: { status: "active" } }
)

db.collection_name.updateMany(
  { age: { $lt: 18 } },
  { $set: { category: "minor" } }
)
```

### 4.2 字段更新操作符全集(8 大操作符)

```javascript
// $set: 设置字段值(字段不存在则创建)
db.collection_name.updateOne({ _id: 1001 }, { $set: { name: "新名字", "address.city": "Shanghai" } })

// $unset: 删除指定字段(赋值任意内容均可, 常见用 "" 占位)
db.collection_name.updateOne({ _id: 1001 }, { $unset: { tempField: "" } })

// $inc: 数值字段原子递增/递减(正数增, 负数减)
db.collection_name.updateOne({ _id: 1001 }, { $inc: { loginCount: 1 } })
db.collection_name.updateOne({ _id: 1001 }, { $inc: { stock: -5 } })

// $mul: 数值字段原子乘法
db.collection_name.updateOne({ _id: 1001 }, { $mul: { score: 1.1 } })
db.collection_name.updateOne({ _id: 1001 }, { $mul: { discount: 0.5 } })

// $min: 仅当新值小于当前值时才更新(取两者的最小值)
db.collection_name.updateOne({ _id: 1001 }, { $min: { lowScore: 55 } })

// $max: 仅当新值大于当前值时才更新(取两者的最大值)
db.collection_name.updateOne({ _id: 1001 }, { $max: { highScore: 980 } })

// $currentDate: 将字段值设为当前日期时间
db.collection_name.updateOne({ _id: 1001 }, {
  $currentDate: {
    lastModified: true,                      // Date 类型
    lastModifiedTS: { $type: "timestamp" }   // Timestamp 类型
  }
})

// $rename: 重命名字段(保留字段值不变)
db.collection_name.updateOne({ _id: 1001 }, { $rename: { oldField: "newField" } })
```

### 4.3 点路径深层更新

```javascript
// 直接修改内嵌文档深层属性的终端命令
db.users.updateOne(
  { _id: 1001 },
  { $set: { "profile.stats.points": 999 } }
)

// 多层嵌套 + 数组组合
db.orders.updateOne(
  { _id: 2001 },
  { $set: { "shipping.address.city": "Beijing", "shipping.address.zip": "100000" } }
)
```

### 4.4 10 个 Array 数组操作符高密组合拳

#### 添加类

```javascript
// $push: 向数组尾部追加元素
db.collection_name.updateOne({ _id: 1001 }, { $push: { tags: "VIP" } })

// $addToSet: 去重添加 -- 仅在元素不存在时才追加(可配合 $each 批量去重添加)
db.collection_name.updateOne({ _id: 1001 }, { $addToSet: { tags: "VIP" } })
db.collection_name.updateOne({ _id: 1001 }, {
  $addToSet: { categories: { $each: ["A", "B", "C"] } }
})
```

#### 修饰类(必须搭配 $push 使用)

```javascript
// $each: 批量追加多个元素
db.collection_name.updateOne({ _id: 1001 }, {
  $push: { scores: { $each: [85, 92, 78] } }
})

// $each + $position: 指定插入位置(0=头部)
db.collection_name.updateOne({ _id: 1001 }, {
  $push: {
    logs: {
      $each: [{ action: "login" }, { action: "logout" }],
      $position: 0
    }
  }
})

// $each + $sort: 插入后对数组重新排序
db.collection_name.updateOne({ _id: 1001 }, {
  $push: {
    scores: {
      $each: [85, 92, 78],
      $sort: -1    // -1 降序, 1 升序
    }
  }
})

// $each + $slice: 插入后裁剪数组, 仅保留前/后 N 个元素
db.collection_name.updateOne({ _id: 1001 }, {
  $push: {
    scores: {
      $each: [85, 92, 78],
      $slice: 5    // 正数保留前 5 个; 负数保留末尾 5 个
    }
  }
})

// 四合一完整组合: $each + $position + $sort + $slice
db.collection_name.updateOne({ _id: 1001 }, {
  $push: {
    scores: {
      $each: [85, 92, 78],
      $position: 0,   // 插入到数组头部
      $sort: -1,      // 降序排列
      $slice: 5       // 仅保留前 5 个最大值
    }
  }
})
```

#### 删除类

```javascript
// $pull: 按条件删除匹配的元素
db.collection_name.updateOne({ _id: 1001 }, { $pull: { tags: "过期" } })

// $pullAll: 按精确值批量删除匹配的元素(无需 $pull + $in)
db.collection_name.updateOne({ _id: 1001 }, {
  $pullAll: { tags: ["过期", "下架", "禁用"] }
})

// $pop: 首尾删除控制(1 移除数组末尾, -1 移除数组开头)
db.collection_name.updateOne({ _id: 1001 }, { $pop: { tags: 1 } })
db.collection_name.updateOne({ _id: 1001 }, { $pop: { history: -1 } })
```

#### 组合清理: $pull + $elemMatch 强强联合

```javascript
// 一键精准清理嵌套数组中符合复杂条件的特定内嵌对象
db.orders.updateOne(
  { _id: 2001 },
  {
    $pull: {
      items: {
        $elemMatch: { sku: "A100", qty: { $lt: 5 } }
      }
    }
  }
)
// 该命令会删除 items 数组中同时满足 sku="A100" 且 qty<5 的所有内嵌文档元素
```

### 4.5 3 个数组位置操作符(最易出错点)

```javascript
// 1) $ 占位符: 更新数组中第一个匹配过滤条件的元素
//    前置条件 -- 查询条件中必须包含对数组字段的过滤
db.orders.updateOne(
  { _id: 2001, "items.sku": "A100" },
  { $set: { "items.$.status": "shipped" } }
)
// 仅命中 items 数组中第一个 sku="A100" 的元素


// 2) $[] 全量占位符: 无条件更新数组中所有元素
db.orders.updateOne(
  { _id: 2001 },
  { $set: { "items.$[].checked": true } }
)
// 命中 items 数组中的每一个元素


// 3) $[<identifier>] 过滤占位符: 结合 arrayFilters 精准定位
db.orders.updateOne(
  { _id: 2001 },
  { $set: { "items.$[elem].status": "delayed" } },
  { arrayFilters: [{ "elem.qty": { $gt: 10 } }] }
)
// 仅更新 items 数组中满足 elem.qty > 10 条件的元素

// 进阶: 多个过滤占位符配合多个 arrayFilters
db.orders.updateOne(
  { _id: 2001 },
  {
    $set: { "items.$[elemA].discount": 0.1 },
    $inc: { "items.$[elemB].qty": 5 }
  },
  {
    arrayFilters: [
      { "elemA.price": { $gt: 100 } },
      { "elemB.category": "bulk" }
    ]
  }
)
```

三者区别总结:

| 操作符 | 命中范围 | 是否依赖查询过滤 | 是否需要 arrayFilters |
|--------|---------|----------------|----------------------|
| `$` | 第一个匹配元素 | 是 | 否 |
| `$[]` | 数组中全部元素 | 否 | 否 |
| `$[<id>]` | 满足 arrayFilters 的元素 | 否 | 是 |

### 4.6 Upsert 语义与并发保护

```javascript
// upsert: true -- filter 未匹配到文档时, 基于 filter + update 合并结果创建新文档
db.collection_name.updateOne(
  { email: "new@example.com" },
  {
    $set: { status: "active", visitCount: 1 },
    $setOnInsert: { createdAt: new Date() }  // 仅在插入新文档时写入, 已有文档不被覆盖
  },
  { upsert: true }
)
```

> **高并发保护:** 在多线程/多进程高并发场景下, 单纯依赖 `upsert: true` 可能因并发时序导致 DuplicateKeyError. 最佳实践是在 `email` 字段上建立 **唯一索引(Unique Index)**, 利用 `{ unique: true }` 在数据库层面原子化保证唯一性约束, 应用层仅需捕获并重试冲突即可规避 Upsert 竞态条件.
>
> ```javascript
> db.collection_name.createIndex({ email: 1 }, { unique: true })
> ```

### 4.7 原子查找并更新(findOneAndUpdate)

```javascript
// returnDocument: "before" -- 返回更新前的文档快照(默认)
db.collection_name.findOneAndUpdate(
  { _id: 1001 },
  { $inc: { balance: -50 } },
  {
    returnDocument: "before",    // "before": 更新前快照; "after": 更新后快照
    upsert: false,
    sort: { createdAt: -1 },
    projection: { balance: 1, name: 1 }
  }
)

// returnDocument: "after" -- 返回更新后的文档快照
db.collection_name.findOneAndUpdate(
  { _id: 1001 },
  { $inc: { balance: -50 } },
  {
    returnDocument: "after",
    upsert: false,
    sort: { createdAt: -1 },
    projection: { balance: 1, name: 1 }
  }
)
```

> **returnDocument "before" vs "after" 绝对差异:** `"before"` 返回操作前的原始文档内容, 适合"读取后删除/消费"场景; `"after"` 返回更新生效后的最新文档内容, 适合"更新后读取确认"场景. 整个查找+更新过程在服务端原子完成, 无并发竞态.

### 4.8 原子查找并替换(findOneAndReplace)

```javascript
// findOneAndReplace: 原子查找并整体替换文档
db.collection_name.findOneAndReplace(
  { _id: 1001 },
  { _id: 1001, name: "完全替换后的文档", status: "active", score: 100 },
  {
    returnDocument: "after",
    upsert: false,
    projection: { name: 1, score: 1 }
  }
)
```

> **replaceOne vs updateOne:** `replaceOne` 用全新的文档整体替换匹配到的文档(除 `_id` 外所有字段被覆盖); `updateOne` 仅修改操作符指定的字段. `findOneAndReplace` 是 `replaceOne` 的原子读取变体.

---

## 5. BulkWrite(高级批量写入)与 Delete(删)终端命令规格

### 5.1 BulkWrite 混合编排的批量写入命令

```javascript
db.collection_name.bulkWrite(
  [
    { insertOne:  { document: { _id: 4001, name: "新品A", price: 99 } } },
    { updateOne:  { filter: { _id: 4002 }, update: { $set: { price: 88 } } } },
    { updateMany: { filter: { category: "清仓" }, update: { $mul: { price: 0.5 } } } },
    { deleteOne:  { filter: { _id: 4003 } } },
    { deleteMany: { filter: { stock: 0 } } },
    { replaceOne: { filter: { _id: 4004 }, replacement: { name: "全新替换文档", price: 199 } } }
  ],
  { ordered: true }
)
```

### 5.2 ordered 控制机制与多文档事务对比

```javascript
// ordered: true -- 严格串行, 第一条出错立即终止, 后续操作全部跳过
db.collection_name.bulkWrite([ /* 操作数组 */ ], { ordered: true })

// ordered: false -- 各操作互不阻塞, 单条报错不影响其余条目继续执行
db.collection_name.bulkWrite([ /* 操作数组 */ ], { ordered: false })
```

返回的 BulkWriteResult 报文差异:
- `ordered: true` 模式下, 一旦某条操作失败, `writeErrors` 中仅出现这一条错误, 统计字段(`nInserted`, `nMatched`, `nModified`, `nRemoved`)只反映出错之前已成功执行的部分.
- `ordered: false` 模式下, MongoDB 继续执行数组中剩余全部操作, `writeErrors` 汇总所有失败条目各自的 `index` 与错误信息, 而成功条目的统计字段包含所有未出错操作的结果.

> **BulkWrite vs 多文档事务(Multi-Document Transactions):** BulkWrite 中的各操作虽然在 `ordered: true` 时串行执行, 但 **每条操作之间不保证原子性** -- 第一条成功, 第二条失败时第一条不会自动回滚. 若需要跨集合/跨文档的严格 ACID 原子性, 必须使用 Multi-Document Transactions:
>
> ```javascript
> const session = db.getMongo().startSession();
> session.startTransaction();
> try {
>   db.collection_a.insertOne({ _id: 99, name: "txn_doc" }, { session });
>   db.collection_b.updateOne({ _id: 88 }, { $set: { status: "linked" } }, { session });
>   session.commitTransaction();
> } catch (e) {
>   session.abortTransaction();
> } finally {
>   session.endSession();
> }
> ```

### 5.3 条件删除(deleteOne / deleteMany)

```javascript
// deleteOne: 删除匹配的第一条文档
db.collection_name.deleteOne(
  { status: "inactive", lastLogin: { $lt: ISODate("2024-01-01") } },
  {
    writeConcern: { w: "majority" },
    hint: { lastLogin: 1 }  // 强制使用指定索引扫描, 避免优化器选择低效计划
  }
)

// deleteMany: 删除所有匹配文档
db.collection_name.deleteMany(
  { $or: [{ status: "banned" }, { deletedFlag: true }] },
  { writeConcern: { w: 1 } }
)
```

### 5.4 原子查找并删除(findOneAndDelete)

```javascript
db.collection_name.findOneAndDelete(
  { status: "banned" },
  {
    sort: { createdAt: 1 },                // 删除最早被 ban 的那一条
    projection: { name: 1, status: 1 }     // 返回被删文档的指定字段
  }
)
```

### 5.5 删除性能防范: explain 拦截 COLLSCAN

```javascript
// 在正式执行大规模删除前, 先用 explain("executionStats") 检查执行计划
db.collection_name.find(
  { status: "inactive", lastLogin: { $lt: ISODate("2024-01-01") } }
).explain("executionStats")

// 同样, 对 deleteMany 的 filter 做 explain 预检
db.collection_name.find(
  { $or: [{ status: "banned" }, { deletedFlag: true }] }
).explain("executionStats")
```

> **COLLSCAN 风险警告:** 当 explain 输出的 `winningPlan.stage` 为 `"COLLSCAN"` 时, 意味着该删除操作将触发全表扫描. 在生产环境的大规模集合上, COLLSCAN 删除会锁定大量文档, 严重阻塞其他读写操作, 可能导致数据库雪崩. **必须**通过 `createIndex()` 为目标字段建立索引, 使 winningPlan 变为 `"IXSCAN"` 后再执行删除.

### 5.6 集合清空与磁盘收缩

```javascript
// 删除整个集合(含其全部索引), 比 deleteMany({}) 更高效
db.collection_name.drop()

// 底层管理员命令: 碎片整理与存储空间收缩
db.runCommand({ compact: "collection_name" })
```

---

## 6. 基础聚合框架(Aggregation)命令规格

```javascript
db.orders.aggregate(
  [
    // $match: 过滤文档
    { $match: { status: "completed", orderDate: { $gte: ISODate("2024-01-01") } } },

    // $project: 字段塑形(含表达式)
    { $project: { customerId: 1, amount: 1, year: { $year: "$orderDate" } } },

    // $group: 分组聚合
    {
      $group: {
        _id: "$customerId",
        totalAmount: { $sum: "$amount" },
        avgAmount: { $avg: "$amount" },
        maxAmount: { $max: "$amount" },
        minAmount: { $min: "$amount" },
        orderIds: { $push: "$_id" }
      }
    },

    // $sort: 排序
    { $sort: { totalAmount: -1 } },

    // $skip / $limit: 分页
    { $skip: 0 },
    { $limit: 10 }
  ],
  {
    allowDiskUse: true,   // 允许管道阶段使用磁盘临时空间(处理超大结果集)
    maxTimeMS: 5000       // 聚合整体执行超时限制
  }
)

// 简洁聚合
db.orders.aggregate([
  { $match: { customerId: "C001" } },
  { $count: "orderCount" }
])
```

---

## 7. 技术附录

### 附录 A: 全套 CRUD 操作符速查快照表

**查询选择器(Query Selectors):**

| 类别 | 操作符 | 用途快照 |
|------|-------|---------|
| 比较 | `$eq` `$ne` `$gt` `$gte` `$lt` `$lte` `$in` `$nin` | 字段值相等/不等/大小/范围/集合内/集合外 |
| 逻辑 | `$and` `$or` `$not` `$nor` | 与/或/非/或非 逻辑组合 |
| 元素 | `$exists` `$type` | 字段存在性检测 / BSON 类型过滤 |
| 数组 | `$all` `$elemMatch` `$size` | 全包含 / 元素级匹配 / 数组长度 |
| 正则 | `$regex` `$options` | 正则模式匹配, 支持 i/m/x/s 修饰符 |
| 表达式 | `$expr` | 聚合表达式, 同文档字段间比较 |
| 全文 | `$text` `$search` | 全文检索 |
| 地理 | `$near` `$geometry` `$maxDistance` | 地理位置邻近检索 |

**更新操作符(Update Operators):**

| 类别 | 操作符 | 用途快照 |
|------|-------|---------|
| 字段 | `$set` `$unset` `$inc` `$mul` `$min` `$max` `$currentDate` `$rename` | 设值 / 删字段 / 自增 / 自乘 / 取最小 / 取最大 / 当前时间 / 重命名 |
| 数组添加 | `$push` `$addToSet` | 追加元素 / 去重追加 |
| 数组修饰 | `$each` `$position` `$sort` `$slice` | (配合 $push)批量添加 / 定位 / 排序 / 裁剪 |
| 数组删除 | `$pull` `$pullAll` `$pop` | 条件删除 / 精确值批量删除 / 首尾弹出 |
| 位置 | `$` `$[]` `$[<id>]` | 首匹配 / 全量 / 过滤占位(arrayFilters) |

**聚合管道常用阶段(Common Stages):**

| 阶段 | 用途快照 |
|------|---------|
| `$match` | 文档过滤(类似 find 的条件) |
| `$project` | 字段塑形, 含表达式计算 |
| `$group` | 分组聚合(`$sum` `$avg` `$max` `$min` `$push`) |
| `$sort` | 排序 |
| `$skip` / `$limit` | 分页 |
| `$unwind` | 将数组字段展开为多文档 |
| `$lookup` | 跨集合关联查询(LEFT OUTER JOIN) |
| `$count` | 统计文档数量 |

### 附录 B: 自检遗漏命令补齐专区

```javascript
// --- 索引管理 ---

// 创建单字段唯一索引
db.collection_name.createIndex({ email: 1 }, { unique: true })

// 创建复合索引
db.collection_name.createIndex({ age: 1, status: -1 })

// 后台构建索引, 不阻塞读写
db.collection_name.createIndex({ age: 1 }, { background: true })

// 创建全文索引
db.articles.createIndex({ title: "text", content: "text" })

// 创建 2dsphere 地理空间索引
db.places.createIndex({ location: "2dsphere" })

// 创建 2d 平面坐标索引
db.places.createIndex({ location: "2d" })

// 创建 TTL(Time-To-Live)索引, 文档到期后自动删除
db.sessions.createIndex({ createdAt: 1 }, { expireAfterSeconds: 3600 })

// 查看集合上所有索引
db.collection_name.getIndexes()

// 删除指定索引
db.collection_name.dropIndex("index_name")
// 删除全部非 _id 索引
db.collection_name.dropIndexes()


// --- 查询计划分析 ---

// explain("executionStats"): 查看执行统计(含扫描文档数, 返回文档数, 执行时间)
db.collection_name.find({ age: { $gt: 18 } }).explain("executionStats")

// explain("allPlansExecution"): 查看所有候选索引的执行对比(选择最优索引的依据)
db.collection_name.find({ age: { $gt: 18 } }).explain("allPlansExecution")


// --- 全文检索 ---

db.articles.createIndex({ content: "text" })

// 基础全文检索
db.articles.find({ $text: { $search: "数据库 性能优化" } })

// 全文检索结果按相关性得分排序
db.articles.find(
  { $text: { $search: "mongodb tutorial" } },
  { score: { $meta: "textScore" } }
).sort({ score: { $meta: "textScore" } })


// --- 地理位置检索 ---

// 2dsphere 邻近检索
db.places.find({
  location: {
    $near: {
      $geometry: { type: "Point", coordinates: [121.4737, 31.2304] },
      $maxDistance: 5000  // 单位: 米
    }
  }
})


// --- 服务器管理与状态查看 ---

// 查看服务器运行状态 (连接数, 内存, 操作计数, 网络等)
db.serverStatus()

// 查看当前正在执行的操作列表
db.currentOp()

// 终止指定 opid 的操作
db.killOp(12345)

// 查看当前数据库的存储统计信息
db.stats()

// 查看指定集合的存储统计信息
db.collection_name.stats()

// 碎片整理与空间收缩
db.runCommand({ compact: "collection_name" })

// 删除集合
db.collection_name.drop()

// 删除数据库
db.dropDatabase()


// --- 副本集与复制状态 ---

// 查看副本集状态
rs.status()

// 查看副本集配置
rs.conf()

// 查看 oplog 信息
rs.printReplicationInfo()
```

---

> **文档说明:** 本指南为纯 mongosh 终端命令速查手册, 完整覆盖数据库航向基础, BSON 类型构造, CRUD 全操作符, BulkWrite, Aggregation 管道, 索引管理, 全文/地理检索, 查询计划分析与数据库管理命令, 适用于生产环境下的终端操作速查.
