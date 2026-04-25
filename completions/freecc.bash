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
