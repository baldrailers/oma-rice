require("hypr.heisei-retro")(false)

-- >>> motion (jaf)
-- Desktop calm: windows open with a short plain zoom and close quickly, workspaces slide like a screen redraw.
-- Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("desk", { type = "bezier", points = { { 0.25, 0.1 }, { 0.25, 1.0 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 3.4, bezier = "desk" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 3.0, bezier = "desk", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.2, bezier = "desk", style = "popin 90%" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3.6, bezier = "desk", style = "slide" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.6, bezier = "desk", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.0, bezier = "desk" })
hl.animation({ leaf = "border", enabled = true, speed = 4, bezier = "desk" })
-- <<< motion
