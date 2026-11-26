import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// Desk calibration for spanned wallpapers (bin/jaf-wallspan).
//
// Every monitor shows the same pattern -- a 20 mm grid, 100 mm major lines,
// diagonals and rings -- drawn in shared desk millimetres through that
// monitor's placement (x, y, tilt). When the placements match the real desk,
// the lines run straight on across every bezel. Move or tilt the pattern on a
// monitor until they do, then save: jaf-wallspan stores the placements for
// this set of monitors and cuts the wallpaper into one image per monitor.
//
//   omarchy-shell jaf.wallspan calibrate     (or: jaf-wallspan calibrate)
//
// Keys: Tab next monitor, arrows/hjkl move the pattern (Shift x10, Ctrl
// fine), [ ] tilt (Shift x10), 0 reset this monitor, Enter save, Esc cancel.
// Mouse: drag moves the pattern on that monitor, the wheel tilts it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property bool saving: false
  property var monitors: []      // from `jaf-wallspan desk`, placements edited live
  property var defaults: ({})     // desc -> placement before editing
  property int selected: 0
  property string keyScreen: ""   // connector that takes the keyboard
  property real ax: 0             // pattern anchor (desk mm), fixed per session
  property real ay: 0
  property int revision: 0        // bumps on every edit; canvases repaint

  // ---- framing (jaf-wallspan frame) ----
  //
  // "calibrate" draws the grid; "frame" draws the wallpaper itself through
  // the saved calibration, so each monitor shows exactly the part that will
  // be cut for it. The image is placed on the desk by a framing: its centre
  // dx, dy (fractions of the desk box) off the desk's centre, and zoom (1 =
  // just covers the desk). Same maths as cut() in bin/jaf-wallspan.
  property string mode: "calibrate"
  property var info: null          // `jaf-wallspan frame-info` for the image on show
  property var edits: ({})         // image -> framing changed this session
  property real fdx: 0
  property real fdy: 0
  property real fzoom: 1
  property bool hud: true
  property bool infoLoading: false

  readonly property real bx0: info ? info.bbox[0] : 0
  readonly property real by0: info ? info.bbox[1] : 0
  readonly property real bw: info ? info.bbox[2] - info.bbox[0] : 1
  readonly property real bh: info ? info.bbox[3] - info.bbox[1] : 1
  // Image pixels per desk millimetre, and the image's centre on the desk.
  readonly property real kpx: info ? Math.min(info.iw / bw, info.ih / bh) / fzoom : 1
  readonly property real icx: bx0 + bw / 2 + fdx * bw
  readonly property real icy: by0 + bh / 2 + fdy * bh

  function openFrame(path) {
    if (root.opened || infoProc.running) return
    root.edits = ({})
    loadInfo(path)
  }

  function loadInfo(path) {
    root.infoLoading = true
    infoProc.command = ["jaf-wallspan", "frame-info", path]
    infoProc.running = true
  }

  function takeInfo(text) {
    root.infoLoading = false
    var info
    try { info = JSON.parse(text) } catch (e) {
      Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Wallpaper span", "Wallpaper span", "Can't open that image."])
      return
    }
    if (!info.monitors || !info.monitors.length || !info.calibrated) {
      Quickshell.execDetached(["notify-send", "-a", "Wallpaper span", "Wallpaper span",
        info.calibrated ? "No monitors to frame on." : "Calibrate this desk first: jaf-wallspan calibrate"])
      if (!root.opened) return
    }
    var f = root.edits[info.image] || info.frame
    root.fdx = f.dx; root.fdy = f.dy; root.fzoom = f.zoom
    root.info = info
    root.monitors = info.monitors
    if (!root.opened) {
      var focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
      root.keyScreen = focused || info.monitors[0].name
      root.selected = Math.max(0, root.indexOfName(root.keyScreen))
      root.mode = "frame"
      root.opened = true
    }
    root.revision++
  }

  // Desk point -> image pixel, and whether every monitor stays on the image.
  function covered(dx, dy, zoom) {
    if (!root.info) return false
    var k = Math.min(root.info.iw / root.bw, root.info.ih / root.bh) / zoom
    var cx = root.bx0 + root.bw / 2 + dx * root.bw, cy = root.by0 + root.bh / 2 + dy * root.bh
    for (var i = 0; i < root.monitors.length; i++) {
      var m = root.monitors[i]
      var pts = [[0, 0], [m.wmm, 0], [0, m.hmm], [m.wmm, m.hmm]]
      for (var j = 0; j < 4; j++) {
        var p = toDesk(m, pts[j][0], pts[j][1])
        var ix = (p.x - cx) * k + root.info.iw / 2, iy = (p.y - cy) * k + root.info.ih / 2
        if (ix < -0.5 || iy < -0.5 || ix > root.info.iw + 0.5 || iy > root.info.ih + 0.5) return false
      }
    }
    return true
  }

  function setFrame(dx, dy, zoom) {
    // Never uncover a monitor; slide along whichever axis still fits.
    if (covered(dx, dy, zoom)) { root.fdx = dx; root.fdy = dy; root.fzoom = zoom }
    else if (zoom === root.fzoom && covered(dx, root.fdy, zoom)) root.fdx = dx
    else if (zoom === root.fzoom && covered(root.fdx, dy, zoom)) root.fdy = dy
    else return
    var e = {}
    for (var k in root.edits) e[k] = root.edits[k]
    e[root.info.image] = { dx: root.fdx, dy: root.fdy, zoom: root.fzoom }
    root.edits = e
  }

  // Move the image by (ddx, ddy) desk millimetres.
  function panmm(ddx, ddy) { setFrame(root.fdx + ddx / root.bw, root.fdy + ddy / root.bh, root.fzoom) }

  // Zoom by FACTOR keeping the desk point (px, py) still.
  function zoomAt(factor, px, py) {
    var z = Math.max(0.05, Math.min(20, root.fzoom * factor))
    var r = z / root.fzoom
    var ncx = px - (px - root.icx) * r, ncy = py - (py - root.icy) * r
    var dx = (ncx - root.bx0 - root.bw / 2) / root.bw, dy = (ncy - root.by0 - root.bh / 2) / root.bh
    if (!covered(dx, dy, z)) {
      // Zooming out at an edge: try about the image's own centre instead.
      dx = root.fdx; dy = root.fdy
      if (!covered(dx, dy, z)) return
    }
    setFrame(dx, dy, z)
  }

  // Screen-local logical pixels on monitor m -> desk millimetres.
  function screenToDesk(m, sx, sy) { return toDesk(m, sx * m.wmm / m.lw, sy * m.hmm / m.lh) }

  function stepImage(delta) {
    if (!root.info || !root.info.siblings || root.info.siblings.length < 2 || root.infoLoading) return
    var list = root.info.siblings
    var i = list.indexOf(root.info.image)
    loadInfo(list[(i + delta + list.length) % list.length])
  }

  function saveFrames() {
    if (root.saving || !root.info) return
    root.saving = true
    var image = root.info.image
    frameSaveProc.command = ["bash", "-c",
      "if [ \"$1\" != '{}' ]; then jaf-wallspan set-frames --json \"$1\" || exit 1; fi; " +
      "[ \"$(readlink -f \"$HOME/.local/state/omarchy/current/background\")\" = \"$2\" ] || omarchy-theme-bg-set \"$2\"",
      "jaf-wallspan", JSON.stringify(root.edits), image]
    frameSaveProc.running = true
  }

  function handleFrameKey(event) {
    var shift = (event.modifiers & Qt.ShiftModifier) !== 0
    var fine = (event.modifiers & Qt.ControlModifier) !== 0
    var step = fine ? 1 : (shift ? 50 : 5)            // mm
    var zf = fine ? 1.01 : (shift ? 1.2 : 1.05)
    var k = event.key
    var cx = root.bx0 + root.bw / 2, cy = root.by0 + root.bh / 2
    if (k === Qt.Key_Escape) root.close()
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.saveFrames()
    else if (k === Qt.Key_Left || k === Qt.Key_H) root.panmm(-step, 0)
    else if (k === Qt.Key_Right || k === Qt.Key_L) root.panmm(step, 0)
    else if (k === Qt.Key_Up || k === Qt.Key_K) root.panmm(0, -step)
    else if (k === Qt.Key_Down || k === Qt.Key_J) root.panmm(0, step)
    else if (k === Qt.Key_Plus || k === Qt.Key_Equal) root.zoomAt(zf, cx, cy)
    else if (k === Qt.Key_Minus || k === Qt.Key_Underscore) root.zoomAt(1 / zf, cx, cy)
    else if (k === Qt.Key_0) root.setFrame(0, 0, 1)
    else if (k === Qt.Key_N || k === Qt.Key_PageDown) root.stepImage(1)
    else if (k === Qt.Key_P || k === Qt.Key_PageUp) root.stepImage(-1)
    else if (k === Qt.Key_Question || k === Qt.Key_Slash || k === Qt.Key_F1) root.hud = !root.hud
    else return
    event.accepted = true
  }

  Process {
    id: infoProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.takeInfo(text)
    }
  }

  Process {
    id: frameSaveProc
    onExited: function(code) {
      root.saving = false
      if (code === 0) root.close()
      else Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Wallpaper span", "Wallpaper span", "Could not save the framing."])
    }
  }

  function rad(d) { return d * Math.PI / 180 }

  function toDesk(m, u, v) {
    var a = rad(m.rot)
    return { x: m.x + u * Math.cos(a) - v * Math.sin(a), y: m.y + u * Math.sin(a) + v * Math.cos(a) }
  }

  function open() {
    if (root.opened || deskProc.running) return
    deskProc.running = true
  }

  function load(text) {
    var desk
    try { desk = JSON.parse(text) } catch (e) { return }
    if (!desk.monitors || desk.monitors.length < 2) {
      Quickshell.execDetached(["notify-send", "-a", "Wallpaper span", "Wallpaper span", "Calibration needs two or more monitors."])
      return
    }
    var defs = {}
    var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
    for (var i = 0; i < desk.monitors.length; i++) {
      var m = desk.monitors[i]
      defs[m.desc] = { x: m.x, y: m.y, rot: m.rot }
      var c = [toDesk(m, 0, 0), toDesk(m, m.wmm, 0), toDesk(m, 0, m.hmm), toDesk(m, m.wmm, m.hmm)]
      for (var j = 0; j < 4; j++) {
        x0 = Math.min(x0, c[j].x); y0 = Math.min(y0, c[j].y)
        x1 = Math.max(x1, c[j].x); y1 = Math.max(y1, c[j].y)
      }
    }
    root.defaults = defs
    root.monitors = desk.monitors
    root.ax = Math.round((x0 + x1) / 2)
    root.ay = Math.round((y0 + y1) / 2)
    var focused = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    root.selected = Math.max(0, root.indexOfName(focused))
    root.keyScreen = focused || desk.monitors[0].name
    root.mode = "calibrate"
    root.revision++
    root.opened = true
  }

  function indexOfName(name) {
    for (var i = 0; i < root.monitors.length; i++) if (root.monitors[i].name === name) return i
    return -1
  }

  function close() {
    root.opened = false
    root.saving = false
    root.info = null   // drop the preview images
    root.edits = ({})
  }

  // Shift the pattern on monitor i by (dx, dy) logical screen pixels: the
  // placement moves the other way, along the monitor's own (tilted) axes.
  function movePx(i, dx, dy) {
    var m = root.monitors[i]
    movemm(i, dx * m.wmm / m.lw, dy * m.hmm / m.lh)
  }

  function movemm(i, du, dv) {
    var m = root.monitors[i]
    var a = rad(m.rot)
    m.x -= du * Math.cos(a) - dv * Math.sin(a)
    m.y -= du * Math.sin(a) + dv * Math.cos(a)
    root.revision++
  }

  // Tilt the pattern by d degrees (clockwise), about the monitor's centre.
  function tilt(i, d) {
    var m = root.monitors[i]
    var c = toDesk(m, m.wmm / 2, m.hmm / 2)
    m.rot = Math.max(-15, Math.min(15, m.rot - d))
    var a = rad(m.rot)
    m.x = c.x - (m.wmm / 2 * Math.cos(a) - m.hmm / 2 * Math.sin(a))
    m.y = c.y - (m.wmm / 2 * Math.sin(a) + m.hmm / 2 * Math.cos(a))
    root.revision++
  }

  function resetOne(i) {
    var m = root.monitors[i]
    var d = root.defaults[m.desc]
    m.x = d.x; m.y = d.y; m.rot = d.rot
    root.revision++
  }

  function save() {
    if (root.saving) return
    var out = {}
    for (var i = 0; i < root.monitors.length; i++) {
      var m = root.monitors[i]
      out[m.desc] = { x: Math.round(m.x * 100) / 100, y: Math.round(m.y * 100) / 100, rot: Math.round(m.rot * 1000) / 1000 }
    }
    root.saving = true
    saveProc.command = ["bash", "-c",
      "jaf-wallspan save --json \"$1\" || exit 1; " +
      "setsid -f nice -n 10 jaf-wallspan ensure --theme \"$(readlink -f \"$HOME/.local/state/omarchy/current/background\")\" >/dev/null 2>&1",
      "jaf-wallspan", JSON.stringify(out)]
    saveProc.running = true
  }

  function handleKey(event) {
    if (root.mode === "frame") return root.handleFrameKey(event)
    var i = root.selected
    var shift = (event.modifiers & Qt.ShiftModifier) !== 0
    var fine = (event.modifiers & Qt.ControlModifier) !== 0
    var step = fine ? 0.2 : (shift ? 10 : 1)          // mm
    var turn = fine ? 0.02 : (shift ? 1 : 0.1)         // degrees
    var k = event.key
    if (k === Qt.Key_Escape) root.close()
    else if (k === Qt.Key_Return || k === Qt.Key_Enter) root.save()
    else if (k === Qt.Key_Tab) root.selected = (i + 1) % root.monitors.length
    else if (k === Qt.Key_Backtab) root.selected = (i + root.monitors.length - 1) % root.monitors.length
    else if (k === Qt.Key_Left || k === Qt.Key_H) root.movemm(i, -step, 0)
    else if (k === Qt.Key_Right || k === Qt.Key_L) root.movemm(i, step, 0)
    else if (k === Qt.Key_Up || k === Qt.Key_K) root.movemm(i, 0, -step)
    else if (k === Qt.Key_Down || k === Qt.Key_J) root.movemm(i, 0, step)
    else if (k === Qt.Key_BracketLeft || k === Qt.Key_BraceLeft) root.tilt(i, -turn)
    else if (k === Qt.Key_BracketRight || k === Qt.Key_BraceRight) root.tilt(i, turn)
    else if (k === Qt.Key_0) root.resetOne(i)
    else return
    event.accepted = true
  }

  Process {
    id: deskProc
    command: ["jaf-wallspan", "desk"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.load(text)
    }
  }

  Process {
    id: saveProc
    onExited: function(code) {
      root.saving = false
      if (code === 0) {
        root.close()
        Quickshell.execDetached(["notify-send", "-a", "Wallpaper span", "Wallpaper span", "Desk calibrated. Cutting wallpapers for each monitor…"])
      } else {
        Quickshell.execDetached(["notify-send", "-u", "critical", "-a", "Wallpaper span", "Wallpaper span", "Could not save the calibration."])
      }
    }
  }

  IpcHandler {
    target: "jaf.wallspan"
    function calibrate(): void { root.open() }
    function frame(path: string): void { root.openFrame(path) }
    function cancel(): void { root.close() }
  }

  Variants {
    model: root.opened ? Quickshell.screens : []

    delegate: Component {
      PanelWindow {
        id: win
        required property var modelData
        readonly property int index: root.indexOfName(modelData.name)
        readonly property var mon: index >= 0 ? root.monitors[index] : null
        readonly property bool isSelected: index === root.selected
        readonly property bool hasKeys: modelData.name === root.keyScreen

        screen: modelData
        visible: mon !== null
        anchors { top: true; bottom: true; left: true; right: true }
        color: Commons.Color.background
        WlrLayershell.namespace: "jaf-wallspan"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: hasKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        onVisibleChanged: if (visible && hasKeys) { keys.forceActiveFocus(); focusRetry.restart() }
        Timer { id: focusRetry; interval: 80; onTriggered: keys.forceActiveFocus() }

        Item {
          id: keys
          anchors.fill: parent
          focus: win.hasKeys
          Keys.onPressed: function(event) { root.handleKey(event) }
        }

        // Framing: the wallpaper on the desk, seen through this monitor's
        // placement -- the same transform the grid uses, so it is exactly
        // what jaf-wallspan will cut for this screen.
        Item {
          visible: root.mode === "frame"
          anchors.fill: parent
          clip: true

          Item {
            transform: [
              Translate { x: win.mon ? -win.mon.x : 0; y: win.mon ? -win.mon.y : 0 },
              Rotation { angle: win.mon ? -win.mon.rot : 0 },
              Scale { xScale: win.mon ? win.width / win.mon.wmm : 1; yScale: win.mon ? win.height / win.mon.hmm : 1 }
            ]

            Image {
              x: root.icx - width / 2
              y: root.icy - height / 2
              width: root.info ? root.info.iw / root.kpx : 0
              height: root.info ? root.info.ih / root.kpx : 0
              source: root.info && root.mode === "frame" ? "file://" + encodeURI(root.info.image) : ""
              // A preview: plenty for a 4K screen showing part of it.
              sourceSize.width: root.info ? Math.min(root.info.iw, root.info.iw >= root.info.ih ? 6000 : Math.round(6000 * root.info.iw / root.info.ih)) : 0
              fillMode: Image.Stretch
              asynchronous: true
              retainWhileLoading: true
              smooth: true
              mipmap: true
            }
          }
        }

        Canvas {
          id: pattern
          visible: root.mode === "calibrate"
          anchors.fill: parent
          readonly property int rev: root.revision
          onRevChanged: requestPaint()
          onWidthChanged: requestPaint()
          onHeightChanged: requestPaint()

          function rgba(c, a) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + a + ")" }

          onPaint: {
            var m = win.mon
            var ctx = getContext("2d")
            ctx.reset()
            if (!m) return
            ctx.fillStyle = rgba(Commons.Color.background, 1)
            ctx.fillRect(0, 0, width, height)

            // Desk millimetres -> this screen's logical pixels.
            ctx.save()
            ctx.scale(width / m.wmm, height / m.hmm)
            ctx.rotate(-root.rad(m.rot))
            ctx.translate(-m.x, -m.y)

            // This monitor's footprint on the desk, padded.
            var c = [root.toDesk(m, 0, 0), root.toDesk(m, m.wmm, 0), root.toDesk(m, 0, m.hmm), root.toDesk(m, m.wmm, m.hmm)]
            var x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity
            for (var q = 0; q < 4; q++) {
              x0 = Math.min(x0, c[q].x); y0 = Math.min(y0, c[q].y)
              x1 = Math.max(x1, c[q].x); y1 = Math.max(y1, c[q].y)
            }
            x0 -= 40; y0 -= 40; x1 += 40; y1 += 40
            var fg = Commons.Color.foreground
            var ac = Commons.Color.accent
            var ax = root.ax, ay = root.ay

            function lines(stepMm, widthMm, style, skip) {
              ctx.beginPath()
              ctx.lineWidth = widthMm
              ctx.strokeStyle = style
              for (var x = Math.floor((x0 - ax) / stepMm) * stepMm; x <= x1 - ax; x += stepMm) {
                if (skip && Math.abs(x % skip) < 0.001) continue
                ctx.moveTo(ax + x, y0); ctx.lineTo(ax + x, y1)
              }
              for (var y = Math.floor((y0 - ay) / stepMm) * stepMm; y <= y1 - ay; y += stepMm) {
                if (skip && Math.abs(y % skip) < 0.001) continue
                ctx.moveTo(x0, ay + y); ctx.lineTo(x1, ay + y)
              }
              ctx.stroke()
            }

            lines(20, 0.3, rgba(fg, 0.16), 100)
            lines(100, 0.8, rgba(fg, 0.55), 0)

            // Diagonals through every 100 mm crossing: they show sideways
            // drift across a gap, which straight lines can't.
            ctx.beginPath()
            ctx.lineWidth = 0.7
            ctx.strokeStyle = rgba(ac, 0.75)
            var span = (x1 - x0) + (y1 - y0)
            for (var d = Math.floor((x0 - ax - (y1 - ay)) / 100) * 100; d <= x1 - ax - (y0 - ay) + 100; d += 100) {
              ctx.moveTo(ax + d + (y0 - ay), y0); ctx.lineTo(ax + d + (y1 - ay), y1)
            }
            for (var e = Math.floor((x0 - ax + (y0 - ay)) / 100) * 100; e <= x1 - ax + (y1 - ay) + 100; e += 100) {
              ctx.moveTo(ax + e - (y0 - ay), y0); ctx.lineTo(ax + e - (y1 - ay), y1)
            }
            ctx.stroke()

            // Rings round the anchor: curvature shows tilt at a glance.
            ctx.lineWidth = 1.0
            ctx.strokeStyle = rgba(Commons.Color.urgent, 0.7)
            for (var r = 50; r <= 1500; r += 50) {
              ctx.beginPath()
              ctx.lineWidth = r % 100 === 0 ? 1.0 : 0.4
              ctx.arc(ax, ay, r, 0, Math.PI * 2)
              ctx.stroke()
            }

            ctx.restore()
          }
        }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton
          cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
          property real lastX: 0
          property real lastY: 0
          onPressed: function(mouse) {
            if (root.mode === "calibrate") root.selected = win.index
            lastX = mouse.x; lastY = mouse.y
          }
          onPositionChanged: function(mouse) {
            if (!pressed) return
            if (root.mode === "frame") {
              // The image follows the pointer, along this monitor's tilt.
              var m = win.mon
              var a = root.rad(m.rot)
              var du = (mouse.x - lastX) * m.wmm / m.lw, dv = (mouse.y - lastY) * m.hmm / m.lh
              root.panmm(du * Math.cos(a) - dv * Math.sin(a), du * Math.sin(a) + dv * Math.cos(a))
            } else {
              root.movePx(win.index, mouse.x - lastX, mouse.y - lastY)
            }
            lastX = mouse.x; lastY = mouse.y
          }
          onWheel: function(wheel) {
            var fine = (wheel.modifiers & Qt.ControlModifier) !== 0
            var dir = wheel.angleDelta.y > 0 ? 1 : -1
            if (root.mode === "frame") {
              var p = root.screenToDesk(win.mon, wheel.x, wheel.y)
              root.zoomAt(Math.pow(fine ? 1.01 : 1.06, dir), p.x, p.y)
              return
            }
            root.selected = win.index
            root.tilt(win.index, dir * (fine ? 0.02 : 0.1))
          }
        }

        // Selected monitor: accent frame.
        Rectangle {
          anchors.fill: parent
          color: "transparent"
          border.width: win.isSelected && root.mode === "calibrate" ? 6 : 0
          border.color: Commons.Color.accent
        }

        // Framing card, on the screen with the keyboard: the whole image with
        // every monitor's cut outlined, and the keys.
        Rectangle {
          id: frameCard
          visible: root.mode === "frame" && win.hasKeys && root.hud
          anchors.bottom: parent.bottom
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottomMargin: 40
          readonly property real mapW: 420
          readonly property real mapH: root.info ? mapW * root.info.ih / root.info.iw : 0
          width: Math.max(mapW, frameText.implicitWidth) + 32
          height: mapH + frameText.implicitHeight + 44
          radius: Style.cornerRadius
          color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, 0.92)
          border.width: 2
          border.color: Commons.Color.accent

          Image {
            id: mapImage
            x: (parent.width - frameCard.mapW) / 2
            y: 16
            width: frameCard.mapW
            height: frameCard.mapH
            source: root.info && root.mode === "frame" ? "file://" + encodeURI(root.info.image) : ""
            sourceSize.width: 840
            fillMode: Image.Stretch
            asynchronous: true
            retainWhileLoading: true
            smooth: true
          }

          // Each monitor's footprint on the image.
          Canvas {
            anchors.fill: mapImage
            readonly property string key: root.fdx + ":" + root.fdy + ":" + root.fzoom + ":" + (root.info ? root.info.image : "")
            onKeyChanged: requestPaint()
            onPaint: {
              var ctx = getContext("2d")
              ctx.reset()
              if (!root.info) return
              var s = width / root.info.iw
              ctx.lineWidth = 2
              for (var i = 0; i < root.monitors.length; i++) {
                var m = root.monitors[i]
                var pts = [[0, 0], [m.wmm, 0], [m.wmm, m.hmm], [0, m.hmm]]
                ctx.beginPath()
                for (var j = 0; j < 4; j++) {
                  var p = root.toDesk(m, pts[j][0], pts[j][1])
                  var ix = ((p.x - root.icx) * root.kpx + root.info.iw / 2) * s
                  var iy = ((p.y - root.icy) * root.kpx + root.info.ih / 2) * s
                  if (j === 0) ctx.moveTo(ix, iy); else ctx.lineTo(ix, iy)
                }
                ctx.closePath()
                ctx.fillStyle = "rgba(255,255,255,0.18)"
                ctx.fill()
                ctx.strokeStyle = m.name === win.modelData.name ? "#ffffff" : "rgba(255,255,255,0.75)"
                ctx.stroke()
              }
            }
          }

          Text {
            id: frameText
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: mapImage.bottom
            anchors.topMargin: 12
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            color: Commons.Color.foreground
            font.pixelSize: Style.font.body
            text: {
              if (!root.info) return ""
              var list = root.info.siblings || []
              var pos = list.indexOf(root.info.image)
              var name = root.info.image.replace(/^.*\//, "")
              var edited = root.edits[root.info.image] ? "  ·  edited" : ""
              return (root.saving ? "Saving…" : name + (list.length > 1 ? "  (" + (pos + 1) + "/" + list.length + ")" : "") +
                "  ·  zoom " + Math.round(root.fzoom * 100) + "%" + edited) +
                "\nDrag or arrows move (Shift ×10, Ctrl fine) · wheel or +/− zoom · 0 fit desk" +
                "\nN/P other images here · Enter save & set as wallpaper · Esc cancel · ? hide this"
            }
          }
        }

        Rectangle {
          visible: root.mode === "calibrate"
          anchors.centerIn: parent
          width: info.implicitWidth + 40
          height: info.implicitHeight + 28
          radius: Style.cornerRadius
          color: Qt.rgba(Commons.Color.background.r, Commons.Color.background.g, Commons.Color.background.b, 0.92)
          border.width: 2
          border.color: win.isSelected ? Commons.Color.accent : Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.3)

          Column {
            id: info
            anchors.centerIn: parent
            spacing: 6
            readonly property int rev: root.revision

            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: win.mon ? win.mon.desc.replace(/\s+\S+$/, "") + (win.isSelected ? "  ·  ADJUSTING" : "") : ""
              color: win.isSelected ? Commons.Color.accent : Commons.Color.foreground
              font.pixelSize: Style.font.body * 1.3
              font.bold: true
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: {
                var _ = info.rev
                var m = win.mon
                if (!m) return ""
                // The centre's shift, which tilting (about the centre) leaves alone.
                var d = root.defaults[m.desc] || m
                var now = root.toDesk(m, m.wmm / 2, m.hmm / 2)
                var was = root.toDesk({ x: d.x, y: d.y, rot: d.rot }, m.wmm / 2, m.hmm / 2)
                return "Δx " + (now.x - was.x).toFixed(1) + " mm   Δy " + (now.y - was.y).toFixed(1) + " mm   tilt " + m.rot.toFixed(2) + "°"
              }
              color: Commons.Color.foreground
              font.pixelSize: Style.font.body
            }
            Text {
              anchors.horizontalCenter: parent.horizontalCenter
              textFormat: Text.PlainText
              text: root.saving ? "Saving…" : "Tab next monitor · drag or arrows move the pattern (Shift ×10, Ctrl fine)\n[ ] or mouse wheel tilt · 0 reset this monitor · Enter save · Esc cancel"
              horizontalAlignment: Text.AlignHCenter
              color: Qt.rgba(Commons.Color.foreground.r, Commons.Color.foreground.g, Commons.Color.foreground.b, 0.7)
              font.pixelSize: Style.font.body * 0.9
            }
          }
        }
      }
    }
  }
}
