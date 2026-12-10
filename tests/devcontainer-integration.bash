#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
export DEVCONTAINER_WRAPPER="$repo/dot_config/bash/devcontainer.bash"
unset DEVCONTAINER_DOTFILES_INSTALL
# shellcheck source=dot_config/bash/devcontainer.bash disable=SC1091
source "$DEVCONTAINER_WRAPPER"

tmp=$(mktemp -d)
workspace="$tmp/project"
snapshot="$workspace/dotfiles"

cleanup() {
  local container_id
  while IFS= read -r container_id; do
    docker rm -f "$container_id" >/dev/null || true
  done < <(docker ps -aq --filter "label=devcontainer.local_folder=$workspace")
  rm -rf -- "$tmp"
}
trap cleanup EXIT

prepare_fixture() {
  mkdir -p "$workspace/.devcontainer" "$snapshot"
  printf '%s\n' '{"image":"mcr.microsoft.com/devcontainers/base:ubuntu-24.04","remoteUser":"vscode"}' \
    >"$workspace/.devcontainer/devcontainer.json"

  # Use the checkout under test instead of cloning the public default branch.
  # The container user needs write access to initialize this chezmoi source.
  git -C "$repo" ls-files -z --cached --others --exclude-standard |
    tar -C "$repo" -cf - --null -T - |
    tar -C "$snapshot" -xf -
  # The private Pi config is not needed for these credential-free checks.
  printf '\n.pi/agent\n' >>"$snapshot/.chezmoiignore"
  chmod a+w "$snapshot"
}

test_devup_applies_checkout_dotfiles() {
  devup --dotfiles-repository /workspaces/project/dotfiles \
    --dotfiles-target-path /workspaces/project/dotfiles
  # shellcheck disable=SC2016  # Expand HOME in the container.
  devcontainer exec --workspace-folder "$workspace" bash -c '
    cmp "$HOME/.config/bash/devcontainer.bash" /workspaces/project/dotfiles/dot_config/bash/devcontainer.bash
  '
}

test_devx_runs_neovim_and_preserves_exit_code() {
  devx nvim --version >"$tmp/nvim-version"
  if ! grep -m1 '^NVIM v' "$tmp/nvim-version"; then
    printf 'Expected devx nvim --version to report a Neovim version.\n' >&2
    head -n 10 "$tmp/nvim-version" >&2
    return 1
  fi

  local status=0
  devx bash -c 'exit 27' || status=$?
  if ((status != 27)); then
    printf 'Expected devx to return 27, got %d.\n' "$status" >&2
    return 1
  fi
}

test_devsh_opens_workspace_terminal_and_loads_dotfiles() {
  cat >"$tmp/check-pty.bash" <<'EOF'
#!/usr/bin/env bash
set -e
source "$DEVCONTAINER_WRAPPER"
devsh -ic '
  if [[ ! -t 0 || ! -t 1 ]]; then
    printf "devsh did not open a terminal.\n" >&2
    exit 1
  fi
  if [[ $PWD != /workspaces/project ]]; then
    printf "devsh opened in %s instead of /workspaces/project.\n" "$PWD" >&2
    exit 1
  fi
  type devx >/dev/null
'
EOF
  local -x DEVCONTAINER_PTY_SCRIPT="$tmp/check-pty.bash"
  # shellcheck disable=SC2016  # Expand in the PTY shell.
  if ! TERM=xterm script -q -e -E never -c 'bash "$DEVCONTAINER_PTY_SCRIPT"' /dev/null \
    </dev/null >"$tmp/pty.log" 2>&1; then
    tail -n 50 "$tmp/pty.log" >&2
    return 1
  fi
}

run_test() {
  printf 'Running %s\n' "$1"
  "$1"
}

prepare_fixture
cd -- "$workspace"
run_test test_devup_applies_checkout_dotfiles
run_test test_devx_runs_neovim_and_preserves_exit_code
run_test test_devsh_opens_workspace_terminal_and_loads_dotfiles
