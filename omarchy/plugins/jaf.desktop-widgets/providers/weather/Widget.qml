// Current conditions large, today's high and low, and the next days.
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md); source is this folder's Source.qml.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var locale: Qt.locale(I18n.formatLocale)
  readonly property var wx: source ? source.report : null
  readonly property bool ready: wx !== null && wx.ok === true

  function deg(v) { return v === undefined || v === null || isNaN(v) || !w.source ? "–" : Number(Math.round(w.source.temp(v))).toLocaleString(w.locale, "f", 0) + "°" }

  Label {
    visible: !w.ready
    anchors.centerIn: parent
    s: w.s
    px: 14
    dim: true
    text: w.wx && w.wx.failed ? strings.t("unavailable") : strings.t("loading")
  }

  Item {
    visible: w.ready
    anchors.fill: parent

    Label {
      id: place
      s: w.s
      px: 12
      strong: true
      color: Color.accent
      font.letterSpacing: 1.5 * w.s
      font.capitalization: Font.AllUppercase
      text: w.ready ? w.wx.place : ""
      width: parent.width
    }

    Row {
      id: hero
      anchors.top: place.bottom
      anchors.topMargin: 4 * w.s
      spacing: 12 * w.s
      Label {
        s: w.s
        px: 40
        color: Color.accent
        text: w.ready ? w.source.icon(w.wx.code, !w.wx.isDay) : ""
        anchors.verticalCenter: parent.verticalCenter
      }
      Label {
        s: w.s
        px: 44
        strong: true
        text: w.ready ? w.deg(w.wx.temp) : ""
        anchors.verticalCenter: parent.verticalCenter
      }
      Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2 * w.s
        Label {
          s: w.s
          px: 14
          strong: true
          text: w.ready ? strings.t(w.source.conditionKey(w.wx.code)) : ""
          width: 120 * w.s
        }
        Label {
          s: w.s
          px: 12
          dim: true
          text: w.ready ? strings.t("highLow").arg(w.deg(w.wx.max)).arg(w.deg(w.wx.min)) : ""
          width: 120 * w.s
        }
      }
    }

    Row {
      anchors.bottom: parent.bottom
      width: parent.width
      Repeater {
        model: w.ready ? w.wx.days : []
        Column {
          required property var modelData
          width: parent.width / Math.max(1, w.wx.days.length)
          spacing: 2 * w.s
          Label {
            s: w.s
            px: 11
            dim: true
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: w.locale.dayName(new Date(modelData.date + "T12:00:00").getDay(), Locale.ShortFormat)
          }
          Label {
            s: w.s
            px: 18
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: w.source.icon(modelData.code, false)
          }
          Label {
            s: w.s
            px: 11
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: w.deg(modelData.max) + " " + w.deg(modelData.min)
          }
        }
      }
    }
  }
}
