# MongoDB 数据类型速查指南: BSON 类型与 mongosh 终端命令完全手册

> 定位说明: 本文档为纯粹的终端命令驱动型速查手册, 全文命令均可在 `mongosh` 中直接复制执行, 不涉及任何编程语言驱动 API (Node.js / Java / Python 等), 也不展开存储引擎层面的内核原理剖析, 聚焦于命令本身的可操作性与可复制性.

---

## 1. 基础航向: 数据类型判定与 $type 操作符

### 1.1 使用 $type 操作符按 BSON 类型过滤文档

`$type` 是 MongoDB 查询语言中用于按 BSON 数据类型筛选字段的核心操作符, 支持两种写法: 字符串别名与数字代号, 二者等价.

```javascript
// 字符串别名写法: 查询 name 字段为 String 类型的文档
db.users.find({ name: { $type: "string" } })

// 数字代号写法: 2 对应 String 类型, 与上一条命令完全等价
db.users.find({ name: { $type: 2 } })

// 查询 profile 字段为内嵌文档 (Object) 类型
db.users.find({ profile: { $type: "object" } })
db.users.find({ profile: { $type: 3 } })

// 查询 tags 字段为数组类型
db.users.find({ tags: { $type: "array" } })
db.users.find({ tags: { $type: 4 } })

// 查询 avatar 字段为二进制类型
db.users.find({ avatar: { $type: "binData" } })
db.users.find({ avatar: { $type: 5 } })

// $type 支持传入数组, 一次性匹配多种类型, 常用于排查脏数据
db.users.find({ age: { $type: ["int", "long", "double"] } })

// 反面排查: 查找所有 price 字段类型不正确的文档
db.products.find({ price: { $not: { $type: ["int", "long", "double", "decimal"] } } })
```

### 1.2 $type 在聚合管道中的等价用法

在聚合管道中, 使用 `$type` 聚合操作符返回字段的 BSON 类型字符串, 配合 `$match` 实现与查询层面 `$type` 等价的效果.

```javascript
// 在管道中查出所有 price 为 string 的脏数据, 同时输出其实际类型
db.products.aggregate([
  {
    $addFields: {
      priceType: { $type: "$price" }
    }
  },
  {
    $match: { priceType: "string" }
  }
])

// $isNumber 聚合操作符: 判定字段值是否为任意数值类型 (int / long / double / decimal 均返回 true)
db.mixed.aggregate([
  {
    $match: {
      $expr: { $isNumber: "$value" }
    }
  }
])

// 反向: 查非数值字段
db.mixed.aggregate([
  {
    $match: {
      $expr: { $not: [{ $isNumber: "$value" }] }
    }
  }
])
```

### 1.3 BSON 类型别名与数字代号速查表 (精简版)

| BSON 类型 | 字符串别名 | 数字代号 |
| --- | --- | --- |
| Double | "double" | 1 |
| String | "string" | 2 |
| Object | "object" | 3 |
| Array | "array" | 4 |
| BinData | "binData" | 5 |
| Undefined (已废弃) | "undefined" | 6 |
| ObjectId | "objectId" | 7 |
| Boolean | "bool" | 8 |
| Date | "date" | 9 |
| Null | "null" | 10 |
| Regular Expression | "regex" | 11 |
| DBPointer (已废弃) | "dbPointer" | 12 |
| JavaScript | "javascript" | 13 |
| Symbol (已废弃) | "symbol" | 14 |
| JavaScript with scope (已废弃) | "javascriptWithScope" | 15 |
| Int32 | "int" | 16 |
| Timestamp | "timestamp" | 17 |
| Int64 | "long" | 18 |
| Decimal128 | "decimal" | 19 |
| MinKey | "minKey" | -1 |
| MaxKey | "maxKey" | 127 |

> 完整全景表 (含备注与使用场景) 见本文末尾附录 A.

### 1.4 终端交互式类型判定: typeof 与 instanceof

`mongosh` 本质是一个增强版的 Node.js REPL, 因此原生 JavaScript 的 `typeof` 关键字依然可用, 但它反映的是 JavaScript 引擎层面的类型, 而非 BSON 的精确类型, 二者存在显著落差, 需要配合 `instanceof` 才能精确判定 BSON 包装类型.

```javascript
var a = "hello"
typeof a
// "string"

var b = 100
typeof b
// "number", 这是普通 JS Number, 在存入 MongoDB 时会被当作 BSON Double

var c = NumberLong(100)
typeof c
// "object", JS 层面看不出具体是 Int64 还是其他包装类型
c instanceof NumberLong
// true, instanceof 才能确认具体的 BSON 包装类型

var d = NumberDecimal("19.99")
typeof d
// "object"
d instanceof NumberDecimal
// true

var e = new Date()
typeof e
// "object"
e instanceof Date
// true

// ObjectId 判定
var oid = ObjectId()
typeof oid
// "object"
oid instanceof ObjectId
// true

// 终端内置 helper: 打印带类型标签的值
printjson({ val: NumberInt(42), ts: new Timestamp() })
// { val: Int32(42), ts: Timestamp({ t: 0, i: 0 }) }
```

---

## 2. 文本引擎: String 深度操作与全文检索规格

### 2.1 String 声明与精确匹配

```javascript
// 标准 UTF-8 字符串插入
db.products.insertOne({ name: "MongoDB 高级指南", category: "book" })

// 精确字符串匹配 (区分大小写)
db.products.find({ name: "MongoDB 高级指南" })
```

### 2.2 模糊匹配与正则表达式命令

`$regex` 操作符与终端原生 `/pattern/` 字面量写法在 `mongosh` 中完全等价, 推荐在需要拼接变量时使用 `$regex` 显式写法.

```javascript
// 原生正则字面量写法, 忽略大小写
db.products.find({ name: /mongodb/i })

// $regex 显式写法, 等价于上一条命令
db.products.find({ name: { $regex: "mongodb", $options: "i" } })

// i (忽略大小写) 与 m (多行匹配) 组合使用
db.articles.find({
  content: { $regex: "^chapter", $options: "im" }
})

// 在聚合管道中使用 $regexMatch 进行条件判断
db.products.aggregate([
  {
    $match: {
      $expr: { $regexMatch: { input: "$name", regex: "guide", options: "i" } }
    }
  }
])
```

### 2.3 字符串长度与聚合重塑

```javascript
db.products.aggregate([
  {
    $project: {
      name: 1,
      nameLengthCP: { $strLenCP: "$name" },
      nameLengthBytes: { $strLenBytes: "$name" },
      fullLabel: { $concat: ["$name", " - ", "$category"] },
      nameUpper: { $toUpper: "$name" },
      categoryLower: { $toLower: "$category" }
    }
  }
])
```

`$strLenCP` 按 Unicode 码点计数, 对中文等多字节字符的计数结果符合直觉; 与之相对的 `$strLenBytes` 按字节计数, 处理中文时数值会显著偏大, 二者不可混用.

```javascript
db.products.aggregate([
  { $project: { cp: { $strLenCP: "MongoDB指南" }, bytes: { $strLenBytes: "MongoDB指南" } } }
])
// cp: 11, bytes: 16 (差异来自中文字符的多字节编码)

// 子串提取: $substrCP vs $substrBytes 同理
db.products.aggregate([
  {
    $project: {
      first3CP: { $substrCP: ["$name", 0, 3] },
      first3Bytes: { $substrBytes: ["$name", 0, 3] }
    }
  }
])
```

### 2.4 专家级文本索引与全文检索

```javascript
// 创建文本索引, 支持单字段或复合多字段
db.articles.createIndex({ content: "text" })

db.articles.createIndex({ title: "text", content: "text" })

// 使用 $text 操作符进行关键词检索, 默认按空格拆分为 OR 逻辑
db.articles.find({ $text: { $search: "mongodb aggregation" } })

// 使用双引号包裹实现短语精确检索
db.articles.find({ $text: { $search: "\"sharding strategy\"" } })

// 使用减号实现关键词排除
db.articles.find({ $text: { $search: "mongodb -mysql" } })

// 投影并按相关性得分排序的链式语法
db.articles.find(
  { $text: { $search: "mongodb aggregation" } },
  { score: { $meta: "textScore" } }
).sort({ score: { $meta: "textScore" } })

// 在聚合管道中以 $match 阶段调用 $text, 必须置于管道第一阶段
db.articles.aggregate([
  { $match: { $text: { $search: "replica set" } } },
  { $sort: { score: { $meta: "textScore" } } },
  { $project: { title: 1, score: { $meta: "textScore" } } }
])
```

> 补充说明: 聚合管道中的 `$search` 阶段属于 Atlas Search 专用语法, 依赖 Atlas 托管环境下的 Lucene 索引, 与上述基于标准 `text` 索引的 `$text` 操作符是两套不同的检索体系, 自建 (self-managed) MongoDB 集群默认不支持 `$search` 阶段, 使用前需确认当前部署是否为 Atlas.

---

## 3. 数值类型矩阵: Double, Int32, Int64 与 Decimal128

### 3.1 显式数值声明与插入命令

```javascript
// 默认 Double 浮点数, 任何不显式声明类型的数字字面量都会落地为 Double
db.products.insertOne({ price: 19.99 })

// 显式声明 32 位整型 Int32
db.products.insertOne({ stock: NumberInt("12345") })

// 显式声明 64 位长整型 Int64, 常用于超出 32 位范围的计数器或 ID
db.products.insertOne({ viewCount: NumberLong("123456789012345") })

// 显式声明 128 位高精度小数 Decimal128, 金融与货币计算专用
db.products.insertOne({ exactPrice: NumberDecimal("123.45") })

// 插入后查看实际存储形态
db.products.findOne({}, { price: 1, stock: 1, viewCount: 1, exactPrice: 1 })
// {
//   price: 19.99,
//   stock: Int32(12345),
//   viewCount: Long("123456789012345"),
//   exactPrice: Decimal128("123.45")
// }
```

### 3.2 数值范围与溢出行为

```javascript
// Int32 范围: -2,147,483,648 到 2,147,483,647
NumberInt("2147483647")   // OK, Int32 最大值
NumberInt("2147483648")   // 报错: 超出 Int32 范围

// Int64 范围: -9,223,372,036,854,775,808 到 9,223,372,036,854,775,807
NumberLong("9223372036854775807")  // OK, Int64 最大值

// $inc 溢出行为: Int32 溢出后自动升级为 Int64
db.counters.insertOne({ _id: "test", count: NumberInt("2147483640") })
db.counters.updateOne({ _id: "test" }, { $inc: { count: 100 } })
db.counters.findOne({ _id: "test" })
// { _id: "test", count: Long("2147483740") }, 自动从 Int32 升级为 Int64

// Int64 溢出后自动升级为 Double (注意: 此时会丢失精度)
db.counters.updateOne({ _id: "test" }, { $set: { bigCount: NumberLong("9223372036854775800") } })
db.counters.updateOne({ _id: "test" }, { $inc: { bigCount: 100 } })
// bigCount 变为 Double 类型, 精度不再精确

// Decimal128 精度: 34 位有效数字
NumberDecimal("1234567890123456789012345678901234")  // 34 位, OK
NumberDecimal("12345678901234567890123456789012345") // 35 位, 报错超出精度
```

### 3.3 数值跨类型比较规则 (同优先级内部排序)

```javascript
// 准备测试数据: 同一字段存入三种数值类型, 值各自为 100
db.numtest.insertMany([
  { _id: 1, val: 100 },                        // Double
  { _id: 2, val: NumberInt("100") },            // Int32
  { _id: 3, val: NumberLong("100") },           // Int64
  { _id: 4, val: NumberDecimal("100") },        // Decimal128
])

// 数值类在 BSON 排序体系中同属一个优先级组, 按实际数学值比较, 而非按 BSON 子类型
db.numtest.find().sort({ val: 1 })
// 四条全部命中等值排序, 顺序取决于自然插入序或 _id 序

// 等值查询会跨数值子类型匹配
db.numtest.find({ val: 100 })
// 命中全部 4 条文档, 因为所有子类型的数值 100 在语义上相等

// 跨类型 $gt / $lt 同样按数值大小而非子类型判断
db.numtest.find({ val: { $gt: NumberInt("50") } })
// 命中全部 4 条
```

### 3.4 数值精度丢失陷阱与终端运算对比

```javascript
// 普通 Double 运算: IEEE754 二进制浮点数固有精度丢失
0.1 + 0.2
// 0.30000000000000004

// NumberDecimal 不支持原生 + 运算符直接相加, 必须通过聚合管道的 $add 操作符
db.calc.aggregate([
  { $documents: [{}] },
  {
    $project: {
      _id: 0,
      result: { $add: [NumberDecimal("0.1"), NumberDecimal("0.2")] }
    }
  }
])
// { result: Decimal128("0.3") }, 完全精确, 无任何浮点误差

// Decimal128 减法, 乘法, 除法均通过聚合操作符完成
db.calc.aggregate([
  { $documents: [{}] },
  {
    $project: {
      _id: 0,
      sub: { $subtract: [NumberDecimal("10.5"), NumberDecimal("3.2")] },
      mul: { $multiply: [NumberDecimal("2.5"), NumberDecimal("4")] },
      div: { $divide: [NumberDecimal("10"), NumberDecimal("3")] }
    }
  }
])
// { sub: Decimal128("7.3"), mul: Decimal128("10.0"), div: Decimal128("3.333333333333333333333333333333333") }
```

### 3.5 Decimal128 与 Double 混合运算的类型提升

```javascript
// Decimal128 与 Double 混合运算: Double 自动提升为 Decimal128, 结果保持高精度
db.calc.aggregate([
  { $documents: [{}] },
  {
    $project: {
      _id: 0,
      mixed: { $add: [NumberDecimal("10.00"), 0.25] }
    }
  }
])
// { mixed: Decimal128("10.25") }

// 注意: 在 mongosh 终端直接写入的 0.25 是 Double, 但管道运算中会自动提升
// 为 Decimal128 精度后再执行, 确保结果无精度丢失
```

> 实践建议: 凡是涉及货币, 利率, 计费等不允许出现舍入误差的业务字段, 一律使用 `NumberDecimal` 显式声明, 切勿依赖默认 Double.

---

## 4. ObjectId: 构成, 构造, 解析与排序

ObjectId 是 MongoDB 的默认主键类型, 由 12 字节构成: 4 字节 Unix 时间戳 (秒) + 5 字节随机值 + 3 字节自增计数器. 这一结构使得 ObjectId 天然具备按生成时间大致排序的能力, 且无需中心化 ID 生成器即可保证全局唯一.

### 4.1 ObjectId 的内部构成详解

```
ObjectId("507f1f77bcf86cd799439011")
          |------||--------||------|
          时间戳    随机值    计数器
          (4 字节)  (5 字节)  (3 字节)
```

- **时间戳 (4 字节):** 从 Unix 纪元 (1970-01-01) 起的秒数, 大端序 (Big-Endian) 编码. 这意味着 ObjectId 之间可以直接用 `<` / `>` 比较出生成时间的先后顺序.
- **随机值 (5 字节):** 基于每进程的随机种子生成, 用于区分同一秒内不同进程/机器生成 ObjectId 的情况.
- **计数器 (3 字节):** 从随机值开始递增, 用于区分同一进程同一秒内生成的多个 ObjectId. 3 字节意味着每秒最多可生成 2^24 = 16,777,216 个唯一 ObjectId.

### 4.2 ObjectId 的构造与时间戳解析

```javascript
// 生成一个全新的 ObjectId
ObjectId()
// ObjectId("6843f1a2b3c4d5e6f7a8b9c0")

// 从已知十六进制字符串构造
ObjectId("64f1a2b3c4d5e6f7a8b9c0d1")

// 基于指定 Unix 时间戳 (秒) 反向构造 ObjectId -- 常用于按时间区间精准筛选 _id
ObjectId.createFromTime(1700000000)

// 基于 Date 对象推导时间戳构造
ObjectId.createFromTime(Math.floor(new Date("2024-01-01").getTime() / 1000))

// 从 ObjectId 中提取其内嵌的创建时间戳
let oid = ObjectId("65432109876543210fedcba9")
oid.getTimestamp()
// ISODate("2023-10-30T12:34:56.000Z")

// 提取 ObjectId 的时间戳原始值 (秒)
oid.getTimestamp().getTime() / 1000
// 1698662096
```

### 4.3 利用 ObjectId 按时间范围检索 (替代 createdAt 字段)

由于 ObjectId 的前 4 字节为时间戳, 可以利用这一点直接对 `_id` 进行时间范围查询, 省去额外的 `createdAt` 索引.

```javascript
// 查询 2024-01-01 至 2024-02-01 期间创建的文档
db.orders.find({
  _id: {
    $gte: ObjectId.createFromTime(Math.floor(new Date("2024-01-01").getTime() / 1000)),
    $lt:  ObjectId.createFromTime(Math.floor(new Date("2024-02-01").getTime() / 1000))
  }
})

// 等价于 (假设集合中存在 createdAt 字段)
db.orders.find({
  createdAt: {
    $gte: ISODate("2024-01-01T00:00:00Z"),
    $lt:  ISODate("2024-02-01T00:00:00Z")
  }
})
```

> **精度说明:** ObjectId 时间戳精度为秒级. 若业务需要毫秒级精度的时间排序, 仍需依赖独立的 `Date` 字段.

### 4.4 ObjectId 的排序行为与比较

```javascript
// 由于时间戳位于最高有效字节 (大端序), ObjectId 自然按时间升序排列
db.orders.insertMany([
  { _id: ObjectId.createFromTime(1700000000), desc: "最早" },
  { _id: ObjectId.createFromTime(1710000000), desc: "稍晚" },
  { _id: ObjectId.createFromTime(1720000000), desc: "最晚" }
])

db.orders.find().sort({ _id: 1 })
// 严格按生成时间升序返回

// ObjectId 之间的比较运算符
var earlier = ObjectId.createFromTime(1700000000)
var later   = ObjectId.createFromTime(1710000000)
earlier < later
// true

// 相等比较: 12 字节全部相等才视为相同
ObjectId("64f1a2b3c4d5e6f7a8b9c0d1").equals(ObjectId("64f1a2b3c4d5e6f7a8b9c0d1"))
// true
```

### 4.5 ObjectId 的字符串表示形式

```javascript
let oid = ObjectId("64f1a2b3c4d5e6f7a8b9c0d1")

// 标准十六进制字符串 (24 字符)
oid.str
// "64f1a2b3c4d5e6f7a8b9c0d1"

// 隐式转换: 在字符串上下文中自动调用 .toString()
oid.toString()
// "64f1a2b3c4d5e6f7a8b9c0d1"

// ObjectId 本身不是 String, 不可直接用于字符串比较
typeof oid
// "object"
oid instanceof ObjectId
// true

// 需要精确匹配 ObjectId 字符串表示时, 使用 $expr 配合 $toString
db.orders.find({
  $expr: { $eq: [{ $toString: "$_id" }, "64f1a2b3c4d5e6f7a8b9c0d1"] }
})
```

---

## 5. 时间与日期类型: Date, ISODate 与 Timestamp 深度辨析

### 5.1 三种日期构造方式的本质区别

```javascript
// 方式一: Date(), 不加 new 关键字调用
Date()
// "Fri Jun 19 2026 10:00:00 GMT+0000 (Coordinated Universal Time)"
typeof Date()
// "string", 这是字符串, 不是 BSON Date

// 错误用法: 用字符串与 BSON Date 字段做范围比较, 结果不符合预期
db.events.find({ createdAt: { $gt: Date() } })

// 方式二: new Date(), 加 new 关键字调用
new Date()
// ISODate("2026-06-19T10:00:00.000Z")
typeof new Date()
// "object", 这是真正的 BSON Date, 内部以 UTC 时间存储

// 正确用法: BSON Date 与 BSON Date 之间可以进行有效的范围检索
db.events.find({ createdAt: { $gt: new Date("2026-01-01") } })

// 方式三: ISODate(), 显式传入 ISO-8601 标准字符串
ISODate("2026-06-18T23:30:00Z")
// ISODate("2026-06-18T23:30:00.000Z")

// ISODate() 与 new Date(string) 在效果上完全等价, 均生成 BSON Date 对象
db.events.find({
  createdAt: {
    $gte: ISODate("2026-06-01T00:00:00Z"),
    $lt: ISODate("2026-07-01T00:00:00Z")
  }
})
```

| 构造方式 | 返回类型 | 能否用于 $gt / $lt 等范围检索 |
| --- | --- | --- |
| Date() | String | 否 (会导致跨类型比较, 结果不可预期) |
| new Date() | BSON Date | 是 |
| ISODate("...") | BSON Date | 是 |

### 5.2 Date 类型的内部存储精度

```javascript
// Date 内部以 UTC 毫秒时间戳存储, 精度为毫秒级
let d = ISODate("2026-06-19T12:34:56.789Z")
d.getTime()
// 毫秒级 Unix 时间戳

// 在聚合管道中提取 Date 的各个组成部分
db.events.aggregate([
  {
    $project: {
      year: { $year: "$createdAt" },
      month: { $month: "$createdAt" },
      day: { $dayOfMonth: "$createdAt" },
      hour: { $hour: "$createdAt" },
      minute: { $minute: "$createdAt" },
      second: { $second: "$createdAt" },
      millisecond: { $millisecond: "$createdAt" },
      dayOfWeek: { $dayOfWeek: "$createdAt" },
      week: { $week: "$createdAt" },
      isoWeek: { $isoWeek: "$createdAt" }
    }
  }
])
```

### 5.3 Date 与时区的终端操作

```javascript
// MongoDB 内部始终以 UTC 存储 Date, 与终端所在时区无关
// 以下两条命令写入的值完全相等
db.events.insertOne({ at: ISODate("2026-06-19T08:00:00Z") })
db.events.insertOne({ at: ISODate("2026-06-19T16:00:00+08:00") })
// 两条文档的 at 字段在数据库中均为 UTC 08:00:00

// 使用 $dateToString 在聚合管道中按指定时区格式化输出
db.events.aggregate([
  {
    $project: {
      utcTime: { $dateToString: { format: "%Y-%m-%d %H:%M:%S", date: "$at", timezone: "UTC" } },
      shanghaiTime: { $dateToString: { format: "%Y-%m-%d %H:%M:%S", date: "$at", timezone: "Asia/Shanghai" } },
      nyTime: { $dateToString: { format: "%Y-%m-%d %H:%M:%S", date: "$at", timezone: "America/New_York" } }
    }
  }
])
```

### 5.4 内部时间戳类型: Timestamp

```javascript
// Timestamp(0, 0) 通常用作 oplog 查询起点
Timestamp(0, 0)
// Timestamp({ t: 0, i: 0 })

// 显式声明: 第一个参数为秒级 Unix 时间戳, 第二个参数为同一秒内的递增计数器
db.internal.insertOne({ opTime: Timestamp(1718000000, 1) })

// 取当前时间构造一个全新 Timestamp
new Timestamp()
```

`Timestamp` 是 MongoDB 内部专用类型, 主要服务于副本集 oplog 条目的逻辑排序, 其结构由两部分组成: 32 位秒级时间戳 (t) 与同一秒内的 32 位单调递增计数器 (i), 二者共同保证 oplog 条目在同一秒内依然全局有序. 与 `Date` 不同, `Timestamp` 不建议用于存储业务可见的时间字段, 业务时间一律使用 `Date` / `ISODate`.

### 5.5 Date 与 Timestamp 的跨类型比较

```javascript
// Date 与 Timestamp 在 BSON 排序体系中属于不同优先级组, 不可直接比较大小
// 其顺序由 BSON 跨类型排序矩阵决定 (参见第 8 章)

// 示例: Date 与 Timestamp 在同一字段中并存时排序行为
db.typetest.insertMany([
  { _id: 1, ts: new Date("2026-01-01") },
  { _id: 2, ts: Timestamp(1735689600, 1) }  // 对应 2026-01-01
])

db.typetest.find().sort({ ts: 1 })
// Date (优先级 10) < Timestamp (优先级 11), Date 排前
// 结论: 切勿在同一字段中混用 Date 与 Timestamp
```

---

## 6. 复杂与特殊类型: Object, Array, BinData, Boolean, RegExp, Null, MaxKey 与 MinKey

### 6.1 内嵌文档 Object 与数组 Array

```javascript
db.orders.insertOne({
  customer: { name: "张三", level: "VIP" },
  items: ["sku-001", "sku-002", "sku-003"]
})

// 点路径语法匹配内嵌文档字段
db.orders.find({ "customer.level": "VIP" })

// 匹配数组中包含特定元素的文档
db.orders.find({ items: "sku-002" })

// 结合 $type 判定字段确为 Object 或 Array 类型
db.orders.find({ customer: { $type: "object" } })
db.orders.find({ items: { $type: "array" } })

// $type 作用于数组字段时的特殊行为: 检查的是数组元素的类型, 而非字段本身的类型
db.products.insertMany([
  { _id: 1, tags: ["electronics", "gadget"] },          // 数组元素均为 string
  { _id: 2, tags: [100, 200] },                          // 数组元素均为 int
  { _id: 3, tags: ["mixed", 300] }                       // 混合类型
])

db.products.find({ tags: { $type: "string" } })
// 命中 _id:1 (数组中存在 string 元素) 和 _id:3 (数组中存在 string 元素)
// 而非只命中数组字段本身 -- 这是 $type 作用在数组字段上的关键行为
```

### 6.2 二进制数据类型 BinData

```javascript
// BinData(subtype, base64String) 显式构造二进制数据
// subtype 0 表示通用二进制数据, 例如加密哈希
db.files.insertOne({ checksum: BinData(0, "5d41402abc4b2a76b9719d911017c59") })

// subtype 4 表示标准 UUID
db.sessions.insertOne({ sessionId: BinData(4, "c2VydmVyLXNlc3Npb24taWQ=") })

// subtype 5 表示 MD5 哈希
db.files.insertOne({ md5: BinData(5, "1BC29B36F623BA82AAF6724FD3B16718") })

// 查询特定 subtype 的二进制字段
db.files.find({ checksum: { $type: "binData" } })

// 匹配特定二进制值 (Equal Match)
db.files.find({ checksum: BinData(0, "5d41402abc4b2a76b9719d911017c59") })
```

| subtype 数值 | 含义 | 典型用途 |
| --- | --- | --- |
| 0 | Generic | 通用二进制数据, 加密哈希, 非结构化 payload |
| 1 | Function | 存储序列化函数 (极少使用) |
| 2 | Old Binary | 旧式二进制格式 (已废弃) |
| 3 | Old UUID | 旧版 UUID 格式 (已不推荐) |
| 4 | UUID | 标准 UUID, 符合 RFC 4122 |
| 5 | MD5 | MD5 哈希值 (128 bit) |
| 6 | Encrypted BSON | 客户端字段级加密 (CSFLE) 的密文载体 |
| 7 | Compressed | 压缩后的 BSON 数据 |
| 8 | Sensitive | 标记敏感数据, 配合驱动内省使用 |
| 128-255 | 用户自定义 | 业务方自行分配 subtype 含义 |

### 6.3 正则表达式类型 (RegExp)

BSON RegExp 是一个独立的数据类型 (代号 11), 可将正则模式作为字段值直接存入文档, 与用于查询的 `$regex` 操作符是两个不同层面的概念.

```javascript
// 在文档中存入正则表达式作为字段值
db.validators.insertOne({
  name: "emailValidator",
  pattern: /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/,
  // 等价显式写法:
  // pattern: RegExp("^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\\.[a-zA-Z]{2,}$")
})

// 查看存储形态: BSON RegExp 类型包含 pattern 字符串与 flags
db.validators.findOne()
// { _id: ..., name: "emailValidator", pattern: /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/ }

// 按 $type 查询存储了 RegExp 对象的文档
db.validators.find({ pattern: { $type: "regex" } })

// 利用存储的正则模式对另一集合执行动态匹配 (聚合管道 $regexMatch)
db.users.aggregate([
  {
    $lookup: {
      from: "validators",
      pipeline: [
        {
          $match: {
            $expr: { $regexMatch: { input: "$$targetEmail", regex: "$pattern" } }
          }
        }
      ],
      as: "matchedValidator",
      let: { targetEmail: "$email" }
    }
  }
])
```

### 6.4 Boolean 类型

```javascript
db.flags.insertOne({ active: true, deleted: false })

// 按布尔值过滤
db.flags.find({ active: true })

// 按 $type 显式判定
db.flags.find({ active: { $type: "bool" } })
db.flags.find({ active: { $type: 8 } })

// 聚合管道中的布尔运算
db.flags.aggregate([
  {
    $project: {
      isProcessed: { $and: [{ $eq: ["$active", true] }, { $eq: ["$deleted", false] }] }
    }
  }
])
```

### 6.5 极限边界特殊类型: MaxKey 与 MinKey

```javascript
db.boundary.insertOne({ _id: 1, marker: MinKey() })
db.boundary.insertOne({ _id: 2, marker: MaxKey() })
```

`MinKey` 在 BSON 排序体系中永远小于任何其他类型的值, `MaxKey` 永远大于任何其他类型的值, 二者常见于以下生产场景:

```javascript
// 场景一: 为分片集合设置标签范围 (Tag Range), 利用 MinKey / MaxKey 圈定开放边界
sh.addTagRange(
  "mydb.events",
  { region: MinKey(), _id: MinKey() },
  { region: "asia", _id: MaxKey() },
  "ASIA_ZONE"
)

// 场景二: 复合索引范围查询的开放下界
db.events.find({ 
  createdAt: { $gte: ISODate("2026-01-01") },
  _id: { $gt: MinKey() }
}).hint({ createdAt: 1, _id: 1 })

// 场景三: 在分片查询中作为索引的逻辑边界, 强制覆盖排序规则
db.boundary.find().sort({ marker: 1 })
// MinKey 排首位, MaxKey 排末位, 其他 BSON 类型按优先级矩阵排列
```

### 6.6 null 与 undefined 的行为差异

```javascript
db.test.insertOne({ _id: 1, a: null })
db.test.insertOne({ _id: 2, b: 1 })
db.test.insertOne({ _id: 3, c: undefined })

// 用 { a: null } 查询, 同时匹配字段值为 null 与字段完全不存在的文档
db.test.find({ a: null })
// 命中 _id: 1 (a 字段值为 null) 与 _id: 2 (a 字段不存在)

// 用 $type: "null" 则只匹配字段值严格为 null 的文档
db.test.find({ a: { $type: "null" } })
// 仅命中 _id: 1

// undefined 类型已被官方标记为废弃 (BSON Type 6), 不建议在新代码中插入
db.test.find({ c: { $type: "undefined" } })
// 仅命中 _id: 3

// 注意: 使用 $exists 区分"字段值为 null"与"字段不存在"
db.test.find({ a: { $exists: true, $eq: null } })
// 仅命中 _id: 1, 且排除了字段不存在的情况
```

### 6.7 DBPointer 类型 (已废弃, 仅作了解)

```javascript
// DBPointer (代号 12) 是 MongoDB 早期的跨集合引用机制, 由 $ref + $id 组成
// 已被 Manual Reference 完全取代, 现代应用绝不建议使用
// 遗留系统中可用 $type 检测:
db.legacy.find({ refField: { $type: "dbPointer" } })
```

---

## 7. 聚合流与终端环境下的数据类型强制转换

### 7.1 $type 聚合操作符 (返回字段的 BSON 类型字符串)

```javascript
// 在聚合管道中动态检测每个文档各字段的实际 BSON 类型
db.products.aggregate([
  {
    $addFields: {
      priceType: { $type: "$price" },
      stockType: { $type: "$stock" },
      createdAtType: { $type: "$createdAt" }
    }
  }
])
// 返回字符串: "double", "int", "long", "decimal", "string", "date" 等
```

### 7.2 $convert 操作符与其常用缩写形式

```javascript
db.staging.aggregate([
  {
    $project: {
      asInt: { $toInt: "$priceStr" },
      asLong: { $toLong: "$bigNumberStr" },
      asDouble: { $toDouble: "$quantityStr" },
      asDecimal: { $toDecimal: "$priceStr" },
      asDate: { $toDate: "$createdAtStr" },
      asString: { $toString: "$quantity" },
      asBool: { $toBool: "$flag" },
      asObjectId: { $toObjectId: "$idString" }
    }
  }
])

// $convert 完整写法, 支持 onError 与 onNull 容错分支
db.staging.aggregate([
  {
    $project: {
      asDate: {
        $convert: {
          input: "$createdAtStr",
          to: "date",
          onError: ISODate("1970-01-01T00:00:00Z"),
          onNull: ISODate("1970-01-01T00:00:00Z")
        }
      },
      asInt: {
        $convert: {
          input: "$rawStr",
          to: "int",
          onError: -1,
          onNull: 0
        }
      }
    }
  }
])
```

### 7.3 $convert 支持的目标类型完整清单

| to 值 | 含义 |
| --- | --- |
| "double" | 转换为 Double |
| "string" | 转换为 String |
| "objectId" | 转换为 ObjectId |
| "bool" | 转换为 Boolean |
| "date" | 转换为 Date |
| "int" | 转换为 Int32 |
| "long" | 转换为 Int64 |
| "decimal" | 转换为 Decimal128 |

### 7.4 批量强制类型转换并写回集合

```javascript
// 先排查脏数据: price 字段本应为数值却被存成了字符串
db.products.find({ price: { $type: "string" } })

// 利用聚合管道形式的 updateMany 进行原地批量类型修复
db.products.updateMany(
  { price: { $type: "string" } },
  [
    { $set: { price: { $toDecimal: "$price" } } }
  ]
)

// 同理修复字符串形式的日期字段
db.products.updateMany(
  { createdAtStr: { $exists: true } },
  [
    {
      $set: {
        createdAt: { $toDate: "$createdAtStr" }
      }
    },
    { $unset: "createdAtStr" }
  ]
)

// 批量将 ObjectId 字符串转为真正的 ObjectId
db.orders.updateMany(
  { refId: { $type: "string" } },
  [
    { $set: { refId: { $toObjectId: "$refId" } } }
  ]
)
```

### 7.5 聚合管道中的类型条件判断

```javascript
// $cond + $type 组合: 按字段类型分支执行不同逻辑
db.mixed.aggregate([
  {
    $project: {
      normalizedValue: {
        $cond: {
          if:   { $eq: [{ $type: "$value" }, "string"] },
          then: { $toInt: "$value" },
          else: "$value"
        }
      }
    }
  }
])

// $switch: 多类型分支路由
db.mixed.aggregate([
  {
    $project: {
      handler: {
        $switch: {
          branches: [
            { case: { $eq: [{ $type: "$value" }, "string"] }, then: "StringHandler" },
            { case: { $eq: [{ $type: "$value" }, "int"] },    then: "IntHandler" },
            { case: { $eq: [{ $type: "$value" }, "date"] },   then: "DateHandler" }
          ],
          default: "UnknownHandler"
        }
      }
    }
  }
])
```

---

## 8. 极端生产边界: BSON 跨类型排序 (Type Bracketing) 规则

当同一字段在不同文档中存放了不同的 BSON 类型时, `.sort()` 会按照 MongoDB 内部固定的跨类型优先级矩阵进行排序, 而不是逐文档报错.

### 8.1 BSON 类型排序优先级矩阵表 (从低到高)

| 优先级 | BSON 类型 | 说明 |
| --- | --- | --- |
| 1 (最低) | MinKey | 绝对最小值, 用于边界标记 |
| 2 | Null | 空值, 包括字段不存在的情况 |
| 3 | Numbers | Int32, Int64, Double, Decimal128 按数值统一比较, 不区分子类型 |
| 4 | Symbol, String | Symbol 已废弃, 与 String 同优先级 |
| 5 | Object | 内嵌文档, 按字段逐个递归比较 |
| 6 | Array | 按元素逐个比较 |
| 7 | BinData | 按字节序比较 |
| 8 | ObjectId | 按 12 字节大端序比较 |
| 9 | Boolean | false < true |
| 10 | Date | 按 UTC 毫秒时间戳比较 |
| 11 | Timestamp | 先比秒级时间戳, 再比递增计数器 |
| 12 | Regular Expression | 先比 pattern 字符串, 再比 flags |
| 13 (最高) | MaxKey | 绝对最大值, 用于边界标记 |

### 8.2 混合类型字段的终端验证命令

```javascript
db.mixed.insertMany([
  { _id: 1, val: MinKey() },
  { _id: 2, val: null },
  { _id: 3, val: 100 },                         // Numbers 组
  { _id: 4, val: "abc" },                       // String
  { _id: 5, val: { nested: 1 } },               // Object
  { _id: 6, val: [1, 2, 3] },                   // Array
  { _id: 7, val: BinData(0, "AAAA") },          // BinData
  { _id: 8, val: ObjectId() },                  // ObjectId
  { _id: 9, val: true },                         // Boolean
  { _id: 10, val: new Date() },                  // Date
  { _id: 11, val: Timestamp(1700000000, 1) },   // Timestamp
  { _id: 12, val: /^test/i },                    // RegExp
  { _id: 13, val: MaxKey() }
])

// 升序排列, 结果顺序将严格遵循上方矩阵表
db.mixed.find().sort({ val: 1 })

// 降序排列
db.mixed.find().sort({ val: -1 })
```

### 8.3 Numbers 组内部的子类型混合排序规则

Numbers 组是唯一将多种 BSON 子类型合并为同一排序优先级的类别, 组内 Int32, Int64, Double, Decimal128 之间的比较规则为:

```javascript
db.numorder.insertMany([
  { _id: 1, val: 50 },                          // Double
  { _id: 2, val: NumberInt("100") },            // Int32
  { _id: 3, val: NumberLong("100") },           // Int64 (值与 _id:2 相等)
  { _id: 4, val: NumberDecimal("75.5") },       // Decimal128
])

db.numorder.find().sort({ val: 1 })
// 结果按数学值排序: 50 (Double) < 75.5 (Decimal) < 100 (Int32 = Long)
// _id:2 与 _id:3 的值相等, 排序顺序不确定 (取决于自然插入序)
```

> **关键结论:** 在 Numbers 组内, MongoDB 比较的是 **数学值** 而非 BSON 编码字节. 这意味着 `NumberInt(100)` 与 `NumberLong(100)` 在任何比较中都严格相等.

### 8.4 跨类型排序的生产影响与规避策略

```javascript
// 危险场景: 因程序 Bug 导致某字段不同类型并存, 排序结果不可预期
db.users.find().sort({ score: -1 })
// 若 score 字段混入了 String 类型的 "N/A", 则所有 String 会排在所有 Numbers 之上 (Symbol/String > Numbers)

// 规避策略一: 查询时显式过滤预期类型
db.users.find({ score: { $type: ["int", "long", "double"] } }).sort({ score: -1 })

// 规避策略二: 全量类型修复 (聚合管道 updateMany)
db.users.updateMany(
  { score: { $type: "string" } },
  [{ $set: { score: { $toInt: "$score" } } }]
)
```

---

## 9. 技术附录与自检补齐

### 附录 A: 完整 BSON 类型别名与数字代号映射全景表

| BSON 类型 | 字符串别名 | 数字代号 | 存储字节 | 状态 | 典型用途 |
| --- | --- | --- | --- | --- | --- |
| Double | "double" | 1 | 8 | 活跃 | 默认数值类型, 浮点数 |
| String | "string" | 2 | 变长 | 活跃 | UTF-8 文本 |
| Object | "object" | 3 | 变长 | 活跃 | 内嵌文档 |
| Array | "array" | 4 | 变长 | 活跃 | 数组 / 列表 |
| BinData | "binData" | 5 | 变长 | 活跃 | 二进制数据 |
| Undefined | "undefined" | 6 | 0 | 已废弃 | 旧版保留 |
| ObjectId | "objectId" | 7 | 12 | 活跃 | 默认主键 |
| Boolean | "bool" | 8 | 1 | 活跃 | true / false |
| Date | "date" | 9 | 8 | 活跃 | UTC 毫秒时间戳 |
| Null | "null" | 10 | 0 | 活跃 | 空值 |
| RegExp | "regex" | 11 | 变长 | 活跃 | 正则表达式 |
| DBPointer | "dbPointer" | 12 | 变长 | 已废弃 | 旧版跨集合引用 |
| JavaScript | "javascript" | 13 | 变长 | 活跃 | Code 类型 |
| Symbol | "symbol" | 14 | 变长 | 已废弃 | 旧版保留 |
| JavaScript w/ scope | "javascriptWithScope" | 15 | 变长 | 4.4 起移除 | 旧版 Code 扩展 |
| Int32 | "int" | 16 | 4 | 活跃 | 32 位整型 |
| Timestamp | "timestamp" | 17 | 8 | 活跃 | oplog 专用 |
| Int64 | "long" | 18 | 8 | 活跃 | 64 位整型 |
| Decimal128 | "decimal" | 19 | 16 | 活跃 | 高精度小数 (34 位) |
| MinKey | "minKey" | -1 | 0 | 活跃 | 排序绝对下界 |
| MaxKey | "maxKey" | 127 | 0 | 活跃 | 排序绝对上界 |

### 附录 B: 聚合管道中与数据类型相关的操作符速查

| 操作符 | 功能 | 示例 |
| --- | --- | --- |
| `$type` | 返回字段的 BSON 类型字符串 | `{ $type: "$field" }` |
| `$isNumber` | 判定是否为任意数值类型 | `{ $isNumber: "$field" }` |
| `$convert` | 通用类型转换 (含 onError/onNull) | `{ $convert: { input: "$f", to: "int", onError: 0 } }` |
| `$toInt` | 转换为 Int32 | `{ $toInt: "$str" }` |
| `$toLong` | 转换为 Int64 | `{ $toLong: "$str" }` |
| `$toDouble` | 转换为 Double | `{ $toDouble: "$str" }` |
| `$toDecimal` | 转换为 Decimal128 | `{ $toDecimal: "$str" }` |
| `$toString` | 转换为 String | `{ $toString: "$num" }` |
| `$toDate` | 转换为 Date | `{ $toDate: "$str" }` |
| `$toBool` | 转换为 Boolean | `{ $toBool: "$flag" }` |
| `$toObjectId` | 转换为 ObjectId | `{ $toObjectId: "$str" }` |
| `$regexMatch` | 正则匹配 (返回 bool) | `{ $regexMatch: { input: "$s", regex: "^A" } }` |
| `$strLenCP` | 按码点计数字符串长度 | `{ $strLenCP: "$s" }` |
| `$strLenBytes` | 按字节计数字符串长度 | `{ $strLenBytes: "$s" }` |
| `$substrCP` | 按码点截取子串 | `{ $substrCP: ["$s", 0, 5] }` |
| `$substrBytes` | 按字节截取子串 | `{ $substrBytes: ["$s", 0, 5] }` |

### 附录 C: 自检遗漏命令补齐专区

经自检, 以下类型与操作在前文正文中覆盖不足, 在此处直接补齐对应的终端命令实例.

**JavaScript Code 类型**

```javascript
// Code 类型用于在文档中存储可执行的 JavaScript 代码片段
db.scripts.insertOne({
  name: "incrementByOne",
  fn: Code("function(x) { return x + 1; }")
})

// 按 $type 判定 Code 类型字段
db.scripts.find({ fn: { $type: "javascript" } })

// 取出后在终端中还原为可执行函数 (仅限可信代码来源)
var doc = db.scripts.findOne({ name: "incrementByOne" })
var fn = eval(doc.fn.code)
fn(10)
// 11
```

> 安全提示: Code 类型在生产环境中应谨慎使用, 避免将不可信来源的字符串以 Code 类型存入数据库后再行 eval, 以防代码注入风险.

**Int32 与 Int64 的显式比较与索引行为**

```javascript
// 索引视角: Int32 和 Int64 被视为可比较的数值, 同一条索引可以覆盖二者
db.numbers.createIndex({ val: 1 })

db.numbers.insertMany([
  { val: NumberInt("42") },
  { val: NumberLong("42") },
  { val: 42.0 }
])

// 查询 NumberInt(42) 会命中所有 val=42 的文档 (不论子类型)
db.numbers.find({ val: NumberInt("42") }).explain("executionStats")
// winningPlan 应显示 IXSCAN, 证明索引可用于跨子类型等值查询
```

**Double 的 NaN 与 Infinity 行为**

```javascript
// Double 类型的特殊值: NaN, Infinity, -Infinity
db.special.insertMany([
  { _id: 1, val: NaN },
  { _id: 2, val: Infinity },
  { _id: 3, val: -Infinity },
  { _id: 4, val: 0 }
])

// NaN 的比较特性: NaN 不等于任何值, 包括 NaN 自身
db.special.find({ val: NaN })
// 仅命中 _id:1

// BSON 排序中: -Infinity < 任何有限数值 < Infinity < NaN
db.special.find().sort({ val: 1 })
// 顺序: _id:3 (-Infinity) < _id:4 (0) < _id:2 (Infinity) < _id:1 (NaN)
```

**Decimal128 的舍入模式**

```javascript
// Decimal128 默认使用 IEEE 754R 的 Banker's Rounding (四舍六入五成双)
// 在聚合管道中通过 $round 指定精度
db.calc.aggregate([
  { $documents: [{ val: NumberDecimal("123.456") }] },
  {
    $project: {
      rounded2: { $round: ["$val", 2] },
      truncated2: { $trunc: ["$val", 2] },
      ceiling: { $ceil: "$val" },
      floor: { $floor: "$val" }
    }
  }
])
// { rounded2: Decimal128("123.46"), truncated2: Decimal128("123.45"),
//   ceiling: Decimal128("124"), floor: Decimal128("123") }
```

**ObjectId 作为复合键的排序行为**

```javascript
// ObjectId 可以作为复合索引的有效组成部分
db.orders.createIndex({ userId: 1, _id: -1 })

// 利用该索引高效查询某用户最近创建的订单 (ObjectId 时间戳自然排序)
db.orders.find({ userId: "U001" })
  .sort({ _id: -1 })
  .limit(10)
  .hint({ userId: 1, _id: -1 })
```

---

文档结束. 以上全部命令均可在 `mongosh` 终端环境中直接验证, 建议结合自有测试集合逐条执行, 加深对 BSON 类型体系的实际操作记忆.
