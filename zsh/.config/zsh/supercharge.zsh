# modified from:
# https://github.com/zap-zsh/supercharge/blob/e76f4e82d443706c2d9c8ab8e9633facbcdec768/supercharge.plugin.zsh

# completions
autoload -Uz compinit
zstyle ':completion:*' menu yes select
zstyle ':completion:*' matcher-list '' 'm:{a-zA-Z}={A-Za-z}' 'r:|=*' 'l:|=* r:|=*'
zmodload zsh/complist
_comp_options+=(globdots) # Include hidden files.

# compinit is deferred to the first completion: nothing at startup needs compdef
# and it costs ~10ms. vi-mode.zsh binds ^n/^p to menu-complete and
# reverse-menu-complete, so wrap the widgets rather than any one keybinding.
_lazy_compinit_load() {
  (( _compinit_loaded )) && return
  _compinit_loaded=1
  _zcd="$HOME/.zcompdump"
  _zcd_stale=("$_zcd"(N.mh+24))
  if [[ ! -e $_zcd || ${#_zcd_stale} -gt 0 ]]; then
    compinit
  else
    compinit -C
  fi
  unset _zcd _zcd_stale
  # bun's completions end in compdef, so they can only load once compinit has run
  [[ -s "$HOME/.bun/_bun" ]] && source "$HOME/.bun/_bun"
}
# compinit re-registers both names as completion widgets, so the dispatch below
# lands on the real one once it has run
menu-complete() { _lazy_compinit_load; zle menu-complete }
reverse-menu-complete() { _lazy_compinit_load; zle reverse-menu-complete }
zle -N menu-complete
zle -N reverse-menu-complete

unsetopt BEEP
setopt AUTO_CD
setopt GLOB_DOTS
setopt MENU_COMPLETE
setopt EXTENDED_GLOB
setopt APPEND_HISTORY

HISTFILE="$HOME/.zsh_history"
HISTSIZE=10000
SAVEHIST=10000

# Colors
autoload -Uz colors && colors

# bindings
bindkey '^[^?' backward-kill-word # Alt + Backspace to delete a whole word.
