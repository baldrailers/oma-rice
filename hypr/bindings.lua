-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Omarchy root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- Command palette (jaf.palette) on SUPER + SPACE: apps, windows, menu actions,
-- keybindings, calculator, shell and web in one box. The Omarchy menu moves to
-- SUPER + ALT + SPACE (was: Apps menu, which the palette covers).
hl.unbind("SUPER + SPACE")
o.bind("SUPER + SPACE", "Command palette", "omarchy-shell shell toggle jaf.palette '{}'")
hl.unbind("SUPER + ALT + SPACE")
o.bind("SUPER + ALT + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Unfocused windows: opaque (default) <-> 0.70 translucent, for all windows.
-- Complements SUPER + BACKSPACE, which toggles just the focused window.
-- The flag file is read by looknfeel.lua.
o.bind("SUPER + ALT + BACKSPACE", "Toggle unfocused window transparency",
  "f=${XDG_STATE_HOME:-$HOME/.local/state}/oma-rice/inactive-translucent; "
  .. "if [ -e \"$f\" ]; then rm \"$f\"; m='Unfocused windows: opaque'; "
  .. "else mkdir -p \"${f%/*}\" && touch \"$f\"; m='Unfocused windows: translucent'; fi; "
  .. "hyprctl reload >/dev/null; omarchy-notification-send \"$m\"")

-- Focused window more transparent / more opaque, 5% a step; hold to keep going
-- (bin/jaf-window-opacity). The level sticks to the window, focused or not.
o.bind("SUPER + code:34", "Focused window more transparent", "jaf-window-opacity down", { repeating = true })
o.bind("SUPER + code:35", "Focused window more opaque", "jaf-window-opacity up", { repeating = true })

-- Desktop widgets (jaf.desktop-widgets): arrange, add or remove them. Esc or
-- Done leaves edit mode.
o.bind("SUPER + ALT + W", "Edit desktop widgets", "omarchy-shell jaf.widgets edit")
o.bind("SUPER + ALT + SHIFT + W", "Toggle desktop widgets", "omarchy-shell jaf.widgets toggleShown")

-- Phosphor's CRT screen shader on/off (bin/jaf-crt-toggle). Remembered across
-- theme switches and reboots; off saves a little battery and sharpens text.
o.bind("SUPER + ALT + C", "Toggle CRT effect", "jaf-crt-toggle")

-- Bar auto-hide on/off (jaf.bar). Flips "autoHide" in shell.json's bar section;
-- the shell reloads it live. Sits next to SUPER + SHIFT + SPACE (bar on/off).
o.bind("SUPER + SHIFT + ALT + SPACE", "Toggle bar auto-hide",
  "f=$HOME/.config/omarchy/shell.json; t=$(mktemp) && "
  .. "jq '.bar.autoHide = ((.bar.autoHide // false) | not)' \"$f\" >\"$t\" && cat \"$t\" >\"$f\"; rm -f \"$t\"; "
  .. "if [ \"$(jq -r '.bar.autoHide' \"$f\")\" = true ]; then m='Bar: auto-hide'; else m='Bar: always visible'; fi; "
  .. "omarchy-notification-send \"$m\"")

-- Move the bar to the next screen edge (top, right, bottom, left); jaf.frame
-- follows. The palette's "Bar as side rail" toggle flips left <-> top.
o.bind("SUPER + CTRL + ALT + SPACE", "Move bar to next edge", "jaf-bar-position next")

-- jaf.frame's drawers: the dashboard drops from the top edge, the session
-- drawer (lock, suspend, log out, reboot, shut down) sits in the bottom-right
-- corner. Both also open on hover: the top edge, or the bottom-right corner.
o.bind("SUPER + ALT + D", "Dashboard", "omarchy-shell jaf.frame toggle dashboard")
o.bind("SUPER + CTRL + ESCAPE", "Session drawer", "omarchy-shell jaf.frame toggle session")

-- Zen mode (hypr/zen.lua, bin/jaf-zen): one app at a time, edge to edge, the
-- bar and frame folded away until a hot edge or corner calls them. SUPER + Z
-- everywhere on this machine; SUPER + SHIFT + Z just this workspace.
o.bind("SUPER + Z", "Zen mode", "jaf-zen")
o.bind("SUPER + SHIFT + Z", "Zen mode for this workspace", "jaf-zen here")

-- jaf-rice: the look's tunables and the palette's settings (a GTK app,
-- github.com/baldrailers/jaf-rice). Floats, centred, so the desktop it changes stays in view.
o.bind("SUPER + ALT + R", "Rice settings", "omarchy-launch-or-focus dev.jaf.Rice jaf-rice")
o.window({ class = "dev\\.jaf\\.Rice" }, { float = true, center = true, size = { 900, 640 } })

-- Close window, confirming YouTube Music's "Leave site?" prompt, which Chrome
-- dims the window for but never draws (bin/jaf-window-close).
hl.unbind("SUPER + W")
o.bind("SUPER + W", "Close window", "jaf-window-close")

-- Disable monitor scaling up (was: omarchy-hyprland-monitor-scaling up); too easy to hit by accident
hl.unbind("SUPER + SLASH")
-- Disable monitor scaling down (was: omarchy-hyprland-monitor-scaling down)
hl.unbind("SUPER + ALT + SLASH")

-- Volume keys step by 1 on the monitor speakers jaf-monitor-volume drives (one
-- notch of the monitor's 0-100 volume) and by 5 elsewhere (bin/jaf-volume-key).
-- Was: Omarchy's shell volume shortcut, always 5.
local jaf_volume_key = os.getenv("HOME") .. "/.local/bin/jaf-volume-key"
o.rebind("XF86AudioRaiseVolume", "Volume up", jaf_volume_key .. " up", { locked = true, repeating = true })
o.rebind("XF86AudioLowerVolume", "Volume down", jaf_volume_key .. " down", { locked = true, repeating = true })

-- Divvy-style grid (jaf.divvy) on SUPER + D: snap the active window to a
-- region of the screen. Floating workspaces only; elsewhere it says so.
o.bind("SUPER + D", "Snap window to a grid", "omarchy-shell shell toggle jaf.divvy '{}'")

-- Holding SUPER turns the workspace pips in the bar (jaf.workspaces) into their
-- numbers. Press/release send a custom Hyprland event straight to the shell's
-- event socket ("custom>>jaf-super>>1|0"), so nothing is spawned per keypress.
-- Bound without the SUPER modifier: at keydown Hyprland has not yet added
-- SUPER to the active mods, so "SUPER + Super_L" would never match the press.
-- Non-consuming, so every SUPER chord still works as before. Hyprland 0.57
-- refuses a bind's release while the session is locked, while a window
-- inhibits shortcuts or during input capture, and a SUPER chord can land in
-- any of those (lock, or a workspace whose window grabs the keyboard), which
-- left the numbers up after SUPER was let go. The flags let the release
-- through; the key still reaches the app.
for _, key in ipairs({ "Super_L", "Super_R" }) do
  o.bind_hold(key,
    "Show workspace numbers", function() hl.dispatch(hl.dsp.event("jaf-super>>1")) end,
    "Hide workspace numbers", function() hl.dispatch(hl.dsp.event("jaf-super>>0")) end,
    { non_consuming = true, locked = true, dont_inhibit = true, allow_input_capture = true })
end

-- SUPER + grave: a Quake terminal. foot drops down from the top in
-- special:quake, sized and animated by hypr/quake.lua (a copy of the stock
-- qconsole without its agent seed). The first press starts foot there; after
-- that the key shows and hides it. Was: the stock qconsole, seeded with the
-- default agent (Claude).
o.rebind("SUPER + grave", "Toggle Quake terminal", function()
  if #hl.get_workspace_windows("special:quake") > 0 then
    hl.dispatch(hl.dsp.workspace.toggle_special("quake"))
  else
    hl.exec_cmd("uwsm-app -- foot", { workspace = "special:quake" })
  end
end)
o.rebind("SUPER + SHIFT + grave", "Move window to Quake terminal", hl.dsp.window.move({ workspace = "special:quake", follow = false }))
