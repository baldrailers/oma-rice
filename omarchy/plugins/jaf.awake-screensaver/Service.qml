import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Stay Awake still shows the screensaver.
//
// Omarchy's idle service (omarchy.idle) skips its whole idle cycle while Stay
// Awake is on, so neither the screensaver nor the lock nor display sleep
// happen. This one takes over just the screensaver part in that state: after
// idle.screensaver seconds (shell.json) it launches the screensaver, and the
// screen never locks or turns off. With Stay Awake off it does nothing and the
// stock service runs as usual.
Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/indicators"
  property bool stayAwake: false
  // Plugins aren't handed shell.shellConfig, so idle.screensaver comes from
  // shell.json directly. Same default as the stock service.
  property int screensaverSeconds: 150

  function applyConfig(text) {
    try {
      var n = Number(JSON.parse(text).idle.screensaver)
      root.screensaverSeconds = n >= 0 ? Math.round(n) : 150
    } catch (e) {
      root.screensaverSeconds = 150
    }
  }

  IdleMonitor {
    id: idleMonitor
    enabled: root.stayAwake && root.screensaverSeconds > 0
    timeout: Math.max(1, root.screensaverSeconds)
    // Video players and the like that inhibit idle keep the screensaver away.
    respectInhibitors: true
    onIsIdleChanged: if (isIdle && !launcher.running) launcher.running = true
  }

  Process {
    id: launcher
    command: ["bash", "-lc", "[[ $(omarchy-shell lock isLocked 2>/dev/null) == \"true\" ]] || omarchy-launch-screensaver"]
  }

  // The stock service keeps Stay Awake as a marker file; follow it the same way.
  Process {
    id: probe
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/indicators/stay-awake ]] && echo yes || echo no"]
    stdout: SplitParser {
      onRead: function(line) { root.stayAwake = String(line).trim() === "yes" }
    }
  }

  FileView {
    path: root.stateDir
    watchChanges: true
    printErrors: false
    onFileChanged: if (!probe.running) probe.running = true
  }

  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.applyConfig(text())
    onFileChanged: reload()
  }

  Component.onCompleted: probe.running = true

  // omarchy-shell ipc call awakeScreensaver status
  IpcHandler {
    target: "awakeScreensaver"

    function status(): string {
      return JSON.stringify({
        stayAwake: root.stayAwake,
        screensaver: root.screensaverSeconds,
        monitoring: idleMonitor.enabled,
        idle: idleMonitor.isIdle
      })
    }
  }
}
