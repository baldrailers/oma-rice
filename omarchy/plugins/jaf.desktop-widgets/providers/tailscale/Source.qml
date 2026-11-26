// The tailnet from `tailscale status --json`, every 30 s: each peer's name,
// OS, online state and last-seen time, plus this machine. `state` is
// Tailscale's BackendState ("Running", "Stopped", "NeedsLogin"...), or ""
// when the CLI isn't there.
import QtQuick
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  // [{ name, os, online, lastSeen (ms, 0 unknown), self }], online first, then by name
  property var machines: []
  property string state: ""
  property bool loaded: false

  function entry(p, self) {
    var seen = Date.parse(String(p.LastSeen || ""))
    return {
      name: String(p.HostName || String(p.DNSName || "").split(".")[0] || "?").slice(0, 40),
      os: String(p.OS || "").slice(0, 16),
      online: self ? true : !!p.Online,
      lastSeen: isFinite(seen) && seen > 86400000 ? seen : 0,
      self: !!self
    }
  }

  Process {
    id: status
    command: ["sh", "-c", "command -v tailscale >/dev/null || { echo '{}'; exit 0; }; tailscale status --json 2>/dev/null || echo '{}'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var list = []
        var st = ""
        try {
          if (String(text).length > 2000000) throw "too large"
          var data = JSON.parse(text)
          st = String(data.BackendState || "")
          if (data.Self) list.push(src.entry(data.Self, true))
          var peers = data.Peer || {}
          Object.keys(peers).slice(0, 500).forEach(function (k) { list.push(src.entry(peers[k], false)) })
        } catch (e) {}
        list.sort(function (a, b) { return (b.online - a.online) || a.name.localeCompare(b.name) })
        src.machines = list
        src.state = st
        src.loaded = true
      }
    }
  }

  Timer {
    interval: 30000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!status.running) status.running = true
  }
}
