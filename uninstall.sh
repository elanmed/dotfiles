#!/bin/bash
# set -euo pipefail
source "$HOME/.dotfiles/_helpers.sh"

usage="usage: ./uninstall.sh -p brew|dnf|apt -d mate|gnome|macos|headless"
package_manager=""
desktop_env=""
# removing these breaks the machine: zsh is the login shell, podman holds the
# container machine
protected_packages=("zsh" "podman")

while [[ $# -gt 0 ]]; do
  case "$1" in
    -p)
      if [[ -z ${2:-} ]]; then
        h_echo error "$usage"
        exit 1
      fi
      package_manager="$2"
      shift 2
      ;;
    -d)
      if [[ -z ${2:-} ]]; then
        h_echo error "$usage"
        exit 1
      fi
      desktop_env="$2"
      shift 2
      ;;
    *)
      h_echo error "$usage"
      exit 1
      ;;
  esac
done

if [[ -z $package_manager ]] || [[ -z $desktop_env ]]; then
  h_echo error "$usage"
  exit 1
fi

if ! h_array_includes "$package_manager" "brew" "dnf" "apt"; then
  h_echo error "invalid package manager: $package_manager (expected brew, dnf, or apt)"
  exit 1
fi

if ! h_array_includes "$desktop_env" "mate" "gnome" "macos" "headless"; then
  h_echo error "invalid desktop env: $desktop_env (expected mate, gnome, macos, or headless)"
  exit 1
fi

if [[ ! -f "$HOME/.dotfiles/installed_packages" ]]; then
  h_echo error "installed_packages log does not exist"
  exit 1
fi

source "$HOME/.dotfiles/_stow.sh" "$desktop_env" unstow

h_echo doing "removing local tooling"
rm -rf \
  "$HOME/.local/bin/nvim" \
  "$HOME/.local/share/nvvm" \
  "$HOME/.dotfiles/neovim/.config/nvim/language_servers/node_modules" \
  "$HOME/.dotfiles/neovim/.config/nvim/language_servers/lua-language-server-release"
rm -f "$HOME/.dotfiles/zsh/.config/zsh/"*.zwc "$HOME/.zcompdump" "$HOME/.zcompdump.zwc"

failed=0
remaining=()
while IFS= read -r package; do
  [[ -z $package ]] && continue
  if h_array_includes "$package" "${protected_packages[@]}"; then
    h_echo noop "skipping protected package $package"
    remaining+=("$package")
    continue
  fi
  h_uninstall_package "$package_manager" "$package" </dev/null || failed=1
done <"$HOME/.dotfiles/installed_packages"

printf '' >"$HOME/.dotfiles/installed_packages"
for package in "${remaining[@]}"; do
  echo "$package" >>"$HOME/.dotfiles/installed_packages"
done

exit "$failed"
