# freecc Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a CLI wrapper for Claude Code that provides pre-configured safety profiles (solo/collab) with worktree isolation support.

**Architecture:** Single bash script (`freecc`) that parses profile/options, manages git worktrees, and invokes `claude` with the appropriate `--settings` flag. Configuration files are JSON. Shell completions are separate files.

**Tech Stack:** Bash (POSIX-compatible where possible), Git, JSON config files

---

## File Structure

```
freecc/
├── freecc                         ← Main CLI script (bash)
├── install.sh                     ← Installation script
├── completions/
│   ├── freecc.bash                ← Bash completion
│   └── _freecc                    ← Zsh completion
├── configs/
│   ├── freecc-solo.json           ← Solo profile config
│   └── freecc-collab.json         ← Collab profile config
├── docs/
│   └── ...                        ← Existing docs
└── README.md                      ← User documentation
```

---

## Task 1: Create Configuration Files

**Files:**
- Create: `configs/freecc-solo.json`
- Create: `configs/freecc-collab.json`

- [ ] **Step 1: Create configs directory**

```bash
mkdir -p configs
```

- [ ] **Step 2: Create freecc-solo.json**

```bash
cat > configs/freecc-solo.json << 'EOF'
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
      "Bash(git push * --delete*)",
      "Bash(git remote add *)",
      "Bash(git remote set-url *)",
      "Bash(git filter-branch*)",
      "Bash(docker run * -v /:/host*)",
      "Bash(docker run * --privileged*)",
      "Bash(docker run * -v ~/*)",
      "Bash(docker * /var/run/docker.sock*)",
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
EOF
```

- [ ] **Step 3: Create freecc-collab.json**

```bash
cat > configs/freecc-collab.json << 'EOF'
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
      "Bash(docker run * -v /:/host*)",
      "Bash(docker run * --privileged*)",
      "Bash(docker run * -v ~/*)",
      "Bash(docker * /var/run/docker.sock*)",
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
EOF
```

- [ ] **Step 4: Verify JSON files are valid**

```bash
python3 -c "import json; json.load(open('configs/freecc-solo.json'))" && echo "solo.json: valid"
python3 -c "import json; json.load(open('configs/freecc-collab.json'))" && echo "collab.json: valid"
```

Expected: Both files report "valid"

- [ ] **Step 5: Commit**

```bash
git add configs/
git commit -m "feat: add solo and collab profile configurations"
```

---

## Task 2: Create Main CLI Script - Core Structure

**Files:**
- Create: `freecc`

- [ ] **Step 1: Create freecc script with shebang and version**

```bash
cat > freecc << 'SCRIPT'
#!/usr/bin/env bash
#
# freecc - Free Claude CLI
# A wrapper for Claude Code with pre-configured safety profiles
#
# Usage: freecc <command> [options] [--] [claude args...]
#

set -euo pipefail

VERSION="0.1.0"
FREECC_CONFIG_DIR="${FREECC_CONFIG_DIR:-$HOME/.claude}"

# Colors (disabled if not a terminal)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    NC='\033[0m' # No Color
else
    RED='' GREEN='' YELLOW='' BLUE='' NC=''
fi

usage() {
    cat << EOF
freecc v${VERSION} - Free Claude CLI

Usage: freecc <command> [options] [--] [claude args...]

Commands:
  solo              Run in solo mode (allows push)
  collab            Run in collab mode (no push, uses worktree by default)
  list              List freecc-created worktrees
  clean [name]      Clean up worktree(s)
  resume <name>     Resume work in existing worktree
  uninstall         Uninstall freecc

Options (solo/collab):
  --worktree        Use worktree isolation (default for collab)
  --branch          Use branch only, no worktree
  --name <name>     Specify worktree/branch name
  --base <branch>   Base branch (default: current branch)

Examples:
  freecc solo                           # Interactive solo mode
  freecc solo -p "refactor utils"       # Solo with prompt
  freecc collab --name feat -- -p "..." # Collab with named worktree
  freecc list                           # List worktrees
  freecc clean feat                     # Clean specific worktree

All arguments after '--' are passed directly to claude.
EOF
}

main() {
    if [[ $# -eq 0 ]]; then
        usage
        exit 1
    fi

    local cmd="$1"
    shift

    case "$cmd" in
        solo)
            cmd_solo "$@"
            ;;
        collab)
            cmd_collab "$@"
            ;;
        list)
            cmd_list "$@"
            ;;
        clean)
            cmd_clean "$@"
            ;;
        resume)
            cmd_resume "$@"
            ;;
        uninstall)
            cmd_uninstall "$@"
            ;;
        -h|--help|help)
            usage
            exit 0
            ;;
        -v|--version|version)
            echo "freecc v${VERSION}"
            exit 0
            ;;
        *)
            echo -e "${RED}Error: Unknown command '$cmd'${NC}" >&2
            usage
            exit 1
            ;;
    esac
}

# Placeholder functions - will be implemented in subsequent tasks
cmd_solo() { echo "solo: not yet implemented"; }
cmd_collab() { echo "collab: not yet implemented"; }
cmd_list() { echo "list: not yet implemented"; }
cmd_clean() { echo "clean: not yet implemented"; }
cmd_resume() { echo "resume: not yet implemented"; }
cmd_uninstall() { echo "uninstall: not yet implemented"; }

main "$@"
SCRIPT
chmod +x freecc
```

- [ ] **Step 2: Test basic CLI structure**

```bash
./freecc --help
./freecc --version
./freecc solo
./freecc unknown 2>&1 | grep -q "Unknown command" && echo "Error handling: OK"
```

Expected:
- `--help` shows usage
- `--version` shows "freecc v0.1.0"
- `solo` shows "solo: not yet implemented"
- `unknown` shows error message

- [ ] **Step 3: Commit**

```bash
git add freecc
git commit -m "feat: add freecc CLI skeleton with usage and command routing"
```

---

## Task 3: Implement Argument Parsing Helper

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Add parse_freecc_args function after the color definitions**

Add this function after the `NC=''` line and before the `usage()` function:

```bash
# Parse freecc-specific arguments, separating them from claude arguments
# Sets: USE_WORKTREE, USE_BRANCH, WORKTREE_NAME, BASE_BRANCH, CLAUDE_ARGS
parse_freecc_args() {
    USE_WORKTREE=false
    USE_BRANCH=false
    WORKTREE_NAME=""
    BASE_BRANCH=""
    CLAUDE_ARGS=()

    local parsing_freecc=true

    while [[ $# -gt 0 ]]; do
        if [[ "$parsing_freecc" == true ]]; then
            case "$1" in
                --)
                    parsing_freecc=false
                    shift
                    ;;
                --worktree)
                    USE_WORKTREE=true
                    shift
                    ;;
                --branch)
                    USE_BRANCH=true
                    shift
                    ;;
                --name)
                    if [[ -z "${2:-}" ]]; then
                        echo -e "${RED}Error: --name requires a value${NC}" >&2
                        exit 1
                    fi
                    WORKTREE_NAME="$2"
                    shift 2
                    ;;
                --base)
                    if [[ -z "${2:-}" ]]; then
                        echo -e "${RED}Error: --base requires a value${NC}" >&2
                        exit 1
                    fi
                    BASE_BRANCH="$2"
                    shift 2
                    ;;
                -*)
                    # Looks like a claude arg, stop parsing freecc args
                    parsing_freecc=false
                    CLAUDE_ARGS+=("$1")
                    shift
                    ;;
                *)
                    # Non-option argument, pass to claude
                    parsing_freecc=false
                    CLAUDE_ARGS+=("$1")
                    shift
                    ;;
            esac
        else
            CLAUDE_ARGS+=("$1")
            shift
        fi
    done
}

# Generate automatic name based on timestamp
generate_name() {
    date +"%m%d-%H%M"
}
```

- [ ] **Step 2: Test argument parsing (add temporary test)**

```bash
# Add test at end of script temporarily
cat >> freecc << 'EOF'

# Temporary test
if [[ "${1:-}" == "__test_parse" ]]; then
    shift
    parse_freecc_args "$@"
    echo "USE_WORKTREE=$USE_WORKTREE"
    echo "USE_BRANCH=$USE_BRANCH"
    echo "WORKTREE_NAME=$WORKTREE_NAME"
    echo "BASE_BRANCH=$BASE_BRANCH"
    echo "CLAUDE_ARGS=${CLAUDE_ARGS[*]}"
fi
EOF
```

- [ ] **Step 3: Run parse tests**

```bash
./freecc __test_parse --worktree --name feat --base main -- -p "test" --model opus
```

Expected output:
```
USE_WORKTREE=true
USE_BRANCH=false
WORKTREE_NAME=feat
BASE_BRANCH=main
CLAUDE_ARGS=-p test --model opus
```

```bash
./freecc __test_parse -p "just claude args"
```

Expected output:
```
USE_WORKTREE=false
USE_BRANCH=false
WORKTREE_NAME=
BASE_BRANCH=
CLAUDE_ARGS=-p just claude args
```

- [ ] **Step 4: Remove temporary test code**

Remove the last 9 lines (the temporary test block) from `freecc`.

- [ ] **Step 5: Commit**

```bash
git add freecc
git commit -m "feat: add argument parsing for freecc options"
```

---

## Task 4: Implement Solo Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_solo placeholder with implementation**

Replace the line `cmd_solo() { echo "solo: not yet implemented"; }` with:

```bash
cmd_solo() {
    parse_freecc_args "$@"

    local config_file="${FREECC_CONFIG_DIR}/freecc-solo.json"

    if [[ ! -f "$config_file" ]]; then
        echo -e "${RED}Error: Solo config not found at $config_file${NC}" >&2
        echo "Run 'freecc' from the installation directory or reinstall." >&2
        exit 1
    fi

    # Handle worktree/branch if requested
    if [[ "$USE_WORKTREE" == true ]]; then
        setup_worktree "solo"
        # After worktree setup, we're in the worktree directory
    elif [[ "$USE_BRANCH" == true ]]; then
        setup_branch "solo"
    fi

    echo -e "${GREEN}🚀 Solo 模式${NC}"
    echo -e "${BLUE}⚡ 全自动执行，包括 push${NC}"
    echo -e "${BLUE}🔒 Sandbox 已启用${NC}"
    echo ""

    # Run claude with solo config
    exec claude --settings "$config_file" "${CLAUDE_ARGS[@]}"
}
```

- [ ] **Step 2: Add setup_worktree helper function (after generate_name)**

```bash
# Ensure .freecc directory exists and is in .gitignore
ensure_freecc_dir() {
    if [[ ! -d ".freecc/worktrees" ]]; then
        mkdir -p ".freecc/worktrees"
    fi

    # Add to .gitignore if not already there
    if [[ -f ".gitignore" ]]; then
        if ! grep -q "^\.freecc/$" ".gitignore" 2>/dev/null; then
            echo ".freecc/" >> ".gitignore"
        fi
    else
        echo ".freecc/" > ".gitignore"
    fi
}

# Setup worktree for isolation
# Args: $1 = profile (solo/collab)
setup_worktree() {
    local profile="$1"
    local name="${WORKTREE_NAME:-$(generate_name)}"
    local base="${BASE_BRANCH:-HEAD}"
    local worktree_path=".freecc/worktrees/$name"
    local branch_name="freecc/$name"

    # Check if we're in a git repo
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        echo -e "${RED}Error: Not in a git repository${NC}" >&2
        exit 1
    fi

    ensure_freecc_dir

    # Check if worktree already exists
    if [[ -d "$worktree_path" ]]; then
        echo -e "${RED}Error: Worktree '$name' already exists${NC}" >&2
        echo "Use 'freecc resume $name' to continue, or 'freecc clean $name' to remove it." >&2
        exit 1
    fi

    # Create worktree
    echo -e "${BLUE}📁 Creating worktree: $worktree_path${NC}"
    echo -e "${BLUE}🌿 Branch: $branch_name${NC}"

    git worktree add "$worktree_path" -b "$branch_name" "$base"

    # Change to worktree directory
    cd "$worktree_path"

    CURRENT_WORKTREE_NAME="$name"
}

# Setup branch only (no worktree)
# Args: $1 = profile (solo/collab)
setup_branch() {
    local profile="$1"
    local name="${WORKTREE_NAME:-$(generate_name)}"
    local base="${BASE_BRANCH:-HEAD}"
    local branch_name="freecc/$name"

    # Check if we're in a git repo
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        echo -e "${RED}Error: Not in a git repository${NC}" >&2
        exit 1
    fi

    # Check if branch already exists
    if git show-ref --verify --quiet "refs/heads/$branch_name"; then
        echo -e "${RED}Error: Branch '$branch_name' already exists${NC}" >&2
        exit 1
    fi

    echo -e "${BLUE}🌿 Creating branch: $branch_name${NC}"
    git checkout -b "$branch_name" "$base"
}
```

- [ ] **Step 3: Test solo command (basic, no worktree)**

```bash
# Create a test git repo
mkdir -p /tmp/freecc-test && cd /tmp/freecc-test
git init
echo "test" > test.txt && git add . && git commit -m "init"

# Copy config for testing
mkdir -p ~/.claude
cp /home/v-xingyumliu/project/freecc/configs/freecc-solo.json ~/.claude/

# Test solo (will fail at claude exec, but that's expected)
/home/v-xingyumliu/project/freecc/freecc solo --help 2>&1 || true
```

- [ ] **Step 4: Commit**

```bash
cd /home/v-xingyumliu/project/freecc
git add freecc
git commit -m "feat: implement solo command with worktree/branch support"
```

---

## Task 5: Implement Collab Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_collab placeholder with implementation**

Replace the line `cmd_collab() { echo "collab: not yet implemented"; }` with:

```bash
cmd_collab() {
    parse_freecc_args "$@"

    local config_file="${FREECC_CONFIG_DIR}/freecc-collab.json"

    if [[ ! -f "$config_file" ]]; then
        echo -e "${RED}Error: Collab config not found at $config_file${NC}" >&2
        echo "Run 'freecc' from the installation directory or reinstall." >&2
        exit 1
    fi

    # Collab defaults to worktree unless --branch is specified
    if [[ "$USE_BRANCH" == true ]]; then
        setup_branch "collab"
    else
        setup_worktree "collab"
    fi

    echo -e "${GREEN}🔒 Collab 模式${NC}"
    echo -e "${BLUE}⚡ 全自动执行，禁止 push${NC}"
    echo -e "${BLUE}🔒 Sandbox 已启用${NC}"
    echo ""

    # Run claude with collab config
    claude --settings "$config_file" "${CLAUDE_ARGS[@]}"
    local exit_code=$?

    # Show next steps after claude exits
    if [[ -n "${CURRENT_WORKTREE_NAME:-}" ]]; then
        echo ""
        echo -e "${GREEN}✅ 完成！${NC}"
        echo ""
        echo "下一步:"
        echo "  cd .freecc/worktrees/${CURRENT_WORKTREE_NAME}"
        echo "  git diff main"
        echo "  git push origin freecc/${CURRENT_WORKTREE_NAME}"
        echo "  freecc clean ${CURRENT_WORKTREE_NAME}"
    fi

    exit $exit_code
}
```

- [ ] **Step 2: Add CURRENT_WORKTREE_NAME variable at top of script**

Add after the `FREECC_CONFIG_DIR` line:

```bash
CURRENT_WORKTREE_NAME=""
```

- [ ] **Step 3: Commit**

```bash
git add freecc
git commit -m "feat: implement collab command with worktree default"
```

---

## Task 6: Implement List Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_list placeholder with implementation**

Replace the line `cmd_list() { echo "list: not yet implemented"; }` with:

```bash
cmd_list() {
    # Check if we're in a git repo
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        echo -e "${RED}Error: Not in a git repository${NC}" >&2
        exit 1
    fi

    local worktree_dir=".freecc/worktrees"

    if [[ ! -d "$worktree_dir" ]]; then
        echo "No freecc worktrees found."
        exit 0
    fi

    # Header
    printf "  %-20s %-25s %s\n" "NAME" "BRANCH" "PATH"
    printf "  %-20s %-25s %s\n" "----" "------" "----"

    # List worktrees
    local found=false
    for dir in "$worktree_dir"/*/; do
        if [[ -d "$dir" ]]; then
            found=true
            local name=$(basename "$dir")
            local branch="freecc/$name"

            # Check if branch exists
            if git show-ref --verify --quiet "refs/heads/$branch" 2>/dev/null; then
                printf "  %-20s %-25s %s\n" "$name" "$branch" "$dir"
            else
                printf "  %-20s %-25s %s\n" "$name" "(branch deleted)" "$dir"
            fi
        fi
    done

    if [[ "$found" == false ]]; then
        echo "No freecc worktrees found."
    fi
}
```

- [ ] **Step 2: Commit**

```bash
git add freecc
git commit -m "feat: implement list command to show worktrees"
```

---

## Task 7: Implement Clean Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_clean placeholder with implementation**

Replace the line `cmd_clean() { echo "clean: not yet implemented"; }` with:

```bash
cmd_clean() {
    # Check if we're in a git repo
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        echo -e "${RED}Error: Not in a git repository${NC}" >&2
        exit 1
    fi

    local worktree_dir=".freecc/worktrees"
    local clean_all=false
    local target_name=""

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --all)
                clean_all=true
                shift
                ;;
            *)
                target_name="$1"
                shift
                ;;
        esac
    done

    if [[ ! -d "$worktree_dir" ]]; then
        echo "No freecc worktrees found."
        exit 0
    fi

    if [[ "$clean_all" == true ]]; then
        # Clean all worktrees
        echo -e "${YELLOW}This will remove all freecc worktrees.${NC}"
        read -p "确认? [y/N] " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            echo "Cancelled."
            exit 0
        fi

        for dir in "$worktree_dir"/*/; do
            if [[ -d "$dir" ]]; then
                local name=$(basename "$dir")
                clean_single_worktree "$name"
            fi
        done
    elif [[ -n "$target_name" ]]; then
        # Clean specific worktree
        if [[ ! -d "$worktree_dir/$target_name" ]]; then
            echo -e "${RED}Error: Worktree '$target_name' not found${NC}" >&2
            exit 1
        fi

        echo "删除 worktree: $worktree_dir/$target_name"
        echo "删除分支: freecc/$target_name"
        read -p "确认? [y/N] " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            echo "Cancelled."
            exit 0
        fi

        clean_single_worktree "$target_name"
    else
        # Interactive selection
        echo "Available worktrees:"
        cmd_list
        echo ""
        read -p "Enter name to clean (or 'all'): " target_name

        if [[ "$target_name" == "all" ]]; then
            cmd_clean --all
        elif [[ -n "$target_name" ]]; then
            cmd_clean "$target_name"
        fi
    fi
}

clean_single_worktree() {
    local name="$1"
    local worktree_path=".freecc/worktrees/$name"
    local branch_name="freecc/$name"

    # Remove worktree
    if [[ -d "$worktree_path" ]]; then
        git worktree remove "$worktree_path" --force 2>/dev/null || rm -rf "$worktree_path"
    fi

    # Remove branch
    if git show-ref --verify --quiet "refs/heads/$branch_name" 2>/dev/null; then
        git branch -D "$branch_name" 2>/dev/null || true
    fi

    echo -e "${GREEN}✅ 已清理: $name${NC}"
}
```

- [ ] **Step 2: Commit**

```bash
git add freecc
git commit -m "feat: implement clean command for worktree cleanup"
```

---

## Task 8: Implement Resume Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_resume placeholder with implementation**

Replace the line `cmd_resume() { echo "resume: not yet implemented"; }` with:

```bash
cmd_resume() {
    if [[ $# -eq 0 ]]; then
        echo -e "${RED}Error: Please specify a worktree name${NC}" >&2
        echo "Usage: freecc resume <name> [claude args...]"
        echo ""
        echo "Available worktrees:"
        cmd_list
        exit 1
    fi

    local name="$1"
    shift

    local worktree_path=".freecc/worktrees/$name"

    if [[ ! -d "$worktree_path" ]]; then
        echo -e "${RED}Error: Worktree '$name' not found${NC}" >&2
        echo ""
        echo "Available worktrees:"
        cmd_list
        exit 1
    fi

    # Determine which profile was used (check if push is allowed by looking at branch prefix)
    # For now, default to collab since that's the typical resume case
    local config_file="${FREECC_CONFIG_DIR}/freecc-collab.json"

    cd "$worktree_path"

    echo -e "${GREEN}🔄 Resuming in worktree: $name${NC}"
    echo -e "${BLUE}🌿 Branch: freecc/$name${NC}"
    echo ""

    CURRENT_WORKTREE_NAME="$name"

    # Run claude
    claude --settings "$config_file" "$@"
    local exit_code=$?

    # Show next steps
    echo ""
    echo -e "${GREEN}✅ 完成！${NC}"
    echo ""
    echo "下一步:"
    echo "  git diff main"
    echo "  git push origin freecc/$name"
    echo "  freecc clean $name"

    exit $exit_code
}
```

- [ ] **Step 2: Commit**

```bash
git add freecc
git commit -m "feat: implement resume command for continuing worktree work"
```

---

## Task 9: Implement Uninstall Command

**Files:**
- Modify: `freecc`

- [ ] **Step 1: Replace cmd_uninstall placeholder with implementation**

Replace the line `cmd_uninstall() { echo "uninstall: not yet implemented"; }` with:

```bash
cmd_uninstall() {
    echo -e "${YELLOW}This will remove:${NC}"
    echo "  - ~/.local/bin/freecc"
    echo "  - ~/.claude/freecc-solo.json"
    echo "  - ~/.claude/freecc-collab.json"
    echo "  - ~/.local/share/bash-completion/completions/freecc"
    echo "  - ~/.zfunc/_freecc"
    echo ""
    echo -e "${YELLOW}Note: .bashrc/.zshrc modifications need manual cleanup${NC}"
    echo ""
    read -p "确认卸载? [y/N] " -n 1 -r
    echo

    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        echo "Cancelled."
        exit 0
    fi

    # Remove files
    rm -f "$HOME/.local/bin/freecc"
    rm -f "$HOME/.claude/freecc-solo.json"
    rm -f "$HOME/.claude/freecc-collab.json"
    rm -f "$HOME/.local/share/bash-completion/completions/freecc"
    rm -f "$HOME/.zfunc/_freecc"

    echo -e "${GREEN}✅ freecc 已卸载${NC}"
    echo ""
    echo "如需完全清理，请手动移除 .bashrc/.zshrc 中的 freecc 相关配置。"
}
```

- [ ] **Step 2: Commit**

```bash
git add freecc
git commit -m "feat: implement uninstall command"
```

---

## Task 10: Create Shell Completions

**Files:**
- Create: `completions/freecc.bash`
- Create: `completions/_freecc`

- [ ] **Step 1: Create completions directory**

```bash
mkdir -p completions
```

- [ ] **Step 2: Create bash completion**

```bash
cat > completions/freecc.bash << 'EOF'
# freecc bash completion

_freecc() {
    local cur prev words cword
    _init_completion || return

    local commands="solo collab list clean resume uninstall"
    local options="--worktree --branch --name --base --all --help --version"

    if [[ ${cword} -eq 1 ]]; then
        COMPREPLY=($(compgen -W "$commands" -- "$cur"))
        return
    fi

    local cmd="${words[1]}"

    case "$cmd" in
        solo|collab)
            if [[ "$cur" == -* ]]; then
                COMPREPLY=($(compgen -W "--worktree --branch --name --base" -- "$cur"))
            fi
            ;;
        clean)
            if [[ "$cur" == -* ]]; then
                COMPREPLY=($(compgen -W "--all" -- "$cur"))
            else
                # Complete with existing worktree names
                local worktree_dir=".freecc/worktrees"
                if [[ -d "$worktree_dir" ]]; then
                    local worktrees=$(ls -1 "$worktree_dir" 2>/dev/null)
                    COMPREPLY=($(compgen -W "$worktrees" -- "$cur"))
                fi
            fi
            ;;
        resume)
            # Complete with existing worktree names
            local worktree_dir=".freecc/worktrees"
            if [[ -d "$worktree_dir" ]]; then
                local worktrees=$(ls -1 "$worktree_dir" 2>/dev/null)
                COMPREPLY=($(compgen -W "$worktrees" -- "$cur"))
            fi
            ;;
    esac
}

complete -F _freecc freecc
EOF
```

- [ ] **Step 3: Create zsh completion**

```bash
cat > completions/_freecc << 'EOF'
#compdef freecc

_freecc() {
    local -a commands options

    commands=(
        'solo:个人项目，全自动模式（允许 push）'
        'collab:合作项目，禁止 push（默认使用 worktree）'
        'list:列出 freecc 创建的 worktrees'
        'clean:清理 worktree'
        'resume:恢复已有 worktree 的工作'
        'uninstall:卸载 freecc'
    )

    options=(
        '--worktree[使用 worktree 隔离]'
        '--branch[只使用 branch，不创建 worktree]'
        '--name[指定 worktree/branch 名称]:name:'
        '--base[基于哪个分支]:branch:__git_branch_names'
        '--all[清理所有 worktrees]'
    )

    _arguments -C \
        '1:command:->command' \
        '*:options:->options'

    case "$state" in
        command)
            _describe 'command' commands
            ;;
        options)
            case "${words[2]}" in
                solo|collab)
                    _arguments \
                        '--worktree[使用 worktree 隔离]' \
                        '--branch[只使用 branch]' \
                        '--name[指定名称]:name:' \
                        '--base[基于分支]:branch:__git_branch_names' \
                        '*::claude args:'
                    ;;
                clean)
                    _arguments \
                        '--all[清理所有]' \
                        '*:worktree:_freecc_worktrees'
                    ;;
                resume)
                    _arguments \
                        '*:worktree:_freecc_worktrees'
                    ;;
            esac
            ;;
    esac
}

_freecc_worktrees() {
    local worktree_dir=".freecc/worktrees"
    if [[ -d "$worktree_dir" ]]; then
        local -a worktrees
        worktrees=(${worktree_dir}/*(/:t))
        _describe 'worktree' worktrees
    fi
}

_freecc "$@"
EOF
```

- [ ] **Step 4: Commit**

```bash
git add completions/
git commit -m "feat: add bash and zsh completions"
```

---

## Task 11: Create Install Script

**Files:**
- Create: `install.sh`

- [ ] **Step 1: Create install.sh**

```bash
cat > install.sh << 'EOF'
#!/usr/bin/env bash
#
# freecc installer
#

set -euo pipefail

# Colors
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[0;33m'
    BLUE='\033[0;34m'
    NC='\033[0m'
else
    RED='' GREEN='' YELLOW='' BLUE='' NC=''
fi

# Determine script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Installation paths
BIN_DIR="$HOME/.local/bin"
CLAUDE_DIR="$HOME/.claude"
BASH_COMPLETION_DIR="$HOME/.local/share/bash-completion/completions"
ZSH_COMPLETION_DIR="$HOME/.zfunc"

echo -e "${BLUE}Installing freecc...${NC}"
echo ""

# Create directories
mkdir -p "$BIN_DIR"
mkdir -p "$CLAUDE_DIR"
mkdir -p "$BASH_COMPLETION_DIR"
mkdir -p "$ZSH_COMPLETION_DIR"

# Copy main script
cp "$SCRIPT_DIR/freecc" "$BIN_DIR/freecc"
chmod +x "$BIN_DIR/freecc"
echo -e "${GREEN}✓${NC} Installed freecc to $BIN_DIR/freecc"

# Copy configs
cp "$SCRIPT_DIR/configs/freecc-solo.json" "$CLAUDE_DIR/"
cp "$SCRIPT_DIR/configs/freecc-collab.json" "$CLAUDE_DIR/"
echo -e "${GREEN}✓${NC} Installed configs to $CLAUDE_DIR/"

# Copy completions
cp "$SCRIPT_DIR/completions/freecc.bash" "$BASH_COMPLETION_DIR/freecc"
cp "$SCRIPT_DIR/completions/_freecc" "$ZSH_COMPLETION_DIR/_freecc"
echo -e "${GREEN}✓${NC} Installed completions"

# Check if PATH includes ~/.local/bin
if [[ ":$PATH:" != *":$BIN_DIR:"* ]]; then
    echo ""
    echo -e "${YELLOW}⚠ $BIN_DIR is not in your PATH${NC}"
    echo ""
    echo "Add the following to your ~/.bashrc or ~/.zshrc:"
    echo ""
    echo '  export PATH="$HOME/.local/bin:$PATH"'
    echo ""
fi

# Shell-specific instructions
echo ""
echo -e "${BLUE}Shell completion setup:${NC}"
echo ""

# Detect current shell
current_shell=$(basename "$SHELL")

if [[ "$current_shell" == "bash" ]]; then
    echo "For Bash, add to ~/.bashrc:"
    echo ""
    echo '  [[ -f ~/.local/share/bash-completion/completions/freecc ]] && source ~/.local/share/bash-completion/completions/freecc'
    echo ""
elif [[ "$current_shell" == "zsh" ]]; then
    echo "For Zsh, add to ~/.zshrc (before compinit):"
    echo ""
    echo '  fpath=(~/.zfunc $fpath)'
    echo '  autoload -Uz compinit && compinit'
    echo ""
else
    echo "For Bash, add to ~/.bashrc:"
    echo '  [[ -f ~/.local/share/bash-completion/completions/freecc ]] && source ~/.local/share/bash-completion/completions/freecc'
    echo ""
    echo "For Zsh, add to ~/.zshrc (before compinit):"
    echo '  fpath=(~/.zfunc $fpath)'
    echo '  autoload -Uz compinit && compinit'
    echo ""
fi

echo -e "${GREEN}✅ Installation complete!${NC}"
echo ""
echo "Quick start:"
echo "  freecc solo       # Personal project, auto mode"
echo "  freecc collab     # Team project, no push"
echo "  freecc --help     # Show all commands"
EOF
chmod +x install.sh
```

- [ ] **Step 2: Test install script (dry run check)**

```bash
bash -n install.sh && echo "Syntax OK"
```

- [ ] **Step 3: Commit**

```bash
git add install.sh
git commit -m "feat: add installation script"
```

---

## Task 12: Create README

**Files:**
- Create: `README.md`

- [ ] **Step 1: Create README.md**

```bash
cat > README.md << 'EOF'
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
EOF
```

- [ ] **Step 2: Commit**

```bash
git add README.md
git commit -m "docs: add README with usage instructions"
```

---

## Task 13: Final Integration Test

**Files:**
- No new files

- [ ] **Step 1: Run installation**

```bash
./install.sh
```

- [ ] **Step 2: Test freecc commands**

```bash
# Test help
freecc --help
freecc --version

# Create test repo
cd /tmp && rm -rf freecc-integration-test
mkdir freecc-integration-test && cd freecc-integration-test
git init
echo "test" > test.txt
git add . && git commit -m "init"

# Test list (should be empty)
freecc list

# Test solo --worktree (will fail at claude, but worktree should be created)
freecc solo --worktree --name test-solo -- --help 2>&1 || true
ls -la .freecc/worktrees/

# Go back to main
cd /tmp/freecc-integration-test

# Test list (should show test-solo)
freecc list

# Test clean
echo "y" | freecc clean test-solo

# Test list again (should be empty)
freecc list
```

- [ ] **Step 3: Cleanup test**

```bash
rm -rf /tmp/freecc-integration-test
```

- [ ] **Step 4: Final commit with test verification**

```bash
cd /home/v-xingyumliu/project/freecc
git status
git log --oneline
```

Expected: All tasks committed, working tree clean.

---

## Summary

This plan creates:

1. **Configuration files** (`configs/freecc-solo.json`, `configs/freecc-collab.json`)
2. **Main CLI script** (`freecc`) with:
   - Argument parsing
   - Solo/collab commands
   - Worktree/branch management
   - List/clean/resume/uninstall utilities
3. **Shell completions** (`completions/freecc.bash`, `completions/_freecc`)
4. **Install script** (`install.sh`)
5. **Documentation** (`README.md`)

Total: 13 tasks, ~200 lines of bash, ~100 lines of JSON config.
