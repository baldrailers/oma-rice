// A gauge: a faint track and an arc for value (0-100), the number inside and
// a caption under it. Turns the theme's urgent colour from `warnAt` up.
import QtQuick
import QtQuick.Shapes
import qs.Commons

Item {
  id: ring
  property real s: 1
  property real value: 0
  property string centre: ""
  property string caption: ""
  property real warnAt: 85
  property real d: 52 * s
  readonly property real stroke: 5 * s
  readonly property color tone: value >= warnAt ? Color.urgent : Color.accent

  implicitWidth: d
  implicitHeight: d + 22 * s

  Shape {
    width: ring.d
    height: ring.d
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
      fillColor: "transparent"
      strokeColor: Util.alpha(Color.popups.text, 0.12)
      strokeWidth: ring.stroke
      capStyle: ShapePath.RoundCap
      PathAngleArc { centerX: ring.d / 2; centerY: ring.d / 2; radiusX: (ring.d - ring.stroke) / 2; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
    }
    ShapePath {
      fillColor: "transparent"
      strokeColor: ring.tone
      strokeWidth: ring.stroke
      capStyle: ShapePath.RoundCap
      PathAngleArc {
        centerX: ring.d / 2; centerY: ring.d / 2
        radiusX: (ring.d - ring.stroke) / 2; radiusY: radiusX
        startAngle: -90
        sweepAngle: 360 * Math.max(0, Math.min(100, ring.value)) / 100
      }
    }
  }

  Label {
    s: ring.s
    px: 13
    strong: true
    text: ring.centre
    width: ring.d
    horizontalAlignment: Text.AlignHCenter
    y: (ring.d - height) / 2
  }

  Label {
    s: ring.s
    px: 11
    dim: true
    text: ring.caption
    width: ring.d + 8 * ring.s
    x: -4 * ring.s
    horizontalAlignment: Text.AlignHCenter
    y: ring.d + 5 * ring.s
  }
}
