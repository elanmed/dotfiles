#!/bin/bash
source "$HOME/.dotfiles/_helpers.sh"

[[ $# -ne 2 ]] && h_throw_error "usage: ./_stow.sh <desktop_env> <stow|unstow>"
desktop_env="$1"
action="$2"

if ! h_array_includes "$action" "stow" "unstow"; then
  h_throw_error "invalid action: $action (expected stow or unstow)"
fi

gui_desktop_dirs=("fonts" "wezterm")
base_dirs=("containers" "git" "lazygit" "lasso" "neovim" "nvm" "scripts" "tmux" "zsh" "matt-skills")

run_stow() {
  for dir in "$@"; do
    if [[ $action == "unstow" ]]; then
      h_echo doing "running 'stow --delete $dir'"
      stow --delete --dir "$HOME/.dotfiles" "$dir" || h_throw_error "failed to unstow $dir"
    else
      h_echo doing "running 'stow --restow $dir'"
      stow --restow --dir "$HOME/.dotfiles" "$dir" || h_throw_error "failed to stow $dir"
    fi
  done
}

case "$desktop_env" in
  "gnome")
    run_stow "${base_dirs[@]}" "${gui_desktop_dirs[@]}" "gnome"
    ;;
  "mate")
    run_stow "${base_dirs[@]}" "${gui_desktop_dirs[@]}" "mate"

    if [[ $action == "unstow" ]]; then
      h_echo doing "removing keyd conf"
      sudo rm -f /etc/keyd/default.conf || h_throw_error "failed to remove /etc/keyd/default.conf"
    else
      h_echo doing "symlinking keyd conf"
      sudo mkdir -p /etc/keyd || h_throw_error "failed to create /etc/keyd"
      sudo ln -sf "$HOME/.dotfiles/keyd/etc/keyd/default.conf" /etc/keyd/default.conf ||
        h_throw_error "failed to symlink keyd conf"
    fi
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
