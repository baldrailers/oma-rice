import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// The frame's drawers on one screen (after Caelestia): panels that slide out
// of the frame in its colour, joined to it by inward-curving corners, so
// frame and panel read as one shape.
//
//   dashboard  top edge: clock and world clocks, month, media, weather and
//              load. Hover the top frame strip, or SUPER + ALT + D.
//   session    bottom-right corner: lock, suspend, log out, reboot, shut
//              down. Push the pointer into that corner, or SUPER + CTRL +
//              ESCAPE.
//
// Hover-opened drawers close once the pointer has left them for a moment.
// Key-opened ones ("pinned") take the keyboard and close on Esc or a click
// outside. Each drawer window is placed by the compositor inside the bar's
// and strips' exclusive zones, so it hangs off whichever of them holds that
// edge -- under a top bar on Nitro, under the top strip on bob.
Scope {
  id: drawers

  required property var screen
  required property var frame          // the jaf.frame service
  readonly property bool topFree: !(frame.barShownOn(screen) && frame.barPosition === "top")
  // The corner is free unless the bar runs along the right or bottom edge.
  readonly property bool cornerFree: !(frame.barShownOn(screen) && (frame.barPosition === "right" || frame.barPosition === "bottom"))
  readonly property bool mine: frame.drawerScreen === screen.name
  readonly property color fill: frame.color
  readonly property color ink: Commons.Color.bar.text
  readonly property color dim: Qt.alpha(Commons.Color.bar.text, 0.55)
  readonly property color wash: Qt.alpha(Commons.Color.bar.text, 0.07)
  // Every curve follows the theme's window rounding (Hyprland's
  // decoration:rounding, mirrored in Style.cornerRadius): a square theme gets
  // square drawers and square joins, so nothing is round on a sharp desktop.
  readonly property int round: Math.max(0, Style.cornerRadius)
  // Joined to the frame only while the frame is up; otherwise the drawers
  // are plain rounded panels set a gap in from the edge.
  readonly property bool joined: frame.frameOn
  readonly property int fillet: joined ? round : 0
  readonly property int gap: joined ? 0 : Math.max(4, Style.gapsOut)
  readonly property int innerRound: Math.round(round * 0.7)

  // ------------------------------------------------------------ edge sensors
  // Thin strips over the frame edge (ExclusionMode.Ignore puts them at the
  // very edge, on top of the frame strip). Only where the frame owns the
  // edge: over a bar they would eat its clicks.
  component Sensor: PanelWindow {
    id: sensor
    property string drawer: ""
    property string edge: "top"     // "top": the middle of the top edge; "corner": bottom-right hot corner
    property real span: 0.5
    readonly property bool corner: edge === "corner"
    screen: drawers.screen
    anchors { top: !corner; left: !corner; right: true; bottom: corner }
    margins.left: corner ? 0 : Math.round(drawers.screen.width * (1 - span) / 2)
    margins.right: corner ? 0 : Math.round(drawers.screen.width * (1 - span) / 2)
    implicitWidth: corner ? drawers.frame.hotCorner : 0
    implicitHeight: corner ? drawers.frame.hotCorner : 3
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.namespace: "jaf-frame-sensor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    HoverHandler {
      onHoveredChanged: {
        // The drawer stays open while the pointer rests on the sensor that
        // opened it: a drawer appearing under a still pointer gets no hover
        // of its own until the pointer moves.
        drawers.frame.sensorHover = hovered ? sensor.drawer : (drawers.frame.sensorHover === sensor.drawer ? "" : drawers.frame.sensorHover)
        if (hovered) openTimer.restart()
        else openTimer.stop()
      }
    }
    Timer {
      id: openTimer
      interval: drawers.frame.hoverDelay
      onTriggered: drawers.frame.openDrawer(sensor.drawer, drawers.screen.name, false)
    }
  }

  Loader {
    active: drawers.topFree && drawers.frame.dashboardOn
    sourceComponent: Sensor { drawer: "dashboard"; edge: "top"; span: drawers.frame.topSpan }
  }
  // The bottom-right hot corner, where the session drawer sits.
  Loader {
    active: drawers.cornerFree && drawers.frame.sessionOn
    sourceComponent: Sensor { drawer: "session"; edge: "corner" }
  }

  // ------------------------------------------------------------ drawer shell
  // A panel fused to the frame: body plus inward fillets where it leaves the
  // frame, sliding out from it. `edge` is "top" (hangs from the top edge,
  // centred) or "corner" (sits in the bottom-right corner, against both the
  // right and bottom edges).
  component Drawer: PanelWindow {
    id: drawer
    property string name: ""
    property string edge: "top"
    property real bodyWidth: 300
    property real bodyHeight: 200
    default property alias content: body.data
    readonly property bool open: drawers.mine && drawers.frame.drawer === name
    readonly property bool pinned: open && drawers.frame.drawerPinned
    readonly property bool topEdge: edge === "top"
    readonly property int f: drawers.fillet
    property real reveal: open ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: Style.duration(drawer.open ? 200 : 140); easing.type: Easing.OutCubic } }

    signal keyPressed(var event)

    screen: drawers.screen
    visible: reveal > 0.001
    anchors { top: topEdge; left: topEdge; bottom: !topEdge; right: !topEdge }
    margins.left: topEdge ? Math.round((drawers.screen.width - implicitWidth) / 2) : 0
    margins.top: topEdge ? drawers.gap : 0
    margins.right: topEdge ? 0 : drawers.gap
    margins.bottom: topEdge ? 0 : drawers.gap
    implicitWidth: topEdge ? bodyWidth + f * 2 : bodyWidth + f
    implicitHeight: topEdge ? bodyHeight : bodyHeight + f
    exclusiveZone: 0
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "jaf-frame-drawer"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: pinned ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // Pinned drawers close on a click anywhere else.
    HyprlandFocusGrab {
      windows: [drawer]
      active: drawer.pinned && drawer.visible
      onCleared: drawers.frame.closeDrawer()
    }

    // Hover-opened drawers close a beat after the pointer has left both the
    // drawer and the sensor that opened it.
    HoverHandler {
      id: hover
      onHoveredChanged: if (hovered) closeTimer.stop()
    }
    readonly property bool pointerHere: hover.hovered || drawers.frame.sensorHover === name
    Timer {
      id: closeTimer
      interval: drawers.frame.closeDelay
      onTriggered: if (!drawer.pointerHere && !drawer.pinned && drawer.open) drawers.frame.closeDrawer()
    }
    onPointerHereChanged: if (!pointerHere && open && !pinned) closeTimer.restart()

    Item {
      id: sheet
      width: drawer.width
      height: drawer.height
      x: drawer.topEdge ? 0 : (1 - drawer.reveal) * drawer.width
      y: drawer.topEdge ? -(1 - drawer.reveal) * drawer.height : 0
      focus: drawer.pinned
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) { drawers.frame.closeDrawer(); event.accepted = true; return }
        drawer.keyPressed(event)
      }

      // Body: rounded only on the corners away from the frame.
      Rectangle {
        id: bodyBg
        x: drawer.f
        y: drawer.topEdge ? 0 : drawer.f
        width: drawer.bodyWidth
        height: drawer.bodyHeight
        radius: drawers.round
        color: drawers.fill
      }
      // Square the corners that touch the frame.
      Rectangle {   // the top edge (top drawer) or the right edge (corner)
        visible: drawers.joined
        x: drawer.topEdge ? bodyBg.x : bodyBg.x + bodyBg.width - width
        y: bodyBg.y
        width: drawer.topEdge ? bodyBg.width : Math.max(1, drawers.round + 2)
        height: drawer.topEdge ? Math.max(1, drawers.round + 2) : bodyBg.height
        color: drawers.fill
      }
      Rectangle {   // the bottom edge (corner)
        visible: !drawer.topEdge && drawers.joined
        x: bodyBg.x
        y: bodyBg.y + bodyBg.height - height
        width: bodyBg.width
        height: Math.max(1, drawers.round + 2)
        color: drawers.fill
      }
      Fillet {
        x: 0
        y: drawer.topEdge ? 0 : parent.height - drawer.f
        fillX: drawer.topEdge ? "right" : "right"
        fillY: drawer.topEdge ? "top" : "bottom"
      }
      Fillet {
        x: parent.width - drawer.f
        y: 0
        fillX: drawer.topEdge ? "left" : "right"
        fillY: drawer.topEdge ? "top" : "bottom"
      }

      Item {
        id: body
        x: bodyBg.x
        y: bodyBg.y
        width: drawer.bodyWidth
        height: drawer.bodyHeight
      }
    }
  }

  // Inside corner joining a drawer to the frame: the fillet colour fills a
  // quarter square toward (fillX, fillY), with a quarter circle taken out.
  component Fillet: Shape {
    id: f
    property string fillX: "left"
    property string fillY: "top"
    readonly property int r: drawers.fillet
    visible: r > 0
    width: r
    height: r
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {
      origin.x: f.r / 2
      origin.y: f.r / 2
      xScale: f.fillX === "left" ? 1 : -1
      yScale: f.fillY === "top" ? 1 : -1
    }
    ShapePath {
      strokeWidth: -1
      fillColor: drawers.fill
      startX: 0; startY: 0
      PathLine { x: f.r; y: 0 }
      PathArc { x: 0; y: f.r; radiusX: f.r; radiusY: f.r; direction: PathArc.Counterclockwise }
      PathLine { x: 0; y: 0 }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: drawers.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Card: Rectangle {
    radius: drawers.innerRound
    color: drawers.wash
  }

  // ------------------------------------------------------------ dashboard
  Drawer {
    id: dash
    name: "dashboard"
    edge: "top"
    bodyWidth: Math.min(drawers.frame.dashboardWidth, drawers.screen.width * 0.92)
    bodyHeight: Math.min(drawers.screen.height * 0.62, 418)

    property var now: new Date()
    Timer {
      interval: 1000
      running: dash.visible
      repeat: true
      triggeredOnStart: true
      onTriggered: dash.now = new Date()
    }

    Row {
      id: topRow
      x: 14
      y: 10
      width: parent.width - 28
      height: 214
      spacing: 10
      readonly property real cardWidth: (width - spacing * 3) / 4

      // Clock + world clocks
      Card {
        width: parent.cardWidth
        height: parent.height
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 4
          Label {
            text: Qt.formatTime(dash.now, "HH:mm")
            font.pixelSize: Style.font.display * 1.5
            font.bold: true
          }
          Label {
            text: Qt.formatDate(dash.now, "dddd d MMMM")
            color: drawers.dim
          }
          Item { width: 1; height: 6 }
          Repeater {
            model: drawers.frame.worldClocks.slice(0, 4)
            Row {
              required property var modelData
              spacing: 8
              Label { text: String(modelData.label || modelData.name || "").slice(0, 4); color: drawers.dim; width: 34 }
              Label { text: drawers.frame.timeIn(String(modelData.zone || ""), dash.now) }
            }
          }
        }
      }

      // Month
      Card {
        id: month
        width: parent.cardWidth
        height: parent.height
        readonly property int year: dash.now.getFullYear()
        readonly property int monthIndex: dash.now.getMonth()
        readonly property int today: dash.now.getDate()
        readonly property int days: new Date(year, monthIndex + 1, 0).getDate()
        // Monday first.
        readonly property int lead: (new Date(year, monthIndex, 1).getDay() + 6) % 7
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 6
          Label { text: Qt.formatDate(dash.now, "MMMM yyyy").toUpperCase(); color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Grid {
            columns: 7
            columnSpacing: 2
            rowSpacing: 2
            readonly property real cell: (parent.width - 12) / 7
            Repeater {
              model: ["M", "T", "W", "T", "F", "S", "S"]
              Label { required property string modelData; text: modelData; width: parent.cell; horizontalAlignment: Text.AlignHCenter; color: drawers.dim; font.pixelSize: Style.font.caption }
            }
            Repeater {
              model: month.lead + month.days
              Rectangle {
                required property int index
                readonly property int day: index - month.lead + 1
                width: parent.cell
                height: parent.cell * 0.78
                radius: Math.min(5, drawers.innerRound)
                color: day === month.today ? Commons.Color.accent : "transparent"
                Label {
                  anchors.centerIn: parent
                  visible: parent.day >= 1
                  text: parent.day
                  font.pixelSize: Style.font.caption
                  font.bold: parent.day === month.today
                  color: parent.day === month.today ? Commons.Color.bar.background : drawers.ink
                }
              }
            }
          }
        }
      }

      // Media
      Card {
        id: media
        width: parent.cardWidth
        height: parent.height
        readonly property var player: {
          var list = Mpris.players.values
          for (var i = 0; i < list.length; i++) if (list[i].isPlaying) return list[i]
          return list.length ? list[0] : null
        }
        Timer {
          interval: 1000
          running: dash.visible && media.player !== null && media.player.isPlaying
          repeat: true
          onTriggered: if (media.player) media.player.positionChanged()
        }
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 6
          Label { text: "NOW PLAYING"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Row {
            spacing: 8
            width: parent.width
            Rectangle {
              width: 54; height: 54; radius: drawers.innerRound
              color: drawers.wash
              clip: true
              Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                source: media.player && media.player.trackArtUrl ? media.player.trackArtUrl : ""
              }
            }
            Column {
              width: parent.width - 62
              spacing: 2
              Label {
                width: parent.width
                elide: Text.ElideRight
                font.bold: true
                text: media.player ? (media.player.trackTitle || media.player.identity || "") : "Nothing playing"
              }
              Label {
                width: parent.width
                elide: Text.ElideRight
                color: drawers.dim
                text: media.player ? (media.player.trackArtist || "") : ""
              }
            }
          }
          Rectangle {
            width: parent.width
            height: 4
            radius: drawers.round > 0 ? 2 : 0
            color: drawers.wash
            visible: media.player !== null && media.player.lengthSupported && media.player.length > 0
            Rectangle {
              height: parent.height
              radius: drawers.round > 0 ? 2 : 0
              color: Commons.Color.accent
              width: media.player && media.player.length > 0 ? parent.width * Math.min(1, media.player.position / media.player.length) : 0
            }
          }
          Row {
            spacing: 14
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
              model: [
                { glyph: "󰒮", act: "prev" },
                { glyph: media.player && media.player.isPlaying ? "󰏤" : "󰐊", act: "toggle" },
                { glyph: "󰒭", act: "next" }
              ]
              Label {
                required property var modelData
                text: modelData.glyph
                font.pixelSize: Style.font.icon * 1.3
                color: media.player ? drawers.ink : drawers.dim
                MouseArea {
                  anchors.fill: parent
                  anchors.margins: -6
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var p = media.player
                    if (!p) return
                    if (modelData.act === "prev" && p.canGoPrevious) p.previous()
                    else if (modelData.act === "next" && p.canGoNext) p.next()
                    else if (modelData.act === "toggle" && p.canTogglePlaying) p.togglePlaying()
                  }
                }
              }
            }
          }
        }
      }

      // Weather
      Card {
        width: parent.cardWidth
        height: parent.height
        Column {
          anchors.fill: parent
          anchors.margins: 12
          spacing: 6
          Label { text: "WEATHER"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
          Label {
            width: parent.width
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            lineHeight: 1.2
            text: drawers.frame.weather || "…"
          }
        }
      }
    }

    // System: CPU with a minute of history, then six readouts.
    Card {
      x: 14
      y: topRow.y + topRow.height + 10
      width: parent.width - 28
      height: parent.height - y - 14
      readonly property var fr: drawers.frame

      // CPU
      Item {
        id: cpuBlock
        x: 12; y: 10
        width: parent.width * 0.32
        height: parent.height - 20
        Row {
          id: cpuHead
          spacing: 8
          Label { text: "CPU"; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true; anchors.baseline: cpuPct.baseline }
          Label { id: cpuPct; text: drawers.frame.cpu + "%"; font.pixelSize: Style.font.display; font.bold: true }
          Label {
            anchors.baseline: cpuPct.baseline
            color: drawers.dim
            text: (drawers.frame.cpuMhz > 0 ? (drawers.frame.cpuMhz / 1000).toFixed(2) + " GHz" : "")
                  + (drawers.frame.cpuTemp > 0 ? "  ·  " + drawers.frame.cpuTemp + "°" : "")
          }
        }
        Shape {
          id: spark
          anchors.top: cpuHead.bottom
          anchors.topMargin: 6
          width: parent.width
          height: parent.height - cpuHead.height - 6
          preferredRendererType: Shape.CurveRenderer
          readonly property var hist: drawers.frame.cpuHistory
          function pts(closed) {
            var h = spark.hist, n = 60, out = []
            for (var i = 0; i < h.length; i++)
              out.push(Qt.point(spark.width * (n - h.length + i) / (n - 1), spark.height * (1 - h[i] / 100)))
            if (closed && out.length) {
              out.push(Qt.point(out[out.length - 1].x, spark.height))
              out.push(Qt.point(out[0].x, spark.height))
            }
            return out
          }
          ShapePath {
            strokeWidth: -1
            fillColor: Qt.alpha(Commons.Color.accent, 0.18)
            PathPolyline { path: spark.pts(true) }
          }
          ShapePath {
            strokeWidth: 1.5
            strokeColor: Commons.Color.accent
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            PathPolyline { path: spark.pts(false) }
          }
        }
      }

      Grid {
        id: tiles
        anchors.left: cpuBlock.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: 12
        y: 10
        height: parent.height - 20
        columns: 3
        rows: 2
        columnSpacing: 14
        rowSpacing: 8
        readonly property real tileW: (width - columnSpacing * 2) / 3
        readonly property real tileH: (height - rowSpacing) / 2
        readonly property var fr: drawers.frame

        Repeater {
          model: [
            { label: "MEMORY", value: tiles.fr.memUsed.toFixed(1) + " / " + tiles.fr.memTotal.toFixed(1) + " GiB",
              sub: tiles.fr.swapTotal > 0 ? "swap " + tiles.fr.swapUsed.toFixed(1) + " / " + tiles.fr.swapTotal.toFixed(1) + " GiB" : "no swap",
              frac: tiles.fr.memTotal > 0 ? tiles.fr.memUsed / tiles.fr.memTotal : 0 },
            { label: "DISK  /", value: tiles.fr.diskUsed.toFixed(0) + " / " + tiles.fr.diskSize.toFixed(0) + " GB",
              sub: tiles.fr.diskSize > 0 ? Math.round(100 * tiles.fr.diskUsed / tiles.fr.diskSize) + "% used" : "",
              frac: tiles.fr.diskSize > 0 ? tiles.fr.diskUsed / tiles.fr.diskSize : 0 },
            { label: "GPU", value: tiles.fr.gpu >= 0 ? tiles.fr.gpu + "%" : "—",
              sub: tiles.fr.gpuTemp > 0 ? tiles.fr.gpuTemp + "°" : "",
              frac: tiles.fr.gpu >= 0 ? tiles.fr.gpu / 100 : -1 },
            { label: "NETWORK", value: "\u2193 " + tiles.fr.rate(tiles.fr.netRx) + "   \u2191 " + tiles.fr.rate(tiles.fr.netTx),
              sub: "", frac: -1 },
            { label: "BATTERY", value: tiles.fr.batPct >= 0 ? tiles.fr.batPct + "%  " + tiles.fr.batStatus.toLowerCase() : "mains",
              sub: tiles.fr.batWatts > 0.05 ? tiles.fr.batWatts.toFixed(1) + " W" : "",
              frac: tiles.fr.batPct >= 0 ? tiles.fr.batPct / 100 : -1 },
            { label: "SYSTEM", value: "up " + tiles.fr.uptimeText,
              sub: "load " + tiles.fr.loadAvg, frac: -1 }
          ]
          Column {
            required property var modelData
            width: tiles.tileW
            height: tiles.tileH
            spacing: 3
            Label { text: modelData.label; color: drawers.dim; font.pixelSize: Style.font.caption; font.bold: true }
            Label { width: parent.width; elide: Text.ElideRight; text: modelData.value; font.bold: true }
            Rectangle {
              visible: modelData.frac >= 0
              width: parent.width
              height: 4
              radius: drawers.round > 0 ? 2 : 0
              color: drawers.wash
              Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * Math.max(0, Math.min(1, modelData.frac))
                color: modelData.frac >= 0.85 ? Commons.Color.bar.active : Commons.Color.accent
              }
            }
            Label { visible: modelData.sub !== ""; text: modelData.sub; color: drawers.dim; font.pixelSize: Style.font.caption }
          }
        }
      }
    }
  }

  // ------------------------------------------------------------ session
  Drawer {
    id: session
    name: "session"
    edge: "corner"
    bodyWidth: 186
    bodyHeight: actions.length * 46 + 24

    // Logout, reboot and shutdown close every app, so they take a second
    // click (within three seconds) to go through.
    readonly property var actions: [
      { glyph: "", label: "Lock", cmd: "omarchy-system-lock", confirm: false },
      { glyph: "󰒲", label: "Suspend", cmd: "systemctl suspend", confirm: false },
      { glyph: "󰍃", label: "Log out", cmd: "omarchy-system logout", confirm: true },
      { glyph: "󰜉", label: "Reboot", cmd: "omarchy-system reboot", confirm: true },
      { glyph: "󰐥", label: "Shut down", cmd: "omarchy-system shutdown", confirm: true }
    ]
    property int cursor: 0
    property int armed: -1
    Timer { id: disarm; interval: 3000; onTriggered: session.armed = -1 }
    onOpenChanged: { armed = -1; cursor = 0 }

    function activate(i) {
      var a = actions[i]
      if (a.confirm && armed !== i) { armed = i; disarm.restart(); return }
      drawers.frame.closeDrawer()
      Quickshell.execDetached(["sh", "-c", a.cmd])
    }
    onKeyPressed: function(event) {
      if (event.key === Qt.Key_Down || event.key === Qt.Key_J || event.key === Qt.Key_Tab) { cursor = (cursor + 1) % actions.length; event.accepted = true }
      else if (event.key === Qt.Key_Up || event.key === Qt.Key_K || event.key === Qt.Key_Backtab) { cursor = (cursor + actions.length - 1) % actions.length; event.accepted = true }
      else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { activate(cursor); event.accepted = true }
    }

    Column {
      anchors.centerIn: parent
      spacing: 6
      Repeater {
        model: session.actions
        Rectangle {
          id: btn
          required property var modelData
          required property int index
          readonly property bool lit: mouse.containsMouse || (session.pinned && session.cursor === index)
          readonly property bool armed: session.armed === index
          width: session.bodyWidth - 20
          height: 40
          radius: drawers.innerRound
          color: armed ? Commons.Color.bar.active : lit ? Commons.Color.accent : drawers.wash
          Behavior on color { ColorAnimation { duration: Style.duration(120) } }
          Row {
            anchors.verticalCenter: parent.verticalCenter
            x: 12
            spacing: 10
            Label {
              text: btn.modelData.glyph
              width: 18
              horizontalAlignment: Text.AlignHCenter
              font.pixelSize: Style.font.icon * 1.15
              color: btn.lit || btn.armed ? Commons.Color.bar.background : drawers.ink
              anchors.verticalCenter: parent.verticalCenter
            }
            Label {
              text: btn.armed ? "Again to confirm" : btn.modelData.label
              color: btn.lit || btn.armed ? Commons.Color.bar.background : drawers.ink
              anchors.verticalCenter: parent.verticalCenter
            }
          }
          MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: session.cursor = btn.index
            onClicked: session.activate(btn.index)
          }
        }
      }
    }
  }
}
