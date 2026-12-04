-- Change the default Omarchy look'n'feel.

-- https://wiki.hypr.land/Configuring/Basics/Variables/#general
-- hl.config({
--   general = {
--     -- No gaps between windows or borders.
--     gaps_in = 0,
--     gaps_out = 0,
--     border_size = 0,
--
--     -- Change to niri-like side-scrolling layout.
--     layout = "scrolling",
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#decoration
-- hl.config({
--   decoration = {
--     -- Use round window corners.
--     rounding = 8,
--
--     -- Dim unfocused windows (0.0 = no dim, 1.0 = fully dimmed).
--     dim_inactive = true,
--     dim_strength = 0.15,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#animations
-- hl.config({
--   animations = {
--     -- Disable all animations.
--     enabled = false,
--   },
-- })

-- https://wiki.hypr.land/Configuring/Basics/Variables/#layout
-- hl.config({
--   layout = {
--     -- Avoid overly wide single-window layouts on wide screens.
--     single_window_aspect_ratio = { 1, 1 },
--   },
-- })

-- https://wiki.hypr.land/Configuring/Layouts/Scrolling-Layout/
-- hl.config({
--   scrolling = {
--     -- See only one column per screen instead of two.
--     column_width = 0.97,
--   },
-- })

-- Window transparency.
--
-- SUPER + BACKSPACE runs omarchy-hyprland-window-transparency-toggle, which
-- flips the focused window's `opaque` property. That property only controls
-- whether a window *ignores* the opacity rules -- it is not an opacity value
-- itself. Omarchy ships active/inactive/fullscreen_opacity all at 1.0, so there
-- was nothing for the toggle to reveal and the keybinding looked dead.
--
-- Unfocused windows are opaque by default. SUPER + ALT + BACKSPACE switches
-- them to 0.70 translucency (and back) for every window at once. The choice is a
-- flag file in ~/.local/state, so it survives reloads and reboots; the binding
-- (bindings.lua) creates or removes it and reloads Hyprland. The flag is
-- per-machine state, not part of the repo.
--
-- While translucency is on, SUPER + BACKSPACE exempts the focused window from
-- it (its `opaque` property), i.e. "pin this window opaque".
local state_home = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local translucent_flag = io.open(state_home .. "/oma-rice/inactive-translucent", "r")
if translucent_flag then translucent_flag:close() end

-- Window shape (bin/jaf-window-shape): corners, border and shadow style,
-- from the theme's window-shape.json with rice.json's "windowShape".<theme>
-- over it. Corner size, border width and the hard shadow are set here; the
-- two-corner cut, border patterns and halftone shadow are baked into the
-- shaders, which --load reloads in the background when they change.
local shape = {
  corners = "round", size = 10, border = "solid", borderWidth = 0,
  shadow = "theme", shadowOffset = 8,
}
local function read_shape(load)
  local p = io.popen("jaf-window-shape --print" .. (load and " --load" or "") .. " 2>/dev/null")
  if not p then return end
  for line in p:lines() do
    local k, v = line:match("^([%w_]+)\t(.*)$")
    if k and shape[k] ~= nil then
      if type(shape[k]) == "number" then shape[k] = tonumber(v) or shape[k] else shape[k] = v end
    end
  end
  p:close()
end
read_shape(false)
local applied_shadow = shape.shadow
local theme_file = io.open(state_home .. "/omarchy/current/theme.name", "r")
local theme_name = theme_file and theme_file:read("l") or ""
if theme_file then theme_file:close() end

hl.config({
  decoration = {
    active_opacity = 1.0,
    inactive_opacity = translucent_flag and 0.70 or 1.0,

    -- Use rounded corners unless the theme supplies its own radius;
    -- borders, shadows and blur follow the curve. rounding_power 3 is a
    -- squircle (2 is a plain circular arc). The shell mirrors this value for
    -- notifications, menus and panels.
    rounding = shape.corners == "square" and 0 or math.floor(shape.size),
    -- 1 makes the corner curve a straight 45-degree cut (with the
    -- window-shape shaders loaded and corners = cut2, only two of them).
    rounding_power = (shape.corners == "cut2" or shape.corners == "cut4") and 1.0 or 3.0,
  },
})

-- A glassy bar (`omarchy-bar background glassy`, or jaf-rice) is drawn
-- see-through and blurred from behind through Omarchy's bar-glassy toggle;
-- the frame, its drawers and the bar's panel joints wear the same glass, so
-- they get the same blur while that toggle is on.
local glass_flag = io.open(state_home .. "/omarchy/toggles/hypr/bar-glassy.lua", "r")
if glass_flag then
  glass_flag:close()
  hl.layer_rule({
    match = { namespace = "^(jaf-frame|jaf-frame-corner|jaf-frame-drawer|jaf-bar-joint)$" },
    blur = true,
    ignore_alpha = 0.3,
  })
end

-- Opt another application in to Omarchy's standard transparency.
-- Find its class with: hyprctl clients
-- o.transparent_window("my-app")
-- o.transparent_window("my-app", "0.9 0.85") -- Custom active/inactive opacity.

-- Rice, battery edition.
-- All static, so it costs nothing between redraws; only the workspace slide
-- runs, and only while switching. Follows the active theme (this file loads
-- after it): colours come from the theme's colors.toml, and anything the
-- theme already styles is left alone.
--   - Active border: a theme with a one-colour border gets a gradient from that
--     colour to its accent. Themes with their own gradient keep it.
--   - Shadow: a soft glow in the accent colour around the focused window (a
--     tinted drop on light themes), unless the theme has a shadow of its own
--     (range > 1: the lightgrid and phosphor glows, Heisei's offset), which it keeps.
--   - Border: the gradient turns slowly while on mains power (see below).
--     Grid themes drop the border for the shell's corner brackets.
--   - Window groups get themed tabs.
--   - Floating windows bordered in the theme's yellow, pinned in its magenta.
--   - Light dim on unfocused windows.
local function theme_palette(name)
  local home = os.getenv("HOME")
  local paths = {
    home .. "/.config/omarchy/themes/" .. name .. "/colors.toml",
    (os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/themes/" .. name .. "/colors.toml",
  }
  for _, path in ipairs(paths) do
    local file = io.open(path, "r")
    if file then
      local palette = {}
      for line in file:lines() do
        local key, value = line:match('^%s*([%w_]+)%s*=%s*"([^"]*)"')
        if key then palette[key] = value end
      end
      file:close()
      return palette
    end
  end
  return {}
end

-- "#d4ffe0" -> "rgba(d4ffe0ff)", with an optional alpha byte.
local function rgba(hex, alpha)
  local digits = hex and hex:match("^#?(%x%x%x%x%x%x)$")
  return digits and ("rgba(" .. digits .. (alpha or "ff") .. ")") or nil
end

local palette = theme_palette(theme_name)
local light = palette.mode == "light"

local border = hl.get_config("general.col.active_border")
local border_colors = type(border) == "table" and border.colors or {}
if #border_colors == 1 and rgba(palette.accent) then
  -- Hyprland reports colours as 0xAARRGGBB.
  local from = rgba(tostring(border_colors[1]):match("^0[xX]%x%x(%x%x%x%x%x%x)$"))
  if from then
    hl.config({ general = { col = { active_border = { colors = { from, rgba(palette.accent) }, angle = 45 } } } })
  end
end

-- "Grid operator" themes: the focused window is marked by corner brackets
-- drawn by the bar (jaf.bar's `hud` island style) instead of a border.
local grid_themes = {
  ["lightgrid"] = true, ["lightgrid-red"] = true, ["updraft"] = true, ["fieldkit"] = true,
}
local grid = grid_themes[theme_name] or false

-- Tunables live in ~/.config/omarchy/rice.json (edited by hand or with
-- jaf-rice): its "windows" block, with "machines".<hostname>.windows merged
-- over it. Read through jq, which flattens it to key<TAB>value lines.
local rice_defaults = {
  glow = true,            -- accent glow round the focused window
  glowRange = 18,         -- glow size, px
  glowStrength = 0.55,    -- glow opacity, 0-1
  spin = true,            -- the border gradient turns
  spinSeconds = 5,        -- seconds per turn
  spinOnBattery = false,  -- keep turning on battery (it redraws every frame)
  dim = 0.12,             -- dim on unfocused windows, 0-1
  tabHeight = 16,         -- window-group tab height, px
  gridHideBorder = true,  -- grid themes drop the border for corner brackets
  gapsIn = 3,             -- gap between tiled windows, px (Omarchy: 5)
  gapsOut = 6,            -- gap between tiled windows and the screen edge, px (Omarchy: 10)
  columnWidth = 0.5,      -- scrolling layout's column, share of the screen (Omarchy: 0.49,
                          -- whose leftover 2% shows as wide margins at the screen edges)
}
local function read_rice()
  local cfg = (os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")) .. "/omarchy/rice.json"
  local out = {}
  for k, v in pairs(rice_defaults) do out[k] = v end
  local p = io.popen("h=$(cat /etc/hostname 2>/dev/null || uname -n); jq -r --arg h \"$h\" "
    .. "'((.windows // {}) * ((.machines[$h] // {}).windows // {})) | to_entries[] | \"\\(.key)\\t\\(.value)\"' "
    .. "'" .. cfg .. "' 2>/dev/null")
  if not p then return out end
  for line in p:lines() do
    local k, v = line:match("^([%w_]+)\t(.*)$")
    if k and rice_defaults[k] ~= nil then
      local d = rice_defaults[k]
      if type(d) == "boolean" then out[k] = (v == "true")
      elseif type(d) == "number" then out[k] = tonumber(v) or d
      else out[k] = v end
    end
  end
  p:close()
  return out
end

local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end
local function alpha_hex(a) return string.format("%02x", math.floor(clamp(a, 0, 1) * 255 + 0.5)) end

local shadow_range = tonumber(hl.get_config("decoration.shadow.range")) or 0
local theme_shadow = hl.get_config("decoration.shadow.enabled") and shadow_range > 1
local theme_border = tonumber(hl.get_config("general.border_size")) or 2
local tab_text = rgba(palette.background) or "rgba(000000ff)"

local function on_mains()
  local p = io.popen("cat /sys/class/power_supply/*/online 2>/dev/null")
  if not p then return true end
  local out = p:read("a") or ""
  p:close()
  -- No power supplies at all (a desktop): always on mains.
  return out == "" or out:find("1", 1, true) ~= nil
end

local rice = read_rice()

-- The focused border's gradient turns, slowly and for good, while on mains
-- power (or always, with spinOnBattery). It redraws every frame, so on
-- battery it stops; jaf.border-spin calls jaf_border_spin() through
-- `hyprctl eval` when the charger comes or goes. A borderless grid theme has
-- nothing to turn.
function jaf_border_spin(ac)
  if ac == nil then ac = on_mains() end
  local borderless = grid and rice.gridHideBorder
  local on = rice.spin and (ac or rice.spinOnBattery) and not borderless
  hl.animation({ leaf = "borderangle", enabled = on, speed = clamp(rice.spinSeconds, 1, 60) * 10,
                 bezier = "linear", style = on and "loop" or nil })
  return on and "spinning" or "still"
end

-- Everything rice.json tunes. Runs at load, and again on
-- `hyprctl eval 'jaf_rice_apply()'` (jaf-rice does that after a change), so a
-- tweak shows without a full reload.
function jaf_rice_apply()
  rice = read_rice()
  -- --load bakes and reloads the shaders in the background if they changed
  -- (it waits a moment, so hyprctl can answer once this returns).
  read_shape(true)
  -- Leaving the hard shadow (or none) has to bring the theme's own shadow
  -- back, which only a reload does.
  if (applied_shadow == "hard" or applied_shadow == "none") and shape.shadow ~= applied_shadow then
    applied_shadow = shape.shadow
    os.execute("(sleep 0.2; hyprctl reload) >/dev/null 2>&1 &")
  end
  applied_shadow = shape.shadow
  hl.config({ decoration = {
    rounding = shape.corners == "square" and 0 or math.floor(shape.size),
    rounding_power = (shape.corners == "cut2" or shape.corners == "cut4") and 1.0 or 3.0,
  } })

  -- Accent glow on the focused window only; inactive windows cast nothing.
  -- On light themes a glow washes out, so a soft accent-tinted drop instead.
  -- Themes with a shadow of their own (range > 1: the lightgrid and phosphor glows,
  -- Heisei's offset) keep it.
  if not theme_shadow then
    if rice.glow then
      local strength = light and rice.glowStrength * 0.6 or rice.glowStrength
      hl.config({ decoration = { shadow = {
        enabled = true, sharp = false,
        range = clamp(math.floor(light and rice.glowRange * 0.78 or rice.glowRange), 0, 80), render_power = 3,
        offset = light and { 0, 4 } or { 0, 0 },
        color = rgba(palette.accent, alpha_hex(strength)) or "rgba(00000066)",
        color_inactive = "rgba(00000000)",
      } } })
    else
      hl.config({ decoration = { shadow = { enabled = false } } })
    end
  end

  -- Window shape's shadow: none, a hard offset copy in the accent, or (halftone)
  -- whatever shadow is there, drawn as dots by the shaders; a theme with no
  -- shadow and no glow gets a soft one for the dots to come from.
  if shape.shadow == "none" then
    hl.config({ decoration = { shadow = { enabled = false } } })
  elseif shape.shadow == "hard" then
    hl.config({ decoration = { shadow = {
      enabled = true, sharp = true, range = 1, render_power = 1,
      offset = { shape.shadowOffset, shape.shadowOffset },
      color = rgba(palette.accent, "d9") or "rgba(000000aa)",
      color_inactive = "rgba(00000000)",
    } } })
  elseif shape.shadow == "halftone" and not theme_shadow and not rice.glow then
    hl.config({ decoration = { shadow = {
      enabled = true, sharp = false, range = 24, render_power = 2, offset = { 0, 6 },
      color = light and "rgba(00000055)" or (rgba(palette.foreground, "33") or "rgba(ffffff33)"),
      color_inactive = "rgba(00000000)",
    } } })
  end

  local width = shape.borderWidth > 0 and math.floor(shape.borderWidth) or theme_border
  hl.config({ general = { border_size = (grid and rice.gridHideBorder) and 0 or width } })

  -- Tiling gaps, unless Omarchy's no-gaps toggle (omarchy hyprland window
  -- gaps toggle, or the fullscreen desktop) has them at 0.
  local home = os.getenv("HOME") or ""
  local nogaps = io.open(home .. "/.local/state/omarchy/toggles/hypr/window-no-gaps.lua", "r")
  if nogaps then nogaps:close() else
    hl.config({ general = {
      gaps_in = clamp(math.floor(rice.gapsIn), 0, 40),
      gaps_out = clamp(math.floor(rice.gapsOut), 0, 80),
    } })
  end
  hl.config({ scrolling = { column_width = clamp(rice.columnWidth, 0.1, 1.0) } })

  -- Hyprland's window groups (Super+G) get a tab strip: rounded tabs (square
  -- on square themes), the active one filled with the accent.
  local round = tonumber(hl.get_config("decoration.rounding")) or 0
  local tab_round = math.min(5, round)
  hl.config({ group = { groupbar = {
    height = clamp(math.floor(rice.tabHeight), 8, 40), font_size = 10, text_padding = 6,
    gaps_in = 3, gaps_out = 3, keep_upper_gap = false,
    indicator_height = 0, rounding = tab_round,
    gradients = true, gradient_rounding = tab_round, gradient_round_only_edges = false,
    text_color = tab_text,
    text_color_inactive = rgba(palette.dark_foreground or palette.foreground) or "rgba(ffffff90)",
    col = {
      active = rgba(palette.accent) or "rgba(33ccffee)",
      inactive = rgba(palette.lighter_background or palette.selection) or "rgba(00000040)",
      locked_active = rgba(palette.magenta) or "rgba(ff2a6dff)",
      locked_inactive = rgba(palette.selection) or "rgba(00000040)",
    },
  } } })

  hl.config({ decoration = { dim_inactive = rice.dim > 0, dim_strength = clamp(rice.dim, 0, 1) } })
  jaf_border_spin()
  -- rice.json's zen.all (hypr/zen.lua, loaded after this file; nil at load).
  if jaf_zen_refresh then jaf_zen_refresh() end
  return "applied"
end
jaf_rice_apply()

if theme_name ~= "fieldkit" and theme_name ~= "heisei-retro" and theme_name ~= "heisei-retro-titleless" then
  o.window({ float = true }, { border_color = rgba(palette.yellow) or "rgba(f5d300ff)" })
end
-- ...but not on a floating workspace, where every window floats and the yellow
-- marks nothing (a lone window, always focused, would just be yellow): those
-- keep the theme's active border. Omarchy's workspace modes tag them.
local active = hl.get_config("general.col.active_border")
if type(active) == "table" and active.colors and #active.colors > 0 then
  local colors = {}
  for i, c in ipairs(active.colors) do
    local a, hex = tostring(c):match("^0[xX](%x%x)(%x%x%x%x%x%x)$")
    colors[i] = hex and ("rgba(" .. hex .. a .. ")") or nil
  end
  if #colors == #active.colors then
    o.window({ tag = "omarchy-floating-workspace" }, { border_color = { colors = colors, angle = math.floor((active.angle or 0) + 0.5) } })
  end
end
o.window({ pin = true },   { border_color = rgba(palette.magenta) or "rgba(ff2a6dff)" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "easeOutQuint", style = "slidevert" })
