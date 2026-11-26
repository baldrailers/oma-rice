// The tailnet as a list (a dot, the name, its OS or when it was last seen)
// or as numbers (how many online and offline), filtered to all, online only
// or offline only.
import QtQuick
import qs.Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md); source is this folder's Source.qml.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1

  readonly property string filter: settings.filter || "all"
  readonly property bool numbers: settings.display === "numbers"
  readonly property var machines: source ? source.machines.filter(function (m) { return settings.showSelf === true || !m.self }) : []
  readonly property var shown: machines.filter(function (m) { return filter === "all" || (filter === "online") === m.online })
  readonly property int online: machines.filter(function (m) { return m.online }).length
  readonly property int offline: machines.length - online
  readonly property var rows: shown.slice(0, Math.max(1, Number(settings.maxRows) || 8))
  readonly property bool running: !source || !source.loaded || source.state === "Running"

  readonly property real preferredHeight: column.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  function ago(ms) {
    if (!ms) return "offline"
    var min = Math.max(0, Math.round((Date.now() - ms) / 60000))
    if (min < 60) return min + " min ago"
    var h = Math.round(min / 60)
    if (h < 48) return h + " h ago"
    return Math.round(h / 24) + " days ago"
  }

  Column {
    id: column
    width: parent.width
    spacing: 8 * w.s

    Item {
      width: parent.width
      height: title.implicitHeight
      Label {
        id: title
        s: w.s
        px: 12
        strong: true
        color: Color.accent
        font.letterSpacing: 1.5 * w.s
        font.capitalization: Font.AllUppercase
        text: "Tailscale"
      }
      Label {
        anchors.right: parent.right
        s: w.s
        px: 11
        dim: true
        visible: !w.numbers && w.running
        text: w.filter === "all" ? w.online + " of " + w.machines.length + " online"
            : w.shown.length > w.rows.length ? (w.shown.length - w.rows.length) + " more" : ""
      }
    }

    Label {
      visible: !w.running || (w.source && w.source.loaded && w.shown.length === 0 && !w.numbers)
      s: w.s
      px: 13
      dim: true
      width: parent.width
      text: !w.running ? (w.source.state === "" ? "Tailscale isn't installed here" : "Tailscale is " + w.source.state.toLowerCase())
          : w.filter === "online" ? "Nothing online" : w.filter === "offline" ? "Everything is online" : "No machines"
    }

    // Numbers.
    Row {
      visible: w.numbers && w.running
      width: parent.width
      Repeater {
        model: [
          { label: "online", count: w.online, tone: Color.accent, on: w.filter !== "offline" },
          { label: "offline", count: w.offline, tone: Color.popups.text, on: w.filter !== "online" }
        ].filter(function (n) { return n.on })
        Column {
          required property var modelData
          width: column.width / (w.filter === "all" ? 2 : 1)
          Label { s: w.s; px: 40; strong: true; color: modelData.tone; text: modelData.count }
          Label { s: w.s; px: 12; dim: true; text: modelData.label }
        }
      }
    }

    // List.
    Repeater {
      model: w.numbers || !w.running ? [] : w.rows
      Row {
        required property var modelData
        width: column.width
        spacing: 8 * w.s
        Rectangle {
          width: 8 * w.s
          height: width
          radius: width / 2
          anchors.verticalCenter: parent.verticalCenter
          color: modelData.online ? Color.accent : "transparent"
          border.width: modelData.online ? 0 : 1
          border.color: Util.alpha(Color.popups.text, 0.45)
        }
        Label {
          s: w.s
          px: 13
          strong: modelData.online
          dim: !modelData.online
          text: modelData.name + (modelData.self ? "  (this)" : "")
          width: parent.width * 0.55
        }
        Label {
          s: w.s
          px: 11
          dim: true
          horizontalAlignment: Text.AlignRight
          text: modelData.online ? modelData.os : w.ago(modelData.lastSeen)
          width: parent.width * 0.45 - 8 * w.s - 2 * parent.spacing
        }
      }
    }
  }
}
