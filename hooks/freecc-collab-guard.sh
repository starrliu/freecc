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

# Function to check if command contains git push
check_git_push() {
    local cmd="$1"

    # Normalize: remove extra spaces, handle various git command forms
    # Match patterns:
    #   git push
    #   /usr/bin/git push
    #   /path/to/git push
    #   command git push
    #   env git push
    #   $(which git) push  (after expansion would be /path/to/git push)
    #   git -C /path push
    #   git --git-dir=/path push
    #   etc.

    # Pattern 1: Direct "git push" or "git ... push" with options before push
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*push(\s|$|;|&|\|)'; then
        return 0  # Found git push
    fi

    # Pattern 2: Command wrappers like "command git", "env git", etc.
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(command|env|exec|eval)\s+.*git\s+([^ ]*\s+)*push(\s|$|;|&|\|)'; then
        return 0
    fi

    # Pattern 3: Variable expansion that might contain git
    # This is harder to catch, but we can flag suspicious patterns
    if echo "$cmd" | grep -qE '\$\{?[A-Za-z_][A-Za-z0-9_]*\}?\s+push(\s|$|;|&|\|)'; then
        return 0  # Suspicious variable before push
    fi

    # Pattern 4: Subshell or command substitution with push
    if echo "$cmd" | grep -qE '\$\([^)]*git[^)]*\)\s+push(\s|$|;|&|\|)'; then
        return 0
    fi

    # Pattern 5: Backtick command substitution
    if echo "$cmd" | grep -qE '`[^`]*git[^`]*`\s+push(\s|$|;|&|\|)'; then
        return 0
    fi

    return 1  # No git push found
}

# Check for git push patterns
if check_git_push "$TOOL_COMMAND"; then
    # Block the command
    echo '{"decision": "deny", "reason": "freecc collab mode: git push is not allowed. Review your changes and push manually."}'
    exit 2
fi

# Check for other dangerous patterns (shared with solo mode)
check_dangerous_patterns() {
    local cmd="$1"

    # rm -rf . or rm -rf *
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)rm\s+(-[^ ]*\s+)*-r[^ ]*f[^ ]*\s+(\.|/\*|\*)(\s|$|;|&|\|)'; then
        echo "rm -rf with dangerous target"
        return 0
    fi

    # git reset --hard
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*reset\s+--hard'; then
        echo "git reset --hard"
        return 0
    fi

    # git clean -fd
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*clean\s+-[^ ]*f[^ ]*d'; then
        echo "git clean -fd"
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

    # git push --force or git push --delete (for solo mode, but also checked in collab)
    if echo "$cmd" | grep -qE '(^|[;&|]|\s)(git|/[^ ]*git)\s+([^ ]*\s+)*push\s+[^|;]*--(force|delete)'; then
        echo "git push with --force or --delete"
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
