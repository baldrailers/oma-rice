-- New windows on floating workspaces open where they overlap the least.
--
-- Omarchy's workspace-modes.lua opens every window on a floating workspace at
-- one size (at most 1100x760), centred, stepped at most 48 px from the last,
-- so on a wide screen each new window lands nearly on top of the previous one.
-- This moves a newly opened one to the free spot nearest the middle of the
-- screen; with no free spot left, to the one that covers the least of the
-- other windows.
--
-- Only windows the mode floated as they opened (tag omarchy-mode-opened):
-- dialogs and apps with float rules of their own keep their place, and so do
-- windows carried in from another workspace.

local OPENED_TAG = "omarchy-mode-opened"
local STEP = 16 -- px between candidate positions

local function opened_by_mode(window)
  for _, tag in ipairs(window.tags or {}) do
    if tag == OPENED_TAG or tag == OPENED_TAG .. "*" then return true end
  end
  return false
end

local function overlap(ax, ay, aw, ah, bx, by, bw, bh)
  local w = math.min(ax + aw, bx + bw) - math.max(ax, bx)
  local h = math.min(ay + ah, by + bh) - math.max(ay, by)
  if w <= 0 or h <= 0 then return 0 end
  return w * h
end

local function place(address)
  local window = hl.get_window("address:" .. address)
  if not window or not window.floating or not window.monitor or not window.workspace then return end
  if (window.fullscreen or 0) ~= 0 then return end

  local m = window.monitor
  local scale = m.scale or 1
  local width, height = math.floor(m.width / scale), math.floor(m.height / scale)
  if (m.transform or 0) % 2 == 1 then width, height = height, width end
  local r = m.reserved or {}
  local gap = 10
  local gaps = hl.get_config("general.gaps_out")
  if type(gaps) == "table" then gap = gaps.top or gaps[1] or gap elseif tonumber(gaps) then gap = tonumber(gaps) end

  local left = m.x + (r.left or 0) + gap
  local top = m.y + (r.top or 0) + gap
  local right = m.x + width - (r.right or 0) - gap
  local bottom = m.y + height - (r.bottom or 0) - gap

  local ww, wh = window.size.x, window.size.y
  if ww <= 0 or wh <= 0 or ww > right - left or wh > bottom - top then return end

  -- The other windows there, each grown by the gap so neighbours keep it.
  local others = {}
  for _, other in ipairs(hl.get_workspace_windows(tostring(window.workspace.id))) do
    if other.address ~= address and other.floating and (other.hidden ~= true) then
      table.insert(others, { other.at.x - gap, other.at.y - gap, other.size.x + 2 * gap, other.size.y + 2 * gap })
    end
  end
  if #others == 0 then return end

  local cx, cy = (left + right - ww) / 2, (top + bottom - wh) / 2
  local best, best_cover, best_dist
  local function try(x, y)
    local cover = 0
    for _, o in ipairs(others) do cover = cover + overlap(x, y, ww, wh, o[1], o[2], o[3], o[4]) end
    local dist = (x - cx) ^ 2 + (y - cy) ^ 2
    if not best or cover < best_cover or (cover == best_cover and dist < best_dist) then
      best, best_cover, best_dist = { x, y }, cover, dist
    end
  end
  -- A grid over the screen, plus the spots flush against each other window,
  -- so a window can sit exactly beside its neighbour.
  for y = top, bottom - wh, STEP do
    for x = left, right - ww, STEP do try(x, y) end
    try(right - ww, y)
  end
  for x = left, right - ww, STEP do try(x, bottom - wh) end
  for _, o in ipairs(others) do
    for _, x in ipairs({ o[1] + o[3], o[1] - ww }) do
      for _, y in ipairs({ o[2], o[2] + o[4] - wh, cy }) do
        if x >= left and x + ww <= right and y >= top and y + wh <= bottom then try(x, y) end
      end
    end
  end

  local x, y = math.floor(best[1]), math.floor(best[2])
  if x ~= window.at.x or y ~= window.at.y then
    hl.dispatch(hl.dsp.window.move({ x = x, y = y, relative = false, window = "address:" .. address }))
  end
end

hl.on("window.open", function(window)
  if not opened_by_mode(window) then return end
  local address = window.address
  -- Let the open rule's size and the app's first resize settle first.
  hl.timer(function() place(address) end, { type = "oneshot", timeout = 120 })
end)
