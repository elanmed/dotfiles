local wezterm = require "wezterm"

local colors = {
  black = "#1d1f21",
  extra_dark_grey = "#282a2e",
  dark_grey = "#373b41",
  grey = "#969896",
  light_grey = "#b4b7b4",
  extra_light_grey = "#c5c8c6",
  dark_white = "#e0e0e0",
  white = "#ffffff",
  red = "#cc6666",
  orange = "#de935f",
  yellow = "#f0c674",
  green = "#b5bd68",
  cyan = "#8abeb7",
  blue = "#81a2be",
  purple = "#b294bb",
  brown = "#a3685a",
}

-- https://stackoverflow.com/a/326715
function os.capture(cmd)
  local file = assert(io.popen(cmd, "r"))
  local stdout = assert(file:read "*a")
  file:close()
  stdout = string.gsub(stdout, "^%s+", "")
  stdout = string.gsub(stdout, "%s+$", "")
  stdout = string.gsub(stdout, "[\n\r]+", " ")
  return stdout
end

local function is_linux()
  return os.capture "uname -s" == "Linux"
end

local function cmd_or_ctrl()
  return is_linux() and "CTRL" or "CMD"
end

local config = wezterm.config_builder()
config.font = wezterm.font_with_fallback {
  "ComicCodeLigatures Nerd Font",
  "Pokemon 151",
}
config.font_size = 12.0

local function toggle_pane_height(window, pane)
  local is_top_pane = true
  for _, pane_info in ipairs(window:active_tab():panes_with_info()) do
    if pane_info.pane:pane_id() == pane:pane_id() then
      is_top_pane = pane_info.top == 0
      break
    end
  end

  local grow_direction = is_top_pane and "Down" or "Up"
  local shrink_direction = is_top_pane and "Up" or "Down"

  local curr_height = pane:get_dimensions().viewport_rows
  local max_height = window:active_tab():get_size().rows

  local half_max_height = math.floor(max_height / 2)

  if curr_height > half_max_height then
    -- shrinks by this amount
    window:perform_action(
      wezterm.action.AdjustPaneSize { shrink_direction, curr_height - half_max_height },
      pane
    )
  else
    window:perform_action(
      wezterm.action.AdjustPaneSize { grow_direction, max_height - curr_height },
      pane
    )
  end
end

-- nil outside lasso; "true" while the lasso TUI itself has focus, "false" while
-- its editor pane (nvim) has focus
local function lasso_state(pane)
  local lasso_var = pane:get_user_vars().LASSO_ACTIVE
  if lasso_var == nil or lasso_var == "" then
    return nil
  end
  return lasso_var
end

local function is_tmux(pane)
  -- the pane's foreground process is tmux itself when a session is attached
  local name = pane:get_foreground_process_name() or ""
  return name:find "tmux" ~= nil
end

local send_keys_or_paste = wezterm.action_callback(function(window, pane)
  if lasso_state(pane) == "true" then
    pane:send_text "\x16" -- C-v
    -- lasso opens its editor pane asynchronously and then focuses it, so wait
    -- before growing it
    wezterm.time.call_after(0.1, function()
      pane:send_text "\x01\x14" -- C-a (tmux prefix), C-t
    end)
  elseif is_tmux(pane) then
    -- hand the key to tmux: prefix C-a + C-v enters copy-mode
    pane:send_text "\x01\x16" -- C-a (tmux prefix), C-v
  else
    window:perform_action(wezterm.action.PasteFrom "Clipboard", pane)
  end
end)

local toggle_pane_height_or_tmux = wezterm.action_callback(function(window, pane)
  -- inside lasso the panes live in tmux, not in wezterm
  if lasso_state(pane) then
    -- tmux's prefix + C-t, bound in tmux.conf, toggles the focused pane
    -- by its own height, so there is no state to track here
    pane:send_text "\x01\x14" -- C-a (tmux prefix), C-t
  else
    toggle_pane_height(window, pane)
  end
end)

local copy_mode_or_tmux = wezterm.action_callback(function(window, pane)
  -- inside lasso the scrollback lives in tmux, not in wezterm
  if lasso_state(pane) == "true" or is_tmux(pane) then
    pane:send_text "\x01\x16" -- C-a (tmux prefix), C-v
  else
    window:perform_action(wezterm.action.ActivateCopyMode, pane)
  end
end)

config.leader = { key = "Space", mods = "CTRL" }
config.keys = {
  { key = "v", mods = cmd_or_ctrl(), action = send_keys_or_paste },
  { key = "p", mods = "LEADER|CTRL", action = wezterm.action.ActivateTabRelative(-1) },
  { key = "n", mods = "LEADER|CTRL", action = wezterm.action.ActivateTabRelative(1) },
  { key = "q", mods = "LEADER|CTRL", action = wezterm.action.QuitApplication },
  { key = "x", mods = "LEADER|CTRL", action = wezterm.action.CloseCurrentTab { confirm = true } },
  {
    key = "d",
    mods = "LEADER|CTRL",
    action = wezterm.action.CloseCurrentPane { confirm = true },
  },
  { key = "c", mods = "LEADER|CTRL", action = wezterm.action.SpawnTab "CurrentPaneDomain" },
  {
    key = "u",
    mods = "LEADER|CTRL",
    action = wezterm.action.SplitHorizontal { domain = "CurrentPaneDomain" },
  },
  {
    key = "i",
    mods = "LEADER|CTRL",
    action = wezterm.action.SplitVertical { domain = "CurrentPaneDomain" },
  },
  { key = "k", mods = "LEADER|CTRL", action = wezterm.action.ActivatePaneDirection "Up" },
  { key = "j", mods = "LEADER|CTRL", action = wezterm.action.ActivatePaneDirection "Down" },
  { key = "v", mods = "LEADER|CTRL", action = copy_mode_or_tmux },
  { key = "o", mods = "LEADER|CTRL", action = wezterm.action.TogglePaneZoomState },
  { key = "t", mods = "LEADER|CTRL", action = toggle_pane_height_or_tmux },
  { key = "l", mods = "LEADER|CTRL", action = wezterm.action.ActivatePaneDirection "Right" },
  { key = "h", mods = "LEADER|CTRL", action = wezterm.action.ActivatePaneDirection "Left" },
  { key = "Enter", mods = "SHIFT", action = wezterm.action.SendString "\x16\n" }, -- C-v, Enter
  {
    key = "r",
    mods = "LEADER|CTRL",
    action = wezterm.action.SendString "\nI will send futher context in the next message via voice transcription, await that context.\x17", -- Enter, the prompt, C-w
  },
}
if is_linux() then
  config.window_decorations = "NONE"
end
config.use_fancy_tab_bar = false
config.tab_bar_at_bottom = true
config.colors = {
  split = colors.purple,
  cursor_bg = colors.light_grey,
  cursor_border = colors.light_grey,
  tab_bar = {
    background = colors.extra_dark_grey,
    active_tab = {
      bg_color = colors.dark_grey,
      fg_color = colors.purple,
    },
    inactive_tab = {
      bg_color = colors.extra_dark_grey,
      fg_color = colors.extra_light_grey,
    },
    new_tab = {
      bg_color = colors.extra_dark_grey,
      fg_color = colors.purple,
    },
  },
}

wezterm.on("format-tab-title", function(tab)
  local cwd = tab.active_pane.current_working_dir
  if not cwd then
    return "[no cwd]"
  end

  local path = cwd.file_path
  local basename = path:match "([^/]+)/?$"
  local min_width = 16
  local padding = math.max(2, min_width - #basename)
  local left_pad = math.floor(padding / 2)
  local right_pad = padding - left_pad
  return string.rep(" ", left_pad) .. basename .. string.rep(" ", right_pad)
end)

return config
