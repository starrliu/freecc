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

# Function to check if command contains git push --force or --delete
contains_force_push() {
    local cmd="$1"

    # Check for --force, -f (as flag), or --delete in any git push command
    # Must handle various forms: git push --force, git push -f, git push origin main --force, etc.

    # First check if it's a push-related command
    if ! echo "$cmd" | grep -qiE 'git.*push|push.*origin|push.*upstream'; then
        return 1
    fi

    # Check for force flags
    if echo "$cmd" | grep -qiE '(--force|--force-with-lease|-f\s|-f$|--delete)'; then
        return 0
    fi

    return 1
}

# Check for force push
if contains_force_push "$TOOL_COMMAND"; then
    cat << 'ENDJSON'
{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"freecc solo mode: git push --force/--delete is not allowed."}}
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

    # git branch -D
    if echo "$cmd" | grep -qiE '(^|[;&|]|\s|/)[^ ]*git[^ ]*\s+.*branch.*-D'; then
        echo "git branch -D"
        return 0
    fi

    # git remote add/set-url
    if echo "$cmd" | grep -qiE '(^|[;&|]|\s|/)[^ ]*git[^ ]*\s+.*remote.*(add|set-url)'; then
        echo "git remote modification"
        return 0
    fi

    # Docker dangerous operations
    if echo "$cmd" | grep -qE 'docker.*--privileged'; then
        echo "docker --privileged"
        return 0
    fi
    if echo "$cmd" | grep -qE 'docker.*-v\s+/:/'; then
        echo "docker -v /:"
        return 0
    fi
    if echo "$cmd" | grep -qE 'docker.*/var/run/docker\.sock'; then
        echo "docker.sock mount"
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
