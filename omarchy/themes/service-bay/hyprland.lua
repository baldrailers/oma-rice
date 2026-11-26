-- Service Bay: windows as shop signage -- square corners (hypr/looknfeel.lua), a
-- yellow frame that runs into the wordmark's red at one corner, and a hard red
-- offset shadow like the lift arms under a raised car.
local active_border_color = { colors = { "rgb(f7e332)", "rgb(f7e332)", "rgb(ff000a)" }, angle = 45 }
local inactive_border_color = "rgba(2c3554cc)"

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

    -- Tab bar for grouped windows (SUPER + G) as job tickets: the focused tab
    -- solid yellow with navy lettering, the rest navy slips. Locked groups go red.
    groupbar = {
      font_family = "Saira",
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
      text_color = "rgb(0d1322)",
      text_color_inactive = "rgba(f7e332b3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(ff2e36b3)",
      col = {
        active = "rgb(f7e332)",
        inactive = "rgba(182039f2)",
        locked_active = "rgb(ff000a)",
        locked_inactive = "rgba(3a0d14f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(ff000aff)",
      color_inactive = "rgba(b3000740)",
    },
  },
})

-- >>> motion (jaf)
-- Pit stop: quick in, quick out. Windows shoot in sideways and settle with a
-- small overshoot, like a car braking into the bay; workspaces swap at speed.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("pitstop", { type = "bezier", points = { { 0.2, 1.15 }, { 0.35, 1.0 } } })
hl.curve("launch", { type = "bezier", points = { { 0.5, 0.0 }, { 0.9, 0.3 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.8, bezier = "pitstop" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.6, bezier = "pitstop", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "launch", style = "slide" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "pitstop", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.2, bezier = "pitstop", style = "slide" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.2, bezier = "pitstop" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "pitstop" })
-- <<< motion
