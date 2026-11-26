import QtQuick
import QtQuick.Shapes
import qs.Commons
import qs.Ui

// A decorative circuit trace for the empty stretches of the bar.
//
// Purely ornamental: no pointer handling, so it never eats a click. Place one in
// each gap between widget clusters (allowMultiple is true). Width comes from the
// `size` setting, matching omarchy.spacer's convention, so it doubles as a
// spacer that happens to be lit.
//
// Colour is Color.accent, so it follows the active theme rather than pinning a
// hue -- cyan on Lightgrid, lime on Hexmesh.
BarWidget {
  id: root
  moduleName: "jaf.circuit-trace"

  readonly property int span: Number(setting("size", 180))
  // How far the trace steps off its baseline at each via.
  readonly property real riseAmount: 7
  readonly property bool flow: Style.boolToken(setting("flow", true), true)

  implicitWidth: vertical ? barSize : span
  implicitHeight: vertical ? span : barSize
  visible: span > 0

  // Trace geometry, as a point list. Horizontal bars get a baseline near the
  // inner edge that steps up mid-run; vertical bars get the same rotated.
  function tracePoints() {
    var w = root.width
    var h = root.height
    var r = root.riseAmount
    if (root.vertical) {
      var bx = w - 9
      return [Qt.point(bx, 0), Qt.point(bx, h * 0.30),
              Qt.point(bx - r, h * 0.30 + r), Qt.point(bx - r, h * 0.70),
              Qt.point(bx, h * 0.70 + r), Qt.point(bx, h)]
    }
    var by = h - 9
    return [Qt.point(0, by), Qt.point(w * 0.30, by),
            Qt.point(w * 0.30 + r, by - r), Qt.point(w * 0.70, by - r),
            Qt.point(w * 0.70 + r, by), Qt.point(w, by)]
  }

  Shape {
    anchors.fill: parent
    preferredRendererType: Shape.CurveRenderer

    // The trace itself: static geometry, drawn once.
    ShapePath {
      strokeColor: Qt.alpha(Color.accent, 0.30)
      strokeWidth: 1
      fillColor: "transparent"
      capStyle: ShapePath.FlatCap
      joinStyle: ShapePath.MiterJoin
      PathPolyline { path: root.tracePoints() }
    }
  }

  // Motes ride the trace as two small items positioned from a PathInterpolator.
  //
  // The obvious implementation -- a dashed ShapePath with an animated
  // dashOffset -- burned 13% of a CPU core continuously: changing dashOffset
  // re-tessellates the path every frame, and this panel runs at 144 Hz. Moving
  // tiny items instead is a transform the GPU handles without touching
  // geometry. Same effect, measured at 0.3%.
  property real flowProgress: 0

  // Stepped rather than smooth, and deliberately so.
  //
  // Any continuous animation forces the whole 1920x35 bar layer to repaint at
  // the panel's refresh rate; at 144 Hz that cost ~13% of a core for a dashed
  // ShapePath and ~10% even for a pure transform. The bottleneck is the repaint
  // rate, not what is being animated. Stepping at 10 fps cuts repaints ~14x and
  // reads as discrete packets, which suits the metaphor better anyway.
  readonly property int flowFps: Number(setting("flowFps", 10))

  Timer {
    running: root.flow && root.visible
    interval: Math.max(40, Math.round(1000 / Math.max(1, root.flowFps)))
    repeat: true
    onTriggered: {
      var step = root.interval2Step()
      root.flowProgress = (root.flowProgress + step) % 1
    }
  }

  // Fraction of the loop to advance per tick, from the 2.6s lap time.
  function interval2Step() {
    return 1 / Math.max(1, root.flowFps * 2.6)
  }

  Path {
    id: motePath
    startX: root.tracePoints()[0].x
    startY: root.tracePoints()[0].y
    PathLine { x: root.tracePoints()[1].x; y: root.tracePoints()[1].y }
    PathLine { x: root.tracePoints()[2].x; y: root.tracePoints()[2].y }
    PathLine { x: root.tracePoints()[3].x; y: root.tracePoints()[3].y }
    PathLine { x: root.tracePoints()[4].x; y: root.tracePoints()[4].y }
    PathLine { x: root.tracePoints()[5].x; y: root.tracePoints()[5].y }
  }

  PathInterpolator {
    id: moteA
    path: motePath
    progress: root.flowProgress
  }

  PathInterpolator {
    id: moteB
    path: motePath
    // Half a lap behind, so the two are evenly spaced.
    progress: (root.flowProgress + 0.5) % 1
  }

  Repeater {
    model: root.flow ? [moteA, moteB] : []

    Rectangle {
      required property var modelData
      width: 3.2
      height: 3.2
      radius: 1.6
      color: Qt.alpha(Color.accent, 0.95)
      x: modelData.x - width / 2
      y: modelData.y - height / 2
    }
  }

  // Via pads at the step corners.
  Repeater {
    model: [root.tracePoints()[2], root.tracePoints()[3]]

    Rectangle {
      required property var modelData
      width: 3.4
      height: 3.4
      radius: 1.7
      x: modelData.x - width / 2
      y: modelData.y - height / 2
      color: Qt.alpha(Color.accent, 0.7)
    }
  }
}
