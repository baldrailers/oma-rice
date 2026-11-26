import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Divvy-style window grid for floating workspaces (SUPER + D, see
// hypr/bindings.lua). Opens a grid over the active window's monitor: drag
// across cells and the window takes that region on release. Keys: arrows move
// the selection, Shift+arrows grow or shrink it from its far edge, Enter
// applies, Esc cancels. The selection starts on the cells the window covers.
//
// Only acts on a floating window on a floating workspace (Omarchy tags those
// omarchy-floating-workspace); elsewhere it says so and closes.
//
// Grid size: [ and ] take a column away or add one, - and = a row (the wheel
// and Shift+wheel too). It's remembered per monitor, by EDID description, in
// ~/.config/omarchy/extensions/jaf-divvy.json ("monitors"); top-level "rows"
// and "columns" there apply to monitors without their own. Otherwise 4 rows by
// 6 columns, or 12 on screens at least twice as wide as tall (halves, thirds
// and quarters all line up).
// Regions keep general:gaps_out from the screen edge and between cells, and
// stay clear of the bar's reserved area.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property string pluginId: (root.manifest && root.manifest.id) || "jaf.divvy"
  readonly property string configPath: Quickshell.env("HOME") + "/.config/omarchy/extensions/jaf-divvy.json"
  readonly property string workspaceTag: "omarchy-floating-workspace"

  property bool opened: false
  property bool ready: false
  property var config: ({})

  // The window and its monitor, read when opened. Monitor geometry is logical
  // (scaled) and relative to the monitor; x/y place it on the desktop.
  property string address: ""
  property var mon: ({ name: "", desc: "", x: 0, y: 0, w: 1, h: 1, left: 0, top: 0, right: 0, bottom: 0 })
  property int gap: 10

  // The usable area, inside the reserved space and the outer gap.
  readonly property real ux: mon.left + gap
  readonly property real uy: mon.top + gap
  readonly property real uw: Math.max(1, mon.w - mon.left - mon.right - gap * 2)
  readonly property real uh: Math.max(1, mon.h - mon.top - mon.bottom - gap * 2)

  readonly property int maxRows: 24
  readonly property int maxColumns: 48
  function number(v, hi) {
    v = Number(v)
    return isFinite(v) && v >= 1 && v <= hi ? Math.round(v) : 0
  }
  // This monitor's saved grid, else the top-level one, else the default.
  readonly property var saved: root.config.monitors && root.mon.desc ? (root.config.monitors[root.mon.desc] || ({})) : ({})
  readonly property int rows: number(saved.rows, maxRows) || number(root.config.rows, maxRows) || 4
  readonly property int columns: number(saved.columns, maxColumns) || number(root.config.columns, maxColumns) || (uw / uh >= 2 ? 12 : 6)
  readonly property real cw: uw / columns
  readonly property real ch: uh / rows

  // Selection, in cells: (ax, ay) where it started, (bx, by) the far corner.
  property int ax: 0
  property int ay: 0
  property int bx: 0
  property int by: 0
  property bool dragging: false
  readonly property int c0: Math.min(ax, bx)
  readonly property int c1: Math.max(ax, bx)
  readonly property int r0: Math.min(ay, by)
  readonly property int r1: Math.max(ay, by)

  // A cell range -> its rectangle on the monitor, half a gap in from inner edges.
  function region(a, b, r, s) {
    var x0 = ux + a * cw, x1 = ux + (b + 1) * cw
    var y0 = uy + r * ch, y1 = uy + (s + 1) * ch
    if (a > 0) x0 += gap / 2
    if (b < columns - 1) x1 -= gap / 2
    if (r > 0) y0 += gap / 2
    if (s < rows - 1) y1 -= gap / 2
    return { x: Math.round(x0), y: Math.round(y0), w: Math.round(x1 - x0), h: Math.round(y1 - y0) }
  }
  readonly property var selection: region(c0, c1, r0, r1)

  function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }
  function cellAt(px, py) {
    return { c: clamp(Math.floor((px - ux) / cw), 0, columns - 1), r: clamp(Math.floor((py - uy) / ch), 0, rows - 1) }
  }

  // ------------------------------------------------------------ lifecycle

  function open(payloadJson) {
    root.ready = false
    root.dragging = false
    root.opened = true
    configFile.reload()
    probe.running = true
  }

  function close() {
    root.opened = false
    root.ready = false
    root.dragging = false
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  function ping() { return "ok" }

  function notify(text) {
    Quickshell.execDetached(["omarchy-notification-send", "-u", "low", "Divvy", text])
  }

  function load(raw) {
    var parts = String(raw || "").split("\n@@\n")
    var win = null, monitors = [], gaps = null
    try { win = JSON.parse(parts[0]) } catch (e) { win = null }
    try { monitors = JSON.parse(parts[1]) } catch (e) { monitors = [] }
    try { gaps = JSON.parse(parts[2]) } catch (e) { gaps = null }

    var tags = win && Array.isArray(win.tags) ? win.tags : []
    var onFloating = tags.some(function(t) { return t === root.workspaceTag || t === root.workspaceTag + "*" })
    if (!win || !/^0x[0-9a-f]+$/.test(String(win.address || "")) || !win.floating || !onFloating) {
      root.notify("Works on floating workspaces only")
      root.dismiss()
      return
    }

    var m = (Array.isArray(monitors) ? monitors : []).filter(function(x) { return x.id === win.monitor })[0]
    if (!m) { root.dismiss(); return }
    var scale = Number(m.scale) || 1
    var w = Math.floor(m.width / scale), h = Math.floor(m.height / scale)
    if ((m.transform || 0) % 2 === 1) { var t = w; w = h; h = t }
    var r = Array.isArray(m.reserved) ? m.reserved : [0, 0, 0, 0]

    var g = 10
    var custom = gaps && (gaps.css !== undefined ? gaps.css : (gaps.custom !== undefined ? gaps.custom : gaps.int))
    if (typeof custom === "number") g = custom
    else if (custom) { var n = parseInt(String(custom), 10); if (isFinite(n)) g = n }

    root.address = win.address
    root.gap = clamp(g, 0, 200)
    root.mon = { name: String(m.name || ""), desc: String(m.description || "").slice(0, 200), x: m.x, y: m.y, w: w, h: h,
                 left: r[0] || 0, top: r[1] || 0, right: r[2] || 0, bottom: r[3] || 0 }

    // Start on the cells the window covers.
    var wx = win.at[0] - m.x, wy = win.at[1] - m.y
    var a = cellAt(wx + 1, wy + 1), b = cellAt(wx + win.size[0] - 1, wy + win.size[1] - 1)
    root.ax = a.c; root.ay = a.r; root.bx = b.c; root.by = b.r

    root.ready = true
  }

  // Unmaximize first: a maximized window ignores move and resize.
  function apply() {
    var s = root.selection
    var x = Math.round(root.mon.x + s.x), y = Math.round(root.mon.y + s.y)
    var target = "address:" + root.address
    var lua = "local w = '" + target + "'; " +
      "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized', action = 'unset', window = w })); " +
      "hl.dispatch(hl.dsp.window.resize({ x = " + s.w + ", y = " + s.h + ", relative = false, window = w })); " +
      "hl.dispatch(hl.dsp.window.move({ x = " + x + ", y = " + y + ", relative = false, window = w }))"
    Quickshell.execDetached(["hyprctl", "eval", lua])
    root.dismiss()
  }

  // Change the grid by dc columns and dr rows, save it for this monitor, and
  // keep the selection inside it.
  function resizeGrid(dc, dr) {
    var cols = clamp(root.columns + dc, 1, root.maxColumns)
    var rws = clamp(root.rows + dr, 1, root.maxRows)
    if (cols === root.columns && rws === root.rows) return
    var cfg = JSON.parse(JSON.stringify(root.config || {}))
    if (typeof cfg.monitors !== "object" || cfg.monitors === null || Array.isArray(cfg.monitors)) cfg.monitors = {}
    if (root.mon.desc) cfg.monitors[root.mon.desc] = { rows: rws, columns: cols }
    else { cfg.rows = rws; cfg.columns = cols }
    root.config = cfg
    // FileView won't create a missing file; write it with sh (contents as an argument).
    Quickshell.execDetached(["sh", "-c", 'mkdir -p "${1%/*}" && printf "%s\\n" "$2" > "$1.tmp" && mv -f "$1.tmp" "$1"',
                             "sh", root.configPath, JSON.stringify(cfg, null, 2)])
    root.ax = clamp(root.ax, 0, cols - 1); root.bx = clamp(root.bx, 0, cols - 1)
    root.ay = clamp(root.ay, 0, rws - 1); root.by = clamp(root.by, 0, rws - 1)
  }

  function moveBy(dc, dr, grow) {
    if (grow) {
      root.bx = clamp(root.bx + dc, 0, columns - 1)
      root.by = clamp(root.by + dr, 0, rows - 1)
      return
    }
    var nc = clamp(c0 + dc, 0, columns - 1 - (c1 - c0)) - c0
    var nr = clamp(r0 + dr, 0, rows - 1 - (r1 - r0)) - r0
    root.ax += nc; root.bx += nc; root.ay += nr; root.by += nr
  }

  FileView {
    id: configFile
    path: root.configPath
    printErrors: false
    onLoaded: { try { root.config = JSON.parse(text()) || ({}) } catch (e) { root.config = ({}) } }
    onLoadFailed: root.config = ({})
  }

  Process {
    id: probe
    command: ["sh", "-c", "hyprctl activewindow -j; printf '\\n@@\\n'; hyprctl monitors -j; printf '\\n@@\\n'; hyprctl getoption general:gaps_out -j"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (root.opened) root.load(text)
    }
  }

  // ----------------------------------------------------------------- UI

  PanelWindow {
    id: panel
    visible: root.opened && root.ready
    screen: Quickshell.screens.filter(function(s) { return s.name === root.mon.name })[0] || null
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "jaf-divvy"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    // Keyboard focus only takes once the surface is mapped, so ask when it
    // becomes visible and again shortly after.
    onVisibleChanged: if (visible) { keys.forceActiveFocus(); focusRetry.restart() }
    Timer { id: focusRetry; interval: 60; onTriggered: keys.forceActiveFocus() }

    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.3)
    }

    Repeater {
      model: root.rows * root.columns
      Rectangle {
        required property int index
        readonly property int c: index % root.columns
        readonly property int r: Math.floor(index / root.columns)
        readonly property var cell: root.region(c, c, r, r)
        x: cell.x; y: cell.y; width: cell.w; height: cell.h
        radius: Style.cornerRadius
        color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.06)
        border.width: 1
        border.color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.25)
      }
    }

    Rectangle {
      x: root.selection.x; y: root.selection.y
      width: root.selection.w; height: root.selection.h
      radius: Style.cornerRadius
      color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.28)
      border.width: 2
      border.color: Commons.Color.accent
      Behavior on x { NumberAnimation { duration: Style.duration(70) } }
      Behavior on y { NumberAnimation { duration: Style.duration(70) } }
      Behavior on width { NumberAnimation { duration: Style.duration(70) } }
      Behavior on height { NumberAnimation { duration: Style.duration(70) } }

      Text {
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: (root.c1 - root.c0 + 1) + " × " + (root.r1 - root.r0 + 1) + "   " + root.selection.w + " × " + root.selection.h
        color: Commons.Color.foreground
        font.pixelSize: Style.font.body
      }
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      y: root.mon.h - root.mon.bottom - height - root.gap - Style.space(8)
      textFormat: Text.PlainText
      text: "Grid " + root.columns + " × " + root.rows + "   ·   Drag to choose   ·   arrows move   ·   Shift+arrows resize   ·   [ ] columns   ·   - = rows   ·   Enter apply   ·   Esc cancel"
      color: Commons.Color.foreground
      opacity: 0.8
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      onPressed: function(mouse) {
        if (mouse.button === Qt.RightButton) { root.dismiss(); return }
        var cell = root.cellAt(mouse.x, mouse.y)
        root.ax = root.bx = cell.c
        root.ay = root.by = cell.r
        root.dragging = true
      }
      onPositionChanged: function(mouse) {
        if (!root.dragging) return
        var cell = root.cellAt(mouse.x, mouse.y)
        root.bx = cell.c
        root.by = cell.r
      }
      onReleased: function(mouse) {
        if (root.dragging && mouse.button === Qt.LeftButton) { root.dragging = false; root.apply() }
      }
      onWheel: function(wheel) {
        var step = wheel.angleDelta.y > 0 ? 1 : (wheel.angleDelta.y < 0 ? -1 : 0)
        if (!step) return
        if (wheel.modifiers & Qt.ShiftModifier) root.resizeGrid(0, step)
        else root.resizeGrid(step, 0)
      }
    }

    Item {
      id: keys
      focus: true
      Keys.onPressed: function(event) {
        var grow = (event.modifiers & Qt.ShiftModifier) !== 0
        if (event.key === Qt.Key_Escape) root.dismiss()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.apply()
        else if (event.key === Qt.Key_Left || event.key === Qt.Key_H) root.moveBy(-1, 0, grow)
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_L) root.moveBy(1, 0, grow)
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) root.moveBy(0, -1, grow)
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) root.moveBy(0, 1, grow)
        else if (event.key === Qt.Key_BracketLeft) root.resizeGrid(-1, 0)
        else if (event.key === Qt.Key_BracketRight) root.resizeGrid(1, 0)
        else if (event.key === Qt.Key_Minus || event.key === Qt.Key_Underscore) root.resizeGrid(0, -1)
        else if (event.key === Qt.Key_Equal || event.key === Qt.Key_Plus) root.resizeGrid(0, 1)
        else return
        event.accepted = true
      }
    }
  }
}
