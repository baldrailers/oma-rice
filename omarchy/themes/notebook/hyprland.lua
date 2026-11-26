-- Notebook: every window is a sheet of paper on the desk -- a thin pencil
-- outline and a soft, short shadow underneath, as paper casts under a lamp.
local active_border_color = "rgb(33363b)"
local inactive_border_color = "rgba(33363b33)"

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

    -- Tab bar for grouped windows (SUPER + G), drawn as index tabs: the focused
    -- one highlighted in yellow, the rest plain paper (opaque: the wallpaper
    -- has writing on it). Locked groups are marked in blue pen.
    groupbar = {
      font_family = "Patrick Hand",
      font_size = 12,
      font_weight_active = "bold",
      font_weight_inactive = "normal",
      height = 20,
      gradients = true,
      indicator_height = 0,
      gaps_in = 4,
      gaps_out = 4,
      rounding = 4,
      gradient_rounding = 4,
      text_color = "rgb(16181b)",
      text_color_inactive = "rgba(33363bb3)",
      text_color_locked_active = "rgb(fbf9f1)",
      text_color_locked_inactive = "rgba(2453b8b3)",
      col = {
        active = "rgb(fbe97a)",
        inactive = "rgba(f1eee2f2)",
        locked_active = "rgb(2453b8)",
        locked_inactive = "rgba(d6e0f2f2)",
      },
    },
  },

  decoration = {
    shadow = {
      enabled = true,
      range = 18,
      render_power = 3,
      offset = "0 6",
      color = "rgba(3a2f1a38)",
      color_inactive = "rgba(3a2f1a18)",
    },
  },
})

-- >>> motion (jaf)
-- Paper: soft and unhurried -- windows settle like a page laid down, workspaces turn with a gentle fade.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("paper", { type = "bezier", points = { { 0.37, 0.0 }, { 0.63, 1.0 } } })
hl.curve("settle", { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 4.6, bezier = "settle" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.8, bezier = "settle", style = "popin 96%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3.0, bezier = "paper", style = "popin 96%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5.0, bezier = "paper", style = "slidefade 12%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3.6, bezier = "settle", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.8, bezier = "paper" })
hl.animation({ leaf = "border", enabled = true, speed = 5, bezier = "paper" })
-- <<< motion
