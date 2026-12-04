-- jaf: zen mode. Tablet-style: one app at a time, edge to edge, with no gaps,
-- border, rounding or shadow. SUPER + Z switches it on or off everywhere (this
-- machine), SUPER + SHIFT + Z just the workspace you're on (bin/jaf-zen).
--
-- This file is the Hyprland half: the look (a workspace rule), "one app at a
-- time" (the focused tiled window is always maximized, which Hyprland allows
-- for only one window per workspace, so any others wait behind it) and "one
-- app per workspace" (an app opened where another already is moves to the next
-- free workspace on that monitor, so SUPER + TAB walks through the apps). The
-- shell half is in jaf.frame, jaf.bar and jaf.desktop-widgets, which read the
-- same state file: on a zen workspace that has an app, the bar and the frame
-- fold away and the hot edges and corners take over; with no app the
-- workspace is a home screen, bar and desktop widgets showing.
--
-- rice.json "zen" (per machine under machines.<host>; jaf-rice's Edges &
-- corners section edits it):
--   "all": true          every workspace is zen; SUPER + SHIFT + Z switches
--                        single ones off. Without it, single ones on.
--   "apps": ["obsidian"] apps (window class, any part, any case) that make
--                        their workspace zen while they're on it, unless it
--                        was switched off.
--   "ownWorkspace": true one app per workspace (the default).
-- Special workspaces and the Nitro's spare output are never zen.
--
-- State: ~/.local/state/jaf/zen.json,
--   {"all": false, "workspaces": ["2"], "off": ["5"], "auto": ["7"]}
-- "workspaces" switched on, "off" switched off, "auto" zen for a listed app;
-- "all" is copied from rice.json for the shell.
-- `hyprctl eval 'jaf_zen_toggle()'` toggles the active workspace,
-- jaf_zen_set("2", true) sets one, jaf_zen_refresh() re-reads rice.json.

local HOME = os.getenv("HOME")
local DIR = HOME .. "/.local/state/jaf"
local STATE = DIR .. "/zen.json"
local RICE = (os.getenv("XDG_CONFIG_HOME") or (HOME .. "/.config")) .. "/omarchy/rice.json"
local PLAN = (os.getenv("XDG_CONFIG_HOME") or (HOME .. "/.config")) .. "/hypr/hyprmoncfg-monitors.lua"

local all = false
local apps = {}         -- lower-case pieces of window classes
local own = true        -- one app per workspace
local on = {}           -- switched on (matters while all is off)
local off = {}          -- switched off
local auto = {}         -- zen because a listed app is on it
local ruled = {}        -- workspaces that have had a zen rule written

-- ---------------------------------------------------------------- state

local function names_in(text, key)
  local out = {}
  local list = text:match('"' .. key .. '"%s*:%s*%[(.-)%]') or ""
  for name in list:gmatch('"(.-)"') do out[name] = true end
  return out
end

local function load()
  on, off = {}, {}
  local f = io.open(STATE, "r")
  if not f then return end
  local text = f:read("*a") or ""
  f:close()
  on = names_in(text, "workspaces")
  off = names_in(text, "off")
end

-- all, ownWorkspace, then the apps, one per line.
local function read_rice()
  all, own, apps = false, true, {}
  local p = io.popen("h=$(cat /etc/hostname 2>/dev/null || uname -n); jq -r --arg h \"$h\" "
    .. "'((.zen // {}) * (.machines[$h].zen // {})) as $z | ($z.all // false), ($z.ownWorkspace // true), (($z.apps // [])[] | tostring)' '"
    .. RICE .. "' 2>/dev/null")
  if not p then return end
  local n = 0
  for line in p:lines() do
    n = n + 1
    if n == 1 then all = line == "true"
    elseif n == 2 then own = line ~= "false"
    elseif line ~= "" then apps[#apps + 1] = line:lower() end
  end
  p:close()
end

local function list(set)
  local names = {}
  for name in pairs(set) do names[#names + 1] = '"' .. name:gsub('[\\"]', "") .. '"' end
  table.sort(names)
  return "[" .. table.concat(names, ", ") .. "]"
end

local function save()
  os.execute("mkdir -p '" .. DIR .. "'")
  -- Written in place, not renamed over: the shell watches this file, and a
  -- watch on a file that gets replaced can go quiet (the bar then kept a
  -- stale zen state). A half-written read fails to parse and is retried.
  local f = io.open(STATE, "w")
  if not f then return end
  f:write('{"all": ' .. tostring(all) .. ', "workspaces": ' .. list(on) .. ', "off": ' .. list(off)
    .. ', "auto": ' .. list(auto) .. '}\n')
  f:close()
end

-- ---------------------------------------------------------------- which

local function eligible(name)
  return name ~= "" and not name:match("^special") and name ~= "spare" and name ~= "name:spare"
end

local function is_zen(name)
  name = tostring(name)
  if not eligible(name) or off[name] then return false end
  return all or on[name] == true or auto[name] == true
end

local function listed(window)
  local class = window and window.class and tostring(window.class):lower() or ""
  if class == "" then return false end
  for _, piece in ipairs(apps) do
    if class:find(piece, 1, true) then return true end
  end
  return false
end

-- An app's own window: tiled, or floated only by Omarchy's floating workspace
-- mode (default/hypr/workspace-modes.lua tags those; its open rule leaves
-- modal dialogs and apps with float rules of their own untagged). Those are
-- handled by zen_app below.
local MODE_TAGS = { "omarchy-mode-floated", "omarchy-mode-opened*", "omarchy-mode-opened" }
-- Modal dialogs, tagged as they map (the Lua window has no modal field).
local MODAL_TAGS = { "jaf-zen-modal*", "jaf-zen-modal" }
hl.window_rule({ name = "jaf-zen-modal", match = { modal = true }, tag = "+jaf-zen-modal" })

local function has_tag(window, tags)
  for _, tag in ipairs(tags) do
    for _, w in ipairs(hl.get_windows({ tag = tag }) or {}) do
      if w.address == window.address then return true end
    end
  end
  return false
end

local function tiled(window)
  if not (window and window.mapped) then return false end
  return not window.floating or has_tag(window, MODE_TAGS)
end

-- A window floating by a rule of its own (a settings app, say) fills the
-- screen too when it's alone on its workspace: then it's that workspace's
-- app. Over another app (a volume popup, picture-in-picture) it stays a
-- float, and a modal dialog always does.
local function alone(window)
  for _, w in ipairs(hl.get_workspace_windows(tostring(window.workspace.name)) or {}) do
    if w.address ~= window.address and w.mapped then return false end
  end
  return true
end

local function zen_app(window)
  if tiled(window) then return true end
  return window and window.mapped and window.floating and window.workspace
    and not has_tag(window, MODAL_TAGS) and alone(window)
end

-- ---------------------------------------------------------------- look

-- A selector of our own, so the zen rule stacks on top of any rule the config
-- already has for the workspace: a rule written with the same selector would
-- replace that one (and lose, say, hyprland.lua's fixed layouts on 4 and 5).
local function selector(name)
  local id = tonumber(name)
  if id then return "r[" .. id .. "-" .. id .. "]" end
  return "n[s:" .. name .. "]"
end

local function rule(name, zen)
  if zen then
    ruled[name] = true
    hl.workspace_rule({
      workspace = selector(name),
      gaps_in = 0, gaps_out = 0,
      -- The theme's rounding stays: a zen window's corners match the notch
      -- and the frame's outline, which follow the same radius.
      no_border = true, no_shadow = true,
    })
  elseif ruled[name] then
    -- A rule can't be removed, only replaced: back to the global look.
    hl.workspace_rule({
      workspace = selector(name),
      gaps_in = hl.get_config("general.gaps_in"),
      gaps_out = hl.get_config("general.gaps_out"),
      no_border = false, no_rounding = false, no_shadow = false,
    })
  end
end

-- fullscreen: 0 none, 1 maximized, 2 fullscreen. A real fullscreen (a game,
-- a video) is left alone. A floating-mode window is maximized too, and goes
-- back to where it floated when zen ends.
local function toggle_max(window)
  hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle", window = "address:" .. window.address }))
end

local function maximize(window)
  if not zen_app(window) or not window.workspace or not is_zen(window.workspace.name) then return end
  if (window.fullscreen or 0) ~= 0 then return end
  toggle_max(window)
end

local function unmaximize_all(name)
  for _, window in ipairs(hl.get_workspace_windows(name)) do
    if window.fullscreen == 1 then toggle_max(window) end
  end
end

local function apply(name, was)
  local now = is_zen(name)
  rule(name, now)
  if was and not now then unmaximize_all(name) end
end

local function snapshot()
  local out = {}
  for _, ws in ipairs(hl.get_workspaces() or {}) do
    local name = tostring(ws.name)
    out[name] = is_zen(name)
  end
  return out
end

local function apply_existing(before)
  for _, ws in ipairs(hl.get_workspaces() or {}) do
    local name = tostring(ws.name)
    apply(name, before and before[name])
  end
end

local swipe   -- below: the workspace animation follows zen

local function settle()
  maximize(hl.get_active_window())
  hl.exec_scheduled_prop_refresh_immediately()
  swipe()
end

-- Recount the workspaces a listed app is on; rule and save only on a change.
local function recount_auto()
  local before = snapshot()
  local next = {}
  if #apps > 0 then
    for _, window in ipairs(hl.get_windows() or {}) do
      if window.mapped and window.workspace and listed(window) then
        local name = tostring(window.workspace.name)
        if eligible(name) then next[name] = true end
      end
    end
  end
  local changed = false
  for name in pairs(next) do if not auto[name] then changed = true end end
  for name in pairs(auto) do if not next[name] then changed = true end end
  if not changed then return end
  auto = next
  apply_existing(before)
  save()
end

-- ---------------------------------------------------------------- one app per workspace

-- The workspaces this monitor uses, in order: hyprmoncfg's plan when its
-- generated file binds numbered workspaces to monitors (the T14's interleave),
-- otherwise Omarchy's block of ten around the current one.
local function monitor_ids(monitor, current)
  local ids = {}
  local f = io.open(PLAN, "r")
  if f and monitor then
    local text = f:read("*a") or ""
    f:close()
    local name, desc = tostring(monitor.name or ""), "desc:" .. tostring(monitor.description or "")
    for call in text:gmatch("hl%.workspace_rule%s*%(%s*(%b{})") do
      local id = tonumber(call:match('workspace%s*=%s*"?(%d+)"?') or "")
      local mon = call:match('monitor%s*=%s*"([^"]+)"')
      if id and mon and (mon == name or mon == desc) then ids[#ids + 1] = id end
    end
  elseif f then
    f:close()
  end
  if #ids > 0 then
    table.sort(ids)
    return ids
  end
  local base = math.floor((current - 1) / 10) * 10
  for i = 1, 10 do ids[i] = base + i end
  return ids
end

-- The next free workspace after `current` on its monitor, wrapping round:
-- no windows on it, and not open on another monitor.
local function free_workspace(current, monitor)
  local ids = monitor_ids(monitor, current)
  local start = 1
  for i, id in ipairs(ids) do
    if id == current then start = i break end
  end
  for step = 1, #ids do
    local id = ids[(start + step - 1) % #ids + 1]
    if id ~= current then
      local ws = hl.get_workspace(tostring(id))
      local elsewhere = ws and ws.monitor and monitor and ws.monitor.name ~= monitor.name
      if not elsewhere and #(hl.get_workspace_windows(tostring(id)) or {}) == 0 then return id end
    end
  end
  return nil
end

-- An app opened where another tiled app already is (on a zen workspace, or a
-- listed app anywhere) moves to a free workspace of its own, and focus goes
-- with it. With nowhere free it stays and waits its turn behind.
local function give_own_workspace(window)
  if not own or not tiled(window) or not window.workspace then return end
  local name = tostring(window.workspace.name)
  local id = tonumber(name)
  if not id or id < 1 or not eligible(name) then return end
  local zen_here = is_zen(name)
  if not zen_here and not listed(window) then return end
  local others = 0
  for _, w in ipairs(hl.get_workspace_windows(name) or {}) do
    if w.address ~= window.address and tiled(w) then others = others + 1 end
  end
  if others == 0 then return end
  local target = free_workspace(id, window.workspace.monitor or hl.get_active_monitor())
  if not target then return end
  -- Switched on by hand (not everywhere, not a listed app): the new
  -- workspace is switched on too, so the app lands in zen.
  if zen_here and not all and not listed(window) then on[tostring(target)] = true end
  hl.dispatch(hl.dsp.window.move({ workspace = tostring(target), follow = true, window = "address:" .. window.address }))
  -- Arriving, the app pushed the one there out of maximized; put it back.
  for _, w in ipairs(hl.get_workspace_windows(name) or {}) do
    if tiled(w) then maximize(w) break end
  end
end

-- ---------------------------------------------------------------- swipe
-- Workspaces slide sideways, like swiping between apps on a tablet, while
-- the workspace you're on is zen; otherwise looknfeel.lua's vertical slide.
-- Hyprland has one workspace animation, so it's set again on every switch:
-- the next switch away from a zen workspace swipes.
local swiping = nil
function swipe()
  local ws = hl.get_active_workspace()
  local horizontal = ws ~= nil and is_zen(ws.name)
  if horizontal == swiping then return end
  swiping = horizontal
  hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "easeOutQuint",
    style = horizontal and "slide" or "slidevert" })
end

-- ---------------------------------------------------------------- commands

function jaf_zen_set(name, zen)
  name = tostring(name)
  if not eligible(name) then return end
  local was = is_zen(name)
  if zen then
    off[name] = nil
    if not all and not auto[name] then on[name] = true end
  else
    on[name] = nil
    off[name] = true
    -- With nothing making it zen any more, "off" has nothing to hold back.
    if not all and not auto[name] then off[name] = nil end
  end
  apply(name, was)
  save()
  settle()
end

function jaf_zen_toggle(name)
  if not name then
    local ws = hl.get_active_workspace()
    if not ws then return end
    name = tostring(ws.name)
  end
  jaf_zen_set(name, not is_zen(name))
end

-- Zen everywhere on or off, live (bin/jaf-zen, SUPER + Z, also saves it to
-- rice.json). Either way the single-workspace exceptions are cleared, so "on"
-- is every workspace and "off" is none (listed apps still bring zen along).
function jaf_zen_all(enable)
  local before = snapshot()
  all = enable and true or false
  on, off = {}, {}
  apply_existing(before)
  save()
  settle()
end

-- Re-read rice.json (jaf_rice_apply calls this after jaf-rice saves).
function jaf_zen_refresh()
  local before = snapshot()
  read_rice()
  auto = {}
  apply_existing(before)
  recount_auto()
  save()
  settle()
end

-- ---------------------------------------------------------------- events

hl.on("workspace.active", function() swipe() end)
hl.on("config.reloaded", function() swiping = nil; swipe() end)

-- A new workspace picks up its look as it appears.
hl.on("workspace.created", function(ws)
  if ws and ws.name then apply(tostring(ws.name), false) else apply_existing() end
end)

hl.on("window.open", function(window)
  window = window or hl.get_active_window()
  give_own_workspace(window)
  recount_auto()
  settle()
end)
hl.on("window.destroy", function()
  recount_auto()
end)
-- The focused app is the one on screen: a closed app handing focus back,
-- SUPER + TAB, the palette or a click in the app strip all end in a focus
-- change.
hl.on("window.active", function()
  maximize(hl.get_active_window())
end)
hl.on("window.move_to_workspace", function()
  recount_auto()
  maximize(hl.get_active_window())
end)

load()
read_rice()
apply_existing()
recount_auto()
save()
swipe()
