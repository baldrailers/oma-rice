local teal = "rgb(39d9ce)"
local frame = "rgb(314653)"
local pink = "rgb(ff6099)"

hl.config({
  general = {
    border_size = 1,
    col = { active_border = teal, inactive_border = frame },
  },
  group = {
    col = { border_active = teal, border_inactive = frame },
    groupbar = {
      gradients = false,
      indicator_height = 3,
      indicator_gap = 2,
      rounding = 3,
      text_color = "rgb(d9f1f0)",
      text_color_inactive = "rgb(7f9ba6)",
      col = { active = teal, inactive = frame, locked_active = pink, locked_inactive = "rgb(694158)" },
    },
  },
  decoration = {
    rounding = 6,
    shadow = {
      enabled = true,
      range = 9,
      render_power = 3,
      color = "rgba(070c13cc)",
      color_inactive = "rgba(070c1388)",
    },
  },
})

-- >>> motion (jaf)
-- Stage cue: windows spring in on the beat with a small overshoot, workspaces cross-fade like a lighting change.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("beat", { type = "bezier", points = { { 0.34, 1.4 }, { 0.64, 1.0 } } })
hl.curve("cue", { type = "bezier", points = { { 0.4, 0.0 }, { 0.2, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.6, bezier = "beat" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.4, bezier = "beat", style = "popin 85%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.4, bezier = "cue", style = "popin 85%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4.0, bezier = "cue", style = "slidefade 20%" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3.0, bezier = "beat", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.2, bezier = "cue" })
hl.animation({ leaf = "border", enabled = true, speed = 4, bezier = "cue" })
-- <<< motion
