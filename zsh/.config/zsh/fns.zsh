#!/bin/zsh

# https://unix.stackexchange.com/a/310553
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
    command ls -a --color=tty --group-directories-first "$@"
  else
    command ls -a -G "$@"
  fi
}

unalias z 2>/dev/null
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
  builtin cd "$@" || return 1
  [[ $before == $PWD ]] || ls
}

copy() {
  if h_is_macos; then
    pbcopy
  else
    xclip -selection clipboard
  fi
}

copy_text() {
  print -rn -- "$1" | copy
}

abspath() {
  local abs_path="$(realpath "$1")"
  copy_text "$abs_path"
  print -r -- "$abs_path"
}

cb() {
  local branch="$(git symbolic-ref --short HEAD 2>/dev/null)"
  [[ -n $branch ]] || {
    h_echo error "not in a git repository"
    return 1
  }
  copy_text "$branch"
}

# misc
# https://gist.github.com/SheldonWangRJT/8d3f44a35c8d1386a396b9b49b43c385#solution
gif() {
  # (:r) strips a trailing extension, so clip.mp4 -> clip.gif
  local gif_file="${1:r}.gif"
  ffmpeg -i "$1" -pix_fmt rgb8 -r 10 "$gif_file"
  gifsicle --optimize=3 "$gif_file" --output "$gif_file"
}

killp() {
  # (f) splits the newline-separated pid list into one element per line
  local -a pids=(${(f)"$(lsof -t -i:$1)"})
  if [[ ${#pids} -eq 0 ]]; then
    h_echo error "no process listening on $1"
    return 1
  fi
  kill -9 "${pids[@]}"
}

# resolves a distro name or containerfile path to a containerfile path
_c_containerfile() {
  case $1 in
    ubuntu | fedora | pebble)
      print -r -- "$HOME/.dotfiles/containers/.containerfiles/$1/Containerfile"
      ;;
    *)
      realpath "$1" 2>/dev/null
      ;;
  esac
}

# image tag for a resolved containerfile path
_c_tag() {
  local base="$(basename "$1")"
  if [[ $base == Containerfile || $base == Containerfile.* ]]; then
    print -r -- "$(basename "$(dirname "$1")")-container"
  else
    print -r -- "${base%.*}-container"
  fi
}

# cbuild {ubuntu,fedora,pebble} | <path to containerfile>
cbuild() {
  if [[ -z $1 ]]; then
    h_echo error "usage: cbuild {ubuntu,fedora,pebble} | <path to containerfile>"
    return 1
  fi

  local containerfile=$(_c_containerfile "$1")
  if [[ ! -f $containerfile ]]; then
    h_echo error "no containerfile at ${containerfile:-$1}"
    return 1
  fi
  local tag=$(_c_tag "$containerfile")

  h_require_root_env "cbuild" || return 1
  if h_is_macos; then
    podman machine start 2>/dev/null
  fi
  # -f picks the file to parse; the positional arg is the build context, the tree
  # the containerfile can see. COPY sources resolve inside it and can't reach the
  # host, so the context is the containerfile's own dir, which holds nothing else;
  # omitting the arg would use the cwd instead. the dotfiles come in as the named
  # context, which the containerfile copies with `COPY --from=dotfiles`
  podman build --tag "$tag" --no-cache \
    --build-context dotfiles="$HOME/.dotfiles" \
    -f "$containerfile" "$(dirname "$containerfile")"
  local build_exit_status=$?
  podman image prune --force
  return $build_exit_status
}

# crun <directory> [{ubuntu,fedora,pebble} | <path to containerfile>] [command...]
crun() {
  if [[ -z $1 ]]; then
    h_echo error "usage: crun <directory> [{ubuntu,fedora,pebble} | <path to containerfile>] [command...]"
    return 1
  fi

  local distro=${2:-fedora}
  local containerfile=$(_c_containerfile "$distro")
  if [[ ! -f $containerfile ]]; then
    h_echo error "no containerfile at ${containerfile:-$distro}"
    return 1
  fi
  local tag=$(_c_tag "$containerfile")

  h_require_root_env "crun" || return 1

  if h_is_macos; then
    podman machine start >/dev/null 2>&1
  fi

  # xclip inside the container talks to the host X server, so the clipboard
  # needs no bridge; the server only refuses unauthenticated local clients
  local xauthority="${XAUTHORITY:-$HOME/.Xauthority}"
  local xauthority_args=()
  if [[ -f $xauthority ]]; then
    xauthority_args=(
      --volume "$xauthority:/root/.xauthority:ro"
      --env XAUTHORITY=/root/.xauthority
    )
  else
    h_echo noop "no Xauthority at $xauthority, the container clipboard will not reach X"
  fi

  local workspace="$(basename "$(realpath "$1")")"
  local dir="$1"
  local cmd=("${@[3,-1]}")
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
    # share the host network namespace, so anything listening on localhost in
    # the container is reachable at localhost on the host
    --network=host
    # cd "$workspace" on load
    --workdir "/mounted/$workspace"
    # bind the host dir on the left of the : to the container dir on the right side of the :
    --volume "$HOME/.dotfiles/.env:/root/.dotfiles/.env:ro"
    --volume "$(realpath "$dir"):/mounted/$workspace"
    --volume "$HOME/.dotfiles/lasso/.config/lasso:/root/.config/lasso"
    --volume "$HOME/.dotfiles/lasso/.local/state/lasso:/root/.local/state/lasso"
    --volume "$HOME/.dotfiles/lasso/.local/share/lasso:/root/.local/share/lasso"
    --volume "$HOME/.dotfiles/lasso/.local/bin/lasso-edit:/root/.local/bin/lasso-edit:ro"
    --volume "$HOME/.dotfiles/matt-skills/.agents:/root/.agents"
    --volume "$HOME/.dotfiles/tmux/.config/tmux/tmux.conf:/root/.dotfiles/tmux/.config/tmux/tmux.conf:ro"
    --volume /tmp/.X11-unix:/tmp/.X11-unix:ro

    --env LASSO_EDIT='lasso-edit __FILE__'
    "${xauthority_args[@]}"
    --env LASSO_CLIPBOARD_PASTE="xclip -selection clipboard -o"
    --env TERM=xterm-256color
    --env DISPLAY="$DISPLAY"
  )

  podman run "${podman_args[@]}" \
    "$tag" \
    "${cmd[@]}"
}

sub_remove() {
  local name="$1"
  [[ -z $name ]] && {
    h_echo error "usage: sub_remove <path>"
    return 1
  }

  [[ -d ".git/modules/$name" ]] || {
    h_echo error "module data not found: .git/modules/$name"
    return 1
  }

  git submodule deinit --force "$name" || return 1
  git rm --force "$name" || return 1
  rm -rf ".git/modules/$name"
  git config --remove-section "submodule.$name" 2>/dev/null
}

# cagent <directory> [{ubuntu,fedora,pebble} | <path to containerfile>]
cagent() {
  if [[ -z $1 ]]; then
    h_echo error "usage: cagent <directory> [{ubuntu,fedora,pebble} | <path to containerfile>]"
    return 1
  fi

  h_require_root_env "cagent" || return 1

  h_set_wezterm_user_var "LASSO_ACTIVE" "true"

  crun "$1" "$2" \
    zsh -ic 'exec tmux new-session -A -s lasso node /root/.dotfiles/lasso/.local/lib/lasso/src/index.ts'
  h_set_wezterm_user_var "LASSO_ACTIVE" ""
}

# agent [--no-tmux] <directory>
agent() {
  local use_tmux=true
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --no-tmux) use_tmux=false ;;
      *) break ;;
    esac
    shift
  done

  if [[ -z $1 ]]; then
    h_echo error "usage: agent [--no-tmux] <directory>"
    return 1
  fi

  h_require_root_env "agent" || return 1

  local dir="$(realpath "$1")"
  local script="$HOME/.dotfiles/lasso/.local/lib/lasso/src/index.ts"

  h_set_wezterm_user_var "LASSO_ACTIVE" "true"

  if $use_tmux; then
    LASSO_EDIT='lasso-edit __FILE__' \
      LASSO_CLIPBOARD_PASTE='xclip -selection clipboard -o' \
      tmux new-session -A -s lasso -c "$dir" node "$script"
  else
    (
      cd "$dir" || exit 1
      LASSO_EDIT='lasso-edit __FILE__' \
        LASSO_CLIPBOARD_PASTE='xclip -selection clipboard -o' \
        node "$script"
    )
  fi
  h_set_wezterm_user_var "LASSO_ACTIVE" ""
}

chat() {
  h_require_root_env "chat" || return 1
  cd "$(mktemp -d)" && cagent . fedora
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
  setopt localtraps
  rotate-portrait
  cage waydroid show-full-ui &
  local cage_pid=$!
  sleep 1
  wmctrl -r :ACTIVE: -b add,maximized_vert,maximized_horz
  trap "kill -9 -$cage_pid; rotate-landscape" INT
  wait $cage_pid
  rotate-landscape
}
