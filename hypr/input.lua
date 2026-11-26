-- Keep only your personal input overrides here. Uncommented settings below
-- replace Omarchy's defaults.

-- Caps Lock acts as Escape.
-- Omarchy's default is "compose:caps,shift:both_capslock_cancel", which puts
-- Compose on Caps Lock. Overriding kb_options here drops Compose; Caps Lock
-- itself stays reachable by tapping both Shifts.
hl.config({
  input = {
    kb_options = "caps:escape,shift:both_capslock_cancel",
  },
})

-- Touchpad dragging for a small pad.
-- The T14's pad is short, so a screenshot region (or any long selection) runs
-- out of room mid-drag; with drag_lock off, lifting to reposition ended the
-- drag and the region snapped shut halfway. drag_lock = 2 is libinput's
-- "sticky" lock: after a tap-and-drag the drag holds through any number of
-- lifts and repositions, and a single tap releases it. (1 is the timeout lock,
-- which lets go a moment after you lift -- too soon on a pad this size.)
-- drag_3fg = 1 adds three-finger drag: rest three fingers and move, no tap.
-- No three-finger gestures are bound here, so nothing competes for it.
hl.config({
  input = {
    touchpad = {
      drag_lock = 2,
      drag_3fg = 1,
    },
  },
})

-- ThinkPad TrackPoint: stick + buttons, buttons only, or off (the default);
-- and the touchpad's speed.
-- Picked with bin/jaf-pointer-toggle (or the quick-settings panel), which
-- leaves flag files here; keep the three configs in step with that script.
-- The stick and buttons are one device, so "buttons only" zeroes the stick's
-- acceleration curve instead of disabling it. Matched by name, so machines
-- without this device are unaffected.
do
  local state = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/jaf/pointer/"
  local function on(flag)
    local f = io.open(state .. flag .. "-on")
    if f then f:close() end
    return f ~= nil
  end
  local tp = { name = "tpps/2-elan-trackpoint" }
  if on("trackpoint") then
    -- Flat (linear) curve at the saved speed, -0.4 by default; see
    -- `jaf-pointer-toggle speed`.
    local speed = -0.4
    local f = io.open(state .. "trackpoint-speed")
    if f then speed = tonumber(f:read("l")) or speed; f:close() end
    tp.enabled, tp.accel_profile, tp.sensitivity, tp.scroll_method = true, "flat", speed, "on_button_down"
  elseif on("buttons") then
    tp.enabled, tp.accel_profile, tp.scroll_method = true, "custom 1 0 0", "no_scroll"
  else
    tp.enabled = false
  end
  hl.device(tp)

  -- Per-pad default speeds, matched by device name so each applies only on the
  -- machine that has that pad. Keep in step with jaf-pointer-toggle.
  --   elan050a:01-04f3:3158-touchpad  Acer Nitro AN515-55's built-in pad
  for name, speed in pairs({
    ["elan050a:01-04f3:3158-touchpad"] = 0.3,
  }) do
    hl.device({ name = name, sensitivity = speed })
  end

  -- Touchpad speed (`jaf-pointer-toggle speed touchpad`): the file holds the
  -- device name, then the speed, as data, and overrides the default above.
  -- Unset leaves the default, or the global setting for any other pad.
  local f = io.open(state .. "touchpad-speed")
  if f then
    local name, speed = f:read("l"), tonumber(f:read("l"))
    f:close()
    if name and name ~= "" and speed then hl.device({ name = name, sensitivity = speed }) end
  end
end

-- Keyboard layout and options.
-- See https://wiki.hypr.land/Configuring/Basics/Variables/#input
-- hl.config({
--   input = {
--     -- Use multiple keyboard layouts and switch between them with Left Alt + Right Alt.
--     kb_layout = "us,dk,eu",
--     kb_options = "compose:caps,shift:both_capslock_cancel,grp:alts_toggle",
--
--     -- Use a specific keyboard variant if needed (e.g. intl for international keyboards).
--     kb_variant = "intl",
--
--     -- Change speed of keyboard repeat.
--     repeat_rate = 40,
--     repeat_delay = 250,
--
--     -- Start with numlock on by default.
--     numlock_by_default = true,
--
--     -- Increase sensitivity for mouse/trackpad (default: 0).
--     sensitivity = 0.35,
--
--     -- Turn off mouse acceleration (default: adaptive).
--     accel_profile = "flat",
--
--     touchpad = {
--       -- Use natural (inverse) scrolling.
--       natural_scroll = true,
--
--       -- Use two-finger clicks for right-click instead of lower-right corner.
--       clickfinger_behavior = true,
--
--       -- Control the speed of your scrolling.
--       scroll_factor = 0.4,
--
--       -- Enable the touchpad while typing.
--       disable_while_typing = false,
--
--       -- Left-click-and-drag with three fingers.
--       drag_3fg = 1,
--     },
--   },
-- })

-- App-specific touchpad scroll speeds.
-- o.window("(Alacritty|kitty|foot)", { scroll_touchpad = 1.5 })
-- o.window("com.mitchellh.ghostty", { scroll_touchpad = 0.2 })

-- Four-finger gestures (added for the Magic Trackpad, apply to every touchpad).
-- On four fingers so they don't fight drag_3fg above.
-- Left/right swipes between workspaces; up/down toggles the scratchpad,
-- exactly as Super+S does. (The tracked action = "special" gesture only
-- flickered the screen, with the scratchpad empty at least, so this fires
-- the plain toggle once the swipe ends instead.)
-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/
hl.gesture({ fingers = 4, direction = "horizontal", action = "workspace" })
hl.gesture({ fingers = 4, direction = "vertical", action = function() hl.dispatch(hl.dsp.workspace.toggle_special("scratchpad")) end })

-- Enable touchpad gestures for changing workspaces.
-- See https://wiki.hypr.land/Configuring/Advanced-and-Cool/Gestures/
-- hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Enable touchpad gestures for moving focus (helpful on scrolling layout).
-- hl.gesture({ fingers = 3, direction = "left", action = function() hl.dispatch(hl.dsp.focus({ direction = "l" })) end })
-- hl.gesture({ fingers = 3, direction = "right", action = function() hl.dispatch(hl.dsp.focus({ direction = "r" })) end })

-- Focus follows the mouse on floating workspaces too. Omarchy's
-- workspace-modes.lua switches input:follow_mouse to 0 (click to focus) when a
-- floating workspace becomes active, on workspace.active and monitor.focused,
-- and back afterwards. Its handler runs after these, so put hover focus back a
-- moment later (a 1 ms oneshot timer, as Omarchy itself uses).
do
  local function hover_focus()
    hl.timer(function() hl.config({ input = { follow_mouse = 1 } }) end, { type = "oneshot", timeout = 1 })
  end
  hl.on("workspace.active", hover_focus)
  hl.on("monitor.focused", hover_focus)
  hover_focus()
end
