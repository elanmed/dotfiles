#!/bin/zsh

# fzf records whatever widget tab is bound to when it loads as its completion
# fallback, which is pop-forwards in vi-mode.zsh
export fzf_default_completion=expand-or-complete
source <(fzf --zsh)
# fzf also binds ^I in the keymap that is current when it loads, and here that is
# viins, since fzf only loads once a widget runs; hand tab back to pop-forwards
bindkey -M vicmd '^i' pop-forwards
bindkey -M viins '^i' pop-forwards
