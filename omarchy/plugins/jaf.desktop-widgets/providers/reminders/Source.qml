// Reminders from `omarchy reminder show --json` (systemd user timers), read
// every 15 s; `nowMs` ticks every 5 s while any are set, for the countdowns.
// cancel() stops one reminder's timer; add() opens Omarchy's reminder prompt.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  // [{ timer, label, at (unix seconds) }], soonest first
  property var reminders: []
  property real nowMs: Date.now()

  Process {
    id: read
    command: ["omarchy", "reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var list = []
        try {
          (JSON.parse(text).reminders || []).slice(0, 50).forEach(function (r) {
            if (!/^omarchy-reminder-[A-Za-z0-9_.@-]+\.timer$/.test(String(r.timer || ""))) return
            list.push({ timer: String(r.timer), label: String(r.label || "").slice(0, 80), at: Number(r.at) || 0 })
          })
        } catch (e) {}
        list.sort(function (a, b) { return a.at - b.at })
        src.reminders = list
        src.nowMs = Date.now()
      }
    }
  }

  function refresh() { if (!read.running) read.running = true }

  Timer {
    interval: 15000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: src.refresh()
  }

  Timer {
    interval: 5000
    repeat: true
    running: src.reminders.length > 0
    onTriggered: {
      src.nowMs = Date.now()
      // One just went off: drop it now rather than at the next read.
      if (src.reminders.some(function (r) { return r.at * 1000 <= src.nowMs })) src.refresh()
    }
  }

  function cancel(timer) {
    if (!/^omarchy-reminder-[A-Za-z0-9_.@-]+\.timer$/.test(String(timer))) return
    Quickshell.execDetached(["sh", "-c", "systemctl --user stop \"$1\"; omarchy-shell -q omarchy.indicators refresh >/dev/null 2>&1", "sh", timer])
    reminders = reminders.filter(function (r) { return r.timer !== timer })
    refreshSoon.restart()
  }

  function add() {
    Quickshell.execDetached(["omarchy", "reminder", "-i"])
    refreshSoon.interval = 20000
    refreshSoon.restart()
  }

  Timer {
    id: refreshSoon
    interval: 1500
    onTriggered: { src.refresh(); interval = 1500 }
  }
}
