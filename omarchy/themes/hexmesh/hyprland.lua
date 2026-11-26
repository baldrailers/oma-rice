-- Hexmesh: lime-to-aquamarine edge, restrained green bleed.
local active_border_color = { colors = { "rgb(9fef00)", "rgb(2ee7b6)" }, angle = 45 }
local inactive_border_color = "rgba(313f5599)"

hl.config({
  general = {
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

    -- Tab bar for grouped windows (SUPER + G), drawn as a HUD: no tab fill,
    -- just a light line under each title. Square and terminal-flat: the focused
    -- tab's line is solid lime, the rest dim slate traces.
    -- Locked groups (no windows in or out) trace in nugget yellow instead.
    groupbar = {
      font_family = "Chakra Petch",
      font_size = 10,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 18,
      gradients = false,
      indicator_height = 2,
      indicator_gap = 3,
      gaps_in = 8,
      -- Lift the lines clear of the window's own glowing border, or they blend in.
      gaps_out = 5,
      rounding = 0,
      text_color = "rgb(c5f467)",
      text_color_inactive = "rgba(a4b1cd99)",
      text_color_locked_active = "rgb(ffcc5c)",
      text_color_locked_inactive = "rgba(ffaf0080)",
      col = {
        active = "rgb(9fef00)",
        inactive = "rgba(526177aa)",
        locked_active = "rgb(ffaf00)",
        locked_inactive = "rgba(ffaf0040)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 9,
      render_power = 3,
      color = "rgba(9fef0055)",
      color_inactive = "rgba(0b121f44)",
    },
  },
})

-- >>> motion (jaf)
-- Terminal snap: near-instant pops and hard cuts between workspaces, like output landing on a screen.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("snap", { type = "bezier", points = { { 0.0, 1.0 }, { 0.0, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 1.6, bezier = "snap" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 1.4, bezier = "snap", style = "popin 96%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.0, bezier = "snap", style = "popin 96%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.2, bezier = "snap", style = "fade" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 1.2, bezier = "snap", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 1.2, bezier = "snap" })
hl.animation({ leaf = "border", enabled = true, speed = 2, bezier = "snap" })
-- <<< motion
