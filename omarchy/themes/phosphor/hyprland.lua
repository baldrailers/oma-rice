-- Phosphor: every window is a lit region of an amber CRT -- a thin amber edge
-- with the phosphor's bloom spilling around it, the inactive ones dimmed.
local active_border_color = "rgb(ffb000)"
local inactive_border_color = "rgba(7a4d0088)"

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

    -- Tab bar for grouped windows (SUPER + G) in reverse video, as a terminal
    -- highlights: the focused tab is solid amber with black lettering, the rest
    -- amber text on dark. Locked groups go hot red-orange.
    groupbar = {
      font_family = "VT323",
      font_size = 14,
      font_weight_active = "normal",
      font_weight_inactive = "normal",
      height = 20,
      gradients = true,
      indicator_height = 0,
      gaps_in = 4,
      gaps_out = 4,
      rounding = 2,
      gradient_rounding = 2,
      text_color = "rgb(0c0700)",
      text_color_inactive = "rgba(ffb000b3)",
      text_color_locked_active = "rgb(0c0700)",
      text_color_locked_inactive = "rgba(ff5533b3)",
      col = {
        active = "rgb(ffb000)",
        inactive = "rgba(1c1204f2)",
        locked_active = "rgb(ff5533)",
        locked_inactive = "rgba(3d1608f2)",
      },
    },
  },

  -- Phosphor bloom: a soft amber glow around the focused window, a faint one
  -- around the rest.
  decoration = {
    shadow = {
      enabled = true,
      range = 14,
      render_power = 3,
      color = "rgba(ffb00066)",
      color_inactive = "rgba(0402003a)",
    },
  },
})

-- CRT screen shader: scanlines, bloom, a gentle tube curve and vignette. On by
-- default with this theme; SUPER + ALT + C (jaf-crt-toggle) turns it off and
-- remembers that, to save battery or get crisp text for a screen share. Other
-- themes set no shader, so it clears on any theme switch.
local crt_off = io.open((os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/jaf/crt-off", "r")
if crt_off then
  crt_off:close()
else
  hl.config({ decoration = { screen_shader = os.getenv("HOME") .. "/.config/hypr/shaders/crt.frag" } })
end

-- >>> motion (jaf)
-- Power on: windows open from a bright horizontal line and close back into it,
-- the way a tube warms up and collapses; workspaces cut over like a channel
-- change. Theme-owned motion: Hyprland reloads on every theme switch, so this
-- replaces the defaults only while the theme is active.
hl.curve("tube", { type = "bezier", points = { { 0.1, 0.8 }, { 0.2, 1.0 } } })
hl.curve("collapse", { type = "bezier", points = { { 0.7, 0.0 }, { 0.9, 0.4 } } })
hl.animation({ leaf = "windows", enabled = true, speed = 2.6, bezier = "tube" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.4, bezier = "tube", style = "gnomed" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.6, bezier = "collapse", style = "gnomed" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.6, bezier = "tube", style = "fade" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 2.2, bezier = "tube", style = "fade" })
hl.animation({ leaf = "fade", enabled = true, speed = 2.2, bezier = "tube" })
hl.animation({ leaf = "border", enabled = true, speed = 3, bezier = "tube" })
-- <<< motion
