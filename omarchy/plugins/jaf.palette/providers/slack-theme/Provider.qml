import Quickshell
import Quickshell.Io
import QtQuick

// The current Omarchy theme as a Slack sidebar theme string. Enter copies it;
// paste it into a Slack message (a DM to yourself) and click "Switch sidebar
// theme" to apply it. Slack has no way to set a theme from outside, so this is
// the closest to automatic.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  property string themeName: ""

  // Slack's ten slots, in order, with the colors.toml key that fills each
  // (later keys are fallbacks). The active item's text is picked separately.
  readonly property var slots: [
    { name: "Column BG", keys: ["dark_background", "background"] },
    { name: "Menu BG hover", keys: ["darker_background", "selection"] },
    { name: "Active item", keys: ["accent"] },
    { name: "Active item text", keys: [] },
    { name: "Hover item", keys: ["darker_background", "selection"] },
    { name: "Text", keys: ["foreground"] },
    { name: "Active presence", keys: ["green"] },
    { name: "Mention badge", keys: ["red"] },
    { name: "Top nav BG", keys: ["darker_background", "dark_background", "background"] },
    { name: "Top nav text", keys: ["foreground"] }
  ]

  function luminance(hex) {
    var c = [1, 3, 5].map(function(i) {
      var v = parseInt(hex.substr(i, 2), 16) / 255
      return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
    })
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]
  }

  function contrast(a, b) {
    var x = luminance(a), y = luminance(b)
    return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05)
  }

  // Whichever of the theme's background and foreground reads better on the
  // accent, since Slack draws the selected channel's name on it.
  function activeText(c) {
    var light = c.lighter_background || c.background, dark = c.foreground
    if (!light || !dark || !c.accent) return light || dark || "#ffffff"
    return contrast(light, c.accent) >= contrast(dark, c.accent) ? light : dark
  }

  function refresh() {
    var c = provider.palette.themeColors || ({})
    var values = provider.slots.map(function(s) {
      if (!s.keys.length) return provider.activeText(c)
      for (var i = 0; i < s.keys.length; i++) if (c[s.keys[i]]) return c[s.keys[i]]
      return ""
    })
    if (values.some(function(v) { return !v })) { provider.rows = []; return }
    var text = values.join(",").toUpperCase()
    var name = provider.themeName || "current theme"
    provider.rows = [{
      key: "slack-theme", label: "Slack theme: " + name, detail: text,
      keywords: "slack theme sidebar colors colours copy", icon: "", tag: "Slack",
      text: text, name: name,
      previewKind: "text",
      previewText: "Paste into a Slack message and click \"Switch sidebar theme\".\n\n" +
        provider.slots.map(function(s, i) { return values[i].toUpperCase() + "  " + s.name }).join("\n") +
        "\n\n" + text
    }]
    provider.palette.update()
  }

  function opened() { refresh() }
  function entered() { refresh() }

  function actions(row) {
    return [{ label: "Copy Slack theme", icon: "", run: function() {
      provider.palette.copy(row.text, "Slack theme for " + row.name + " copied: paste it in Slack")
    } }]
  }

  Component.onCompleted: refresh()

  // The palette rereads the theme's colours each time it opens; follow along.
  Connections {
    target: provider.palette
    function onThemeColorsChanged() { provider.refresh() }
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      provider.themeName = text().trim().replace(/(^|-)([a-z])/g, function(m, a, b) { return a + b.toUpperCase() }).replace(/-/g, " ")
      provider.refresh()
    }
  }
}
