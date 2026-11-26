// The bar hamster's cousin, living on the desktop floor.
//
// A strip along the bottom of each screen on the Bottom layer: above the
// wallpaper, below every window, so windows hide it for free. Its ground is
// worked out the way the bar hamster's is: the floor minus every stretch a
// window on the visible workspace covers. On a tiled workspace that is usually
// nothing, and the hamster stays in its burrow; on an empty workspace, or past
// a floating window, it comes out.
//
// The hamster itself -- body, brain, art -- is jaf.bar's (../jaf.bar/hamster),
// so this plugin depends on jaf.bar being installed.

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "../jaf.bar/hamster"

Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null
  property string omarchyPath: ""

  // Room under the floor line, and the strip the hamster lives in.
  readonly property int floorMargin: 4
  readonly property int bandHeight: 30
  // Clearance kept from window edges: border plus a little air.
  readonly property int windowMargin: 6

  // Bumped whenever window geometry may have changed; every screen's spans
  // recompute off it.
  property int layoutTick: 0

  function refresh() {
    Hyprland.refreshToplevels()
    Hyprland.refreshMonitors()
    settle.restart()
  }

  // The refresh is an async IPC round-trip; read the results a beat later.
  Timer {
    id: settle
    interval: 150
    onTriggered: root.layoutTick++
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      switch (event.name) {
      case "openwindow": case "closewindow": case "movewindowv2":
      case "changefloatingmode": case "fullscreen": case "workspacev2":
      case "activespecial": case "focusedmonv2": case "monitoraddedv2":
      case "monitorremovedv2": case "pin":
        root.refresh()
      }
    }
  }

  Component.onCompleted: refresh()

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: win
      required property var modelData
      screen: modelData

      readonly property var monitor: Hyprland.monitorFor(modelData)
      readonly property var spans: freeSpans(root.layoutTick)
      property bool hasFloating: false

      // Dragging or resizing a floating window raises no event, so poll -- but
      // only while this screen shows a floating window that could be moving.
      Timer {
        interval: 2000
        repeat: true
        running: win.hasFloating
        onTriggered: root.refresh()
      }

      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.namespace: "jaf-hamster"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      anchors { bottom: true; left: true; right: true }
      implicitHeight: root.bandHeight + root.floorMargin

      // Free stretches of floor on this screen, in window coordinates.
      function freeSpans(tick) {
        var out = []
        var mon = win.monitor
        if (!mon || !mon.activeWorkspace) return out
        var wsId = mon.activeWorkspace.id
        var special = mon.lastIpcObject && mon.lastIpcObject.specialWorkspace
          ? mon.lastIpcObject.specialWorkspace.id : 0
        var sx = modelData.x, sy = modelData.y, sh = modelData.height
        var stripTop = sh - root.floorMargin - root.bandHeight
        var stripBottom = sh - root.floorMargin
        var taken = []
        var floating = false
        var tops = Hyprland.toplevels ? Hyprland.toplevels.values : []
        for (var i = 0; i < tops.length; i++) {
          var c = tops[i] ? tops[i].lastIpcObject : null
          if (!c || !c.at || !c.size || c.hidden === true || c.mapped === false) continue
          var ws = c.workspace ? c.workspace.id : null
          if (ws !== wsId && !(special !== 0 && ws === special) && c.pinned !== true) continue
          var x = c.at[0] - sx, y = c.at[1] - sy, w = c.size[0], h = c.size[1]
          if (x + w < 0 || x > modelData.width) continue
          if (c.floating) floating = true
          var m = root.windowMargin
          if (y - m < stripBottom && y + h + m > stripTop) taken.push({ a: x - m, b: x + w + m })
        }
        win.hasFloating = floating
        taken.sort(function(l, r) { return l.a - r.a })
        var cur = 8, end = modelData.width - 8
        for (var k = 0; k < taken.length; k++) {
          if (taken[k].a - cur >= 34) out.push({ x0: cur, x1: taken[k].a })
          cur = Math.max(cur, taken[k].b)
        }
        if (end - cur >= 34) out.push({ x0: cur, x1: end })
        return out
      }

      // Only hold input where the hamster is: everywhere else the desktop's
      // own double-click handlers (wallpaper and theme pickers) get the click.
      mask: Region {
        x: hamster.shown ? Math.round(hamster.hamsterX) - 4 : 0
        y: 0
        width: hamster.shown ? Math.max(hamster.size, hamster.inWheel ? hamster.wheelSize : 0) + 8 : 0
        height: hamster.shown ? root.bandHeight : 0
      }

      Item {
        id: band
        x: 0
        y: 0
        width: parent.width
        height: root.bandHeight

        HoverHandler { id: hover }

        Hamster {
          id: hamster
          anchors.fill: parent
          active: band.width > 0
          gaps: win.spans
          pointerX: hover.hovered ? hover.point.position.x : -1
          ink: Color.bar.text
          devicePixelRatio: win.screen ? win.screen.devicePixelRatio : 1
        }
      }
    }
  }
}
