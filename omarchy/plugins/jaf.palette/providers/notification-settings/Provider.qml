import Quickshell
import Quickshell.Io
import QtQuick

// Where notification popups appear (jaf.notifications): which monitor and
// which corner, picked from a list. Each change shows a test popup. Timeouts
// and the offset live in the settings file, which the third row opens.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property string file: provider.palette ? provider.palette.home + "/.config/omarchy/extensions/jaf-notifications.json" : ""
  property string monitor: "all"
  property string position: "top-right"
  property var monitors: []   // [{ name, description }]
  property var rows: []

  readonly property var positions: [
    { value: "top-right", label: "Top right" }, { value: "top-center", label: "Top center" },
    { value: "top-left", label: "Top left" }, { value: "bottom-right", label: "Bottom right" },
    { value: "bottom-center", label: "Bottom center" }, { value: "bottom-left", label: "Bottom left" }
  ]

  function refresh() {
    if (!stateProc.running) stateProc.running = true
  }

  function load(raw) {
    var mons = []
    String(raw || "").split("\n").forEach(function(line) {
      var f = line.split("\t")
      if (f[0] === "MONITOR") provider.monitor = f[1] || "all"
      else if (f[0] === "POSITION") provider.position = f[1] || "top-right"
      else if (f[0] === "OUTPUT") mons.push({ name: f[1], description: f[2] || f[1] })
    })
    provider.monitors = mons
    provider.rebuild()
  }

  // A monitor's description without the maker's name, e.g. "DELL P2418D".
  function shortName(description) {
    return String(description || "").replace(/^(Dell Inc\.|Lenovo Group Limited|Invalid Vendor Codename -)\s*/, "").replace(/\s+\S*\d\S*$/, "") || description
  }

  function monitorLabel(value) {
    if (value === "all") return "Every monitor"
    if (value === "focused") return "The focused monitor"
    for (var i = 0; i < provider.monitors.length; i++) {
      var m = provider.monitors[i]
      if (m.name === value || m.description.toLowerCase().indexOf(value.toLowerCase()) >= 0)
        return provider.shortName(m.description) + " (" + m.name + ")"
    }
    return value + " (not connected: the focused monitor)"
  }

  function positionLabel(value) {
    var p = provider.positions.filter(function(x) { return x.value === value })[0]
    return p ? p.label : value
  }

  function rebuild() {
    var kw = "notifications notification popup toast "
    provider.rows = [
      { key: "notif:monitor", kind: "monitor", label: "Notifications show on: " + provider.monitorLabel(provider.monitor),
        detail: "Enter picks the monitor", keywords: kw + "monitor screen display where", icon: "", tag: "Notifications" },
      { key: "notif:position", kind: "position", label: "Notifications position: " + provider.positionLabel(provider.position),
        detail: "Enter picks the corner", keywords: kw + "position corner where place", icon: "", tag: "Notifications" },
      { key: "notif:file", kind: "file", label: "Notification settings file",
        detail: "Timeouts, offset, and the above", keywords: kw + "settings timeout duration config offset", icon: "", tag: "Notifications" }
    ]
    provider.palette.update()
  }

  function opened() { refresh() }

  function query(q, ctx) {
    if (ctx.mode === "all" && /^notif(ication)?s?(\s+settings?)?$/i.test(q)) return { exclusive: true, rows: provider.rows }
    return null
  }

  // jaf-notifications-set rewrites the key's line (keeping the file's
  // comments), then shows a popup where the next ones will land.
  function set(key, value) {
    provider.palette.dismiss()
    provider.palette.runArgv(["jaf-notifications-set", key, value, "--test"])
  }

  function actions(row) {
    var pal = provider.palette
    if (row.kind === "file") return [{ label: "Edit settings file", icon: "", run: function() { pal.edit(provider.file) } }]
    if (row.kind === "monitor") return [{ label: "Pick a monitor…", icon: "", keep: true, run: function() {
      var choices = [
        { label: "Every monitor", value: "all", detail: "A popup on each screen" },
        { label: "The focused monitor", value: "focused", detail: "Follows you" }
      ].concat(provider.monitors.map(function(m) {
        return { label: provider.shortName(m.description), value: m.description, detail: m.name + "  ·  stays with this monitor on any port" }
      }))
      pal.input("Show notifications on", "", { choices: choices, hint: "No monitor matches" }, function(v) {
        if (v) provider.set("monitor", v)
      })
    } }]
    return [{ label: "Pick a corner…", icon: "", keep: true, run: function() {
      pal.input("Show notifications at", "", { choices: provider.positions.map(function(p) {
        return { label: p.label, value: p.value, detail: p.value === provider.position ? "Current" : "" }
      }), hint: "No position matches" }, function(v) {
        if (v) provider.set("position", v)
      })
    } }]
  }

  Component.onCompleted: refresh()

  Process {
    id: stateProc
    command: ["bash", "-c",
      "f=\"$HOME/.config/omarchy/extensions/jaf-notifications.json\"; " +
      "c=$(sed '/^[[:space:]]*\\/\\//d' \"$f\" 2>/dev/null | sed -z 's/,\\([[:space:]]*[]}]\\)/\\1/g'); " +
      "printf 'MONITOR\\t%s\\n' \"$(jq -r '.monitor // \"all\"' <<<\"$c\" 2>/dev/null)\"; " +
      "printf 'POSITION\\t%s\\n' \"$(jq -r '.position // \"top-right\"' <<<\"$c\" 2>/dev/null)\"; " +
      "hyprctl monitors -j | jq -r '.[] | select(.name != \"FALLBACK\" and .name != \"SPARE\") | \"OUTPUT\\t\\(.name)\\t\\(.description)\"'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
