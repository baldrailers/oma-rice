import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Ui

// A bracket accent, for framing a cluster of bar widgets the way a Lightgrid
// interface panel frames a readout. Ornamental only -- no pointer handling, so
// it never eats a click.
//
// Settings:
//   side  "left" | "right" | "both"   which way the arms point (default left)
//   size                              slot width in px (default 12)
//   inset                             vertical inset from the bar edges
//
// allowMultiple is true: put one on each side of a cluster. Colour follows
// Color.accent, so it tracks the active theme.
BarWidget {
  id: root
  moduleName: "jaf.hud-bracket"

  readonly property string side: settings && settings.side !== undefined
                                 ? String(settings.side) : "left"
  readonly property int span: settings && settings.size !== undefined
                              ? Number(settings.size) : 12
  readonly property real inset: settings && settings.inset !== undefined
                               ? Number(settings.inset) : 8

  readonly property bool wantsLeft: side === "left" || side === "both"
  readonly property bool wantsRight: side === "right" || side === "both"

  // Length of the short arms that turn in from the spine.
  readonly property real arm: Math.max(3, span * 0.55)

  implicitWidth: vertical ? barSize : span
  implicitHeight: vertical ? span : barSize
  visible: span > 0

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    // One spine with an arm at each end, mirrored per side. On a vertical bar
    // the whole thing turns through 90 degrees.
    ShapePath {
      strokeColor: Qt.alpha(Color.accent, 0.8)
      strokeWidth: 1.6
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      joinStyle: ShapePath.MiterJoin

      PathPolyline {
        path: {
          if (!root.wantsLeft) return []
          var w = root.width
          var h = root.height
          var i = root.inset
          var a = root.arm
          return root.vertical
            ? [Qt.point(w - i - a, i), Qt.point(w - i, i), Qt.point(w - i, h - i), Qt.point(w - i - a, h - i)]
            : [Qt.point(a, i), Qt.point(0, i), Qt.point(0, h - i), Qt.point(a, h - i)]
        }
      }
    }

    ShapePath {
      strokeColor: Qt.alpha(Color.accent, 0.8)
      strokeWidth: 1.6
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      joinStyle: ShapePath.MiterJoin

      PathPolyline {
        path: {
          if (!root.wantsRight) return []
          var w = root.width
          var h = root.height
          var i = root.inset
          var a = root.arm
          return root.vertical
            ? [Qt.point(i + a, i), Qt.point(i, i), Qt.point(i, h - i), Qt.point(i + a, h - i)]
            : [Qt.point(w - a, i), Qt.point(w, i), Qt.point(w, h - i), Qt.point(w - a, h - i)]
        }
      }
    }
  }
}
