-- Cyberpunk Matrix: Cyberpunk's glitch panels inked in phosphor green -- a
-- matrix-green border over a hard deep-green offset shadow, one phosphor
-- throughout.
local active_border_color = "rgb(00ff41)"
local inactive_border_color = "rgba(00ff4140)"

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
    -- square, filled tabs. The focused tab is matrix green with black
    -- lettering, the rest dark green-black boxes (opaque: the wallpaper is
    -- busy). Locked groups go phosphor white-green.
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
      text_color = "rgb(010302)",
      text_color_inactive = "rgba(00ff41b3)",
      text_color_locked_active = "rgb(010302)",
      text_color_locked_inactive = "rgba(d4ffe0b3)",
      col = {
        active = "rgb(00ff41)",
        inactive = "rgba(0f1d14f2)",
        locked_active = "rgb(d4ffe0)",
        locked_inactive = "rgba(133d22f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(00802aff)",
      color_inactive = "rgba(00802a40)",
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
