#!/usr/bin/env bash
#
# freecc-collab-guard.sh - PreToolUse hook for collab mode
#
# This hook blocks git push commands in all forms to prevent
# accidental pushes in collaborative workflows.
#
# Exit codes:
#   0 - Allow the command
#   2 - Block the command (deny)
#
# Output JSON with "decision" field to control behavior.
#

# Don't use set -e, we need to handle errors gracefully
set -uo pipefail

# Read the tool call from stdin
TOOL_INPUT=$(cat 2>/dev/null || echo '{}')

# Try to extract command using jq, fall back to grep/sed if jq fails
if command -v jq &>/dev/null; then
    TOOL_NAME=$(echo "$TOOL_INPUT" | jq -r '.tool_name // empty' 2>/dev/null || echo "")
    TOOL_COMMAND=$(echo "$TOOL_INPUT" | jq -r '.tool_input.command // empty' 2>/dev/null || echo "")
else
    # Fallback: extract command using grep/sed (less reliable but works without jq)
    TOOL_NAME=$(echo "$TOOL_INPUT" | grep -o '"tool_name"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"tool_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' || echo "")
    TOOL_COMMAND=$(echo "$TOOL_INPUT" | grep -o '"command"[[:space:]]*:[[:space:]]*"[^"]*"' | sed 's/.*"command"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/' || echo "")
fi

# Only check Bash commands
if [[ "$TOOL_NAME" != "Bash" ]]; then
    exit 0
fi

# If no command, allow
if [[ -z "$TOOL_COMMAND" ]]; then
    exit 0
fi

# Function to check if command contains git push in any form
# Returns 0 if git push detected (should block), 1 otherwise
contains_git_push() {
    local cmd="$1"

    # Unescape JSON escapes for better matching
    local unescaped
    unescaped=$(echo "$cmd" | sed 's/\\"/"/g; s/\\\\/\\/g; s/\\n/\n/g; s/\\\$/$/g' 2>/dev/null || echo "$cmd")

    # Pattern 1: Direct git push (with or without path, with or without quotes)
    # Matches: git push, /usr/bin/git push, /path/to/git push, "git" push, 'git' push
    if echo "$unescaped" | grep -qiE '(^|[;&|`$(){}[:space:]/])["'\''\\]*g["'\''\\]*i["'\''\\]*t["'\''\\]*\s+([^;&|]*\s+)*push(\s|$|;|&|\||`)'; then
        return 0
    fi

    # Pattern 2: Absolute path to git
    if echo "$unescaped" | grep -qiE '/[^ ]*git\s+([^;&|]*\s+)*push(\s|$|;|&|\||`)'; then
        return 0
    fi

    # Pattern 3: Command wrappers
    # Matches: command git push, env git push, exec git push
    if echo "$unescaped" | grep -qiE '(command|env|exec)\s+[^ ]*git\s+([^;&|]*\s+)*push(\s|$|;|&|\||`)'; then
        return 0
    fi

    # Pattern 4: Subshell execution - more permissive matching
    # Matches: bash -c "git push", sh -c 'git push', eval "git push", bash -c 'anything with push'
    if echo "$unescaped" | grep -qiE '(bash|sh|zsh)\s+(-[^ ]*\s+)*["\x27]' && echo "$unescaped" | grep -qiE 'push'; then
        return 0
    fi

    # Pattern 5: eval with push
    if echo "$unescaped" | grep -qiE '^eval\s' && echo "$unescaped" | grep -qiE 'push'; then
        return 0
    fi
    if echo "$unescaped" | grep -qiE '[;&|]\s*eval\s' && echo "$unescaped" | grep -qiE 'push'; then
        return 0
    fi

    # Pattern 6: Pipe to shell with push anywhere in command
    # Matches: echo "git push" | bash, ... | sh
    if echo "$unescaped" | grep -qiE '\|\s*(bash|sh|zsh)(\s|$|;|&|\|)' && echo "$unescaped" | grep -qiE 'push'; then
        return 0
    fi

    # Pattern 7: Variable expansion that might contain git
    # Matches: $GIT push, ${GIT} push, $(which git) push
    if echo "$unescaped" | grep -qiE '(\$\{?[A-Za-z_][A-Za-z0-9_]*\}?|\$\([^)]*\))\s+push(\s|$|;|&|\||`)'; then
        return 0
    fi

    # Pattern 8: IFS tricks
    # Matches: git${IFS}push, git$IFS push
    if echo "$unescaped" | grep -qiE 'git\$\{?IFS\}?\s*push'; then
        return 0
    fi

    # Pattern 9: Here-doc or here-string to shell
    if echo "$unescaped" | grep -qiE '<<<.*push' || echo "$unescaped" | grep -qiE '<<.*push'; then
        return 0
    fi

    # Pattern 10: xargs with git and push
    if echo "$unescaped" | grep -qiE 'xargs' && echo "$unescaped" | grep -qiE 'git' && echo "$unescaped" | grep -qiE 'push'; then
        return 0
    fi

    # Pattern 11: Any quoted git followed by push
    if echo "$unescaped" | grep -qiE '["'\'']["'\'']*git["'\'']["'\'']*\s+.*push'; then
        return 0
    fi

    # Pattern 12: Escaped characters in git
    if echo "$unescaped" | grep -qiE 'g\\i\\?t\s+.*push|gi\\t\s+.*push|g\\it\s+.*push'; then
        return 0
    fi

    return 1
}

# Check for git push patterns
if contains_git_push "$TOOL_COMMAND"; then
    cat << 'ENDJSON'
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"freecc collab mode: git push is not allowed. Review your changes and push manually."}}
ENDJSON
    exit 0
fi

# Check for other dangerous patterns
check_dangerous() {
    local cmd="$1"

    # rm -rf dangerous targets
    if echo "$cmd" | grep -qE 'rm\s+(-[^ ]*\s+)*.*-r.*-f.*\s+(\.|/\*|\*|/)(\s|$|;|&|\|)'; then
        echo "rm -rf with dangerous target"
        return 0
    fi
    if echo "$cmd" | grep -qE 'rm\s+(-[^ ]*\s+)*.*-f.*-r.*\s+(\.|/\*|\*|/)(\s|$|;|&|\|)'; then
        echo "rm -rf with dangerous target"
        return 0
    fi

    # git reset --hard
    if echo "$cmd" | grep -qiE '(^|[;&|]|\s|/)[^ ]*git[^ ]*\s+.*reset.*--hard'; then
        echo "git reset --hard"
        return 0
    fi

    # git clean -fd
    if echo "$cmd" | grep -qiE '(^|[;&|]|\s|/)[^ ]*git[^ ]*\s+.*clean.*-[^ ]*f'; then
        echo "git clean -f"
        return 0
    fi

    # rm .git
    if echo "$cmd" | grep -qE 'rm\s+.*\.git'; then
        echo "rm .git"
        return 0
    fi

    # git filter-branch
    if echo "$cmd" | grep -qiE '(^|[;&|]|\s|/)[^ ]*git[^ ]*\s+.*filter-branch'; then
        echo "git filter-branch"
        return 0
    fi

    return 1
}

reason=""
if reason=$(check_dangerous "$TOOL_COMMAND"); then
    cat << ENDJSON
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"freecc: Blocked dangerous command: $reason"}}
ENDJSON
    exit 0
fi

# Allow the command (exit 0 with no output means allow)
exit 0
