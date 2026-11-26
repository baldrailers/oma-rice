// The bar clock's world clock, for the desktop one: the "worldClock" list on
// the jaf.clock (or omarchy.clock) bar entry in shell.json, watched, so a city
// added in the bar's drop-down shows here too. UTC offsets come from tzdata
// (`TZ=<zone> date +%z`), read when the list changes and every 15 minutes, so
// daylight-saving changes need nothing more.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  // [{ zone, label, name, offset (minutes east of UTC, or NaN) }]
  property var zones: []
  property var cities: []

  function findClock(node) {
    if (!node || typeof node !== "object") return null
    if (!Array.isArray(node) && (node.id === "jaf.clock" || node.id === "omarchy.clock") && Array.isArray(node.worldClock)) return node
    for (var k in node) {
      var hit = findClock(node[k])
      if (hit) return hit
    }
    return null
  }

  FileView {
    id: shellJson
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var list = []
      try {
        var clock = src.findClock(JSON.parse(text()))
        ;(clock ? clock.worldClock : []).slice(0, 12).forEach(function (c) {
          var zone = String(c && c.zone || "")
          if (!/^[A-Za-z0-9_+\-]+(\/[A-Za-z0-9_+\-]+)*$/.test(zone)) return
          list.push({ zone: zone, label: String(c.label || zone.split("/").pop()).slice(0, 8), name: String(c.name || "").slice(0, 60) })
        })
      } catch (e) {}
      src.cities = list
      src.readOffsets()
    }
  }

  function readOffsets() {
    if (cities.length === 0) { zones = []; return }
    offsets.command = ["sh", "-c", 'for z in "$@"; do printf "%s %s\\n" "$z" "$(TZ="$z" date +%z)"; done', "sh"].concat(cities.map(function (c) { return c.zone }))
    offsets.running = true
  }

  Process {
    id: offsets
    stdout: StdioCollector {
      onStreamFinished: {
        var byZone = ({})
        String(text).split("\n").forEach(function (line) {
          var m = /^(\S+) ([+-])(\d\d)(\d\d)$/.exec(line.trim())
          if (m) byZone[m[1]] = (m[2] === "-" ? -1 : 1) * (Number(m[3]) * 60 + Number(m[4]))
        })
        src.zones = src.cities.map(function (c) {
          return { zone: c.zone, label: c.label, name: c.name, offset: byZone[c.zone] !== undefined ? byZone[c.zone] : NaN }
        })
      }
    }
  }

  Timer {
    interval: 15 * 60 * 1000
    repeat: true
    running: true
    onTriggered: src.readOffsets()
  }
}
