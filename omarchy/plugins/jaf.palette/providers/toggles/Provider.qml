import Quickshell
import Quickshell.Io
import QtQuick

// Quick toggles with their live state. Enter flips one and closes the palette,
// like any other action; "toggles" lists them all.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  property var states: ({})

  readonly property var defs: [
    { id: "wifi", label: "Wi-Fi", icon: "", keywords: "wifi wireless network internet", on: "nmcli radio wifi on", off: "nmcli radio wifi off" },
    { id: "bluetooth", label: "Bluetooth", icon: "", keywords: "bluetooth bt", on: "bluetoothctl power on", off: "bluetoothctl power off" },
    { id: "nightlight", label: "Night light", icon: "", keywords: "night light nightlight blue filter warm hyprsunset", flip: "omarchy toggle nightlight" },
    { id: "dnd", label: "Do not disturb", icon: "", keywords: "dnd do not disturb notifications silence quiet", flip: "omarchy-shell notifications toggleDnd" },
    { id: "awake", label: "Stay awake", icon: "", keywords: "stay awake caffeine idle inhibit sleep lock", flip: "omarchy toggle idle toggle" },
    { id: "speaker", label: "Sound", icon: "", keywords: "sound speaker audio mute volume output", flip: "omarchy-audio-output-volume mute-toggle", offWord: "Muted" },
    { id: "mic", label: "Microphone", icon: "", keywords: "microphone mic mute input", flip: "omarchy-audio-input-mute", offWord: "Muted" },
    { id: "pointer-TOUCHPAD", label: "Touchpad", icon: "", keywords: "touchpad trackpad pointer mouse", flip: "jaf-pointer-toggle touchpad toggle" },
    { id: "pointer-TRACKPOINT", label: "TrackPoint", icon: "", keywords: "trackpoint nub stick pointer mouse", flip: "jaf-pointer-toggle trackpoint toggle" },
    { id: "pointer-BUTTONS", label: "TrackPoint buttons", icon: "", keywords: "trackpoint buttons mouse click", flip: "jaf-pointer-toggle buttons toggle" },
    { id: "crt", label: "CRT effect", icon: "", keywords: "crt shader scanlines phosphor retro", bind: "Toggle CRT effect", theme: "phosphor" },
    { id: "translucent", label: "Translucent unfocused windows", icon: "", keywords: "transparency opacity opaque unfocused windows translucent", bind: "Toggle unfocused window transparency" },
    { id: "autohide", label: "Bar auto-hide", icon: "", keywords: "bar autohide auto hide top bar panel", bind: "Toggle bar auto-hide" },
    { id: "rail", label: "Bar as side rail", icon: "", keywords: "bar rail side left vertical sidebar position edge top panel move", flip: "jaf-bar-position rail" }
  ]

  function refresh() {
    if (!stateProc.running) stateProc.running = true
  }

  function load(raw) {
    var onWords = { enabled: 1, yes: 1, "true": 1, on: 1, live: 1 }
    var next = ({})
    String(raw || "").split("\n").forEach(function(line) {
      var m = /^(\S+)\s+(.*)$/.exec(line.trim())
      if (!m) return
      next[m[1]] = m[1] === "theme" ? m[2] : (m[2] === "none" || m[2] === "" ? "none" : (onWords[m[2].toLowerCase()] ? "on" : "off"))
    })
    provider.states = next
    provider.rebuild()
  }

  function rebuild() {
    var out = []
    for (var i = 0; i < provider.defs.length; i++) {
      var t = provider.defs[i]
      var state = provider.states[t.id]
      if (state === "none") continue
      if (t.theme && provider.states.theme !== t.theme) continue
      var on = state === "on"
      var word = state === undefined ? "" : (on ? "On" : (t.offWord || "Off"))
      out.push({
        key: "toggle:" + t.id,
        label: t.label,
        detail: word ? word + "  ·  Enter " + (on ? (t.offWord ? "mutes it" : "turns it off") : (t.offWord ? "unmutes it" : "turns it on")) : "Checking…",
        keywords: t.keywords + " toggle switch turn",
        icon: t.icon,
        tag: word,
        def: t,
        on: on
      })
    }
    provider.rows = out
    provider.palette.update()
  }

  function flip(row) {
    var t = row.def
    if (t.bind) provider.palette.runBind(t.bind, 150)
    else provider.palette.run(t.flip || (row.on ? t.off : t.on))
    // Show the new state at once, then read the real one back.
    var next = ({})
    for (var k in provider.states) next[k] = provider.states[k]
    next[t.id] = row.on ? "off" : "on"
    provider.states = next
    provider.rebuild()
    settle.restart()
  }

  function opened() { refresh() }

  function query(q, ctx) {
    if (ctx.mode === "all" && /^(toggles?|switch(es)?|quick ?settings?)$/i.test(q)) return { rows: provider.rows, exclusive: true }
    return null
  }

  function actions(row) {
    return [{ label: row.on ? "Turn off" : "Turn on", icon: row.def.icon, run: function() { provider.flip(row) } }]
  }

  Component.onCompleted: refresh()

  Timer { id: settle; interval: 600; onTriggered: provider.refresh() }

  Process {
    id: stateProc
    command: ["bash", "-c",
      "st=${XDG_STATE_HOME:-$HOME/.local/state}; " +
      "echo \"wifi $(nmcli radio wifi 2>/dev/null)\"; " +
      "echo \"bluetooth $(bluetoothctl show 2>/dev/null | awk '/Powered:/ { print $2; exit }')\"; " +
      "echo \"nightlight $(omarchy toggle nightlight --status 2>/dev/null | jq -r .enabled)\"; " +
      "echo \"dnd $(omarchy-shell notifications isDnd 2>/dev/null)\"; " +
      "echo \"awake $(omarchy toggle idle status 2>/dev/null | jq -r .enabled)\"; " +
      "echo \"speaker $(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -q MUTED && echo off || echo on)\"; " +
      "echo \"mic $(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q MUTED && echo off || echo on)\"; " +
      "command -v jaf-pointer-toggle >/dev/null && jaf-pointer-toggle status | sed 's/^/pointer-/'; " +
      "echo \"theme $(cat \"$st/omarchy/current/theme.name\" 2>/dev/null)\"; " +
      "echo \"crt $([ -e \"$st/jaf/crt-off\" ] && echo off || echo on)\"; " +
      "echo \"translucent $([ -e \"$st/omarchy-config/inactive-translucent\" ] && echo on || echo off)\"; " +
      "echo \"autohide $(jq -r '.bar.autoHide // false' \"$HOME/.config/omarchy/shell.json\" 2>/dev/null)\"; " +
      "echo \"rail $([ \"$(jq -r .bar.position \"$HOME/.config/omarchy/shell.json\" 2>/dev/null)\" = left ] && echo on || echo off)\""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
