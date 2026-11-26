-- Cyberpunk Ember: hard-edged windows (square corners, set in hypr/looknfeel.lua)
-- in a neon orange frame, with a hard offset shadow in cyan -- the same
-- chromatic-split glitch as Cyberpunk, colours swapped.
local active_border_color = "rgb(ff7a00)"
local inactive_border_color = "rgba(ff7a0040)"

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

    -- Tab bar for grouped windows (SUPER + G): square, filled tabs. The focused
    -- tab is solid orange with black lettering, the rest dark boxes (opaque:
    -- the wallpaper is busy). Locked groups go cyan.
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
      text_color = "rgb(0a0605)",
      text_color_inactive = "rgba(ff7a00b3)",
      text_color_locked_active = "rgb(0a0605)",
      text_color_locked_inactive = "rgba(00e5ffb3)",
      col = {
        active = "rgb(ff7a00)",
        inactive = "rgba(22160ff2)",
        locked_active = "rgb(00e5ff)",
        locked_inactive = "rgba(0a2a30f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(00e5ffff)",
      color_inactive = "rgba(00e5ff40)",
    },
  },
})

-- >>> motion (jaf)
-- Cyberdeck: angular, decisive motion -- windows cut in on a sharp ease, workspaces drop vertically like a deck switching feeds.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("cut", { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.0, bezier = "cut" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.6, bezier = "cut", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "cut", style = "popin 90%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.8, bezier = "cut", style = "slidefadevert 30%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.2, bezier = "cut", style = "slide" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.2, bezier = "cut" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "cut" })
-- <<< motion
