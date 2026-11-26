-- Hexmesh Day: the lime-to-aquamarine edge deepened for a light desk,
-- with a soft slate shadow instead of the night theme's green bleed.
local active_border_color = { colors = { "rgb(5fa800)", "rgb(0e9c78)" }, angle = 45 }
local inactive_border_color = "rgba(1a233240)"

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
    -- tab's line is solid deep lime, the rest pale slate traces.
    -- Locked groups (no windows in or out) trace in nugget amber instead.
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
      text_color = "rgb(2f6b00)",
      text_color_inactive = "rgba(1a2332aa)",
      text_color_locked_active = "rgb(a87400)",
      text_color_locked_inactive = "rgba(a8740080)",
      col = {
        active = "rgb(4f8f00)",
        inactive = "rgba(7d8aa0aa)",
        locked_active = "rgb(c98a00)",
        locked_inactive = "rgba(c98a0040)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 9,
      render_power = 3,
      color = "rgba(1a233233)",
      color_inactive = "rgba(1a23321a)",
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
