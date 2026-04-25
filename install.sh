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
HOOKS_DIR="$HOME/.claude/freecc-hooks"
BASH_COMPLETION_DIR="$HOME/.local/share/bash-completion/completions"
ZSH_COMPLETION_DIR="$HOME/.zfunc"

echo -e "${BLUE}Installing freecc...${NC}"
echo ""

# Create directories
mkdir -p "$BIN_DIR"
mkdir -p "$CLAUDE_DIR"
mkdir -p "$HOOKS_DIR"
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

# Copy hooks
cp "$SCRIPT_DIR/hooks/freecc-solo-guard.sh" "$HOOKS_DIR/"
cp "$SCRIPT_DIR/hooks/freecc-collab-guard.sh" "$HOOKS_DIR/"
chmod +x "$HOOKS_DIR"/*.sh
echo -e "${GREEN}✓${NC} Installed hooks to $HOOKS_DIR/"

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
