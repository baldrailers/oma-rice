-- Cyberpunk Day: Cyberpunk's glitch panels by daylight -- a navy ink border and
-- a hard offset shadow in magenta, the same chromatic split as the night theme.
local active_border_color = "rgb(1a1d2e)"
local inactive_border_color = "rgba(1a1d2e40)"

hl.config({
  general = {
    border_size = 3,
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

    -- Tab bar for grouped windows (SUPER + G), drawn as comic caption boxes:
    -- square, filled tabs. The focused tab is signal yellow with navy lettering,
    -- the rest pale concrete boxes (opaque: the wallpaper is busy). Locked
    -- groups go magenta.
    groupbar = {
      font_family = "Oxanium",
      font_size = 11,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 20,
      gradients = true,
      indicator_height = 0,
      gaps_in = 4,
      gaps_out = 4,
      rounding = 0,
      gradient_rounding = 0,
      text_color = "rgb(1a1d2e)",
      text_color_inactive = "rgba(1a1d2eb3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(e6195ab3)",
      col = {
        active = "rgb(fcee0a)",
        inactive = "rgba(d5dce6f2)",
        locked_active = "rgb(e6195a)",
        locked_inactive = "rgba(f3c6d4f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(e6195aff)",
      color_inactive = "rgba(e6195a40)",
    },
  },
})

-- >>> motion (jaf)
-- Glitch: windows collapse in and out like a CRT line, workspaces tear across with a fade.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("glitch", { type = "bezier", points = { { 0.7, -0.3 }, { 0.2, 1.4 } } })
hl.curve("tear", { type = "bezier", points = { { 0.9, 0.0 }, { 0.1, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.6, bezier = "glitch" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.2, bezier = "glitch", style = "gnomed" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "tear", style = "gnomed" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "tear", style = "slidefade 20%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.0, bezier = "glitch", style = "popin 90%" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.0, bezier = "tear" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "tear" })
-- <<< motion
