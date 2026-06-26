# 第九章: 常用内置对象

> **生活类比**: 如果说 JavaScript 是一座城市, 那么内置对象就是这座城市预先建好的"工具仓库" —— 你不需要从零打造锤子和扳手, 直接取用即可。本章将带你逐一打开这些工具箱。

---

## 目录

1. [String: 字符串的内置魔法](#1-String: 字符串的内置魔法)
2. [Array: 作为内置对象的深度探索](#2-Array: 作为内置对象的深度探索)
3. [JSON: 数据交换的通用语言](#3-JSON: 数据交换的通用语言)
4. [Date: 时间的维度](#4-Date: 时间的维度)
5. [RegExp: 文本处理的瑞士军刀](#5-RegExp: 文本处理的瑞士军刀)
6. [URL 与 URLSearchParams: 导航与参数解析](#6-URL 与 URLSearchParams: 导航与参数解析)
7. [Math 与数字工具的补完](#7-Math 与数字工具的补完)
8. [附录: 内置对象常用 API 速查表](#8-附录: 内置对象常用 API 速查表)

---

## 1. String: 字符串的内置魔法

### 1.1 包装对象原理

字符串是基本类型 (primitive), 本质上不是对象, 理论上不应该拥有方法。但当你写下 `"hello".toUpperCase()` 时, JavaScript 引擎会在幕后执行以下三步:

1. **临时装箱 (Boxing)**: 引擎自动将基本类型 `"hello"` 包裹成 `new String("hello")` 这一临时包装对象。
2. **方法调用**: 在该临时对象上调用 `.toUpperCase()` 方法。
3. **拆箱销毁 (Unboxing)**: 调用结束后, 临时对象被立即销毁, 返回结果。

这一机制让基本类型在保持轻量的同时, 享有完整的对象方法生态。

`Note`: *永远不要手动使用 `new String()` 创建字符串, 这会产生一个对象类型而非基本类型, 在 `===` 比较时会引发难以察觉的 bug。*

---

### 1.2 核心方法实战

**场景 1: 处理用户输入 —— `trim()` + `slice()` + `padStart()`**

```javascript
// 场景: 处理用户填写的订单编号, 去除空白、截取有效位、补全格式
const rawInput = "  A7892  ";         // 用户原始输入, 含前后空格

const trimmed = rawInput.trim();      // "A7892" — 清除首尾所有空白字符
const code = trimmed.slice(1);        // "7892"  — 从索引 1 开始截取到末尾, 去掉字母前缀
const padded = code.padStart(8, "0"); // "00007892" — 在左侧补 "0" 直到总长度为 8 位

console.log(padded); // 输出: "00007892"
```

**场景 2: 敏感信息脱敏 —— `replace()`**

```javascript
// 场景: 将手机号中间四位替换为星号, 用于页面展示
const phone = "13812345678";          // 原始手机号字符串

// replace() 的第一个参数可以是正则表达式
// /(\d{3})\d{4}(\d{4})/ 将手机号分为三组: 前3位、中间4位、后4位
const masked = phone.replace(/(\d{3})\d{4}(\d{4})/, "$1****$2");
// "$1" 和 "$2" 是捕获组的反向引用, 分别对应正则中的第一、第二个括号
// 结果: "138****5678"

console.log(masked); // 输出: "138****5678"
```

**场景 3: CSV 数据解析 —— `split()`**

```javascript
// 场景: 解析一行 CSV 格式的数据
const csvRow = "张三,28,北京,工程师";     // 一行以逗号分隔的原始 CSV 数据

const fields = csvRow.split(",");           // 以 "," 为分隔符, 返回字符串数组
// fields[0] => "张三"
// fields[1] => "28"
// fields[2] => "北京"
// fields[3] => "工程师"

const [name, age, city, job] = fields;      // 使用解构赋值, 将数组元素映射到具名变量
console.log(`${name} 是来自 ${city} 的 ${job}`); // 输出: "张三 是来自 北京 的 工程师"
```

---

### 1.3 搜索与校验: `includes()` / `startsWith()` / `endsWith()`

```javascript
// 场景: 校验文件名是否合法
const filename = "report_2025_final.pdf";   // 待校验的文件名

// includes(): 检查是否包含子字符串, 返回 boolean
const hasFinal = filename.includes("final"); // true — 包含关键字 "final"

// startsWith(): 检查是否以指定字符串开头
const isReport = filename.startsWith("report"); // true — 以 "report" 开头

// endsWith(): 检查是否以指定字符串结尾
const isPDF = filename.endsWith(".pdf");     // true — 是 PDF 格式

if (isReport && isPDF) {
  console.log("文件合法, 允许上传。");
}
// 输出: "文件合法, 允许上传。"
```

`Note`: *上述三个方法均区分大小写。如需忽略大小写, 请先调用 `.toLowerCase()` 统一转换后再比较。*

---

## 2. Array: 作为内置对象的深度探索

### 2.1 静态方法: `Array.from()` 与 `Array.isArray()`

**场景 1: 将类数组对象转换为真数组 —— `Array.from()`**

```javascript
// 场景: DOM 查询返回的是 NodeList (类数组), 无法直接使用 .map() 等数组方法
// 这里用字符串模拟类数组的转换逻辑
const str = "hello";                        // 字符串本身是可迭代对象 (iterable)

const chars = Array.from(str);              // 将字符串的每个字符拆分为独立元素
// chars => ["h", "e", "l", "l", "o"]

// Array.from() 的第二个参数是一个映射函数, 相当于转换后立刻 .map()
const upperChars = Array.from(str, (char) => char.toUpperCase());
// 每个字符在转入数组的同时被转为大写
// upperChars => ["H", "E", "L", "L", "O"]

console.log(upperChars.join("")); // 输出: "HELLO"
```

**场景 2: 安全的类型判断 —— `Array.isArray()`**

```javascript
// 场景: 编写一个函数, 接受"单个标签"或"标签数组", 统一处理
function normalizeTags(input) {
  // typeof [] 返回 "object", 所以 typeof 无法区分数组和普通对象
  // Array.isArray() 是唯一可靠的数组判断方式
  if (Array.isArray(input)) {
    return input;                   // 已经是数组, 直接返回
  }
  return [input];                   // 是单个值, 包裹成数组再返回
}

console.log(normalizeTags("JavaScript"));        // 输出: ["JavaScript"]
console.log(normalizeTags(["JS", "TS", "CSS"])); // 输出: ["JS", "TS", "CSS"]
```

---

### 2.2 高级转换: `join()` 与字符串逆序

**场景: 利用 `split()` + `reverse()` + `join()` 实现字符串逆序**

```javascript
// 场景: 验证一个字符串是否是回文 (正反读相同)
const word = "racecar";                     // 待检测的原始字符串

// 第一步: split("") 将字符串拆解为单字符数组
const charArray = word.split("");           // ["r", "a", "c", "e", "c", "a", "r"]

// 第二步: reverse() 将数组元素原地反转 (注意: 该方法会修改原数组)
const reversed = [...charArray].reverse();  // 用展开运算符创建副本, 避免修改 charArray
// reversed => ["r", "a", "c", "e", "c", "a", "r"]

// 第三步: join("") 将数组用空字符串拼接回字符串
const reversedWord = reversed.join("");     // "racecar"

const isPalindrome = word === reversedWord; // true — 正反相同, 是回文
console.log(`"${word}" 是回文: ${isPalindrome}`); // 输出: "racecar" 是回文: true
```

`Note`: *`Array.prototype.reverse()` 是原地变更 (mutating) 方法, 它会直接修改原数组。ES2023 引入了 `.toReversed()` 作为其纯函数 (non-mutating) 替代版本, 不修改原数组并返回新数组。*

---

## 3. JSON: 数据交换的通用语言

JSON (JavaScript Object Notation) 是当今互联网最主流的数据交换格式。可以把它理解为一种"通用翻译协议" —— 不论前端、后端还是移动端, 都能读懂它。

### 3.1 基础转换: `stringify()` 与 `parse()`

```javascript
// 场景: 模拟将前端用户数据发送到服务器, 再从服务器响应中还原数据的完整链路

// --- 发送方向: 对象 -> JSON 字符串 ---
const user = {
  id: 1,
  name: "李雷",
  roles: ["editor", "viewer"],  // 嵌套数组
};

const jsonString = JSON.stringify(user);
// jsonString 的值是一个纯文本字符串, 可安全地通过网络传输
// => '{"id":1,"name":"李雷","roles":["editor","viewer"]}'

console.log(typeof jsonString); // 输出: "string"

// --- 接收方向: JSON 字符串 -> 对象 ---
const received = '{"id":1,"name":"李雷","roles":["editor","viewer"]}'; // 模拟服务器返回的字符串

const parsedUser = JSON.parse(received);  // 将 JSON 字符串解析还原为 JS 对象
// parsedUser 现在是一个真正的 JS 对象, 可以访问其属性

console.log(parsedUser.name);             // 输出: "李雷"
console.log(parsedUser.roles[0]);         // 输出: "editor"
```

---

### 3.2 进阶技巧: 格式化美化输出

`JSON.stringify()` 接受三个参数: `(value, replacer, space)`。

```javascript
const config = {
  server: "api.example.com",
  port: 443,
  features: {
    darkMode: true,
    language: "zh-CN",
  },
};

// 第二个参数 replacer: null 表示序列化所有字段
// 第三个参数 space: 传入数字 2, 表示使用 2 个空格进行缩进
const prettyJson = JSON.stringify(config, null, 2);

console.log(prettyJson);
// 输出:
// {
//   "server": "api.example.com",
//   "port": 443,
//   "features": {
//     "darkMode": true,
//     "language": "zh-CN"
//   }
// }
```

---

### 3.3 ⚠️ 避坑指南: JSON 的四大盲区

JSON 是一种**语言无关**的数据格式, 它只能表示有限的数据类型。以下内容在序列化时会**静默丢失或变形**, 这是初学者最常踩的坑:

```javascript
const trap = {
  name: "测试对象",
  fn: () => "我是函数",           // 函数 — JSON 中不存在函数的概念
  undef: undefined,              // undefined — JSON 中没有 undefined 类型
  sym: Symbol("唯一标识"),        // Symbol — JSON 中不支持 Symbol
  now: new Date("2025-01-01"),   // Date 对象 — 会被转为 ISO 字符串, 类型信息丢失
};

const result = JSON.stringify(trap);
// 序列化后的结果:
// '{"name":"测试对象","now":"2025-01-01T00:00:00.000Z"}'
// 注意: fn、undef、sym 这三个键值对完全消失了!
// Date 对象变成了字符串, parse() 还原后它仍然是字符串, 而不是 Date 对象。

console.log(result);
```

**JSON 类型支持速查:**

| JS 类型        | JSON 支持 | 序列化结果                     |
| -------------- | --------- | ------------------------------ |
| `string`       | ✅        | 保持为字符串                   |
| `number`       | ✅        | 保持为数字 (NaN/Infinity → null) |
| `boolean`      | ✅        | 保持为 true / false            |
| `null`         | ✅        | 保持为 null                    |
| `object` / `array` | ✅   | 递归序列化                     |
| `function`     | ❌        | 键值对被整体忽略               |
| `undefined`    | ❌        | 键值对被整体忽略               |
| `Symbol`       | ❌        | 键值对被整体忽略               |
| `Date`         | ⚠️        | 转为 ISO 8601 字符串, 类型丢失 |
| `BigInt`       | ❌        | 抛出 `TypeError`               |

`Note`: *JSON 序列化**不等于**深拷贝。`JSON.stringify` + `JSON.parse` 的组合虽然常被用作深拷贝的"快捷方式", 但正是由于上表中的限制, 包含函数、Date、undefined 的对象使用此方式深拷贝会导致数据损坏。结构化克隆 (structuredClone) 是现代 JS 推荐的深拷贝方案。*

---

## 4. Date: 时间的维度

### 4.1 创建与获取

```javascript
// 获取当前时刻的 Date 对象
const now = new Date();             // 以当前系统时间创建 Date 实例

// 获取各时间分量
const year  = now.getFullYear();    // 完整的四位年份, 例如: 2025
const month = now.getMonth();       // ⚠️ 月份从 0 开始: 0=1月, 1=2月, ..., 11=12月
const day   = now.getDate();        // 月中的第几天: 1-31
const hour  = now.getHours();       // 小时: 0-23
const min   = now.getMinutes();     // 分钟: 0-59
const weekday = now.getDay();       // 星期: 0=周日, 1=周一, ..., 6=周六

// 月份转换: +1 才是人类习惯的月份数
console.log(`今天是 ${year} 年 ${month + 1} 月 ${day} 日, 星期${"日一二三四五六"[weekday]}`);
// 示例输出: "今天是 2025 年 5 月 9 日, 星期五"

// 获取时间戳 (距 1970-01-01 00:00:00 UTC 的毫秒数)
const timestamp = Date.now();       // 静态方法, 不需要创建实例, 性能更优
console.log(timestamp);            // 例如: 1746748800000
```

`Note`: *月份从 `0` 开始是 JavaScript 继承自 Java 早期设计的历史遗留问题。这是一个公认的设计缺陷, 请务必牢记, 在创建和展示日期时都要进行 `+1` / `-1` 的转换。*

---

### 4.2 格式化实战: `Intl.DateTimeFormat`

现代 JavaScript 提供了 `Intl` 国际化 API, 是处理本地化日期格式的**官方标准方案**, 远比手动拼接字符串更健壮。

```javascript
const eventDate = new Date("2025-10-01T09:00:00"); // 创建一个指定日期的 Date 对象

// --- 方式一: 使用 Intl.DateTimeFormat (推荐, 功能最强) ---
const formatter = new Intl.DateTimeFormat("zh-CN", {
  year:    "numeric",  // 显示完整年份: "2025年"
  month:   "long",     // 显示完整月份名称: "十月"
  day:     "numeric",  // 显示天数: "1日"
  weekday: "long",     // 显示星期: "星期三"
});

console.log(formatter.format(eventDate));
// 输出 (结果因运行环境略有差异): "2025年10月1日星期三"

// --- 方式二: 使用 toLocaleDateString (更简洁的快捷方式) ---
const simpleFormat = eventDate.toLocaleDateString("zh-CN", {
  year: "numeric",
  month: "2-digit",   // 两位数月份: "10"
  day:  "2-digit",    // 两位数日期: "01"
});

console.log(simpleFormat); // 输出: "2025/10/01"
```

---

### 4.3 时间计算: 两日期之间的天数差

```javascript
// 场景: 计算距离某个截止日期还剩多少天
const today    = new Date("2025-05-09"); // 今天的日期
const deadline = new Date("2025-06-01"); // 项目截止日期

// Date 对象参与减法运算时, 会自动转为时间戳 (毫秒数) 再计算
const diffMs   = deadline - today;       // 两个时间戳的毫秒差值

const msPerDay = 1000 * 60 * 60 * 24;  // 1天的毫秒数: 1000ms * 60s * 60min * 24h
const diffDays = Math.ceil(diffMs / msPerDay); // 除以每天毫秒数, 向上取整得到天数

console.log(`距离截止日期还有 ${diffDays} 天`); // 输出: "距离截止日期还有 23 天"
```

`Note`: *直接用 `new Date("YYYY-MM-DD")` 构造日期时, JS 会将其解析为 **UTC 00:00:00**。而 `new Date("YYYY-MM-DDT00:00:00")` 则会解析为本地时区的零点。这一差异在不同时区的服务器和用户之间会导致"日期相差一天"的经典 bug。*

---

## 5. RegExp: 文本处理的瑞士军刀

正则表达式是一套专门用于**匹配字符串模式**的迷你语言。如果说字符串方法是普通剪刀, 那正则就是激光切割机。

### 5.1 语法基础: 两种创建方式

```javascript
// --- 方式一: 字面量语法 (推荐) ---
// 模式写在两个斜杠 / 之间, 语法简洁, 性能略优 (在引擎启动时编译)
const emailRegex = /^[\w.-]+@[\w.-]+\.[a-zA-Z]{2,}$/;
// ^ 匹配字符串开头, $ 匹配字符串结尾, 确保整行都被匹配

// --- 方式二: 构造函数语法 (动态场景使用) ---
// 当匹配模式需要在运行时动态构建时 (如来自用户输入), 必须用构造函数
const keyword = "JavaScript";      // 假设这是用户输入的搜索关键词
const searchRegex = new RegExp(keyword, "gi"); // "g" 全局匹配, "i" 忽略大小写
// 等价于字面量: /JavaScript/gi
```

---

### 5.2 核心方法: `test()` 与 `exec()`

```javascript
// --- test(): 验证格式, 返回 true / false ---
// 场景: 校验手机号格式
const phoneRegex = /^1[3-9]\d{9}$/; // 以 1 开头, 第二位 3-9, 后跟 9 位数字, 共 11 位

console.log(phoneRegex.test("13812345678")); // true  — 合法手机号
console.log(phoneRegex.test("12345678901")); // false — 第二位是 2, 不合法
console.log(phoneRegex.test("1381234567a")); // false — 含有字母, 不合法

// --- exec(): 捕获匹配内容, 返回详细结果数组或 null ---
// 场景: 从日志字符串中提取日期信息
const logLine = "ERROR [2025-05-09 14:30:00] 数据库连接超时";
const dateRegex = /(\d{4})-(\d{2})-(\d{2})/; // 三个捕获组分别对应: 年、月、日

const match = dateRegex.exec(logLine);
// match[0] => "2025-05-09"  — 完整的匹配结果
// match[1] => "2025"        — 第一个捕获组: 年份
// match[2] => "05"          — 第二个捕获组: 月份
// match[3] => "09"          — 第三个捕获组: 日期

if (match) {
  const [, year, month, day] = match; // 解构时用逗号跳过 match[0]
  console.log(`日志日期: ${year}/${month}/${day}`); // 输出: "日志日期: 2025/05/09"
}
```

---

### 5.3 字符串联动: `match()` 与批量 `replace()`

```javascript
// 场景 1: 提取文章中所有 #标签
const post = "今天学习了 #JavaScript 和 #正则表达式, 感觉 #前端 太有趣了!";
const tagRegex = /#[\w\u4e00-\u9fa5]+/g; // \u4e00-\u9fa5 是汉字的 Unicode 范围

// match() 配合全局标志 g, 返回所有匹配项组成的数组
const tags = post.match(tagRegex);
// tags => ["#JavaScript", "#正则表达式", "#前端"]

console.log(tags); // 输出: ["#JavaScript", "#正则表达式", "#前端"]

// 场景 2: 批量替换 —— 将 Markdown 加粗语法转为 HTML 标签
const markdown = "这是 **重要** 的内容, 请 **务必** 阅读。";
const boldRegex = /\*\*(.+?)\*\*/g;
// \*\* 匹配字面量星号 (需转义)
// (.+?) 是懒惰模式捕获组 —— 尽可能少地匹配字符, 防止贪婪吞噬整行内容
// g 标志确保替换所有匹配项, 而不是只替换第一个

const html = markdown.replace(boldRegex, "<strong>$1</strong>");
// "$1" 引用捕获组的内容, 即两个 ** 之间的文字

console.log(html);
// 输出: "这是 <strong>重要</strong> 的内容, 请 <strong>务必</strong> 阅读。"
```

`Note`: *`.+` 是贪婪模式 (greedy), 会尽可能多地匹配字符; `.+?` 是懒惰模式 (lazy), 会尽可能少地匹配。在处理成对标记 (如 `**...**`) 时, **务必使用懒惰模式**, 否则正则会从第一个 `**` 直接匹配到最后一个 `**`, 将中间所有内容全部吞掉。*

---

## 6. URL 与 URLSearchParams: 导航与参数解析

### 6.1 解析 URL 结构: `new URL()`

```javascript
// 场景: 解析一个完整的 API 请求地址
const apiUrl = new URL("https://api.example.com:8080/v2/users?page=2&limit=10#results");

// URL 对象自动将地址解析为结构化的各个属性
console.log(apiUrl.protocol); // "https:"   — 协议
console.log(apiUrl.hostname); // "api.example.com" — 不含端口的主机名
console.log(apiUrl.port);     // "8080"     — 端口号 (字符串类型)
console.log(apiUrl.host);     // "api.example.com:8080" — 含端口的完整主机
console.log(apiUrl.pathname); // "/v2/users" — 路径部分
console.log(apiUrl.search);   // "?page=2&limit=10" — 完整查询字符串 (含 ?)
console.log(apiUrl.hash);     // "#results" — 锚点片段
```

---

### 6.2 参数操纵: `URLSearchParams`

告别手动拼接 `?key1=val1&key2=val2` 这种繁琐且容易出错的方式。

```javascript
// 场景: 动态构建和修改一个搜索请求的 URL 参数
const baseUrl = "https://search.example.com/results";

// 创建 URLSearchParams 实例来管理查询参数
const params = new URLSearchParams({
  q:    "JavaScript 教程",    // 搜索关键词 (特殊字符会被自动 URL 编码)
  page: "1",                 // 当前页码
  sort: "relevance",         // 排序方式
});

// --- 增: 添加新参数 ---
params.append("lang", "zh-CN"); // 追加语言参数

// --- 改: 修改已有参数 ---
params.set("page", "3");        // 将 page 从 "1" 修改为 "3"

// --- 删: 移除参数 ---
params.delete("sort");          // 删除排序参数

// --- 查: 读取参数值 ---
const currentPage = params.get("page");   // "3"
const hasLang     = params.has("lang");   // true
console.log(`当前页码: ${currentPage}, 有语言参数: ${hasLang}`);

// 将参数序列化并拼接到 URL 上
const finalUrl = `${baseUrl}?${params.toString()}`;
console.log(finalUrl);
// 输出: "https://search.example.com/results?q=JavaScript+%E6%95%99%E7%A8%8B&page=3&lang=zh-CN"
// 注意: 中文和特殊字符已被自动 URL 编码, 无需手动处理

// --- 遍历所有参数 ---
for (const [key, value] of params) {
  console.log(`${key}: ${value}`);
}
// 输出:
// q: JavaScript 教程
// page: 3
// lang: zh-CN
```

`Note`: *永远不要用字符串拼接来构建 URL 参数, 这会带来 XSS 安全风险和编码错误。`URLSearchParams` 会自动处理 URL 编码 (encodeURIComponent), 这是安全且正确的做法。*

---

## 7. Math 与数字工具的补完

### 7.1 随机数: `Math.random()` 的万能公式

```javascript
// 生成 [min, max) 区间内的随机整数的标准公式
function randomInt(min, max) {
  // Math.random() 生成 [0, 1) 的随机浮点数
  // 乘以区间长度 (max - min) 后, 范围扩展为 [0, max-min)
  // 加上 min 后, 范围平移为 [min, max)
  // Math.floor() 向下取整, 得到随机整数
  return Math.floor(Math.random() * (max - min)) + min;
}

// 场景: 模拟掷骰子 (1 到 6)
const diceRoll = randomInt(1, 7); // 注意: max 要传 7, 因为公式是左闭右开区间 [1, 7)
console.log(`骰子点数: ${diceRoll}`); // 输出: 1 到 6 之间的随机整数

// 场景: 从数组中随机抽取一个元素
const prizes = ["一等奖", "二等奖", "三等奖", "谢谢参与"];
const winner = prizes[randomInt(0, prizes.length)]; // [0, prizes.length) 覆盖所有索引
console.log(`抽奖结果: ${winner}`);
```

---

### 7.2 浮点精度: `toFixed()` 与金融场景

```javascript
// 经典的 JS 浮点数精度问题
console.log(0.1 + 0.2); // 输出: 0.30000000000000004 (不是 0.3!)
// 原因: IEEE 754 双精度浮点数无法精确表示 0.1 和 0.2 的二进制形式

// --- 解决方案: toFixed() 用于格式化展示 ---
const price     = 19.99;           // 商品单价
const quantity  = 3;               // 购买数量
const rawTotal  = price * quantity; // 59.97 (此处恰好精确, 但不能依赖)
const total     = rawTotal.toFixed(2); // toFixed(2) 保留两位小数, 返回字符串 "59.97"

console.log(`应付金额: ¥${total}`); // 输出: "应付金额: ¥59.97"

// --- 场景: 计算含税价格并展示 ---
const taxRate   = 0.13;            // 13% 增值税率
const preTax    = 100;             // 税前金额
const withTax   = (preTax * (1 + taxRate)).toFixed(2); // 计算含税金额, 保留两位小数
console.log(`含税价格: ¥${withTax}`); // 输出: "含税价格: ¥113.00"
```

`Note`: *`toFixed()` 返回的是**字符串**, 而不是数字。在需要继续参与数学运算时, 必须用 `Number()` 或 `parseFloat()` 将其转回数字。对于真正的金融计算 (如银行系统), 建议使用专门的定点数库 (如 `decimal.js`) 来避免精度累积误差。*

---

## 8. 附录: 内置对象常用 API 速查表

### String 常用方法

| 方法                       | 核心功能                         | 返回值类型  |
| -------------------------- | -------------------------------- | ----------- |
| `slice(start, end?)`       | 提取子字符串 (支持负索引)        | `string`    |
| `replace(pattern, rep)`    | 替换第一个 (或全部) 匹配项       | `string`    |
| `replaceAll(str, rep)`     | 替换所有匹配的子字符串           | `string`    |
| `split(sep)`               | 按分隔符拆分为数组               | `string[]`  |
| `trim()`                   | 清除首尾空白字符                 | `string`    |
| `padStart(len, fill?)`     | 从左侧填充到指定长度             | `string`    |
| `padEnd(len, fill?)`       | 从右侧填充到指定长度             | `string`    |
| `includes(str)`            | 是否包含子字符串                 | `boolean`   |
| `startsWith(str)`          | 是否以指定字符串开头             | `boolean`   |
| `endsWith(str)`            | 是否以指定字符串结尾             | `boolean`   |
| `indexOf(str)`             | 返回首次出现的索引, 未找到返回 -1 | `number`    |
| `toUpperCase()`            | 转为大写                         | `string`    |
| `toLowerCase()`            | 转为小写                         | `string`    |
| `at(index)`                | 按索引取字符 (支持负索引)        | `string`    |

---

### Array 常用方法

| 方法                     | 核心功能                              | 返回值类型      | 是否修改原数组 |
| ------------------------ | ------------------------------------- | --------------- | -------------- |
| `Array.from(iterable)`   | 将可迭代对象/类数组转换为数组         | `Array`         | -              |
| `Array.isArray(val)`     | 判断值是否为数组                      | `boolean`       | -              |
| `push(...items)`         | 向末尾添加元素                        | `number` (新长度) | ✅ 是          |
| `pop()`                  | 移除并返回末尾元素                    | 元素值          | ✅ 是          |
| `map(fn)`                | 每个元素映射为新值, 返回新数组        | `Array`         | ❌ 否          |
| `filter(fn)`             | 过滤出符合条件的元素, 返回新数组      | `Array`         | ❌ 否          |
| `reduce(fn, init)`       | 将数组累积为单个值                    | 任意类型        | ❌ 否          |
| `find(fn)`               | 返回第一个符合条件的元素              | 元素值 / `undefined` | ❌ 否    |
| `some(fn)`               | 是否有至少一个元素满足条件            | `boolean`       | ❌ 否          |
| `every(fn)`              | 是否所有元素都满足条件                | `boolean`       | ❌ 否          |
| `join(sep?)`             | 将数组元素拼接为字符串                | `string`        | ❌ 否          |
| `reverse()`              | 原地反转数组                          | `Array` (原数组) | ✅ 是         |
| `toReversed()`           | 返回反转后的新数组 (ES2023)           | `Array`         | ❌ 否          |
| `flat(depth?)`           | 将嵌套数组展平                        | `Array`         | ❌ 否          |
| `includes(val)`          | 是否包含某个值                        | `boolean`       | ❌ 否          |

---

### JSON 常用方法

| 方法                              | 核心功能                           | 返回值类型 |
| --------------------------------- | ---------------------------------- | ---------- |
| `JSON.stringify(val, rep, space)` | 将 JS 值序列化为 JSON 字符串       | `string`   |
| `JSON.parse(str, reviver?)`       | 将 JSON 字符串反序列化为 JS 值     | 任意类型   |

---

### Date 常用方法

| 方法                    | 核心功能                                  | 返回值类型 |
| ----------------------- | ----------------------------------------- | ---------- |
| `Date.now()`            | 获取当前 Unix 时间戳 (毫秒)              | `number`   |
| `new Date()`            | 创建当前时间的 Date 实例                  | `Date`     |
| `getFullYear()`         | 获取四位年份                              | `number`   |
| `getMonth()`            | 获取月份 (0-11, ⚠️ 需 +1 才是正常月份)  | `number`   |
| `getDate()`             | 获取月份中的天数 (1-31)                   | `number`   |
| `getDay()`              | 获取星期 (0=周日, 1=周一 ... 6=周六)    | `number`   |
| `getTime()`             | 获取时间戳 (毫秒)                         | `number`   |
| `toLocaleDateString()`  | 根据本地化规则格式化日期字符串            | `string`   |
| `toISOString()`         | 返回 ISO 8601 格式的 UTC 时间字符串       | `string`   |

---

### RegExp 常用方法

| 方法 / 标志              | 核心功能                                        | 返回值类型          |
| ------------------------ | ----------------------------------------------- | ------------------- |
| `regex.test(str)`        | 测试字符串是否匹配, 返回布尔值                  | `boolean`           |
| `regex.exec(str)`        | 执行匹配并返回详细结果数组 (含捕获组)           | `Array` / `null`    |
| `str.match(regex)`       | 返回匹配结果 (全局模式 `g` 返回所有匹配的数组) | `Array` / `null`    |
| `str.replace(regex, rep)` | 替换匹配的内容 (全局模式 `g` 替换所有)         | `string`            |
| `str.matchAll(regex)`    | 返回所有匹配的迭代器 (含捕获组, 需 `g` 标志)   | `Iterator`          |
| 标志 `g`                 | 全局匹配 (不止找第一个)                         | -                   |
| 标志 `i`                 | 忽略大小写                                      | -                   |
| 标志 `m`                 | 多行模式 (`^`/`$` 匹配每行的首尾)              | -                   |

---

### URL 常用属性与方法

| 属性 / 方法                       | 核心功能                               | 返回值类型 |
| --------------------------------- | -------------------------------------- | ---------- |
| `new URL(str)`                    | 解析 URL 字符串为结构化对象            | `URL`      |
| `url.protocol`                    | 协议 (如 `"https:"`)                  | `string`   |
| `url.hostname`                    | 主机名 (不含端口)                      | `string`   |
| `url.pathname`                    | 路径部分                               | `string`   |
| `url.search`                      | 完整查询字符串 (含 `?`)               | `string`   |
| `url.searchParams`                | 返回对应的 `URLSearchParams` 实例      | `URLSearchParams` |
| `params.get(key)`                 | 获取指定参数的值                       | `string` / `null` |
| `params.set(key, val)`            | 设置或更新参数                         | `void`     |
| `params.append(key, val)`         | 追加参数 (允许同名参数共存)            | `void`     |
| `params.delete(key)`              | 删除指定参数                           | `void`     |
| `params.has(key)`                 | 检查参数是否存在                       | `boolean`  |
| `params.toString()`               | 序列化为 URL 编码的查询字符串          | `string`   |
