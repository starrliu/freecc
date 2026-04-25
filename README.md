# freecc

> Free Claude — 自由执行任务的 Claude Code，无需逐条确认权限

<p align="center">
  <img src="assets/image.png" alt="freecc" width="250">
</p>

## 为什么需要 freecc？

Claude Code 很强大，但默认的权限确认机制会打断工作流。每次执行 bash 命令、编辑文件都需要手动确认，这在需要 Claude 自主完成大量工作时非常不便。

**freecc 解决这个问题：**

- **一条命令启动** — 选择 profile，开始工作，无需逐条确认
- **安全边界明确** — 预配置的安全规则防止危险操作
- **场景驱动** — solo 模式给个人项目，collab 模式给团队项目
- **Git 作为安全网** — 允许 Claude 自由修改，因为随时可以回滚

## 前置要求

- [Claude Code](https://claude.ai/code) 已安装并可用
- Git 已安装
- Bash 或 Zsh shell

## 安装

```bash
git clone https://github.com/<username>/freecc.git
cd freecc
./install.sh
```

安装脚本会：
1. 复制 `freecc` 到 `~/.local/bin/`
2. 安装配置文件到 `~/.claude/`
3. 设置 shell 自动补全（Bash/Zsh）
4. 确保 `~/.local/bin` 在 PATH 中

## 快速开始

```bash
# 个人项目 — 全自动，包括 push
freecc solo

# 合作项目 — 全自动，禁止 push，使用 worktree 隔离
freecc collab

# 带 prompt
freecc solo -p "重构 utils 模块"
freecc collab -p "实现用户认证"

# 指定 worktree 名称
freecc collab --name feat-auth -- -p "实现认证功能"

# 管理 worktrees
freecc list              # 列出所有
freecc resume feat-auth  # 恢复工作
freecc clean feat-auth   # 清理
```

## Profile

| Profile | 场景 | Push | 工作区域 |
|---------|------|------|---------|
| **solo** | 个人项目 | ✅ 允许 | 当前目录（可选 worktree） |
| **collab** | 合作项目 | ❌ 禁止 | worktree（默认） |

### Solo 模式

适用于个人项目，你是唯一的开发者。Claude 可以自由修改代码、提交、推送。

```bash
freecc solo                      # 在当前目录工作
freecc solo -p "写单元测试"       # 带 prompt
freecc solo --worktree           # 可选：使用 worktree 隔离
freecc solo -c                   # 继续上次对话
```

### Collab 模式

适用于团队项目，需要保护共享分支。Claude 在隔离的 worktree 中工作，禁止 push，完成后由你审查代码再推送。

```bash
freecc collab                          # 自动创建 worktree
freecc collab --name feat-login        # 指定名称
freecc collab --base develop           # 基于 develop 分支
freecc collab --branch                 # 只创建分支，不用 worktree
```

**Collab 工作流：**

```
1. freecc collab --name feat-x         # 创建隔离环境
2. Claude 在 worktree 中工作...
3. cd .freecc/worktrees/feat-x         # 进入查看
4. git diff main                       # 审查变更
5. git push origin freecc/feat-x       # 满意后推送
6. 创建 PR，合并
7. freecc clean feat-x                 # 清理
```

## 安全规则

两个 profile 共享以下安全限制：

### 禁止的操作

| 类别 | 规则 |
|------|------|
| **Git 版本控制** | 禁止删除 `.git`（文件或目录） |
| **破坏性删除** | `rm -rf .` / `rm -rf *` |
| **Git 危险命令** | `git reset --hard` / `git clean -fd` / `git checkout -- .` |
| **强制推送** | `git push --force` / `git push --delete` |
| **历史重写** | `git filter-branch` |
| **远程修改** | `git remote add` / `git remote set-url` |
| **敏感文件** | 禁止修改 `.env*` / `*.pem` / `*.key` |
| **凭证目录** | 禁止读取 `~/.ssh` / `~/.aws` / `~/.gnupg` |
| **Docker 危险操作** | `--privileged` / `-v /:/host` / docker.sock |

### Sandbox

启用 Sandbox 模式，限制 Claude 只能：
- 读取当前工作目录
- 写入当前工作目录
- 禁止访问 `~/` 下的 dotfiles

### Solo vs Collab 的区别

| 规则 | Solo | Collab |
|------|------|--------|
| `git push` | ✅ 允许 | ❌ 禁止 |
| `git push --force` | ❌ 禁止 | ❌ 禁止 |

## Worktree 管理

Collab 模式默认使用 Git worktree 实现工作隔离：

```
my-project/
├── .git/
├── .freecc/
│   └── worktrees/
│       ├── feat-auth/       # worktree 1
│       └── fix-bug/         # worktree 2
├── src/
└── ...
```

### 命名规则

| 场景 | Worktree 目录 | 分支名 |
|------|--------------|--------|
| `freecc collab` | `.freecc/worktrees/<MMDD-HHMM>` | `freecc/<MMDD-HHMM>` |
| `freecc collab --name feat` | `.freecc/worktrees/feat` | `freecc/feat` |

### 管理命令

```bash
# 列出所有 worktree
freecc list

# 恢复工作
freecc resume feat-auth

# 清理单个
freecc clean feat-auth

# 清理全部
freecc clean --all
```

## 命令参考

```bash
freecc <command> [options] [--] [claude args...]

Commands:
  solo              Solo 模式（允许 push）
  collab            Collab 模式（禁止 push，默认 worktree）
  list              列出 worktrees
  clean [name]      清理 worktree
  resume <name>     恢复 worktree 工作
  uninstall         卸载

Options:
  --worktree        使用 worktree 隔离
  --branch          只用 branch，不创建 worktree
  --name <name>     指定名称
  --base <branch>   基于哪个分支
```

### 透传 Claude 参数

使用 `--` 分隔 freecc 参数和 claude 参数：

```bash
# 所有 claude 原生参数都支持
freecc solo -p "重构代码"
freecc solo --model opus "写测试"
freecc collab --name feat -- -p "实现功能" --model sonnet
```

## 工作原理

freecc 是 Claude Code 的轻量包装器：

1. **选择 Profile** — `freecc solo` 或 `freecc collab`
2. **加载配置** — 注入对应的 `~/.claude/freecc-{solo,collab}.json`
3. **设置工作区** — Collab 模式自动创建 worktree
4. **启动 Claude** — `claude --settings <config> [args...]`

配置文件使用 Claude Code 的 `permissions.deny` 和 `sandbox` 功能，无需修改 Claude Code 本身。

### 深度防护：PreToolUse Hooks

Claude 是一个强大的 AI，它会尝试各种方式完成你的请求。我们发现 Claude Code 的 `permissions.deny` 规则使用简单的通配符匹配，**很容易被绕过**。

例如，当我们配置 `Bash(git push *)` 来禁止 push 时，Claude 可以轻松绕过：

```bash
# 这些命令都能绕过 "Bash(git push *)" 规则：
/usr/bin/git push origin main     # 使用绝对路径
command git push                   # 使用 shell builtin
git -C /path/to/repo push         # 使用 -C 参数指定目录
env git push origin main          # 使用 env 命令
```

为了解决这个问题，freecc 使用 **PreToolUse Hooks** 作为第二道防线：

```
用户请求 → Claude 生成 Bash 命令
                ↓
        ┌─────────────────────┐
        │   PreToolUse Hook   │  ← 正则表达式检测所有变体
        │   freecc-*-guard.sh │
        └─────────────────────┘
                ↓
          检测到危险命令？
           ↓是        ↓否
         拦截       继续执行
```

Hook 使用正则表达式匹配，可以捕获各种绕过尝试：

```bash
# 以下所有形式都会被 Hook 拦截：
git push origin main
/usr/bin/git push origin main
command git push
git -C /repo push origin main
git status && git push           # 复合命令
$GIT push                        # 变量替换
```

这样即使 Claude 很"聪明"地尝试绕过规则，也会被 Hook 拦截。

## 卸载

```bash
freecc uninstall
```

会移除：
- `~/.local/bin/freecc`
- `~/.claude/freecc-solo.json`
- `~/.claude/freecc-collab.json`
- `~/.claude/freecc-hooks/`
- Shell 自动补全文件

**注意**：`.bashrc`/`.zshrc` 中的 PATH 配置需手动清理。
