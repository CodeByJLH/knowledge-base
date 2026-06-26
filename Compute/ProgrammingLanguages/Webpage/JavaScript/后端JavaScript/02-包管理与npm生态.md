# 第二章: Node.js 模块 (Modules) 与包管理 (Package Management) 完全指南

> **核心规范**: ECMAScript 2025 (ES16) | Node.js LTS | 所有代码默认运行于严格模式 (strict mode)

---

## 目录

1. [核心概念通俗拆解](#1-核心概念通俗拆解)
2. [Node.js 的三大模块分类](#2-Node.js 的三大模块分类)
3. [两大模块系统深度对比 (重点)](#3-两大模块系统深度对比 (重点))
4. [package.json 核心文件深度详解](#4-package.json 核心文件深度详解)
5. [四大包管理与执行工具深度介绍](#5-四大包管理与执行工具深度介绍)
6. [核心实操: 常用命令横向对比速查](#6-核心实操: 常用命令横向对比速查)
7. [ 模块解析&锁文件&条件导出与发包](#7-模块解析&锁文件&条件导出与发包)
8. [常见问题速查表(FAQ)](#8-常见问题速查表(FAQ))
9. [附录: 选型建议 (2026 视角)](#9-附录-选型建议 (2026 视角))

---

## 1. 核心概念通俗拆解

### 1.1 什么是模块 (Module)?

想象你在造一辆汽车。发动机、变速箱、刹车系统分别由不同的工厂独立制造, 每个部件只对外暴露"接口" (比如刹车踏板), 内部怎么实现你不需要知道。这就是**模块**的思想。

在 Node.js 里, **一个 `.js` 文件就是一个模块**。它专注做一件事, 只把需要让外界使用的函数或变量"导出"出去。

模块化解决了三大痛点:

- **命名冲突**: 每个文件有独立作用域, 变量不会互相污染
- **代码复用**: 写一次, 在任何地方 `import` 使用
- **可维护性**: 改动一个模块, 不会影响其他模块

### 1.2 什么是包 (Package)?

> **模块是文件, 包是文件夹。**

一个**包**就是一个包含了若干模块、并附带 `package.json` 描述文件的文件夹。`package.json` 是这个包的"身份证", 记录了它的名字、版本、作者和依赖关系。

```
my-package/
├── package.json    ← 身份证, 没有它就不算一个"包"
├── index.js        ← 主入口模块
└── utils/
    └── helper.js   ← 辅助模块
```

**简单记**: 所有的包都包含模块, 但不是所有的模块都是包。

---

## 2. Node.js 的三大模块分类

### 2.1 核心模块 / 内置模块 (Core Modules)

Node.js 官方自带, 无需安装, 直接引入即用。现代写法推荐加 `node:` 前缀。

**ESM 写法:**

```js
import { readFileSync } from 'node:fs';      // 从 Node.js 自带的文件系统工具箱里, 取出"同步读文件"这把锤子
import { join } from 'node:path';            // 再取出"路径拼接"这把尺子

const data = readFileSync(join('src', 'data.txt'), 'utf8'); // 用这两把工具: 先拼出路径, 再去读文件
console.log(data);                           // 把读到的文字内容打印出来看看
```

**CJS 写法 (对比):**

```js
const { readFileSync } = require('node:fs'); // 用 CJS 老写法把同一把锤子取出来
const { join } = require('node:path');       // 同上
```

> Note: *带 `node:` 前缀是 Node.js 12+ 官方推荐的现代写法, 能避免与同名第三方包产生歧义。*

**常用内置模块速览:**

| 模块 | 用途 |
|------|------|
| `node:fs` | 文件读写 |
| `node:path` | 路径处理 |
| `node:http` | 创建 HTTP 服务器 |
| `node:os` | 获取操作系统信息 |
| `node:crypto` | 加密/哈希运算 |
| `node:events` | 事件监听与触发 |
| `node:stream` | 流式数据处理 |
| `node:url` | URL 解析与格式化 |

> 查看所有nodejs内置模块: `node -e "console.log(require('module').builtinModules)"`

---

### 2.2 自定义模块 / 文件模块 (Local Modules)

开发者自己编写的 `.js` 文件。引入时**必须使用相对路径** (`./` 或 `../`), 否则 Node.js 会去 `node_modules` 里找, 导致报错。

**第一步: 导出 (`math.js`):**

```js
// ESM 写法: 在函数定义前直接加上 export, 就是在门上贴告示: "这个可以借给外面用"
export const add      = (a, b) => a + b;
export const multiply = (a, b) => a * b;
```

```js
// CJS 写法 (对比): 把要导出的东西, 打包进 module.exports 这个"出口快递盒"里
module.exports = {
  add:      (a, b) => a + b,
  multiply: (a, b) => a * b,
};
```

**第二步: 引入 (`app.js`):**

```js
// ESM: 从当前目录下的 math.js 文件里, 把 add 和 multiply 这两个工具取出来
import { add, multiply } from './math.js';
console.log(add(2, 3));       // 打印 5
console.log(multiply(4, 5));  // 打印 20
```

```js
// CJS (对比): 打开同目录的 math.js 快递盒, 把里面的工具解出来
const { add, multiply } = require('./math.js');
```

> Note: *ESM 模式下引入本地文件时, `.js` 后缀**不可省略**。这与 TypeScript 或打包工具的行为不同, 请注意区分。*

---

### 2.3 第三方模块 (Third-party Modules)

由全球开发者发布在 [npmjs.com](https://www.npmjs.com) 上的包。**用之前必须先安装**, 安装后会出现在项目的 `node_modules/` 目录里。

**第一步: 安装:**

```bash
npm install dayjs   # 告诉 npm: 去 npmjs.com 上把 dayjs 这个包下载下来, 放进本项目
```

**第二步: 引入使用:**

```js
import dayjs from 'dayjs';                    // 把刚装好的 dayjs 日期工具搬进来
console.log(dayjs().format('YYYY-MM-DD'));    // 用 dayjs 把"今天"格式化成年-月-日的形式打印出来
```

---

## 3. 两大模块系统深度对比 (重点)

由于历史原因, Node.js 目前并存两套规范。理解它们的本质区别, 是迈向现代 Node.js 开发的必经之路。

### 3.1 CommonJS (CJS) — 老派同步规范

Node.js 早期自创的规范, 诞生于浏览器模块标准统一之前。

- **加载方式**: **同步 (Synchronous)** — 代码执行到 `require()` 时, 程序会**停下来等待**文件加载完毕, 才继续往下跑
- **适用场景**: 服务端脚本 (文件就在本机磁盘, 同步加载延迟可接受)
- **文件标识**: `.cjs` 后缀, 或项目 `type` 为 `"commonjs"` 时的 `.js` 文件

```js
// 程序跑到这一行时会暂停: 等 node:path 模块加载完, 才继续往下执行
const { join } = require('node:path');

// 把 greet 函数装进"出口快递盒", 其他文件 require 本文件时就能拿到它
module.exports = { greet: (name) => `Hello, ${name}!` };
```

---

### 3.2 ECMAScript Modules (ESM) — 现代异步规范

浏览器与 Node.js 共同遵循的**官方现代标准**, ES6 (2015) 引入, Node.js 12+ 正式稳定支持。

- **加载方式**: **静态分析 + 异步 (Asynchronous)** — `import` 语句在代码执行前就被引擎扫描并**并行预加载**, 不阻塞主线程
- **适用场景**: 现代前端工程, Node.js 18+ 新项目 (强烈推荐)
- **文件标识**: `.mjs` 后缀, 或项目 `type` 为 `"module"` 时的 `.js` 文件

```js
// 这行在程序"启动前"就被引擎扫描好了, 不会在运行时阻塞
import { join } from 'node:path';

// 在函数定义前加 export, 直接打上"可对外使用"的标签
export const greet = (name) => `Hello, ${name}!`;
```

---

### 3.3 如何切换到 ESM 模式

在 `package.json` 中加入一个字段, 即可让整个项目切换到 ESM:

```json
{
  "name": "my-app",
  "type": "module"
}
```

**完整规则速查:**

| 条件 | 结果 |
|------|------|
| `package.json` 里 `"type": "module"` | 项目内所有 `.js` 默认使用 ESM |
| `package.json` 里 `"type": "commonjs"` (默认) | 项目内所有 `.js` 默认使用 CJS |
| 文件后缀为 `.mjs` | **始终**使用 ESM, 无视 `type` 字段 |
| 文件后缀为 `.cjs` | **始终**使用 CJS, 无视 `type` 字段 |

> **黄金法则**: **新项目统一使用 ESM**。只有维护老项目或使用某些不支持 ESM 的旧工具时, 才保留 CJS。

---

## 4. package.json 核心文件深度详解

`package.json` 是项目的**身份证与指挥官** — 它告诉 Node.js 这个项目叫什么、怎么运行、依赖哪些包。运行 `npm init -y` 即可在当前目录生成一个默认模板。

```json
{
  "name": "my-awesome-app",
  "version": "1.2.0",
  "description": "一个演示 Node.js 模块系统的示例应用",
  "author": "Alice <alice@example.com>",
  "license": "MIT",

  "type": "module",
  "main": "src/index.js",

  "scripts": {
    "start":  "node src/index.js",
    "dev":    "nodemon src/index.js",
    "build":  "tsc --outDir dist",
    "lint":   "eslint src/**/*.js"
  },

  "dependencies": {
    "express": "^4.18.2",
    "axios":   "~1.6.0",
    "dayjs":   "1.11.10"
  },

  "devDependencies": {
    "nodemon":    "^3.0.1",
    "eslint":     "^8.50.0",
    "typescript": "^5.2.2"
  }
}
```

---

### 4.1 基础元数据

| 字段 | 说明 | 规范 |
|------|------|------|
| `name` | 包/项目名称 | **全小写**, 可用 `-` 连字符, 不能有空格或大写字母 |
| `version` | 版本号 | 必须遵循语义化版本 `X.Y.Z` (见下方) |
| `description` | 一句话描述 | 发布到 npm 时显示在搜索结果里 |
| `author` | 作者信息 | 格式为 `"姓名 <邮箱>"` |
| `license` | 开源协议 | 如 `"MIT"`, `"ISC"`, `"Apache-2.0"` |

**语义化版本 X.Y.Z 三段规则:**

```
  1  .  2  .  0
  ↑     ↑     ↑
MAJOR  MINOR PATCH

MAJOR: 有"破坏性"改动, 旧版代码调用新版可能报错 → 升这位
MINOR: 新增了功能, 但完全向下兼容 → 升这位
PATCH: 只修了 bug, 没有任何新功能 → 升这位
```

---

### 4.2 执行与入口

**`"main"`**: 当你把自己的包发布到 npm, 别人 `import 'your-package'` 时, Node.js 会加载 `main` 指定的这个文件作为入口。

**`"scripts"`**: 脚本别名机制。把复杂的命令藏在简短的名字后面, 通过 `npm run <名字>` 触发:

```bash
npm run dev    # 实际执行: nodemon src/index.js (把长命令藏在短名字后面)
npm run build  # 实际执行: tsc --outDir dist
npm start      # start 和 test 是特殊名字, 可以省略 run 直接执行
```

> Note: *`scripts` 里的命令会优先在本地 `node_modules/.bin/` 里找可执行文件, 所以不需要全局安装 `nodemon` 也能在脚本里用它。*

---

### 4.3环境控制 (`type` 字段)

```json
"type": "module"     // 开启 ESM 模式, 项目内 .js 文件使用 import/export
"type": "commonjs"   // 保持 CJS 模式 (默认值, 不写这行效果相同)
```

---

### 4.4 核心依赖区深度对比

| | `dependencies` | `devDependencies` |
|--|----------------|-------------------|
| **中文名** | 生产依赖 | 开发依赖 |
| **一句话** | 程序**跑起来**必须要用的包 | 只在**开发/构建阶段**需要的工具 |
| **典型包** | `express`, `axios`, `dayjs`, `mongoose` | `nodemon`, `webpack`, `eslint`, `typescript` |
| **安装命令** | `npm install <pkg>` | `npm install <pkg> --save-dev` 或 `-D` |
| **生产部署** | ✅ **会被安装**到服务器 | ❌ **不会安装** (`npm install --production` 跳过) |

> **为什么必须严格区分?** 把 `eslint` 错放进 `dependencies`, 服务器部署时就会多下载几十 MB 无用的代码检查工具, 拖慢构建速度, 增加安全攻击面。**一包归一家, 不能乱放。**

---

### 4.5 版本符号密码

以 `express` 当前版本 `4.18.2` 为例:

| 写法 | 名称 | 允许安装的版本范围 | 一句话记忆 |
|------|------|--------------------|------------|
| `"^4.18.2"` | 插入符 | `>=4.18.2 <5.0.0` | 主版本不变, 随便升 |
| `"~1.6.0"` | 波浪号 | `>=1.6.0 <1.7.0` | 只允许打补丁, 不升级功能 |
| `"1.11.10"` | 精确锁定 | 只有 `1.11.10` | 一个版本都不差 |

```json
"dependencies": {
  "express": "^4.18.2",  // 主版本钉死在 4, 次版本和补丁可以自动跟进
  "axios":   "~1.6.0",   // 次版本钉死在 1.6, 只允许小 bug 修复更新
  "dayjs":   "1.11.10"   // 完全锁死, 任何自动升级都拒绝
}
```

> **经验法则**: 日常开发用 `^` 跟进新功能; 对稳定性要求极高的核心依赖用 `~` 甚至裸版本号; `package-lock.json` / `pnpm-lock.yaml` 才是版本锁定的**终极防线**, 务必提交进 Git 仓库。

---

## 5. 四大包管理与执行工具深度介绍

### 5.1 npm — 官方正统、生态基石

`npm` (Node Package Manager) 随 Node.js 捆绑安装, 背后连接着世界最大的软件注册表 [npmjs.com](https://www.npmjs.com), 托管超过 200 万个开源包。

早期 npm (v1/v2) 因**没有 lock 文件**、**依赖嵌套地狱**、**安装极慢**等问题饱受诟病。但经过多年迭代:

- **npm v5** (2017): 引入 `package-lock.json`, 解决版本不一致问题
- **npm v7** (2020): 引入 `workspaces` (Monorepo 支持), 自动安装 `peerDependencies`
- **npm v10** (2023+): 性能与安全性大幅提升, 已相当成熟稳定

> **地位**: 无论你用什么包管理器, 背后的**注册表 (Registry)** 仍然是 npmjs.com。npm 是整个 Node.js 生态的基础设施。

---

### 5.2 Yarn — 曾经的破局者

2016 年, Facebook 联合 Google 发布 Yarn, 直接炮轰当年 npm v3 的三大致命伤:

| 问题 | Yarn 的解法 |
|------|-------------|
| **安装极慢** | 引入**并行下载**, 多个包同时下载, 速度提升数倍 |
| **版本不一致** | 发明 `yarn.lock`, 精确锁定所有依赖的版本, 保证"我电脑能跑"=CI 服务器能跑 |
| **无本地缓存** | 引入**本地离线缓存**, 已下载过的包直接从缓存读取, 断网也能装包 |

Yarn 的出现倒逼了 npm 大幅改进。**如今它的核心优势已被 npm 和 pnpm 追平甚至超越**, 新项目更推荐直接选择 pnpm。

---

### 5.3 pnpm — 当今的性能与空间之王

pnpm (Performant npm) 的核心黑科技是**全局内容寻址存储 (Content-Addressable Store)** + **硬链接/符号链接**。

**问题场景**: 你的电脑上有 100 个项目, 每个都用了 `lodash@4.17.21`。

```
npm / Yarn 的做法 (低效):
  项目A/node_modules/lodash/  ← 完整拷贝 (约 1.4MB)
  项目B/node_modules/lodash/  ← 又一份完整拷贝
  项目C/node_modules/lodash/  ← 再一份拷贝
  ... 100 个项目 = 100 份拷贝 = 白白浪费 139MB 磁盘空间

pnpm 的做法 (高效):
  ~/.pnpm-store/v3/files/...  ← 全球唯一一份真实文件
  项目A/node_modules/lodash  →  硬链接 ↗ (只是一个"指针", 几乎不占空间)
  项目B/node_modules/lodash  →  硬链接 ↗ (指向同一份真实文件!)
  项目C/node_modules/lodash  →  硬链接 ↗ (还是同一份!)
  ... 100 个项目 = 1 份文件 + 99 个硬链接 ≈ 节省 139MB
```

**额外彩蛋 — 消灭幽灵依赖 (Phantom Dependencies):**

npm/Yarn 使用"扁平化 `node_modules`"结构, 导致你可以在代码里直接 `import` 一个你**没有在 `package.json` 里声明**的包 (因为它是某个依赖的依赖, 被扁平化暴露出来了)。这叫**幽灵依赖**: 一旦那个包升级或被删除, 你的代码就会莫名其妙崩溃。

pnpm 使用严格的**符号链接 (symlink)** 结构: 项目代码**只能**访问 `package.json` 里明确声明的包。访问未声明的包直接报错, 从根源上消灭了幽灵依赖。

---

### 5.4 npx — 包执行工具 (一次性神器)

`npx` 随 npm 5.2+ 捆绑安装, 解决了"我只是想用一次这个工具, 不想永久安装它"的痛点。

**旧方式 — 全局安装 (污染全局环境):**

```bash
npm install -g create-react-app  # 把工具永久装进全局, 版本可能落后, 占磁盘空间
create-react-app my-app
npm uninstall -g create-react-app  # 用完还得手动清理
```

**新方式 — npx (干净利落):**

```bash
npx create-react-app my-app  # 自动下载最新版, 创建项目, 执行完毕后自动清理, 全局环境保持干净
```

**npx 执行优先级顺序:**

```
① 先查项目本地 node_modules/.bin/ → 有就直接用
② 再查系统全局安装目录 → 有就直接用
③ 都没有 → 临时从 npmjs.com 下载最新版 → 执行 → 自动清理
```

> Note: *npx 还能运行特定版本的工具: `npx node@20 -e "console.log(process.version)"`, 在不安装 Node.js 版本管理器的情况下临时切换版本。*

---

## 6. 核心实操: 常用命令横向对比速查

| 操作 | npm | yarn | pnpm |
|------|-----|------|------|
| **初始化项目** | `npm init -y` | `yarn init -y` | `pnpm init` |
| **安装全部依赖** | `npm install` | `yarn` | `pnpm install` |
| **安装生产依赖** | `npm install axios` | `yarn add axios` | `pnpm add axios` |
| **安装开发依赖** | `npm install eslint -D` | `yarn add eslint --dev` | `pnpm add eslint -D` |
| **全局安装包** | `npm install -g nodemon` | `yarn global add nodemon` | `pnpm add -g nodemon` |
| **卸载包** | `npm uninstall axios` | `yarn remove axios` | `pnpm remove axios` |
| **运行脚本** | `npm run dev` | `yarn dev` | `pnpm dev` |
| **查看过时依赖** | `npm outdated` | `yarn outdated` | `pnpm outdated` |
| **升级所有依赖** | `npm update` | `yarn upgrade` | `pnpm update` |

**npx 经典用法:**

```bash
# 临时下载 create-react-app 最新版, 创建项目, 用完即弃, 不留任何痕迹在全局
npx create-react-app my-app
```

> Note: *现代前端项目推荐使用 `npm create vite@latest` 或 `pnpm create vite` 代替 CRA, 速度更快, 功能更现代。*

---

## 7. 模块解析&锁文件&条件导出与发包

基础概念讲完后, 还有一些实际开发中**高频遇到但容易被忽略**的关键细节。补齐这些知识, 你就能从"会用"真正跨入"精通"的门槛。

### 7.1 模块解析算法: Node.js 如何找到你的文件？

当你写下 `import express from 'express'` 或 `require('./utils')`, Node.js 背后有一套**固定的查找规则**。搞懂它, 遇到"模块找不到"的错误时, 你就能秒懂原因。

#### 核心模块优先

无论名字是否与第三方包冲突, Node.js **永远先检查核心模块**。这就是为什么推荐加 `node:` 前缀(如 `import { readFile } from 'node:fs'`)——彻底避免与用户包重名。

#### 路径模块(以 `/`、`./` 或 `../` 开头)

- **精确文件**: 按你写的路径查找, 如果没加扩展名, 会依次尝试补全: `.js` → `.json` → `.node`(C++ 插件)
- **文件夹**: 如果路径指向一个文件夹, Node.js 会在里面找 `package.json` 的 `main` 字段, 或默认的 `index.js`

```js
// 假设你写了: import './utils'
// 解析顺序: 
// 1. ./utils.js
// 2. ./utils.json
// 3. ./utils.node
// 4. ./utils/package.json → 读 main 字段 → 定位到入口文件
// 5. ./utils/index.js
```

#### 裸模块(如 `import 'lodash'`)

这是第三方包的写法。Node.js 会从**当前文件所在目录**开始, 逐层向上搜索 `node_modules` 文件夹, 直到系统根目录: 

```text
/path/to/your/project/src/app.js
  → 找 /path/to/your/project/src/node_modules/lodash
  → 找不到就往上
  → 找 /path/to/your/project/node_modules/lodash
  → 还找不到就继续
  → 直到 /node_modules/lodash
```

找到后, 如果该目录有 `package.json`, 则用 `main` 字段作为入口；否则默认取 `index.js`。

> **为什么 pnpm 能阻止幽灵依赖？**
> pnpm 的 `node_modules` 下**只有**你在 `package.json` 里声明的包, 且它们通过符号链接指向一个虚拟存储。你无法访问未声明的包, 因为磁盘上根本不存在那个路径——解析算法直接失败, 而不是意外暴露。

------

### 7.2 锁文件详解: 为什么必须提交到 Git？

你肯定见过 `package-lock.json`、`yarn.lock`、`pnpm-lock.yaml`。它们的作用完全一样: **锁定依赖的精确版本以及依赖的依赖(整棵依赖树)**。

#### 没有锁文件时的灾

假设你的 `package.json` 写的是 `"express": "^4.18.2"`。今天安装, `^` 会拿到 `4.18.2`；三个月后同事执行 `npm install`, `^` 可能拿到了 `4.19.0`(因为 Express 发布了兼容的次版本)。你俩的 `node_modules` 内容**不同**, 导致"本地能跑, 上线就崩"的灵异事件。

#### 锁文件的作用

锁定文件记录了每个依赖的**精确版本号**和**完整性哈希值**(如 `sha512`)。从此任何人执行 `npm install` 都会下载完全相同的依赖树。

```json
// package-lock.json 中的一条记录
"express": {
  "version": "4.18.2",
  "resolved": "https://registry.npmjs.org/express/-/express-4.18.2.tgz",
  "integrity": "sha512-...",
  "requires": {
    "accepts": "~1.3.8",
    "body-parser": "1.20.1"
    // ... 整棵树都锁死
  }
}
```

> **黄金法则**: 锁文件**必须提交到 Git**, 但**绝不能手动编辑**。
> `node_modules/` 永远加入 `.gitignore`, 而锁文件要随代码一起推送。

#### 更新依赖的正确姿势

不是永远不升级。当你主动想升级时: 

```bash
# npm: 更新某个包到最新兼容版本(按 package.json 中 ^/~ 规则)
npm update express

# 想升级到新的大版本？直接修改 package.json 里的版本号, 再重新安装
npm install express@5.0.0
```

升级后锁文件会自动更新, 再提交一次即可。

------

### 7.3 条件导出(Conditional Exports): 一个包同时支持 ESM 和 CJS

如果你**写一个库要发布到 npm**, 这个知识点**必须掌握**。它允许你在同一个包内, 根据用户引入方式的不同(`import` 或 `require`), 返回不同的代码入口。

#### 老式做法(`main` 字段)的缺陷

```json
{
  "main": "dist/index.js"   // 不管用户用 import 还是 require, 都给这一个文件
}
```

问题: `dist/index.js` 要么是 CJS 格式, 要么是 ESM 格式。无法同时满足两种用户。如果你只提供 ESM 版, CJS 用户 `require()` 它就会报错；反之亦然。

#### 条件导出(`exports` 字段)

```json
{
  "name": "my-lib",
  "type": "module",
  "exports": {
    ".": {                // 表示包的默认入口, 即 import 'my-lib'
      "import": "./dist/esm/index.js",
      "require": "./dist/cjs/index.js"
    },
    "./utils": {          // 子路径: import 'my-lib/utils'
      "import": "./dist/esm/utils.js",
      "require": "./dist/cjs/utils.js"
    }
  }
}
```

- 当用户使用 `import myLib from 'my-lib'` → Node.js 会读 `"import"` 字段 → 给你 ESM 版文件
- 当用户使用 `const myLib = require('my-lib')` → 读 `"require"` 字段 → 给你 CJS 版文件

#### 7.3.3 更高级的条件: `default` 兜底 + 开发/生产分支

```json
{
  "exports": {
    ".": {
      "development": "./src/index.js",    // 本地开发时直接源码, 方便调试
      "production":  "./dist/index.min.js",
      "import":      "./dist/index.mjs",
      "require":     "./dist/index.cjs",
      "default":     "./dist/index.cjs"   // 未知环境下兜底
    }
  }
}
```

> **注意**: 一旦你写了 `exports` 字段, 所有未在 `exports` 中暴露的路径(比如 `my-lib/internal/secret.js`)都会被**完全屏蔽**, 外界无法访问。这比 `main` 更安全, 能强制包的封装边界。

------

### 7.4 npm scripts 高级技巧: 钩子、并行、跨平台

`package.json` 中的 `scripts` 不止能简单运行命令。用好下面几个技巧, 开发体验飙升。

#### pre/post 钩子

任何脚本都可以自动添加 `pre` 和 `post` 前缀的生命周期钩子。

```json
{
  "scripts": {
    "prebuild": "npm run clean",    // build 执行前, 自动执行 prebuild
    "build": "tsc",
    "postbuild": "npm run notify"   // build 执行后, 自动执行 postbuild
  }
}
```

运行 `npm run build` 的完整顺序: `prebuild` → `build` → `postbuild`。非常适合做清理、通知、上传等辅助动作。

#### 并行与串行运行多个脚本

- **串行**(`&&`): 前一个成功才执行后一个

  ```bash
  npm run lint && npm run test && npm run build
  ```

- **并行**(`&` 或 使用 `npm-run-all` 工具): 同时跑, 适合启动多个监听服务

  ```bash
  # 原生 bash 方式(Windows 下可能不兼容)
  npm run dev:server & npm run dev:client
  
  # 推荐安装 npm-run-all 包, 写起来更优雅
  npm-run-all --parallel dev:server dev:client
  ```

#### 跨平台兼容问题

`rm -rf dist` 这种命令在 Windows 上会失败。解决方案: 

- **使用 Node 脚本**: 写一个 `clean.js` 调用 `fs.rm`, 然后在 `scripts` 里 `node clean.js`
- **使用跨平台工具**: `rimraf`(`npm install rimraf -D`), 然后在脚本里 `rimraf dist`
- **使用 `shx`**: 模拟 Unix 命令的包装器

```json
{
  "scripts": {
    "clean": "rimraf dist",           // Windows / Linux / macOS 通吃
    "copy": "shx cp src/*.json dist/" // 跨平台复制文件
  }
}
```

------

### 7.5 发布自己的 npm 包(入门版)

当你写了一个好用的工具, 想分享给全世界——按以下步骤操作即可。

#### 准备工作

1. 在 [npmjs.com](https://npmjs.com/) 注册账号
2. 本地终端登录: `npm login`(输入用户名、密码、邮箱)
3. 确保包名没有重复(去官网搜索, 或执行 `npm search 你的包名`)

#### 编写包的入口

在 `package.json` 中至少要有: 

```json
{
  "name": "your-awesome-lib",
  "version": "1.0.0",
  "main": "index.js",      // 或用 "exports"(见 7.3 节)
  "files": ["dist", "lib"] // 只打包这些文件夹, 忽略测试/源码等
}
```

创建 `.npmignore` 文件(作用类似 `.gitignore`), 排除不必要的内容: 

```text
src/        # 源代码(用户只想要编译后的 dist)
test/
.git/
.eslintrc
```

#### 发布与更新

```bash
npm publish      # 第一次发布

# 后续更新
npm version patch   # 版本号从 1.0.0 → 1.0.1(自动打 git tag)
npm publish
```

> **注意**: 每次发布必须升级版本号, 否则 npm 会拒绝覆盖已存在的版本。

#### 私有包(公司内部使用)

- 使用私有 npm registry(如 Verdaccio 自建、GitHub Packages、阿里云 npm 镜像)
- 或者购买 npm 组织账号的私有包功能(付费)

配置 registry 地址: 

```bash
npm set registry https://your-private-registry.com/
npm publish    # 就会推送到私有仓库
```

------

## 8. 常见问题速查表(FAQ)

| 问题                                                        | 解决方案                                                     |
| :---------------------------------------------------------- | :----------------------------------------------------------- |
| `Cannot find module 'xxx'`                                  | ① 检查包名是否写错；② 执行 `npm install` 确认已安装；③ 裸模块会向上找 `node_modules`, 确认没有缺失 |
| `SyntaxError: Cannot use import statement outside a module` | 项目当前是 CJS 模式。在 `package.json` 中加入 `"type": "module"`, 或将文件后缀改为 `.mjs` |
| `ERR_REQUIRE_ESM`(用 `require` 加载一个 ESM 包)             | 要么将该包改用 `import` 加载, 要么寻找该包的 CJS 版本(许多现代包已只提供 ESM) |
| 幽灵依赖导致的意外报错                                      | 迁移到 pnpm, 它会禁止访问未声明的包；或者用 `npm ls` 检查哪些包没声明就用了 |
| 锁文件冲突(多人协作时 Git 冲突)                             | 删除旧锁文件, 重新 `npm install` 生成新文件, 再提交。**不要**手动合并锁文件 |
| 想临时用某个包, 但不装到依赖里                              | `npx <package-name>` (如 `npx eslint --init`), 执行后自动清理 |

---

## 9. 附录: 选型建议 (2026 视角)

| 场景 | 推荐工具 | 理由 |
|------|----------|------|
| 全新项目 | **pnpm** | 节省磁盘, 严格依赖管理, 速度最快 |
| Monorepo 大型项目 | **pnpm workspaces** | 原生支持, 性能最优 |
| 维护老项目 | **npm** 或 **yarn** | 兼容性最佳, 迁移成本低 |
| 临时执行工具 | **npx** | 保持全局环境干净 |
| CI/CD 流水线 | **pnpm** + lock 文件 | 速度快 + 版本精确锁定 |
