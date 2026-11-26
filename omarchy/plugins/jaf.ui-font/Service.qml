import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// Per-theme shell UI font.
//
// Omarchy themes cannot carry a font family: Style.fontFamily is a writable
// property on the Style singleton, hardcoded to the "monospace" fontconfig
// alias, and shell.toml's [font] section only overrides sizes. So this service
// watches which theme is active and assigns the family itself.
//
// Assigning Style.fontFamily restyles every shell surface at once -- bar,
// menus, polkit, emojis, clipboard, notifications, OSD and lock -- because both
// Style.font.family and Style.menuFontFamily derive from it.
//
// The terminal is unaffected either way: foot/alacritty name their family
// explicitly rather than resolving the monospace alias, so `omarchy font set`
// stays the terminal's knob and this is the UI's.
Item {
  id: root
  property var shell: null

  // Themes not listed here fall back to the shell default, i.e. whatever
  // `omarchy font set` has pointed the monospace alias at.
  readonly property string defaultFamily: "monospace"
  readonly property var themeFonts: ({
    "lightgrid": "Orbitron",
    "lightgrid-red": "Orbitron",
    "hexmesh": "Chakra Petch",
    "hexmesh-day": "Chakra Petch",
    "manga": "Oxanium",
    "manga-night": "Oxanium",
    "cyberpunk": "Oxanium",
    "cyberpunk-day": "Oxanium",
    "cyberpunk-matrix": "Oxanium",
    "cyberpunk-matrix-day": "Oxanium",
    "cyberpunk-noir": "Oxanium",
    "cyberpunk-noir-day": "Oxanium",
    "cyberpunk-ember": "Oxanium",
    "cyberpunk-ember-day": "Oxanium",
    "notebook": "Patrick Hand",
    "phosphor": "VT323",
    "service-bay": "Saira",
    "service-bay-day": "Saira",
    "updraft": "Rajdhani",
    "updraft-day": "Rajdhani"
  })

  property string themeName: ""
  readonly property string desiredFamily: themeFonts[themeName] || defaultFamily

  function apply() {
    // Guarded so the fontFamily change handler below cannot recurse.
    if (Style.fontFamily !== desiredFamily) Style.fontFamily = desiredFamily
  }

  onDesiredFamilyChanged: apply()
  Component.onCompleted: apply()

  // A theme switch pushes a new palette through shell IPC and can reassign
  // fontFamily back to the alias; re-apply so the choice survives that.
  Connections {
    target: Style
    function onFontFamilyChanged() { root.apply() }
  }

  // omarchy-theme-set writes the active slug here on every switch. Watched so
  // the font follows the theme live, with no shell restart.
  FileView {
    id: themeNameFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    // text() is stale inside the change signal, so route changes through
    // reload() -> onLoaded, the same pattern Color.qml uses for shell.toml.
    onFileChanged: reload()
    onLoaded: root.themeName = text().replace(/^\s+|\s+$/g, "")
    onLoadFailed: root.themeName = ""
  }
}
