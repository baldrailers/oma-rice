-- Updraft: windows as cold air -- rounded corners, a thin ice-cyan edge
-- that runs into white, and a soft cyan glow instead of a hard shadow.
local active_border_color = { colors = { "rgb(67e8f9)", "rgb(f2fbff)" }, angle = 45 }
local inactive_border_color = "rgba(1d3a52cc)"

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

    -- Tab bar for grouped windows (SUPER + G): the focused tab ice cyan with
    -- navy lettering, the rest navy with cyan text. Locked groups go red.
    groupbar = {
      font_family = "Rajdhani",
      font_size = 12,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 20,
      gradients = true,
      indicator_height = 0,
      gaps_in = 4,
      gaps_out = 4,
      rounding = 6,
      gradient_rounding = 6,
      text_color = "rgb(0c1420)",
      text_color_inactive = "rgba(67e8f9b3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(ff5468b3)",
      col = {
        active = "rgb(67e8f9)",
        inactive = "rgba(142233f2)",
        locked_active = "rgb(ff5468)",
        locked_inactive = "rgba(3a1018f2)",
      },
    },
  },

  -- A glow, not a hard shadow: range > 1, so looknfeel.lua keeps it.
  decoration = {
    shadow = {
      enabled = true,
      range = 14,
      render_power = 3,
      offset = "0 0",
      color = "rgba(67e8f966)",
      color_inactive = "rgba(67e8f914)",
    },
  },
})

-- >>> motion (jaf)
-- Updraft: windows rise into place on a quick gust and settle with a small
-- overshoot; closing ones are whisked away; workspaces dash sideways.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("updraft", { type = "bezier", points = { { 0.16, 1.2 }, { 0.3, 1.0 } } })
hl.curve("whisk", { type = "bezier", points = { { 0.6, 0.0 }, { 1.0, 0.4 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.0, bezier = "updraft" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.8, bezier = "updraft", style = "popin 85%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "whisk", style = "popin 85%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.2, bezier = "updraft", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.4, bezier = "updraft", style = "slide" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.4, bezier = "updraft" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "updraft" })
-- <<< motion
