# shellcheck shell=bash

export DEVCONTAINER_DOTFILES_INSTALL="${DEVCONTAINER_DOTFILES_INSTALL:-install.sh}"

alias devc='devcontainer'

devup() {
  local arg repository=1 installer=1 target=1 features=1
  local -a defaults=()

  for arg in "$@"; do
    case "$arg" in
      --) break ;;
      --help | --help=true | --version | --version=true)
        command devcontainer up "$@"
        return "$?"
        ;;
      --dotfiles-repository | --dotfiles-repository=* | --dotfilesRepository | --dotfilesRepository=*) repository=0 ;;
      --dotfiles-install-command | --dotfiles-install-command=* | --dotfilesInstallCommand | --dotfilesInstallCommand=*) installer=0 ;;
      --dotfiles-target-path | --dotfiles-target-path=* | --dotfilesTargetPath | --dotfilesTargetPath=*) target=0 ;;
      --additional-features | --additional-features=* | --additionalFeatures | --additionalFeatures=*) features=0 ;;
    esac
  done

  if ((repository)); then
    if [[ -z ${DEVCONTAINER_DOTFILES_REPOSITORY:-} ]]; then
      printf 'devup: set DEVCONTAINER_DOTFILES_REPOSITORY or pass --dotfiles-repository.\n' >&2
      return 2
    fi
    defaults+=(--dotfiles-repository "$DEVCONTAINER_DOTFILES_REPOSITORY")
  fi
  if ((installer)); then
    defaults+=(--dotfiles-install-command "$DEVCONTAINER_DOTFILES_INSTALL")
  fi
  if ((target)); then
    # shellcheck disable=SC2088  # Expand ~ in the container, not on the host.
    defaults+=(--dotfiles-target-path '~/.local/share/chezmoi')
  fi
  if ((features)); then
    defaults+=(--additional-features '{"ghcr.io/devcontainers-extra/features/mise:1":{}}')
  fi

  command devcontainer up "${defaults[@]}" "$@"
}

_devx_run_in_container() {
  local config="$HOME/.config/mise/config.toml" mise_env
  if [[ ! -f "$config" ]]; then
    printf 'devx: dotfiles did not provide %s\n' "$config" >&2
    return 1
  fi

  mise -C "$HOME" install --quiet >&2 || return
  mise_env=$(mise -C "$HOME" env --shell bash) || return
  eval "$mise_env" || return
  export CB_DEVCONTAINER=1
  exec "$@"
}

devx() {
  if (($# == 0)); then
    printf 'Usage: devx <command> [args...]\n' >&2
    return 2
  fi

  local remote_script
  remote_script=$(declare -f _devx_run_in_container) || return
  remote_script+=$'\n_devx_run_in_container "$@"'
  command devcontainer exec --workspace-folder "$PWD" bash -c "$remote_script" bash "$@"
}

devsh() {
  devx bash "$@"
}
