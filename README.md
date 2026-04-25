# freecc

> Free Claude CLI — 一条命令启动安全的、无需 permission 确认的 Claude Code

## 安装

```bash
git clone https://github.com/<username>/freecc.git
cd freecc
./install.sh
```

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

## 安全规则

两个 profile 共享以下安全限制：

- 🚫 禁止删除 `.git`
- 🚫 禁止 `rm -rf .` / `rm -rf *`
- 🚫 禁止 `git reset --hard` / `git clean -fd`
- 🚫 禁止 `git push --force` / `git push --delete`
- 🚫 禁止修改 `.env*` / `*.pem` / `*.key`
- 🚫 禁止读取 `~/.ssh` / `~/.aws` / `~/.gnupg`
- 🚫 禁止 Docker 危险操作（`--privileged`, `-v /:/host`）
- ✅ Sandbox 启用，限制工作区外写入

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

## 许可

MIT
