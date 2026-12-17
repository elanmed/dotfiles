#!/bin/bash
source "$HOME/.dotfiles/_helpers.sh"

[[ $# -ne 1 ]] && h_throw_error "usage: ./_stow.sh <desktop_env>"
desktop_env="$1"

gui_desktop_dirs=("fonts" "wezterm")
base_dirs=("containers" "git" "lazygit" "lasso" "neovim" "nvm" "scripts" "tmux" "zsh" "matt-skills")

run_stow() {
  for dir in "$@"; do
    h_echo doing "running 'stow --restow $dir'"
    stow --restow --dir "$HOME/.dotfiles" "$dir" || h_throw_error "failed to stow $dir"
  done
}

case "$desktop_env" in
  "gnome")
    run_stow "${base_dirs[@]}" "${gui_desktop_dirs[@]}" "gnome"
    ;;
  "mate")
    run_stow "${base_dirs[@]}" "${gui_desktop_dirs[@]}" "mate"

    h_echo doing "symlinking keyd conf"
    sudo mkdir -p /etc/keyd || h_throw_error "failed to create /etc/keyd"
    sudo ln -sf "$HOME/.dotfiles/keyd/etc/keyd/default.conf" /etc/keyd/default.conf ||
      h_throw_error "failed to symlink keyd conf"
    ;;
  "headless")
    run_stow "${base_dirs[@]}"
    ;;
  "macos")
    run_stow "${base_dirs[@]}" "${gui_desktop_dirs[@]}" "macos"
    ;;
  *)
    h_throw_error "invalid desktop env: $desktop_env"
    ;;
esac
