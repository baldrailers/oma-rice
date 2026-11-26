// A horizontal meter: a faint track and a fill for value (0-100). Turns the
// theme's urgent colour from `warnAt` up. Size it like any Item; the height
// is the bar's thickness.
import QtQuick
import qs.Commons

Item {
  id: bar
  property real s: 1
  property real value: 0
  property real warnAt: 101          // never, unless set
  property color tone: Color.accent
  readonly property color shown: value >= warnAt ? Color.urgent : tone

  implicitWidth: 120 * s
  implicitHeight: 6 * s

  Rectangle {
    anchors.fill: parent
    radius: height / 2
    color: Util.alpha(Color.popups.text, 0.12)
  }
  Rectangle {
    height: parent.height
    radius: height / 2
    width: Math.max(height, parent.width * Math.max(0, Math.min(100, bar.value)) / 100)
    visible: bar.value > 0
    color: bar.shown
    Behavior on width { NumberAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }
  }
}
