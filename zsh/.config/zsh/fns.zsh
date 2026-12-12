#!/bin/zsh

# https://unix.stackexchange.com/a/310553
setopt +o nomatch
unalias ls 2>/dev/null
ls() {
  if [[ $_H_OS == "Linux" ]]; then
    command ls --color=auto -A "$@"
  else
    command ls -G -A "$@"
  fi
}

lsa() {
  if [[ $_H_OS == "Linux" ]]; then
    command ls -a --color=tty --group-directories-first
  else
    command ls -a --color=tty
  fi
}

unalias z
# need `function`
# https://github.com/ohmyzsh/ohmyzsh/issues/6723#issue-313463147
function z {
  local before="$PWD"
  zshz "$@"
  if [[ $before == $PWD ]]; then
    h_echo "error" "Did not change dirs"
    return 1
  fi
  ls
}

cd() {
  local before="$PWD"
  builtin cd "$@"
  if [[ $before == $PWD ]] && return 1;
  ls
}

copy() {
  if h_is_macos; then
    pbcopy
  else
    xclip -selection clipboard
  fi
}

abspath() {
  local abs_path="$(realpath "$1")"
  echo "$abs_path" | copy
  echo "$abs_path"
}

cb() {
  local branch="$(git symbolic-ref HEAD | cut -d '/' -f 3)"
  echo "$branch" | copy
}

# misc
# https://gist.github.com/SheldonWangRJT/8d3f44a35c8d1386a396b9b49b43c385#solution
gif() {
  GIF_FILE="$1.gif"
  ffmpeg -i "$1" -pix_fmt rgb8 -r 10 "$GIF_FILE"
  gifsicle --optimize=3 "$GIF_FILE" --output "$GIF_FILE"
}

killp() {
  kill -9 "$(lsof -t -i:$1)"
}

cbuild() {
  if [[ $1 != "ubuntu" ]] && [[ $1 != "fedora" ]] && [[ $1 != "pebble" ]]; then
    h_echo error "usage: cbuild {ubuntu,fedora,pebble}"
    exit 1
  fi

  h_require_root_env "cbuild"
  if h_is_macos; then
    podman machine start 2>/dev/null
  fi
  podman build --tag "$1-container" --no-cache "$HOME/.dotfiles/containers/.containerfiles/$1"
  podman image prune --force
}

crun() {
  if [[ -z $1 ]]; then
    h_echo error "usage: crun <directory> {ubuntu,fedora} [command...]"
    exit 1
  fi

  if [[ $2 != "ubuntu" ]] && [[ $2 != "fedora" ]] && [[ $2 != "pebble" ]]; then
    h_echo error "usage: crun <directory> {ubuntu,fedora,pebble} [command...]"
    exit 1
  fi

  h_require_root_env "crun"

  if h_is_macos; then
    podman machine start >/dev/null 2>&1
  fi

  if h_is_macos; then
    paste_cmd="pbpaste"
    copy_cmd="pbcopy"
  else
    paste_cmd="xclip -selection clipboard -o"
    copy_cmd="xclip -selection clipboard -in"
  fi

  paste_fifo=$(mktemp -u /tmp/paste-fifo.XXXXXX)
  rm -f "$paste_fifo"
  mkfifo "$paste_fifo"
  node "$HOME/.dotfiles/lasso/.local/lib/lasso/scripts/paste-server.ts" "$paste_cmd" >"$paste_fifo" &
  paste_server_pid="$!"
  read -r PASTE_PORT <"$paste_fifo"
  rm -f "$paste_fifo"

  copy_fifo=$(mktemp -u /tmp/copy-fifo.XXXXXX)
  rm -f "$copy_fifo"
  mkfifo "$copy_fifo"
  node "$HOME/.dotfiles/lasso/.local/lib/lasso/scripts/copy-server.ts" "$copy_cmd" >"$copy_fifo" &
  copy_server_pid="$!"
  read -r COPY_PORT <"$copy_fifo"
  rm -f "$copy_fifo"

  trap "kill $paste_server_pid $copy_server_pid 2>/dev/null" EXIT INT TERM

  local workspace="/$(basename "$(realpath "$1")")"
  local dir="$1"
  local distro="$2"
  shift 2
  local cmd=("$@")
  [[ ${#cmd[@]} -eq 0 ]] && cmd=("zsh")

  local podman_args=(
    # keep stdin open to enable typing commands into the container
    --interactive
    # allocate a pseudo-terminal, enabling colors, line editing, and ctrl-c
    --tty
    # delete the container's file system on exit (non-mounted volumes)
    --rm
    # disable SELinux so the container can read/write mounted volumes
    --security-opt label=disable
    # cd "$workspace" on load
    --workdir "/mounted/$workspace"
    # bind the host dir on the left of the : to the container dir on the right side of the :
    --volume "$HOME/.dotfiles/.env:/root/.dotfiles/.env:ro"
    --volume "$(realpath "$dir"):/mounted/$workspace"
    --volume "$HOME/.dotfiles/lasso/.config/lasso:/root/.config/lasso"
    --volume "$HOME/.dotfiles/lasso/.local/state/lasso:/root/.local/state/lasso"
    --volume "$HOME/.dotfiles/lasso/.local/share/lasso:/root/.local/share/lasso"
    --volume "$HOME/.dotfiles/matt-skills/.agents:/root/.agents"
    --volume /tmp/.X11-unix:/tmp/.X11-unix:ro

    --env LASSO_EDIT='printf "\033]1337;SetUserVar=%s=%s\007" "LASSO_ACTIVE" "$(echo -n "false" | base64)"
edit_cmd="nvim -u $HOME/.dotfiles/neovim/.config/nvim/container.lua -c \"normal! G\$\" -c startinsert! __FILE__"
tmux split-window -v -l 10 "$edit_cmd; tmux wait-for -S lasso-edit" && tmux wait-for lasso-edit
printf "\033]1337;SetUserVar=%s=%s\007" "LASSO_ACTIVE" "$(echo -n "true" | base64)"'
    --env LASSO_HISTORY='nvim -u "$HOME/.dotfiles/neovim/.config/nvim/container.lua" -c "normal! G$" __FILE__'
    --env LASSO_CLIPBOARD_PASTE="nc --recv-only host.docker.internal $PASTE_PORT"
    --env COPY_PORT="$COPY_PORT"
    --env PASTE_PORT="$PASTE_PORT"
    --env TERM=xterm-256color
    --env DISPLAY="$DISPLAY"
  )

  podman run "${podman_args[@]}" \
    "$distro-container" \
    zsh -ic 'exec tmux -f /root/.dotfiles/tmux/.config/tmux/container.conf new-session -A -s lasso "$@"' zsh "${cmd[@]}"
}

sub_remove() {
  local name="$1"
  [[ -z $name ]] && {
    h_echo error "usage: sub_remove <path>"
    exit 1
  }

  [[ -d ".git/modules/$name" ]] || {
    h_echo error "module data not found: .git/modules/$name"
    exit 1
  }

  git submodule deinit --force "$name" || return 1
  git rm --force "$name" || return 1
  rm -rf ".git/modules/$name"
  git config --remove-section "submodule.$name" 2>/dev/null
}

cagent() {
  h_require_root_env "cagent"
  h_set_wezterm_user_var "LASSO_ACTIVE" "true"

  crun . fedora \
    node /root/.dotfiles/lasso/.local/lib/lasso/src/index.ts
  h_set_wezterm_user_var "LASSO_ACTIVE" ""
}

chat() {
  h_require_root_env "chat"
  cd "$(mktemp -d)" && cagent
  exit
}

rotate-landscape() {
  xrandr --output eDP-1 --rotate normal
  xinput list --name-only | grep '^Wacom HID .* \(Finger touch\|Pen stylus\)$' | while read dev; do
    xinput set-prop "$dev" "Coordinate Transformation Matrix" 1 0 0 0 1 0 0 0 1
  done
}
rotate-portrait() {
  xrandr --output eDP-1 --rotate left
  xinput list --name-only | grep '^Wacom HID .* \(Finger touch\|Pen stylus\)$' | while read dev; do
    xinput set-prop "$dev" "Coordinate Transformation Matrix" 0 -1 1 1 0 0 0 0 1
  done
}

v() {
  ${=NVIM_CMD} "$@"
}

lg() {
  lazygit "$@"
}

ezsh() {
  builtin cd "$HOME/.dotfiles/zsh/.config/zsh" && ${=NVIM_CMD}
}

eterm() {
  builtin cd "$HOME/.dotfiles" && ${=NVIM_CMD} "$HOME/.dotfiles/wezterm/.config/wezterm/wezterm.lua"
}

etmux() {
  builtin cd "$HOME/.dotfiles" && ${=NVIM_CMD} "$HOME/.dotfiles/tmux/.config/tmux/tmux.conf"
}

edot() {
  builtin cd "$HOME/.dotfiles" && ${=NVIM_CMD}
}

evim() {
  builtin cd "$HOME/.dotfiles/neovim/.config/nvim" && ${=NVIM_CMD}
}

eagent() {
  builtin cd "$HOME/.dotfiles/lasso/.local/lib/lasso" && ${=NVIM_CMD}
}

firmware-upgrade() {
  sudo fwupdmgr update
}

way() {
  rotate-portrait
  cage waydroid show-full-ui &
  cage_pid=$!
  sleep 1
  wmctrl -r :ACTIVE: -b add,maximized_vert,maximized_horz
  trap 'kill -9 -$cage_pid' INT
  wait $cage_pid
  rotate-landscape
}
