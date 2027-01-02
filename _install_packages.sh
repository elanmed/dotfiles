#!/bin/bash
# set -euo pipefail
source "$HOME/.dotfiles/_helpers.sh"

[[ $# -ne 2 ]] && h_throw_error "usage: ./_install_packages.sh <package_manager> <desktop_env>"
package_manager="$1"
desktop_env="$2"

base_packages=(
  "stow"
  "shfmt"
  "tmux"
  "fzf"
  "golang"
  "lazygit"
  "podman"
  "git-delta"
)

linux_packages=(
  "xclip"
  "unzip"
)

mate_packages=(
  "wmctrl"
  "rofi"
  "keyd"
  "xinput"
  "flatpak"
  "gnome-software"
  "gnome-software-plugin-flatpak"
  "xss-lock"
)

gnome_packages=()
macos_packages=("universal-ctags")
headless_packages=()

install_packages() {
  local package
  for package in "$@"; do
    h_install_package "$package_manager" "$package" || return 1
  done
}

case "$desktop_env" in
  "gnome")
    install_packages "${base_packages[@]}" "${linux_packages[@]}" "${gnome_packages[@]}" || exit 1
    ;;
  "mate")
    install_packages "${base_packages[@]}" "${linux_packages[@]}" "${mate_packages[@]}" || exit 1
    ;;
  "headless")
    install_packages "${base_packages[@]}" "${linux_packages[@]}" || exit 1
    ;;
  "macos")
    install_packages "${base_packages[@]}" "${macos_packages[@]}" || exit 1
    ;;
  *)
    h_throw_error "invalid desktop env: $desktop_env"
    ;;
esac
