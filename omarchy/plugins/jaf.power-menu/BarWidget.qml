import QtQuick
import qs.Ui

// A power button for the bar. omarchy.power is a battery widget and hides
// itself when there is no battery, so a desktop is left with no bar entry to
// lock, suspend, restart or shut down. This opens the same System menu as
// SUPER + ESCAPE; right-click locks straight away.
BarWidget {
  id: root
  moduleName: "jaf.power-menu"

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{f0425}"  // nf-md-power
    tooltipText: "Power — right-click to lock"
    horizontalMargin: 7.5
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("omarchy-system-lock")
      else root.bar.run("omarchy-menu toggle system")
    }
  }
}
