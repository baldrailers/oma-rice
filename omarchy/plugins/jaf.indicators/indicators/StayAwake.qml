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


  // State and switching come from the jaf.indicators host (public commands);
  // the service objects aren't available to a clone under jaf.bar.
  active: indicatorHost ? indicatorHost.awakeOn : false
  activeText: "󰛐"
  inactiveText: "󰛐"
  activeTooltipText: "Allow Idle Lock & Screensaver"
  inactiveTooltipText: "Stay Awake"


  // Right click: the stock quick action. Left click: the jaf.indicators panel.
  function quickAction() { if (indicatorHost) indicatorHost.toggleAwake() }
  onPressed: function(button) {
    if (button === Qt.RightButton) root.quickAction()
    else if (indicatorHost) indicatorHost.toggle()
  }
}
