// A QML widget with no Source: everything it needs is the host's clock.
// Copy this folder to ~/.config/omarchy/extensions/widgets/ to try it.
import QtQuick
import qs.Commons
import "../../kit"   // Card, Label, Ring (copied beside every provider)

Card {
  id: w
  // Set by the host.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1

  readonly property date now: host ? host.now : new Date()
  readonly property real done: {
    var y = now.getFullYear()
    var start = new Date(y, 0, 1), end = new Date(y + 1, 0, 1)
    return 100 * (now - start) / (end - start)
  }
  readonly property int daysLeft: Math.ceil((new Date(now.getFullYear() + 1, 0, 1) - now) / 86400000)

  Row {
    anchors.verticalCenter: parent.verticalCenter
    spacing: 18 * w.s

    Ring {
      s: w.s
      value: w.done
      warnAt: 101
      centre: Math.floor(w.done) + "%"
      caption: String(w.now.getFullYear())
    }

    Column {
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2 * w.s
      Label { s: w.s; px: 30; strong: true; text: w.daysLeft }
      Label { s: w.s; px: 13; dim: true; text: w.daysLeft === 1 ? "day left this year" : "days left this year" }
    }
  }
}
