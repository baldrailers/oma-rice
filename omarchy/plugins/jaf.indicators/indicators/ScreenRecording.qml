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

  property bool recording: false

  active: recording
  activeText: "󰑋"
  inactiveText: "󰑋"
  activeTooltipText: "Stop recording"
  inactiveTooltipText: "Screen Recording"

  function refresh() {
    if (!root.bar || statusProc.running) return
    statusProc.command = ["pgrep", "--quiet", "-f", "^gpu-screen-recorder"]
    statusProc.running = true
  }

  onBarChanged: refresh()
  Component.onCompleted: refresh()

  Connections {
    target: root.indicatorHost
    ignoreUnknownSignals: true
    function onRefreshRequested() { root.refresh() }
  }

  Process {
    id: statusProc
    onExited: function(exitCode) {
      root.recording = exitCode === 0
    }
  }

  // While recording, any click stops it straight away (no need to open the
  // panel). Otherwise: right click opens the screenrecord menu, left click
  // the jaf.indicators panel.
  function quickAction() {
    if (root.bar) {
      root.bar.run(root.recording ? "omarchy-capture-screenrecording --stop-recording" : "omarchy-menu toggle trigger.capture.screenrecord")
    }
  }
  onPressed: function(button) {
    if (root.recording) {
      root.quickAction()
      root.recording = false
      stopRefresh.restart()
    } else if (button === Qt.RightButton) root.quickAction()
    else if (indicatorHost) indicatorHost.toggle()
  }

  // Re-check after the recorder has had time to exit, in case the stop failed.
  Timer {
    id: stopRefresh
    interval: 1500
    onTriggered: root.refresh()
  }
}
