-- Dotmatrix Day: a thin black edge and a soft grey shadow under the focused
-- window, as a card lifts off paper; rounded corners (hypr/looknfeel.lua).
local active_border_color = "rgb(000000)"
local inactive_border_color = "rgba(00000026)"

hl.config({
  general = {
    border_size = 2,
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

    -- Tab bar for grouped windows (SUPER + G): tabs cut like the windows (two corners, with the cut-corner shaders). The focused tab is
    -- solid black with white lettering, the rest light grey; locked groups red.
    groupbar = {
      font_family = "Space Grotesk",
      font_size = 11,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 20,
      gradients = true,
      indicator_height = 0,
      gaps_in = 4,
      gaps_out = 4,
      rounding = 6,
      gradient_rounding = 6,
      rounding_power = 1.0,
      gradient_rounding_power = 1.0,
      text_color = "rgb(ffffff)",
      text_color_inactive = "rgba(1a1a1ab3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(a3121ab3)",
      col = {
        active = "rgb(000000)",
        inactive = "rgba(e4e4e4f2)",
        locked_active = "rgb(d71921)",
        locked_inactive = "rgba(d4d4d4f2)",
      },
    },
  },

  -- A soft drop, not the accent glow: range > 1 also tells looknfeel.lua the
  -- theme has a shadow of its own, so it skips the glow.
  decoration = {
    shadow = {
      enabled = true,
      range = 20,
      render_power = 3,
      offset = "0 4",
      color = "rgba(00000030)",
      color_inactive = "rgba(00000000)",
    },
  },
})

-- >>> motion (jaf)
-- Quick and exact: windows pop in from slightly small and settle without
-- overshoot, workspaces slide. Theme-owned motion: Hyprland reloads on every
-- theme switch, so this replaces the defaults only while the theme is active.
hl.curve("settle", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("drop", { type = "bezier", points = { { 0.55, 0.0 }, { 1.0, 0.45 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.0, bezier = "settle" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.0, bezier = "settle", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.0, bezier = "drop", style = "popin 92%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.2, bezier = "settle", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.6, bezier = "settle", style = "popin 94%" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.6, bezier = "settle" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "settle" })
-- <<< motion
