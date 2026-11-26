-- Service Bay Day: windows as signboards in daylight -- square corners
-- (hypr/looknfeel.lua), a navy ink frame and a hard yellow offset shadow, the
-- way the shop's yellow panels sit behind its lettering.
local active_border_color = "rgb(141b2e)"
local inactive_border_color = "rgba(141b2e40)"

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
    -- solid yellow with navy lettering, the rest pale slips. Locked groups go red.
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
      text_color = "rgb(141b2e)",
      text_color_inactive = "rgba(141b2eb3)",
      text_color_locked_active = "rgb(ffffff)",
      text_color_locked_inactive = "rgba(d4000ab3)",
      col = {
        active = "rgb(f7e332)",
        inactive = "rgba(e8e8e4f2)",
        locked_active = "rgb(d4000a)",
        locked_inactive = "rgba(f5d6d7f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 1,
      render_power = 1,
      offset = "7 7",
      color = "rgba(f7e332ff)",
      color_inactive = "rgba(f7e33266)",
    },
  },
})

-- >>> motion (jaf)
-- Pit stop, as Service Bay: windows brake into the bay with a small overshoot,
-- workspaces swap at speed. Theme-owned motion: Hyprland reloads on every
-- theme switch, so this replaces the defaults only while the theme is active.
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
