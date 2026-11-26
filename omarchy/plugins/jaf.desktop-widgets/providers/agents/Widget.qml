// Agents that want a look first: a dot in the status's colour (waiting in the
// theme's urgent colour, done in the accent), the workspace, its agent and
// machine. Click one to open it in herdr.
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

  readonly property string show: settings.show || "active"
  readonly property var all: source ? source.agents : []
  readonly property var rows: all.filter(function (a) {
    return show === "all" || (show === "attention" ? a.rank <= 1 : a.rank < 9)
  }).slice(0, Math.max(1, Number(settings.maxRows) || 6))
  readonly property int waiting: all.filter(function (a) { return a.rank === 0 }).length
  readonly property int done: all.filter(function (a) { return a.rank === 1 }).length

  readonly property real preferredHeight: column.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  function tone(rank) { return rank === 0 ? Color.urgent : rank === 1 ? Color.accent : rank === 2 ? Color.popups.text : Util.alpha(Color.popups.text, 0.35) }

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
        text: "Agents"
      }
      Label {
        anchors.right: parent.right
        s: w.s
        px: 11
        dim: true
        text: [w.waiting > 0 ? w.waiting + " waiting" : "", w.done > 0 ? w.done + " done" : ""].filter(Boolean).join(" · ")
      }
    }

    Label {
      visible: w.rows.length === 0
      s: w.s
      px: 13
      dim: true
      width: parent.width
      text: !w.source || !w.source.loaded ? "Checking herdr…"
          : w.source.noHerdr ? "herdr isn't installed here"
          : w.all.length === 0 ? "No agents running"
          : "All quiet"
    }

    Repeater {
      model: w.rows
      Item {
        required property var modelData
        width: column.width
        height: line.implicitHeight + 6 * w.s

        Rectangle {
          anchors.fill: parent
          anchors.margins: -4 * w.s
          radius: 6 * w.s
          color: hover.containsMouse ? Util.alpha(Color.popups.text, 0.07) : "transparent"
        }
        Row {
          id: line
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width
          spacing: 8 * w.s
          Rectangle {
            width: 8 * w.s
            height: width
            radius: width / 2
            color: w.tone(modelData.rank)
            anchors.verticalCenter: parent.verticalCenter
          }
          Label {
            s: w.s
            px: 14
            strong: modelData.rank <= 1
            text: modelData.label
            width: parent.width * 0.42
          }
          Label {
            s: w.s
            px: 12
            color: w.tone(modelData.rank)
            text: modelData.status
            width: parent.width * 0.26
          }
          Label {
            s: w.s
            px: 11
            dim: true
            horizontalAlignment: Text.AlignRight
            text: modelData.machine
            width: parent.width * 0.32 - 8 * w.s - 3 * parent.spacing
          }
        }
        MouseArea {
          id: hover
          anchors.fill: parent
          hoverEnabled: true
          enabled: !(w.host && w.host.editing)
          cursorShape: Qt.PointingHandCursor
          onClicked: w.source.open(modelData)
        }
      }
    }
  }
}
