# Node.js 包管理全指南

> 作者视角: 10 年 Node.js 架构经验 | 深入原理 × 完整命令手册 × 工程化最佳实践

---

## 目录

1. [核心原理与机制](#1-核心原理与机制)
   - 1.1 [依赖树结构演进](#11-依赖树结构演进)
   - 1.2 [锁定文件深度解析](#12-锁定文件深度解析)
   - 1.3 [pnpm 的革新设计](#13-pnpm-的革新设计)
2. [package.json 企业级详解](#2-packagejson-企业级详解)
3. [包管理命令全集](#3-包管理命令全集)
   - 3.1 [基础操作](#31-基础操作)
   - 3.2 [运行环境](#32-运行环境)
   - 3.3 [清理与检查](#33-清理与检查)
   - 3.4 [版本控制](#34-版本控制)
   - 3.5 [核心参数详解](#35-核心参数详解)
4. [高级实战与最佳实践](#4-高级实战与最佳实践)
   - 4.1 [镜像源管理](#41-镜像源管理)
   - 4.2 [全局权限问题处理](#42-全局权限问题处理)
   - 4.3 [Monorepo 与 pnpm workspaces](#43-monorepo-与-pnpm-workspaces)

---

## 1. 核心原理与机制

### 1.1 依赖树结构演进

#### npm v2 时代: 递归嵌套结构

在 npm v3 之前, 依赖关系采用**严格递归嵌套**的目录结构存储。每个包的依赖都完整地放置在该包自己的 `node_modules` 子目录下, 形成一棵深度嵌套的树。

```
# npm v2 的目录结构示意
node_modules/
└── package-A@1.0.0/
    └── node_modules/
        └── package-B@1.0.0/
            └── node_modules/
                └── package-C@1.0.0/
└── package-D@1.0.0/
    └── node_modules/
        └── package-B@1.0.0/   ← 与上面完全相同的包被重复安装！
            └── node_modules/
                └── package-C@1.0.0/
```

**核心问题: **
- **磁盘空间浪费**: 相同版本的包被多次重复下载和存储。
- **路径过长**: Windows 系统存在 260 字符路径限制(`MAX_PATH`), 嵌套过深会直接报错。
- **安装速度慢**: 大量重复 I/O 操作。

---

#### npm v3+ / yarn v1: 扁平化(Flat)结构

从 npm v3 开始, 引入了**依赖提升(Hoisting)**机制。算法会尽可能地将所有依赖"提升"到顶层 `node_modules` 目录, 只有在版本冲突时才保留嵌套。

```
# npm v3+ 扁平化目录结构
node_modules/
├── package-A@1.0.0/       ← 提升到顶层
├── package-B@1.0.0/       ← 提升到顶层(被 A 和 D 共享)
├── package-C@1.0.0/       ← 提升到顶层
└── package-D@1.0.0/
    └── node_modules/
        └── package-B@2.0.0/  ← 版本冲突, 无法提升, 保持嵌套
```

**提升的优点: ** 消除重复, 节省磁盘, 加快安装速度。

---

#### 扁平化的"后遗症": 幽灵依赖(Ghost Dependencies)

> **幽灵依赖**(Ghost Dependencies / Phantom Dependencies)是扁平化结构带来的最严重的工程化隐患之一。

**产生原因: **

由于提升机制, 某个你**没有在 `package.json` 中声明**的包, 因为被你的某个直接依赖所依赖, 被提升到了顶层 `node_modules`。你的代码因此可以 `require()` 到它——程序运行正常。

```javascript
// 你的 package.json 中只声明了 "express"
// 但 express 依赖 "debug", debug 被提升到顶层

// 你的代码中这样写——能运行, 但这是错的！
const debug = require('debug'); // ← 幽灵依赖！
```

**危险场景: **

```
# 第一天: 项目正常运行
node_modules/
├── express@4.18.0/
└── debug@4.3.4/     ← express 的依赖, 被提升了, 你的代码依赖了它

# 某天: express 升级, 不再依赖 debug, 或 debug 版本变更
node_modules/
├── express@4.19.0/
└── (debug 消失了, 或变成了 debug@2.x.x)
# → 你的程序在生产环境直接崩溃！
```

**解决方案: pnpm 的严格模式**(见 1.3 节), 通过软链接机制从根本上杜绝幽灵依赖。

---

### 1.2 锁定文件深度解析

锁定文件(Lockfile)是包管理工具在执行安装后自动生成的文件, 它**精确记录了每一个依赖(包括间接依赖)的确切版本号、下载地址和完整性哈希**。

| 工具 | 锁定文件名 |
|------|-----------|
| npm | `package-lock.json` |
| yarn | `yarn.lock` |
| pnpm | `pnpm-lock.yaml` |

#### 为什么必须将锁定文件提交到 Git？

考虑这个场景: 你的 `package.json` 中写着 `"lodash": "^4.17.0"`, `^` 符号允许安装 `4.x.x` 范围内的任意版本。

```
# 没有锁定文件的情况下: 
# 张三(2024年1月)执行 npm install → 安装 lodash@4.17.20
# 李四(2024年6月)执行 npm install → 安装 lodash@4.17.21(新版本发布了)
# CI/CD 服务器(每次构建)→ 可能安装不同版本

# 结果: 同一份代码, 三个人跑出不同的行为 → "在我这里能跑！"
```

**提交锁定文件后: ** 所有人 `npm ci` 安装的依赖版本字节级完全一致, 彻底消除"环境差异"问题。

> **团队规范: ** 锁定文件必须提交 Git, 且不应手动编辑。选择一种包管理器后, 在整个项目中保持一致(不要混用 npm/yarn/pnpm)。

---

#### `npm install` vs `npm ci` 的本质区别

这是面试高频题, 也是生产环境的重要实践。

| 对比维度 | `npm install` | `npm ci` |
|---------|--------------|---------|
| **适用场景** | 本地开发、添加新依赖 | CI/CD 流水线、生产构建 |
| **lockfile 处理** | 读取并可能**更新** lockfile | 严格遵守 lockfile, **不修改** |
| **package.json 优先级** | 以 `package.json` 为准, lockfile 为参考 | 以 `lockfile` 为准, 若与 `package.json` 不一致则**报错退出** |
| **node_modules 处理** | 增量更新(已有的不重装) | **先完全删除** `node_modules`, 再全量安装 |
| **速度** | 相对慢(需要解析依赖树) | **更快**(跳过依赖解析, 直接按 lockfile 安装) |
| **安全性** | 可能引入未预期的版本 | **完全可复现**, 适合生产 |

```bash
# 本地开发: 正常使用
npm install

# CI/CD 流水线、Docker 构建中: 必须使用
npm ci
```

---

#### package-lock.json 结构解析

```json
{
  "name": "my-project",
  "version": "1.0.0",
  "lockfileVersion": 3,
  "requires": true,
  "packages": {
    "": {
      "name": "my-project",
      "version": "1.0.0",
      "dependencies": {
        "express": "^4.18.2"
      }
    },
    "node_modules/express": {
      "version": "4.18.2",
      // ↑ 锁定的精确版本
      "resolved": "https://registry.npmjs.org/express/-/express-4.18.2.tgz",
      // ↑ 精确的下载地址
      "integrity": "sha512-5/PsL6iGOs/...==",
      // ↑ 包内容的 SHA-512 哈希, 防止包被篡改(供应链安全)
      "dependencies": {
        "accepts": "~1.3.8"
        // ↑ express 自身的依赖, 也被完整记录
      }
    }
  }
}
```

---

### 1.3 pnpm 的革新设计

pnpm(performant npm)通过两项核心技术彻底解决了 npm/yarn 的根本性问题。

#### 技术一: 基于内容寻址的存储(Content Addressable Storage, CAS)

pnpm 在全局维护一个**统一的包存储仓库**(默认位于 `~/.pnpm-store`), 采用**内容寻址**方式存储。

```
# 全局 Store 结构(概念示意)
~/.pnpm-store/
└── v3/
    └── files/
        ├── 00/
        │   └── abc123def456...  ← 以文件内容哈希命名
        ├── 1a/
        │   └── 7f8e9d0c1b2a...
        └── ...

# 关键特性: 
# - 同一文件(无论属于哪个包、哪个版本)在磁盘上只存储一次
# - 通过哈希值唯一标识, 天然去重
```

**效果: ** 如果你的 100 个项目都用了 `lodash@4.17.21`, 磁盘上只存储一份 lodash 的文件。

---

#### 技术二: 硬链接 + 软链接(Hard Links + Symlinks)的组合使用

这是 pnpm 最精妙的设计, 分两层理解: 

**第一层: 硬链接(Hard Link)—— 从 Store 到虚拟 Store**

```
# 安装时, pnpm 不复制文件, 而是创建硬链接
项目/node_modules/.pnpm/lodash@4.17.21/node_modules/lodash/chunk.js
    ↑ 这个文件是硬链接, 指向 ↓
~/.pnpm-store/v3/files/xx/abc123...

# 硬链接的本质: 两个目录项指向同一个 inode(磁盘数据块)
# 删除其中一个, 另一个不受影响
# 读写性能与普通文件完全相同
```

**第二层: 软链接(Symlink)—— 构建虚拟依赖树, 解决幽灵依赖**

```
项目/node_modules/
├── express → .pnpm/express@4.18.2/node_modules/express  (软链接)
│                                                          ↑ 只有 package.json 中声明的包才有软链接
└── .pnpm/  (虚拟 Store, 存放所有包的真实目录)
    ├── express@4.18.2/
    │   └── node_modules/
    │       ├── express/           ← 硬链接到 Store
    │       ├── accepts@1.3.8/ → ../../accepts@1.3.8/node_modules/accepts (软链接)
    │       └── ...
    └── accepts@1.3.8/
        └── node_modules/
            └── accepts/           ← 硬链接到 Store
```

**幽灵依赖为何被杜绝: **

> 顶层 `node_modules` 中**只有软链接**, 且只指向 `package.json` 中声明的包。`accepts` 虽然存在于 `.pnpm` 中, 但顶层没有它的软链接, 因此 `require('accepts')` 会直接报错——这正是我们想要的！

**三种方案对比总结: **

| 特性 | npm v3+ | yarn v1 | pnpm |
|------|---------|---------|------|
| 磁盘占用 | 高(项目级重复) | 高(项目级重复) | **极低**(全局共享) |
| 安装速度 | 慢 | 中 | **最快** |
| 幽灵依赖 | 存在 | 存在 | **不存在** |
| node_modules 结构 | 扁平 | 扁平 | 虚拟 + 软链接 |
| 磁盘利用方式 | 文件复制 | 文件复制 | **硬链接** |

---

## 2. package.json 企业级详解

以下是一份带完整注释的企业级 `package.json` 模板: 

```json
{
  // ───────────── 基础标识 ─────────────
  "name": "@myorg/awesome-service",
  // 包名。@myorg/ 是 npm scope(作用域), 用于组织私有包或命名空间

  "version": "2.1.0",
  // 遵循语义化版本(SemVer): 主版本.次版本.修订版本
  // MAJOR.MINOR.PATCH
  // MAJOR: 不兼容的 API 变更
  // MINOR: 向后兼容的新功能
  // PATCH: 向后兼容的 Bug 修复

  "description": "A production-grade Node.js microservice for order processing",
  // 简短描述, 发布到 npm 后会显示在搜索结果中

  "keywords": ["nodejs", "microservice", "order-processing"],
  // 关键词, 用于 npm 搜索索引

  "author": "Zhang San <zhangsan@example.com> (https://example.com)",
  // 作者信息, 格式: 名称 <邮件> (网址)

  "license": "MIT",
  // 许可证。企业内部包常用 "UNLICENSED" 或 "SEE LICENSE IN LICENSE.txt"

  "private": true,
  // ⚠️ 重要！设为 true 可防止意外 npm publish, 企业项目强烈推荐

  // ───────────── 运行时入口 ─────────────
  "main": "./dist/index.js",
  // CommonJS 入口点(Node.js require() 使用)
  // 指向构建产物目录, 而非源码

  "module": "./dist/index.esm.js",
  // ESM 入口点(非官方标准, 但 bundler 如 Webpack/Rollup 会识别)

  "types": "./dist/index.d.ts",
  // TypeScript 类型声明文件入口

  "exports": {
    // Node.js 12.7+ 支持的 "Package Exports", 优先级高于 main
    // 提供精细化控制, 防止用户引用包的内部路径
    ".": {
      "import": "./dist/index.esm.js",  // ESM 导入时使用
      "require": "./dist/index.cjs.js", // CJS require() 时使用
      "types": "./dist/index.d.ts"      // TypeScript 类型
    },
    "./utils": {
      // 允许 import { xxx } from '@myorg/awesome-service/utils'
      "import": "./dist/utils.esm.js",
      "require": "./dist/utils.cjs.js"
    }
    // 未在此声明的子路径将无法被外部访问(安全封装)
  },

  "bin": {
    // 将可执行文件注册到 PATH
    // 全局安装后, 可以直接在命令行使用 "awesome-cli" 命令
    "awesome-cli": "./bin/cli.js"
  },

  "files": [
    // 控制 npm publish 时打包哪些文件(白名单机制)
    // 推荐明确列出, 避免发布测试文件、源码等
    "dist/",
    "bin/",
    "README.md"
  ],

  // ───────────── 运行环境限制 ─────────────
  "engines": {
    // 声明兼容的 Node.js 和包管理器版本范围
    // 配合 .npmrc 中的 engine-strict=true 可强制校验
    "node": ">=18.0.0 <22.0.0",
    "npm": ">=9.0.0",
    "pnpm": ">=8.0.0"
  },

  "packageManager": "pnpm@8.15.4",
  // Node.js Corepack 支持的字段, 锁定团队使用的包管理器及其精确版本
  // 团队成员使用不同工具时会收到警告

  // ───────────── 脚本 ─────────────
  "scripts": {
    // ── 生命周期钩子(自动执行, 无需手动调用) ──
    "preinstall": "node ./scripts/check-env.js",
    // 在 npm install 之前执行, 常用于环境检查

    "prepare": "husky install",
    // 在 npm install 之后 AND npm publish 之前执行
    // 常用于初始化 Git hooks(husky)

    "prepublishOnly": "npm run build && npm run test",
    // 仅在 npm publish 前执行, 确保发布的是经过构建和测试的代码

    // ── 构建 ──
    "build": "tsc -p tsconfig.build.json",
    "build:watch": "tsc -p tsconfig.build.json --watch",

    // ── 开发 ──
    "dev": "nodemon --exec ts-node src/index.ts",
    "start": "node dist/index.js",
    // npm start 是特殊命令, 可直接运行(无需 run)

    // ── 测试 ──
    "pretest": "npm run lint",
    // test 的前置钩子: 运行测试前先做 lint 检查

    "test": "jest --coverage",
    // npm test 是特殊命令, 可直接运行(无需 run)

    "test:watch": "jest --watch",
    "test:e2e": "jest --config jest.e2e.config.js",

    // ── 代码质量 ──
    "lint": "eslint src --ext .ts,.tsx",
    "lint:fix": "eslint src --ext .ts,.tsx --fix",
    "format": "prettier --write \"src/**/*.{ts,tsx,json}\"",

    // ── 复合命令 ──
    "validate": "npm run lint && npm run test && npm run build",
    // && 串行执行: 前一个成功后才执行下一个

    "dev:full": "npm run build:watch & npm run dev",
    // & 并行执行(Unix): 两个命令同时运行(注意: Windows 不支持)
    // 推荐使用 concurrently 包来跨平台并行: 
    // "dev:full": "concurrently \"npm:build:watch\" \"npm:dev\""

    // ── 版本发布 ──
    "release:patch": "npm version patch && npm publish",
    "release:minor": "npm version minor && npm publish",
    "release:major": "npm version major && npm publish",

    // ── 清理 ──
    "clean": "rimraf dist node_modules/.cache",
    "clean:all": "rimraf dist node_modules"
  },

  // ───────────── 依赖分类 ─────────────
  "dependencies": {
    // 生产依赖: 程序运行时必须存在的包
    // 判断标准: 代码中 import/require 且在运行时会被执行到
    "express": "^4.18.2",
    "zod": "^3.22.4",
    "winston": "^3.11.0"
  },

  "devDependencies": {
    // 开发依赖: 仅在开发、构建、测试阶段使用, 生产环境不需要
    // 判断标准: 构建工具、测试框架、代码格式化工具、类型定义等
    "@types/express": "^4.17.21",
    "@types/node": "^20.10.0",
    "typescript": "^5.3.2",
    "jest": "^29.7.0",
    "eslint": "^8.54.0",
    "prettier": "^3.1.0",
    "husky": "^8.0.3",
    "nodemon": "^3.0.2",
    "rimraf": "^5.0.5"
  },

  "peerDependencies": {
    // 对等依赖: 声明本包需要宿主环境提供的依赖
    // 使用场景: 开发插件、框架扩展时使用
    // 示例: 你在开发一个 express 中间件, 你不打包 express, 
    //       而是要求使用者自己安装 express
    "react": ">=17.0.0",
    "react-dom": ">=17.0.0"
  },

  "peerDependenciesMeta": {
    // 标记某个 peerDependency 为可选的(不安装不会报警告)
    "react-dom": {
      "optional": true
    }
  },

  "optionalDependencies": {
    // 可选依赖: 安装失败不会导致整体安装失败
    // 使用场景: 平台特定的原生模块、性能优化模块(有则用, 没有走降级方案)
    "fsevents": "^2.3.3"  // macOS 文件监听, Linux/Windows 不需要
  },

  // ───────────── 仓库信息 ─────────────
  "repository": {
    "type": "git",
    "url": "https://github.com/myorg/awesome-service.git"
  },

  "bugs": {
    "url": "https://github.com/myorg/awesome-service/issues"
  },

  "homepage": "https://github.com/myorg/awesome-service#readme"
}
```

### 依赖类型判别准则速查

| 场景 | 放入哪里 |
|------|---------|
| 运行时 `import`/`require` 的库(express, lodash) | `dependencies` |
| TypeScript 类型定义(@types/xxx) | `devDependencies` |
| 构建工具(webpack, tsc, babel) | `devDependencies` |
| 测试框架(jest, mocha, vitest) | `devDependencies` |
| 代码检查/格式化(eslint, prettier) | `devDependencies` |
| Git hooks 工具(husky, lint-staged) | `devDependencies` |
| 你开发的是插件/中间件, 宿主框架由使用者提供 | `peerDependencies` |
| 平台特定/可选的性能增强模块 | `optionalDependencies` |

---

## 3. 包管理命令全集

> 以下命令表格格式: `npm` / `yarn` / `pnpm` 三列对比, `—` 表示无直接对应命令。

### 3.1 基础操作

#### 初始化项目

```bash
# ── npm ──
npm init                     # 交互式初始化, 逐步填写 package.json 字段
npm init -y                  # 跳过所有问题, 使用默认值快速创建
npm init --scope=@myorg      # 初始化时指定作用域(scope)

# ── yarn ──
yarn init                    # 交互式初始化
yarn init -y                 # 快速初始化, 使用默认值

# ── pnpm ──
pnpm init                    # 快速初始化(pnpm 默认不交互, 直接创建)
```

---

#### 安装所有依赖

```bash
# ── npm ──
npm install                  # 根据 package.json 安装所有依赖
npm install --production     # 只安装 dependencies, 跳过 devDependencies
npm install --ignore-scripts # 安装时不执行 install 生命周期脚本(安全审计场景)
npm install --prefer-offline # 优先使用缓存, 离线时回退到网络

# ── yarn ──
yarn                         # yarn install 的简写, 安装所有依赖
yarn install                 # 完整写法
yarn install --frozen-lockfile      # 严格模式: lockfile 不匹配则报错(CI 推荐)
yarn install --production           # 只安装生产依赖
yarn install --ignore-scripts       # 不执行安装脚本

# ── pnpm ──
pnpm install                 # 安装所有依赖
pnpm install -P              # 只安装 dependencies(--prod 的简写)
pnpm install --frozen-lockfile      # lockfile 不匹配则直接失败(CI 推荐)
pnpm install --ignore-scripts       # 跳过生命周期脚本
```

---

#### 添加新依赖

```bash
# ── npm ──
npm install <package>                 # 安装并写入 dependencies
npm install <package>@<version>       # 安装指定版本, 如 npm install lodash@4.17.21
npm install <package> --save-dev      # 安装并写入 devDependencies
npm install <package> -D              # --save-dev 的简写
npm install <package> --save-exact    # 锁定精确版本(不加 ^ 或 ~), 如 "4.17.21"
npm install <package> -E              # --save-exact 的简写
npm install <package> -DE             # 组合使用: 写入 devDependencies 且精确锁定版本
npm install <package> --global        # 全局安装
npm install <package> -g              # --global 的简写
npm install <package> --save-optional # 安装为可选依赖(optionalDependencies)
npm install <package> -O              # --save-optional 的简写
npm install ./local-pkg               # 从本地路径安装包(开发联调时使用)
npm install github:user/repo          # 从 GitHub 安装
npm install github:user/repo#branch   # 从 GitHub 指定分支安装

# ── yarn ──
yarn add <package>                    # 安装并写入 dependencies
yarn add <package>@<version>          # 安装指定版本
yarn add <package> --dev              # 安装并写入 devDependencies
yarn add <package> -D                 # --dev 的简写
yarn add <package> --exact            # 精确版本
yarn add <package> -E                 # --exact 的简写
yarn add <package> --global           # 全局安装
yarn add <package> -g                 # 全局安装简写
yarn add <package> --optional         # 安装为可选依赖
yarn add <package> -O                 # --optional 的简写
yarn add <package> --tilde            # 使用 ~ 而不是 ^ 约束版本
yarn add <package> -T                 # --tilde 的简写

# ── pnpm ──
pnpm add <package>                    # 安装并写入 dependencies
pnpm add <package>@<version>          # 安装指定版本
pnpm add <package> --save-dev         # 安装并写入 devDependencies
pnpm add <package> -D                 # 简写
pnpm add <package> --save-exact       # 精确版本
pnpm add <package> -E                 # 简写
pnpm add <package> --global           # 全局安装
pnpm add <package> -g                 # 全局安装简写
pnpm add <package> --save-optional    # 安装为可选依赖
pnpm add <package> -O                 # 简写
pnpm add <package> --save-peer        # 安装为 peerDependencies(pnpm 特有)
```

---

#### 删除依赖

```bash
# ── npm ──
npm uninstall <package>          # 卸载包并从 package.json 中移除
npm uninstall <package> -D       # 从 devDependencies 中移除
npm uninstall <package> -g       # 卸载全局包
npm remove <package>             # uninstall 的别名
npm rm <package>                 # 更短的别名
npm un <package>                 # 最短的别名

# ── yarn ──
yarn remove <package>            # 卸载包并从 package.json 中移除
yarn remove <package> --global   # 卸载全局包

# ── pnpm ──
pnpm remove <package>            # 卸载包
pnpm remove <package> -D         # 从 devDependencies 中移除
pnpm remove <package> -g         # 卸载全局包
pnpm remove <package> --global   # 同上
```

---

#### 更新依赖

```bash
# ── npm ──
npm update                       # 更新所有依赖到 package.json 允许的最新版本
npm update <package>             # 更新指定包
npm update --save                # 更新并同步写入 package.json(npm v7+ 默认行为)
npm outdated                     # 检查哪些包有可用更新(不执行更新)
# 输出格式: Package | Current | Wanted | Latest
# Current: 已安装版本
# Wanted: package.json 范围内的最新版
# Latest: npm 上的绝对最新版

# ── yarn ──
yarn upgrade                     # 更新所有依赖(在 package.json 范围内)
yarn upgrade <package>           # 更新指定包
yarn upgrade <package>@<version> # 更新到指定版本(同时修改 package.json)
yarn upgrade-interactive         # 🌟 交互式更新: 可视化选择要更新的包(强烈推荐)
yarn outdated                    # 检查过期包

# ── pnpm ──
pnpm update                      # 更新所有依赖
pnpm update <package>            # 更新指定包
pnpm update --latest             # 更新到绝对最新版(忽略 package.json 的版本范围限制)
pnpm update -L                   # --latest 的简写
pnpm update --recursive          # 在 monorepo 中递归更新所有子包
pnpm update -r                   # --recursive 的简写
pnpm outdated                    # 检查过期包
```

---

### 3.2 运行环境

#### 执行脚本

```bash
# ── npm ──
npm run <script>                 # 执行 package.json scripts 中定义的脚本
npm run build                    # 示例: 执行 build 脚本
npm run test -- --watch          # 向脚本传递参数(-- 之后的内容传给脚本)
npm run                          # 列出所有可用脚本(无参数时)
npm start                        # 特殊命令, 等同于 npm run start(可省略 run)
npm test                         # 特殊命令, 等同于 npm run test
npm stop                         # 等同于 npm run stop
npm restart                      # 等同于 npm run restart

# ── yarn ──
yarn <script>                    # yarn 可省略 run(yarn build 等同于 yarn run build)
yarn run <script>                # 完整写法
yarn build                       # 示例
yarn test -- --watch             # 传递额外参数

# ── pnpm ──
pnpm run <script>                # 执行脚本
pnpm <script>                    # 也可以省略 run
pnpm run build                   # 示例
pnpm run --parallel build        # 在 monorepo 中并行执行所有包的 build 脚本
pnpm run --recursive build       # 在 monorepo 中递归执行(按依赖顺序)
pnpm run -r build                # --recursive 的简写
```

---

#### npx / yarn dlx / pnpm dlx(临时执行包)

```bash
# ── npx (npm) ──
npx <package> [args]             # 临时下载并执行包(执行后不保留)
npx create-react-app my-app      # 使用脚手架创建项目(最常见用法)
npx --yes <package>              # 自动确认下载, 不交互询问
npx -p <package> <command>       # 指定要安装的包, 然后执行命令
npx -p typescript tsc --version  # 示例: 临时使用 tsc 检查版本
npx --no-install <command>       # 只使用本地已安装的包, 不从网络下载
npx http-server .                # 快速启动一个本地静态文件服务器

# ── yarn dlx (yarn v2+) ──
yarn dlx <package> [args]        # 功能同 npx, 临时执行
yarn dlx create-next-app my-app  # 创建 Next.js 项目

# ── pnpm dlx ──
pnpm dlx <package> [args]        # 临时执行, 不安装到本地
pnpm dlx create-vue@latest       # 创建 Vue 项目
pnpm exec <command>              # 执行项目 node_modules/.bin 下的命令
pnpm exec jest                   # 示例: 执行本地 jest
```

---

### 3.3 清理与检查

#### 安全审计

```bash
# ── npm ──
npm audit                        # 检查依赖中的已知安全漏洞
npm audit --json                 # 以 JSON 格式输出(便于 CI 解析)
npm audit fix                    # 自动修复漏洞(升级到安全版本)
npm audit fix --force            # 强制修复(可能有破坏性升级, 谨慎使用)
npm audit --audit-level=high     # 只报告 high 及以上级别的漏洞
# 漏洞级别: info < low < moderate < high < critical

# ── yarn ──
yarn audit                       # 检查安全漏洞
yarn audit --level high          # 只报告高危及以上级别

# ── pnpm ──
pnpm audit                       # 检查安全漏洞
pnpm audit --fix                 # 自动修复
pnpm audit --audit-level=high    # 过滤级别
```

---

#### 缓存管理

```bash
# ── npm ──
npm cache verify                 # 验证缓存完整性并清理损坏的缓存条目
npm cache clean --force          # 强制清除所有缓存(--force 是必须的, 防止误操作)
npm cache ls                     # 列出缓存内容(npm v7+ 已废弃此命令)
npm config get cache             # 查看缓存目录路径

# ── yarn ──
yarn cache list                  # 列出所有缓存的包
yarn cache dir                   # 显示缓存目录路径
yarn cache clean                 # 清除所有 yarn 缓存
yarn cache clean <module>        # 清除指定包的缓存

# ── pnpm ──
pnpm store path                  # 显示全局 Store 路径(默认 ~/.pnpm-store)
pnpm store status                # 检查 Store 中包的完整性
pnpm store prune                 # 清除 Store 中未被任何项目引用的孤立包(安全清理)
pnpm store add <package>         # 将包预下载到 Store(不安装到项目)
```

---

#### 依赖列表与分析

```bash
# ── npm ──
npm list                         # 列出当前项目所有依赖(树状)
npm ls                           # list 的简写
npm list --depth=0               # 只显示顶层直接依赖(常用)
npm list --depth=1               # 显示直接依赖及其直接依赖
npm list --json                  # JSON 格式输出
npm list --global                # 列出全局安装的包
npm list -g --depth=0            # 列出全局包(只显示顶层)
npm list <package>               # 查找某个包是否安装, 及其依赖路径

# ── yarn ──
yarn list                        # 列出所有依赖
yarn list --depth=0              # 只显示顶层依赖
yarn list --pattern <glob>       # 按名称模式过滤

# 🌟 yarn why(非常有用！)
yarn why <package>               # 解释某个包为什么被安装(追踪来源)
# 示例输出: 
# yarn why accepts
# => Found "accepts@1.3.8"
# => Reasons this module exists:
#    - "express#accepts" depends on it

# ── pnpm ──
pnpm list                        # 列出依赖
pnpm list --depth=0              # 只显示顶层
pnpm list -r                     # 在 monorepo 中递归列出所有工作区

# 🌟 pnpm why(同 yarn why, 非常实用)
pnpm why <package>               # 解释某个包为何被安装
pnpm why accepts                 # 示例: 追踪 accepts 的依赖来源
```

---

#### 包信息查询

```bash
# ── npm ──
npm info <package>               # 查看包的详细信息(版本、依赖、发布时间等)
npm view <package>               # info 的别名
npm show <package>               # 另一个别名
npm info <package> version       # 只查看当前最新版本
npm info <package> versions      # 查看所有历史版本列表
npm info <package> dist-tags     # 查看发布标签(latest, beta, next 等)
npm search <keyword>             # 在 npm 搜索包

# ── yarn ──
yarn info <package>              # 查看包信息
yarn info <package> version      # 查看最新版本

# ── pnpm ──
pnpm info <package>              # 查看包信息(同 npm info)
pnpm view <package>              # 别名
```

---

### 3.4 版本控制

```bash
# ── npm version(三者中功能最完整)──

# 自动升级版本号 + 创建 Git tag + 提交 commit
npm version patch               # 修订版 +1(1.0.0 → 1.0.1)修复 Bug
npm version minor               # 次版本 +1(1.0.0 → 1.1.0)新增功能
npm version major               # 主版本 +1(1.0.0 → 2.0.0)破坏性变更

# 预发布版本
npm version prerelease          # 预发布版本 +1(1.0.0 → 1.0.1-0, 1.0.1-0 → 1.0.1-1)
npm version prepatch            # 1.0.0 → 1.0.1-0
npm version preminor            # 1.0.0 → 1.1.0-0
npm version premajor            # 1.0.0 → 2.0.0-0
npm version prerelease --preid=alpha  # 1.0.0 → 1.0.1-alpha.0
npm version prerelease --preid=beta   # 1.0.0 → 1.0.1-beta.0

# 直接指定版本
npm version 3.0.0               # 直接设置为指定版本

# 参数
npm version patch --no-git-tag-version  # 只改 package.json, 不创建 Git tag
npm version patch -m "Release %s"       # 自定义 Git commit 信息, %s 替换为版本号

# ── yarn ──
yarn version --patch             # 同 npm version patch
yarn version --minor             # 同 npm version minor
yarn version --major             # 同 npm version major
yarn version --new-version 3.0.0 # 直接指定版本
yarn version --no-git-tag-version # 不创建 Git tag

# ── pnpm ──
# pnpm 本身没有独立的 version 命令(推荐配合 changesets 或 bumpp 使用)
# 在 monorepo 场景推荐使用 @changesets/cli 管理版本
```

---

#### 发布包

```bash
# ── npm ──
npm publish                      # 发布包到 npm registry
npm publish --tag beta           # 发布为 beta 标签(不影响 latest)
npm publish --dry-run            # 模拟发布, 查看将要发布的文件(不实际发布)
npm publish --access public      # 发布 scoped 包为公开(默认 scoped 包是私有的)
npm publish --registry https://xxx # 发布到指定 registry

npm login                        # 登录 npm 账号
npm logout                       # 登出
npm whoami                       # 查看当前登录用户

npm deprecate <package>@<ver> "msg"  # 标记某版本为废弃
npm unpublish <package>@<ver>    # 撤销发布(有时间限制, 谨慎使用)

# ── yarn ──
yarn publish                     # 发布包

# ── pnpm ──
pnpm publish                     # 发布包
pnpm publish -r                  # 在 monorepo 中发布所有有更新的包
pnpm publish --access public     # 发布公开包
```

---

### 3.5 核心参数详解

以下是最重要的参数(Flags)详细说明: 

| 参数 | 简写 | 支持 | 含义 |
|------|------|------|------|
| `--save-dev` | `-D` | npm/pnpm | 将包写入 `devDependencies` |
| `--save-exact` | `-E` | npm/pnpm | 精确版本(不加 `^`), 如 `"4.17.21"` 而非 `"^4.17.21"` |
| `--save-optional` | `-O` | npm/pnpm | 写入 `optionalDependencies` |
| `--production` | | npm | 只安装 `dependencies`, 忽略 `devDependencies` |
| `--only=prod` | | npm | 同 `--production` |
| `--frozen-lockfile` | | yarn/pnpm | lockfile 存在但不匹配时直接失败(CI 必备) |
| `--ci` | | npm(`npm ci`) | 严格模式安装, 先删 node_modules |
| `--global` | `-g` | 全部 | 全局安装/操作 |
| `--registry` | | 全部 | 指定 registry 地址 |
| `--dry-run` | | npm | 模拟执行, 不做真实操作 |
| `--json` | | 全部 | 以 JSON 格式输出结果 |
| `--force` | `-f` | npm | 强制执行(强制重新下载、强制覆盖等) |
| `--prefer-offline` | | npm | 优先用缓存, 网络不可用时降级 |
| `--ignore-scripts` | | 全部 | 不执行 install/uninstall 等生命周期脚本 |
| `--workspace` | `-w` | npm/pnpm | 指定在某个 workspace 中执行 |
| `--recursive` | `-r` | pnpm | 在所有 workspace 中递归执行 |
| `--filter` | `-F` | pnpm | 过滤 workspace, 只对指定包执行 |

```bash
# 参数使用示例

# 1. --save-exact: 安装精确版本, 避免 ^ 导致的版本漂移
npm install lodash --save-exact
# package.json 中写入: "lodash": "4.17.21"
# 而不是: "lodash": "^4.17.21"

# 2. --frozen-lockfile: CI 环境必须使用, 确保可复现构建
pnpm install --frozen-lockfile
yarn install --frozen-lockfile
# 若 lockfile 不存在或与 package.json 不匹配 → 直接报错退出

# 3. --registry: 临时指定下载源(不修改全局配置)
npm install <package> --registry https://registry.npmmirror.com

# 4. --production: Docker 构建生产镜像时使用, 减小镜像体积
npm install --production
# 等同于 NODE_ENV=production npm install

# 5. 组合参数示例
npm install typescript --save-dev --save-exact
# 简写: npm install typescript -DE
# 效果: 安装 TypeScript 到 devDependencies, 使用精确版本
```

---

## 4. 高级实战与最佳实践

### 4.1 镜像源管理

#### 方法一: 使用 nrm 管理多个 registry

nrm(npm registry manager)可以方便地在多个镜像源之间切换。

```bash
# 全局安装 nrm
npm install nrm -g

# 列出所有可用 registry
nrm ls
# 输出示例: 
#   npm ---------- https://registry.npmjs.org/
#   yarn --------- https://registry.yarnpkg.com/
# * taobao ------- https://registry.npmmirror.com/   ← * 表示当前使用的
#   tencent ------ https://mirrors.cloud.tencent.com/npm/
#   npmMirror ---- https://skimdb.npmjs.com/registry/

# 切换到淘宝镜像(国内开发推荐)
nrm use taobao

# 切换回官方 npm(发布包时必须用官方源！)
nrm use npm

# 测试当前 registry 速度
nrm test

# 测试所有 registry 速度
nrm test all

# 添加自定义 registry(如公司私有库)
nrm add mycompany https://npm.mycompany.com/

# 删除自定义 registry
nrm del mycompany
```

---

#### 方法二: 直接配置 .npmrc(推荐, 可跟随项目)

`.npmrc` 是 npm/yarn/pnpm 的配置文件, 按优先级查找: 
1. 项目根目录 `.npmrc`(跟随项目, 团队共享)
2. 用户目录 `~/.npmrc`(个人配置)
3. 全局配置

```ini
# 项目根目录 .npmrc 示例

# ── 全局 registry ──
registry=https://registry.npmmirror.com

# ── Scope 级别的 registry(核心功能！)──
# 为特定 scope 的包单独配置 registry
# 格式: @<scope>:registry=<url>
@mycompany:registry=https://npm.mycompany.internal/
@myorg:registry=https://npm.pkg.github.com/

# 这意味着: 
# - import 'lodash'           → 从淘宝镜像下载
# - import '@mycompany/utils' → 从公司内网私有库下载
# - import '@myorg/shared'    → 从 GitHub Packages 下载

# ── 私有库认证(token 认证)──
# 格式: //<registry_host>/:_authToken=<token>
//npm.mycompany.internal/:_authToken=${NPM_TOKEN}
# ↑ 使用环境变量存储 token, 不要硬编码在文件中！

//npm.pkg.github.com/:_authToken=${GITHUB_TOKEN}

# ── 其他常用配置 ──
engine-strict=true          # 强制校验 package.json 中的 engines 字段
save-exact=true             # 默认以精确版本安装(全局开启 -E 效果)
package-lock=true           # 确保生成 package-lock.json

# pnpm 特有配置
shamefully-hoist=false      # 默认 false, 设为 true 时行为类似 npm(不推荐)
strict-peer-dependencies=false  # 对等依赖不匹配时是否报错
```

```bash
# 命令行方式设置(会写入 ~/.npmrc)
npm config set registry https://registry.npmmirror.com      # 设置全局 registry
npm config set @mycompany:registry https://npm.mycompany.internal/  # Scope 级别
npm config get registry                                       # 查看当前 registry
npm config delete registry                                    # 删除配置项
npm config list                                               # 查看所有配置
npm config list -l                                            # 查看所有配置(含默认值)
```

---

### 4.2 全局权限问题处理

#### 问题背景

在 Linux/macOS 上, npm 默认将全局包安装到 `/usr/local/lib/node_modules`, 这个目录需要 root 权限。使用 `sudo npm install -g` 虽然能解决问题, 但会带来安全风险和文件归属问题。

```bash
# ❌ 不推荐: 使用 sudo(可能导致文件归属混乱、安全风险)
sudo npm install -g nodemon
```

#### 解决方案一: 修改 npm 全局 prefix(推荐)

```bash
# 1. 在用户目录下创建专属的全局包目录
mkdir -p ~/.npm-global

# 2. 告诉 npm 使用这个目录作为全局安装路径
npm config set prefix '~/.npm-global'
# 这会在 ~/.npmrc 中写入: prefix=/Users/yourname/.npm-global

# 3. 将新目录的 bin 路径加入 PATH 环境变量
# 根据你使用的 shell, 编辑对应配置文件: 
# bash: ~/.bashrc 或 ~/.bash_profile
# zsh:  ~/.zshrc

echo 'export PATH=~/.npm-global/bin:$PATH' >> ~/.zshrc  # zsh 用户
echo 'export PATH=~/.npm-global/bin:$PATH' >> ~/.bashrc  # bash 用户

# 4. 重新加载配置
source ~/.zshrc    # 或 source ~/.bashrc

# 5. 验证(无需 sudo, 直接安装)
npm install -g nodemon
which nodemon   # 应输出 /Users/yourname/.npm-global/bin/nodemon
```

#### 解决方案二: 使用 nvm 管理 Node.js 版本(最推荐)

使用 nvm(Node Version Manager)安装的 Node.js 默认将全局包安装在用户目录, 完全不存在权限问题, 同时还能管理多个 Node.js 版本。

```bash
# 安装 nvm(官方一键脚本)
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.39.7/install.sh | bash

# 重新加载 shell 配置后: 
nvm install 20           # 安装 Node.js 20 LTS
nvm install 18           # 安装 Node.js 18 LTS
nvm use 20               # 切换到 Node 20
nvm alias default 20     # 设置默认版本

# 此后 npm install -g 无需 sudo, 全局包安装在 ~/.nvm/versions/node/v20.x.x/
npm install -g pnpm      # ✅ 无需 sudo, 直接安装
```

#### 项目级 Node.js 版本锁定

```bash
# 方式一: .nvmrc 文件(nvm 支持)
echo "20.10.0" > .nvmrc
nvm use    # 自动读取 .nvmrc 切换版本

# 方式二: .node-version 文件(fnm/volta 等工具支持)
echo "20.10.0" > .node-version

# 方式三: package.json 的 engines 字段(前面已介绍)
# "engines": { "node": ">=20.0.0" }
# 配合 .npmrc 中的 engine-strict=true 强制校验
```

---

### 4.3 Monorepo 与 pnpm workspaces

#### 什么是 Monorepo？

Monorepo(单体仓库)是将多个相关项目放在同一个 Git 仓库中管理的策略。常见于大型前端项目(如 Vue、React、Babel 等开源项目)。

```
# Monorepo 典型目录结构
my-monorepo/
├── package.json          ← 根 package.json(workspace 配置)
├── pnpm-workspace.yaml   ← pnpm workspace 声明文件
├── .npmrc
├── packages/             ← 各个子包目录
│   ├── ui/               ← @myorg/ui 组件库
│   │   └── package.json
│   ├── utils/            ← @myorg/utils 工具库
│   │   └── package.json
│   └── api-client/       ← @myorg/api-client
│       └── package.json
└── apps/                 ← 各个应用目录
    ├── web/              ← 前端 Web 应用
    │   └── package.json
    └── admin/            ← 后台管理应用
        └── package.json
```

---

#### 基础配置

**第一步: 创建 `pnpm-workspace.yaml`(pnpm 特有)**

```yaml
# pnpm-workspace.yaml
packages:
  - 'packages/*'    # packages 目录下的所有直接子目录
  - 'apps/*'        # apps 目录下的所有直接子目录
  - '!**/test/**'   # 排除所有 test 目录(! 前缀表示排除)
```

**第二步: 根 `package.json` 配置**

```json
{
  "name": "my-monorepo",
  "private": true,
  "version": "0.0.0",
  "scripts": {
    "build": "pnpm run -r build",
    "test": "pnpm run -r test",
    "dev": "pnpm run --parallel dev"
  },
  "devDependencies": {
    "typescript": "^5.3.2"
  }
}
```

**第三步: 子包 `package.json` 互相引用**

```json
// apps/web/package.json
{
  "name": "@myorg/web",
  "dependencies": {
    "@myorg/ui": "workspace:*",
    // ↑ workspace:* 是 pnpm workspace 协议
    // 表示使用本地 workspace 中的 @myorg/ui, 而不是从 registry 下载
    // publish 时会自动替换为实际版本号
    "@myorg/utils": "workspace:^1.0.0"
    // workspace:^ 表示使用本地版本, 且范围约束为 ^1.0.0
  }
}
```

---

#### pnpm workspace 常用命令

```bash
# ── 安装 ──
pnpm install                   # 在根目录执行, 安装所有 workspace 的依赖

# ── 过滤执行(--filter 是 monorepo 的核心命令)──
pnpm --filter @myorg/web build           # 只对 @myorg/web 执行 build
pnpm --filter @myorg/web... build        # 对 @myorg/web 及其所有依赖执行 build(...后缀)
pnpm --filter ...@myorg/ui build         # 对所有依赖 @myorg/ui 的包执行 build(...前缀)
pnpm --filter "./packages/*" build       # 对 packages/ 下所有包执行 build
pnpm -F @myorg/web build                 # --filter 的简写

# ── 递归执行 ──
pnpm run -r build                        # 对所有 workspace 按依赖顺序执行 build
pnpm run --recursive build               # 同上, 完整写法
pnpm run --parallel build                # 所有 workspace 并行执行 build(不考虑依赖顺序)

# ── 向指定 workspace 添加依赖 ──
pnpm add lodash --filter @myorg/web      # 只给 @myorg/web 安装 lodash
pnpm add -D typescript --filter @myorg/utils  # 给 @myorg/utils 安装 typescript 开发依赖
pnpm add -w typescript                   # -w 表示安装到根 workspace(全局共享)

# ── 在指定 workspace 中执行命令 ──
pnpm --filter @myorg/web exec jest       # 在 @myorg/web 中执行 jest
```

---

#### .npmrc 在 Monorepo 中的推荐配置

```ini
# monorepo 根目录 .npmrc

# 使用国内镜像加速
registry=https://registry.npmmirror.com

# pnpm 推荐配置
# 不允许使用未声明的依赖(防止幽灵依赖)
# 注意: shamefully-hoist=false 是默认值, 保持严格模式
shamefully-hoist=false

# 对 peer dependencies 不匹配时只发出警告, 不报错
strict-peer-dependencies=false

# 在所有子包中共享同一个 lockfile
# (pnpm workspace 默认行为, 无需额外配置)
```

---

## 附录: SemVer 版本范围速查

```
1.2.3          精确版本, 只匹配 1.2.3
^1.2.3         兼容版本, 匹配 >=1.2.3 <2.0.0(主版本不变)
~1.2.3         近似版本, 匹配 >=1.2.3 <1.3.0(次版本不变)
>=1.2.3        大于等于 1.2.3 的任意版本
>1.2.3         大于 1.2.3 的任意版本
<=1.2.3        小于等于 1.2.3
1.2.3 - 2.0.0  范围: 1.2.3 到 2.0.0(含两端)
1.2.x          匹配 1.2.0, 1.2.1, ...(x 是通配符)
*              任意版本(不推荐)
latest         npm 最新发布标签(等同于 *, 不推荐用于生产)
```

---

## 附录: 三大包管理器选型建议

| 场景 | 推荐 | 理由 |
|------|------|------|
| 新项目(单包) | **pnpm** | 最快、最省磁盘、最严格(防幽灵依赖) |
| 新项目(Monorepo) | **pnpm** | workspaces 功能最强大 |
| 遗留 npm 项目 | **npm** | 迁移成本高, 保持一致即可 |
| 遗留 yarn 项目 | **yarn** | 同上 |
| CI/CD 环境 | **pnpm** | 缓存命中率高, 构建速度快 |
| 公共开源库发布 | **npm** | 生态最广, 兼容性最好 |

> **最终建议: ** 新项目无脑选 pnpm。旧项目迁移时评估成本, 如果团队技能允许, 迁移到 pnpm 是值得的长期投资。

---

*文档版本: v1.0.0 | 最后更新: 2025 年 | 适用 Node.js >= 18.x*
