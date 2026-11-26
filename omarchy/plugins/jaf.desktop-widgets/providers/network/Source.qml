// Network throughput from /proc/net/dev every 2 s, for the interface with
// the default route (or the one set in the widget's settings). Keeps the last
// 60 samples (two minutes) of each direction for the graph.
import QtQuick
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property string wanted: /^[A-Za-z0-9_.:-]{1,15}$/.test(String(settings.interface || "")) ? String(settings.interface) : ""

  property string iface: ""
  property real down: 0          // bytes per second
  property real up: 0
  property real rxTotal: 0       // bytes since the interface came up
  property real txTotal: 0
  property var downHistory: []
  property var upHistory: []
  property var last: null

  // A different interface setting means a different sampler.
  onWantedChanged: { sampler.running = false; last = null; sampler.running = true }

  Process {
    id: sampler
    running: true
    command: ["sh", "-c",
      'while :; do ' +
      '  i=$1; [ -n "$i" ] || i=$(ip route show default 2>/dev/null | awk \'{ for (n = 1; n < NF; n++) if ($n == "dev") { print $(n + 1); exit } }\'); ' +
      '  awk -v i="$i" -F "[: ]+" \'{ sub(/^ +/, "") } $1 == i { print "NET", $1, $2, $10 }\' /proc/net/dev; ' +
      '  [ -n "$i" ] || echo NONE; ' +
      '  sleep 2; ' +
      'done', "sh", src.wanted]
    stdout: SplitParser {
      onRead: function (line) {
        var f = String(line).split(" ")
        if (f[0] === "NONE") { src.iface = ""; src.down = 0; src.up = 0; src.last = null; return }
        if (f[0] !== "NET" || f.length < 4) return
        var now = Date.now(), rx = Number(f[2]), tx = Number(f[3])
        if (src.last && src.last.iface === f[1] && now > src.last.t) {
          var dt = (now - src.last.t) / 1000
          src.down = Math.max(0, (rx - src.last.rx) / dt)
          src.up = Math.max(0, (tx - src.last.tx) / dt)
          src.downHistory = src.downHistory.concat([src.down]).slice(-60)
          src.upHistory = src.upHistory.concat([src.up]).slice(-60)
        } else if (!src.last || src.last.iface !== f[1]) {
          src.downHistory = []
          src.upHistory = []
        }
        src.iface = f[1]
        src.rxTotal = rx
        src.txTotal = tx
        src.last = { iface: f[1], rx: rx, tx: tx, t: now }
      }
    }
  }
}
