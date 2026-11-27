-- Learn how to configure Hyprland: https://wiki.hypr.land/Configuring/Start/

-- Omarchy's bootstrap keeps path setup out of this user config.
dofile((os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/bootstrap.lua")

-- Disable all Omarchy default bindings. Add your own in hypr/bindings.lua.
-- omarchy_default_bindings = false
--
-- Or disable only bindings for Omarchy's preinstalled apps/web apps while
-- keeping core window-manager bindings:
-- omarchy_preinstalled_bindings = false

-- Record every described keybinding so the command palette (jaf.palette) can
-- list and run them. Must come before any binding is made.
require("hypr.palette")

-- Keep Hyprland's FALLBACK output from claiming a workspace block. Must come
-- before the Omarchy defaults, which load monitor-workspaces.
require("hypr.monitor-workspaces-guard")

-- No titlebars on floating workspaces (skips Omarchy's hyprbars plugin). Must
-- come before the Omarchy defaults.
require("hypr.no-titlebars")

-- Load Omarchy defaults.
require("default.hypr.omarchy")

-- Put your personal overrides in these files. They're loaded after Omarchy's
-- defaults so package updates can improve the defaults without rewriting your
-- ~/.config/hypr files.
require("hypr.monitors")
-- Nitro: a spare headless output so a monitor dropping off HDMI can't crash Hyprland.
require("hypr.spare-output")
require("hypr.input")
require("hypr.bindings")
require("hypr.quake")
require("hypr.looknfeel")
-- Zen mode (SUPER + Z): one app at a time, edge to edge, per workspace.
require("hypr.zen")
require("hypr.autostart")

-- Toggle config flags dynamically.
require("default.hypr.toggles")

-- New windows on floating workspaces open where they overlap the least.
require("hypr.floating-placement")

-- Add any other personal Hyprland configuration below.
-- o.window("qemu", { workspace = "5" })

-- Don't let windows steal focus when they ask for attention.
--
-- Hyprland's misc:focus_on_activate honours xdg-activation requests, so a
-- notification action or a background app finishing work yanks the keyboard
-- away mid-typing. With this off, the window stays put and Hyprland flags it
-- urgent instead; jaf.workspaces renders that as an urgent pip, so attention is
-- visible in the bar rather than disruptive.
hl.config({
  misc = {
    focus_on_activate = false,
  },
})

-- Pin apps to workspace slots so they always land in the same place.
--
-- Slots, not workspace numbers: Omarchy gives every monitor its own block of
-- ten (laptop panel 1-10, the next monitor 11-20, ...; see
-- default/hypr/monitor-workspaces.lua). A plain `workspace = "4"` rule always
-- meant the laptop's 4, so with the panel off and only an external monitor on,
-- Signal and Viber sat on 4/5 as "guests" and the bar showed 4 and 5 twice.
-- This hook moves each one, quietly, to slot 4/5 of the focused monitor's block.
-- While hyprmoncfg's global plan is active it uses workspaces 4/5 themselves,
-- wherever the plan puts them (interleave: 4 on the Dell, 5 on the AOC).
--
-- Patterns are Lua patterns matched against the lowercased initial class. Class
-- names come from `hyprctl clients -j`; the Facebook web app is a Chromium PWA,
-- so its class is the extension id rather than anything readable. Viber's class
-- is usually ViberPC, so it's matched loosely.
--
-- 4: Telegram and Signal.
-- 5: Slack, Facebook and Viber.
local pinned_slots = {
  { "org%.telegram%.desktop", 4 },
  { "signal", 4 },
  { "slack", 5 },
  { "^chrome%-kippjfofjhjlffjecoapiogbkgbpmgej%-", 5 },
  -- On the Nitro, Facebook is a Chrome "open as window" shortcut, classed by URL
  -- (chrome-www.facebook.com__messages_...-Profile_1) rather than an app id.
  { "^chrome%-www%.facebook%.com__", 5 },
  { "viber", 5 },
}

hl.on("window.open", function(window)
  local class = string.lower(window.initial_class or window.class or "")
  for _, pin in ipairs(pinned_slots) do
    if class:find(pin[1]) then
      local monitor = hl.get_active_monitor()
      if not monitor or not o.workspaces then
        return
      end
      -- Under a global workspace plan (hyprmoncfg sets o.workspaces.enabled =
      -- false; see hypr/hyprmoncfg-monitors.lua) numbers are global and the
      -- plan decides the monitor, so the slot is the workspace itself.
      local id = o.workspaces.enabled == false and pin[2] or o.workspaces.workspace_id(monitor, pin[2])
      if not (window.workspace and window.workspace.id == id) then
        hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = false, window = "address:" .. window.address }))
      end
      return
    end
  end
end)

-- Picture-in-picture: 440x248, centred at the top just under the bar (38 px
-- from the top). Keyboard moves/resizes and the remembered size are in
-- hypr/pip.lua, required right after these rules.
--
-- Overrides Omarchy's pip.lua, which sizes PiP to 600x338 and places it with
-- monitor_w-window_w-40 -- but window_w is read while Chrome's PiP still has
-- its small opening size, so it landed too far right and hung off the screen
-- once it grew. These place it from the final width instead,
-- and load after Omarchy's rules, so they win. Keep size and offsets in step.
o.window({ tag = "pip" }, {
  size = { 440, 248 },
  move = { "((monitor_w-440)/2)", "38" },
})
-- Google Meet's pop-out: same size, bottom-right corner.
o.window({ tag = "chromium-based-browser", title = "^Meet - .+" }, {
  size = { 440, 248 },
  move = { "(monitor_w-451)", "(monitor_h-259)" },
})
require("hypr.pip")

-- Hold slots 4 and 5 to one tiling layout, on every monitor's block (4/5,
-- 14/15, 24/25, ...).
--
-- NOTE: these lines load after default.hypr.toggles, so they take precedence
-- over anything SUPER+L saved into ~/.local/state/omarchy/workspace-layouts/.
-- That is the point -- "always the same layout" -- but it does mean the SUPER+L
-- toggle no longer sticks on 4 and 5.
for block = 0, 4 do
  hl.workspace_rule({ workspace = tostring(block * 10 + 4), layout = "dwindle" })
  hl.workspace_rule({ workspace = tostring(block * 10 + 5), layout = "dwindle" })
end

-- Hardware video decode on Intel (iHD), unless NVIDIA is primary (see below and
-- uwsm/env): Omarchy's default/hypr/nvidia.lua sets
-- LIBVA_DRIVER_NAME=nvidia when it detects an NVIDIA card; this loads after it.
-- The same value is in ~/.config/uwsm/env for apps started via uwsm-app.
--
-- Do NOT pin glvnd to Mesa (__EGL_VENDOR_LIBRARY_FILENAMES=50_mesa.json): on the
-- Acer Nitro the HDMI port is wired to the NVIDIA dGPU, and Hyprland needs
-- NVIDIA's EGL to drive it -- with the pin, HDMI is detected but stays dark
-- ("eglInitialize ... DRI2: failed to load driver", "initMgpu: no renderer").
--
-- iHD only exists for Intel, so only pin it where an Intel GPU (PCI vendor
-- 0x8086) is present; on other machines, e.g. AMD, libva autodetects.
local function has_intel_gpu()
  for i = 0, 7 do
    local f = io.open("/sys/class/drm/card" .. i .. "/device/vendor")
    if f then
      local vendor = f:read("l")
      f:close()
      if vendor == "0x8086" then return true end
    end
  end
  return false
end
-- Skipped when uwsm/env made NVIDIA the primary GPU (AQ_DRM_DEVICES): apps then
-- open VA-API on NVIDIA's render node, which iHD can't drive.
if has_intel_gpu() and not os.getenv("AQ_DRM_DEVICES") then
  hl.env("LIBVA_DRIVER_NAME", "iHD")
end

-- HyprMod managed settings
require("hyprland-gui")

-- Added by hyprmoncfg: its generated monitor rules load last, so nothing before this can override the applied layout.
do local path = os.getenv("HOME") .. "/.config/hypr/hyprmoncfg-monitors.lua"; local file = io.open(path, "r"); if file then file:close(); dofile(path) end end
