#!/bin/zsh

# perform command substitution and parameter expansion
# in prompt strings each time the prompt is displayed
setopt PROMPT_SUBST

randicon() {
  local pokemon_count=151
  local first_codepoint=0x100000

  local random_offset=$((RANDOM % pokemon_count))
  local codepoint=$((first_codepoint + random_offset))
  local codepoint_hex=$(printf '%08x' "$codepoint")

  # a non-UTF-8 locale can't print these; drop the icon rather than error
  printf "\U${codepoint_hex}" 2>/dev/null
}

if h_is_podman; then
  _prompt_prefix="%B📦%b"
  _prompt_dir_color="green"
elif [[ -n $SSH_CONNECTION ]]; then
  _prompt_prefix="󰅟 "
  _prompt_dir_color="magenta"
else
  _prompt_prefix="$(randicon) "
  _prompt_dir_color="yellow"
fi

# prompt battery icons are 1-indexed, so the thresholds map to 1..4
prompt_battery_icon() {
  local percent=$1
  local charging=$2

  local icons_charging=("󰢟" "󱊤" "󱊥" "󱊦")
  local icons_discharging=("󰂎" "󱊡" "󱊢" "󱊣")

  local idx=$((percent > 75 ? 4 : percent > 50 ? 3 : percent > 25 ? 2 : 1))
  if [[ $charging == 1 ]]; then
    print -rn -- "${icons_charging[$idx]}"
  else
    print -rn -- "${icons_discharging[$idx]}"
  fi
}

prompt_battery() {
  # (N) is null_glob: no match leaves the array empty, not a literal pattern
  local capacity=(/sys/class/power_supply/BAT*/capacity(N))
  [[ ${#capacity} -eq 0 ]] && return 0

  # $(<file) reads the file's contents without forking cat
  local percent="$(<${capacity[1]})"
  [[ -n $percent ]] || return 0

  local online=(/sys/class/power_supply/A*/online(N))
  local charging=""
  [[ ${#online} -gt 0 ]] && charging="$(<${online[1]})"

  local icon="$(prompt_battery_icon "$percent" "$charging")"
  print -rn -- "at %F{green}$icon ${percent}%%%f"
}

prompt_git_branch() {
  local branch
  branch=$(git symbolic-ref --short HEAD 2>/dev/null)
  if [[ -n $branch ]]; then
    print -rn -- "on %F{magenta} $branch%f"
  fi
}

PROMPT='%B%F{'$_prompt_dir_color'}%~%f%b $(prompt_git_branch) $(prompt_battery)
'$_prompt_prefix' :: '
