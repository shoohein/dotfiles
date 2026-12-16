#!/usr/bin/env bash
set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
# shellcheck source=dot_config/bash/devcontainer.bash disable=SC1091
source dot_config/bash/devcontainer.bash

tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp/home"
export PATH="$tmp/bin:$PATH"
mkdir -p "$HOME/.config/mise" "$tmp/bin"
touch "$HOME/.config/mise/config.toml"

# These stubs test the wrappers without Docker. They do not verify
# compatibility with the real Dev Container CLI or mise.
cat >"$tmp/bin/devcontainer" <<'EOF'
#!/usr/bin/env bash
if [[ $1 == exec ]]; then
  shift 3
  exec "$@"
fi
printf '%s\0' "$@"
EOF
cat >"$tmp/bin/mise" <<'EOF'
#!/usr/bin/env bash
[[ $3 == install ]] || exit 90
printf '%s\n' 'install failed' >&2
exit 23
EOF
chmod +x "$tmp/bin/devcontainer" "$tmp/bin/mise"

test_devup_defaults_to_chezmoi_source() {
  local -a args=(--dotfiles-repository https://example.test/dotfiles.git --dotfiles-install-command install.sh --additional-features '{}')
  # shellcheck disable=SC2088  # The CLI must receive a literal ~.
  printf '%s\0' up --dotfiles-target-path '~/.local/share/chezmoi' "${args[@]}" >"$tmp/expected"
  devup "${args[@]}" >"$tmp/actual"
  cmp "$tmp/expected" "$tmp/actual"
}

# The CLI treats camelCase and kebab-case as aliases, so supplying a
# default in the other spelling would pass the same option twice.
test_devup_forwards_explicit_options_without_adding_defaults() (
  for style in kebab camel; do
    if [[ $style == kebab ]]; then
      export DEVCONTAINER_DOTFILES_REPOSITORY=https://example.test/default.git
      args=(--dotfiles-repository=https://example.test/dotfiles.git --dotfiles-install-command custom.sh --dotfiles-target-path=/custom --additional-features='{}')
    else
      unset DEVCONTAINER_DOTFILES_REPOSITORY
      args=(--dotfilesRepository https://example.test/dotfiles.git --dotfilesInstallCommand=custom.sh --dotfilesTargetPath /custom --additionalFeatures '{}')
    fi
    args+=(--workspace-folder 'a b')
    printf '%s\0' up "${args[@]}" >"$tmp/expected"
    devup "${args[@]}" >"$tmp/actual"
    cmp "$tmp/expected" "$tmp/actual"
  done
)

test_devx_reports_install_failure_without_running_command() {
  local status=0
  devx touch "$tmp/unexpected" 2>"$tmp/stderr" || status=$?
  [[ $status == 23 && ! -e $tmp/unexpected ]]
  grep -qx 'install failed' "$tmp/stderr"
}

run_test() {
  printf 'Running %s\n' "$1"
  "$1"
}

run_test test_devup_defaults_to_chezmoi_source
run_test test_devup_forwards_explicit_options_without_adding_defaults
run_test test_devx_reports_install_failure_without_running_command
