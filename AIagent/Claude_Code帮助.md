# Claude Code CLI 终极实用教程与速查手册

> **版本覆盖:** Claude Code v2.1.x (2026 年 5 月). 数据源: https://code.claude.com/docs/en/
> **覆盖范围:** 每一个原生命令, 子命令, 长短参数, 环境变量, 斜杠命令, 键盘快捷键, MCP 配置, 权限模式, CLAUDE.md 语法与自动化脚本 — 零遗漏.

---

## 目录

1. [安装更新与生命周期管理](#1-安装更新与生命周期管理)
2. [认证与凭证管理](#2-认证与凭证管理)
3. [核心 CLI 命令与子命令全览](#3-核心-cli-命令与子命令全览)
4. [CLI Flags 完整参考](#4-cli-flags-完整参考)
5. [非交互式 Print 模式与管道执行](#5-非交互式-print-模式与管道执行)
6. [交互模式: 内置斜杠命令全量速查](#6-交互模式-内置斜杠命令全量速查)
7. [键盘快捷键与 TUI 终端控制](#7-键盘快捷键与-tui-终端控制)
8. [权限模式与安全边界](#8-权限模式与安全边界)
9. [后台 Agents 调度与会话管理](#9-后台-agents-调度与会话管理)
10. [MCP 服务器配置](#10-mcp-服务器配置)
11. [项目配置: CLAUDE.md 与 settings.json](#11-项目配置-claudemd-与-settingsjson)
12. [Skills 与自定义命令系统](#12-skills-与自定义命令系统)
13. [Hooks: 生命周期自动化](#13-hooks-生命周期自动化)
14. [环境变量完整目录](#14-环境变量完整目录)
15. [模型配置与 Token 经济学](#15-模型配置与-token-经济学)
16. [Worktree 隔离开发](#16-worktree-隔离开发)
17. [进阶自动化: 管道, Git Hooks 与脚本](#17-进阶自动化-管道-git-hooks-与脚本)
18. [配置文件深度解析: 全平台路径文件作用与目录结构](#18-配置文件深度解析: 全平台路径文件作用与目录结构)

---

## 1. 安装更新与生命周期管理

### 速查表

| 命令                                       | 功能简述                                 | 典型示例                                    |
| ------------------------------------------ | ---------------------------------------- | ------------------------------------------- |
| `npm install -g @anthropic-ai/claude-code` | 全局安装最新版                           | `npm install -g @anthropic-ai/claude-code`  |
| `claude update`                            | 升级到最新版本                           | `claude update`                             |
| `claude install stable`                    | 安装或重装指定版本                       | `claude install 2.1.118`                    |
| `claude -v` / `claude --version`           | 输出当前版本号                           | `claude -v`                                 |
| `claude --help`                            | 显示帮助 (注意: 不列出所有 flag)         | `claude --help`                             |
| `claude project purge [path]`              | 清除指定项目的所有本地 Claude Code 状态  | `claude project purge ~/work/api --dry-run` |
| `claude daemon status`                     | 打印后台 supervisor 的状态与 worker 数量 | `claude daemon status`                      |
| `claude doctor`                            | 诊断安装和配置问题 (自动尝试修复)        | `claude doctor`                             |

### 深度拆解

**安装机制.** Claude Code 以 npm 全局包形式分发, 入口二进制为 `claude`. Node.js 版本要求 >= 18. 安装后自动在 `~/.claude/` 创建用户级配置目录.
```bash
# 安装
npm install -g @anthropic-ai/claude-code
# 验证安装
claude -v
# 输出: 2.1.144
# 升级 (滚动更新)
claude update
# 重装特定版本 (用于回滚)
claude install 2.1.100
# 安装最新稳定版
claude install stable
```

**`claude project purge` 深度说明.** 该命令删除指定项目的全部本地状态: 对话记录, 任务列表, 调试日志, 文件编辑历史, 提示历史行, 以及该项目在 `~/.claude.json` 中的条目.

```bash
# 预览要删除的内容 (不执行)
claude project purge ~/work/my-repo --dry-run
# 从交互式列表中选择项目
claude project purge
# 跳过确认直接删除
claude project purge ~/work/my-repo -y
# 逐项确认删除
claude project purge ~/work/my-repo -i
# 删除所有项目的状态
claude project purge --all
```

> **避坑:** `purge` 不可撤销. 在 CI/CD 环境中使用 `--dry-run` 先预览, 确认范围无误再执行.

**`claude doctor`.** 运行全面的系统诊断: 检查 Node.js 版本, npm 包完整性, 认证状态, 后台守护进程, MCP 配置语法, 以及 settings.json 的有效性. 按 `f` 键可自动修复常见问题.

```bash
claude doctor
# 输出示例:
# ✔ Node.js v20.11.0
# ✔ Claude Code v2.1.144 installed
# ✔ Authenticated as me@example.com (subscription)
# ⚠ MCP server 'github' missing env GITHUB_TOKEN
#   Press 'f' to auto-fix (add token from keychain)
```

------

## 2. 认证与凭证管理

### 速查表

| 命令                          | 功能简述                              | 典型示例                                |
| :---------------------------- | :------------------------------------ | :-------------------------------------- |
| `claude auth login`           | 登录 Anthropic 账户 (浏览器 OAuth)    | `claude auth login`                     |
| `claude auth login --console` | 以 API 账单模式登录 Anthropic Console | `claude auth login --console`           |
| `claude auth login --sso`     | 强制走 SSO 认证流程                   | `claude auth login --sso`               |
| `claude auth login --email`   | 预填邮箱地址                          | `claude auth login --email me@acme.com` |
| `claude auth logout`          | 注销当前账户 (同时清除本地钥匙串)     | `claude auth logout`                    |
| `claude auth status`          | 以 JSON 输出认证状态; 退出码 0=已登录 | `claude auth status --text`             |
| `claude setup-token`          | 为 CI/脚本生成长效 OAuth Token        | `claude setup-token`                    |
| `claude config list`          | 列出当前所有配置项                    | `claude config list`                    |
| `claude config <key> <value>` | 设置或查看配置项                      | `claude config model claude-opus-4-6`   |

### 深度拆解

**认证优先级链 (从高到低):**

```text
CLI 启动时的 ANTHROPIC_API_KEY 环境变量
 -> ANTHROPIC_AUTH_TOKEN (Bearer Token)
 -> CLAUDE_CODE_OAUTH_TOKEN (OAuth 长效 Token)
 -> 系统钥匙串中存储的 Claude.ai 订阅凭证 (通过 claude auth login)
```



**关键区分:**

- `claude auth login`: 面向 Pro/Max/Team/Enterprise 订阅用户, 走 [Claude.ai](https://claude.ai/) OAuth. **无额外 API 账单.**
- `claude auth login --console`: 绑定 Anthropic Console API Key. **按 Token 计费.**
- `ANTHROPIC_API_KEY` 环境变量: 即使已通过订阅登录, 只要此变量存在且非空, **非交互模式 (`-p`) 下必然使用 API Key 并计费.** 交互模式下会弹出确认提示.

```bash
# 检查当前认证状态 (机器可读)
claude auth status
# 输出 (JSON):
# {
#   "authenticated": true,
#   "method": "subscription",
#   "account": "me@example.com",
#   "plan": "max"
# }

# 检查是否存在可能冲突的 API Key
echo $ANTHROPIC_API_KEY
# 清除 API Key (切回订阅计费)
unset ANTHROPIC_API_KEY
# 彻底清除 shell 配置中的 API Key 引用
grep -n "ANTHROPIC_API_KEY" ~/.zshrc ~/.bashrc 2>/dev/null

# 清除所有本地凭证 (重置认证状态)
rm -f ~/.claude/credentials.json
claude auth logout  # 同时清除钥匙串条目
```



**CI/CD 环境长效 Token:**

```bash
# 生成长效 Token (需要 Claude 订阅)
claude setup-token
# 将输出的 Token 存入 CI 的 Secrets, 然后:
export CLAUDE_CODE_OAUTH_TOKEN="<your-token>"
```

> **安全警告:** 永远不要将 `ANTHROPIC_API_KEY` 提交到 git 仓库. 使用 `.env` 文件并确认其已被 `.gitignore` 排除. API Key 泄露后立即在 [console.anthropic.com](https://console.anthropic.com/) 撤销.

**`claude config` 命令详解.** 用于查看和修改持久化配置 (存储在 `~/.claude/settings.json` 和项目级 `.claude/settings.json` 的合并结果).

```bash
# 列出所有配置 (显示当前生效值及来源)
claude config list
# 输出:
# model = claude-sonnet-4-6 (from /home/user/.claude/settings.json)
# effortLevel = high (from .claude/settings.json)
# defaultMode = auto (from .claude/settings.local.json)

# 获取单个配置
claude config model
# 设置配置 (user level)
claude config model claude-opus-4-6
# 设置项目级配置 (需在项目目录内)
claude config --local defaultMode plan
# 删除配置
claude config --unset allowedTools
```

------

## 3. 核心 CLI 命令与子命令全览

### 速查表

| 命令                               | 功能简述                               | 典型示例                                                    |
| :--------------------------------- | :------------------------------------- | :---------------------------------------------------------- |
| `claude`                           | 启动交互式会话                         | `claude`                                                    |
| `claude "query"`                   | 带初始提示启动交互会话                 | `claude "帮我梳理这个项目的架构"`                           |
| `claude -p "query"`                | 单次查询后退出 (Print 模式)            | `claude -p "解释这个函数"`                                  |
| `claude -c`                        | 恢复当前目录最近一次会话               | `claude -c`                                                 |
| `claude -c -p "query"`             | 以 Print 模式继续最近会话              | `claude -c -p "检查类型错误"`                               |
| `claude -r "session" "query"`      | 按 ID 或名称恢复指定会话               | `claude -r "auth-refactor" "完成这个 PR"`                   |
| `claude -n "name"`                 | 启动时为会话命名                       | `claude -n "payment-migration"`                             |
| `claude update`                    | 升级到最新版本                         | `claude update`                                             |
| `claude install [version]`         | 安装或重装指定版本二进制               | `claude install stable`                                     |
| `claude auth login`                | 登录认证                               | `claude auth login`                                         |
| `claude auth logout`               | 注销认证                               | `claude auth logout`                                        |
| `claude auth status`               | 查看认证状态 (JSON)                    | `claude auth status`                                        |
| `claude config list`               | 列出所有配置项                         | `claude config list`                                        |
| `claude config <key> [value]`      | 获取或设置配置                         | `claude config model claude-opus-4-6`                       |
| `claude doctor`                    | 诊断安装和配置问题                     | `claude doctor`                                             |
| `claude agents`                    | 打开 Agent 视图, 监控/调度后台并行会话 | `claude agents --json`                                      |
| `claude attach <id>`               | 将后台会话附加到当前终端               | `claude attach 7c5dcf5d`                                    |
| `claude stop <id>`                 | 停止后台会话 (别名: `claude kill`)     | `claude stop 7c5dcf5d`                                      |
| `claude rm <id>`                   | 从列表移除后台会话 (保留记录)          | `claude rm 7c5dcf5d`                                        |
| `claude logs <id>`                 | 打印后台会话的最近输出                 | `claude logs 7c5dcf5d`                                      |
| `claude respawn <id>`              | 重启后台会话 (保持对话记录)            | `claude respawn 7c5dcf5d`                                   |
| `claude respawn --all`             | 重启所有运行中的后台会话               | `claude respawn --all`                                      |
| `claude mcp add <name>`            | 添加 MCP 服务器                        | `claude mcp add github`                                     |
| `claude mcp remove <name>`         | 移除 MCP 服务器                        | `claude mcp remove github`                                  |
| `claude mcp list`                  | 列出所有 MCP 服务器                    | `claude mcp list`                                           |
| `claude mcp get <name>`            | 查看指定服务器配置                     | `claude mcp get github`                                     |
| `claude mcp reset-project-choices` | 重置项目级 MCP 审批                    | `claude mcp reset-project-choices`                          |
| `claude plugin install <plugin>`   | 安装插件                               | `claude plugin install code-review@claude-plugins-official` |
| `claude plugin uninstall <plugin>` | 卸载插件                               | `claude plugin uninstall code-review`                       |
| `claude plugin list`               | 列出已安装插件                         | `claude plugin list`                                        |
| `claude plugin update [plugin]`    | 更新插件                               | `claude plugin update --all`                                |
| `claude project purge [path]`      | 删除项目全部本地状态                   | `claude project purge --dry-run`                            |
| `claude remote-control`            | 启动 Remote Control 服务器             | `claude remote-control --name "My Project"`                 |
| `claude setup-token`               | 生成 CI 用长效 OAuth Token             | `claude setup-token`                                        |
| `claude auto-mode defaults`        | 打印 auto 模式分类器内置规则 (JSON)    | `claude auto-mode defaults > rules.json`                    |
| `claude auto-mode config`          | 打印应用 settings 后的实际生效配置     | `claude auto-mode config`                                   |
| `claude daemon status`             | 打印后台 supervisor 状态               | `claude daemon status`                                      |
| `claude daemon restart`            | 重启后台 supervisor (升级后使用)       | `claude daemon restart`                                     |
| `claude ultrareview [target]`      | 非交互式深度多 Agent 代码审查          | `claude ultrareview 1234 --json`                            |

### 深度拆解: `-p` vs `-c` 的本质区别

```text
claude -p "query"
  - 不保存会话到磁盘 (除非同时传 --session-id)
  - 单轮问答后立即退出, 返回码 0
  - 适合管道/脚本集成
  - 支持 --output-format json|text|stream-json
  - 支持 --max-budget-usd 预算上限保护

claude -c
  - 从磁盘恢复当前目录最近一次完整对话上下文
  - 进入交互模式继续会话
  - 等价于 claude --continue
```



**`claude agents` 的 JSON 模式 (脚本友好):**

```bash
# 列出所有运行中的后台会话 (JSON 格式, 供脚本解析)
claude agents --json
# 输出:
# [
#   {
#     "id": "7c5dcf5d",
#     "name": "api-migration",
#     "status": "running",
#     "cwd": "/home/user/projects/backend",
#     "startedAt": "2026-05-21T08:30:00Z"
#   }
# ]

# 只显示指定目录下的会话
claude agents --cwd ~/projects/backend --json
```



**`claude daemon restart`.** 升级 Claude Code 后, 应重启后台 supervisor 以确保新版本生效.

```bash
claude update
claude daemon restart
claude daemon status   # 验证 worker 已重新启动
```

------

## 4. CLI Flags 完整参考

### 4.1 会话控制 Flags

| Flag                       | 功能简述                                             | 典型示例                                                     |
| :------------------------- | :--------------------------------------------------- | :----------------------------------------------------------- |
| `--continue`, `-c`         | 恢复当前目录最近会话                                 | `claude -c`                                                  |
| `--resume`, `-r <session>` | 按 ID 或名称恢复指定会话; 无参数时弹出选择器         | `claude -r auth-refactor`                                    |
| `--name`, `-n <name>`      | 设置会话显示名称                                     | `claude -n "feat/payment"`                                   |
| `--session-id <uuid>`      | 指定会话 UUID (必须合法 UUID)                        | `claude --session-id "550e8400-e29b-41d4-a716-446655440000"` |
| `--fork-session`           | 恢复时创建新会话 ID 而非复用原 ID                    | `claude -r abc123 --fork-session`                            |
| `--from-pr <PR>`           | 恢复关联到指定 PR 的会话                             | `claude --from-pr 123`                                       |
| `--no-session-persistence` | 禁止会话写盘 (仅 Print 模式)                         | `claude -p --no-session-persistence "query"`                 |
| `--bg`                     | 以后台 Agent 模式启动, 立即返回                      | `claude --bg "排查 flaky 测试"`                              |
| `--remote`                 | 在 [claude.ai](https://claude.ai/) 上创建新 Web 会话 | `claude --remote "修复登录 Bug"`                             |
| `--remote-control`, `--rc` | 启动本地会话并开启远程控制                           | `claude --rc "My Project"`                                   |
| `--teleport`               | 将 Web 会话拉取到本地终端                            | `claude --teleport`                                          |

### 4.2 模型与推理 Flags

| Flag                       | 功能简述                                     | 典型示例                                         |
| :------------------------- | :------------------------------------------- | :----------------------------------------------- |
| `--model <model>`          | 设置本次会话模型 (覆盖 settings 和环境变量)  | `claude --model claude-opus-4-6`                 |
| `--effort <level>`         | 设置推理努力等级 (low/medium/high/xhigh/max) | `claude --effort high`                           |
| `--fallback-model <model>` | 主模型过载时自动 fallback (仅 Print 模式)    | `claude -p --fallback-model sonnet "query"`      |
| `--betas <headers>`        | 追加 anthropic-beta 请求头 (仅 API Key 用户) | `claude --betas interleaved-thinking-2025-05-14` |

### 4.3 系统提示词 Flags

| Flag                                 | 功能简述                       | 典型示例                                               |
| :----------------------------------- | :----------------------------- | :----------------------------------------------------- |
| `--system-prompt <text>`             | 完全替换默认系统提示词         | `claude --system-prompt "你是 Python 专家"`            |
| `--system-prompt-file <path>`        | 从文件加载内容替换系统提示词   | `claude --system-prompt-file ./prompts/review.txt`     |
| `--append-system-prompt <text>`      | 在默认系统提示词末尾追加文本   | `claude --append-system-prompt "始终使用 TypeScript"`  |
| `--append-system-prompt-file <path>` | 从文件加载内容追加到默认提示词 | `claude --append-system-prompt-file ./style-rules.txt` |

> **选择原则:** 若任务仍是编程助手场景, 用 `--append-*` 保留默认工具指引与安全指令, 只补充差异. 若是完全不同的 Agent 角色 (如日志分析管道), 用 `--system-prompt` 完全替换并自行负责工具指引.

### 4.4 工具与权限 Flags

| Flag                                   | 功能简述                                                 | 典型示例                                                     |
| :------------------------------------- | :------------------------------------------------------- | :----------------------------------------------------------- |
| `--permission-mode <mode>`             | 设置权限模式                                             | `claude --permission-mode plan`                              |
| `--allowedTools <rules>`               | 指定无需询问权限的工具/规则                              | `--allowedTools "Bash(git log *)" "Read"`                    |
| `--disallowedTools <rules>`            | 拒绝规则; 裸工具名从模型上下文移除                       | `--disallowedTools "Edit" "Bash(rm *)"`                      |
| `--tools <list>`                       | 限制可用内置工具集                                       | `--tools "Bash,Edit,Read"`                                   |
| `--tools ""`                           | 禁用所有内置工具                                         | `claude --tools ""`                                          |
| `--dangerously-skip-permissions`       | 跳过所有权限提示 (等价于 bypassPermissions 模式)         | `claude --dangerously-skip-permissions`                      |
| `--allow-dangerously-skip-permissions` | 将 bypassPermissions 加入 Shift+Tab 循环但不以此模式启动 | `claude --permission-mode plan --allow-dangerously-skip-permissions` |
| `--permission-prompt-tool <mcp-tool>`  | 非交互模式下指定 MCP 工具处理权限提示                    | `claude -p --permission-prompt-tool mcp_auth_tool "query"`   |
| `--add-dir <path>`                     | 新增工作目录 (赋予文件读写权限)                          | `claude --add-dir ../apps ../lib`                            |
| `--sandbox`                            | 启用沙箱模式 (平台支持时可用)                            | `claude --sandbox`                                           |

### 4.5 输入/输出 Flags

| Flag                                       | 功能简述                                          | 典型示例                                                     |
| :----------------------------------------- | :------------------------------------------------ | :----------------------------------------------------------- |
| `--print`, `-p`                            | Print 模式: 输出响应后退出                        | `claude -p "query"`                                          |
| `--output-format <fmt>`                    | 指定输出格式: text / json / stream-json           | `claude -p "query" --output-format json`                     |
| `--input-format <fmt>`                     | 指定输入格式: text / stream-json                  | `claude -p --input-format stream-json`                       |
| `--verbose`                                | 启用逐轮详细输出                                  | `claude --verbose`                                           |
| `--max-turns <n>`                          | 限制 Agentic 轮次 (仅 Print 模式)                 | `claude -p --max-turns 3 "query"`                            |
| `--max-budget-usd <amount>`                | API 调用预算上限 (仅 Print 模式)                  | `claude -p --max-budget-usd 5.00 "query"`                    |
| `--json-schema <schema>`                   | 验证并返回符合 JSON Schema 的结构化输出           | `claude -p --json-schema '{"type":"object"}' "query"`        |
| `--include-hook-events`                    | 在输出流中包含 Hook 生命周期事件 (需 stream-json) | `claude -p --output-format stream-json --include-hook-events "query"` |
| `--include-partial-messages`               | 在流中包含部分流式事件 (需 Print + stream-json)   | `claude -p --output-format stream-json --include-partial-messages "query"` |
| `--replay-user-messages`                   | 在 stdout 回显用户消息 (需 stream-json in/out)    | `claude -p --input-format stream-json --output-format stream-json --replay-user-messages` |
| `--exclude-dynamic-system-prompt-sections` | 将机器相关字段移出系统提示词以提升缓存命中        | `claude -p --exclude-dynamic-system-prompt-sections "query"` |

### 4.6 MCP 与插件 Flags

| Flag                       | 功能简述                                       | 典型示例                                             |
| :------------------------- | :--------------------------------------------- | :--------------------------------------------------- |
| `--mcp-config <file/json>` | 从 JSON 文件或字符串加载 MCP 服务器配置        | `claude --mcp-config ./mcp.json`                     |
| `--strict-mcp-config`      | 仅使用 `--mcp-config` 指定的 MCP, 忽略其他配置 | `claude --strict-mcp-config --mcp-config ./mcp.json` |
| `--plugin-dir <path>`      | 本次会话加载指定目录或 zip 的插件              | `claude --plugin-dir ./my-plugin`                    |
| `--plugin-url <url>`       | 从 URL 拉取插件 zip 用于本次会话               | `claude --plugin-url https://example.com/plugin.zip` |

### 4.7 Agent 与子 Agent Flags

| Flag                     | 功能简述                                  | 典型示例                                                     |
| :----------------------- | :---------------------------------------- | :----------------------------------------------------------- |
| `--agent <name>`         | 指定本次会话使用的 Agent 配置             | `claude --agent my-custom-agent`                             |
| `--agents <json>`        | 动态通过 JSON 定义子 Agent                | `claude --agents '{"reviewer":{"description":"审查代码","prompt":"你是代码审查专家"}}'` |
| `--teammate-mode <mode>` | Agent Team 显示模式: auto/in-process/tmux | `claude --teammate-mode in-process`                          |

### 4.8 Worktree & IDE Flags

| Flag                      | 功能简述                           | 典型示例                                |
| :------------------------ | :--------------------------------- | :-------------------------------------- |
| `--worktree`, `-w <name>` | 在隔离 git worktree 中启动         | `claude -w feature-auth`                |
| `--tmux`                  | 为 worktree 创建 tmux 会话         | `claude -w feature-auth --tmux`         |
| `--tmux=classic`          | 使用传统 tmux (非 iTerm2 原生窗格) | `claude -w feature-auth --tmux=classic` |
| `--ide`                   | 自动连接到唯一可用的 IDE           | `claude --ide`                          |
| `--chrome`                | 启用 Chrome 浏览器集成             | `claude --chrome`                       |
| `--no-chrome`             | 本次会话禁用 Chrome 集成           | `claude --no-chrome`                    |

### 4.9 调试与诊断 Flags

| Flag                       | 功能简述                                                   | 典型示例                                           |
| :------------------------- | :--------------------------------------------------------- | :------------------------------------------------- |
| `--debug [categories]`     | 启用调试模式, 可指定分类过滤                               | `claude --debug "api,mcp"`                         |
| `--debug-file <path>`      | 将调试日志写入指定文件 (隐式启用 debug)                    | `claude --debug-file /tmp/claude-debug.log`        |
| `--setting-sources <list>` | 指定加载的配置来源 (user/project/local)                    | `claude --setting-sources user,project`            |
| `--settings <json/path>`   | 传入临时 settings JSON (本次会话生效)                      | `claude --settings ./settings.json`                |
| `--disable-slash-commands` | 禁用本次会话的所有技能和命令                               | `claude --disable-slash-commands`                  |
| `--bare`                   | 极简模式: 跳过 hooks/skills/plugins/MCP/CLAUDE.md 自动发现 | `claude --bare -p "query"`                         |
| `--init`                   | 会话前执行 Setup hooks (仅 Print 模式)                     | `claude -p --init "query"`                         |
| `--init-only`              | 执行 Setup 和 SessionStart hooks 后退出                    | `claude --init-only`                               |
| `--maintenance`            | 以 maintenance 匹配器执行 Setup hooks                      | `claude -p --maintenance "query"`                  |
| `--channels <list>`        | 监听指定 MCP 服务器的 channel 通知                         | `claude --channels plugin:my-notifier@marketplace` |
| `--version`, `-v`          | 输出版本号                                                 | `claude -v`                                        |

------

## 5. 非交互式 Print 模式与管道执行

### 速查表

| 场景                  | 命令                                                         | 说明                            |
| :-------------------- | :----------------------------------------------------------- | :------------------------------ |
| 单次查询退出          | `claude -p "解释这个函数"`                                   | 输出到 stdout, 退出码 0         |
| 管道传入文件内容      | `cat crash.log | claude -p "分析崩溃原因"`                   | stdin 自动作为上下文            |
| JSON 输出             | `claude -p "query" --output-format json`                     | 结构化 JSON 响应                |
| 流式 JSON             | `claude -p "query" --output-format stream-json`              | 逐事件流式输出                  |
| 续接会话 + Print 模式 | `claude -c -p "继续优化上次的代码"`                          | 恢复上下文 + 单次输出           |
| 预算保护              | `claude -p --max-budget-usd 2.00 "重构整个模块"`             | 超过预算自动停止                |
| 轮次保护              | `claude -p --max-turns 5 "query"`                            | 超过轮次报错退出                |
| 结构化输出验证        | `claude -p --json-schema '{"type":"object","properties":{"summary":{"type":"string"}}}' "query"` | 验证 JSON Schema                |
| 缓存优化              | `claude -p --exclude-dynamic-system-prompt-sections "query"` | 多用户/多机器场景提升缓存命中率 |

### 深度拆解: Print 模式的 Token 消耗与缓存逻辑

**为什么 `--exclude-dynamic-system-prompt-sections` 很重要:**
Claude Code 默认将工作目录, 机器信息, 内存路径, git 仓库标志注入系统提示词. 这些字段因机器不同而变化, 导致不同用户/机器运行同一任务时缓存无法命中. 此 Flag 将这些动态字段移入第一条用户消息, 系统提示词变为静态内容, **Prompt Cache 命中率从 0% 提升至接近 100%.**

```text
有此 Flag 的 Token 成本结构:
  系统提示词 (静态, 可缓存) : ~3000 tokens [只需付一次]
  用户消息 (含动态字段)     : ~500 tokens  [每次付费]

无此 Flag 的 Token 成本结构:
  系统提示词 (动态, 每次不同): ~3500 tokens [每次全额付费]
```

**`stream-json` 格式的事件结构:**

```bash
claude -p "分析 src/auth.ts 的安全漏洞" --output-format stream-json
# 每行一个 JSON 事件:
# {"type":"system","subtype":"init","session_id":"...","model":"claude-opus-4-6"}
# {"type":"assistant","message":{"role":"assistant","content":[{"type":"text","text":"..."}]}}
# {"type":"result","subtype":"success","cost_usd":0.0023,"duration_ms":3200}
```



**完整管道示例: 生产日志分析**

```bash
# 从 Kubernetes 拉取最近 100 行错误日志, 传给 Claude 分析根因
kubectl logs deployment/api-server --tail=100 2>&1 \
  | grep -E "ERROR|FATAL|panic" \
  | claude -p \
    --exclude-dynamic-system-prompt-sections \
    --output-format json \
    --max-budget-usd 0.50 \
    "分析这些错误日志, 找出最可能的根因, 返回 JSON 格式: {root_cause, affected_components, suggested_fix}"

# 期望 JSON 输出:
# {
#   "root_cause": "数据库连接池耗尽, 超时时间设置过短 (5s)",
#   "affected_components": ["api-server", "postgres-pool"],
#   "suggested_fix": "将 DB_POOL_TIMEOUT 从 5000 增加至 30000ms, 并设置 DB_POOL_SIZE=20"
# }
```

------

## 6. 交互模式: 内置斜杠命令全量速查

### 6.1 会话管理命令

| 命令                      | 功能简述                                                     | 典型示例                               |
| :------------------------ | :----------------------------------------------------------- | :------------------------------------- |
| `/clear [name]`           | 清空对话开启新会话; 可为旧会话命名                           | `/clear "登录模块重构完成"`            |
| `/compact [instructions]` | 压缩当前对话以释放上下文窗口                                 | `/compact 保留所有错误处理模式`        |
| `/branch [name]`          | 在当前点创建对话分支 (别名: `/fork`)                         | `/branch "尝试方案B"`                  |
| `/resume [session]`       | 按 ID/名称恢复历史会话 (别名: `/continue`)                   | `/resume auth-refactor`                |
| `/rewind`                 | 回滚对话和/或代码到之前的检查点 (别名: `/checkpoint`, `/undo`) | `/rewind`                              |
| `/export [filename]`      | 将当前对话导出为纯文本                                       | `/export session-2026-05-21.txt`       |
| `/rename [name]`          | 重命名当前会话 (无参数则自动生成)                            | `/rename "feat/oauth-integration"`     |
| `/background [prompt]`    | 将当前会话转为后台 Agent 运行 (别名: `/bg`)                  | `/background 继续跑完所有测试`         |
| `/goal [condition|clear]` | 设置完成目标; Claude 持续工作直至满足条件                    | `/goal 让所有 CI 测试通过`             |
| `/btw <question>`         | 提一个不计入对话历史的临时问题                               | `/btw 这个库的 MIT License 允许商用吗` |
| `/recap`                  | 按需生成当前会话的一行摘要                                   | `/recap`                               |

### 6.2 上下文与内存管理

| 命令              | 功能简述                                         | 典型示例                               |
| :---------------- | :----------------------------------------------- | :------------------------------------- |
| `/context [all]`  | 以彩色网格可视化当前上下文使用情况               | `/context all`                         |
| `/memory`         | 编辑 CLAUDE.md 内存文件, 管理自动内存            | `/memory`                              |
| `/add-dir <path>` | 本次会话新增工作目录                             | `/add-dir ../shared-lib`               |
| `/init`           | 为项目生成 CLAUDE.md 向导文件                    | `/init`                                |
| `/compact`        | **上下文接近满时的关键操作** — 在超过 80% 时使用 | `/compact 保留 API 接口定义和测试用例` |

### 6.3 代码质量与审查命令

| 命令                   | 功能简述                                                     | 典型示例                                |
| :--------------------- | :----------------------------------------------------------- | :-------------------------------------- |
| `/review [PR]`         | 在当前会话中本地审查 PR                                      | `/review`                               |
| `/security-review`     | 针对当前分支变更进行安全漏洞分析                             | `/security-review`                      |
| `/diff`                | 打开交互式 diff 查看器 (uncommitted 变更 + 逐轮 diff)        | `/diff`                                 |
| `/simplify [focus]`    | 审查最近修改的文件, 应用代码质量和效率改进                   | `/simplify 关注内存效率`                |
| `/batch <instruction>` | **[Skill]** 将大规模变更分解为并行子任务, 每个在独立 worktree 中运行 | `/batch 将 src/ 从 CommonJS 迁移到 ESM` |
| `/ultrareview [PR]`    | 在云端沙箱运行深度多 Agent 代码审查                          | `/ultrareview 1234`                     |
| `/autofix-pr [prompt]` | 启动 Web 会话监控 PR, 自动修复 CI 失败和 review 意见         | `/autofix-pr 只修复 lint 和类型错误`    |

### 6.4 模型与推理配置

| 命令                   | 功能简述                                         | 典型示例                   |
| :--------------------- | :----------------------------------------------- | :------------------------- |
| `/model [model]`       | 切换模型 (无参数弹出选择器; 左右箭头调整 effort) | `/model claude-sonnet-4-6` |
| `/effort [level|auto]` | 设置推理努力等级; 无参数开启滑块                 | `/effort high`             |
| `/fast [on|off]`       | 切换快速模式 (同模型, 速度优化 API 设置)         | `/fast on`                 |
| `/config`              | 打开 Settings 界面 (别名: `/settings`)           | `/config`                  |

### 6.5 Agent 与并行任务管理

| 命令                        | 功能简述                                                 | 典型示例                    |
| :-------------------------- | :------------------------------------------------------- | :-------------------------- |
| `/agents`                   | 管理 Agent 子配置                                        | `/agents`                   |
| `/tasks`                    | 列出并管理后台任务 (别名: `/bashes`)                     | `/tasks`                    |
| `/stop`                     | 停止当前后台会话 (附加状态下可用)                        | `/stop`                     |
| `/loop [interval] [prompt]` | **[Skill]** 按间隔循环执行提示; 省略间隔则 Claude 自节奏 | `/loop 5m 检查部署是否完成` |

### 6.6 权限与安全管理

| 命令                        | 功能简述                                                     | 典型示例                    |
| :-------------------------- | :----------------------------------------------------------- | :-------------------------- |
| `/permissions`              | 管理工具权限的允许/询问/拒绝规则 (别名: `/allowed-tools`)    | `/permissions`              |
| `/sandbox`                  | 切换沙箱模式 (平台支持时)                                    | `/sandbox`                  |
| `/plan [description]`       | 直接进入计划模式 (只规划不执行)                              | `/plan 重构认证模块`        |
| `/fewer-permission-prompts` | **[Skill]** 分析历史记录, 自动生成只读操作白名单到 settings.json | `/fewer-permission-prompts` |

### 6.7 MCP 与集成管理

| 命令                  | 功能简述                         | 典型示例              |
| :-------------------- | :------------------------------- | :-------------------- |
| `/mcp`                | 管理 MCP 服务器连接和 OAuth 认证 | `/mcp`                |
| `/plugin`             | 管理 Claude Code 插件            | `/plugin`             |
| `/ide`                | 管理 IDE 集成并显示状态          | `/ide`                |
| `/hooks`              | 查看 Hook 配置                   | `/hooks`              |
| `/chrome`             | 配置 Claude in Chrome 设置       | `/chrome`             |
| `/install-github-app` | 为仓库配置 Claude GitHub Actions | `/install-github-app` |
| `/install-slack-app`  | 安装 Claude Slack 应用           | `/install-slack-app`  |

### 6.8 项目与会话工具

| 命令                      | 功能简述                                                     | 典型示例                          |
| :------------------------ | :----------------------------------------------------------- | :-------------------------------- |
| `/plan`                   | 进入计划模式                                                 | `/plan`                           |
| `/skills`                 | 列出可用的 Skills (按 `t` 排序 token 数)                     | `/skills`                         |
| `/copy [N]`               | 复制最后一条 (或第 N 条) 响应到剪贴板                        | `/copy 2`                         |
| `/usage`                  | 显示会话成本, 计划用量限制 (别名: `/cost`, `/stats`)         | `/usage`                          |
| `/status`                 | 打开 Settings 界面 Status 标签 (响应过程中也可用)            | `/status`                         |
| `/ultraplan <prompt>`     | 在 ultraplan 会话中起草计划, 在浏览器审阅后远程执行          | `/ultraplan 设计新的支付系统架构` |
| `/remote-control`         | 使本地会话可从 [claude.ai](https://claude.ai/) 远程控制 (别名: `/rc`) | `/rc`                             |
| `/teleport`               | 将 Web 会话拉取到本地终端 (别名: `/tp`)                      | `/tp`                             |
| `/team-onboarding`        | 从 Claude Code 使用历史生成团队上手指南                      | `/team-onboarding`                |
| `/insights`               | 生成分析当前 Claude Code 会话模式的报告                      | `/insights`                       |
| `/schedule [description]` | 创建/列出/运行定时例程 (Anthropic 管理云基础设施)            | `/schedule 每天 9am 检查安全漏洞` |

### 6.9 调试与诊断命令

| 命令                   | 功能简述                                      | 典型示例                         |
| :--------------------- | :-------------------------------------------- | :------------------------------- |
| `/doctor`              | 诊断 Claude Code 安装和配置 (按 `f` 自动修复) | `/doctor`                        |
| `/debug [description]` | **[Skill]** 启用 debug 日志并分析问题         | `/debug 研究 MCP 连接超时`       |
| `/heapdump`            | 写入 JS 堆快照用于诊断高内存占用              | `/heapdump`                      |
| `/terminal-setup`      | 安装 Shift+Enter 等快捷键绑定 (iTerm2/VSCode) | `/terminal-setup`                |
| `/release-notes`       | 在交互版本选择器中查看更新日志                | `/release-notes`                 |
| `/feedback [report]`   | 提交反馈 (别名: `/bug`)                       | `/feedback 遇到了一个死循环 bug` |

### 6.10 外观与界面命令

| 命令                        | 功能简述                                      | 典型示例          |
| :-------------------------- | :-------------------------------------------- | :---------------- |
| `/theme`                    | 更换颜色主题 (含 auto/daltonized/ANSI/自定义) | `/theme`          |
| `/color [color|default]`    | 设置提示栏颜色                                | `/color cyan`     |
| `/tui [default|fullscreen]` | 切换 TUI 渲染器并重启 (保留对话)              | `/tui fullscreen` |
| `/focus`                    | 切换专注视图 (仅显示最后提示+摘要+响应)       | `/focus`          |
| `/scroll-speed`             | 交互式调整鼠标滚轮速度                        | `/scroll-speed`   |
| `/statusline`               | 配置状态行显示内容                            | `/statusline`     |
| `/keybindings`              | 打开或创建键绑定配置文件                      | `/keybindings`    |
| `/voice [hold|tap|off]`     | 切换语音听写模式                              | `/voice tap`      |

### 6.11 Bundled Skills (内置技能)

> 这些是提示词驱动的内置技能, 而非硬编码的内置命令. Claude 可自动调用, 也可手动触发.

| Skill                                          | 功能简述                                      | 典型示例                                      |
| :--------------------------------------------- | :-------------------------------------------- | :-------------------------------------------- |
| `/batch <instruction>`                         | 大规模并行代码变更 (每单元独立 worktree + PR) | `/batch 为所有 API handler 添加 OpenAPI 注释` |
| `/simplify [focus]`                            | 并行启动 3 个审查 Agent, 应用代码简化修复     | `/simplify 专注消除重复代码`                  |
| `/debug [description]`                         | 启用调试日志并排查问题                        | `/debug 分析为何测试在 CI 上超时`             |
| `/loop [interval] [prompt]`                    | 周期性循环执行任务 (别名: `/proactive`)       | `/loop 30s 监控日志中的新 ERROR`              |
| `/claude-api [migrate|managed-agents-onboard]` | 加载 Claude API 参考资料; 支持模型迁移向导    | `/claude-api migrate`                         |
| `/run`                                         | 启动并驱动应用以验证变更                      | `/run`                                        |
| `/verify`                                      | 构建并运行应用以确认变更效果                  | `/verify`                                     |
| `/run-skill-generator`                         | 为项目录制 run/verify 配方                    | `/run-skill-generator`                        |
| `/fewer-permission-prompts`                    | 扫描记录自动生成权限白名单                    | `/fewer-permission-prompts`                   |

------

## 7. 键盘快捷键与 TUI 终端控制

### 速查表

| 快捷键                   | 功能描述                                                     | 备注                                             |
| :----------------------- | :----------------------------------------------------------- | :----------------------------------------------- |
| `Ctrl+C`                 | 取消当前响应/操作                                            | 通用中断                                         |
| `Ctrl+C` (双击)          | 强制退出 Claude Code                                         | 已在执行操作时慎用                               |
| `Shift+Tab`              | 循环切换权限模式 (default -> acceptEdits -> plan -> auto -> bypassPermissions) | 需先运行 `/terminal-setup`                       |
| `Shift+Enter`            | 输入框内换行 (不提交)                                        | 需先运行 `/terminal-setup`                       |
| `Option+T` / `Alt+T`     | 为下一轮切换 Extended Thinking (深度推理模式)                | 需先运行 `/terminal-setup`                       |
| `Option+P` / `Alt+P`     | 切换活动模型 (保留已输入内容)                                | 需先运行 `/terminal-setup`                       |
| `Ctrl+G`                 | 在外部编辑器中打开当前输入                                   | 需先运行 `/terminal-setup`                       |
| `Ctrl+B`                 | 将长时间运行的命令移至后台                                   | 需 `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS` 未设置 |
| `Esc` (单次)             | 取消当前操作                                                 |                                                  |
| `Esc + Esc` (双击)       | 打开 rewind 菜单 (可选: 仅回滚代码 or 仅回滚对话)            |                                                  |
| `PgUp` / `PgDn`          | 翻页滚动 (fullscreen 模式)                                   |                                                  |
| `←` / `→` (在 /model 中) | 调整推理努力等级                                             |                                                  |
| `↑` / `↓` (在 /diff 中)  | 浏览变更文件列表                                             |                                                  |
| `←` / `→` (在 /diff 中)  | 切换当前 git diff 和各轮次 diff                              |                                                  |

### 深度拆解: Shift+Tab 权限模式循环

按下 `Shift+Tab` 时, Claude Code 在以下模式间循环切换:

```text
default (默认) -> acceptEdits (自动接受文件编辑) -> plan (只规划不执行) -> auto (自动分类器模式) -> bypassPermissions (跳过所有权限)
```

如果启动时传入了 `--allow-dangerously-skip-permissions`, `bypassPermissions` 会被加入循环但不作为初始模式. 如果没有此 flag, 循环中不包含 `bypassPermissions`.

**`/terminal-setup` 的必要性.** 部分快捷键 (Shift+Enter, Option+T 等) 依赖终端配置. 运行 `/terminal-setup` 会自动检测终端类型 (iTerm2, VSCode, Windows Terminal) 并安装必要的配置文件.

------

## 8. 权限模式与安全边界

### 速查表: 六种权限模式

| 模式名              | 说明                                 | 启动方式                                |
| :------------------ | :----------------------------------- | :-------------------------------------- |
| `default`           | 每次有副作用的工具调用都询问         | `claude` (默认)                         |
| `acceptEdits`       | 自动接受文件编辑, 其他操作仍询问     | `claude --permission-mode acceptEdits`  |
| `plan`              | 只允许只读工具; 写操作需用户手动批准 | `claude --permission-mode plan`         |
| `auto`              | 由 AI 分类器决定是否需要询问         | `claude --permission-mode auto`         |
| `dontAsk`           | 文档中列出的扩展允许集, 减少打扰     | `claude --permission-mode dontAsk`      |
| `bypassPermissions` | **跳过所有权限检查 (YOLO 模式)**     | `claude --dangerously-skip-permissions` |

### Auto 模式分类器

```bash
# 查看内置分类器规则 (JSON)
claude auto-mode defaults > rules.json
# 查看应用 settings 后的实际生效配置
claude auto-mode config

# 示例输出片段:
# {
#   "allowWithoutPrompt": ["Read", "Glob", "Grep", "Bash(git log *)", "Bash(git status *)"],
#   "askBeforeExecute": ["Edit", "Write", "Bash(npm install *)", "Bash(pip install *)"],
#   "alwaysDeny": ["Bash(rm -rf /)", "Bash(curl * | bash)"]
# }
```



### 精细化权限规则语法

```bash
# 允许特定 git 只读命令无需询问
claude --allowedTools "Bash(git log *)" "Bash(git diff *)" "Bash(git status *)" "Read" "Glob"
# 拒绝危险命令 (保留工具但拒绝匹配的调用)
claude --disallowedTools "Bash(rm -rf *)" "Bash(sudo *)" "Bash(curl * | bash)"
# 完全从模型上下文移除某工具 (裸工具名)
claude --disallowedTools "Edit"
```



**在 `.claude/settings.json` 中持久化权限规则:**

```json
{
  "permissions": {
    "allow": [
      "Bash(git log *)",
      "Bash(git diff *)",
      "Bash(git status)",
      "Bash(npm test)",
      "Read",
      "Glob",
      "Grep"
    ],
    "deny": [
      "Bash(rm -rf *)",
      "Bash(sudo *)",
      "Bash(curl * | sh)",
      "Bash(curl * | bash)"
    ]
  }
}
```



### 沙箱模式



```bash
# 启动沙箱模式 (文件系统隔离, 平台支持时可用)
claude --sandbox
# 或在交互会话中切换
/sandbox
```



### 敏感文件保护最佳实践

```bash
# 在 CLAUDE.md 中声明禁止读取的文件模式
cat >> .claude/CLAUDE.md << 'EOF'
## Security Rules
- NEVER read, display, or transmit the contents of .env, .env.*, *.pem, *.key, id_rsa, id_ed25519
- NEVER output API keys, tokens, passwords, or secrets
- If you find credentials in code, flag them as a security issue instead of using them
EOF

# 使用 .claude/settings.json 中的 deny 规则
# (在 settings.json 的 permissions.deny 中添加:)
# "Read(.env)", "Read(.env.*)", "Read(*.pem)", "Read(*.key)"
```

> **YOLO 模式 (`bypassPermissions`) 使用准则:** 仅在可完全重置的隔离环境中使用, 如 Docker 容器, git worktree, 或专用 VM. 绝对不要在生产环境或含敏感凭证的机器上使用.

------

## 9. 后台 Agents 调度与会话管理

### 速查表

| 操作                 | 命令                            | 说明                     |
| :------------------- | :------------------------------ | :----------------------- |
| 后台启动会话         | `claude --bg "排查 flaky 测试"` | 返回 session ID          |
| 查看所有后台会话     | `claude agents`                 | 交互式界面               |
| 以 JSON 查看会话     | `claude agents --json`          | 脚本友好                 |
| 附加到后台会话       | `claude attach 7c5dcf5d`        | 在当前终端交互           |
| 停止后台会话         | `claude stop 7c5dcf5d`          | 保留记录                 |
| 查看后台日志         | `claude logs 7c5dcf5d`          | 实时输出                 |
| 重启后台会话         | `claude respawn 7c5dcf5d`       | 保持对话完整性           |
| 重启所有会话         | `claude respawn --all`          | 升级二进制后使用         |
| 从列表移除会话       | `claude rm 7c5dcf5d`            | 对话记录保留在磁盘       |
| 查看 supervisor 状态 | `claude daemon status`          | 诊断 supervisor 是否运行 |
| 重启 supervisor      | `claude daemon restart`         | 升级后执行               |
| 在会话中转后台       | `/bg 继续运行测试`              | 交互命令                 |
| 在会话中管理任务     | `/tasks`                        | 后台任务列表             |

### 深度拆解: 并行多 Agent 工作流

**场景: 同时启动 3 个 Agent 并行处理不同模块**

```bash
# 后台启动 Agent 1: 后端 API 迁移
claude --bg \
  --name "backend-migration" \
  --permission-mode auto \
  --model claude-opus-4-6 \
  "将 src/api/ 下所有 REST handler 迁移到新的 OpenAPI 3.1 规范, 保持向后兼容"
# 输出: Started background session: a1b2c3d4
# Management: claude attach a1b2c3d4 | claude stop a1b2c3d4 | claude logs a1b2c3d4

# 后台启动 Agent 2: 前端组件重构
claude --bg \
  --name "frontend-refactor" \
  --permission-mode acceptEdits \
  "将 src/components/ 下所有 class 组件转换为函数式组件 + Hooks"

# 后台启动 Agent 3: 测试补全
claude --bg \
  --name "test-coverage" \
  --model claude-sonnet-4-6 \
  "为 src/utils/ 下所有工具函数补全单元测试, 目标覆盖率 > 90%"

# 监控所有进度
claude agents --json | jq '.[] | {name, status, id}'

# 查看特定 Agent 的最新输出
claude logs backend-migration

# 当 backend-migration 完成后附加查看结果
claude attach a1b2c3d4
```



**`/batch` Skill 的并行任务架构:**
`/batch` 命令会自动执行以下流程:

1. 研究代码库, 将任务分解为 5-30 个独立工作单元
2. 展示分解计划, 等待用户批准
3. 为每个单元在独立 git worktree 中启动后台子 Agent
4. 每个子 Agent 独立实现, 运行测试, 开 PR
5. 所有结果汇总回主会话

```bash
# 示例: 大规模迁移
/batch 将项目中所有 moment.js 依赖替换为 date-fns, 保持 API 行为一致
```

------

## 10. MCP 服务器配置

### 速查表: `claude mcp` 子命令

| 子命令                             | 功能简述                        | 典型示例                           |
| :--------------------------------- | :------------------------------ | :--------------------------------- |
| `claude mcp add <name>`            | 添加 MCP 服务器                 | `claude mcp add github`            |
| `claude mcp remove <name>`         | 移除 MCP 服务器                 | `claude mcp remove github`         |
| `claude mcp list`                  | 列出所有已配置的 MCP 服务器     | `claude mcp list`                  |
| `claude mcp get <name>`            | 查看指定服务器配置              | `claude mcp get github`            |
| `claude mcp reset-project-choices` | 重置项目级 MCP 服务器的审批状态 | `claude mcp reset-project-choices` |

### 通过 `--mcp-config` Flag 配置

```bash
# 通过 JSON 文件加载
claude --mcp-config ./mcp.json
# 通过内联 JSON 字符串加载
claude --mcp-config '{"mcpServers":{"github":{"command":"npx","args":["@modelcontextprotocol/server-github"]}}}'
# 严格模式: 只使用 --mcp-config 指定的服务器
claude --strict-mcp-config --mcp-config ./ci-mcp.json
```



### MCP 配置文件结构 (`~/.claude/mcp.json` 或项目级)

```json
{
  "mcpServers": {
    "github": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-github"],
      "env": {
        "GITHUB_PERSONAL_ACCESS_TOKEN": "${GITHUB_TOKEN}"
      }
    },
    "postgres": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-postgres"],
      "env": {
        "POSTGRES_CONNECTION_STRING": "postgresql://localhost/mydb"
      }
    },
    "filesystem": {
      "command": "npx",
      "args": [
        "-y",
        "@modelcontextprotocol/server-filesystem",
        "/home/user/projects",
        "/tmp/workspace"
      ]
    },
    "slack": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-slack"],
      "env": {
        "SLACK_BOT_TOKEN": "${SLACK_BOT_TOKEN}",
        "SLACK_TEAM_ID": "${SLACK_TEAM_ID}"
      }
    }
  }
}
```



### 代理 (Proxy) 配置

```bash
# 通过环境变量配置 HTTP/HTTPS 代理
export HTTPS_PROXY="https://proxy.corp.example.com:8080"
export HTTP_PROXY="http://proxy.corp.example.com:8080"
export NO_PROXY="localhost,127.0.0.1,internal.corp.example.com"

# 自定义 API 端点 (通过内部 LLM 网关路由)
export ANTHROPIC_BASE_URL="https://llm-gateway.corp.example.com/v1"
export ANTHROPIC_API_KEY="sk-ant-..."

# 禁用实验性 beta 头 (第三方网关常见需求)
export CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS=1

# mTLS 认证
export CLAUDE_CODE_CLIENT_CERT="/path/to/client.crt"
export CLAUDE_CODE_CLIENT_KEY="/path/to/client.key"
export CLAUDE_CODE_CLIENT_KEY_PASSPHRASE="your-passphrase"
```



### MCP 工具搜索扩展

当 MCP 工具数量超过模型上下文容量时, Claude Code 支持 MCP Tool Search 动态加载机制. 当 `ANTHROPIC_BASE_URL` 指向非 Anthropic 官方主机时, 工具搜索默认禁用.

```bash
# 代理环境下强制启用工具搜索
export ENABLE_TOOL_SEARCH=true
```

------

## 11. 项目配置: CLAUDE.md 与 settings.json

### 11.1 CLAUDE.md 语法与结构

CLAUDE.md 是 Claude Code 最重要的上下文注入文件. 它在每次会话启动时自动加载到系统提示词中, 属于**持久化项目记忆**.

**文件加载层级 (从低到高优先级):**

```text
~/.claude/CLAUDE.md              # 用户级全局规则
.claude/CLAUDE.md                # 项目级规则
.claude/rules/*.md               # 项目级规则片段 (按文件名字母排序加载)
CLAUDE.local.md                  # 本地个人规则 (加入 .gitignore)
CLAUDE.md (项目根目录)           # 主项目规则
```



**CLAUDE.md 完整结构示例:**

```markdown
# 项目: PaymentService

## Tech Stack
- Runtime: Node.js 20 LTS, TypeScript 5.4
- Framework: Express 4, Prisma ORM
- Test: Jest + Supertest
- DB: PostgreSQL 15

## Code Style
- 所有函数必须有 JSDoc 注释
- 使用 async/await, 禁止回调嵌套
- 错误处理统一使用自定义 AppError 类
- 禁止 any 类型, 使用 unknown 配合类型守卫

## Architecture Rules
- Service 层不得直接访问 DB (通过 Repository 层)
- 所有外部 API 调用必须在 adapters/ 目录
- 环境变量通过 src/config/env.ts 统一管理

## Testing Requirements
- 每个新功能必须包含单元测试
- API 端点必须有集成测试
- 最低覆盖率: 语句 85%, 分支 80%

## Security Rules
- NEVER read or output contents of .env, *.pem, *.key, id_rsa
- NEVER hardcode credentials in code
- 所有用户输入必须经过 Zod 验证
- SQL 查询只能通过 Prisma, 禁止原始 SQL

## Git Conventions
- Commit message 遵循 Conventional Commits 规范: feat/fix/chore/docs/refactor/test/perf/ci
- 不得直接提交到 main 分支

## Path-Specific Rules
<!-- 仅在处理 src/payments/ 下的文件时加载 -->
### [paths: src/payments/**]
- 所有金额计算使用 Decimal.js, 禁止浮点运算
- 支付状态机: pending -> processing -> succeeded/failed
- 每次状态变更必须写入 payment_events 表
```



**路径感知规则 (Path-Specific Rules):**

```markdown
### [paths: src/api/**]
- 所有 handler 必须使用 express-async-errors 包装
- 响应格式统一: { data, error, meta }

### [paths: tests/**]
- 测试文件命名: *.test.ts 或 *.spec.ts
- 每个 describe 块最多 3 层嵌套
```



**动态上下文注入:**

```markdown
## Current Environment
!`node --version`
!`git branch --show-current`
!`cat package.json | jq .version`
```



### 11.2 settings.json 配置层级

**文件路径与加载优先级 (从高到低):**

```text
CLI --settings flag 传入的值           # 最高优先级, 仅当前会话
.claude/settings.local.json           # 本地个人覆盖 (加入 .gitignore)
.claude/settings.json                 # 项目级共享配置 (提交到 git)
~/.claude/settings.json               # 用户级全局配置
企业级 managed settings               # 管理员下发, 最低优先级但可设为不可覆盖
```



**完整 settings.json 示例:**

```json
{
  "model": "claude-opus-4-6",
  "effortLevel": "high",
  "defaultMode": "auto",
  "viewMode": "verbose",
  "permissions": {
    "allow": [
      "Bash(git log *)",
      "Bash(git diff *)",
      "Bash(git status)",
      "Bash(git add *)",
      "Bash(npm test)",
      "Bash(npm run lint)",
      "Read",
      "Glob",
      "Grep"
    ],
    "deny": [
      "Bash(rm -rf *)",
      "Bash(sudo *)",
      "Bash(curl * | bash)",
      "Bash(eval *)",
      "Read(.env)",
      "Read(.env.*)"
    ],
    "additionalDirectories": [
      "../shared-types",
      "../common-utils"
    ]
  },
  "env": {
    "ANTHROPIC_MODEL": "claude-opus-4-6",
    "BASH_DEFAULT_TIMEOUT_MS": "120000",
    "BASH_MAX_TIMEOUT_MS": "600000",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "0"
  },
  "includeGitInstructions": true,
  "autoConnectIde": true,
  "respectGitignore": true,
  "mcpServers": {
    "github": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-github"],
      "env": {
        "GITHUB_PERSONAL_ACCESS_TOKEN": "${GITHUB_TOKEN}"
      }
    }
  }
}
```

------

## 12. Skills 与自定义命令系统

### Skills vs 内置命令的本质区别

| 维度     | 内置命令         | Skills                                   |
| :------- | :--------------- | :--------------------------------------- |
| 实现方式 | CLI 中硬编码逻辑 | 提示词 + 指令 (SKILL.md)                 |
| 调用方式 | 手动 `/command`  | 手动 `/skill` 或 Claude 自动调用         |
| 自动调用 | 不支持           | 根据 `description` 匹配自动触发          |
| 存储路径 | 内置             | `~/.claude/skills/` 或 `.claude/skills/` |
| 支持文件 | 不支持           | 可含脚本, 模板, 示例                     |

### SKILL.md 完整 Frontmatter 参考

```yaml
---
name: security-audit              # 显示名 (目录名也可作为命令名)
description: |                    # Claude 决定何时调用的依据
  对代码库进行安全审计. 当用户要求安全检查, 漏洞扫描, 或询问安全风险时自动调用.
when_to_use: |                    # 补充触发条件
  - 用户提交代码变更前
  - 用户明确要求安全审查时
argument-hint: "[target-dir]"     # 自动补全提示
arguments: [target]               # 命名位置参数
disable-model-invocation: true    # 设为 true 则只能手动触发
user-invocable: false             # 设为 false 则只能 Claude 自动调用
allowed-tools: Bash(grep *) Bash(find *) Read Glob
model: claude-opus-4-6            # 本 Skill 使用的模型 (本轮有效)
effort: high                      # 本 Skill 的推理努力等级
context: fork                     # fork: 在隔离子 Agent 中运行
agent: Explore                    # 使用的 Agent 类型
paths: src/**,lib/**              # 仅在处理匹配路径的文件时激活
---

## Security Audit for $target

!`git diff HEAD`

审计以下方面:
1. 注入漏洞 (SQL, Command, XSS)
2. 身份验证与授权缺陷
3. 敏感数据暴露
4. 不安全的依赖项 (运行 `npm audit`)
5. 硬编码凭证

针对每个发现输出: 严重程度 / 位置 / 修复建议
```



**Skills 目录结构:**

```text
~/.claude/skills/security-audit/
├── SKILL.md           # 必须: 主指令文件
├── checklist.md       # 安全检查清单
├── examples/
│   └── findings.md    # 示例审计输出
└── scripts/
    └── audit.sh       # 可执行脚本
```



**动态上下文注入 (`!` 语法):**

```yaml
---
name: pr-review
description: 审查当前分支的 PR
context: fork
agent: Explore
allowed-tools: Bash(gh *)
---

## PR Context
- Diff: !`gh pr diff`
- Comments: !`gh pr view --comments`
- Changed files: !`gh pr diff --name-only`
- CI status: !`gh pr checks`

## 审查要点
1. 逻辑正确性
2. 性能影响
3. 安全风险
4. 测试覆盖
```



**字符串替换变量:**

| 变量                   | 说明                                     |
| :--------------------- | :--------------------------------------- |
| `$ARGUMENTS`           | 调用时传入的完整参数字符串               |
| `$ARGUMENTS[N]`        | 第 N 个参数 (0-based)                    |
| `$N`                   | `$ARGUMENTS[N]` 的简写                   |
| `$name`                | frontmatter `arguments` 中声明的命名参数 |
| `${CLAUDE_SESSION_ID}` | 当前会话 ID                              |
| `${CLAUDE_EFFORT}`     | 当前推理努力等级                         |
| `${CLAUDE_SKILL_DIR}`  | 包含 SKILL.md 的目录路径                 |

------

## 13. Hooks: 生命周期自动化

### Hook 事件类型

| 事件                  | 触发时机                  | 用途                     |
| :-------------------- | :------------------------ | :----------------------- |
| `Setup`               | 会话启动前                | 环境初始化, 依赖检查     |
| `SessionStart`        | 会话开始时                | 加载项目状态, 通知       |
| `PreToolUse`          | 工具执行前                | 拦截危险命令, 注入上下文 |
| `PostToolUse`         | 工具执行后                | 记录日志, 触发 CI        |
| `UserPromptExpansion` | 斜杠命令扩展为提示词前    | 注入上下文, 拦截命令     |
| `Notification`        | Claude 需要通知用户时     | 桌面通知, Slack 消息     |
| `Stop`                | 会话结束时                | 清理, 汇报               |
| `PermissionDenied`    | auto 模式分类器拒绝操作时 | 重试逻辑                 |

### Hook 配置格式 (`.claude/settings.json`)

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "bash /path/to/validate-bash.sh"
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit",
        "hooks": [
          {
            "type": "command",
            "command": "npm run lint --fix 2>/dev/null || true"
          }
        ]
      }
    ],
    "Notification": [
      {
        "matcher": "",
        "hooks": [
          {
            "type": "command",
            "command": "osascript -e 'display notification \"$HOOK_NOTIFICATION_MESSAGE\" with title \"Claude Code\"'"
          }
        ]
      }
    ]
  }
}
```



**PreToolUse Hook 输入 JSON 结构:**

```json
{
  "session_id": "abc123",
  "tool_name": "Bash",
  "tool_input": {
    "command": "rm -rf /tmp/cache",
    "timeout": 30000
  }
}
```



**Hook 返回控制执行的方式:**

```bash
#!/bin/bash
# validate-bash.sh: 拦截危险命令
INPUT=$(cat)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command')
if echo "$COMMAND" | grep -qE 'rm -rf /|sudo rm|dd if=/dev/'; then
  echo '{"decision":"block","reason":"检测到危险命令, 已拦截"}' >&2
  exit 2  # exit 2 = 阻止工具执行
fi
exit 0  # exit 0 = 允许继续
```



------

## 14. 环境变量完整目录

### 14.1 认证与 API 连接

| 变量                              | 说明                                     | 示例值                            |
| :-------------------------------- | :--------------------------------------- | :-------------------------------- |
| `ANTHROPIC_API_KEY`               | API Key (设置后即使已订阅登录也优先使用) | `sk-ant-api03-...`                |
| `ANTHROPIC_AUTH_TOKEN`            | 自定义 Authorization Bearer Token        | `Bearer xxx`                      |
| `ANTHROPIC_BASE_URL`              | 覆盖 API 端点 (代理/网关路由)            | `https://gateway.corp.com/v1`     |
| `ANTHROPIC_CUSTOM_HEADERS`        | 追加自定义请求头 (换行分隔)              | `X-Team-ID: eng\nX-Env: prod`     |
| `ANTHROPIC_BETAS`                 | 追加 anthropic-beta 头 (逗号分隔)        | `interleaved-thinking-2025-05-14` |
| `CLAUDE_CODE_OAUTH_TOKEN`         | OAuth 长效 Token (CLI 自动化首选)        | `oauth_...`                       |
| `CLAUDE_CODE_OAUTH_REFRESH_TOKEN` | OAuth 刷新 Token (配合 SCOPES 使用)      | `refresh_...`                     |
| `CLAUDE_CODE_OAUTH_SCOPES`        | OAuth 作用域 (空格分隔)                  | `user:profile user:inference`     |
| `API_TIMEOUT_MS`                  | API 请求超时 (ms, 默认 600000)           | `1800000`                         |

### 14.2 模型配置

| 变量                                        | 说明                                    | 示例值                       |
| :------------------------------------------ | :-------------------------------------- | :--------------------------- |
| `ANTHROPIC_MODEL`                           | 默认模型名                              | `claude-opus-4-6`            |
| `ANTHROPIC_DEFAULT_OPUS_MODEL`              | 覆盖 Opus 模型 ID                       | `claude-opus-4-6`            |
| `ANTHROPIC_DEFAULT_SONNET_MODEL`            | 覆盖 Sonnet 模型 ID                     | `claude-sonnet-4-6`          |
| `ANTHROPIC_DEFAULT_HAIKU_MODEL`             | 覆盖 Haiku 模型 ID                      | `claude-haiku-4-5-20251001`  |
| `ANTHROPIC_CUSTOM_MODEL_OPTION`             | 在 `/model` 选择器中添加自定义模型条目  | `anthropic/claude-custom-v1` |
| `ANTHROPIC_CUSTOM_MODEL_OPTION_NAME`        | 自定义模型的显示名称                    | `Corp Custom LLM`            |
| `ANTHROPIC_CUSTOM_MODEL_OPTION_DESCRIPTION` | 自定义模型的描述                        | `内部微调版本`               |
| `CLAUDE_CODE_EFFORT_LEVEL`                  | 推理努力等级 (覆盖 /effort 和 settings) | `high`                       |
| `MAX_THINKING_TOKENS`                       | Extended Thinking 的最大 token 数       | `10000`                      |
| `CLAUDE_CODE_DISABLE_THINKING`              | 强制禁用 Extended Thinking              | `1`                          |
| `CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING`     | 禁用 Opus 4.6/Sonnet 4.6 的自适应推理   | `1`                          |
| `CLAUDE_CODE_DISABLE_1M_CONTEXT`            | 禁用 1M 上下文窗口支持                  | `1`                          |
| `CLAUDE_CODE_MAX_OUTPUT_TOKENS`             | 覆盖最大输出 token 数                   | `8192`                       |

### 14.3 AWS Bedrock 配置

| 变量                                    | 说明                     | 示例值                               |
| :-------------------------------------- | :----------------------- | :----------------------------------- |
| `CLAUDE_CODE_USE_BEDROCK`               | 启用 Bedrock 模式        | `1`                                  |
| `ANTHROPIC_BEDROCK_BASE_URL`            | 覆盖 Bedrock 端点        | `https://custom-bedrock.example.com` |
| `ANTHROPIC_BEDROCK_MANTLE_BASE_URL`     | 覆盖 Bedrock Mantle 端点 |                                      |
| `AWS_BEARER_TOKEN_BEDROCK`              | Bedrock API Key 认证     |                                      |
| `ANTHROPIC_SMALL_FAST_MODEL_AWS_REGION` | Haiku 模型的 AWS 区域    | `us-east-1`                          |

### 14.4 Google Vertex AI 配置

| 变量                          | 说明                | 示例值           |
| :---------------------------- | :------------------ | :--------------- |
| `CLAUDE_CODE_USE_VERTEX`      | 启用 Vertex AI 模式 | `1`              |
| `ANTHROPIC_VERTEX_PROJECT_ID` | GCP 项目 ID         | `my-gcp-project` |
| `ANTHROPIC_VERTEX_BASE_URL`   | 覆盖 Vertex AI 端点 |                  |

### 14.5 Microsoft Foundry 配置

| 变量                         | 说明                           | 示例值                                                |
| :--------------------------- | :----------------------------- | :---------------------------------------------------- |
| `ANTHROPIC_FOUNDRY_API_KEY`  | Foundry API Key                |                                                       |
| `ANTHROPIC_FOUNDRY_BASE_URL` | Foundry 资源完整 URL           | `https://my-resource.services.ai.azure.com/anthropic` |
| `ANTHROPIC_FOUNDRY_RESOURCE` | Foundry 资源名 (替代 BASE_URL) | `my-resource`                                         |

### 14.6 上下文与内存管理

| 变量                                           | 说明                                    | 示例值   |
| :--------------------------------------------- | :-------------------------------------- | :------- |
| `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`              | 触发自动压缩的上下文容量百分比 (1-100)  | `80`     |
| `CLAUDE_CODE_AUTO_COMPACT_WINDOW`              | 自动压缩计算用的上下文窗口大小 (tokens) | `500000` |
| `DISABLE_COMPACT`                              | 禁用自动压缩                            | `1`      |
| `CLAUDE_CODE_DISABLE_CLAUDE_MDS`               | 禁止加载所有 CLAUDE.md 文件             | `1`      |
| `CLAUDE_CODE_DISABLE_AUTO_MEMORY`              | 禁用自动内存                            | `1`      |
| `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` | 允许 --add-dir 目录加载内存文件         | `1`      |
| `CLAUDE_CODE_FILE_READ_MAX_OUTPUT_TOKENS`      | 覆盖文件读取 token 上限                 | `50000`  |
| `CLAUDE_CODE_MAX_CONTEXT_TOKENS`               | 覆盖模型假设的上下文窗口大小            | `100000` |
| `SLASH_COMMAND_TOOL_CHAR_BUDGET`               | Skills 列表的固定字符预算               | `16000`  |

### 14.7 Bash 工具控制

| 变量                                       | 说明                                             | 示例值    |
| :----------------------------------------- | :----------------------------------------------- | :-------- |
| `BASH_DEFAULT_TIMEOUT_MS`                  | Bash 命令默认超时 (ms, 默认 120000)              | `60000`   |
| `BASH_MAX_TIMEOUT_MS`                      | Bash 命令最大超时 (ms, 默认 600000)              | `1200000` |
| `BASH_MAX_OUTPUT_LENGTH`                   | Bash 输出最大字符数 (超出则中间截断)             | `50000`   |
| `CLAUDE_CODE_DISABLE_BACKGROUND_TASKS`     | 禁用所有后台任务功能                             | `1`       |
| `CLAUDE_CODE_DISABLE_CRON`                 | 禁用定时任务                                     | `1`       |
| `CLAUDE_BASH_MAINTAIN_PROJECT_WORKING_DIR` | 每次 Bash 命令后恢复原始工作目录                 | `1`       |
| `CLAUDECODE`                               | Claude Code 生成的 shell 中自动设为 1 (用于检测) | `1`       |

### 14.8 TLS/证书与网络

| 变量                                | 说明                         | 示例值                        |
| :---------------------------------- | :--------------------------- | :---------------------------- |
| `CLAUDE_CODE_CERT_STORE`            | CA 证书来源 (bundled/system) | `bundled,system`              |
| `CLAUDE_CODE_CLIENT_CERT`           | 客户端证书路径 (mTLS)        | `/path/to/client.crt`         |
| `CLAUDE_CODE_CLIENT_KEY`            | 客户端私钥路径 (mTLS)        | `/path/to/client.key`         |
| `CLAUDE_CODE_CLIENT_KEY_PASSPHRASE` | 加密私钥的密码               |                               |
| `HTTPS_PROXY`                       | HTTPS 代理                   | `https://proxy.corp.com:8080` |
| `HTTP_PROXY`                        | HTTP 代理                    | `http://proxy.corp.com:8080`  |
| `NO_PROXY`                          | 不走代理的主机列表           | `localhost,127.0.0.1`         |

### 14.9 调试与日志

| 变量                           | 说明                                             | 示例值                  |
| :----------------------------- | :----------------------------------------------- | :---------------------- |
| `CLAUDE_CODE_DEBUG_LOGS_DIR`   | 调试日志文件路径 (需同时启用 --debug)            | `/tmp/claude-debug.log` |
| `CLAUDE_CODE_DEBUG_LOG_LEVEL`  | 调试日志最低级别 (verbose/debug/info/warn/error) | `verbose`               |
| `CLAUDE_CODE_MAX_RETRIES`      | API 请求失败重试次数 (默认 10)                   | `5`                     |
| `CLAUDE_CODE_ENABLE_TELEMETRY` | 启用 OpenTelemetry 数据采集                      | `1`                     |

### 14.10 功能开关

| 变量                                        | 说明                                                         | 示例值 |
| :------------------------------------------ | :----------------------------------------------------------- | :----- |
| `CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS`    | 禁止发送 Anthropic 实验性 beta 头 (第三方网关兼容)           | `1`    |
| `CLAUDE_CODE_DISABLE_FAST_MODE`             | 禁用快速模式                                                 | `1`    |
| `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS`      | 从系统提示词移除内置 git 工作流指令                          | `1`    |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC`  | 等价于同时设置: DISABLE_AUTOUPDATER + DISABLE_FEEDBACK_COMMAND + DISABLE_ERROR_REPORTING + DISABLE_TELEMETRY | `1`    |
| `CLAUDE_CODE_NO_FLICKER`                    | 启用 fullscreen TUI 渲染器 (减少闪烁)                        | `1`    |
| `CLAUDE_CODE_ACCESSIBILITY`                 | 保持原生终端光标可见 (屏幕放大镜兼容)                        | `1`    |
| `CLAUDE_CODE_DISABLE_MOUSE`                 | 禁用 fullscreen 模式中的鼠标跟踪                             | `1`    |
| `CLAUDE_CODE_DISABLE_TERMINAL_TITLE`        | 禁用自动更新终端标题                                         | `1`    |
| `CLAUDE_CODE_DISABLE_FILE_CHECKPOINTING`    | 禁用文件检查点 (/rewind 将无法恢复代码变更)                  | `1`    |
| `CLAUDE_CODE_DISABLE_NONSTREAMING_FALLBACK` | 禁用流式请求失败时的非流式 fallback                          | `1`    |
| `CLAUDE_CODE_DISABLE_LEGACY_MODEL_REMAP`    | 禁止自动将旧版 Opus 映射到新版                               | `1`    |
| `CLAUDE_CODE_SKIP_PROMPT_HISTORY`           | 禁止将提示词保存到历史记录                                   | `1`    |
| `CLAUDE_CODE_NEW_INIT`                      | 使 /init 运行交互式引导流程                                  | `1`    |
| `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS`      | 启用实验性 Agent Teams 功能                                  | `1`    |
| `CLAUDE_CODE_MAX_TOOL_USE_CONCURRENCY`      | 只读工具和子 Agent 的最大并发数 (默认 10)                    | `20`   |
| `CCR_FORCE_BUNDLE`                          | 强制 --remote 上传本地仓库 (即使 GitHub 可访问)              | `1`    |
| `CLAUDE_AUTO_BACKGROUND_TASKS`              | 强制启用长时间 Agent 任务的自动后台化                        | `1`    |
| `CLAUDE_CODE_FORCE_SYNC_OUTPUT`             | 强制启用同步输出 (用于自动检测失败的终端)                    | `1`    |
| `DISABLE_AUTOUPDATER`                       | 禁用自动更新检查                                             | `1`    |
| `DISABLE_ERROR_REPORTING`                   | 禁用错误上报                                                 | `1`    |
| `DISABLE_TELEMETRY`                         | 禁用遥测数据                                                 | `1`    |
| `CLAUDE_CODE_PERFORCE_MODE`                 | 启用 Perforce 感知写保护                                     | `1`    |

------

## 15. 模型配置与 Token 经济学

### 模型别名与当前版本映射

| 别名     | 当前指向模型                | 上下文窗口 | 特性                                         |
| :------- | :-------------------------- | :--------- | :------------------------------------------- |
| `opus`   | `claude-opus-4-6`           | 1M (beta)  | 最强推理, 自适应 Thinking, Extended Thinking |
| `sonnet` | `claude-sonnet-4-6`         | 1M (beta)  | 平衡性能, Extended Thinking                  |
| `haiku`  | `claude-haiku-4-5-20251001` | 200K       | 快速, 低成本, 后台任务首选                   |

### Prompt Caching 触发条件

Prompt Cache 在以下条件下自动触发, **无需手动配置:**

```text
触发条件:
  1. 系统提示词 >= 1024 tokens
  2. 相邻请求中系统提示词前缀完全相同
  3. 使用同一模型

降本效果:
  缓存命中的 input tokens: 缓存写入时 1.25x 成本, 命中时 0.1x 成本
  (即命中后节省约 90% 的输入 token 费用)

破坏缓存的常见原因:
  - 系统提示词中包含机器名, 时间戳等动态内容
  - 使用 --system-prompt 每次传入不同内容
  - 切换模型

修复方案:
  claude -p --exclude-dynamic-system-prompt-sections "query"
```



### Extended Thinking (深度推理) 配置

```bash
# 方式 1: 交互模式中按快捷键 (仅下一轮生效)
# macOS: Option+T  /  Windows/Linux: Alt+T

# 方式 2: 设置推理努力等级
claude --effort xhigh    # 触发较高 Thinking budget
claude --effort max      # 最大 Thinking budget (仅当前会话)

# 方式 3: 在 Skill 中使用 ultrathink 关键词
# 在 SKILL.md 内容中任意位置包含 "ultrathink" 即可触发高强度推理

# 方式 4: 环境变量禁用
export CLAUDE_CODE_DISABLE_THINKING=1
export CLAUDE_CODE_DISABLE_ADAPTIVE_THINKING=1  # 仅禁用自适应部分

# 方式 5: 设置固定 Thinking token 预算
export MAX_THINKING_TOKENS=10000
```



### 费用控制策略

```bash
# 1. Print 模式硬性预算上限
claude -p --max-budget-usd 1.00 "重构整个模块"

# 2. 轮次上限 (防止无限循环)
claude -p --max-turns 10 "query"

# 3. 使用 Sonnet 替代 Opus 处理简单任务
claude --model sonnet -p "格式化这段 JSON"

# 4. Bare 模式 (跳过自动发现, 更快启动, 更少初始 token)
claude --bare -p "query"

# 5. 实时监控
/usage    # 查看当前会话消耗

# 6. 对话压缩 (上下文接近满时)
/compact  # 通常在 80% 时执行
```

------

## 16. Worktree 隔离开发

| 操作                  | 命令                                                | 说明                                    |
| :-------------------- | :-------------------------------------------------- | :-------------------------------------- |
| 在新 worktree 中启动  | `claude -w feature-auth`                            | 自动生成名称                            |
| 指定分支名            | `claude -w payment-refactor`                        | 在 `.claude/worktrees/payment-refactor` |
| 基于 PR 创建 worktree | `claude -w "#1234"`                                 | 从 origin 拉取 PR 1234                  |
| 基于 PR URL 创建      | `claude -w "https://github.com/org/repo/pull/1234"` |                                         |
| 带 tmux 会话          | `claude -w feature-auth --tmux`                     | iTerm2 原生窗格                         |
| 传统 tmux             | `claude -w feature-auth --tmux=classic`             | 标准 tmux                               |

**Worktree 的核心价值:** 每个 worktree 是独立的 git 工作区 (独立文件系统视图, 独立分支), 多个 Agent 可以在**互不干扰的**环境下并行工作, 避免文件冲突.

```bash
# 场景: 同时在两个独立 worktree 中工作
# 终端 1: 开发新功能
claude -w feat/oauth-sso --tmux
# -> 自动在 .claude/worktrees/feat/oauth-sso 创建隔离工作区
# -> 启动独立的 Claude 会话处理 OAuth 集成

# 终端 2: 修复紧急 Bug
claude -w hotfix/auth-bypass --tmux
# -> 完全独立的 git worktree, 不影响功能开发进度
```



------

## 17. 进阶自动化: 管道, Git Hooks 与脚本

### 管道模式速查

```bash
# 基础管道
cat src/auth.ts | claude -p "找出所有安全漏洞"

# 复合管道: 过滤 + 分析
git diff HEAD~1 HEAD -- "*.ts" | claude -p \
  --output-format json \
  "分析这次提交引入的 TypeScript 类型安全问题, 输出 JSON: {issues: [{file, line, severity, description}]}"

# 重定向: 分析文件并保存报告
claude -p \
  --exclude-dynamic-system-prompt-sections \
  --max-budget-usd 2.00 \
  "分析整个项目的架构并生成技术文档" \
  < CLAUDE.md \
  > architecture-report.md

# 实时日志流分析
tail -f /var/log/nginx/error.log | \
  grep -v "^#" | \
  claude -p \
    --input-format stream-json \
    --output-format stream-json \
    "过滤并分类错误: 1xx/2xx/3xx/4xx/5xx, 标记异常模式"
```



### Git Hooks 自动化方案

**pre-commit Hook: 自动代码安全检查**

```bash
# .git/hooks/pre-commit (chmod +x)
#!/bin/bash
set -euo pipefail

# 获取暂存的变更
STAGED_DIFF=$(git diff --cached --unified=3)
if [ -z "$STAGED_DIFF" ]; then
  exit 0
fi

echo "🔍 Running Claude security pre-check..."

# 使用 Claude 检查安全问题
RESULT=$(echo "$STAGED_DIFF" | claude -p \
  --bare \
  --output-format json \
  --max-budget-usd 0.20 \
  --max-turns 1 \
  "检查这段 diff 是否含有: 1)硬编码密钥/Token/密码 2)SQL注入风险 3)未验证的用户输入直接用于系统调用. 输出JSON: {blocked: bool, issues: [{severity: 'CRITICAL'|'HIGH'|'MEDIUM', description: string}]}" \
  2>/dev/null || echo '{"blocked":false,"issues":[]}')

BLOCKED=$(echo "$RESULT" | jq -r '.blocked // false')
ISSUES=$(echo "$RESULT" | jq -r '.issues // []')

if [ "$BLOCKED" = "true" ]; then
  echo "❌ BLOCKED: Claude detected critical security issues:"
  echo "$ISSUES" | jq -r '.[] | "  [\(.severity)] \(.description)"'
  exit 1
fi

HIGH_COUNT=$(echo "$ISSUES" | jq '[.[] | select(.severity == "CRITICAL" or .severity == "HIGH")] | length')
if [ "$HIGH_COUNT" -gt 0 ]; then
  echo "⚠️  WARNING: $HIGH_COUNT high-severity issue(s) found:"
  echo "$ISSUES" | jq -r '.[] | select(.severity == "CRITICAL" or .severity == "HIGH") | "  [\(.severity)] \(.description)"'
  read -r -p "Proceed anyway? [y/N] " confirm
  if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    exit 1
  fi
fi
echo "✅ Security check passed"
```



### 脚本 1: 全自动 Conventional Commits 生成器

```bash
#!/usr/bin/env bash
# auto-commit.sh: 分析暂存变更, 生成符合 Conventional Commits 规范的提交
# 用法: ./auto-commit.sh [--push]

set -euo pipefail

# 检查依赖
command -v claude >/dev/null 2>&1 || { echo "错误: claude CLI 未安装"; exit 1; }
command -v jq >/dev/null 2>&1 || { echo "错误: jq 未安装"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "错误: git 未安装"; exit 1; }

# 检查是否有暂存的变更
if ! git diff --cached --quiet; then
  DIFF=$(git diff --cached --stat && echo "---" && git diff --cached --unified=5)
elif ! git diff --quiet; then
  echo "没有暂存的变更. 自动暂存所有变更..."
  git add -A
  DIFF=$(git diff --cached --stat && echo "---" && git diff --cached --unified=5)
else
  echo "没有任何变更需要提交."
  exit 0
fi

echo "🤖 正在分析变更内容..."

# 调用 Claude 生成 Commit 消息
COMMIT_JSON=$(echo "$DIFF" | claude -p \
  --bare \
  --output-format json \
  --max-budget-usd 0.30 \
  --max-turns 1 \
  --exclude-dynamic-system-prompt-sections \
  "分析这段 git diff, 生成一个符合 Conventional Commits 规范的提交消息. 规范: <type>(<scope>): <description>  [空行]  [body - 可选, 解释 why 而非 what]  [空行]  [footer - 可选, Breaking Changes 或 Closes #issue] type 必须是: feat|fix|docs|style|refactor|test|chore|perf|ci|build|revert scope 是受影响的模块/文件 (可选) description 使用祈使句, 首字母小写, 不加句号, 不超过 72 字符 body 每行不超过 100 字符 如有 Breaking Change 必须在 footer 标注: BREAKING CHANGE: <description> 输出严格 JSON 格式 (不含 markdown 代码块): {  \"subject\": \"完整的第一行 (type(scope): description)\",  \"body\": \"可选的详细说明\",  \"footer\": \"可选的 footer\",  \"confidence\": 0.0-1.0 }" 2>/dev/null)

# 解析结果
SUBJECT=$(echo "$COMMIT_JSON" | jq -r '.subject // empty')
BODY=$(echo "$COMMIT_JSON" | jq -r '.body // empty')
FOOTER=$(echo "$COMMIT_JSON" | jq -r '.footer // empty')
CONFIDENCE=$(echo "$COMMIT_JSON" | jq -r '.confidence // 0')

if [ -z "$SUBJECT" ]; then
  echo "❌ 无法生成提交消息. 请手动提交."
  exit 1
fi

# 构建完整提交消息
COMMIT_MSG="$SUBJECT"
if [ -n "$BODY" ]; then
  COMMIT_MSG="${COMMIT_MSG}\n\n${BODY}"
fi
if [ -n "$FOOTER" ]; then
  COMMIT_MSG="${COMMIT_MSG}\n\n${FOOTER}"
fi

echo ""
echo "📝 生成的提交消息 (置信度: $(echo "$CONFIDENCE * 100" | bc)%):"
echo "─────────────────────────────────────"
echo -e "$COMMIT_MSG"
echo "─────────────────────────────────────"

# 低置信度时提示确认
THRESHOLD="0.8"
if [ "$(echo "$CONFIDENCE < $THRESHOLD" | bc)" = "1" ]; then
  echo "⚠️  置信度较低, 建议检查消息是否准确."
fi

read -r -p "使用此消息提交? [Y/n/e(编辑)] " choice
case "$choice" in
  n|N)
    echo "已取消."
    exit 0
    ;;
  e|E)
    TEMP_FILE=$(mktemp /tmp/commit_msg_XXXXX.txt)
    echo -e "$COMMIT_MSG" > "$TEMP_FILE"
    ${EDITOR:-vim} "$TEMP_FILE"
    COMMIT_MSG=$(cat "$TEMP_FILE")
    rm -f "$TEMP_FILE"
    ;;
  *)
    ;;
esac

# 执行提交
git commit -m "$(echo -e "$COMMIT_MSG")"
echo "✅ 提交成功: $(git log --oneline -1)"

# 可选: 自动推送
if [[ "${1:-}" == "--push" ]]; then
  BRANCH=$(git branch --show-current)
  echo "🚀 推送到远程 origin/$BRANCH..."
  git push origin "$BRANCH" && echo "✅ 推送成功"
fi
```



### 脚本 2: 生产崩溃日志实时智能分析器

```bash
#!/usr/bin/env bash
# crash-analyzer.sh: 实时监控崩溃日志并用 Claude 分析根因
# 用法: ./crash-analyzer.sh <log-file-or-command> [--notify]

set -euo pipefail
command -v claude >/dev/null 2>&1 || { echo "错误: claude CLI 未安装"; exit 1; }

LOG_SOURCE="${1:-/var/log/app/error.log}"
NOTIFY="${2:-}"
COOLDOWN=60      # 相同错误的分析冷却时间 (秒)
BUFFER_SIZE=50   # 每次分析的最大行数

LAST_ANALYSIS=""
LAST_ANALYSIS_TIME=0

# 错误缓冲区
ERROR_BUFFER=()
BUFFER_COUNT=0

analyze_errors() {
  local errors="$1"
  local current_time
  current_time=$(date +%s)

  # 冷却检查
  if [ -n "$LAST_ANALYSIS" ] && \
     [ $((current_time - LAST_ANALYSIS_TIME)) -lt $COOLDOWN ]; then
    return
  fi

  echo ""
  echo "🔬 [$(date '+%Y-%m-%d %H:%M:%S')] 触发 Claude 分析 ($BUFFER_COUNT 行错误)..."

  ANALYSIS=$(echo "$errors" | claude -p \
    --bare \
    --output-format json \
    --max-budget-usd 0.50 \
    --max-turns 1 \
    --exclude-dynamic-system-prompt-sections \
    "你是一位 SRE 专家. 分析以下崩溃/错误日志: $errors 提取关键信息并输出严格 JSON (不含 markdown): {  \"severity\": \"CRITICAL|HIGH|MEDIUM|LOW\",  \"error_type\": \"错误类型\",  \"root_cause\": \"根本原因 (一句话)\",  \"affected_service\": \"受影响的服务/组件\",  \"occurrence_count\": 错误出现次数,  \"is_new_pattern\": true/false,  \"immediate_action\": \"立即需要执行的操作\",  \"investigate_command\": \"建议运行的诊断命令\",  \"long_term_fix\": \"长期修复方案\" }" 2>/dev/null || echo '{"severity":"UNKNOWN","root_cause":"分析失败"}')

  SEVERITY=$(echo "$ANALYSIS" | jq -r '.severity // "UNKNOWN"')
  ROOT_CAUSE=$(echo "$ANALYSIS" | jq -r '.root_cause // "未知"')
  ACTION=$(echo "$ANALYSIS" | jq -r '.immediate_action // "无"')
  CMD=$(echo "$ANALYSIS" | jq -r '.investigate_command // ""')

  # 颜色输出
  case "$SEVERITY" in
    CRITICAL) COLOR="\033[1;31m" ;;
    HIGH)     COLOR="\033[0;31m" ;;
    MEDIUM)   COLOR="\033[0;33m" ;;
    LOW)      COLOR="\033[0;32m" ;;
    *)        COLOR="\033[0m"    ;;
  esac
  RESET="\033[0m"

  echo -e "${COLOR}━━━━━━ [$SEVERITY] 根因分析 ━━━━━━${RESET}"
  echo -e "${COLOR}原因:${RESET} $ROOT_CAUSE"
  echo -e "${COLOR}立即操作:${RESET} $ACTION"
  if [ -n "$CMD" ]; then
    echo -e "${COLOR}诊断命令:${RESET} $CMD"
  fi
  echo ""

  # 桌面通知 (macOS)
  if [[ "$NOTIFY" == "--notify" ]] && command -v osascript >/dev/null 2>&1; then
    if [[ "$SEVERITY" == "CRITICAL" || "$SEVERITY" == "HIGH" ]]; then
      osascript -e "display notification \"[$SEVERITY] $ROOT_CAUSE\" with title \"Crash Analyzer\" sound name \"Basso\""
    fi
  fi

  LAST_ANALYSIS="$ROOT_CAUSE"
  LAST_ANALYSIS_TIME=$current_time
  ERROR_BUFFER=()
  BUFFER_COUNT=0
}

echo "🚀 启动崩溃日志分析器..."
echo "📂 监控源: $LOG_SOURCE"
echo "⏱  冷却时间: ${COOLDOWN}s | 缓冲区: ${BUFFER_SIZE} 行"
echo "─────────────────────────────────────────"

# 启动日志监控
{
  if [ -f "$LOG_SOURCE" ]; then
    tail -F "$LOG_SOURCE"
  else
    eval "$LOG_SOURCE"
  fi
} | grep -E --line-buffered "ERROR|FATAL|panic|CRITICAL|Exception|Traceback|segfault" | \
while IFS= read -r line; do
  echo "$line"
  ERROR_BUFFER+=("$line")
  BUFFER_COUNT=$((BUFFER_COUNT + 1))

  if [ $BUFFER_COUNT -ge $BUFFER_SIZE ]; then
    ERRORS=$(printf '%s\n' "${ERROR_BUFFER[@]}")
    analyze_errors "$ERRORS" &
  fi
done
```



### 脚本 3: 大型项目自动生成依赖拓扑图

```bash
#!/usr/bin/env bash
# dep-topology.sh: 分析项目依赖关系并生成可视化 Mermaid 拓扑图
# 用法: ./dep-topology.sh [project-dir] [--output diagram.md] [--max-depth 3]

set -euo pipefail
command -v claude >/dev/null 2>&1 || { echo "错误: claude CLI 未安装"; exit 1; }

PROJECT_DIR="${1:-.}"
OUTPUT_FILE="dependency-topology.md"
MAX_DEPTH=3
BUDGET="1.00"

# 解析参数
while [[ $# -gt 0 ]]; do
  case "$1" in
    --output) OUTPUT_FILE="$2"; shift 2 ;;
    --max-depth) MAX_DEPTH="$2"; shift 2 ;;
    --budget) BUDGET="$2"; shift 2 ;;
    --) shift; break ;;
    -*) shift ;;
    *) PROJECT_DIR="$1"; shift ;;
  esac
done

cd "$PROJECT_DIR" || { echo "错误: 目录不存在: $PROJECT_DIR"; exit 1; }

echo "🔍 收集项目结构信息..."

# 收集项目元数据
PACKAGE_INFO=""
if [ -f "package.json" ]; then
  PACKAGE_INFO="=== package.json ===\n$(cat package.json | jq '{name,version,dependencies,devDependencies}')"
fi
if [ -f "pyproject.toml" ] || [ -f "requirements.txt" ]; then
  PACKAGE_INFO="$PACKAGE_INFO\n=== Python Dependencies ===\n$(cat requirements*.txt 2>/dev/null || cat pyproject.toml 2>/dev/null)"
fi
if [ -f "go.mod" ]; then
  PACKAGE_INFO="$PACKAGE_INFO\n=== go.mod ===\n$(cat go.mod)"
fi

# 收集关键源文件结构
SRC_STRUCTURE=$(find . \
  -not -path "*/node_modules/*" \
  -not -path "*/.git/*" \
  -not -path "*/dist/*" \
  -not -path "*/build/*" \
  -not -path "*/__pycache__/*" \
  -name "*.ts" -o -name "*.js" -o -name "*.py" -o -name "*.go" -o -name "*.rs" \
  2>/dev/null | \
  head -100 | \
  sort)

# 收集主要模块的 import 关系
IMPORT_SAMPLE=""
while IFS= read -r file; do
  if [ -f "$file" ]; then
    IMPORTS=$(grep -E "^(import|from|require|use)" "$file" 2>/dev/null | head -10)
    if [ -n "$IMPORTS" ]; then
      IMPORT_SAMPLE="$IMPORT_SAMPLE\n--- $file ---\n$IMPORTS"
    fi
  fi
done <<< "$(echo "$SRC_STRUCTURE" | head -20)"

echo "🤖 正在生成依赖拓扑图..."

CONTEXT="项目目录: $PROJECT_DIR 最大分析深度: $MAX_DEPTH 层 $PACKAGE_INFO === 文件结构 (前100个源文件) === $SRC_STRUCTURE === Import 关系样本 === $IMPORT_SAMPLE"

DIAGRAM=$(echo "$CONTEXT" | claude -p \
  --bare \
  --max-budget-usd "$BUDGET" \
  --max-turns 3 \
  --exclude-dynamic-system-prompt-sections \
  "你是系统架构师. 基于提供的项目信息, 分析依赖关系并生成: 1. 一个 Mermaid graph TD 格式的依赖拓扑图 (深度不超过 $MAX_DEPTH 层) 2. 关键依赖的简要说明 3. 发现的循环依赖或潜在问题 要求: - Mermaid 图使用清晰的节点命名 - 区分: 外部依赖 (方形), 内部模块 (圆形), 服务 (菱形) - 高亮核心模块 - 不超过 30 个节点以保持可读性 输出格式: ## 依赖拓扑图 \`\`\`mermaid graph TD ... \`\`\` ## 架构说明 ... ## 发现的问题 ...")

# 生成最终报告
{
  echo "# 项目依赖拓扑分析报告"
  echo ""
  echo "> 生成时间: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "> 项目目录: $PROJECT_DIR"
  echo "> 分析深度: $MAX_DEPTH 层"
  echo ""
  echo "$DIAGRAM"
} > "$OUTPUT_FILE"

echo "✅ 拓扑图已生成: $OUTPUT_FILE"
echo "   文件大小: $(wc -c < "$OUTPUT_FILE") bytes"
echo ""
echo "📊 预览 (前 30 行):"
head -30 "$OUTPUT_FILE"
```

---

## 18. 配置文件深度解析: 全平台路径文件作用与目录结构

Claude Code 的配置体系分为三个层级: 用户级 (全局), 项目级 (共享), 和本地级 (个人覆盖). 本章详细说明每个配置文件/目录的作用, 支持的平台路径, 以及加载优先级. 无论你使用 Linux, macOS 还是 Windows, 以下路径映射均适用.

### 18.1 配置根目录与跨平台路径

| 层级             | Linux / macOS                                | Windows                                      | 说明                                           |
| ---------------- | -------------------------------------------- | -------------------------------------------- | ---------------------------------------------- |
| 用户级配置根目录 | `~/.claude/`                                 | `%USERPROFILE%\.claude\`                     | 存放所有用户级配置, 插件, 技能, MCP 服务器定义 |
| 项目级配置目录   | `<project-root>/.claude/`                    | `<project-root>\.claude\`                    | 项目专属配置, 通常提交到 Git                   |
| 本地个人配置     | `<project-root>/.claude/settings.local.json` | `<project-root>\.claude\settings.local.json` | 不提交 Git, 覆盖项目级配置                     |
| 全局缓存/状态    | `~/.claude/state/`                           | `%USERPROFILE%\.claude\state\`               | 会话记录, 检查点, 日志                         |
| 插件安装目录     | `~/.claude/plugins/`                         | `%USERPROFILE%\.claude\plugins\`             | 通过 `claude plugin install` 下载的插件        |
| 技能目录         | `~/.claude/skills/`                          | `%USERPROFILE%\.claude\skills\`              | 用户自定义 Skills (SKILL.md)                   |
| MCP 配置         | `~/.claude/mcp.json`                         | `%USERPROFILE%\.claude\mcp.json`             | 全局 MCP 服务器定义                            |
| 用户设置         | `~/.claude/settings.json`                    | `%USERPROFILE%\.claude\settings.json`        | 用户级 settings                                |

> **Windows 环境变量:** `%USERPROFILE%` 通常为 `C:\Users\YourUsername`. 如果你在 WSL 中使用 Claude Code, 路径遵循 Linux 规则 (`~/.claude/`). 在原生 Windows 终端 (PowerShell, Cmd) 中, Claude Code 会自动识别 `%USERPROFILE%\.claude\` 作为用户配置目录.

### 18.2 文件与目录完整清单

#### 18.2.1 用户级配置文件 (`~/.claude/` 或 `%USERPROFILE%\.claude\`)

| 文件/目录          | 作用                                                         | 示例内容                                              |
| ------------------ | ------------------------------------------------------------ | ----------------------------------------------------- |
| `settings.json`    | 用户级全局设置 (模型, 权限, 环境变量, hooks)                 | 见 [11.2 节](#112-settingsjson-配置层级)              |
| `mcp.json`         | 用户级 MCP 服务器定义, 所有项目共享                          | 见 [10 节](#10-mcp-服务器配置)                        |
| `credentials.json` | 存储 OAuth 令牌和认证信息 (自动生成, 勿手动编辑)             | `{"oauth_token": "...", "account": "me@example.com"}` |
| `claude.json`      | CLI 内部状态文件 (会话索引, 最近项目列表)                    | 不应手动修改                                          |
| `state/`           | 会话持久化目录: 每个会话的完整对话历史, 检查点, 文件快照     | 按 session ID 命名的子目录                            |
| `plugins/`         | 已安装插件的存储位置, 每个插件一个子目录                     | `plugins/code-review@claude-plugins-official/`        |
| `skills/`          | 用户自定义 Skills, 每个 skill 一个子目录 (必须包含 SKILL.md) | `skills/security-audit/SKILL.md`                      |
| `hooks/`           | 用户级 Hook 脚本 (如果 settings.json 中引用)                 | `hooks/pre-commit-check.sh`                           |
| `rules/`           | 用户级 CLAUDE.md 规则片段 (按字母顺序加载)                   | `rules/global-style.md`                               |
| `CLAUDE.md`        | 用户级全局记忆, 注入每个会话的系统提示词                     | 见 [11.1 节](#111-claudemd-语法与结构)                |
| `worktrees/`       | `claude -w` 创建的 git worktree 存放位置                     | `worktrees/feature-auth/`                             |

#### 18.2.2 项目级配置文件 (`.claude/` 目录)

| 文件/目录             | 作用                                 | 是否提交 Git             | 优先级 (高于用户级) |
| --------------------- | ------------------------------------ | ------------------------ | ------------------- |
| `settings.json`       | 项目共享配置 (团队统一)              | 是                       | 是                  |
| `settings.local.json` | 个人覆盖配置 (API Key, 本地路径)     | **否** (加入 .gitignore) | 最高 (项目级)       |
| `mcp.json`            | 项目专属 MCP 服务器                  | 可选                     | 覆盖用户级          |
| `CLAUDE.md`           | 项目级记忆, 注入会话                 | 是                       | 覆盖用户级          |
| `rules/*.md`          | 规则片段, 按文件名排序加载           | 是                       | 合并到项目记忆      |
| `skills/`             | 项目专属 Skills (共享给团队)         | 是                       | 合并用户级 Skills   |
| `hooks/`              | 项目级 Hook 脚本                     | 可选                     | 覆盖同名用户级 Hook |
| `worktrees/`          | 该项目下 `claude -w` 创建的 worktree | 否 (临时)                | -                   |

#### 18.2.3 其他重要文件

| 路径                                                     | 作用                                                  |
| -------------------------------------------------------- | ----------------------------------------------------- |
| `~/.npm-global/bin/claude` (Linux/macOS) 或 npm 全局目录 | Claude Code 二进制入口                                |
| `~/.claude/debug.log`                                    | 当设置 `--debug-file` 时的默认日志位置                |
| `~/.claude/daemon.pid`                                   | 后台 supervisor 进程 ID                               |
| `CLAUDE.local.md` (项目根目录)                           | 本地个人记忆, 优先级高于项目 `CLAUDE.md` (不提交 Git) |

### 18.3 配置文件详解

#### 18.3.1 `settings.json` 完整字段说明

```json
{
  // 模型与推理
  "model": "claude-opus-4-6",            // 默认模型: opus|sonnet|haiku
  "effortLevel": "high",                // low|medium|high|xhigh|max
  "viewMode": "verbose",                // verbose|compact

  // 权限模式
  "defaultMode": "auto",                // default|acceptEdits|plan|auto|dontAsk|bypassPermissions

  // 文件与目录权限
  "permissions": {
    "allow": ["Bash(git *)", "Read", "Glob", "Grep"],
    "deny": ["Bash(rm -rf *)", "Read(.env)", "Read(*.pem)"],
    "additionalDirectories": ["../shared", "../libs"]
  },

  // 环境变量注入 (会话级)
  "env": {
    "BASH_DEFAULT_TIMEOUT_MS": "120000",
    "CLAUDE_CODE_DISABLE_EXPERIMENTAL_BETAS": "1"
  },

  // MCP 服务器 (也可单独放在 mcp.json)
  "mcpServers": {
    "github": { "command": "npx", "args": ["-y", "@modelcontextprotocol/server-github"] }
  },

  // Hooks 生命周期
  "hooks": { /* ... */ },

  // 其他开关
  "includeGitInstructions": true,       // 注入 git 工作流提示
  "autoConnectIde": true,              // 自动连接 IDE (VSCode, IntelliJ)
  "respectGitignore": true             // 遵守 .gitignore 规则
}
```



#### 18.3.2 `mcp.json` 结构

```json
{
  "mcpServers": {
    "server-name": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-xxx"],
      "env": { "API_KEY": "${ENV_VAR}" },   // 支持 ${VAR} 替换
      "disabled": false,                    // 是否禁用
      "alwaysApprove": []                   // 自动批准的工具列表
    }
  }
}
```



#### 18.3.3 `CLAUDE.md` 语法要点

- **Markdown 格式**, 支持章节, 列表, 代码块.
- **路径感知:** `### [paths: src/**]` 仅当处理匹配文件时加载.
- **动态命令:** 使用 `!` 执行 shell 命令并将输出注入上下文, 例如 `!`git branch``.
- **变量替换:** 支持 `${VAR}` 引用环境变量.

#### 18.3.4 Skills 目录结构 (`.claude/skills/<skill-name>/`)

```text
<skill-name>/
├── SKILL.md            # 必须: frontmatter + 指令
├── scripts/            # 可选: 可执行脚本 (bash, python, etc.)
├── templates/          # 可选: 代码模板
└── examples/           # 可选: 示例输出
```



SKILL.md 的 frontmatter 支持以下字段 (完整列表见 12 节):

```yaml
name, description, when_to_use, argument-hint, arguments, 
disable-model-invocation, user-invocable, allowed-tools, 
model, effort, context, agent, paths
```



#### 18.3.5 Hooks 脚本存放

- **用户级:** `~/.claude/hooks/` 或通过 settings.json 中 `command` 使用绝对路径.
- **项目级:** `.claude/hooks/` 相对路径.
- 脚本需设置可执行权限 (Linux/macOS: `chmod +x`; Windows: `.bat` 或 `.ps1` 需配置).
- 输入通过 stdin 传递 JSON, 输出 JSON 到 stdout/stderr.

### 18.4 配置优先级与合并规则

```text
优先级从高到低 (后者覆盖前者):

1. CLI flags (--model, --permission-mode, --settings ...)
2. .claude/settings.local.json (项目级个人)
3. .claude/settings.json (项目级团队)
4. ~/.claude/settings.json (用户级)
5. 企业托管策略 (managed policies)

合并行为:
- 对象递归合并 (如 permissions.allow 合并数组)
- 数组默认不合并, 后者替换前者 (可通过 CLI --allowedTools 追加)
- MCP 服务器: 项目级 mcp.json 与用户级合并, 同名服务器项目级优先
- Skills: 项目级 skills/ 与用户级 ~/.claude/skills/ 合并, 同名技能项目级优先
```



### 18.5 常见配置操作示例

#### 18.5.1 查看当前生效配置

```bash
# 查看合并后的完整配置 (含来源)
claude config list

# 查看特定配置项
claude config model
```



#### 18.5.2 创建项目级配置 (提交 Git)

```bash
cd /path/to/your/project
mkdir -p .claude
cat > .claude/settings.json << 'EOF'
{
  "model": "claude-sonnet-4-6",
  "defaultMode": "auto",
  "permissions": {
    "allow": ["Read", "Glob", "Grep", "Bash(npm test)"],
    "deny": ["Bash(rm -rf)"]
  }
}
EOF
# 将 .claude/settings.json 加入 Git
git add .claude/settings.json
```



#### 18.5.3 本地覆盖 (不提交 Git)

```bash
cat > .claude/settings.local.json << 'EOF'
{
  "model": "claude-opus-4-6",          # 覆盖团队配置, 临时使用更强模型
  "env": {
    "ANTHROPIC_API_KEY": "sk-ant-..."  # 个人 API Key
  }
}
EOF
echo ".claude/settings.local.json" >> .gitignore
```



#### 18.5.4 配置 MCP 服务器 (全局)

```bash
claude mcp add filesystem --command npx --args -y,@modelcontextprotocol/server-filesystem,/home/user/projects
# 该命令会修改 ~/.claude/mcp.json
```



#### 18.5.5 重置所有配置 (清除用户级)

```bash
# 备份现有配置
mv ~/.claude ~/.claude.backup
# 重新运行 claude, 会自动生成默认配置
claude
```



### 18.6 Windows 特别注意事项

- **路径分隔符:** 在 `settings.json` 和 `mcp.json` 中使用 `/` 或 `\\` 均可, 但推荐使用 `/` 以保证跨平台兼容.
- **环境变量引用:** 使用 `%VAR%` 语法在 JSON 中无效, 请使用 `${VAR}` (Claude Code 会自动展开). 例如 `"command": "%USERPROFILE%\\tools\\server.exe"` 应写为 `"command": "${USERPROFILE}/tools/server.exe"`.
- **可执行文件:** Hook 脚本可以是 `.bat` 或 `.ps1`, 需要在 `command` 中指定解释器, 例如 `"command": "powershell.exe -File script.ps1"`.
- **npm 全局包路径:** 确保 `claude` 命令在 PATH 中. 通常 npm 会将全局包安装在 `%APPDATA%\npm` (Windows) 或 `%USERPROFILE%\AppData\Roaming\npm`.
- **WSL 用户:** 若在 WSL 中使用, 所有路径遵循 Linux 规则 (`~/.claude/`), 且可以访问 Windows 文件系统 (`/mnt/c/`).

### 18.7 配置文件故障排查

| 问题                         | 检查步骤                                                     |
| :--------------------------- | :----------------------------------------------------------- |
| 修改 `settings.json` 不生效  | 确认文件语法合法 (JSON), 运行 `claude config list` 查看实际值 |
| 找不到 Skills                | 确认 `SKILL.md` 在 `skills/<name>/` 目录下, 且 frontmatter 格式正确 |
| MCP 服务器未加载             | 运行 `claude mcp list` 查看状态; 检查 `mcp.json` 中 `command` 和 `args` 是否正确 |
| Windows 下 Hook 脚本无法执行 | 使用绝对路径调用 `cmd.exe /c script.bat` 或 `powershell.exe -File script.ps1` |
| 配置被企业策略覆盖           | 联系管理员查看托管策略; 运行 `claude config list --verbose` 查看每个配置的来源 |

> **总结:** 理解配置文件层级和合并规则是高效使用 Claude Code 的基础. 善用 `settings.local.json` 实现个人定制, 使用项目级 `.claude/` 统一团队规范. Windows 用户注意路径和环境变量的跨平台写法, 即可与 Linux/macOS 享受一致的体验.

------

## 附录 A: 配置优先级全局总览

```text
模型选择优先级 (从高到低):
  交互会话中的 /model 命令
  -> 启动时的 --model flag
  -> ANTHROPIC_MODEL 环境变量
  -> settings.json 中的 model 字段

推理努力等级优先级:
  CLAUDE_CODE_EFFORT_LEVEL 环境变量 (最高, 覆盖一切)
  -> --effort flag (启动时)
  -> /effort 命令 (交互中)
  -> settings.json 的 effortLevel 字段

权限决策优先级:
  --dangerously-skip-permissions (跳过所有)
  -> --disallowedTools (拒绝规则)
  -> --allowedTools (允许规则)
  -> .claude/settings.json permissions
  -> defaultMode 设置
  -> 逐次询问 (default 模式)

settings.json 文件优先级:
  --settings flag / inline JSON
  -> .claude/settings.local.json (本地个人, 不提交)
  -> .claude/settings.json (项目共享)
  -> ~/.claude/settings.json (用户全局)
  -> 企业 managed settings (管理员下发)
```



## 附录 B: 生产环境检查清单

```bash
# 部署前验证
claude auth status --text                    # 确认认证方式
echo "API Key: ${ANTHROPIC_API_KEY:-[未设置]}"  # 确认是否意外设置了 API Key
claude daemon status                          # 确认 supervisor 正常运行
claude -v                                     # 记录版本号

# 高额账单防范
# 1. 所有 -p 模式调用都加 --max-budget-usd
# 2. 批量任务加 --max-turns 限制
# 3. 使用 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 在 CI 中关闭遥测
# 4. CI 环境使用 claude --bare -p 减少启动开销
# 5. 多用户脚本加 --exclude-dynamic-system-prompt-sections 提升缓存命中

# 敏感信息保护
# 1. .env, *.pem, *.key 加入 permissions.deny
# 2. 在 CLAUDE.md 中明确声明不得读取的文件类型
# 3. 使用 .claude/settings.local.json 存储个人 API Key (加入 .gitignore)
# 4. CI 环境使用 CLAUDE_CODE_OAUTH_TOKEN 而非 ANTHROPIC_API_KEY
```



## 附录 C: 在线帮助

> **官方文档:** https://code.claude.com/docs/en/
> **CLI 参考:** https://code.claude.com/docs/en/cli-reference
> **命令参考:** https://code.claude.com/docs/en/commands
> **环境变量:** https://code.claude.com/docs/en/env-vars