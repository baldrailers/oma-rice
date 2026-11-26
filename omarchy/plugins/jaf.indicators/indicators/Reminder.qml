import QtQuick
import qs.Commons
import Quickshell
import Quickshell.Io
import qs.Ui

BarIndicator {
  id: root

  // Full bar-icon size, matching the other islands; stock BarIndicator
  // draws these smaller (caption font in a status slot).
  fontSize: Style.bar.iconFont
  fixedWidth: vertical ? -1 : Style.bar.iconSlot
  fixedHeight: vertical ? Style.bar.iconSlot : -1

  property int reminderCount: 0
  property string tooltip: ""

  active: reminderCount > 0
  activeText: "󰃰"
  inactiveText: "󰃰"
  activeTooltipText: tooltip
  inactiveTooltipText: tooltip

  function refresh() {
    if (!jsonProc.running) jsonProc.running = true
  }

  function openReminderFlow() {
    Quickshell.execDetached(["omarchy-reminder", "-i"])
  }

  function update(raw) {
    var data = extractData(raw)
    reminderCount = Number(data.count || 0)
    tooltip = String(data.tooltip || "")
  }

  Component.onCompleted: refresh()

  Connections {
    target: root.indicatorHost
    ignoreUnknownSignals: true
    function onRefreshRequested() { root.refresh() }
  }

  Process {
    id: jsonProc
    command: ["omarchy-reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.update(text)
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        root.reminderCount = 0
        root.tooltip = ""
      }
    }
  }

  // Right click: the stock quick action. Left click: the jaf.indicators panel.
  function quickAction() {
    if (root.reminderCount > 0) Quickshell.execDetached(["omarchy-reminder", "show"])
    else root.openReminderFlow()
  }
  onPressed: function(button) {
    if (button === Qt.RightButton) root.quickAction()
    else if (indicatorHost) indicatorHost.toggle()
  }
}
