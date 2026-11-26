-- Lightgrid Red: every window is a red-lit program -- hot edge, red bleed around it.
local active_border_color = { colors = { "rgb(ff2a3a)", "rgb(ff8c94)", "rgb(ff2a3a)" }, angle = 45 }
local inactive_border_color = "rgba(5a141988)"
local active_shadow_color = "rgba(ff2a3aaa)"
local inactive_shadow_color = "rgba(1907083a)"

hl.config({
  general = {
    col = {
      active_border = active_border_color,
      inactive_border = inactive_border_color,
    },
  },

  group = {
    col = {
      border_active = active_border_color,
      border_inactive = inactive_border_color,
    },

    -- Tab bar for grouped windows (SUPER + G), drawn as a HUD: no tab fill,
    -- just a light line under each title. The focused tab's line runs the same
    -- red -> white-hot -> red as the window border; the rest are dim traces.
    -- Locked groups (no windows in or out) trace in grid ice blue instead.
    groupbar = {
      font_family = "Orbitron",
      font_size = 10,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 18,
      gradients = false,
      indicator_height = 2,
      indicator_gap = 3,
      gaps_in = 8,
      -- Lift the lines clear of the window's own glowing border, or they blend in.
      gaps_out = 5,
      rounding = 1,
      text_color = "rgb(fff0f0)",
      text_color_inactive = "rgba(ff8c9480)",
      text_color_locked_active = "rgb(c9f3ff)",
      text_color_locked_inactive = "rgba(4fd8ff80)",
      col = {
        active = { colors = { "rgb(ff2a3a)", "rgb(ffd6d9)", "rgb(ff2a3a)" }, angle = 0 },
        inactive = "rgba(ff2a3a40)",
        locked_active = { colors = { "rgb(4fd8ff)", "rgb(c9f3ff)", "rgb(4fd8ff)" }, angle = 0 },
        locked_inactive = "rgba(4fd8ff40)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 12,
      render_power = 3,
      color = active_shadow_color,
      color_inactive = inactive_shadow_color,
    },
  },
})

-- >>> motion (jaf)
-- Light cycle: windows streak in sideways on a hard ease-out, workspaces slide like a grid run; nothing bounces.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("lightcycle", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.2, bezier = "lightcycle" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.6, bezier = "lightcycle", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "lightcycle", style = "slide" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.8, bezier = "lightcycle", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.2, bezier = "lightcycle", style = "slide" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.5, bezier = "lightcycle" })
hl.animation({ leaf = "border", enabled = true, speed = 4, bezier = "lightcycle" })
-- <<< motion
