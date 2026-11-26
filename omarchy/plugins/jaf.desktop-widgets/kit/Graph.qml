// A small line graph of recent values, oldest first, newest at the right edge.
// `points` is how many fit across (older ones scroll off); `min` / `max` fix
// the scale, or leave `max` unset to scale to the highest value shown. The
// line turns the theme's urgent colour when the newest value reaches `warnAt`.
import QtQuick
import qs.Commons

Canvas {
  id: graph
  property real s: 1
  property var values: []
  property int points: 60
  property real min: 0
  property var max: undefined         // a number, or undefined for auto
  property real warnAt: Infinity
  property color tone: Color.accent
  property bool fill: true            // a faint area under the line

  implicitWidth: 120 * s
  implicitHeight: 28 * s

  // Any list-like value: model data hands QML lists over as sequences, which
  // aren't JavaScript arrays (Array.isArray is false), so copy by index.
  function toList(v) {
    var out = []
    var n = v && typeof v === "object" ? Number(v.length) || 0 : 0
    for (var i = 0; i < n; ++i) out.push(Number(v[i]))
    return out
  }
  readonly property var shownValues: toList(values).filter(function (v) { return isFinite(v) }).slice(-Math.max(2, points))
  readonly property real ceiling: {
    if (max !== undefined && isFinite(Number(max))) return Number(max)
    var peak = min + 1
    shownValues.forEach(function (v) { if (v > peak) peak = v })
    return peak
  }
  readonly property color line: shownValues.length && shownValues[shownValues.length - 1] >= warnAt ? Color.urgent : tone
  readonly property color base: Util.alpha(Color.popups.text, 0.1)

  onShownValuesChanged: requestPaint()
  onLineChanged: requestPaint()
  onBaseChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d")
    ctx.reset()
    ctx.fillStyle = base
    ctx.fillRect(0, height - 1, width, 1)
    var pts = shownValues
    if (pts.length < 2) return
    var span = Math.max(1e-9, ceiling - min)
    var step = width / Math.max(1, points - 1)
    var lw = Math.max(1, 1.5 * s)
    function x(i) { return width - (pts.length - 1 - i) * step }
    function y(v) { return height - lw / 2 - Math.max(0, Math.min(1, (v - min) / span)) * (height - lw) }
    ctx.beginPath()
    for (var i = 0; i < pts.length; ++i) {
      if (i === 0) ctx.moveTo(x(i), y(pts[i])); else ctx.lineTo(x(i), y(pts[i]))
    }
    if (fill) {
      ctx.save()
      ctx.lineTo(x(pts.length - 1), height)
      ctx.lineTo(x(0), height)
      ctx.closePath()
      ctx.globalAlpha = 0.15
      ctx.fillStyle = line
      ctx.fill()
      ctx.restore()
      ctx.beginPath()
      for (var j = 0; j < pts.length; ++j) {
        if (j === 0) ctx.moveTo(x(j), y(pts[j])); else ctx.lineTo(x(j), y(pts[j]))
      }
    }
    ctx.strokeStyle = line
    ctx.lineWidth = lw
    ctx.lineJoin = "round"
    ctx.stroke()
  }
}
