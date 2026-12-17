#!/bin/bash
# set -euo pipefail

export _H_OS="$(uname -s)"
export red='\033[0;31m'
export blue='\033[0;34m'
export green='\033[0;32m'
export purple='\033[0;35m'
export no_color='\033[0m'

# usage: h_echo <mode> <message>
h_echo() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_echo <mode> <message>"

  case "$1" in
    "error")
      printf "%b%s%b\n" "${red}" "$2" "${no_color}" >&2
      ;;
    "query")
      printf "%b%s%b\n" "${green}" "$2" "${no_color}"
      ;;
    "noop")
      printf "%b%s%b\n" "${blue}" "$2" "${no_color}"
      ;;
    "doing")
      printf "%b%s%b\n" "${purple}" "$2" "${no_color}"
      ;;
    *)
      h_throw_error "invalid h_echo mode: $1"
      ;;
  esac
}

# usage: h_run_quiet <description> <command> [args...]
# keeps stdout and stderr to itself on success, replays stderr on failure
h_run_quiet() {
  [[ $# -lt 2 ]] && h_throw_error "usage: h_run_quiet <description> <command> [args...]"

  local description=$1
  shift
  local log
  log=$(mktemp)
  "$@" >/dev/null 2>"$log"
  local status=$?
  if [[ $status -ne 0 ]]; then
    cat "$log" >&2
    h_echo error "failed to $description"
  fi
  rm -f "$log"
  return "$status"
}

# usage: h_resolve_package <package_manager> <canonical_name>
h_resolve_package() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_resolve_package <package_manager> <canonical_name>"

  case "$1:$2" in
    dnf:fd | apt:fd)
      echo "fd-find"
      ;;
    apt:nc)
      echo "netcat-openbsd"
      ;;
    brew:nc)
      echo "netcat"
      ;;
    dnf:nc)
      echo "nmap-ncat"
      ;;
    brew:bats)
      echo "bats-core"
      ;;
    brew:golang)
      echo "go"
      ;;
    *)
      echo "$2"
      ;;
  esac
}

# usage: h_has_package <package_manager> <package>
h_has_package() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_has_package <package_manager> <package>"

  local pkg
  pkg=$(h_resolve_package "$1" "$2") || return 1

  case "$1" in
    brew)
      brew list "$pkg" >/dev/null 2>&1
      ;;
    dnf)
      rpm -q "$pkg" >/dev/null 2>&1
      ;;
    apt)
      dpkg -s "$pkg" >/dev/null 2>&1
      ;;
  esac
}

# usage: h_install_package <package_manager> <package>
h_install_package() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_install_package <package_manager> <package>"

  local pkg installOutput status
  pkg=$(h_resolve_package "$1" "$2") || return 1

  if h_has_package "$1" "$2"; then
    h_echo noop "already has $pkg"
    h_post_install "$1" "$2"
    return
  fi

  case "$2" in
    lazygit)
      if command -v lazygit >/dev/null 2>&1; then
        h_echo noop "already has $pkg"
        return 0
      fi
      h_echo doing "installing $pkg"
      h_run_quiet "install lazygit" env GOTOOLCHAIN=auto go install github.com/jesseduffield/lazygit@latest || return
      echo "$pkg" >>"$HOME/.dotfiles/installed_packages"
      return 0
      ;;
    fzf)
      if command -v fzf >/dev/null 2>&1; then
        h_echo noop "already has $pkg"
        return 0
      fi
      h_echo doing "installing $pkg"
      h_run_quiet "install fzf" bash "$HOME/.dotfiles/neovim/.fzf/install" --bin || return
      echo "$pkg" >>"$HOME/.dotfiles/installed_packages"
      return 0
      ;;
  esac

  h_echo doing "installing $pkg"

  case "$1" in
    brew)
      installOutput=$(brew install "$pkg" 2>&1)
      ;;
    dnf)
      installOutput=$(sudo dnf install "$pkg" -y 2>&1)
      ;;
    apt)
      installOutput=$(sudo apt-get install "$pkg" -y 2>&1)
      ;;
    *)
      h_echo error "unknown package manager: $1"
      return 1
      ;;
  esac
  status=$?

  # package managers write most of their output to stderr too
  if [[ $status -ne 0 ]]; then
    echo "$installOutput" >&2
    h_echo error "failed to install $pkg"
    return "$status"
  fi

  echo "$pkg" >>"$HOME/.dotfiles/installed_packages"
  h_post_install "$1" "$2"
}

# usage: h_post_install <package_manager> <package_name>
# handles post-install steps like symlinking renamed binaries (e.g. apt's fdfind → fd)
h_post_install() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_post_install <package_manager> <package_name>"

  local target binary
  case "$1:$2" in
    apt:fd)
      target=fd
      binary=$(command -v fdfind)
      ;;
    apt:bat)
      target=bat
      binary=$(command -v batcat)
      ;;
    *)
      return 0
      ;;
  esac

  if [[ -z $binary ]]; then
    h_echo error "cannot find the $2 binary to link as $target"
    return 1
  fi

  mkdir -p "$HOME/.local/bin"
  ln -sf "$binary" "$HOME/.local/bin/$target"
}

# usage: h_uninstall_package <package_manager> <package>
h_uninstall_package() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_uninstall_package <package_manager> <package>"

  local pkg
  pkg=$(h_resolve_package "$1" "$2") || return 1

  if h_has_package "$1" "$2"; then
    h_echo doing "uninstalling $pkg"

    case "$1" in
      brew)
        h_run_quiet "uninstall $pkg" brew uninstall "$pkg" || return
        ;;
      dnf)
        h_run_quiet "uninstall $pkg" sudo dnf remove "$pkg" -y || return
        ;;
      apt)
        h_run_quiet "uninstall $pkg" sudo apt-get remove "$pkg" -y || return
        ;;
      *)
        h_echo error "unknown package manager: $1"
        return 1
        ;;
    esac

    h_post_uninstall "$1" "$2"
    return
  fi

  # lazygit comes from `go install` and fzf from its own installer, so $1
  # cannot remove them; tell the user to follow those instructions instead
  case "$2" in
    lazygit | fzf)
      if command -v "$2" >/dev/null 2>&1; then
        h_echo noop "$pkg was not installed by $1; see the $2 uninstall instructions"
        return 0
      fi
      ;;
  esac

  h_echo noop "does not have $pkg"
}

# usage: h_post_uninstall <package_manager> <package_name>
# undoes the h_post_install symlinks
h_post_uninstall() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_post_uninstall <package_manager> <package_name>"

  local target
  case "$1:$2" in
    apt:fd)
      target=fd
      ;;
    apt:bat)
      target=bat
      ;;
    *)
      return 0
      ;;
  esac

  rm -f "$HOME/.local/bin/$target"
}

# usage: h_throw_error <error_message>
# aborts the shell it runs in (the script, or the command substitution's subshell);
# in an interactive top-level shell it only returns non-zero, since fns.zsh calls
# these helpers from the prompt
h_throw_error() {
  if [[ $# -ne 1 ]]; then
    printf "%b\n" "${red}usage: h_throw_error <error_message>${no_color}" >&2
  else
    h_echo error "$1"
  fi

  # `$-` holds the shell's option flags: an `i` means interactive, and only a
  # top-level interactive shell (subshell depth 0) must survive the error
  if [[ $- == *i* && ${BASH_SUBSHELL:-${ZSH_SUBSHELL:-0}} -eq 0 ]]; then
    return 1
  fi
  exit 1
}

# usage: h_array_includes <needle> <items...>
h_array_includes() {
  [[ $# -lt 2 ]] && h_throw_error "usage: h_array_includes <needle> <items...>"

  local needle="$1"
  shift # remove the first argument
  local array=("$@")
  local item

  for item in "${array[@]}"; do
    if [[ $item == "$needle" ]]; then
      return 0
    fi
  done
  return 1
}

# usage: h_string_includes <string> <substring>
h_string_includes() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_string_includes <string> <substring>"

  if [[ $1 == *"$2"* ]]; then
    return 0
  else
    return 1
  fi
}

# usage: h_update_submodule
h_update_submodule() {
  git checkout -b master origin/master >/dev/null 2>&1 || git checkout master >/dev/null 2>&1
  git fetch origin master -q
  if [[ "$(git rev-parse HEAD)" != "$(git rev-parse origin/master)" ]]; then
    git pull -q origin master
    h_echo doing "updated submodule $sm_path"
  else
    h_echo noop "submodule $sm_path is up to date"
  fi
}

h_is_podman() {
  if [[ -f /run/.containerenv ]]; then
    return 0
  else
    return 1
  fi
}

h_is_macos() {
  [[ $_H_OS == "Darwin" ]]
}

# usage: h_require_root_env <command_name>
h_require_root_env() {
  [[ $# -ne 1 ]] && h_throw_error "usage: h_require_root_env <command_name>"

  if h_is_podman; then
    h_throw_error "$1 should only be used in a root environment"
  fi
}

h_set_wezterm_user_var() {
  [[ $# -ne 2 ]] && h_throw_error "usage: h_set_wezterm_user_var <key> <value>"

  printf "\033]1337;SetUserVar=%s=%s\007" "$1" $(printf '%s' "$2" | base64)
  # printf "\033]1337;SetUserVar=%s=%s\007" "LASSO_ACTIVE" $(echo -n "true" | base64)
}

# loader -> the names it stubbed; must be an assoc array, otherwise zsh
# evaluates the subscript arithmeticly and chokes on a non-numeric loader
typeset -gA _lazy_stubs

# usage: lazy <loader> <name>...
# usage: lazy --widget <loader> <widget>...
# defers running <loader> until one of <name>s is first used, then replaces the
# stub with the real thing and re-runs it. <loader> is a file to source, or a
# command whose output is sourced. --widget also registers each name as a zle
# widget, since zle only calls functions in its own widget table
lazy() {
  local widgets
  if [[ $1 == --widget ]]; then
    widgets=1
    shift
  fi
  local loader=$1
  shift
  _lazy_stubs[$loader]=$*
  local name
  for name in "$@"; do
    # (q) quotes the values into the stub body, so loaders and names with
    # spaces or glob characters survive being written back out as source
    functions[$name]="_lazy_run ${(q)loader} ${(q)name} \"\$@\""
    [[ -n $widgets ]] && zle -N $name
  done
}

_lazy_run() {
  local loader=$1 name=$2
  shift 2
  # {=} splits the stored name list into separate arguments
  unfunction ${=_lazy_stubs[$loader]}
  unset "_lazy_stubs[$loader]"
  if [[ -f $loader ]]; then
    source $loader
  else
    # {=} splits the loader, so "fzf --zsh" runs as command + args
    source <(${=loader})
  fi
  $name "$@"
}
