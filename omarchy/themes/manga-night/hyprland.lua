-- Manga Night: comic panels inked in reverse -- a paper-white border and a hard
-- offset shadow in dark screentone grey (a black shadow would vanish here).
local active_border_color = "rgb(efe8d8)"
local inactive_border_color = "rgba(efe8d840)"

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
    -- square, filled tabs. The focused tab is the solid red spot colour, the
    -- rest dark ink boxes (opaque: the wallpaper is busy). Locked groups go paper-white.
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
      text_color_inactive = "rgba(efe8d8b3)",
      text_color_locked_active = "rgb(141414)",
      text_color_locked_inactive = "rgba(efe8d880)",
      col = {
        active = "rgb(e63946)",
        inactive = "rgba(262626f2)",
        locked_active = "rgb(efe8d8)",
        locked_inactive = "rgba(3a3a3af2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(4a4a4aff)",
      color_inactive = "rgba(4a4a4a40)",
    },
  },
})

-- >>> motion (jaf)
-- Panel slam: windows pop in with a comic overshoot, workspaces flip like pages.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
-- "flip" is front-loaded (moves immediately, settles softly) so switches feel snappy.
hl.curve("slam", { type = "bezier", points = { { 0.34, 1.56 }, { 0.64, 1.0 } } })
hl.curve("flip", { type = "bezier", points = { { 0.16, 1.0 }, { 0.3, 1.0 } } })
hl.curve("page", { type = "bezier", points = { { 0.65, 0.0 }, { 0.35, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.6, bezier = "slam" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.4, bezier = "slam", style = "popin 75%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.5, bezier = "flip", style = "popin 85%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.6, bezier = "flip", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.0, bezier = "slam", style = "popin 80%" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.0, bezier = "flip" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "page" })
-- <<< motion
