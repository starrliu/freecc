#!/usr/bin/env bash
#
# freecc-solo-guard.sh - PreToolUse hook for solo mode
#
# This hook blocks dangerous commands but allows git push.
# Force push, delete, and destructive operations are still blocked.
#
# Exit codes:
#   0 - Allow the command
#   2 - Block the command (deny)
#
# Output JSON with "decision" field to control behavior.
#

set -euo pipefail

# Read the tool call from stdin
TOOL_INPUT=$(cat)

# Extract tool name and input
TOOL_NAME=$(echo "$TOOL_INPUT" | jq -r '.tool_name // empty')
TOOL_COMMAND=$(echo "$TOOL_INPUT" | jq -r '.tool_input.command // empty')

# Only check Bash commands
if [[ "$TOOL_NAME" != "Bash" ]]; then
    echo '{"decision": "allow"}'
    exit 0
fi

# If no command, allow
if [[ -z "$TOOL_COMMAND" ]]; then
    echo '{"decision": "allow"}'
    exit 0
fi

# Check for dangerous patterns
check_dangerous_patterns() {
    local cmd="$1"

    # rm -rf . or rm -rf * or rm -rf /
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)rm\s+(-[^ ]*\s+)*-r[^ ]*f[^ ]*\s+(\.|/\*|\*|/)(\s|$|;|&|\|)'; then
        echo "rm -rf with dangerous target"
        return 0
    fi

    # git reset --hard
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*reset\s+[^|;]*--hard'; then
        echo "git reset --hard"
        return 0
    fi

    # git clean -fd or -f -d or -df
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*clean\s+[^|;]*-[^ ]*[fd][^ ]*[fd]?'; then
        echo "git clean with -f and -d"
        return 0
    fi

    # git checkout -- .
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*checkout\s+--\s+\.(\s|$|;|&|\|)'; then
        echo "git checkout -- ."
        return 0
    fi

    # rm on .git
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)rm\s+[^|;]*\.git'; then
        echo "rm targeting .git"
        return 0
    fi

    # git filter-branch
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*filter-branch'; then
        echo "git filter-branch"
        return 0
    fi

    # git push --force (various forms)
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*push\s+[^|;]*(--force|-f\s)'; then
        echo "git push --force"
        return 0
    fi

    # git push --delete
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*push\s+[^|;]*--delete'; then
        echo "git push --delete"
        return 0
    fi

    # git branch -D
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*branch\s+[^|;]*-D'; then
        echo "git branch -D"
        return 0
    fi

    # git remote add/set-url (protect against changing remote)
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*remote\s+(add|set-url)'; then
        echo "git remote modification"
        return 0
    fi

    # Docker dangerous operations
    if echo "$cmd" | grep -qE 'docker\s+[^|;]*--privileged'; then
        echo "docker --privileged"
        return 0
    fi
    if echo "$cmd" | grep -qE 'docker\s+[^|;]*-v\s+/:/'; then
        echo "docker mounting root filesystem"
        return 0
    fi
    if echo "$cmd" | grep -qE 'docker\s+[^|;]*/var/run/docker\.sock'; then
        echo "docker mounting docker.sock"
        return 0
    fi

    return 1
}

# Check for dangerous patterns
dangerous_reason=""
if dangerous_reason=$(check_dangerous_patterns "$TOOL_COMMAND" 2>/dev/null); then
    echo "{\"decision\": \"deny\", \"reason\": \"freecc: Blocked dangerous command: $dangerous_reason\"}"
    exit 2
fi

# Allow the command
echo '{"decision": "allow"}'
exit 0
