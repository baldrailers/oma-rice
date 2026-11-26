local active_border_color = {
  colors = { "rgb(788266)", "rgb(394737)" },
  angle = 90,
}
local inactive_border_color = "rgb(455345)"
local phosphor = "rgb(a9f88a)"
local amber = "rgb(e1b77c)"

hl.config({
  general = {
    -- The bar's click-through overlay supplies the four focus brackets.
    border_size = 0,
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
    groupbar = {
      gradients = false,
      indicator_height = 3,
      indicator_gap = 3,
      rounding = 3,
      text_color = phosphor,
      text_color_inactive = "rgb(82ab76)",
      col = {
        active = phosphor,
        inactive = inactive_border_color,
        locked_active = amber,
        locked_inactive = "rgb(88794f)",
      },
    },
  },
  decoration = {
    rounding = 0,
    shadow = { enabled = false },
  },
})

-- >>> motion (jaf)
-- Field terminal: readouts snap on with a stepped feel, workspaces switch with a quick vertical page flip.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("relay", { type = "bezier", points = { { 0.1, 0.9 }, { 0.2, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.2, bezier = "relay" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.0, bezier = "relay", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "relay", style = "popin 92%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.4, bezier = "relay", style = "slidevert" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 1.8, bezier = "relay", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.0, bezier = "relay" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "relay" })
-- <<< motion
