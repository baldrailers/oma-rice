import QtQuick
import qs.Commons
import qs.Ui

BarIndicator {
  id: root

  // Full bar-icon size, matching the other islands; stock BarIndicator
  // draws these smaller (caption font in a status slot).
  fontSize: Style.bar.iconFont
  fixedWidth: vertical ? -1 : Style.bar.iconSlot
  fixedHeight: vertical ? Style.bar.iconSlot : -1

  // Not a stock indicator: the island's one permanent icon. Always "active",
  // so it sits in the active block; the other indicators only show up beside
  // it while they're on (recording, DND, night light, ...).
  active: true
  activeText: "󰒓"
  activeTooltipText: "Quick settings"

  onPressed: function(button) { if (indicatorHost) indicatorHost.toggle() }
}
