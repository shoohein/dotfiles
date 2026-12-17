# Realm directory roots
export ATLAS_ROOT="${ATLAS_ROOT:-$HOME/atlas}"
export REPOS_ROOT="${REPOS_ROOT:-$HOME/repos}"
export WORKTREES_ROOT="${WORKTREES_ROOT:-$HOME/worktrees}"

# Interactive shells only
case $- in
  *i*) ;;
  *) return 0 ;;
esac

# Local executables
case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) export PATH="$HOME/.local/bin:$PATH" ;;
esac

# mise
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
fi

# Default editor
if command -v nvim >/dev/null 2>&1; then
  export EDITOR="nvim"
  export VISUAL="nvim"
elif command -v vi >/dev/null 2>&1; then
  export EDITOR="vi"
  export VISUAL="vi"
fi

# direnv
if command -v direnv >/dev/null 2>&1; then
  eval "$(direnv hook bash)"
fi

# fzf
if command -v fzf >/dev/null 2>&1; then
  eval "$(fzf --bash)"
fi

# yazi
if command -v yazi >/dev/null 2>&1; then
  y() {
    local tmp cwd
    tmp="$(mktemp -t "yazi-cwd.XXXXXX")"
    yazi "$@" --cwd-file="$tmp"
    if cwd="$(command cat -- "$tmp")" && [[ -n "$cwd" ]] && [[ "$cwd" != "$PWD" ]]; then
      builtin cd -- "$cwd" || return
    fi
    rm -f -- "$tmp"
  }
fi

# Starship prompt
if command -v starship >/dev/null 2>&1; then
  eval "$(starship init bash)"
fi

# Atuin history
if command -v atuin >/dev/null 2>&1; then
  eval "$(atuin init bash --disable-up-arrow)"
fi

# zoxide
# Keep last because starship and atuin rewrite PROMPT_COMMAND, and zoxide
# registers its directory-tracking hook there.
if command -v zoxide >/dev/null 2>&1; then
  eval "$(zoxide init bash)"
fi
