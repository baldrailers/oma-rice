-- Cyberpunk Ember Day: Ember's hard-edged windows by daylight (square corners,
-- set in hypr/looknfeel.lua) -- an orange frame and a hard offset shadow in
-- deep cyan, the same chromatic split as the night theme.
local active_border_color = "rgb(e85d00)"
local inactive_border_color = "rgba(e85d0040)"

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
    -- tab is solid orange with white lettering, the rest pale concrete boxes
    -- (opaque: the wallpaper is busy). Locked groups go deep cyan.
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
      text_color_inactive = "rgba(1f1410b3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(0089a6b3)",
      col = {
        active = "rgb(e85d00)",
        inactive = "rgba(e0d6cbf2)",
        locked_active = "rgb(0089a6)",
        locked_inactive = "rgba(cde6ecf2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(0089a6ff)",
      color_inactive = "rgba(0089a640)",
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
