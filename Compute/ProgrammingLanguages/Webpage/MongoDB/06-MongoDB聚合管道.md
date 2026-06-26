# MongoDB 聚合管道 (Aggregation Pipeline) 终端操作速查指南

> 定位: 纯 `mongosh` 命令驱动, 100% 原生 `db.collection.aggregate(pipeline, options)` 语法, 零驱动 API, 零底层原理, 直切实用性与可复制性.

---

## 目录

1. [过滤、重塑与链式分页](#1-过滤重塑与链式分页管道阶段命令规格)
2. [核心分组统计与数组展开](#2-核心分组统计与数组展开管道阶段命令规格)
3. [多表关联、并行聚合与分桶](#3-多表关联并行聚合与分桶管道阶段命令规格)
4. [结果持久化与高级时序补全](#4-结果持久化与高级时序补全管道阶段命令规格)
5. [专家级数组与对象处理表达式](#5-专家级数组与对象处理表达式规格)
6. [聚合优化、执行计划与性能控制](#6-聚合优化执行计划与性能控制参数)
7. [附录 A: 日期与时间处理表达式](#附录-a-高频日期与时间处理表达式字典)
8. [附录 B: 自检补齐专区](#附录-b-自检遗漏命令补齐专区)

---

## 1. 过滤、重塑与链式分页管道阶段命令规格

### 1.1 基础三段式链式管道: `$match` + `$project` + `$sort`

```javascript
// 场景: 从 orders 集合中筛选 2024 年的已完成订单,
//       重塑输出字段并按金额降序排列.
db.orders.aggregate([
  // Stage 1: $match 置于管道最前端, 触发集合上的复合索引 { status:1, createdAt:1 }
  {
    $match: {
      status: "completed",
      createdAt: { $gte: ISODate("2024-01-01T00:00:00Z"), $lt: ISODate("2025-01-01T00:00:00Z") }
    }
  },
  // Stage 2: $project 字段重塑, 仅输出业务关心的字段
  {
    $project: {
      _id: 0,
      orderId: "$_id",
      customerName: 1,
      totalAmount: 1,
      createdAt: 1
    }
  },
  // Stage 3: $sort 按金额降序
  { $sort: { totalAmount: -1 } }
])
```

> **索引命中原则**: `$match` 必须作为管道的第一个 Stage. MongoDB 查询优化器仅在管道起点对 `$match` 条件进行索引扫描优化; 一旦 `$match` 出现在 `$group` 或 `$unwind` 之后, 索引将完全失效, 退化为全集合文档扫描.

---

### 1.2 `$project` 高级字段重塑: `$arrayElemAt` + `$cond`

```javascript
// 场景: 从 users 集合中提取每位用户的"主手机号"(phones 数组第 0 位)
//       并根据 vipLevel 打上等级标签.
db.users.aggregate([
  { $match: { isActive: true } },
  {
    $project: {
      _id: 0,
      username: 1,

      // $arrayElemAt: 安全提取数组指定下标元素
      // 第二个参数为下标索引, 负数表示从末尾计数 (-1 = 最后一个)
      primaryPhone: { $arrayElemAt: ["$phones", 0] },
      lastPhone:    { $arrayElemAt: ["$phones", -1] },

      // $cond: 三元条件表达式, 格式: { if, then, else }
      // 相当于 SQL 中的 CASE WHEN vipLevel >= 5 THEN 'Gold' ELSE 'Standard' END
      memberLabel: {
        $cond: {
          if:   { $gte: ["$vipLevel", 5] },
          then: "Gold",
          else: "Standard"
        }
      },

      // $cond 简写格式 (三元数组写法)
      isHighValue: { $cond: [{ $gte: ["$totalSpent", 10000] }, true, false] }
    }
  }
])
```

---

### 1.3 分页管道: `$sort` + `$skip` + `$limit` + `$count`

```javascript
// 场景: 对 products 集合按销量降序分页, 取第 3 页, 每页 20 条,
//       并同步返回符合条件的总文档数.

// ---- 分页数据查询 ----
db.products.aggregate([
  { $match: { category: "electronics", inStock: true } },
  { $sort:  { salesCount: -1, _id: 1 } }, // _id 作为次级排序保证分页稳定性
  { $skip:  40 },                          // (pageIndex - 1) * pageSize = (3-1)*20
  { $limit: 20 },
  {
    $project: {
      name: 1,
      price: 1,
      salesCount: 1
    }
  }
])

// ---- 配套总数查询 ----
db.products.aggregate([
  { $match: { category: "electronics", inStock: true } },
  { $count: "total" }  // 直接输出 { total: <Number> }
])
```

> **$facet 一次性同时返回分页数据与总数**: 参见 [第 3.2 节](#32-多维度并行聚合阶段-facet).

---

## 2. 核心分组统计与数组展开管道阶段命令规格

### 2.1 分组聚合阶段: `$group`

#### 2.1.1 单字段分组

```javascript
// 场景: 按 status 字段统计各状态订单数量与总金额.
db.orders.aggregate([
  { $match: { createdAt: { $gte: ISODate("2024-01-01T00:00:00Z") } } },
  {
    $group: {
      _id: "$status",           // 分组键: 单字段
      orderCount: { $sum: 1 },  // 计数: 每条文档贡献 1
      totalAmount: { $sum: "$amount" },
      avgAmount:   { $avg: "$amount" },
      maxAmount:   { $max: "$amount" },
      minAmount:   { $min: "$amount" }
    }
  },
  { $sort: { totalAmount: -1 } }
])
```

#### 2.1.2 多字段复合分组

```javascript
// 场景: 按 (region, category) 复合维度分组统计销售额.
db.sales.aggregate([
  {
    $group: {
      // _id 为嵌套对象时即为复合分组键
      _id: { region: "$region", category: "$category" },
      totalRevenue: { $sum: "$revenue" },
      avgRevenue:   { $avg: "$revenue" },
      // $push: 将组内所有 productName 收集为普通数组 (含重复)
      productNames: { $push: "$productName" },
      // $addToSet: 将组内所有 productName 收集为去重集合数组
      uniqueProducts: { $addToSet: "$productName" }
    }
  }
])
```

#### 2.1.3 按日期表达式分组

```javascript
// 场景: 按年-月维度统计每月订单量与营收, 并获取当月首单与末单.
db.orders.aggregate([
  { $match: { status: "completed" } },
  {
    $group: {
      // $dateToString 将 Date 对象格式化为字符串作为分组键
      _id: { $dateToString: { format: "%Y-%m", date: "$createdAt" } },
      monthlyRevenue: { $sum: "$amount" },
      orderCount:     { $sum: 1 },
      // $first / $last: 获取组内按当前管道顺序的第一条与最后一条文档对应字段值
      // 建议在 $group 前用 $sort 确保文档顺序语义明确
      firstOrderId:   { $first: "$_id" },
      lastOrderId:    { $last: "$_id" }
    }
  },
  { $sort: { _id: 1 } }  // 按月份升序
])
```

> **`$first` / `$last` 的语义保证**: 若需要语义上的"最早"与"最晚", 须在 `$group` 之前添加 `{ $sort: { createdAt: 1 } }`, 否则 `$first`/`$last` 仅代表存储顺序上的第一条与最后一条, 无时间语义保证.

---

### 2.2 累加器表达式完整速查表

| 累加器 | 语法示例 | 语义 |
|---|---|---|
| `$sum` | `{ $sum: "$price" }` 或 `{ $sum: 1 }` | 字段求和 / 文档计数 |
| `$avg` | `{ $avg: "$score" }` | 算术平均值 |
| `$max` | `{ $max: "$temperature" }` | 组内最大值 |
| `$min` | `{ $min: "$temperature" }` | 组内最小值 |
| `$push` | `{ $push: "$tag" }` | 收集为数组 (含重复) |
| `$addToSet` | `{ $addToSet: "$tag" }` | 收集为去重集合数组 |
| `$first` | `{ $first: "$createdAt" }` | 组内第一条文档的字段值 |
| `$last` | `{ $last: "$updatedAt" }` | 组内最后一条文档的字段值 |

---

### 2.3 数组展开阶段: `$unwind`

#### 2.3.1 基础展开

```javascript
// 场景: 将 order 文档中的 items 数组展开为多行独立文档.
db.orders.aggregate([
  { $match: { _id: ObjectId("6650a1b2c3d4e5f6a7b8c9d0") } },
  { $unwind: "$items" }
  // 每个 items 数组元素生成一条独立文档, items 字段变为单个元素对象
])
```

#### 2.3.2 高级配置: 保留空数组与获取数组下标

```javascript
// 场景: 展开 tags 数组, 同时保留 tags 为空数组或字段缺失的文档,
//       并记录每个元素在原数组中的下标位置.
db.articles.aggregate([
  {
    $unwind: {
      path: "$tags",
      // includeArrayIndex: 将元素在原数组中的下标写入新字段 "tagIndex"
      includeArrayIndex: "tagIndex",
      // preserveNullAndEmptyArrays: true 时, tags 为 null / [] / 字段缺失的文档不被丢弃
      preserveNullAndEmptyArrays: true
    }
  },
  {
    $project: {
      title: 1,
      tag: "$tags",
      tagIndex: 1
    }
  }
])
```

> **默认行为陷阱**: `$unwind` 默认会静默丢弃数组字段为 `null`、`[]` 或字段不存在的文档. 在数据清洗或统计场景中务必显式设置 `preserveNullAndEmptyArrays: true`.

---

## 3. 多表关联、并行聚合与分桶管道阶段命令规格

### 3.1 左外连接关联阶段: `$lookup`

#### 3.1.1 基础等值关联 (localField / foreignField)

```javascript
// 场景: 将 orders 集合与 customers 集合按 customerId 进行左外连接.
db.orders.aggregate([
  { $match: { status: "pending" } },
  {
    $lookup: {
      from:         "customers",    // 被关联的目标集合
      localField:   "customerId",   // 主集合 orders 中的关联字段
      foreignField: "_id",          // 目标集合 customers 中的关联字段
      as:           "customerInfo"  // 关联结果写入的新数组字段名
    }
  },
  // customerInfo 为数组, 取第一个元素展开为对象
  {
    $addFields: {
      customer: { $arrayElemAt: ["$customerInfo", 0] }
    }
  },
  { $project: { customerInfo: 0 } }  // 清除临时数组字段
])
```

#### 3.1.2 专家级非等值 / 复杂条件关联 (let + pipeline 子管道)

```javascript
// 场景: 关联 products 集合, 找出每个订单中价格在特定区间内的可用商品列表.
//       (纯等值关联无法表达此类范围条件, 必须使用 let + pipeline 写法)
db.orders.aggregate([
  { $match: { status: "completed" } },
  {
    $lookup: {
      from: "products",
      // let: 将主集合 (orders) 的字段声明为子管道可用的变量
      let: {
        orderMinPrice: "$priceRange.min",
        orderMaxPrice: "$priceRange.max",
        orderCategory: "$category"
      },
      // pipeline: 在 products 集合上执行的子聚合管道
      // 子管道内通过 $$ 前缀引用 let 声明的变量
      pipeline: [
        {
          $match: {
            $expr: {
              $and: [
                { $eq:  ["$category", "$$orderCategory"] },
                { $gte: ["$price", "$$orderMinPrice"] },
                { $lte: ["$price", "$$orderMaxPrice"] },
                { $eq:  ["$inStock", true] }
              ]
            }
          }
        },
        { $project: { name: 1, price: 1, sku: 1 } },
        { $limit: 10 }
      ],
      as: "matchedProducts"
    }
  }
])
```

#### 3.1.3 `$lookup` 与反范式化 (Denormalization) 的设计决策

```javascript
// ---- 适合使用 $lookup 的场景 ----
// - 单副本集 (非分片集群) 环境
// - 被关联集合数据量适中 (< 百万级)
// - 关联字段存在有效索引
// - 读写比例较低, 对查询延迟不敏感

// ---- 必须使用反范式化冗余设计替代 $lookup 的场景 ----
// - 分片集群 (Sharded Cluster): $lookup 要求 from 集合与主集合在同一分片或为非分片集合,
//   跨分片 $lookup 在 MongoDB 5.1 之前完全不支持, 5.1+ 虽支持但性能开销极大.
// - 超高并发写入场景: 维护多表一致性的事务成本过高.
// - 毫秒级响应 SLA: $lookup 每次执行均触发二次集合扫描, 延迟不可控.

// 反范式化示例: 直接将 customerName, customerEmail 冗余嵌入 orders 文档
// 写入时:
db.orders.insertOne({
  _id: ObjectId(),
  customerId: ObjectId("..."),
  // 冗余字段, 避免查询时 $lookup
  customerName:  "Zhang Wei",
  customerEmail: "zhang@example.com",
  amount: 299.00
})
```

---

### 3.2 多维度并行聚合阶段: `$facet`

```javascript
// 场景: 电商搜索结果页面, 一次查询同时返回:
//       (1) 分页商品列表  (2) 价格区间分布  (3) 品牌统计  (4) 总数
db.products.aggregate([
  // $facet 之前的 Stage 为所有子管道共享的输入文档集
  { $match: { category: "laptop", inStock: true } },
  {
    $facet: {
      // 子管道 1: 分页商品列表
      "paginatedResults": [
        { $sort: { salesCount: -1 } },
        { $skip: 0 },
        { $limit: 20 },
        { $project: { name: 1, price: 1, brand: 1, rating: 1 } }
      ],

      // 子管道 2: 价格区间桶分布 (用于前端价格筛选器)
      "priceDistribution": [
        {
          $bucket: {
            groupBy: "$price",
            boundaries: [0, 3000, 6000, 10000, 20000],
            default: "20000+",
            output: { count: { $sum: 1 }, avgPrice: { $avg: "$price" } }
          }
        }
      ],

      // 子管道 3: 品牌商品数统计 (用于前端品牌筛选器)
      "brandAggregation": [
        { $group: { _id: "$brand", count: { $sum: 1 } } },
        { $sort: { count: -1 } },
        { $limit: 10 }
      ],

      // 子管道 4: 符合条件的总文档数
      "totalCount": [
        { $count: "total" }
      ]
    }
  }
])
```

> **`$facet` 的内存限制**: `$facet` 的每个子管道均受 100MB 内存限制约束. 若子管道内有大量数据排序操作, 须在 `aggregate` options 中开启 `allowDiskUse: true`.

---

### 3.3 数据分桶阶段: `$bucket` / `$bucketAuto`

#### 3.3.1 手动边界分桶: `$bucket`

```javascript
// 场景: 将用户按年龄手动分入指定区间桶.
db.users.aggregate([
  {
    $bucket: {
      groupBy:    "$age",               // 分桶依据字段
      boundaries: [0, 18, 30, 45, 60],  // 边界值数组, 生成 n-1 个桶
      // 桶区间为左闭右开: [0,18), [18,30), [30,45), [45,60)
      default: "60+",                   // 不落入任何边界区间的文档归入此桶
      output: {
        count:    { $sum: 1 },
        avgSpend: { $avg: "$totalSpent" },
        userIds:  { $push: "$_id" }
      }
    }
  }
])
```

#### 3.3.2 自动边界分桶: `$bucketAuto`

```javascript
// 场景: 系统自动将 products 按价格均匀分入 5 个桶, 无需手动指定边界.
db.products.aggregate([
  { $match: { category: "electronics" } },
  {
    $bucketAuto: {
      groupBy: "$price",  // 分桶依据字段
      buckets: 5,         // 期望生成的桶数量
      // granularity: 可选, 指定边界对齐的数值粒度标准 (如 "R5", "E24", "POWERSOF2")
      granularity: "R5",
      output: {
        count:    { $sum: 1 },
        minPrice: { $min: "$price" },
        maxPrice: { $max: "$price" }
      }
    }
  }
])
```

> **`$bucket` vs `$bucketAuto`**: 当业务有明确分段语义 (如年龄分级、价格档位) 时用 `$bucket`; 当仅需数据均匀分布分析且不关心边界具体值时用 `$bucketAuto`. 两者均可嵌套在 `$facet` 子管道中并行执行.

---

## 4. 结果持久化与高级时序补全管道阶段命令规格

### 4.1 聚合结果写入集合: `$out` / `$merge`

#### 4.1.1 `$out`: 全量覆盖写入目标集合

```javascript
// 场景: 将每日销售统计聚合结果全量覆盖写入 daily_sales_report 集合.
// 注意: $out 会原子性地删除并替换目标集合, 适合全量刷新报表场景.
db.orders.aggregate([
  { $match: { status: "completed" } },
  {
    $group: {
      _id:     { $dateToString: { format: "%Y-%m-%d", date: "$createdAt" } },
      revenue: { $sum: "$amount" },
      count:   { $sum: 1 }
    }
  },
  { $sort: { _id: 1 } },
  {
    $out: "daily_sales_report"  // 写入同库下的目标集合
    // 跨库写入: { db: "reporting_db", coll: "daily_sales_report" }
  }
])
```

#### 4.1.2 `$merge`: 增量合并写入目标集合

```javascript
// 场景: 将今日新增订单的统计增量合并至 monthly_stats 集合,
//       存在则更新, 不存在则插入.
db.orders.aggregate([
  {
    $match: {
      createdAt: {
        $gte: ISODate("2024-06-01T00:00:00Z"),
        $lt:  ISODate("2024-07-01T00:00:00Z")
      }
    }
  },
  {
    $group: {
      _id:     { $dateToString: { format: "%Y-%m", date: "$createdAt" } },
      revenue: { $sum: "$amount" },
      count:   { $sum: 1 }
    }
  },
  {
    $merge: {
      into: "monthly_stats",  // 目标集合名称
      on:   "_id",            // 用于匹配的唯一键字段 (必须有唯一索引)
      // whenMatched: 匹配到已有文档时的处理策略
      // 可选值: "replace" | "keepExisting" | "merge" | "fail" | [pipeline]
      whenMatched: [
        {
          $set: {
            // 使用 $add 将新增量累加到已有字段, 而非直接覆盖
            revenue: { $add: ["$revenue", "$$new.revenue"] },
            count:   { $add: ["$count",   "$$new.count"] },
            updatedAt: "$$NOW"
          }
        }
      ],
      // whenNotMatched: 未匹配到已有文档时的处理策略
      // 可选值: "insert" | "discard" | "fail"
      whenNotMatched: "insert"
    }
  }
])
```

> **`$out` vs `$merge` 决策**:
> - `$out`: 全量替换, 报表每日/每小时重跑场景; 操作为原子性, 中间状态不可见.
> - `$merge`: 增量 upsert, 流式或定时增量同步场景; 支持字段级累加合并.

---

### 4.2 时序数据补全阶段: `$densify` + `$fill` (MongoDB 5.2+)

#### 4.2.1 `$densify`: 自动补全缺失时间点

```javascript
// 场景: sensor_readings 集合中存在缺失的小时数据点,
//       需要为每个 sensorId 自动补全 2024-06-01 全天 24 小时的数据行.
db.sensor_readings.aggregate([
  {
    $match: {
      timestamp: {
        $gte: ISODate("2024-06-01T00:00:00Z"),
        $lte: ISODate("2024-06-01T23:00:00Z")
      }
    }
  },
  {
    $densify: {
      field: "timestamp",           // 需要补全的时间字段
      // partitionByFields: 按指定字段分组, 每个分区独立补全
      partitionByFields: ["sensorId"],
      range: {
        step: 1,                    // 步长
        unit: "hour",               // 时间单位: millisecond/second/minute/hour/day/month/year
        // bounds: 补全范围
        // "full" = 覆盖分区内最小到最大值之间所有缺失点
        // "partition" = 覆盖每个分区自身的时间范围
        // [lowerBound, upperBound] = 显式指定范围
        bounds: [
          ISODate("2024-06-01T00:00:00Z"),
          ISODate("2024-06-01T23:00:00Z")
        ]
      }
    }
  }
])
```

#### 4.2.2 `$fill`: 对补全后缺失字段进行数据填充

```javascript
// 场景: 接续上述 $densify 补全后, 对新增行的 temperature / humidity 字段进行填充.
db.sensor_readings.aggregate([
  { $match: { /* 同上 */ } },
  { $densify: { /* 同上 */ } },
  {
    $fill: {
      // partitionByFields: 按分区独立填充, 与 $densify 保持一致
      partitionByFields: ["sensorId"],
      output: {
        // method: "locf" = Last Observation Carried Forward (上条数据覆盖法)
        // 用前一个非 null 值填充当前缺失值
        "temperature": { method: "locf" },

        // method: "linear" = 线性插值填充 (在两个已知值之间线性插值)
        "humidity": { method: "linear" },

        // value: 用指定常量填充缺失值
        "status": { value: "interpolated" }
      }
    }
  }
])
```

> **`$fill` 的 method 选项**:
> - `"locf"` (Last Observation Carried Forward): 用前一个已知值填充, 适合状态类字段.
> - `"linear"`: 线性插值, 适合连续数值字段 (温度、压力等).
> - `value: <constant>`: 常量填充, 适合标记性字段.

---

## 5. 专家级数组与对象处理表达式规格

### 5.1 数组处理表达式

#### 5.1.1 `$filter`: 按条件过滤数组元素

```javascript
// 场景: 从 order.items 数组中过滤出单价大于 500 的商品行.
db.orders.aggregate([
  {
    $project: {
      orderId: "$_id",
      // $filter 遍历数组, 保留满足 cond 条件的元素
      highValueItems: {
        $filter: {
          input: "$items",   // 源数组
          as:    "item",     // 循环变量名 (通过 $$ 引用)
          cond:  { $gt: ["$$item.price", 500] }  // 过滤条件
        }
      }
    }
  }
])
```

#### 5.1.2 `$map`: 遍历并重构数组每个元素

```javascript
// 场景: 将 items 数组中每个元素的 price 字段乘以数量, 生成 subtotal 字段.
db.orders.aggregate([
  {
    $project: {
      itemsWithSubtotal: {
        $map: {
          input: "$items",
          as:    "item",
          // in: 定义每个元素的输出结构
          in: {
            productId: "$$item.productId",
            name:      "$$item.name",
            quantity:  "$$item.quantity",
            price:     "$$item.price",
            subtotal:  { $multiply: ["$$item.price", "$$item.quantity"] }
          }
        }
      }
    }
  }
])
```

#### 5.1.3 `$reduce`: 数组归约计算

```javascript
// 场景: 计算 scores 数组中所有分数的总和 (等价于 $sum, 此处演示 $reduce 语法).
db.students.aggregate([
  {
    $project: {
      name: 1,
      // $reduce 从左到右遍历数组, 将每个元素归约到一个累积值
      totalScore: {
        $reduce: {
          input:        "$scores",  // 源数组
          initialValue: 0,          // 累积器初始值
          // in: 每轮迭代的归约逻辑
          // $$value = 当前累积值, $$this = 当前数组元素
          in: { $add: ["$$value", "$$this"] }
        }
      },
      // 更复杂的 $reduce: 将数组元素拼接为字符串
      tagString: {
        $reduce: {
          input:        "$tags",
          initialValue: "",
          in: {
            $concat: [
              "$$value",
              { $cond: [{ $eq: ["$$value", ""] }, "", ", "] },
              "$$this"
            ]
          }
        }
      }
    }
  }
])
```

#### 5.1.4 `$size`: 获取数组长度

```javascript
// 场景: 统计每个用户的标签数量与订单数量.
db.users.aggregate([
  {
    $project: {
      username: 1,
      tagCount:   { $size: { $ifNull: ["$tags", []] } },  // $ifNull 防御空字段
      orderCount: { $size: { $ifNull: ["$orders", []] } }
    }
  }
])
```

---

### 5.2 对象处理表达式: `$objectToArray` / `$arrayToObject`

```javascript
// 场景: 商品文档中 attributes 字段为动态 key-value 对象,
//       需要将其展开为数组后过滤特定属性, 再重新组合为对象.
//
// 原始文档结构:
// { _id: 1, name: "Laptop", attributes: { color: "black", ram: "16GB", storage: "512GB" } }

db.products.aggregate([
  {
    $project: {
      name: 1,
      // Step 1: $objectToArray 将对象转换为 [{k: "color", v: "black"}, ...] 格式的数组
      attributeArray: { $objectToArray: "$attributes" }
    }
  },
  {
    $project: {
      name: 1,
      // Step 2: $filter 过滤掉 key 为 "color" 的属性
      filteredAttributes: {
        $filter: {
          input: "$attributeArray",
          as:    "attr",
          cond:  { $ne: ["$$attr.k", "color"] }
        }
      }
    }
  },
  {
    $project: {
      name: 1,
      // Step 3: $arrayToObject 将 [{k, v}] 数组重新转换回对象
      attributes: { $arrayToObject: "$filteredAttributes" }
    }
  }
])
```

---

## 6. 聚合优化、执行计划与性能控制参数

### 6.1 管道优化策略

```javascript
// ---- 优化前: $match 置于 $lookup 之后, 索引完全失效 ----
// 反模式示例 (不要这样写):
db.orders.aggregate([
  { $lookup: { from: "customers", localField: "customerId", foreignField: "_id", as: "customer" } },
  { $match: { status: "completed" } }  // 此处 $match 无法利用 orders 集合上的 status 索引
])

// ---- 优化后: $match 前置, 最大化索引利用率 ----
db.orders.aggregate([
  { $match: { status: "completed" } },  // 命中索引 { status: 1 }, 大幅缩减扫描文档数
  { $lookup: { from: "customers", localField: "customerId", foreignField: "_id", as: "customer" } },
  // $project 字段裁剪: 尽早减少文档体积, 降低后续 Stage 的内存压力
  { $project: { amount: 1, "customer.name": 1, "customer.email": 1 } }
])
```

**核心优化原则**:
1. `$match` 必须前置, 利用索引过滤文档.
2. `$project` 尽早进行字段裁剪, 减少后续 Stage 的数据传输量.
3. `$sort` 若紧跟 `$match`, MongoDB 优化器可能自动使用排序字段上的索引.
4. `$limit` 紧跟 `$sort` 使用, 触发 Top-K 优化, 避免全量排序.

---

### 6.2 `options` 参数: `allowDiskUse` + `maxTimeMS`

```javascript
// 场景: 对超大集合进行聚合分析, 防止内存超限并设置超时保护.
db.large_events.aggregate(
  [
    { $match: { type: "click" } },
    { $group: { _id: "$userId", eventCount: { $sum: 1 } } },
    { $sort: { eventCount: -1 } }
  ],
  {
    // allowDiskUse: 允许聚合 Stage 在内存超过 100MB 时将中间结果溢写到磁盘临时文件
    // 默认为 false; 不开启时内存超限直接报错: "Exceeded memory limit for $group"
    allowDiskUse: true,

    // maxTimeMS: 聚合操作的最长执行时间 (毫秒), 超时后立即中止并返回错误
    maxTimeMS: 30000,  // 30 秒超时

    // comment: 在 db.currentOp() 和慢查询日志中标记此聚合的业务标识, 便于运维排查
    comment: "daily_user_event_stats_job",

    // hint: 强制指定索引, 覆盖查询优化器的自动选择
    hint: { type: 1, userId: 1 }
  }
)
```

---

### 6.3 执行计划诊断: `explain`

#### 6.3.1 方式一: `.explain()` 链式调用

```javascript
// "queryPlanner": 展示查询计划树, 不实际执行
db.orders.explain("queryPlanner").aggregate([
  { $match: { status: "completed", createdAt: { $gte: ISODate("2024-01-01T00:00:00Z") } } },
  { $group: { _id: "$customerId", total: { $sum: "$amount" } } }
])

// "executionStats": 实际执行并返回详细统计 (推荐使用)
// 重点关注: executionStats.totalDocsExamined vs totalDocsReturned
// 若 totalDocsExamined >> totalDocsReturned, 说明索引选择性差或缺少合适索引
db.orders.explain("executionStats").aggregate([
  { $match: { status: "completed" } },
  { $sort:  { createdAt: -1 } },
  { $limit: 100 }
])

// "allPlansExecution": 展示所有候选计划的执行统计, 用于索引对比分析
db.orders.explain("allPlansExecution").aggregate([
  { $match: { status: "completed" } }
])
```

#### 6.3.2 方式二: `db.runCommand` 方式 (支持传入 options)

```javascript
// 适用于需要同时传入 allowDiskUse 等 options 时的 explain 场景
db.runCommand({
  explain: {
    aggregate: "orders",
    pipeline: [
      { $match: { status: "completed" } },
      { $group: { _id: "$region", revenue: { $sum: "$amount" } } },
      { $sort: { revenue: -1 } }
    ],
    cursor: {},
    allowDiskUse: true
  },
  verbosity: "executionStats"  // queryPlanner | executionStats | allPlansExecution
})
```

#### 6.3.3 关键执行计划指标速查

| 指标字段 | 含义 | 优化目标 |
|---|---|---|
| `stage: "IXSCAN"` | 使用了索引扫描 | 期望出现 |
| `stage: "COLLSCAN"` | 全集合扫描 | 应消除 |
| `totalDocsExamined` | 实际扫描文档数 | 越接近 `totalDocsReturned` 越好 |
| `totalDocsReturned` | 返回文档数 | - |
| `indexName` | 命中的索引名称 | 确认使用了预期索引 |
| `needsSort: true` | 内存排序 | 考虑创建排序字段索引 |

---

## 附录 A: 高频日期与时间处理表达式字典

```javascript
// 集中演示所有高频日期表达式在 $project 中的终端命令搭配
db.orders.aggregate([
  { $match: { createdAt: { $exists: true } } },
  {
    $project: {
      // $dateToString: 将 Date 对象格式化为指定格式字符串
      formattedDate: {
        $dateToString: {
          format:   "%Y-%m-%d %H:%M:%S",  // 格式化模板
          date:     "$createdAt",
          timezone: "Asia/Shanghai"         // 时区转换
        }
      },

      // $dateFromString: 将字符串解析为 Date 对象
      parsedDate: {
        $dateFromString: {
          dateString: "$orderDateStr",     // 源字符串字段
          format:     "%Y/%m/%d",          // 源字符串的格式
          timezone:   "Asia/Shanghai",
          onError:    null,                // 解析失败时的返回值
          onNull:     null
        }
      },

      // 日期分量提取表达式
      year:        { $year:        { date: "$createdAt", timezone: "Asia/Shanghai" } },
      month:       { $month:       { date: "$createdAt", timezone: "Asia/Shanghai" } },
      dayOfMonth:  { $dayOfMonth:  { date: "$createdAt", timezone: "Asia/Shanghai" } },
      hour:        { $hour:        { date: "$createdAt", timezone: "Asia/Shanghai" } },
      minute:      { $minute:      { date: "$createdAt", timezone: "Asia/Shanghai" } },
      second:      { $second:      { date: "$createdAt", timezone: "Asia/Shanghai" } },
      dayOfWeek:   { $dayOfWeek:   { date: "$createdAt", timezone: "Asia/Shanghai" } },  // 1=周日
      dayOfYear:   { $dayOfYear:   { date: "$createdAt", timezone: "Asia/Shanghai" } },
      week:        { $week:        { date: "$createdAt", timezone: "Asia/Shanghai" } },
      isoWeek:     { $isoWeek:     { date: "$createdAt", timezone: "Asia/Shanghai" } },
      isoDayOfWeek:{ $isoDayOfWeek:{ date: "$createdAt", timezone: "Asia/Shanghai" } }   // 1=周一
    }
  }
])

// 按季度分组统计示例
db.orders.aggregate([
  {
    $group: {
      _id: {
        year: { $year: "$createdAt" },
        // 用 $ceil 与 $divide 从 month 计算季度
        quarter: {
          $ceil: { $divide: [{ $month: "$createdAt" }, 3] }
        }
      },
      revenue: { $sum: "$amount" }
    }
  },
  { $sort: { "_id.year": 1, "_id.quarter": 1 } }
])

// $dateDiff: 计算两个日期之间的差值 (MongoDB 5.0+)
db.subscriptions.aggregate([
  {
    $project: {
      durationDays: {
        $dateDiff: {
          startDate: "$startDate",
          endDate:   "$endDate",
          unit:      "day"  // millisecond/second/minute/hour/day/week/month/quarter/year
        }
      }
    }
  }
])

// $dateAdd / $dateSubtract: 日期加减运算 (MongoDB 5.0+)
db.tasks.aggregate([
  {
    $project: {
      deadline: {
        $dateAdd: {
          startDate: "$createdAt",
          unit:      "day",
          amount:    30,
          timezone:  "Asia/Shanghai"
        }
      }
    }
  }
])
```

---

## 附录 B: 自检遗漏命令补齐专区

> 自检覆盖范围: 条件分支表达式、字符串处理、数学运算、类型判断、集合运算、窗口函数、独立计数 Stage、`$addFields` / `$set` / `$unset`、`$replaceRoot` / `$replaceWith`、`$sample`.

---

### B.1 条件分支: `$switch` 多路条件表达式

```javascript
// $switch 等价于 SQL 中的多分支 CASE WHEN ... THEN ... ELSE ... END
db.orders.aggregate([
  {
    $project: {
      orderId: "$_id",
      amount: 1,
      // $switch: 按顺序匹配第一个满足条件的 branch
      discountRate: {
        $switch: {
          branches: [
            { case: { $gte: ["$amount", 10000] }, then: 0.20 },
            { case: { $gte: ["$amount", 5000] },  then: 0.15 },
            { case: { $gte: ["$amount", 1000] },  then: 0.10 },
            { case: { $gte: ["$amount", 500] },   then: 0.05 }
          ],
          default: 0  // 所有 branch 均不匹配时的返回值
        }
      }
    }
  },
  {
    $addFields: {
      finalAmount: {
        $multiply: ["$amount", { $subtract: [1, "$discountRate"] }]
      }
    }
  }
])
```

---

### B.2 字符串处理表达式

```javascript
db.users.aggregate([
  {
    $project: {
      // $concat: 字符串拼接
      fullName: { $concat: ["$firstName", " ", "$lastName"] },

      // $toUpper / $toLower: 大小写转换
      upperEmail: { $toUpper: "$email" },
      lowerCode:  { $toLower: "$code" },

      // $substr / $substrCP: 字符串截取 (CP 版本处理多字节 Unicode)
      // 格式: { $substrCP: [<string>, <startIndex>, <length>] }
      shortName: { $substrCP: ["$username", 0, 10] },

      // $strLenCP: 获取字符串字符长度 (Unicode 安全)
      nameLength: { $strLenCP: "$username" },

      // $indexOfCP: 查找子字符串首次出现的位置, 未找到返回 -1
      atPosition: { $indexOfCP: ["$email", "@"] },

      // $split: 按分隔符拆分字符串为数组
      nameParts: { $split: ["$fullName", " "] },

      // $trim / $ltrim / $rtrim: 去除首尾空格或指定字符
      trimmedInput: { $trim: { input: "$rawInput", chars: " \t\n" } },

      // $regexFind: 正则匹配, 返回第一个匹配的位置与长度
      phoneMatch: {
        $regexFind: { input: "$bio", regex: /1[3-9]\d{9}/, options: "i" }
      },

      // $regexFindAll: 返回所有匹配结果的数组
      allUrls: {
        $regexFindAll: { input: "$content", regex: /https?:\/\/[^\s]+/ }
      },

      // $regexMatch: 返回布尔值, 判断是否匹配
      isValidEmail: {
        $regexMatch: { input: "$email", regex: /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/ }
      }
    }
  }
])
```

---

### B.3 数学运算表达式

```javascript
db.products.aggregate([
  {
    $project: {
      price: 1,
      // 基础四则运算
      discountedPrice: { $multiply: ["$price", 0.9] },
      taxedPrice:      { $add: ["$price", { $multiply: ["$price", 0.13] }] },
      margin:          { $subtract: ["$sellingPrice", "$costPrice"] },
      unitPrice:       { $divide: ["$totalPrice", "$quantity"] },

      // $mod: 取模运算
      remainder: { $mod: ["$quantity", 10] },

      // $abs: 绝对值
      absMargin: { $abs: { $subtract: ["$sellingPrice", "$costPrice"] } },

      // $ceil / $floor / $round / $trunc: 取整运算
      ceilValue:  { $ceil:  "$rating" },
      floorValue: { $floor: "$rating" },
      roundValue: { $round: ["$rating", 1] },  // 保留 1 位小数
      truncValue: { $trunc: ["$price", 2] },   // 截断到 2 位小数

      // $sqrt / $pow / $log / $ln / $log10 / $exp
      sqrtValue:  { $sqrt: "$area" },
      powValue:   { $pow: ["$base", "$exponent"] },
      logValue:   { $log:   ["$value", 10] },  // log10
      lnValue:    { $ln:    "$value" },
      expValue:   { $exp:   "$x" }
    }
  }
])
```

---

### B.4 类型判断与转换表达式

```javascript
db.raw_data.aggregate([
  {
    $project: {
      // $type: 返回字段的 BSON 类型字符串
      fieldType: { $type: "$value" },

      // $isNumber: 判断是否为数值类型 (int/long/double/decimal)
      isNum: { $isNumber: "$value" },

      // $toInt / $toLong / $toDouble / $toDecimal / $toString / $toDate / $toBool / $toObjectId
      asInt:      { $toInt:    "$stringNumber" },
      asDouble:   { $toDouble: "$intField" },
      asString:   { $toString: "$numField" },
      asDate:     { $toDate:   "$timestampMs" },  // Unix 时间戳 (ms) 转 Date

      // $convert: 通用类型转换, 支持 onError 与 onNull 回退值
      safeInt: {
        $convert: {
          input:   "$rawValue",
          to:      "int",
          onError: -1,    // 转换失败时返回 -1
          onNull:  0      // 字段为 null 时返回 0
        }
      },

      // $ifNull: 空值回退
      displayName: { $ifNull: ["$nickname", "$username", "anonymous"] },

      // $nullIf: 若两个表达式相等则返回 null, 否则返回第一个表达式的值
      normalizedZero: { $nullIf: ["$count", 0] }
    }
  }
])
```

---

### B.5 集合运算表达式

```javascript
// 场景: 对 user 文档中的多个标签集合进行集合运算
db.users.aggregate([
  {
    $project: {
      // $setUnion: 多个数组的并集 (自动去重)
      allTags: { $setUnion: ["$tags", "$interests", "$skills"] },

      // $setIntersection: 多个数组的交集
      commonTags: { $setIntersection: ["$tags", "$recommendedTags"] },

      // $setDifference: 差集 (第一个数组中有但第二个中没有的元素)
      exclusiveTags: { $setDifference: ["$tags", "$commonTags"] },

      // $setIsSubset: 判断第一个数组是否为第二个数组的子集 (返回 bool)
      isSubset: { $setIsSubset: ["$requiredSkills", "$userSkills"] },

      // $in: 判断值是否存在于数组中 (返回 bool)
      // 注意: 聚合表达式中的 $in 与查询操作符 $in 语法不同
      hasVipTag: { $in: ["vip", "$tags"] }
    }
  }
])
```

---

### B.6 独立计数 Stage: `$count`

```javascript
// $count 是独立的 Pipeline Stage (不是 $group 中的累加器), 直接输出 { <fieldName>: <number> }
// 等价于 SQL: SELECT COUNT(*) AS total FROM ...
db.orders.aggregate([
  { $match: { status: "completed", amount: { $gte: 1000 } } },
  { $count: "highValueOrderCount" }
  // 输出: { highValueOrderCount: 1234 }
])
```

---

### B.7 文档变换 Stage: `$addFields` / `$set` / `$unset`

```javascript
// $addFields 与 $set 完全等价, $set 是 MongoDB 4.2+ 引入的别名 (更语义化)
db.products.aggregate([
  {
    // $addFields / $set: 添加新字段或覆盖已有字段 (不影响其他未提及字段)
    $set: {
      profitMargin: {
        $divide: [
          { $subtract: ["$sellingPrice", "$costPrice"] },
          "$sellingPrice"
        ]
      },
      updatedLabel: "recalculated"
    }
  },
  {
    // $unset: 移除指定字段, 支持字符串或字符串数组
    $unset: ["costPrice", "internalCode", "tempField"]
  }
])
```

---

### B.8 根文档替换 Stage: `$replaceRoot` / `$replaceWith`

```javascript
// 场景: 将嵌套子文档提升为根文档
// $replaceWith 是 MongoDB 4.2+ 引入的 $replaceRoot 简写语法

db.orders.aggregate([
  { $unwind: "$items" },
  // $replaceWith: 将 items 子文档提升为当前管道文档的根
  // 等价于: $replaceRoot: { newRoot: "$items" }
  { $replaceWith: "$items" }
])

// $mergeObjects 与 $replaceRoot 组合: 提升子文档同时保留部分父级字段
db.orders.aggregate([
  {
    $replaceRoot: {
      newRoot: {
        $mergeObjects: [
          "$shippingAddress",           // 将 shippingAddress 子文档展开到根
          { orderId: "$_id", amount: "$amount" }  // 保留父级字段
        ]
      }
    }
  }
])
```

---

### B.9 随机采样 Stage: `$sample`

```javascript
// $sample: 从集合中随机采样指定数量的文档
// 当 size <= 集合总数的 5% 且集合数量 > 100 时, 使用伪随机游标算法 (高性能)
// 否则退化为全集合扫描后随机选取
db.products.aggregate([
  { $match: { category: "electronics" } },
  { $sample: { size: 10 } }  // 随机返回 10 条文档
])
```

---

### B.10 窗口函数 Stage: `$setWindowFields` (MongoDB 5.0+)

```javascript
// $setWindowFields: 在不折叠文档数量的前提下, 对文档集合执行窗口计算
// 等价于 SQL 中的 OVER (PARTITION BY ... ORDER BY ...)
db.orders.aggregate([
  {
    $setWindowFields: {
      partitionBy: "$region",         // 分区字段, 等价于 PARTITION BY
      sortBy: { createdAt: 1 },       // 窗口内排序
      output: {
        // 累计销售额 (递增窗口: 从分区起点到当前行)
        cumulativeRevenue: {
          $sum: "$amount",
          window: { documents: ["unbounded", "current"] }
        },
        // 3 条滑动窗口移动平均
        movingAvg3: {
          $avg: "$amount",
          window: { documents: [-2, 0] }  // 当前行及前 2 行
        },
        // 组内排名
        rankInRegion: {
          $rank: {}
        },
        // 行号
        rowNumber: {
          $documentNumber: {}
        },
        // 与分区内前一行的差值
        prevAmount: {
          $shift: { output: "$amount", by: -1, default: null }
        }
      }
    }
  }
])
```

---

### B.11 `$lookup` 多级嵌套关联综合示例

```javascript
// 场景: 三表关联 orders -> customers -> addresses
// 通过子管道内嵌套 $lookup 实现多层关联
db.orders.aggregate([
  { $match: { status: "completed" } },
  {
    $lookup: {
      from: "customers",
      let: { cid: "$customerId" },
      pipeline: [
        { $match: { $expr: { $eq: ["$_id", "$$cid"] } } },
        // 子管道内再次嵌套 $lookup 关联 addresses 集合
        {
          $lookup: {
            from: "addresses",
            localField: "defaultAddressId",
            foreignField: "_id",
            as: "defaultAddress"
          }
        },
        {
          $project: {
            name: 1,
            email: 1,
            defaultAddress: { $arrayElemAt: ["$defaultAddress", 0] }
          }
        }
      ],
      as: "customer"
    }
  },
  {
    $addFields: {
      customer: { $arrayElemAt: ["$customer", 0] }
    }
  }
])
```
