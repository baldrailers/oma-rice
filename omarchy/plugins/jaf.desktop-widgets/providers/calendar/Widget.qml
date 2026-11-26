// This month as a grid, weeks starting on the locale's first day, today
// filled with the accent.
import QtQuick
import qs.Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md).
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1
  readonly property var locale: Qt.locale(I18n.formatLocale)
  readonly property date now: host ? host.now : new Date()
  readonly property int firstDay: locale.firstDayOfWeek % 7   // 0 = Sunday

  // 42 cells: the days before the 1st from last month, this month, then next.
  readonly property var cells: {
    var y = now.getFullYear(), m = now.getMonth()
    var lead = (new Date(y, m, 1).getDay() - firstDay + 7) % 7
    var out = []
    for (var i = 0; i < 42; ++i) {
      var d = new Date(y, m, 1 - lead + i)
      out.push({ day: d.getDate(), inMonth: d.getMonth() === m, today: d.getMonth() === m && d.getDate() === now.getDate() })
    }
    // Drop a sixth row that holds only next month.
    return out[35].inMonth ? out : out.slice(0, 35)
  }
  readonly property real cell: contentWidth > 0 ? contentWidth / 7 : 0

  Label {
    id: head
    s: w.s
    px: 13
    strong: true
    color: Color.accent
    font.letterSpacing: 1.5 * w.s
    font.capitalization: Font.AllUppercase
    text: w.now.toLocaleDateString(w.locale, "MMMM yyyy")
    width: parent.width
  }

  Row {
    id: names
    anchors.top: head.bottom
    anchors.topMargin: 10 * w.s
    Repeater {
      model: 7
      Label {
        required property int index
        s: w.s
        px: 11
        dim: true
        width: w.cell
        horizontalAlignment: Text.AlignHCenter
        text: w.locale.dayName((w.firstDay + index) % 7, Locale.NarrowFormat)
      }
    }
  }

  Grid {
    anchors.top: names.bottom
    anchors.topMargin: 6 * w.s
    columns: 7
    Repeater {
      model: w.cells
      Item {
        required property var modelData
        width: w.cell
        height: w.cell * 0.86
        Rectangle {
          anchors.centerIn: parent
          width: Math.min(parent.width, parent.height) - 2 * w.s
          height: width
          radius: width / 2
          color: Color.accent
          visible: modelData.today
        }
        Label {
          anchors.centerIn: parent
          s: w.s
          px: 13
          strong: modelData.today
          color: modelData.today ? Color.popups.background : Color.popups.text
          opacity: modelData.inMonth ? 1 : 0.3
          text: Number(modelData.day).toLocaleString(w.locale, "f", 0)
        }
      }
    }
  }
}
