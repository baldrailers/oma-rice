-- Picture-in-picture: placement and size from the keyboard, and a size that
-- sticks between PiPs.
--
--   SUPER + ALT + P             back to top-centre (keeps its size)
--   SUPER + CTRL + ALT + arrows step around a 3x2 grid: left/centre/right
--                               along the top or bottom edge
--   SUPER + CTRL + ALT + = / -  bigger / smaller, aspect kept, staying in
--                               the same grid spot
--
-- None of these need the PiP focused. The last size and grid spot -- from
-- these keys, or a mouse resize/drag, saved when the PiP closes (a dragged PiP
-- counts as the nearest spot) -- are in ~/.local/state/jaf/pip-size as
-- "w h col row", and every new PiP opens there. With no saved state the window
-- rules in hyprland.lua give it 440x248, top-centre.

local STATE = os.getenv("HOME") .. "/.local/state/jaf/pip-size"
local MARGIN = 11   -- from the screen sides and bottom
local UNDER_BAR = 6 -- gap below the bar's reserved area
local STEP = 1.15   -- resize factor per press
local MIN_W, MAX_FRAC = 240, 0.8

local function is_pip(w)
  for _, t in ipairs(w.tags or {}) do
    if t:match("^pip") then return true end
  end
  return false
end

local function pip_window()
  for _, w in ipairs(hl.get_windows()) do
    if is_pip(w) then return w end
  end
end

local function xy(t) return t.x or t[1], t.y or t[2] end

-- Returns w, h, col, row. Older files hold only "w h"; those mean top-centre.
local function saved_state()
  local f = io.open(STATE, "r")
  if not f then return end
  local line = f:read("*l") or ""
  f:close()
  local w, h, xi, yi = line:match("^(%d+)%s+(%d+)%s*(%d*)%s*(%d*)$")
  if not w then return end
  return tonumber(w), tonumber(h), tonumber(xi) or 2, tonumber(yi) or 1
end

local function save_state(w, h, xi, yi)
  local f = io.open(STATE, "w")
  if not f then return end
  f:write(math.floor(w), " ", math.floor(h), " ", xi, " ", yi, "\n")
  f:close()
end

-- Grid positions for a window of size ww x wh on monitor m.
local function slots(m, ww, wh)
  local mw, mh = m.width / m.scale, m.height / m.scale
  local top = (m.reserved.top or m.reserved[2] or 0) + UNDER_BAR
  return { m.x + MARGIN, m.x + (mw - ww) / 2, m.x + mw - ww - MARGIN },
         { m.y + top, m.y + mh - wh - MARGIN }
end

local function nearest(list, v)
  local best, bi = math.huge, 1
  for i, p in ipairs(list) do
    if math.abs(p - v) < best then best, bi = math.abs(p - v), i end
  end
  return bi
end

-- Which grid spot the window is in now (nearest, so a dragged PiP counts too).
local function current_slot(w)
  local ww, wh = xy(w.size)
  local x, y = xy(w.at)
  local xs, ys = slots(w.monitor, ww, wh)
  return nearest(xs, x), nearest(ys, y)
end

-- Size and move the PiP into grid spot (xi, yi); returns the clamped spot.
local function place(w, ww, wh, xi, yi)
  local addr = "address:" .. w.address
  local xs, ys = slots(w.monitor, ww, wh)
  xi = math.max(1, math.min(#xs, xi))
  yi = math.max(1, math.min(#ys, yi))
  hl.dispatch(hl.dsp.window.resize({ x = math.floor(ww), y = math.floor(wh), relative = false, window = addr }))
  hl.dispatch(hl.dsp.window.move({ x = math.floor(xs[xi]), y = math.floor(ys[yi]), relative = false, window = addr }))
  return xi, yi
end

local function step(dx, dy, reset)
  local w = pip_window()
  if not w then return end
  local ww, wh = xy(w.size)
  local xi, yi = current_slot(w)
  if reset then xi, yi, dx, dy = 2, 1, 0, 0 end
  save_state(ww, wh, place(w, ww, wh, xi + dx, yi + dy))
end

local function scale(factor)
  local w = pip_window()
  if not w then return end
  local ww, wh = xy(w.size)
  local m = w.monitor
  local max_w = m.width / m.scale * MAX_FRAC
  local nw = math.max(MIN_W, math.min(max_w, ww * factor))
  local nh = nw * wh / ww
  local xi, yi = current_slot(w)
  save_state(nw, nh, place(w, nw, nh, xi, yi))
end

o.bind("SUPER + ALT + P", "PiP to top centre", function() step(0, 0, true) end)
o.bind("SUPER + CTRL + ALT + LEFT", "PiP left", function() step(-1, 0) end)
o.bind("SUPER + CTRL + ALT + RIGHT", "PiP right", function() step(1, 0) end)
o.bind("SUPER + CTRL + ALT + UP", "PiP to top", function() step(0, -1) end)
o.bind("SUPER + CTRL + ALT + DOWN", "PiP to bottom", function() step(0, 1) end)
o.bind("SUPER + CTRL + ALT + EQUAL", "PiP bigger", function() scale(STEP) end, { repeating = true })
o.bind("SUPER + CTRL + ALT + MINUS", "PiP smaller", function() scale(1 / STEP) end, { repeating = true })

-- New PiP: apply the remembered size and grid spot. Chrome can set the PiP title
-- (and so the pip tag) just after the window opens, so check on title changes
-- too, once per window, after the rules and the app's first resize settle.
local applied = {}
local function restore(window)
  if applied[window.address] or not is_pip(window) then return end
  applied[window.address] = true
  local sw, sh, sx, sy = saved_state()
  if not sw then return end
  local address = window.address
  hl.timer(function()
    for _, w in ipairs(hl.get_windows()) do
      if w.address == address then place(w, sw, sh, sx, sy) return end
    end
  end, { type = "oneshot", timeout = 150 })
end
hl.on("window.open", restore)
hl.on("window.title", restore)

-- Remember mouse resizes and drags too: save the PiP's size and nearest grid
-- spot as it closes.
hl.on("window.close", function(window)
  if not applied[window.address] and not is_pip(window) then return end
  applied[window.address] = nil
  local ww, wh = xy(window.size)
  if ww and ww >= MIN_W and window.monitor then
    save_state(ww, wh, current_slot(window))
  end
end)

-- For scripts and debugging: hyprctl eval 'jaf_pip.scale(1.15)'
jaf_pip = { step = step, scale = scale }
