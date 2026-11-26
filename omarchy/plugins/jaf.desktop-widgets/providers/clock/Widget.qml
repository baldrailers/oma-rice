// Weekday, the time large, the date, and (if on) the bar clock's other time
// zones in a grid under it, each with a +1 / −1 when its day differs.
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
  readonly property date now: host ? host.now : new Date()

  readonly property bool showZones: settings.showZones !== false
  readonly property var zones: showZones && source ? source.zones.filter(function (z) { return !isNaN(z.offset) }) : []
  readonly property int zoneColumns: Math.min(3, Math.max(1, zones.length))

  // Grow to fit the zones.
  readonly property real preferredHeight: column.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  function timeText(d) {
    if (settings.hourFormat === "12") return d.toLocaleTimeString(Qt.locale("en_US"), "h:mm AP")
    if (settings.hourFormat === "24") return d.toLocaleTimeString(w.locale, "HH:mm")
    return d.toLocaleTimeString(w.locale, Locale.ShortFormat)
  }

  // The time in a zone `offset` minutes east of UTC, as a local Date that reads right.
  function zoneDate(offset) {
    return new Date(w.now.getTime() + (offset + w.now.getTimezoneOffset()) * 60000)
  }

  function dayShift(d) {
    var a = new Date(w.now.getFullYear(), w.now.getMonth(), w.now.getDate())
    var b = new Date(d.getFullYear(), d.getMonth(), d.getDate())
    var n = Math.round((b - a) / 86400000)
    return n > 0 ? "+" + n : n < 0 ? "−" + (-n) : ""
  }

  Column {
    id: column
    width: parent.width
    spacing: 2 * w.s

    Label {
      visible: w.settings.showWeekday !== false
      s: w.s
      px: 12
      strong: true
      color: Color.accent
      font.letterSpacing: 2 * w.s
      font.capitalization: Font.AllUppercase
      text: w.now.toLocaleDateString(w.locale, "dddd")
      width: parent.width
    }
    Label {
      s: w.s
      px: 54
      strong: true
      text: w.timeText(w.now)
      width: parent.width
    }
    Label {
      visible: w.settings.showDate !== false
      s: w.s
      px: 14
      dim: true
      text: w.now.toLocaleDateString(w.locale, "d MMMM yyyy")
      width: parent.width
    }

    Item { visible: w.zones.length > 0; width: 1; height: 10 * w.s }

    Rectangle {
      visible: w.zones.length > 0
      width: parent.width
      height: 1
      color: Util.alpha(Color.popups.text, 0.15)
    }

    Item { visible: w.zones.length > 0; width: 1; height: 8 * w.s }

    Grid {
      visible: w.zones.length > 0
      width: parent.width
      columns: w.zoneColumns
      rowSpacing: 8 * w.s
      Repeater {
        model: w.zones
        Column {
          required property var modelData
          readonly property date at: w.zoneDate(modelData.offset)
          width: column.width / w.zoneColumns
          spacing: 1 * w.s
          Label {
            s: w.s
            px: 11
            strong: true
            dim: true
            font.letterSpacing: 1 * w.s
            text: modelData.label
            width: parent.width
          }
          Row {
            spacing: 4 * w.s
            Label { s: w.s; px: 16; strong: true; text: w.timeText(parent.parent.at) }
            Label {
              s: w.s
              px: 10
              color: Color.accent
              text: w.dayShift(parent.parent.at)
              anchors.top: parent.top
            }
          }
        }
      }
    }
  }
}
