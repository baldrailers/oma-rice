return function(show_titlebar)
  hl.config({
    general = {
      border_size = 1,
      col = {
        active_border = "rgb(526d85)",
        inactive_border = "rgb(394e62)",
      },
    },
    decoration = {
      rounding = 3,
      shadow = {
        enabled = true,
        sharp = true,
        range = 2,
        offset = { 5, 7 },
        color = "rgba(213346e8)",
        color_inactive = "rgba(213346a8)",
      },
    },
  })

  if not show_titlebar then return end

  local window = [[window = "address:%WINDOW%"]]
  local maximize = "hyprctl dispatch 'hl.dsp.window.fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'"
  local button = "rgb(40596e)"
  local text = "rgb(e4e4d3)"

  require("hypr.no-titlebars")({
    enabled = true,
    workspace_tag = "",
    bar_height = 30,
    bar_color = "rgb(526d85)",
    bar_color_inactive = "rgb(46627b)",
    col = { text = text },
    bar_text_font = "DejaVu Sans",
    bar_text_size = 12,
    bar_text_align = "left",
    bar_buttons_alignment = "right",
    bar_part_of_window = true,
    bar_precedence_over_border = true,
    bar_padding = 10,
    bar_button_padding = 4,
    button_rounding = 2,
    button_border_size = 1,
    button_border_color = "rgb(647d91)",
    inactive_button_color = "rgb(40596e)",
    on_double_click = maximize,
  }, {
    { bg_color = button, fg_color = text, size = 18, icon = "×",
      action = "hyprctl dispatch 'hl.dsp.window.close({ " .. window .. " })'" },
    { bg_color = button, fg_color = text, size = 18, icon = "□", action = maximize },
    { bg_color = button, fg_color = text, size = 18, icon = "−",
      action = "omarchy-hyprland-window-minimize %WINDOW%" },
  })
end
