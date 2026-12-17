#!/bin/bash
# set -euo pipefail
source "$HOME/.dotfiles/_helpers.sh"

usage="usage: ./bootstrap.sh -p {brew,dnf,apt} -d {mate,gnome,macos,headless}"
gui_desktop_envs=("gnome" "mate" "macos")
desktop_envs=("${gui_desktop_envs[@]}" "headless")
package_managers=("brew" "dnf" "apt")

package_manager=""
desktop_env=""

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

if ! h_array_includes "$desktop_env" "${desktop_envs[@]}"; then
  h_echo error "$usage"
  exit 1
fi

if ! h_array_includes "$package_manager" "${package_managers[@]}"; then
  h_echo error "$usage"
  exit 1
fi

h_echo doing "writing $desktop_env to .desktop_env"
echo "$desktop_env" >"$HOME/.dotfiles/.desktop_env"

h_echo doing "setting up installed_packages log"
if [[ -e "$HOME/.dotfiles/installed_packages" ]]; then
  h_echo doing "backing up current log"
  cp "$HOME/.dotfiles/installed_packages" "$HOME/.dotfiles/installed_packages_prev"
fi
printf '' >"$HOME/.dotfiles/installed_packages"

h_echo doing "initializing submodules"
git -C "$HOME/.dotfiles" submodule --quiet init
git -C "$HOME/.dotfiles" submodule update -q
git -C "$HOME/.dotfiles" submodule foreach --quiet "bash -c 'source $HOME/.dotfiles/_helpers.sh && h_update_submodule'"

h_install_package "$package_manager" zsh

if ! h_string_includes "$SHELL" "zsh"; then
  h_echo doing "setting the default shell to zsh"
  chsh -s "$(command -v zsh)"
  h_echo noop "exiting early, log out and re-run the script"
  exit 0
fi

source "$HOME/.dotfiles/_install_packages.sh" "$package_manager" "$desktop_env"
source "$HOME/.dotfiles/_stow.sh" "$desktop_env" stow

if h_array_includes "$desktop_env" "${gui_desktop_envs[@]}"; then
  h_echo doing "bootstrapping fonts"
  if [[ "$(uname -s)" == "Linux" ]]; then
    fc-cache -f
  else
    mkdir -p "$HOME/Library/Fonts"
    for font_dir in "$HOME/.dotfiles/fonts/.local/share/fonts/"*; do
      [[ -e $font_dir ]] || continue
      cp -r "$font_dir" "$HOME/Library/Fonts/" || h_throw_error "failed to copy $font_dir"
    done
  fi

  h_echo doing "fetching terminfo"
  tempfile=$(mktemp)
  curl -fso "$tempfile" "https://raw.githubusercontent.com/wezterm/wezterm/main/termwiz/data/wezterm.terminfo" &&
    tic -x -o "$HOME/.terminfo" "$tempfile"
  terminfo_status=$?
  rm -f "$tempfile"
  [[ $terminfo_status -eq 0 ]] || h_throw_error "failed to install the wezterm terminfo entry"
fi

# h_install_package "$package_manager" wezterm

if h_is_macos; then
  h_echo doing "initializing the podman machine"
  podman machine init podman-machine-default >/dev/null
  podman machine start podman-machine-default >/dev/null
fi

h_echo doing "initializing nvm"
source "$HOME/.nvm/nvm.sh" --no-use
nvm_log=$(mktemp)
nvm install node >/dev/null 2>"$nvm_log" || {
  cat "$nvm_log" >&2
  rm -f "$nvm_log"
  h_throw_error "failed to install node"
}
rm -f "$nvm_log"

h_echo doing "installing pnpm"
npm install -g --silent pnpm@latest-11

h_echo doing "install bun"
# bun appends to ~/.zshrc on every install, and ~/.zshrc is a stow symlink to the
# repo: snapshot and restore it instead of chmod-ing (which root ignores)
zshrc_snapshot=$(mktemp)
[[ -e "$HOME/.zshrc" ]] && cp "$HOME/.zshrc" "$zshrc_snapshot"
restore_zshrc() { [[ -s $zshrc_snapshot ]] && cp "$zshrc_snapshot" "$HOME/.zshrc"; }
bun_install_log=$(mktemp)
bun_installer=$(mktemp)
if ! curl -fsSL https://bun.com/install -o "$bun_installer"; then
  rm -f "$zshrc_snapshot" "$bun_install_log" "$bun_installer"
  h_echo error "failed to download the bun installer"
  exit 1
fi
bash "$bun_installer" >/dev/null 2>"$bun_install_log"
bun_install_status=$?
restore_zshrc
if [[ $bun_install_status -ne 0 ]]; then
  cat "$bun_install_log" >&2
  rm -f "$zshrc_snapshot" "$bun_install_log" "$bun_installer"
  h_echo error "failed to install bun"
  exit 1
fi
rm -f "$bun_install_log" "$bun_installer"
export PATH="$HOME/.bun/bin:$PATH"
restore_zshrc
rm -f "$zshrc_snapshot"

h_echo doing "installing lasso deps"
pnpm --prefix "$HOME/.dotfiles/lasso/.local/lib/lasso" install --silent --yes

h_echo doing "generating vim-js manifest"
npm --prefix "$HOME/.dotfiles/neovim/.local/lib/vim-js" run gen-manifest chrome >/dev/null

h_echo doing "bootstrapping neovim"
bash "$HOME/.dotfiles/neovim/.config/nvim/bootstrap.sh" -p "$package_manager" -d "$desktop_env" ||
  h_throw_error "failed to bootstrap neovim"

if [[ -e "$HOME/.dotfiles/installed_packages_prev" ]]; then
  h_echo doing "diffing prev log and current log"
  diff "$HOME/.dotfiles/installed_packages_prev" "$HOME/.dotfiles/installed_packages"
fi

h_echo doing "compiling zsh files for faster startup"
zsh_files=(
  "$HOME/.dotfiles/_helpers.sh"
  "$HOME/.zcompdump"
  "$HOME/.dotfiles/zsh/.zsh/zsh-autosuggestions/zsh-autosuggestions.zsh"
  "$HOME/.dotfiles/zsh/.zsh/zsh-z/zsh-z.plugin.zsh"
  "$HOME/.dotfiles/zsh/.zsh/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
)
for file in "$HOME/.dotfiles/zsh/.config/zsh/"*.zsh; do
  zsh_files+=("$file")
done

for file in "${zsh_files[@]}"; do
  [[ -f $file ]] || continue
  zsh -c 'zcompile "$1"' zsh "$file" >/dev/null || h_echo error "failed to compile $file"
done
