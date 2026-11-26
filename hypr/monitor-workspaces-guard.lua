-- Keep Hyprland's FALLBACK output out of Omarchy's per-monitor workspace blocks.
--
-- When no real monitor is active (lid shut before the external display wakes,
-- or between unplug and replug), Hyprland creates a headless output named
-- FALLBACK. Omarchy's default/hypr/monitor-workspaces.lua hands it a block of
-- ten like any monitor and remembers it forever in
-- ~/.local/state/omarchy/monitor-workspaces, so the laptop panel ended up on
-- 21-30 and pinned apps (Slack on 5) landed in a block no bar showed.
--
-- Rather than edit the package file, this loads Omarchy's module with two small
-- patches: connected() skips FALLBACK, and load_blocks() drops any FALLBACK row
-- already saved (the next save then rewrites the file without it). The Nitro's
-- SPARE output (hypr/spare-output.lua) is skipped the same way. If upstream
-- changes the code so a patch no longer applies, the module loads unpatched and
-- a notification says so, instead of breaking workspaces.
--
-- Must be required before default.hypr.omarchy.

local name = "default.hypr.monitor-workspaces"
local path = (os.getenv("OMARCHY_PATH") or "/usr/share/omarchy") .. "/default/hypr/monitor-workspaces.lua"

local patches = {
  {
    find = "if not monitor.is_mirror and monitor.name ~= gone then",
    replace = 'if not monitor.is_mirror and monitor.name ~= gone and monitor.name ~= "FALLBACK" and monitor.name ~= "SPARE" then',
  },
  {
    find = "if block then\n      blocks[identity] = tonumber(block)",
    replace = 'if block and identity ~= "FALLBACK" and identity ~= "SPARE" then\n      blocks[identity] = tonumber(block)',
  },
}

local function plain_replace(source, find, replace)
  local start, finish = source:find(find, 1, true)
  if not start then
    return nil
  end
  return source:sub(1, start - 1) .. replace .. source:sub(finish + 1)
end

package.preload[name] = function()
  local file = io.open(path, "r")
  local source = file and file:read("a")
  if file then
    file:close()
  end

  if source then
    local patched = source
    for _, patch in ipairs(patches) do
      patched = patched and plain_replace(patched, patch.find, patch.replace)
    end

    local chunk = patched and load(patched, "@" .. path)
    if chunk then
      return chunk(name)
    end
  end

  os.execute("notify-send -u critical 'monitor-workspaces-guard' "
    .. "'Omarchy changed monitor-workspaces.lua; FALLBACK guard not applied (hypr/monitor-workspaces-guard.lua).' &")
  return dofile(path)
end
