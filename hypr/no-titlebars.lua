-- Suppress Omarchy’s default floating-workspace titlebars unless a theme opts in.
--
-- Omarchy's workspace-modes.lua loads its hyprbars build
-- (omarchy-hyprland-titlebars) the moment a workspace floats and turns it on
-- for every window there, after the user config has run, so turning
-- plugin:hyprbars off in a later file doesn't stick. Skipping the load does:
-- without a theme opt-in, Hyprland unloads the plugin on the next reload.
--
-- The buttons have keys: Super+Q close, Super+F fullscreen (Super+Alt+F full
-- width), Super+M minimize to the dock, Super + left drag to move, Super +
-- right drag to resize.
--
-- Must be required before default.hypr.omarchy (see hyprland.lua). Delete the
-- require to get the titlebars back.

local TITLEBARS = "omarchy-hyprland-titlebars"
local load = hl.plugin.load

hl.plugin.load = function(path, ...)
  if type(path) == "string" and path:find(TITLEBARS, 1, true) then
    return
  end
  return load(path, ...)
end

-- A theme can opt into compositor titlebars. Omarchy's floating-workspace
-- handler may still see the plugin, so keep its stock config and button
-- registrations from replacing the active theme's settings.
return function(options, buttons)
  local path = "/usr/lib/omarchy-hyprland-titlebars/titlebars.so"
  local library = io.open(path, "r")
  if not library then return end
  library:close()

  load(path)
  local bars = hl.plugin.hyprbars
  if not bars then return end

  local config = hl.config
  config({ plugin = { hyprbars = options } })
  hl.config = function(values, ...)
    local titlebar_options = values.plugin and values.plugin.hyprbars
    if titlebar_options and titlebar_options.workspace_tag == "omarchy-floating-workspace" then
      return
    end
    return config(values, ...)
  end

  local add_button = bars.add_button
  local actions = {}
  bars.add_button = function(button)
    if actions[button.action] then return end
    actions[button.action] = true
    return add_button(button)
  end
  for _, button in ipairs(buttons) do
    bars.add_button(button)
  end
end
