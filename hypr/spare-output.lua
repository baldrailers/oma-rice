-- A spare headless output on the Acer Nitro, so an external monitor that drops
-- off HDMI can't take Hyprland down with it.
--
-- The Nitro runs lid shut with its panel off, so the HDMI monitor is its only
-- output. Switching that monitor off at its power button unplugs it, as far as
-- the GPU can tell. Hyprland 0.56.2 (and 0.57.2, same code) then has no other
-- monitor to move the workspaces to; it clears focus and leaves them on the
-- dead monitor, and when the shell's layer surfaces close a moment later,
-- CInputManager::refocusLastWindow() runs against that monitor and segfaults.
-- The start-hyprland watchdog restarts it in --safe-mode, without this config
-- or the shell. (Crashes on 2026-11-17 18:36 and 2026-11-18 07:34.)
--
-- With any other enabled output present, CMonitor::onDisconnect() moves the
-- workspaces and the cursor there and the crash path never runs. So while an
-- external monitor is up, a 1280x720 headless output named SPARE sits far off
-- the layout, where the mouse can't reach it. When the monitor comes back,
-- Hyprland returns its workspaces and focus goes back with them.
--
-- It sits to the left (-20000x0): Hyprland places "auto" monitors to the right
-- of the rightmost edge, counted from x = 0, so anything left of 0 leaves them
-- where they were. Placed to the right, it pushed the AOC out to x = 21280.
--
-- SPARE exists only while an external monitor is connected, or while nothing
-- else is left. Once the laptop panel is the only real output (HDMI unplugged
-- and the panel back on, see monitors.lua), it goes, so Omarchy's lid and
-- clamshell scripts, which count any non-FALLBACK output as external, see the
-- same machine they always did. monitor-workspaces-guard.lua keeps SPARE out of
-- the workspace blocks, and the jaf-monitor-* scripts skip it.
--
-- Nitro only, by DMI product name (the T14 always has its panel).

local SPARE = "SPARE"

local product = io.open("/sys/class/dmi/id/product_name", "r")
local is_nitro = product and (product:read("a") or ""):lower():find("nitro", 1, true)
if product then
  product:close()
end
if not is_nitro then
  return
end

hl.monitor({ output = SPARE, mode = "1280x720@30", position = "-20000x0", scale = 1 })
-- Its own named workspace, so it doesn't take a number from a monitor's block
-- (it took 1, the AOC's first, before this).
hl.workspace_rule({ workspace = "name:spare", monitor = SPARE, default = true })

local function internal(name)
  return name:match("^eDP") or name:match("^LVDS") or name:match("^DSI")
end

local function survey()
  local s = { spare = false, spare_focused = false, external = nil, panel = nil }
  for _, monitor in ipairs(hl.get_monitors()) do
    if monitor.name == SPARE then
      s.spare = true
      s.spare_focused = monitor.focused
    elseif monitor.name ~= "FALLBACK" and not monitor.is_mirror then
      if internal(monitor.name) then
        s.panel = s.panel or monitor.name
      else
        s.external = s.external or monitor.name
      end
    end
  end
  return s
end

-- `hyprctl output create` returns before the output exists; don't ask twice.
local creating = false

local function sync()
  local s = survey()
  local real = s.external or s.panel

  if s.external and not s.spare and not creating then
    creating = true
    hl.exec_cmd("hyprctl output create headless " .. SPARE)
    hl.timer(function()
      creating = false
    end, { type = "oneshot", timeout = 5000 })
  elseif s.spare and s.panel and not s.external then
    hl.exec_cmd("hyprctl output remove " .. SPARE)
  end

  -- Nothing on SPARE is visible: hand focus (and the cursor) to a real output.
  if s.spare_focused and real then
    hl.dispatch(hl.dsp.focus({ monitor = real }))
  end
end

sync()

hl.on("monitor.added", function(monitor)
  if monitor and monitor.name == SPARE then
    creating = false
  end
  sync()
end)

-- Hyprland reports a removal from inside the monitor's teardown; look again
-- once it has returned.
hl.on("monitor.removed", function()
  hl.timer(sync, { type = "oneshot", timeout = 1500 })
end)

-- Ctrl+Alt+Tab cycles monitors and would land on SPARE.
hl.on("monitor.focused", function(monitor)
  if monitor and monitor.name == SPARE then
    sync()
  end
end)
