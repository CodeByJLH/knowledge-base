# 第十章: Node.js `path` 与 `fs` 模块终极指南

---

## 1. 零基础破局: 文件 I/O 的底层运行图景

### 跨平台路径痛点

Windows 与 POSIX(Linux/macOS)的路径分隔符根本不同: 

| 平台    | 分隔符 | 路径示例                  | 根结构     |
| ------- | ------ | ------------------------- | ---------- |
| Windows | `\`    | `C:\Users\admin\index.js` | 多根(盘符) |
| POSIX   | `/`    | `/home/admin/index.js`    | 单根(`/`)  |

手动用字符串拼接路径(`dir + '/' + file`)是工程灾难——它在 Windows 上会静默失败。`path` 模块是唯一正确解。

### libuv 线程池与事件循环

JavaScript 主线程(V8)是单线程的，但**文件 I/O 是多线程的**。当你调用 `fs.readFile` 时: 

```
V8 主线程
    │
    ├─► libuv 接管任务，分发到线程池(默认 4 个线程)
    │       │
    │       └─► 操作系统执行真实的磁盘读取
    │
    └─► 主线程继续执行后续代码(不阻塞)
            │
            ◄── 读取完成，libuv 将回调推入宏任务队列
            ◄── Event Loop 在合适时机取出回调执行
```

这就是异步非阻塞 I/O 的核心价值: 主线程永不等待磁盘。

### 同步(Sync)的代价

`readFileSync` 直接阻塞 V8 主线程，在磁盘操作完成前，**整个 Node.js 进程挂起**，无法处理任何其他请求。在 Web 服务中每秒若有 1000 个请求，一次 `readFileSync` 会让其余 999 个请求全部排队等死。

**规则**: `*Sync` 系列只用于启动阶段的一次性初始化，绝不用于请求处理路径。

---

## 2. `path` 模块: 路径算术的精密语法

### A. `path.join([...paths])`

将多个路径片段拼接并**规范化**。

- 非字符串参数 → 直接抛出 `TypeError`
- 空字符串 `""` 被忽略；全为空时返回 `"."`
- 自动处理多余斜杠与 `..` 跳转

```js
const path = require('path');

// __dirname 是当前文件所在目录的绝对路径(铁律: 永远用它而非 './')
const configPath = path.join(__dirname, 'config', 'app.json');
// => /home/project/config/app.json

// 自动规范化多余斜杠
path.join('a', '//b', '../c');
// => 'a/c'
```

### B. `path.resolve([...paths])`

模拟终端连续 `cd` 命令，**自右向左**处理，直到构造出绝对路径。

核心规则: 
1. 遇到绝对路径片段，其**左侧所有片段直接丢弃**
2. 处理完所有片段仍非绝对路径，则自动在最左插入 `process.cwd()`
3. 无参数 → 返回 `process.cwd()`

```js
// join vs resolve 的本质差异
path.join('a', 'b');          // => 'a/b'      (相对路径拼接)
path.resolve('a', 'b');       // => '/cwd/a/b' (构造绝对路径)

// 左侧片段被绝对路径截断
path.resolve('/foo', '/bar', 'baz');
// => '/bar/baz'  ('/foo' 被丢弃，因为 '/bar' 是绝对路径)
```

> **使用原则**: 构建文件系统的绝对地址用 `resolve`，拼接路径片段用 `join`。

### C. 路径拆解三剑客

#### `path.basename(path[, ext])`

提取路径的最后一段。`ext` 参数区分大小写——匹配成功则剔除后缀。

```js
path.basename('/home/project/index.js');        // => 'index.js'
path.basename('/home/project/index.js', '.js'); // => 'index'
path.basename('/home/project/index.js', '.JS'); // => 'index.js'(大小写不匹配，不剔除)
```

#### `path.dirname(path)`

返回路径的目录部分。

```js
path.dirname('/home/project/index.js'); // => '/home/project'
path.dirname('index.js');               // => '.'  (仅文件名时返回当前目录)
path.dirname('/');                      // => '/'  (根路径返回自身)
```

#### `path.extname(path)`

从路径最后部分的**最后一个 `.`** 到字符串末尾。

```js
path.extname('app.config.js'); // => '.js'   (只取最后一个点)
path.extname('README');        // => ''       (无扩展名)
path.extname('file.');         // => '.'      (点后无内容)
path.extname('.gitignore');    // => ''       (首字符为点，不算扩展名)
```

---

## 3. `fs` 模块: 文件读写的三个世代

### 三种风格对比

```js
const fs = require('fs');
const fsp = require('fs').promises;

// ── 世代一: Callback(错误优先原则) ──────────────────────────────
fs.readFile('/tmp/a.txt', 'utf8', (err, data) => {
  if (err) throw err; // err 永远是第一个参数
  console.log(data);
});

// ── 世代二: Sync(仅用于启动初始化) ─────────────────────────────
const data = fs.readFileSync('/tmp/a.txt', 'utf8'); // 阻塞主线程

// ── 世代三: Promise + async/await(现代首选) ─────────────────────
const data = await fsp.readFile('/tmp/a.txt', 'utf8');
```

### A. 内存级读写

#### `fs.readFile(path[, options], callback)`

- `options` 可为字符串(编码)或对象 `{ encoding, flag }`
- **不传编码 → 返回 `Buffer`**，不是字符串
- 整个文件一次性加载进内存。**GB 级文件禁止使用**，否则直接 OOM 崩溃

```js
// 不传编码: 得到 Buffer
fs.readFile('/tmp/a.txt', (err, buf) => {
  console.log(buf instanceof Buffer); // true
});

// 传编码: 得到字符串
fs.readFile('/tmp/a.txt', 'utf8', (err, str) => {
  console.log(typeof str); // 'string'
});
```

#### `fs.writeFile(file, data[, options], callback)`

- `data` 接受: 字符串、Buffer、TypedArray、DataView
- `options` 核心参数: 
  - `encoding`: 默认 `'utf8'`
  - `mode`: 文件权限掩码，默认 `0o666`(读写)
  - `flag`: 默认 `'w'`(覆盖)；用 `'a'` 可追加
- 文件不存在 → 自动创建；**目录不存在 → 抛出 `ENOENT`**

```js
// 覆盖写入
fs.writeFile('/tmp/out.txt', 'hello', { encoding: 'utf8', flag: 'w' }, err => {
  if (err) throw err;
});

// 追加写入(等价于 appendFile)
fs.writeFile('/tmp/out.txt', '\nworld', { flag: 'a' }, err => { /* ... */ });
```

#### `fs.appendFile`

`flag` 默认为 `'a'`(追加模式)，其余与 `writeFile` 相同。

### B. 文件描述符(FD)底层精密控制

FD(File Descriptor)是操作系统内核为已打开文件分配的非负整数句柄，是所有文件操作的底层入口。

#### `fs.open(path, flags[, mode], callback)`

| flag   | 语义                                                  |
| ------ | ----------------------------------------------------- |
| `'r'`  | 只读，文件不存在 → `ENOENT`                           |
| `'w'`  | 只写，不存在则创建，存在则**截断清零**                |
| `'a'`  | 追加，写指针固定在末尾                                |
| `'wx'` | 排他创建: 路径已存在 → `EEXIST`(防并发覆盖的原子操作) |

`mode` 必须用 POSIX 八进制: `0o666`(读写)、`0o444`(只读)、`0o755`(可执行)。

#### `fs.read(fd, buffer, offset, length, position, callback)`

将文件从 `position` 位置读取 `length` 字节，写入 `buffer` 的 `offset` 偏移处。精确到字节的随机读取。

#### `fs.write(fd, buffer[, offset[, length[, position]]], callback)`

将 `buffer` 的 `offset` 起 `length` 字节，写入文件 `position` 位置。

#### `fs.close(fd, callback)`

FD 用完必须关闭。未关闭的 FD 会在操作系统层面累积，最终触发 `EMFILE: too many open files`。

```js
fs.open('/tmp/data.bin', 'r', (err, fd) => {
  if (err) throw err;

  const buf = Buffer.alloc(16);
  // 从文件第 0 字节读取 16 字节，写入 buf 的第 0 位
  fs.read(fd, buf, 0, 16, 0, (err, bytesRead) => {
    // FD 必须关闭——无论成功与否
    fs.close(fd, () => {});
    console.log(buf.slice(0, bytesRead));
  });
});
```

---

## 4. 进阶: 目录树操作与文件元数据

### 文件状态探针: `fs.stat` vs `fs.lstat`

| 方法    | 遇到软链接(symlink)                |
| ------- | ---------------------------------- |
| `stat`  | 追踪软链接，返回**目标文件**的信息 |
| `lstat` | 不追踪，返回**软链接本身**的信息   |

```js
const { promises: fsp } = require('fs');

const stats = await fsp.stat('/tmp/myfile.txt');
stats.isFile();         // true / false
stats.isDirectory();    // true / false
stats.isSymbolicLink(); // 对 stat 永远 false；lstat 才有意义
stats.size;             // 文件字节数
```

#### TOCTTOU 竞态陷阱

```js
// ❌ 危险: 检查与使用之间存在时间窗口，其他进程可能在此期间删除文件
if (fs.existsSync(path)) {
  fs.readFileSync(path); // 可能在这里崩溃
}

// ✅ 正确: 直接操作，用 try-catch 捕获 ENOENT
try {
  const data = await fsp.readFile(path, 'utf8');
} catch (err) {
  if (err.code === 'ENOENT') { /* 文件不存在，按预期处理 */ }
  else throw err;
}
```

### 目录操作

#### `fs.mkdir(path[, options], callback)`

- `recursive: false`(默认): 父级目录不存在 → `ENOENT`
- `recursive: true`: 自动递归创建多级目录，目录已存在**不报错**

```js
// 安全地创建多级目录
await fsp.mkdir('/tmp/a/b/c', { recursive: true });
```

#### `fs.rm(path[, options], callback)`(替代已废弃的 `rmdir`)

- `recursive: true`: 递归删除，可删非空目录
- `force: true`: 路径不存在时静默忽略，不抛 `ENOENT`

```js
// 删除整个目录树，路径不存在也不报错
await fsp.rm('/tmp/old-build', { recursive: true, force: true });
```

---

## 5. 实战: `fs` 与 `path` 黄金搭档

### 案例 A: 配置文件的安全读取、修改与回写

```js
const path = require('path');
const { promises: fsp } = require('fs');

// path.resolve + __dirname 锁定路径，不受 cwd 影响
const CONFIG_PATH = path.resolve(__dirname, 'config.json');

async function updateConfig(key, value) {
  let config;

  try {
    const raw = await fsp.readFile(CONFIG_PATH, 'utf8');
    config = JSON.parse(raw); // JSON 语法错误 → SyntaxError
  } catch (err) {
    if (err.code === 'ENOENT') {
      config = {}; // 文件不存在，从空对象开始
    } else {
      throw err; // JSON 解析失败或其他错误，向上抛出
    }
  }

  config[key] = value;

  // JSON.stringify 第三个参数控制缩进，让文件人类可读
  await fsp.writeFile(CONFIG_PATH, JSON.stringify(config, null, 2), 'utf8');
}

updateConfig('debug', true);
```

### 案例 B: GB 级大文件流式复制 + 实时进度

```js
const fs = require('fs');
const path = require('path');

async function copyWithProgress(src, dest) {
  const { size } = await fs.promises.stat(src);
  let copied = 0;

  const reader = fs.createReadStream(src);
  const writer = fs.createWriteStream(dest);

  // pipe 自动处理背压(Backpressure): writer 慢时会暂停 reader，防止内存撑爆
  reader.pipe(writer);

  reader.on('data', chunk => {
    copied += chunk.length;
    const pct = ((copied / size) * 100).toFixed(1);
    process.stdout.write(`\r进度: ${pct}%`);
  });

  // 用 Promise 包装流结束事件，使其可被 await
  await new Promise((resolve, reject) => {
    writer.on('finish', resolve);
    writer.on('error', reject);
    reader.on('error', reject);
  });

  console.log('\n复制完成');
}

copyWithProgress('/data/huge.iso', '/backup/huge.iso');
```

> `createReadStream` + `pipe` 是处理大文件的唯一正确范式。内存占用恒定在缓冲区大小(默认 64KB)，与文件大小无关。

---

## 6. 附录

### 附录一: 四大路径概念终极对比

| 概念            | 本质                                     | 是否受 `cwd` 影响 |
| --------------- | ---------------------------------------- | ----------------- |
| `__dirname`     | 当前**文件**所在目录的绝对路径(编译期确定)| **否**(稳如磐石)|
| `__filename`    | 当前**文件**自身的绝对路径                | **否**            |
| `process.cwd()` | Node.js 进程的**工作目录**(运行期确定)  | **是**            |
| `./`(在 `require` 外)| 等价于 `process.cwd()`，随 cwd 漂移 | **是**(危险)  |

**死亡场景复现: **

```
# 在 /usr/local 目录下执行
$ node /home/project/index.js
```

```js
// /home/project/index.js
__dirname;       // => '/home/project'  ✅ 永远正确
process.cwd();   // => '/usr/local'     ❌ 不是项目目录
```

**金科玉律**: 模块内所有文件路径，一律用 `path.join(__dirname, '相对路径')`，永不依赖 `./` 或 `process.cwd()`。

```js
// ✅ 安全、可移植
const tplPath = path.join(__dirname, 'templates', 'email.html');

// ❌ 危险: cwd 不同则路径全错
const tplPath = './templates/email.html';
```

---

### 附录二: POSIX 常见错误码(Errno)速查表

| 错误码   | 触发本质                                             | 防御策略                                            |
| -------- | ---------------------------------------------------- | --------------------------------------------------- |
| `ENOENT` | 路径不存在(文件或父目录)                             | `try-catch` 捕获，按业务逻辑决定是否创建            |
| `EACCES` | 权限不足(系统文件、无写权限目录)                     | 检查进程运行用户及文件 `mode`                       |
| `EEXIST` | 文件/目录已存在(`'wx'` flag 或 `mkdir` 无 recursive) | 用 `'w'` 替代 `'wx'`，或 `mkdir({recursive: true})` |
| `EISDIR` | 对目录执行了文件操作(如 `readFile` 一个目录)         | 用 `stat` 先判断 `isDirectory()`                    |
| `EMFILE` | 进程打开 FD 数量达到 OS 上限                         | 确保所有 `fs.open` 后都有对应的 `fs.close`          |

```js
// 通用错误码防御模板
try {
  await fsp.readFile(somePath, 'utf8');
} catch (err) {
  switch (err.code) {
    case 'ENOENT':  /* 文件不存在 */ break;
    case 'EACCES':  /* 权限不足   */ break;
    case 'EISDIR':  /* 路径是目录 */ break;
    default: throw err; // 未知错误，向上抛出
  }
}
```
