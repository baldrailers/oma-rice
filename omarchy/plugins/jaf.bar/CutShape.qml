import QtQuick
import QtQuick.Shapes
import qs.Commons

// The cut-corner card PopupCuts draws behind a popup card's content: top-left
// and bottom-right cut at 45 degrees, in the popups' background and border.
Shape {
  id: shape
  property Item card: null
  property real cut: 16
  property real stroke: 1
  property bool all: false

  anchors.fill: parent
  z: -1
  preferredRendererType: Shape.CurveRenderer

  ShapePath {
    strokeWidth: shape.stroke
    strokeColor: Color.popups.border
    fillColor: Color.popups.background
    joinStyle: ShapePath.MiterJoin
    PathPolyline {
      path: {
        var w = shape.width, h = shape.height, i = shape.stroke / 2, c = Math.min(shape.cut, h / 3, w / 3)
        if (shape.all)
          return [Qt.point(c + i, i), Qt.point(w - c - i, i), Qt.point(w - i, c + i), Qt.point(w - i, h - c - i),
                  Qt.point(w - c - i, h - i), Qt.point(c + i, h - i), Qt.point(i, h - c - i), Qt.point(i, c + i), Qt.point(c + i, i)]
        return [Qt.point(c + i, i), Qt.point(w - i, i), Qt.point(w - i, h - c - i),
                Qt.point(w - c - i, h - i), Qt.point(i, h - i), Qt.point(i, c + i), Qt.point(c + i, i)]
      }
    }
  }
}
