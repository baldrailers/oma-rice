-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Window-shape shaders (hypr/shaders/window-shape: cut corners, border and
-- shadow styles), loaded only when the running Hyprland matches their version.
-- looknfeel.lua also loads them on every reload; this covers a fresh login.
o.exec_on_start("jaf-window-shape --load")
