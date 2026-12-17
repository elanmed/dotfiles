#!/bin/zsh

export BUN_INSTALL="$HOME/.bun"

export PATH="/usr/bin:$PATH"
export PATH="/usr/sbin:$PATH"
export PATH="/usr/local/sbin:$PATH"
export PATH="$HOME/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$HOME/.cargo/bin:$PATH"
export PATH="$HOME/.deno/bin:$PATH"
export PATH="$HOME/.bun/bin:$PATH"
export PATH="$HOME/.cargo/bin:$PATH"
export PATH="$HOME/go/bin:$PATH"
export PATH="$HOME/.dotfiles/neovim/.config/nvim/language_servers/node_modules/.bin:$PATH"
export PATH="$HOME/.dotfiles/neovim/.config/nvim/language_servers/lua-language-server-release/bin:$PATH"
export PATH="$HOME/.dotfiles/neovim/.fzf/bin:$PATH"

# https://github.com/junegunn/fzf#setting-up-shell-integration
[[ -n $commands[fzf] ]] &&
  lazy --widget "$HOME/.dotfiles/zsh/.config/zsh/fzf.zsh" \
    fzf-history-widget fzf-file-widget fzf-cd-widget fzf-completion

# https://tech.serhatteker.com/post/2019-12/remove-duplicates-in-path-zsh/
typeset -U path

if [[ -f "$HOME/.dotfiles/.desktop_env" ]] && [[ "$(<"$HOME/.dotfiles/.desktop_env")" == "headless" ]]; then
  export NVIM_CMD="nvim -u $HOME/.dotfiles/neovim/.config/nvim/barebones.lua"
else
  export NVIM_CMD="nvim"
fi

if [[ $_H_OS != "Darwin" ]] && [[ -f /usr/share/terminfo/w/wezterm || -f $HOME/.terminfo/w/wezterm ]]; then
  export TERM="wezterm"
fi
export EDITOR="$NVIM_CMD"
export VISUAL="$NVIM_CMD"
export MANPAGER="$NVIM_CMD +Man!"
export BAT_THEME="ansi"

if [[ $_H_OS == "Linux" ]]; then
  # https://superuser.com/a/613754
  export XDG_TEMPLATES_DIR="$HOME"
  export XDG_PUBLICSHARE_DIR="$HOME"
  export XDG_DOCUMENTS_DIR="$HOME"
  export XDG_MUSIC_DIR="$HOME"
  export XDG_PICTURES_DIR="$HOME"
  export XDG_VIDEOS_DIR="$HOME"
fi

# https://github.com/nvm-sh/nvm#git-install
export NVM_DIR="$HOME/.nvm"
[[ -s "$NVM_DIR/nvm.sh" ]] && lazy "$NVM_DIR/nvm.sh" nvm node npm npx
# nvm.sh is lazy, so its PATH entry has to be added here: children (tmux panes,
# editors, lasso) exec node straight from PATH instead of via these stubs
# (N) makes the glob expand to nothing when no version is installed, (n) sorts
# numerically so v26.15.0 beats v26.5.0 and [-1] is the newest
nvm_vers=("$NVM_DIR"/versions/node/*(Nn))
[[ -n $nvm_vers ]] && export PATH="${nvm_vers[-1]}/bin:$PATH"
unset nvm_vers

export ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE="fg=#969896"
