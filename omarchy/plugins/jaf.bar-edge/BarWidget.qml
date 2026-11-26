import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// Moves the bar between screen edges (bin/jaf-bar-position), so it can be
// done with the mouse as well as SUPER + CTRL + ALT + SPACE or the palette.
// The arrow points at the edge the bar is on now.
//   left click    next edge (top, right, bottom, left)
//   right click   side rail <-> top bar
//   middle click  back to top
//   wheel         next / previous edge
BarWidget {
  id: root
  moduleName: "jaf.bar-edge"

  readonly property string edge: root.bar ? String(root.bar.position || "top") : "top"
  readonly property var glyphs: ({ top: "", right: "", bottom: "", left: "" })
  readonly property var names: ({ top: "top", right: "right", bottom: "bottom", left: "left (rail)" })

  function move(arg) {
    if (root.bar) root.bar.run("jaf-bar-position " + arg)
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyphs[root.edge] || ""
    tooltipText: "Bar: " + (root.names[root.edge] || root.edge)
                 + "\nClick: next edge · Right-click: rail / top · Scroll: cycle"
    onPressed: function(b) {
      if (b === Qt.RightButton) root.move("rail")
      else if (b === Qt.MiddleButton) root.move("top")
      else root.move("next")
    }
    onWheelMoved: function(delta) {
      if (delta !== 0) root.move(delta < 0 ? "next" : "prev")
    }
  }
}
