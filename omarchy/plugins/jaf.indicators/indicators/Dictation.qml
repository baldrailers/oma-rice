import QtQuick
import qs.Commons
import Quickshell.Io
import qs.Ui

BarIndicator {
  id: root

  // Full bar-icon size, matching the other islands; stock BarIndicator
  // draws these smaller (caption font in a status slot).
  fontSize: Style.bar.iconFont
  fixedWidth: vertical ? -1 : Style.bar.iconSlot
  fixedHeight: vertical ? Style.bar.iconSlot : -1

  property string state: "idle"
  property string icon: ""

  active: state === "recording"
  activeText: icon
  inactiveText: "󰗋"
  activeTooltipText: state
  inactiveTooltipText: "Dictate"

  function update(raw) {
    var data = extractData(raw)

    state = String(data.alt || data.class || "idle")
    if (state === "recording") icon = "󰗋"
    else if (state === "transcribing") icon = "󰔟"
    else icon = ""
  }

  Process {
    command: ["bash", "-c", "omarchy-voxtype-status"]
    running: true
    stdout: SplitParser {
      onRead: function(data) { root.update(data) }
    }
  }

  // Right click: the stock quick action. Left click: the jaf.indicators panel.
  function quickAction() {
    if (!root.bar) return
    root.bar.run("omarchy-voxtype-config")
  }
  onPressed: function(button) {
    if (button === Qt.RightButton) root.quickAction()
    else if (indicatorHost) indicatorHost.toggle()
  }
}
