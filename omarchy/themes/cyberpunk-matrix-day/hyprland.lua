-- Cyberpunk Matrix Day: the green-code panels by daylight -- a deep green ink
-- border over a hard, soft-green offset shadow, all in green like the night
-- theme.
local active_border_color = "rgb(0d5c2a)"
local inactive_border_color = "rgba(0d5c2a40)"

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
    -- square, filled tabs. The focused tab is code green with white lettering,
    -- the rest pale green-grey boxes (opaque: the wallpaper is busy). Locked
    -- groups go bright code green.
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
      text_color = "rgb(ffffff)",
      text_color_inactive = "rgba(0d5c2ab3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(00a832b3)",
      col = {
        active = "rgb(008f2a)",
        inactive = "rgba(d3e0d6f2)",
        locked_active = "rgb(00a832)",
        locked_inactive = "rgba(cfe3d4f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(7cc495ff)",
      color_inactive = "rgba(7cc49540)",
    },
  },
})

-- >>> motion (jaf)
-- Code rain: windows drop in from above like falling glyphs and fall away when
-- closed; workspaces scroll vertically, as a column of code does. Theme-owned
-- motion: Hyprland reloads on every theme switch, so this replaces the
-- defaults only while the theme is active.
hl.curve("rain", { type = "bezier", points = { { 0.2, 0.9 }, { 0.3, 1.05 } } })
hl.curve("tear", { type = "bezier", points = { { 0.9, 0.0 }, { 0.1, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.6, bezier = "rain" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.4, bezier = "rain", style = "slide top" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.8, bezier = "tear", style = "slide bottom" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.6, bezier = "rain", style = "slidefadevert 20%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.0, bezier = "rain", style = "slide top" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.0, bezier = "tear" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "tear" })
-- <<< motion
