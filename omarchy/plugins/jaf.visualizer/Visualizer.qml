import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Commons
import qs.Ui

// Audio spectrum in the bar.
//
// cava does the capture and FFT (PipeWire input) and prints one line per frame
// of `;`-separated levels, 0-100; this widget only draws them. cava's
// sleep_timer stops output after a few seconds of silence, so a quiet desktop
// costs nothing beyond an idle process -- the bars settle flat (or the widget
// collapses, with "idle": "hide").
//
// shell.json settings: bars (12), framerate (30), idle ("flat" | "hide").
//
// Click it for a panel in Omarchy's own style: what's playing (any MPRIS
// player), with cover art and previous / play-pause / next, plus the output
// device and its volume. Arrow keys skip, Enter plays/pauses.
Panel {
  id: root
  moduleName: "jaf.visualizer"
  ipcTarget: "jaf.visualizer"

  // Panel, unlike BarWidget, has no orientation helpers of its own.
  readonly property bool vertical: bar ? bar.vertical : false
  readonly property int barSize: bar ? bar.barSize : Style.bar.sizeHorizontal

  // ----------------------------------------------------------- now playing
  readonly property var players: Mpris.players ? Mpris.players.values : []
  // The one that's playing, else the first that has a track.
  readonly property var player: {
    var list = root.players, fallback = null
    for (var i = 0; i < list.length; i++) {
      if (list[i].playbackState === MprisPlaybackState.Playing) return list[i]
      if (!fallback && list[i].trackTitle) fallback = list[i]
    }
    return fallback || (list.length ? list[0] : null)
  }
  readonly property bool hasTrack: !!(player && (player.trackTitle || player.trackArtist))

  function clock(sec) {
    if (!(sec > 0)) return "0:00"
    var m = Math.floor(sec / 60), s = Math.floor(sec % 60)
    return m + ":" + (s < 10 ? "0" : "") + s
  }

  // Output device: PipeWire's default sink, tracked so volume stays live.
  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }

  // Position only updates on demand; tick it while the panel shows it.
  Timer {
    interval: 1000
    repeat: true
    running: root.opened && root.player && root.player.playbackState === MprisPlaybackState.Playing
    onTriggered: if (root.player) root.player.positionChanged()
  }

  readonly property int barCount: Math.max(4, Math.min(48, Number(setting("bars", 12))))
  readonly property int framerate: Math.max(10, Math.min(60, Number(setting("framerate", 30))))
  readonly property bool hideWhenIdle: setting("idle", "flat") === "hide"

  property var levels: []
  property bool silent: true
  readonly property bool collapsed: hideWhenIdle && silent

  readonly property color ink: bar ? bar.barForeground : Color.foreground
  readonly property real stroke: Style.spaceReal(3)
  readonly property real gap: Style.spaceReal(2)
  // Bars grow both ways from the centre line, up to this share of the bar.
  readonly property real span: barSize * 0.62

  function flat() {
    var a = []
    for (var i = 0; i < barCount; i++) a.push(0)
    return a
  }

  Component.onCompleted: { levels = flat(); cava.running = true }
  onBarCountChanged: { levels = flat(); cava.running = false }

  // No output for a moment = cava went to sleep on silence: settle flat.
  Timer {
    id: silenceTimer
    interval: 600
    onTriggered: { root.levels = root.flat(); root.silent = true }
  }

  Process {
    id: cava
    // Started from Component.onCompleted: a `running: true` binding never
    // fired here, presumably racing the widget's settings being assigned.
    running: false
    command: ["bash", "-c",
      'command -v cava >/dev/null || { echo MISSING; exit 0; }; ' +
      'exec cava -p <(printf "%s\\n" ' +
      '"[general]" "bars = ' + root.barCount + '" "framerate = ' + root.framerate + '" ' +
      '"autosens = 1" "sleep_timer = 2" ' +
      '"[input]" "method = pipewire" "source = auto" ' +
      '"[output]" "method = raw" "raw_target = /dev/stdout" "data_format = ascii" ' +
      '"ascii_max_range = 100" "bar_delimiter = 59" "frame_delimiter = 10" ' +
      '"[smoothing]" "noise_reduction = 70")']

    stdout: SplitParser {
      onRead: function(line) {
        if (line === "MISSING") { root.missing = true; return }
        var parts = line.split(";")
        var out = []
        var any = false
        for (var i = 0; i < root.barCount; i++) {
          var v = Number(parts[i]) || 0
          if (v > 0) any = true
          out.push(v)
        }
        root.levels = out
        if (any) { root.silent = false; silenceTimer.restart() }
      }
    }

    // Restart if cava dies (e.g. PipeWire restarted), but not in a tight loop.
    onRunningChanged: if (!running && !root.missing) restartTimer.start()
  }
  property bool missing: false
  Timer { id: restartTimer; interval: 3000; onTriggered: cava.running = true }

  // Rebuild cava's config when the settings change.
  onFramerateChanged: { cava.running = false }

  readonly property real contentLength: barCount * stroke + (barCount - 1) * gap

  visible: !missing
  implicitWidth: vertical ? barSize : (collapsed || missing ? 0 : contentLength + Style.spaceReal(8))
  implicitHeight: vertical ? (collapsed || missing ? 0 : contentLength + Style.spaceReal(8)) : barSize

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    hasVisualContent: true
    labelVisible: false
    pressable: true
    onPressed: function(b) { root.toggle() }
    tooltipText: root.opened ? "" : root.hasTrack
      ? (root.player.trackTitle || "") + (root.player.trackArtist ? " — " + root.player.trackArtist : "")
      : (root.silent ? "Audio visualizer — nothing playing" : "Audio visualizer")
  }

  // No Behavior on the bar lengths: a tween per cava frame kept the animation
  // running nonstop, so the bar (and two other shell windows with it)
  // repainted at the display rate. cava already smooths (noise_reduction),
  // so jumping straight to each level looks the same and repaints at
  // `framerate`: the shell went from ~19% to ~9% CPU with audio playing.
  // Horizontal bar: vertical strokes in a row.
  Row {
    visible: !root.vertical && !root.collapsed
    anchors.centerIn: parent
    spacing: root.gap

    Repeater {
      model: root.barCount
      Rectangle {
        required property int index
        width: root.stroke
        height: Math.max(root.stroke, root.span * (root.levels[index] || 0) / 100)
        anchors.verticalCenter: parent.verticalCenter
        radius: width / 2
        color: root.ink
        opacity: root.silent ? 0.35 : 1
        Behavior on opacity { NumberAnimation { duration: 300 } }
      }
    }
  }

  // Vertical bar: horizontal strokes in a column.
  Column {
    visible: root.vertical && !root.collapsed
    anchors.centerIn: parent
    spacing: root.gap

    Repeater {
      model: root.barCount
      Rectangle {
        required property int index
        height: root.stroke
        width: Math.max(root.stroke, root.span * (root.levels[index] || 0) / 100)
        anchors.horizontalCenter: parent.horizontalCenter
        radius: height / 2
        color: root.ink
        opacity: root.silent ? 0.35 : 1
      }
    }
  }

  // ------------------------------------------------------------------ panel
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(320))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onActivateRequested: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
      onMoveRequested: function(dx, dy) {
        if (!root.player) return
        if (dx < 0 && root.player.canGoPrevious) root.player.previous()
        else if (dx > 0 && root.player.canGoNext) root.player.next()
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(12)

        // Cover art beside title / artist / album.
        Row {
          width: parent.width
          spacing: Style.space(12)

          Rectangle {
            id: artBox
            width: Style.space(72)
            height: width
            radius: Style.cornerRadius > 0 ? Style.space(6) : 0
            color: Qt.alpha(root.barForeground, 0.10)
            clip: true
            Image {
              anchors.fill: parent
              source: root.player && root.player.trackArtUrl ? root.player.trackArtUrl : ""
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              visible: status === Image.Ready
            }
            Text {
              anchors.centerIn: parent
              visible: !(root.player && root.player.trackArtUrl)
              text: "󰝚"   // md-music_note
              color: root.barForeground
              opacity: 0.5
              font.family: Style.font.family
              font.pixelSize: Style.font.display
            }
          }

          Column {
            width: parent.width - artBox.width - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)
            Line { text: root.hasTrack ? (root.player.trackTitle || "Unknown title") : "Nothing playing"; bold: true; size: Style.font.title }
            Line { text: root.hasTrack ? (root.player.trackArtist || "") : "Start something in any media app"; dim: true }
            Line { text: root.hasTrack ? (root.player.trackAlbum || "") : ""; dim: true; size: Style.font.caption }
            Line {
              text: root.player ? (root.player.identity || root.player.desktopEntry || "") : ""
              dim: true
              size: Style.font.caption
            }
          }
        }

        // Progress, when the player reports a length.
        Column {
          visible: root.hasTrack && root.player.lengthSupported && root.player.length > 0
          width: parent.width
          spacing: Style.space(4)
          Item {
            width: parent.width
            implicitHeight: Style.space(4)
            Rectangle { id: progTrack; anchors.fill: parent; radius: height / 2; color: Qt.alpha(root.barForeground, 0.12) }
            Rectangle {
              height: progTrack.height
              radius: progTrack.radius
              color: root.barForeground
              width: root.player && root.player.length > 0
                     ? Math.max(height, progTrack.width * Math.min(1, root.player.position / root.player.length)) : 0
            }
          }
          Item {
            width: parent.width
            implicitHeight: posText.implicitHeight
            Line { id: posText; text: root.player ? root.clock(root.player.position) : ""; dim: true; size: Style.font.caption; width: undefined }
            Line { anchors.right: parent.right; text: root.player ? root.clock(root.player.length) : ""; dim: true; size: Style.font.caption; width: undefined }
          }
        }

        // Transport controls.
        Row {
          visible: !!root.player
          anchors.horizontalCenter: parent.horizontalCenter
          spacing: Style.space(28)
          Control {
            glyph: "󰒮"   // md-skip_previous
            enabled: root.player && root.player.canGoPrevious
            onClicked: root.player.previous()
          }
          Control {
            glyph: root.player && root.player.playbackState === MprisPlaybackState.Playing
                   ? "󰏤"   // md-pause
                   : "󰐊"   // md-play
            big: true
            enabled: root.player && root.player.canTogglePlaying
            onClicked: root.player.togglePlaying()
          }
          Control {
            glyph: "󰒭"   // md-skip_next
            enabled: root.player && root.player.canGoNext
            onClicked: root.player.next()
          }
        }

        PanelSeparator { foreground: root.barForeground; visible: !!root.sink }

        Item {
          visible: !!root.sink
          width: parent.width
          implicitHeight: outLabel.implicitHeight
          Line {
            id: outLabel
            width: parent.width - volText.implicitWidth - Style.space(8)
            text: root.sink ? (root.sink.description || root.sink.nickname || root.sink.name || "") : ""
            dim: true
            size: Style.font.bodySmall
          }
          Line {
            id: volText
            anchors.right: parent.right
            width: undefined
            text: root.sink && root.sink.audio
                  ? (root.sink.audio.muted ? "muted" : Math.round(root.sink.audio.volume * 100) + "%") : ""
            size: Style.font.bodySmall
          }
        }
      }
    }
  }

  component Line: Text {
    property bool dim: false
    property bool bold: false
    property int size: Style.font.bodySmall
    width: parent ? parent.width : implicitWidth
    elide: Text.ElideRight
    textFormat: Text.PlainText
    visible: text !== ""
    color: root.barForeground
    opacity: dim ? 0.6 : 1
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: size
    font.bold: bold
  }

  component Control: Text {
    property string glyph: ""
    property bool big: false
    signal clicked()
    text: glyph
    color: root.barForeground
    opacity: !enabled ? 0.3 : area.containsMouse ? 1 : 0.8
    font.family: Style.font.family
    font.pixelSize: big ? Style.font.displayLarge : Style.font.iconLarge
    MouseArea {
      id: area
      anchors.fill: parent
      anchors.margins: -Style.space(6)
      hoverEnabled: true
      enabled: parent.enabled
      cursorShape: Qt.PointingHandCursor
      onClicked: parent.clicked()
    }
  }
}
