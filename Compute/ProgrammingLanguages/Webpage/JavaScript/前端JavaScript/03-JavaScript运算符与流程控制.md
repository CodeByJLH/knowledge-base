# 第三章: 运算符与流程控制

> **《JavaScript 2025: 从零开始的现代指南》**
> ECMAScript 2025 (ES16) 标准 | 严格模式 (`"use strict"`) 全程生效

---

## 目录

1. [运算符: 程序的加工厂](#1-运算符-程序的加工厂)
   - 1.1 [算术运算符](#11-算术运算符)
   - 1.2 [赋值运算符](#12-赋值运算符)
   - 1.3 [比较运算符](#13-比较运算符)
   - 1.4 [逻辑运算符](#14-逻辑运算符)
   - 1.5 [空值合并运算符 `??`](#15-空值合并运算符-)
   - 1.6 [字符串拼接的进化](#16-字符串拼接的进化)
2. [位运算符: 触碰二进制底层](#2-位运算符-触碰二进制底层)
3. [常用运算函数: Math 与数字处理](#3-常用运算函数-math-与数字处理)
4. [流程控制: 程序的决策树](#4-流程控制-程序的决策树)
5. [循环结构: 重复的艺术](#5-循环结构-重复的艺术)
6. [代码风格与逻辑健壮性](#6-代码风格与逻辑健壮性)
7. [附录: 运算符优先级与权威查询](#7-附录-运算符优先级与权威查询)

---

## 1. 运算符: 程序的加工厂

运算符是程序对数据进行"加工"的核心工具。就像流水线上的各类机器, 不同的运算符承担不同的职责 —— 有的负责计算, 有的负责比较, 有的负责做出逻辑判断。

---

### 1.1 算术运算符

算术运算符处理数值计算, 是最直观的一类运算符。

| 运算符 | 名称 | 示例 | 结果 |
|--------|------|------|------|
| `+` | 加法 | `3 + 2` | `5` |
| `-` | 减法 | `3 - 2` | `1` |
| `*` | 乘法 | `3 * 2` | `6` |
| `/` | 除法 | `7 / 2` | `3.5` |
| `%` | 取余 (模运算) | `7 % 2` | `1` |
| `**` | 幂运算 | `2 ** 8` | `256` |
| `++` | 自增 | `x++` / `++x` | 见下文 |
| `--` | 自减 | `x--` / `--x` | 见下文 |

#### 基础四则运算

```javascript
// --- 基础四则运算 ---
const a = 10;    // 声明常量 a, 赋值 10
const b = 3;     // 声明常量 b, 赋值 3

// 加法: 返回两数之和
console.log(a + b);  // 输出: 13

// 减法: 返回两数之差
console.log(a - b);  // 输出: 7

// 乘法: 返回两数之积
console.log(a * b);  // 输出: 30

// 除法: JavaScript 除法始终返回浮点数结果, 不会截断
console.log(a / b);  // 输出: 3.3333333333333335 (IEEE 754 浮点精度)

// 取余 (%): 返回除法的余数, 常用于判断奇偶性
console.log(a % b);  // 输出: 1 (10 = 3*3 + 1, 余 1)

// 幂运算 (**): ES2016+ 语法, 等价于 Math.pow(2, 8)
console.log(2 ** 8); // 输出: 256 (2 的 8 次方)
```

#### 自增与自减: 前置 vs 后置

这是初学者最容易混淆的点。核心区别在于: **表达式的求值时机不同**。

```javascript
// --- 自增运算符: 前置 (++x) vs 后置 (x++) ---

// 后置自增 (x++): 先"使用"当前值参与表达式求值, 然后再自增
let count = 5;              // count 初始为 5
const postResult = count++; // postResult 先取到 count 的当前值 5, 然后 count 变为 6
console.log(postResult);    // 输出: 5 (拿到的是自增前的值)
console.log(count);         // 输出: 6 (count 本身已完成自增)

// 前置自增 (++x): 先自增, 然后"使用"新值参与表达式求值
let score = 5;              // score 初始为 5
const preResult = ++score;  // score 先变为 6, 然后 preResult 取到新值 6
console.log(preResult);     // 输出: 6 (拿到的是自增后的值)
console.log(score);         // 输出: 6

// --- 自减运算符: 同理 ---
let lives = 3;              // 游戏生命值
console.log(lives--);       // 输出: 3 (先使用, 后减), lives 此时变为 2
console.log(lives);         // 输出: 2
```

`Note`: *在独立语句中 (如 `i++` 单独一行), 前置和后置效果完全相同。只有在将自增表达式嵌入更大的表达式中时, 两者才有区别。为了代码清晰, 建议尽量将 `++`/`--` 单独作为语句使用。*

#### 浮点数精度陷阱

```javascript
// --- IEEE 754 浮点数精度问题 ---
// JavaScript 使用 64 位双精度浮点数 (Double-precision float)
// 某些十进制小数无法被二进制精确表示, 导致计算结果出现微小误差

const price = 0.1 + 0.2;
console.log(price);         // 输出: 0.30000000000000004 (非预期!)
console.log(price === 0.3); // 输出: false

// 正确做法 1: 使用 toFixed() 格式化显示 (返回字符串)
console.log((0.1 + 0.2).toFixed(2)); // 输出: "0.30"

// 正确做法 2: 转换为整数后再运算 (金融场景推荐, 单位: 分)
const priceInCents = (0.1 * 100) + (0.2 * 100); // 10 + 20 = 30 (整数运算无误差)
const priceInYuan = priceInCents / 100;           // 30 / 100 = 0.3
console.log(priceInYuan === 0.3);                 // 输出: true
```

---

### 1.2 赋值运算符

赋值运算符用于将值存入变量。除基础的 `=` 外, 复合赋值运算符将"运算"与"赋值"合二为一, 使代码更简洁。

#### 基础赋值与复合赋值

```javascript
// --- 基础赋值 ---
let x = 10; // 将值 10 赋给变量 x

// --- 算术复合赋值 ---
// 每行等号左侧是"操作后再赋值"的简写形式

x += 5;  // 等价于 x = x + 5, x 现在是 15
console.log(x); // 输出: 15

x -= 3;  // 等价于 x = x - 3, x 现在是 12
console.log(x); // 输出: 12

x *= 2;  // 等价于 x = x * 2, x 现在是 24
console.log(x); // 输出: 24

x /= 4;  // 等价于 x = x / 4, x 现在是 6
console.log(x); // 输出: 6

x %= 4;  // 等价于 x = x % 4, x 现在是 2 (6 % 4 = 2)
console.log(x); // 输出: 2

x **= 3; // 等价于 x = x ** 3, x 现在是 8 (2 的 3 次方)
console.log(x); // 输出: 8
```

#### 逻辑赋值运算符 (ES2021+)

这三个运算符是 ES2021 引入的现代语法糖, 结合了"逻辑判断"与"条件赋值"。

```javascript
// --- &&= (逻辑与赋值) ---
// 语义: "只有当左侧变量为真值 (truthy) 时, 才用右侧值覆盖它"
// 等价于: a && (a = value)
let isLoggedIn = true;
let userName = "Alice";
isLoggedIn &&= false; // isLoggedIn 为 true (truthy), 所以执行赋值, 变为 false
console.log(isLoggedIn); // 输出: false

let guestUser = null;
guestUser &&= "overwrite"; // guestUser 为 null (falsy), 条件不成立, 不执行赋值
console.log(guestUser);    // 输出: null (保持不变)
```

```javascript
// --- ||= (逻辑或赋值) ---
// 语义: "只有当左侧变量为假值 (falsy) 时, 才用右侧值赋给它"
// 等价于: a || (a = value)
// 经典用途: 为变量提供"兜底默认值"

let config = null; // 模拟未配置的场景
config ||= { theme: "dark", lang: "zh-CN" }; // config 为 null (falsy), 触发赋值
console.log(config); // 输出: { theme: "dark", lang: "zh-CN" }

let activeUser = "Bob"; // 已有值的场景
activeUser ||= "Anonymous"; // "Bob" 为 truthy, 不触发赋值
console.log(activeUser); // 输出: "Bob" (保持不变)

// ⚠️ 注意陷阱: ||= 对 0 和 "" 也视为 falsy, 会意外覆盖它们
let itemCount = 0;
itemCount ||= 10; // 0 是 falsy! 被意外覆盖为 10
console.log(itemCount); // 输出: 10 (可能并非预期行为)
```

```javascript
// --- ??= (空值合并赋值) ---
// 语义: "只有当左侧变量为 null 或 undefined 时, 才赋值"
// 这是比 ||= 更精确的"默认值"赋值方式, 不会误伤 0 和 ""

let pageCount = 0;     // 合法的零值
pageCount ??= 100;     // 0 不是 null/undefined, 所以不赋值
console.log(pageCount); // 输出: 0 (符合预期, 正确保留了零值!)

let description = null; // 真正缺失的值
description ??= "暂无描述"; // null 触发赋值
console.log(description); // 输出: "暂无描述"

let tag = undefined;    // 同样缺失
tag ??= "默认标签";      // undefined 触发赋值
console.log(tag);        // 输出: "默认标签"
```

`Note`: *`||=` vs `??=` 的选择原则 —— 当 `0`、`""` (空字符串)、`false` 是合法的有效值时, **必须使用 `??=`** 而非 `||=`, 否则会错误地将这些合法值替换掉。*

---

### 1.3 比较运算符

比较运算符用于判断两个值之间的关系, 始终返回布尔值 `true` 或 `false`。

#### 严格相等 vs 宽松相等: 2025 年的明确选择

```javascript
// --- 宽松相等 (==): JavaScript 会进行隐式类型转换, 规则复杂且反直觉 ---
// 以下全部为 true, 但逻辑上令人困惑:
console.log(0 == false);   // true  (false 被转换为数字 0)
console.log("" == false);  // true  ("" 被转换为 0, false 也被转换为 0)
console.log(null == undefined); // true  (特殊规则: 这两个互相宽松相等)
console.log("5" == 5);     // true  (字符串 "5" 被转换为数字 5)
console.log([] == false);  // true  ([] 先转为 "" 再转为 0)

// --- 严格相等 (===): 不进行类型转换, 类型和值必须同时相同 ---
// 以下全部为 false, 逻辑清晰:
console.log(0 === false);   // false (数字 !== 布尔值)
console.log("" === false);  // false (字符串 !== 布尔值)
console.log("5" === 5);     // false (字符串 !== 数字)
console.log(null === undefined); // false (两者类型不同)

// --- 在实际开发中, 始终使用 === 和 !== ---
const userAge = 18;
const minAge = 18;
if (userAge === minAge) {
  console.log("刚好达到最低年龄要求"); // 这行会执行
}
```

#### 为什么 2025 年应彻底告别 `==`?

`==` 的类型转换规则由 ECMAScript 规范中的"抽象相等比较算法"定义, 该算法包含十余条分支规则, 极难在阅读代码时即时推演。这会导致:

1. **可读性灾难**: 阅读代码的人需要记忆转换规则才能判断结果。
2. **Bug 温床**: 当变量类型因业务变化而改变时, `==` 可能静默地通过原本应该拦截的比较。
3. **团队协作风险**: 不同经验水平的开发者对 `==` 的理解可能不同。

**结论**: `===` 和 `!==` 行为可预测, 语义明确。在任何情况下, **以严格相等为默认选择**。

#### 大小比较运算符

```javascript
// --- 关系比较: <, >, <=, >= ---
const stock = 50;   // 库存数量
const minStock = 20; // 最低库存警戒线

console.log(stock > minStock);  // true  (50 大于 20)
console.log(stock < minStock);  // false (50 不小于 20)
console.log(stock >= 50);       // true  (50 大于等于 50)
console.log(stock <= 19);       // false (50 不小于等于 19)

// --- 字符串比较: 按 Unicode 码位逐字符比较 ---
console.log("apple" < "banana");  // true  ("a" 的 Unicode 码位 < "b")
console.log("Zebra" < "apple");   // true  (大写字母 Z (90) 的码位 < 小写 a (97))
```

`Note`: *`!===` 是无效语法。严格不等运算符是 `!==` (感叹号在前), 请注意区分。*

---

### 1.4 逻辑运算符

逻辑运算符是构建复杂判断条件的核心工具。深刻理解它们的**短路求值 (Short-circuit Evaluation)** 特性, 是写出高质量代码的关键。

#### 逻辑与 `&&` (AND)

```javascript
// --- 逻辑与 (&&): 全真则真, 遇假即停 ---
// 规则: 从左到右求值。一旦遇到"假值 (falsy)", 立即返回该假值, 不再继续求值。
//       如果所有值都为"真值 (truthy)", 则返回最后一个值。

// 示例 1: 用于布尔判断
const isAdult = true;
const hasID = true;
console.log(isAdult && hasID); // true (两者都为 true, 返回最后一个: true)

const isVIP = true;
const hasMembership = false;
console.log(isVIP && hasMembership); // false (遇到 false, 短路返回 false)

// 示例 2: && 的短路特性用于条件执行 (一种常见的防卫性模式)
const user = { name: "Alice", isAdmin: true };
// 只有当 user.isAdmin 为 true 时, 才执行后面的函数调用
// 如果 user.isAdmin 为 false, 后面的代码不会执行 (短路)
user.isAdmin && console.log("执行管理员专属操作"); // 输出: "执行管理员专属操作"

// 示例 3: 返回值是操作数本身, 而非布尔值
console.log(1 && 2 && 3);      // 输出: 3  (所有为 truthy, 返回最后一个)
console.log(1 && null && 3);   // 输出: null (遇到 null (falsy), 立即返回 null)
console.log(0 && "hello");     // 输出: 0  (0 是 falsy, 立即返回 0)
```

#### 逻辑或 `||` (OR)

```javascript
// --- 逻辑或 (||): 遇真即停, 全假则返回最后一个值 ---
// 规则: 从左到右求值。一旦遇到"真值 (truthy)", 立即返回该值, 不再继续求值。
//       如果所有值都为"假值 (falsy)", 则返回最后一个值。

// 示例 1: 用于布尔判断
const hasWifi = false;
const hasMobileData = true;
console.log(hasWifi || hasMobileData); // true (遇到 true, 短路返回 true)

// 示例 2: || 常用于提供默认值 (但注意 0 和 "" 的陷阱)
function greet(name) {
  // 如果 name 是 undefined 或其他 falsy 值, 则使用 "游客" 作为默认值
  const displayName = name || "游客";
  console.log(`你好, ${displayName}!`);
}
greet("Bob");     // 输出: 你好, Bob!
greet(undefined); // 输出: 你好, 游客!
greet("");        // 输出: 你好, 游客! (空字符串被视为 falsy, 使用了默认值)

// 示例 3: 返回值是操作数本身
console.log(null || 0 || "");    // 输出: ""   (所有 falsy, 返回最后一个)
console.log(null || "hello" || "world"); // 输出: "hello" (遇到第一个 truthy 立即返回)
```

#### 逻辑非 `!` (NOT)

```javascript
// --- 逻辑非 (!): 取反, 始终返回布尔值 ---
// 将 truthy 值转为 false, 将 falsy 值转为 true

console.log(!true);    // 输出: false
console.log(!false);   // 输出: true
console.log(!0);       // 输出: true  (0 是 falsy)
console.log(!"hello"); // 输出: false ("hello" 是 truthy)
console.log(!null);    // 输出: true  (null 是 falsy)

// --- 双重非 (!!) 技巧: 将任意值强制转换为其对应的布尔值 ---
// 这是一种将"任意值"转为"纯布尔值"的惯用写法
const userInput = "some text"; // 一个非空字符串
const hasInput = !!userInput;   // 第一个 ! 变为 false, 第二个 ! 再变回 true
console.log(hasInput);          // 输出: true

const emptyInput = "";
console.log(!!emptyInput);      // 输出: false
```

---

### 1.5 空值合并运算符 `??`

`??` (Nullish Coalescing) 是 ES2020 引入的精准"空值守卫"。它只关心 `null` 和 `undefined`, 对其他所有值 (包括 `0`、`""` 和 `false`) 一视同仁地视为"有效值"。

#### `??` 与 `||` 的核心区别

这两者在行为上最关键的分歧在于对 **`0`**、**`""` (空字符串)** 和 **`false`** 的处理:

| 值 | `\|\|` 的判定 | `??` 的判定 |
|---|---|---|
| `null` | 假值 → 触发右侧 | 空值 → 触发右侧 |
| `undefined` | 假值 → 触发右侧 | 空值 → 触发右侧 |
| `0` | **假值 → 触发右侧** | **有效值 → 不触发** |
| `""` | **假值 → 触发右侧** | **有效值 → 不触发** |
| `false` | **假值 → 触发右侧** | **有效值 → 不触发** |

```javascript
// --- 场景: 用户设置中的音量值 (0 是合法的"静音"值) ---
const userVolume = 0; // 用户明确将音量设为 0 (静音)

// ❌ 使用 || 的错误结果: 0 被当作 falsy, 被错误替换为默认值 50
const volumeWithOr = userVolume || 50;
console.log(volumeWithOr); // 输出: 50 (错误! 用户的静音设置被无视了)

// ✅ 使用 ?? 的正确结果: 0 被识别为有效值, 不触发右侧默认值
const volumeWithNullish = userVolume ?? 50;
console.log(volumeWithNullish); // 输出: 0 (正确! 用户的静音设置被保留)

// --- 场景: 显示用户输入的搜索关键词 (空字符串是有效的"清空搜索"操作) ---
const searchKeyword = ""; // 用户清空了搜索框

const keywordWithOr = searchKeyword || "热门推荐"; // 空字符串被视为 falsy
console.log(keywordWithOr); // 输出: "热门推荐" (可能并非预期)

const keywordWithNullish = searchKeyword ?? "热门推荐"; // 空字符串是有效值
console.log(keywordWithNullish); // 输出: "" (保留了用户的空字符串输入)

// --- ?? 仅对真正的"缺失值"起作用 ---
let configValue = null;
console.log(configValue ?? "默认配置"); // 输出: "默认配置" (null 触发右侧)

configValue = undefined;
console.log(configValue ?? "默认配置"); // 输出: "默认配置" (undefined 触发右侧)
```

`Note`: *`??` 不能直接与 `&&` 或 `||` 混合使用 (如 `a ?? b || c`), 这会引发语法错误。必须用括号明确优先级: `(a ?? b) || c` 或 `a ?? (b || c)`。*

---

### 1.6 字符串拼接的进化

#### 传统 `+` 号拼接的痛点

```javascript
// --- 传统 + 号拼接: 多变量时极易出错且难以维护 ---
const firstName = "张";
const lastName = "伟";
const age = 28;
const city = "北京";

// 拼接时需要仔细核对每个引号和加号的位置, 稍有不慎就会多出空格或遗漏变量
const intro = "我叫" + firstName + lastName + ", 今年" + age + "岁, 来自" + city + "。";
console.log(intro); // 输出: 我叫张伟, 今年 28 岁, 来自北京。

// 多行字符串尤其痛苦: 需要在每行末尾手动拼接 \n
const poem = "床前明月光，\n" +
             "疑是地上霜。\n" +
             "举头望明月，\n" +
             "低头思故乡。";
console.log(poem);
```

#### 模板字面量 (Template Literals): 现代字符串首选

模板字面量使用反引号 `` ` `` 包裹字符串, 通过 `${expression}` 直接嵌入任意 JavaScript 表达式。

```javascript
// --- 基础语法: 变量嵌入 ---
const firstName = "张";
const lastName = "伟";
const age = 28;
const city = "北京";

// 直接将变量写入 ${} 中, 清晰、直观、无需拼接引号
const intro = `我叫${firstName}${lastName}, 今年${age}岁, 来自${city}。`;
console.log(intro); // 输出: 我叫张伟, 今年 28 岁, 来自北京。
```

```javascript
// --- 嵌入表达式: ${} 中可以放任意 JS 表达式 ---
const price = 199;       // 商品单价 (元)
const quantity = 3;      // 购买数量
const discount = 0.9;    // 九折优惠

// 直接在 ${} 中进行数学计算和方法调用
const receipt = `商品单价: ${price} 元
购买数量: ${quantity} 件
折扣率: ${discount * 100}%
应付总额: ${(price * quantity * discount).toFixed(2)} 元`;

console.log(receipt);
// 输出:
// 商品单价: 199 元
// 购买数量: 3 件
// 折扣率: 90%
// 应付总额: 537.30 元
```

```javascript
// --- 多行字符串: 模板字面量天然支持换行, 无需 \n ---
// 反引号内的换行会被原样保留

const htmlFragment = `
  <div class="user-card">
    <h2>用户中心</h2>
    <p>欢迎回来!</p>
  </div>
`;
// 直接输出包含真实换行和缩进的 HTML 片段, 代码即所见
console.log(htmlFragment);
```

```javascript
// --- 嵌套三元运算符: 在字符串中进行条件判断 ---
const score = 85;
// ${} 中嵌套了一个三元表达式, 根据分数动态生成不同文字
const feedback = `你的成绩是 ${score} 分, 评级: ${score >= 90 ? "优秀" : score >= 70 ? "良好" : "需要加油"}`;
console.log(feedback); // 输出: 你的成绩是 85 分, 评级: 良好
```

`Note`: *反引号字符本身 (`` ` ``) 在模板字面量中需要使用反斜杠转义: `\``. 同样, `$` 和 `{` 连续出现时若需要输出字面量 `${` 符号, 也需要转义: `\${`。*

---

## 2. 位运算符: 触碰二进制底层

位运算符直接操作数字的二进制表示。**关键特性**: 在 JavaScript 中, 所有位运算操作都会先将操作数转换为 **32 位有符号整数 (Two's Complement, 二进制补码)**, 运算完成后再转换回 64 位浮点数。

> **类比理解**: 想象数字是一排 32 个电灯开关 (0 = 关, 1 = 开)。位运算就是按照特定规则, 批量地操控这些开关。

### 核心位运算

| 运算符 | 名称 | 规则 |
|--------|------|------|
| `&` | 按位与 | 两位都为 1 → 结果为 1 |
| `\|` | 按位或 | 任一位为 1 → 结果为 1 |
| `^` | 按位异或 | 两位不同 → 结果为 1 |
| `~` | 按位非 | 0 变 1, 1 变 0 (所有位取反) |

#### 按位与 `&`

```javascript
// --- 按位与 (&): 两个操作数的对应位都为 1, 结果位才为 1 ---
//
//   5  的 32 位二进制: 00000000 00000000 00000000 00000101
//   3  的 32 位二进制: 00000000 00000000 00000000 00000011
//  AND 结果:          00000000 00000000 00000000 00000001 = 1
//  (只有最低位同时为 1, 其余对应位没有"同时为 1"的情况)

const a = 5;  // 二进制: 0101
const b = 3;  // 二进制: 0011
console.log(a & b); // 输出: 1 (二进制: 0001)

// --- 实战应用: 奇偶性判断 (比 % 2 更底层) ---
// 一个数的二进制最低位为 1 则是奇数, 为 0 则是偶数
// 用 & 1 来提取最低位
const num1 = 7;  // 二进制: 0111, 最低位是 1 → 奇数
const num2 = 8;  // 二进制: 1000, 最低位是 0 → 偶数
console.log((num1 & 1) === 1 ? "奇数" : "偶数"); // 输出: 奇数
console.log((num2 & 1) === 1 ? "奇数" : "偶数"); // 输出: 偶数
```

#### 按位或 `|`

```javascript
// --- 按位或 (|): 对应位只要有一个为 1, 结果位就为 1 ---
//
//   5  的二进制: 0101
//   3  的二进制: 0011
//  OR  结果:    0111 = 7

const a = 5; // 二进制: 0101
const b = 3; // 二进制: 0011
console.log(a | b); // 输出: 7 (二进制: 0111)

// --- 实战应用: 权限掩码系统 ---
// 用二进制位代表不同权限, 每个权限占一位 (互不干扰)
const PERM_READ    = 0b001; // 1  (二进制: 001) - 读权限
const PERM_WRITE   = 0b010; // 2  (二进制: 010) - 写权限
const PERM_EXECUTE = 0b100; // 4  (二进制: 100) - 执行权限

// 使用 | (按位或) 合并权限: 给用户同时授予"读"和"写"权限
const adminPermissions = PERM_READ | PERM_WRITE; // 001 | 010 = 011 = 3
console.log(adminPermissions); // 输出: 3 (二进制: 011, 拥有读 + 写)

// 使用 & (按位与) 检查是否拥有某项权限
const hasRead    = (adminPermissions & PERM_READ)    !== 0;
const hasWrite   = (adminPermissions & PERM_WRITE)   !== 0;
const hasExecute = (adminPermissions & PERM_EXECUTE) !== 0;

console.log(`读权限: ${hasRead}`);    // 输出: 读权限: true
console.log(`写权限: ${hasWrite}`);   // 输出: 写权限: true
console.log(`执行权限: ${hasExecute}`); // 输出: 执行权限: false
```

#### 按位异或 `^`

```javascript
// --- 按位异或 (^): 对应位"不同"则结果为 1, "相同"则为 0 ---
//
//   5  的二进制: 0101
//   3  的二进制: 0011
//  XOR 结果:    0110 = 6

const a = 5; // 二进制: 0101
const b = 3; // 二进制: 0011
console.log(a ^ b); // 输出: 6 (二进制: 0110)

// --- 重要特性: 任何数与自身异或结果为 0; 与 0 异或结果为自身 ---
console.log(5 ^ 5); // 输出: 0 (0101 ^ 0101 = 0000)
console.log(5 ^ 0); // 输出: 5 (0101 ^ 0000 = 0101)

// --- 实战应用: 不借助第三方变量交换两个整数 (位运算技巧) ---
let x = 15; // 二进制: 1111
let y = 9;  // 二进制: 1001

// 利用"相同为 0, 不同为 1"的特性, 三次异或实现无损交换
x = x ^ y; // x 现在存储了 x 和 y 差异信息: 0110 (6)
y = x ^ y; // 用差异信息还原出原始 x: 0110 ^ 1001 = 1111 (15), y 变为原始 x
x = x ^ y; // 用差异信息还原出原始 y: 0110 ^ 1111 = 1001 (9), x 变为原始 y

console.log(`x = ${x}, y = ${y}`); // 输出: x = 9, y = 15 (成功交换!)
```

#### 按位非 `~`

```javascript
// --- 按位非 (~): 将所有 32 位取反, 等价于 -(n + 1) ---
// 在二进制补码表示中: ~n = -(n + 1)

console.log(~5);  // 输出: -6  (因为 -(5 + 1) = -6)
console.log(~0);  // 输出: -1  (因为 -(0 + 1) = -1)
console.log(~-1); // 输出: 0   (因为 -(-1 + 1) = 0)

// --- 实战应用: 快速向下取整 (双重按位非) ---
// ~~x 先转为 32 位整数 (截断小数部分), 然后取反再取反还原
// 效果等同于 Math.trunc(), 但仅对 32 位整数范围内的数有效
console.log(~~3.9);  // 输出: 3  (截断小数, 等同于 Math.trunc(3.9))
console.log(~~-3.9); // 输出: -3 (向零截断, 而非向下取整)
```

`Note`: *`~~` 取整仅适用于 32 位整数范围 ($-2^{31}$ 到 $2^{31}-1$)。超出此范围的数字会产生错误结果。对于通用的取整操作, 请使用 `Math.floor()`, `Math.ceil()` 或 `Math.trunc()`。*

### 移位运算符

| 运算符 | 名称 | 说明 |
|--------|------|------|
| `<<` | 有符号左移 | 二进制位向左移动, 右侧补 0, 等价于乘以 $2^n$ |
| `>>` | 有符号右移 | 二进制位向右移动, 左侧用符号位填充 (正数补 0, 负数补 1) |
| `>>>` | 无符号右移 | 二进制位向右移动, 左侧始终补 0 (忽略符号) |

```javascript
// --- 左移 (<<): 每左移 1 位, 等价于乘以 2 ---
const x = 1;      // 二进制: 00000001
console.log(x << 1); // 输出: 2  (00000010), 相当于 1 * 2^1
console.log(x << 3); // 输出: 8  (00001000), 相当于 1 * 2^3
console.log(x << 8); // 输出: 256 (相当于 1 * 2^8)

// --- 有符号右移 (>>): 每右移 1 位, 等价于除以 2 向下取整 (符号位不变) ---
const y = 16;      // 二进制: 00010000
console.log(y >> 1); // 输出: 8  (00001000), 相当于 16 / 2
console.log(y >> 2); // 输出: 4  (00000100), 相当于 16 / 4

const neg = -16;     // 负数右移: 符号位 (1) 向右填充, 保持负数
console.log(neg >> 1); // 输出: -8 (符号位保留, 结果仍为负数)

// --- 无符号右移 (>>>): 左侧始终补 0, 结果始终为非负数 ---
const neg2 = -1;     // 二进制: 所有 32 位全为 1 (补码表示)
console.log(neg2 >>> 0); // 输出: 4294967295 (把 -1 当作无符号 32 位整数读取)
```

#### 综合实战: 用位运算解析 RGB 颜色值

```javascript
// --- 实战: 从 24 位 RGB 整数中解析三通道颜色分量 ---
// 颜色格式: 0xRRGGBB (红色 8 位, 绿色 8 位, 蓝色 8 位)
const colorHex = 0xFF6347; // 十六进制颜色: Tomato Red (番茄红)

// 提取红色分量: 右移 16 位, 使红色字节对齐到低位, 再用 & 0xFF 提取低 8 位
const red   = (colorHex >> 16) & 0xFF;
// 提取绿色分量: 右移 8 位, 绿色字节对齐低位, 再提取低 8 位
const green = (colorHex >> 8)  & 0xFF;
// 提取蓝色分量: 直接用 & 0xFF 提取最低 8 位
const blue  =  colorHex        & 0xFF;

console.log(`RGB(${red}, ${green}, ${blue})`); // 输出: RGB(255, 99, 71)

// --- 反向: 将三个 0-255 的分量合并为一个 24 位整数 ---
// 左移使各分量到达正确的位置, 再用 | 合并
const combinedColor = (red << 16) | (green << 8) | blue;
console.log(combinedColor.toString(16).toUpperCase()); // 输出: "FF6347"
```

---

## 3. 常用运算函数: Math 与数字处理

`Math` 是 JavaScript 内置的数学工具对象, 提供了大量静态方法和常量。注意: `Math` 不是构造函数, 不能用 `new Math()` 实例化。

### 3.1 Math 常量

```javascript
// --- Math 对象常用常量 ---
console.log(Math.PI);  // 输出: 3.141592653589793 (圆周率 π)
console.log(Math.E);   // 输出: 2.718281828459045 (自然常数 e)
console.log(Math.LN2); // 输出: 0.6931471805599453 (ln 2, 自然对数)
console.log(Math.SQRT2); // 输出: 1.4142135623730951 (√2)

// 应用: 计算圆的面积 S = π * r²
function circleArea(radius) {
  // 使用 Math.PI 获得高精度的圆周率, 避免手动输入近似值
  return Math.PI * radius ** 2;
}
console.log(circleArea(5).toFixed(4)); // 输出: "78.5398"
```

### 3.2 舍入方法

```javascript
// --- 四种舍入方式的对比 ---
// 参数为 4.6 和 -4.6 以便观察正负数的行为差异

const pos = 4.6;  // 正小数
const neg = -4.6; // 负小数

// Math.round(): 四舍五入 (向最近的整数舍入, .5 向正无穷方向)
console.log(Math.round(pos)); // 输出: 5  (.6 >= .5, 向上进位)
console.log(Math.round(neg)); // 输出: -5 (-.6 <= -.5, 向负数方向进位)
console.log(Math.round(4.5)); // 输出: 5  (.5 向正无穷方向)
console.log(Math.round(-4.5));// 输出: -4 (-.5 向正无穷方向, 即向负数"缩小")

// Math.ceil(): 向上取整 (天花板, 始终向正无穷方向舍入)
console.log(Math.ceil(pos));  // 输出: 5  (4.6 → 5, 向上)
console.log(Math.ceil(neg));  // 输出: -4 (-4.6 → -4, 向"正方向"即向上)

// Math.floor(): 向下取整 (地板, 始终向负无穷方向舍入)
console.log(Math.floor(pos)); // 输出: 4  (4.6 → 4, 向下)
console.log(Math.floor(neg)); // 输出: -5 (-4.6 → -5, 向"负方向"即向下)

// Math.trunc(): 截断取整 (直接去掉小数部分, 向零方向)
console.log(Math.trunc(pos)); // 输出: 4  (直接砍掉 .6)
console.log(Math.trunc(neg)); // 输出: -4 (直接砍掉 .6, 结果比 floor 大)
```

`Note`: *`Math.floor()` 与 `Math.trunc()` 在正数上结果相同, 但对**负数**行为不同: `Math.floor(-4.6)` 返回 `-5` (向负无穷), 而 `Math.trunc(-4.6)` 返回 `-4` (向零)。在处理负数时务必区分使用场景。*

### 3.3 极值与绝对值

```javascript
// --- Math.abs(): 绝对值 ---
console.log(Math.abs(-42));  // 输出: 42
console.log(Math.abs(3.14)); // 输出: 3.14
console.log(Math.abs(-0));   // 输出: 0

// --- Math.max() / Math.min(): 多个参数中的最大/最小值 ---
console.log(Math.max(1, 5, 3, 9, 2)); // 输出: 9
console.log(Math.min(1, 5, 3, 9, 2)); // 输出: 1

// 实战技巧: 结合展开运算符 (...) 对数组求最值
const scores = [78, 92, 65, 88, 71];
const highest = Math.max(...scores); // 展开数组为独立参数
const lowest  = Math.min(...scores);
console.log(`最高分: ${highest}, 最低分: ${lowest}`); // 输出: 最高分: 92, 最低分: 65
```

### 3.4 幂运算与开方

```javascript
// --- Math.pow(): 幂运算 (ES2016+ 可用 ** 运算符替代) ---
console.log(Math.pow(2, 10)); // 输出: 1024 (2 的 10 次方)
console.log(2 ** 10);         // 输出: 1024 (等价写法, 更现代)

// --- Math.sqrt(): 平方根 ---
console.log(Math.sqrt(144)); // 输出: 12
console.log(Math.sqrt(2));   // 输出: 1.4142135623730951

// --- Math.cbrt(): 立方根 ---
console.log(Math.cbrt(27));  // 输出: 3

// --- Math.hypot(): 欧几里得距离 (勾股定理), 计算所有参数平方和的平方根 ---
// 计算直角三角形斜边长度: √(3² + 4²) = √25 = 5
console.log(Math.hypot(3, 4)); // 输出: 5

// 计算三维空间中两点之间的距离
const dist = Math.hypot(1, 2, 2); // √(1² + 2² + 2²) = √9 = 3
console.log(dist); // 输出: 3
```

### 3.5 随机数

```javascript
// --- Math.random(): 生成 [0, 1) 范围内的伪随机浮点数 ---
// 返回范围: 大于等于 0, 严格小于 1
console.log(Math.random()); // 例如: 0.7341295028...

// --- 实用函数: 生成指定范围内的随机整数 [min, max] ---
function getRandomInt(min, max) {
  // Math.floor 确保结果为整数
  // 公式推导: Math.random() * (max - min + 1) 产生 [0, max-min+1) 的浮点数
  // 加上 min 偏移后得到 [min, max+1), floor 后即 [min, max]
  return Math.floor(Math.random() * (max - min + 1)) + min;
}

const dice = getRandomInt(1, 6); // 模拟掷骰子, 得到 1-6 的随机整数
console.log(`掷出了: ${dice}`);

// --- 从数组中随机选取一个元素 ---
const fruits = ["苹果", "香蕉", "橙子", "草莓", "葡萄"];
const randomIndex = getRandomInt(0, fruits.length - 1); // 随机索引
const randomFruit = fruits[randomIndex];
console.log(`今日推荐水果: ${randomFruit}`);
```

`Note`: *`Math.random()` 使用的是伪随机数生成器 (PRNG), **不适合用于密码学或安全场景** (如生成令牌、密钥)。安全随机数请使用 Web Crypto API: `crypto.getRandomValues(new Uint32Array(1))`。*

### 3.6 对数函数

```javascript
// --- Math.log(): 自然对数 ln(x) ---
console.log(Math.log(Math.E)); // 输出: 1 (ln(e) = 1)
console.log(Math.log(1));      // 输出: 0 (ln(1) = 0)

// --- Math.log2(): 以 2 为底的对数 ---
console.log(Math.log2(8));  // 输出: 3 (2³ = 8)
console.log(Math.log2(1024)); // 输出: 10

// --- Math.log10(): 以 10 为底的对数 ---
console.log(Math.log10(1000)); // 输出: 3 (10³ = 1000)
```

### 3.7 Number 对象: 数字检测与转换

```javascript
// --- Number.isNaN(): 严格检测是否为 NaN ---
// 与全局 isNaN() 的关键区别: Number.isNaN() 不进行类型转换!
console.log(Number.isNaN(NaN));       // 输出: true  (确实是 NaN)
console.log(Number.isNaN("hello"));   // 输出: false (字符串, 不是 NaN 类型本身)
console.log(Number.isNaN(undefined)); // 输出: false

// 对比全局 isNaN() 的"危险"行为:
console.log(isNaN("hello"));   // 输出: true! (先将 "hello" 转换为数字得到 NaN, 再判断)
console.log(isNaN(undefined)); // 输出: true! (undefined 转数字为 NaN)
// ✅ 现代代码应始终使用 Number.isNaN(), 而非全局 isNaN()
```

```javascript
// --- Number.isFinite(): 检测是否为有限数 (排除 Infinity 和 NaN) ---
console.log(Number.isFinite(42));       // 输出: true
console.log(Number.isFinite(Infinity)); // 输出: false
console.log(Number.isFinite(-Infinity));// 输出: false
console.log(Number.isFinite(NaN));      // 输出: false
console.log(Number.isFinite("42"));     // 输出: false (不做类型转换, 字符串非有限数)

// 应用场景: 数学运算前验证输入合法性
function safeDivide(numerator, denominator) {
  if (!Number.isFinite(numerator) || !Number.isFinite(denominator)) {
    return "输入值无效";
  }
  if (denominator === 0) {
    return "除数不能为零";
  }
  return numerator / denominator;
}
console.log(safeDivide(10, 2));        // 输出: 5
console.log(safeDivide(10, 0));        // 输出: 除数不能为零
console.log(safeDivide(Infinity, 2));  // 输出: 输入值无效
```

```javascript
// --- Number.parseInt(): 解析字符串, 返回整数 ---
// 第二个参数为进制基数 (radix), 强烈建议始终显式传入 10 以避免歧义
console.log(Number.parseInt("42px"));     // 输出: 42   (从开头解析, 遇到非数字停止)
console.log(Number.parseInt("3.14rem"));  // 输出: 3    (只取整数部分)
console.log(Number.parseInt("0xFF", 16)); // 输出: 255  (十六进制解析)
console.log(Number.parseInt("1010", 2));  // 输出: 10   (二进制解析)
console.log(Number.parseInt("abc"));      // 输出: NaN  (无法解析)

// --- Number.parseFloat(): 解析字符串, 返回浮点数 ---
console.log(Number.parseFloat("3.14rem")); // 输出: 3.14 (解析小数部分)
console.log(Number.parseFloat("1.5e3"));   // 输出: 1500 (科学计数法)
console.log(Number.parseFloat("abc"));     // 输出: NaN
```

### 3.8 ES2025 新特性提及

ES2025 并未引入全新的 `Math` 方法, 但在**数字处理生态**中有以下值得关注的进展:

- **`Temporal` API (进入标准化进程)**: 这是处理日期和时间数值的革命性 API, 解决了 `Date` 对象长达数十年的时区、精度和可变性问题。虽然属于日期领域, 但其底层大量依赖高精度数值运算。
- **`Math.sumPrecise()` (提案阶段)**: 一个针对浮点数累加精度问题的新提案, 旨在提供比逐一累加更精确的求和算法。在本书出版时请查阅 MDN 确认其标准化状态。

---

## 4. 流程控制: 程序的决策树

流程控制语句决定了程序在不同条件下的执行路径。

### 4.1 `if...else if...else` 条件分支

```javascript
// --- 完整的 if-else if-else 结构 ---
const httpStatusCode = 404; // 模拟一个 HTTP 响应状态码

if (httpStatusCode >= 200 && httpStatusCode < 300) {
  // 条件 1: 状态码在 200-299 范围内 (2xx 成功系列)
  console.log("✅ 请求成功");
} else if (httpStatusCode >= 300 && httpStatusCode < 400) {
  // 条件 2: 上一个条件不满足, 检查是否在 300-399 范围 (3xx 重定向)
  console.log("↗️ 请求被重定向");
} else if (httpStatusCode === 404) {
  // 条件 3: 专门处理 404 Not Found
  console.log("❌ 资源未找到 (404 Not Found)");
} else if (httpStatusCode >= 500) {
  // 条件 4: 5xx 服务器错误
  console.log("💥 服务器内部错误");
} else {
  // 最终兜底: 所有条件均不满足时执行
  console.log("⚠️ 未知状态码");
}
// 输出: ❌ 资源未找到 (404 Not Found)
// (条件 1 不满足 → 条件 2 不满足 → 条件 3 满足, 执行并跳出整个结构)
```

`Note`: *严格模式下, 在 `if` 语句块内使用 `let` 或 `const` 声明的变量, 其作用域被限制在该 `{}` 块内, 无法在块外访问。这是块级作用域 (Block Scoping) 的体现, 也是使用 `{}` 的好处之一。*

### 4.2 三元运算符 `? :`

三元运算符是 `if...else` 的紧凑形式, **适用于简单的二选一赋值场景**。

```javascript
// --- 基础语法: condition ? valueIfTrue : valueIfFalse ---
const age = 20;
// 判断是否成年, 三元运算符直接返回对应字符串
const status = age >= 18 ? "成年人" : "未成年人";
console.log(status); // 输出: 成年人

// --- 应用: 函数返回值中的条件判断 ---
function getShippingFee(orderTotal) {
  // 订单满 100 元免运费, 否则收取 10 元运费
  return orderTotal >= 100 ? 0 : 10;
}
console.log(`运费: ${getShippingFee(150)} 元`); // 输出: 运费: 0 元
console.log(`运费: ${getShippingFee(60)} 元`);  // 输出: 运费: 10 元

// --- 嵌套三元 (谨慎使用, 超过 2 层嵌套应改用 if-else) ---
// 可读性警告: 超过两层嵌套会显著降低代码可读性
const score = 75;
const grade = score >= 90 ? "A"
            : score >= 80 ? "B"
            : score >= 70 ? "C"
            : score >= 60 ? "D"
            : "F";
// 通过换行和对齐保持相对可读性
console.log(`成绩等级: ${grade}`); // 输出: 成绩等级: C
```

`Note`: *三元运算符是**表达式 (Expression)**, 有返回值, 可用于赋值和模板字面量嵌入。`if...else` 是**语句 (Statement)**, 无返回值。当逻辑复杂或有超过 2 层嵌套时, 请改用 `if...else` 以保证可读性。*

### 4.3 `switch` 语句

`switch` 适用于对**同一个表达式**进行多个**精确值**的匹配。

```javascript
// --- switch 语句结构 ---
const dayOfWeek = 3; // 1=周一, 2=周二, ..., 7=周日

switch (dayOfWeek) {
  // switch 使用严格相等 (===) 进行比较, 不进行类型转换
  case 1:
    console.log("周一: 精神抖擞迎新周");
    break; // ⚠️ break 必不可少! 否则会"穿透"到下一个 case 继续执行

  case 2:
  case 3:
  case 4:
    // 多个 case 共享同一处理逻辑 (故意省略 break 实现"贯穿")
    // 周二、周三、周四执行相同逻辑
    console.log(`周${dayOfWeek}: 奋斗中的工作日`);
    break;

  case 5:
    console.log("周五: 期待周末!");
    break;

  case 6:
  case 7:
    console.log(`周${dayOfWeek}: 美好的周末`);
    break;

  default:
    // 没有任何 case 匹配时执行, 类似 if-else 的 else
    console.log("无效的日期值");
}
// 输出: 周 3: 奋斗中的工作日

// --- 演示严格相等: 字符串 "3" 不等于数字 3 ---
const input = "3"; // 注意: 这是字符串
switch (input) {
  case 3: // 数字 3, 与字符串 "3" 严格不等
    console.log("匹配到数字 3");
    break;
  default:
    console.log("未匹配 (字符串 '3' !== 数字 3)"); // 这行会执行
}
```

`Note`: *忘记写 `break` 导致的"穿透 (Fall-through)"是 `switch` 最常见的 Bug 来源。在现代开发中, 对于多分支逻辑, 许多团队更倾向于使用**对象映射 (Object Map)** 或 `if...else if` 链来替代 `switch`, 因为它们不存在穿透问题且易于测试。*

#### 现代替代方案: 对象映射

```javascript
// --- 对象映射: switch 的现代化替代 ---
const httpMessages = {
  200: "OK - 请求成功",
  201: "Created - 资源已创建",
  400: "Bad Request - 请求无效",
  401: "Unauthorized - 未授权",
  403: "Forbidden - 禁止访问",
  404: "Not Found - 资源不存在",
  500: "Internal Server Error - 服务器错误",
};

function getHttpMessage(code) {
  // 直接通过键名查找, O(1) 复杂度, 无穿透风险
  // ?? 确保在键不存在时返回默认值, 而非 undefined
  return httpMessages[code] ?? `未知状态码: ${code}`;
}

console.log(getHttpMessage(200)); // 输出: OK - 请求成功
console.log(getHttpMessage(404)); // 输出: Not Found - 资源不存在
console.log(getHttpMessage(418)); // 输出: 未知状态码: 418
```

---

## 5. 循环结构: 重复的艺术

循环允许程序重复执行一段代码, 直到满足特定条件为止。选择合适的循环类型是编写高效代码的关键。

### 5.1 `for` 循环

`for` 循环是最经典的计数型循环, 适用于已知迭代次数的场景。

```javascript
// --- for 循环基础结构 ---
// for (初始化语句; 条件表达式; 更新语句) { 循环体 }
// 执行顺序: 初始化 → 检查条件 → [条件为 true] → 执行循环体 → 执行更新 → 再检查条件...

// 打印 1 到 5 的平方数
for (let i = 1; i <= 5; i++) {
  // i 初始为 1, 每次循环后 +1, 直到 i > 5 时停止
  const square = i ** 2; // 计算 i 的平方
  console.log(`${i}² = ${square}`);
}
// 输出:
// 1² = 1
// 2² = 4
// 3² = 9
// 4² = 16
// 5² = 25

// --- 倒序循环: 初始化为最大值, 条件为 >= 最小值, 更新为 -- ---
for (let i = 5; i >= 1; i--) {
  // 从 5 开始倒数到 1
  console.log(`倒计时: ${i}`);
}
```

`Note`: *严格模式下, **严禁**在循环的初始化语句中省略 `let`/`const` 声明直接写 `i = 0`。未声明的变量赋值在严格模式下会立即抛出 `ReferenceError`。正确写法始终为 `let i = 0`。*

### 5.2 `while` 循环

`while` 循环适用于**不确定迭代次数**、以"条件是否满足"为驱动的场景。

```javascript
// --- while 循环: 先检查条件, 再执行循环体 ---
// 如果初始条件就为 false, 循环体一次都不会执行

// 模拟: 不断猜测密码, 直到猜对为止
const correctPassword = 42;
let guess = 0;           // 初始猜测值
let attempts = 0;        // 记录尝试次数

// 条件: 当猜测值不等于正确密码时, 持续循环
while (guess !== correctPassword) {
  attempts++;            // 每次循环, 尝试次数 +1
  // 模拟每次猜测递增 (实际应用中这里可能是用户输入)
  guess = attempts * 7;  // 用一个简单公式模拟猜测
}

console.log(`经过 ${attempts} 次尝试, 猜到了正确答案: ${guess}`);
// 当 attempts = 6 时, guess = 42, 条件 42 !== 42 为 false, 循环终止
// 输出: 经过 6 次尝试, 猜到了正确答案: 42
```

### 5.3 `do...while` 循环

`do...while` 先执行一次循环体, 再检查条件。**保证循环体至少执行一次**。

```javascript
// --- do...while: 先做, 后判断 ---
// 场景: 菜单驱动程序, 至少显示一次菜单再判断用户是否继续

let userChoice = ""; // 初始为空, 但我们需要先显示菜单
let menuDisplayCount = 0; // 计数: 菜单被显示了几次

do {
  menuDisplayCount++;
  // 模拟显示菜单 (实际应用中这里是 prompt 或 UI 交互)
  console.log(`[第 ${menuDisplayCount} 次显示菜单]`);
  console.log("1. 开始游戏  2. 设置  3. 退出");

  // 模拟用户在第 2 次选择了退出
  if (menuDisplayCount === 2) {
    userChoice = "3"; // 用户选择了退出
  }
} while (userChoice !== "3"); // 当用户没有选择退出时, 继续循环

console.log("用户已退出, 程序结束。");
// 输出:
// [第 1 次显示菜单]
// 1. 开始游戏  2. 设置  3. 退出
// [第 2 次显示菜单]
// 1. 开始游戏  2. 设置  3. 退出
// 用户已退出, 程序结束。
```

### 5.4 `for...of`: 迭代可迭代对象

`for...of` 是 ES6 引入的现代迭代语法, 用于遍历任何**可迭代对象 (Iterable)**, 包括数组、字符串、`Map`、`Set` 等。

```javascript
// --- for...of 遍历数组: 直接获取元素值 ---
const fruits = ["苹果", "香蕉", "橙子", "草莓"];

for (const fruit of fruits) {
  // 每次迭代, fruit 自动指向数组的下一个元素
  // 使用 const 因为每次迭代都是新的绑定, fruit 在本次循环中不会被重新赋值
  console.log(`今日上架: ${fruit}`);
}
// 输出: 今日上架: 苹果 / 今日上架: 香蕉 / ...

// --- for...of 遍历字符串: 按 Unicode 字符 (非 UTF-16 码元) 迭代 ---
const greeting = "Hello, 世界! 🌍";
for (const char of greeting) {
  // 正确处理 emoji 等多字节 Unicode 字符
  process.stdout.write(char + " "); // 逐字符输出 (Node.js 环境)
}

// --- for...of 遍历 Map ---
const userRoles = new Map([
  ["Alice", "admin"],
  ["Bob", "editor"],
  ["Carol", "viewer"],
]);

for (const [name, role] of userRoles) {
  // 解构赋值: 每次迭代得到 [key, value] 数组, 解构为两个变量
  console.log(`${name} 的角色是: ${role}`);
}
// 输出:
// Alice 的角色是: admin
// Bob 的角色是: editor
// Carol 的角色是: viewer

// --- for...of 与 entries() 获取索引 ---
const tasks = ["写代码", "写测试", "写文档"];
for (const [index, task] of tasks.entries()) {
  // .entries() 返回 [索引, 值] 的迭代器
  console.log(`任务 ${index + 1}: ${task}`);
}
```

### 5.5 `for...in`: 遍历对象属性键名

`for...in` 用于遍历对象的**可枚举字符串属性名**, 包括继承自原型链的属性。

```javascript
// --- for...in 遍历对象自有属性 ---
const laptop = {
  brand: "ThinkPad",
  model: "X1 Carbon",
  year: 2024,
  ram: "32GB",
};

for (const key in laptop) {
  // hasOwnProperty 检查: 过滤掉从原型链继承的属性, 只处理对象自身的属性
  // 这是使用 for...in 时的防御性最佳实践
  if (Object.prototype.hasOwnProperty.call(laptop, key)) {
    console.log(`${key}: ${laptop[key]}`);
  }
}
// 输出:
// brand: ThinkPad
// model: X1 Carbon
// year: 2024
// ram: 32GB
```

#### `for...in` 遍历数组的陷阱

```javascript
// --- ⚠️ 不要用 for...in 遍历数组! ---
const scores = [85, 92, 78, 95];

// 表面看起来能用, 但暗藏风险:
for (const index in scores) {
  // 问题 1: index 是字符串类型 ("0", "1", "2"...), 不是数字
  // 问题 2: 如果有人向 Array.prototype 添加了自定义方法, 该方法名也会出现在遍历中
  console.log(typeof index); // 输出: string (不是 number!)
}

// ✅ 正确做法: 遍历数组始终使用 for...of 或 forEach
for (const score of scores) {
  console.log(score); // 直接得到数值, 类型正确
}
```

`Note`: *`for...in` 的设计目的是遍历**对象的属性键名**。对于数组, 请始终使用 `for...of`、`Array.prototype.forEach()` 或传统 `for` 循环。*

### 5.6 `break`、`continue` 与标签语句

#### `break` 与 `continue`

```javascript
// --- break: 立即终止当前循环, 跳出循环体 ---
const numbers = [1, 3, 7, 4, 9, 2, 8, 5];

// 在数组中查找第一个偶数, 找到后立即停止搜索 (无需遍历剩余元素)
for (const num of numbers) {
  if (num % 2 === 0) {
    // 找到偶数: 输出结果并用 break 中止循环, 避免不必要的后续迭代
    console.log(`找到第一个偶数: ${num}`); // 输出: 找到第一个偶数: 4
    break; // 跳出 for...of 循环
  }
}

// --- continue: 跳过本次迭代的剩余代码, 直接进行下一次迭代 ---
// 打印 1-10 中所有奇数 (跳过偶数)
for (let i = 1; i <= 10; i++) {
  if (i % 2 === 0) {
    continue; // i 是偶数, 跳过本次迭代, 直接 i++ 进入下一次
  }
  // 只有奇数才能到达这行
  console.log(`奇数: ${i}`);
}
// 输出: 奇数: 1, 奇数: 3, 奇数: 5, 奇数: 7, 奇数: 9
```

#### 标签语句 (Label Statement): 多层嵌套循环的精准控制

标签语句允许为循环命名, 使 `break` 和 `continue` 能够指定要作用的是哪一层循环。

```javascript
// --- 场景: 在二维矩阵 (多层嵌套循环) 中搜索目标值 ---
const matrix = [
  [1,  2,  3,  4],   // 第 0 行
  [5,  6,  7,  8],   // 第 1 行
  [9,  10, 11, 12],  // 第 2 行
  [13, 14, 15, 16],  // 第 3 行
];
const target = 11; // 要查找的目标值
let foundRow = -1;
let foundCol = -1;

// outerLoop 是外层循环的标签名 (标签名自定义, 语义化命名即可)
outerLoop: for (let row = 0; row < matrix.length; row++) {
  // 遍历每一行
  for (let col = 0; col < matrix[row].length; col++) {
    // 遍历该行的每一列
    if (matrix[row][col] === target) {
      // 找到目标值
      foundRow = row;
      foundCol = col;
      // break outerLoop: 跳出的是 outerLoop 标记的外层循环
      // 而不仅仅是当前内层循环 (不带标签的 break 只能跳出内层)
      break outerLoop;
    }
  }
  // 如果只用普通 break, 跳出内层后外层循环仍会继续, 浪费性能
}

if (foundRow !== -1) {
  console.log(`在 [${foundRow}, ${foundCol}] 处找到目标值 ${target}`);
  // 输出: 在 [2, 2] 处找到目标值 11
} else {
  console.log("目标值不在矩阵中");
}
```

```javascript
// --- continue 与标签: 跳过外层循环的当前迭代 ---
// 场景: 打印乘法表, 跳过含有因子 3 的所有组合行

multiplicationTable: for (let i = 1; i <= 5; i++) {
  if (i === 3) {
    // 当 i 为 3 时, 跳过外层循环的当前迭代 (整行 i=3 都不打印)
    continue multiplicationTable;
  }
  for (let j = 1; j <= 3; j++) {
    // 只有 i !== 3 时才执行到这里
    console.log(`${i} × ${j} = ${i * j}`);
  }
}
// 输出中不包含任何 i=3 的行, 即 3×1, 3×2, 3×3 全部被跳过
```

`Note`: *标签语句功能强大, 但过度使用会使代码流程难以追踪。在实际工程中, 如果发现需要三层以上嵌套加标签跳转, 通常意味着应该将内层逻辑**抽取为独立函数**, 然后在函数中使用普通 `return`。*

---

## 6. 代码风格与逻辑健壮性

良好的代码风格不仅仅是审美偏好, 更直接关系到代码的**可维护性**、**安全性**和**团队协作效率**。

### 6.1 大括号的强制性: 防御未来的 Bug

即使循环体或条件体只有一行代码, 也**强制使用大括号 `{}`**。

```javascript
// ❌ 省略大括号: 看似简洁, 实则危险
// 假设某天需要在条件成立时增加一行日志
let isActive = true;

if (isActive)
  console.log("系统活跃"); // 这行是 if 的执行体

// 新增一行: 但程序员忘记加大括号, 误以为两行都在 if 内
// 实际上 sendAlert() 无论条件如何都会执行!
// sendAlert(); ← 这行始终执行, 与预期不符!

// ✅ 始终使用大括号: 安全且易于扩展
if (isActive) {
  console.log("系统活跃");
  // sendAlert(); ← 未来在这里添加新逻辑, 行为明确且安全
}

// ✅ 循环体也同理
const items = [1, 2, 3];
for (const item of items) {
  console.log(item); // 即使只有一行, 也加上大括号
}
```

### 6.2 提前返回 (Early Return): 降低嵌套深度

"提前返回"模式通过**先处理错误和边界条件**, 使核心逻辑保持在最浅的嵌套层级。

```javascript
// --- ❌ 嵌套地狱: 所有逻辑堆叠在 if-else 嵌套中 ---
function processOrderBad(order) {
  if (order !== null) {
    if (order.isPaid) {
      if (order.items.length > 0) {
        if (order.shippingAddress) {
          // 真正的业务逻辑被埋在第 4 层嵌套中
          console.log(`正在处理订单 #${order.id}...`);
          return `订单 #${order.id} 已成功提交`;
        } else {
          return "错误: 缺少收货地址";
        }
      } else {
        return "错误: 订单中没有商品";
      }
    } else {
      return "错误: 订单尚未支付";
    }
  } else {
    return "错误: 订单对象为空";
  }
}

// --- ✅ 提前返回模式: 逐步处理错误条件, 核心逻辑保持"平坦" ---
function processOrder(order) {
  // Guard Clause 1: 先检查最基础的前提条件
  if (order === null || order === undefined) {
    return "错误: 订单对象为空"; // 立即返回, 下面的代码不再执行
  }

  // Guard Clause 2: 检查支付状态
  if (!order.isPaid) {
    return "错误: 订单尚未支付";
  }

  // Guard Clause 3: 检查商品列表
  if (!order.items || order.items.length === 0) {
    return "错误: 订单中没有商品";
  }

  // Guard Clause 4: 检查收货地址
  if (!order.shippingAddress) {
    return "错误: 缺少收货地址";
  }

  // 所有前提条件通过后, 核心业务逻辑在最浅层执行, 清晰易读
  console.log(`正在处理订单 #${order.id}...`);
  return `订单 #${order.id} 已成功提交`;
}

// 测试
const validOrder = {
  id: "ORD-2025-001",
  isPaid: true,
  items: [{ name: "键盘", price: 399 }],
  shippingAddress: "北京市朝阳区 xxx",
};
console.log(processOrder(validOrder));  // 输出: 订单 #ORD-2025-001 已成功提交
console.log(processOrder(null));         // 输出: 错误: 订单对象为空
```

### 6.3 显式优先级: 混合运算中强制使用括号

当位运算与逻辑运算或算术运算混合使用时, 运算符优先级可能违反直觉, **必须使用括号明确意图**。

```javascript
// --- 优先级陷阱示例 ---
// & 的优先级 低于 + 和 ===
// 如果不加括号, 很容易产生非预期结果

const a = 5;   // 二进制: 0101
const b = 3;   // 二进制: 0011
const c = 1;   // 二进制: 0001

// ❌ 不加括号: 实际运算顺序是 a & (b === c), 而非 (a & b) === c
// 因为 === 优先级高于 &
const resultAmbiguous = a & b === c;
// 等同于: a & (b === c) = 5 & false = 5 & 0 = 0
console.log(resultAmbiguous); // 输出: 0 (可能不是预期结果)

// ✅ 加括号: 意图明确, 先执行位运算, 再做比较
const resultClear = (a & b) === c;
// 等同于: (5 & 3) === 1 = 1 === 1 = true
console.log(resultClear); // 输出: true (按位与后与 1 比较)

// ✅ 权限检查中的显式括号 (好习惯)
const READ    = 0b001;
const WRITE   = 0b010;
const myPerms = 0b011; // 拥有读+写

// 括号明确告诉读者: 先做位与, 再做比较
const canRead  = (myPerms & READ)  !== 0; // ✅ 清晰
const canWrite = (myPerms & WRITE) !== 0; // ✅ 清晰
console.log(`可读: ${canRead}, 可写: ${canWrite}`);
// 输出: 可读: true, 可写: true
```

**安全/规范注意事项**:

- 严格模式下, 对未声明变量赋值立即抛出 `ReferenceError`, 这是最重要的"隐式错误拦截"机制之一。始终使用 `let`/`const`/`var` 显式声明变量。
- 所有示例中已遵循: 无 `with` 语句、无未声明变量、无重复参数名。这些在严格模式下均为语法错误或运行时错误。

---

## 7. 附录: 运算符优先级与权威查询

### 7.1 JavaScript 运算符优先级表 (从高到低)

> 同一优先级的运算符, 按**结合性 (Associativity)** 决定求值方向: L→R 为左到右, R→L 为右到左。

| 优先级 | 运算符类别 | 运算符 | 结合性 |
|--------|-----------|--------|--------|
| 19 | 分组 | `(...)` | — |
| 18 | 成员访问 | `obj.prop`, `obj[expr]` | L→R |
| 18 | 可选链 | `?.` | L→R |
| 18 | 函数调用 | `fn()`, `new Foo()` | L→R |
| 17 | `new` (无参数列表) | `new Foo` | R→L |
| 16 | 后置自增/自减 | `x++`, `x--` | — |
| 15 | 前置自增/自减 | `++x`, `--x` | R→L |
| 15 | 逻辑非 | `!x` | R→L |
| 15 | 按位非 | `~x` | R→L |
| 15 | 一元加/减 | `+x`, `-x` | R→L |
| 15 | `typeof` | `typeof x` | R→L |
| 15 | `void` | `void x` | R→L |
| 15 | `delete` | `delete x.prop` | R→L |
| 15 | `await` | `await expr` | R→L |
| 14 | 幂运算 | `**` | **R→L** |
| 13 | 乘法类 | `*`, `/`, `%` | L→R |
| 12 | 加法类 | `+`, `-` | L→R |
| 11 | 移位 | `<<`, `>>`, `>>>` | L→R |
| 10 | 关系比较 | `<`, `>`, `<=`, `>=`, `in`, `instanceof` | L→R |
| 9 | 相等性 | `==`, `!=`, `===`, `!==` | L→R |
| 8 | 按位与 | `&` | L→R |
| 7 | 按位异或 | `^` | L→R |
| 6 | 按位或 | `\|` | L→R |
| 5 | 逻辑与 | `&&` | L→R |
| 4 | 逻辑或 | `\|\|` | L→R |
| 3 | 空值合并 | `??` | L→R |
| 3 | 三元运算符 | `? :` | R→L |
| 2 | 赋值 | `=`, `+=`, `-=`, `*=`, `/=`, `%=`, `**=`, `&&=`, `\|\|=`, `??=` 等 | R→L |
| 1 | 逗号 | `,` | L→R |

`Note`: *幂运算符 `**` 的结合性为**右到左 (R→L)**, 即 `2 ** 3 ** 2` 等价于 `2 ** (3 ** 2)` = `2 ** 9` = `512`, 而非 `(2 ** 3) ** 2` = `64`。这与大多数其他语言的数学惯例一致 (从右侧开始计算幂)。*

---

### 7.2 Math 对象常用方法查询表

| 方法 | 功能描述 | 参数 | 返回类型 | 示例 |
|------|---------|------|---------|------|
| `Math.abs(x)` | 绝对值 | `x: number` | `number` | `Math.abs(-5)` → `5` |
| `Math.ceil(x)` | 向上取整 (向正无穷) | `x: number` | `number` | `Math.ceil(4.1)` → `5` |
| `Math.floor(x)` | 向下取整 (向负无穷) | `x: number` | `number` | `Math.floor(4.9)` → `4` |
| `Math.round(x)` | 四舍五入 | `x: number` | `number` | `Math.round(4.5)` → `5` |
| `Math.trunc(x)` | 截断取整 (向零) | `x: number` | `number` | `Math.trunc(-4.9)` → `-4` |
| `Math.max(...values)` | 多值中的最大值 | `...number` | `number` | `Math.max(1,5,3)` → `5` |
| `Math.min(...values)` | 多值中的最小值 | `...number` | `number` | `Math.min(1,5,3)` → `1` |
| `Math.random()` | 生成 [0, 1) 随机浮点数 | 无 | `number` | `Math.random()` → `0.743...` |
| `Math.pow(base, exp)` | 幂运算 | `base, exp: number` | `number` | `Math.pow(2,10)` → `1024` |
| `Math.sqrt(x)` | 平方根 | `x: number` | `number` | `Math.sqrt(16)` → `4` |
| `Math.cbrt(x)` | 立方根 | `x: number` | `number` | `Math.cbrt(27)` → `3` |
| `Math.hypot(...values)` | 欧几里得范数 (勾股定理) | `...number` | `number` | `Math.hypot(3,4)` → `5` |
| `Math.log(x)` | 自然对数 ln(x) | `x: number` | `number` | `Math.log(Math.E)` → `1` |
| `Math.log2(x)` | 以 2 为底的对数 | `x: number` | `number` | `Math.log2(8)` → `3` |
| `Math.log10(x)` | 以 10 为底的对数 | `x: number` | `number` | `Math.log10(1000)` → `3` |
| `Math.sign(x)` | 符号函数 (-1/0/1) | `x: number` | `-1\|0\|1` | `Math.sign(-7)` → `-1` |
| `Math.PI` | 圆周率 π (常量) | — | `number` | `≈ 3.14159265...` |
| `Math.E` | 自然常数 e (常量) | — | `number` | `≈ 2.71828182...` |

---

### 7.3 Number 对象常用方法查询表

| 方法 | 功能描述 | 参数 | 返回类型 | 陷阱/注意事项 |
|------|---------|------|---------|-------------|
| `Number.isNaN(x)` | 严格检测是否为 `NaN` | `x: any` | `boolean` | 不做类型转换, 优于全局 `isNaN()` |
| `Number.isFinite(x)` | 检测是否为有限数 | `x: any` | `boolean` | 不做类型转换, 优于全局 `isFinite()` |
| `Number.isInteger(x)` | 检测是否为整数 | `x: any` | `boolean` | `Number.isInteger(1.0)` → `true` |
| `Number.isSafeInteger(x)` | 是否在安全整数范围内 | `x: any` | `boolean` | 范围: $-(2^{53}-1)$ 到 $2^{53}-1$ |
| `Number.parseInt(str, radix)` | 解析字符串为整数 | `str: string, radix?: number` | `number\|NaN` | 始终显式传入 `radix=10` |
| `Number.parseFloat(str)` | 解析字符串为浮点数 | `str: string` | `number\|NaN` | 不接受进制参数 |
| `Number.MAX_SAFE_INTEGER` | 最大安全整数 (常量) | — | `number` | `= 2^53 - 1 = 9007199254740991` |
| `Number.MIN_SAFE_INTEGER` | 最小安全整数 (常量) | — | `number` | `= -(2^53 - 1)` |
| `Number.POSITIVE_INFINITY` | 正无穷大 (常量) | — | `number` | 等同于全局 `Infinity` |
| `Number.EPSILON` | 浮点最小精度差 (常量) | — | `number` | `≈ 2.22e-16`, 用于浮点比较 |
| `(num).toFixed(n)` | 保留 n 位小数 (字符串) | `n: number` | `string` | 返回**字符串**, 不是数字! |
| `(num).toString(radix)` | 转为指定进制字符串 | `radix?: 2-36` | `string` | `(255).toString(16)` → `"ff"` |
| `(num).toPrecision(n)` | 指定有效位数 (字符串) | `n: number` | `string` | `(123.456).toPrecision(5)` → `"123.46"` |

---

> **本章小结**
>
> 本章系统地覆盖了 JavaScript 中所有核心的运算与控制流工具:
>
> - **运算符**: 从算术、赋值、比较 (坚守 `===`) 到位运算的二进制世界。
> - **逻辑模式**: 理解 `&&` 的短路、`||` 的默认值陷阱、以及 `??` 对 `null`/`undefined` 的精准守卫。
> - **数学工具**: `Math` 对象提供了从舍入到随机的完整数学工具链。
> - **流程控制**: `if/switch/三元` 构建决策树, 六种循环结构覆盖从计数到迭代的各类场景。
> - **代码质量**: 大括号强制性、提前返回模式和显式括号是写出健壮代码的基石。
>
