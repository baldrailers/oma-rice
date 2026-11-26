// Each reminder with its countdown (and the time it's due), soonest first;
// × cancels one, + sets a new one.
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

  readonly property var locale: Qt.locale(I18n.formatLocale)
  readonly property var rows: source ? source.reminders.slice(0, Math.max(1, Number(settings.maxRows) || 5)) : []
  readonly property real nowMs: source ? source.nowMs : Date.now()
  readonly property bool editing: host ? host.editing : false

  readonly property real preferredHeight: column.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  function left(at) {
    var sec = Math.max(0, Math.round(at - nowMs / 1000))
    if (sec < 60) return "now"
    var m = Math.round(sec / 60)
    if (m < 60) return m + " min"
    var h = Math.floor(m / 60)
    return h + " h" + (m % 60 ? " " + (m % 60) + " min" : "")
  }

  Column {
    id: column
    width: parent.width
    spacing: 8 * w.s

    Item {
      width: parent.width
      height: Math.max(title.implicitHeight, plus.height)
      Label {
        id: title
        anchors.verticalCenter: parent.verticalCenter
        s: w.s
        px: 12
        strong: true
        color: Color.accent
        font.letterSpacing: 1.5 * w.s
        font.capitalization: Font.AllUppercase
        text: "Reminders"
      }
      Rectangle {
        id: plus
        anchors.right: parent.right
        width: 22 * w.s
        height: width
        radius: width / 2
        color: plusArea.containsMouse ? Color.accent : "transparent"
        border.width: 1
        border.color: Color.accent
        Label {
          anchors.centerIn: parent
          s: w.s
          px: 14
          strong: true
          color: plusArea.containsMouse ? Color.popups.background : Color.accent
          text: "+"
        }
        MouseArea {
          id: plusArea
          anchors.fill: parent
          hoverEnabled: true
          enabled: !w.editing
          cursorShape: Qt.PointingHandCursor
          onClicked: w.source.add()
        }
      }
    }

    Label {
      visible: w.rows.length === 0
      s: w.s
      px: 13
      dim: true
      width: parent.width
      text: "No reminders"
    }

    Repeater {
      model: w.rows
      Item {
        required property var modelData
        width: column.width
        height: Math.max(name.implicitHeight, when.implicitHeight)

        Label {
          id: name
          anchors.verticalCenter: parent.verticalCenter
          s: w.s
          px: 14
          strong: true
          text: modelData.label
          width: parent.width - when.width - close.width - 16 * w.s
        }
        Label {
          id: when
          anchors.verticalCenter: parent.verticalCenter
          anchors.right: close.left
          anchors.rightMargin: 8 * w.s
          s: w.s
          px: 12
          color: modelData.at * 1000 - w.nowMs < 5 * 60000 ? Color.urgent : Color.popups.text
          text: w.left(modelData.at) + (w.settings.showTime !== false
                ? "  ·  " + new Date(modelData.at * 1000).toLocaleTimeString(w.locale, Locale.ShortFormat) : "")
        }
        Label {
          id: close
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          s: w.s
          px: 13
          dim: !closeArea.containsMouse
          color: closeArea.containsMouse ? Color.urgent : Color.popups.text
          text: "×"
          MouseArea {
            id: closeArea
            anchors.fill: parent
            anchors.margins: -6 * w.s
            hoverEnabled: true
            enabled: !w.editing
            cursorShape: Qt.PointingHandCursor
            onClicked: w.source.cancel(modelData.timer)
          }
        }
      }
    }
  }
}
