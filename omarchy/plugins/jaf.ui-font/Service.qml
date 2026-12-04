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
    "updraft-day": "Rajdhani",
    "dotmatrix": "Space Grotesk",
    "dotmatrix-day": "Space Grotesk"
  })

  // Shell corner radius while the windows cut their corners
  // (bin/jaf-window-shape's corners = cut2 or cut4). Style.cornerRadius
  // mirrors Hyprland's decoration:rounding, which is then the size of the
  // windows' 45-degree cut (hypr/shaders/window-shape), far too round for
  // menus, popups and the frame. They go square, like the windows' uncut
  // corners; the surfaces jaf draws itself add the cut (jaf.bar's PopupCuts,
  // jaf.notifications, jaf.palette, jaf.osd, jaf.menu). Otherwise the shell
  // follows the mirror.
  property bool windowsCut: false
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/jaf/window-shape.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var corners = ""
      try { corners = JSON.parse(text()).corners || "" } catch (e) {}
      root.windowsCut = corners === "cut2" || corners === "cut4"
    }
    onLoadFailed: root.windowsCut = false
  }

  property string themeName: ""
  readonly property string desiredFamily: themeFonts[themeName] || defaultFamily
  readonly property int desiredCorner: windowsCut ? 0 : -1

  function apply() {
    // Guarded so the change handlers below cannot recurse.
    if (Style.fontFamily !== desiredFamily) Style.fontFamily = desiredFamily
    if (desiredCorner >= 0 && Style.cornerRadius !== desiredCorner) Style.cornerRadius = desiredCorner
  }

  onDesiredFamilyChanged: apply()
  // Leaving a cut theme: let Style re-read the real rounding.
  onDesiredCornerChanged: {
    if (desiredCorner < 0 && typeof Style.refresh === "function") Style.refresh()
    apply()
  }
  Component.onCompleted: apply()

  // A theme switch pushes a new palette through shell IPC and can reassign
  // fontFamily back to the alias; re-apply so the choice survives that.
  Connections {
    target: Style
    function onFontFamilyChanged() { root.apply() }
    // Style re-reads decoration:rounding on Hyprland reloads; re-pin.
    function onCornerRadiusChanged() { root.apply() }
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
