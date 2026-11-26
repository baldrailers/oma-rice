// Download and upload now, large; the last two minutes as two lines (down in
// the accent, up in the text colour); and the interface's totals.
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

  readonly property bool bits: settings.units === "bits"
  readonly property bool graph: settings.showGraph !== false
  readonly property bool totals: settings.showTotals !== false
  readonly property real preferredHeight: column.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  function rate(bps) {
    var v = bits ? bps * 8 : bps
    var units = bits ? ["bit/s", "kbit/s", "Mbit/s", "Gbit/s"] : ["B/s", "KB/s", "MB/s", "GB/s"]
    var i = 0
    while (v >= 1000 && i < units.length - 1) { v /= 1000; i++ }
    return (v >= 100 || i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i]
  }
  function size(b) {
    var units = ["B", "KB", "MB", "GB", "TB"], i = 0
    while (b >= 1000 && i < units.length - 1) { b /= 1000; i++ }
    return (b >= 100 || i === 0 ? Math.round(b) : b.toFixed(1)) + " " + units[i]
  }

  Column {
    id: column
    width: parent.width
    spacing: 6 * w.s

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
        text: "Network"
      }
      Label {
        anchors.right: parent.right
        s: w.s
        px: 11
        dim: true
        text: w.source && w.source.iface ? w.source.iface : "offline"
      }
    }

    Row {
      width: parent.width
      Repeater {
        model: [
          { arrow: "↓", value: w.source ? w.source.down : 0, tone: Color.accent },
          { arrow: "↑", value: w.source ? w.source.up : 0, tone: Color.popups.text }
        ]
        Row {
          required property var modelData
          width: column.width / 2
          spacing: 4 * w.s
          Label { s: w.s; px: 18; strong: true; color: modelData.tone; text: modelData.arrow; anchors.baseline: num.baseline }
          Label { id: num; s: w.s; px: 22; strong: true; text: w.rate(modelData.value) }
        }
      }
    }

    Canvas {
      id: plot
      visible: w.graph
      width: parent.width
      height: 40 * w.s
      property var downs: w.source ? w.source.downHistory : []
      property var ups: w.source ? w.source.upHistory : []
      property color downColor: Color.accent
      property color upColor: Util.alpha(Color.popups.text, 0.55)
      onDownsChanged: requestPaint()
      onUpsChanged: requestPaint()
      onDownColorChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var peak = 1
        downs.concat(ups).forEach(function (v) { if (v > peak) peak = v })
        function line(values, color) {
          if (values.length < 2) return
          ctx.beginPath()
          for (var i = 0; i < values.length; ++i) {
            var x = width - (values.length - 1 - i) * (width / 59)
            var y = height - 1 - (values[i] / peak) * (height - 2)
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
          }
          ctx.strokeStyle = color
          ctx.lineWidth = Math.max(1, 1.5 * w.s)
          ctx.stroke()
        }
        line(ups, upColor)
        line(downs, downColor)
      }
    }

    Label {
      visible: w.totals && w.source && w.source.iface !== ""
      s: w.s
      px: 11
      dim: true
      width: parent.width
      text: w.source ? "Total  ↓ " + w.size(w.source.rxTotal) + "   ↑ " + w.size(w.source.txTotal) : ""
    }
  }
}
