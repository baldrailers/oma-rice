-- Keybinding registry for jaf.palette (the Super+Space command palette).
--
-- Every Omarchy binding is a Lua closure, so `hyprctl binds` only reports
-- `__lua <n>` and there is no way to run one by name from outside. This wraps
-- hl.bind / hl.unbind before any binding is made and keeps each described
-- binding's dispatcher, so the palette can list them and run one:
--
--   hyprctl repl 'return jaf_palette_binds()'   -- "<index>\t<keys>\t<description>" lines
--   hyprctl eval 'jaf_palette_run(<index>)'
--
-- Must be required before default.hypr.omarchy (see hyprland.lua). The whole
-- config re-runs on reload, so the registry is rebuilt with it.

local entries = {}
local by_keys = {}

local bind = hl.bind
local unbind = hl.unbind

hl.bind = function(keys, dispatcher, opts)
  local description = type(opts) == "table" and opts.description or nil
  if description and description ~= "" then
    local entry = { keys = keys, description = description, dispatcher = dispatcher }
    if by_keys[keys] then
      entries[by_keys[keys]] = entry
    else
      entries[#entries + 1] = entry
      by_keys[keys] = #entries
    end
  end
  return bind(keys, dispatcher, opts)
end

hl.unbind = function(keys, ...)
  local index = by_keys[keys]
  if index then
    entries[index] = false
    by_keys[keys] = nil
  end
  return unbind(keys, ...)
end

function jaf_palette_binds()
  local lines = {}
  for index, entry in ipairs(entries) do
    if entry then
      lines[#lines + 1] = index .. "\t" .. entry.keys .. "\t" .. entry.description
    end
  end
  return table.concat(lines, "\n")
end

function jaf_palette_run(index)
  local entry = entries[tonumber(index)]
  if not entry then return "unknown" end
  if type(entry.dispatcher) == "function" then
    entry.dispatcher()
  else
    hl.dispatch(entry.dispatcher)
  end
  return "ok"
end
