# freecc 设计文档

> Free Claude CLI — 一条命令启动安全的、无需 permission 确认的 Claude Code

## 1. 概述

### 项目名称

- **全名**: A Free Claude
- **CLI 名称**: `freecc`

### 核心理念

一条命令启动安全的、无需 permission 确认的 Claude Code。通过预定义的 profile 和 sandbox 配置，实现：
- 场景驱动的权限分配
- 自动执行，无需手动确认
- 安全边界明确，防止误操作

### 两个 Profile

| Profile | 场景 | 权限 | 工作区域 |
|---------|------|------|---------|
| **solo** | 个人项目 | 全自动，包括 push | 当前目录 |
| **collab** | 合作项目 | 全自动，禁止 push | 自动创建的 worktree/branch |

---

## 2. 安全模型

两个 profile 共享的安全规则：

| 保护层 | 对象 | 策略 |
|-------|------|------|
| Sandbox | 工作区外 | 禁止写 |
| Dotfiles | `~/.*` | 禁止读写 |
| `.git` | 版本控制（文件或目录） | 禁止删除 |
| 敏感文件 | `.env*`, `*.pem`, `*.key` | 只读 |
| 危险 Shell 命令 | `rm -rf .`, `rm -rf *` | 拦截 |
| 危险 Git 命令 | `reset --hard`, `clean -fd`, `checkout -- .`, `branch -D` | 拦截 |
| `git push --force` | 强制推送 | 禁止 |
| `git filter-branch` | 历史重写 | 禁止 |

### solo 与 collab 的区别

| 规则 | solo | collab |
|------|------|--------|
| `git push --force` | 禁止 | 禁止 |
| `git push` | 允许 | 禁止 |

### 接受的风险（不保护）

- 环境变量泄露
- 反向 shell
- Docker 逃逸
- `/tmp/` 写入
- 依赖链攻击（postinstall 等）

---

## 3. 命令行接口

### 设计原则

**freecc = profile 选择 + claude 原生命令**

所有 Claude Code 参数直接透传，freecc 只负责：
1. 选择 profile（注入配置）
2. 处理 worktree/branch（collab 模式）

### 命令格式

```bash
freecc <profile> [freecc选项] [--] [claude原生参数...]
```

`--` 用于分隔 freecc 参数和 claude 参数。如果没有 freecc 特有参数，可以省略 `--`。

### 核心命令

```bash
# Solo 模式 — 当前目录，全自动
freecc solo                           # 交互式
freecc solo -p "重构这个模块"          # 带 prompt
freecc solo --model opus "写测试"      # 透传 claude 参数
freecc solo -c                         # 继续上次对话

# Collab 模式 — 自动创建隔离环境
freecc collab                          # 交互式，自动创建 worktree
freecc collab -p "实现用户认证"         # 带 prompt
freecc collab --name feat -- -p "xxx"  # 指定 worktree 名称
freecc collab --branch -- -p "xxx"     # 用 branch 而不是 worktree
freecc collab --base develop -- "xxx"  # 基于 develop 分支
```

### freecc 特有选项（仅 collab 模式）

| 选项 | 说明 | 默认值 |
|------|------|--------|
| `--worktree` | 使用 worktree 隔离 | 默认 |
| `--branch` | 只创建 branch，不用 worktree | |
| `--name <name>` | 指定 worktree/branch 名称 | 自动生成（时间戳） |
| `--base <branch>` | 基于哪个分支 | 当前分支 |

### 管理命令

```bash
freecc list                   # 列出 freecc 创建的 worktree
freecc clean [name]           # 清理指定 worktree
freecc clean --all            # 清理所有 worktree
freecc resume <name>          # 进入已有 worktree 继续工作
freecc uninstall              # 卸载 freecc
```

---

## 4. 配置文件

### 文件结构

```
~/.claude/
├── settings.json            ← 用户原有配置（不动）
├── freecc-solo.json         ← solo profile
└── freecc-collab.json       ← collab profile
```

### freecc-solo.json

```json
{
  "permissions": {
    "deny": [
      "Bash(rm -rf .)",
      "Bash(rm -rf *)",
      "Bash(rm *.git*)",
      "Bash(rm -rf *.git*)",
      "Bash(git reset --hard*)",
      "Bash(git checkout -- .)",
      "Bash(git clean -fd*)",
      "Bash(git branch -D *)",
      "Bash(git push --force*)",
      "Bash(git push * --force*)",
      "Bash(git filter-branch*)",
      "Edit(.env)",
      "Edit(.env.*)",
      "Edit(*.pem)",
      "Edit(*.key)",
      "Read(//*/.ssh/**)",
      "Read(//*/.aws/**)",
      "Read(//*/.gnupg/**)"
    ]
  },
  "sandbox": {
    "enabled": true,
    "autoAllowBashIfSandboxed": true,
    "filesystem": {
      "denyRead": ["~/"],
      "allowRead": ["."]
    }
  }
}
```

### freecc-collab.json

与 solo 相同，但额外禁止 `git push`。完整配置：

```json
{
  "permissions": {
    "deny": [
      "Bash(rm -rf .)",
      "Bash(rm -rf *)",
      "Bash(rm *.git*)",
      "Bash(rm -rf *.git*)",
      "Bash(git reset --hard*)",
      "Bash(git checkout -- .)",
      "Bash(git clean -fd*)",
      "Bash(git branch -D *)",
      "Bash(git push *)",
      "Bash(git filter-branch*)",
      "Edit(.env)",
      "Edit(.env.*)",
      "Edit(*.pem)",
      "Edit(*.key)",
      "Read(//*/.ssh/**)",
      "Read(//*/.aws/**)",
      "Read(//*/.gnupg/**)"
    ]
  },
  "sandbox": {
    "enabled": true,
    "autoAllowBashIfSandboxed": true,
    "filesystem": {
      "denyRead": ["~/"],
      "allowRead": ["."]
    }
  }
}
```

**与 solo 的区别**：`Bash(git push *)` 在 collab 中被禁止，`Bash(git push --force*)` 和 `Bash(git push * --force*)` 在 solo 中已禁止所以 collab 中省略。

---

## 5. Worktree 管理

### 目录结构

```
my-project/
├── .git/
├── .gitignore               ← 自动添加 .freecc/
├── .freecc/
│   └── worktrees/
│       ├── feat-auth/       ← worktree 1
│       └── fix-bug/         ← worktree 2
├── src/
└── ...
```

### 命名规则

| 场景 | worktree 目录 | 分支名 |
|------|--------------|--------|
| `freecc collab` | `.freecc/worktrees/<auto>` | `freecc/<auto>` |
| `freecc collab --name feat` | `.freecc/worktrees/feat` | `freecc/feat` |

自动命名格式：`MMDD-HHMM`（如 `0425-1530`）

### 管理命令示例

```bash
$ freecc list

  NAME         BRANCH              CREATED
  feat-auth    freecc/feat-auth    2 hours ago
  fix-bug      freecc/fix-bug      1 day ago

$ freecc clean feat-auth

  删除 worktree: .freecc/worktrees/feat-auth
  删除分支: freecc/feat-auth
  确认? [y/N] y
  ✅ 已清理
```

### 初始化行为

首次使用 collab 模式时自动：
1. 创建 `.freecc/worktrees/` 目录
2. 将 `.freecc/` 添加到 `.gitignore`

---

## 6. 安装与使用

### 安装

```bash
# 方式 1：直接下载（替换 <username> 为实际 GitHub 用户名）
curl -fsSL https://raw.githubusercontent.com/<username>/freecc/main/install.sh | bash

# 方式 2：手动
git clone https://github.com/<username>/freecc.git
cd freecc
./install.sh
```

### 安装内容

1. 复制 `freecc` 脚本到 `~/.local/bin/`
2. 复制配置到 `~/.claude/freecc-{solo,collab}.json`
3. 确保 `~/.local/bin` 在 PATH 中

### 卸载

```bash
freecc uninstall
```

### 快速开始

```bash
freecc solo                    # 个人项目
freecc collab                  # 合作项目
freecc collab --name feat      # 指定名称
freecc list                    # 查看 worktree
freecc clean feat              # 清理
```

---

## 7. 实现结构

### 文件组织

```
freecc/
├── freecc                    ← 主脚本（bash）
├── install.sh                ← 安装脚本
├── configs/
│   ├── freecc-solo.json
│   └── freecc-collab.json
└── README.md
```

### 主脚本逻辑

```bash
case "$1" in
  solo)    # 直接调用 claude + solo 配置
  collab)  # 创建 worktree/branch，调用 claude + collab 配置
  list)    # 列出 worktree
  clean)   # 清理 worktree
  resume)  # 进入已有 worktree
  uninstall) # 卸载
esac
```

---

## 8. 示例 Workflow

### Solo 模式

```bash
$ cd my-personal-project
$ freecc solo -p "帮我重构 utils 模块"

🚀 Solo 模式
⚡ 全自动执行，包括 push
🔒 Sandbox 已启用

# ... Claude 工作 ...
```

### Collab 模式

```bash
$ cd team-project
$ freecc collab --name login-feature -- -p "实现登录功能"

🔒 Collab 模式
📁 Worktree: .freecc/worktrees/login-feature
🌿 Branch: freecc/login-feature
🚀 启动 Claude...

# ... Claude 工作 ...

✅ 完成！

下一步:
  cd .freecc/worktrees/login-feature
  git diff main
  git push origin freecc/login-feature
  freecc clean login-feature
```
