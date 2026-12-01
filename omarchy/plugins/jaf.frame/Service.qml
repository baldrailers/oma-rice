import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons as Commons

// A thin frame round each screen, in the bar's colour, that the bar flows
// into: the desktop reads as one rounded display set in a bezel.
//
// Each side is its own layer-shell strip with an exclusive zone, so windows
// keep clear of it the way they keep clear of the bar. The side the bar sits
// on gets no strip while the bar is showing there (the bar is that side of
// the frame); when the bar is hidden (the bar-off toggle) or the screen has
// no bar, a strip stands in. The four inside corners are separate,
// click-through surfaces with no exclusive zone, which the compositor places
// just inside everyone else's zones -- in the corners of the free area,
// where the bar and strips meet.
//
// shell.json:  { "id": "jaf.frame", "width": 6 }  (optional "radius": N, and
// the drawer settings: "dashboard"/"session" false turns one off,
// "hoverDelay"/"closeDelay" ms, "hotCorner" px, "topSpan" 0.1-1 of the top
// edge, "edgeSpan" the same for the other edges, "dashboardWidth" px, and
// "zones" / "zoneCommands": what each edge and corner does, see below)
// The inside corners follow the theme's window rounding (Style.cornerRadius,
// which mirrors Hyprland's decoration:rounding), so square themes get a
// square frame; "radius" overrides that.
// and "fused": true in the bar block, so the bar paints its full background
// in the same colour instead of floating its islands on the wallpaper.
Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null

  // Service plugins get a scoped shell API without shellConfig, so read
  // shell.json directly: this entry's settings and the bar block.
  property var shellJson: ({})
  FileView {
    path: Quickshell.env("HOME") + "/.config/omarchy/shell.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.shellJson = JSON.parse(text()) || ({}) } catch (e) { /* keep the last good copy mid-write */ }
    }
  }
  readonly property var config: {
    var list = shellJson.plugins
    if (Array.isArray(list))
      for (var i = 0; i < list.length; i++)
        if (list[i] && list[i].id === "jaf.frame") return list[i]
    return ({})
  }
  readonly property var barConfig: shellJson.bar && typeof shellJson.bar === "object" ? shellJson.bar : ({})

  function num(v, fallback, lo, hi) {
    var n = Number(v)
    return isFinite(n) && n >= lo && n <= hi ? Math.round(n) : fallback
  }
  readonly property int edge: num(config.width, 6, 1, 40)
  // Drawer settings (jaf-rice edits these in this plugin's shell.json entry).
  readonly property bool dashboardOn: config.dashboard !== false
  readonly property bool sessionOn: config.session !== false
  readonly property int hoverDelay: num(config.hoverDelay, 160, 0, 2000)
  readonly property int closeDelay: num(config.closeDelay, 350, 0, 5000)
  readonly property int hotCorner: num(config.hotCorner, 14, 2, 80)
  readonly property real topSpan: { var n = Number(config.topSpan); return isFinite(n) && n >= 0.1 && n <= 1 ? n : 0.5 }
  readonly property real edgeSpan: { var n = Number(config.edgeSpan); return isFinite(n) && n >= 0.1 && n <= 1 ? n : 0.5 }

  // ---- hot edges and corners ----
  // "zones": { "<zone>": "<action>" } for the four edges and four corners
  // ("zenZones" overrides them on a zen screen, where the bar's edge peeks
  // the folded-away bar by default: "bar").
  // A zone left out keeps its default (the dashboard on the top edge, the
  // session drawer in the bottom-right corner); "none" switches one off.
  // Drawers open in their own place whichever zone calls them; the other
  // actions run once per visit. "command" runs zoneCommands.<zone>.
  // jaf-rice's "Edges & corners" section edits all of this.
  readonly property var zoneIds: ["top", "bottom", "left", "right", "top-left", "top-right", "bottom-left", "bottom-right"]
  readonly property var zoneDefaults: ({ "top": "dashboard", "bottom-right": "session" })
  readonly property var actionCommands: ({
    "palette": "omarchy-shell shell toggle jaf.palette '{}'",
    "quick-settings": "omarchy-shell jaf.indicators toggle",
    "power": "omarchy-shell omarchy.power toggle",
    "system-menu": "omarchy-menu toggle system",
    "apps": "omarchy-shell omarchy.dock apps",
    "widgets": "omarchy-shell jaf.widgets toggleShown",
    "lock": "omarchy-system-lock"
  })
  readonly property var zoneMap: config.zones && typeof config.zones === "object" ? config.zones : ({})
  // On a zen screen (see below) "zenZones" goes over "zones": by default the
  // bar's own edge peeks the folded-away bar ("bar").
  readonly property var zenZoneDefaults: { var d = {}; d[barPosition] = "bar"; return d }
  readonly property var zenZoneMap: config.zenZones && typeof config.zenZones === "object" ? config.zenZones : ({})
  readonly property var zoneCommands: config.zoneCommands && typeof config.zoneCommands === "object" ? config.zoneCommands : ({})
  function zoneAction(zone, screen) {
    var a = zoneMap[zone] !== undefined ? String(zoneMap[zone]) : (zoneDefaults[zone] || "")
    if (screen && zenActive(screen)) {
      // "auto" (or nothing set): the bar's edge peeks the bar, the rest as outside zen.
      if (zenZoneMap[zone] !== undefined && String(zenZoneMap[zone]) !== "auto") a = String(zenZoneMap[zone])
      else if (zenZoneDefaults[zone] !== undefined) a = zenZoneDefaults[zone]
    }
    if (a === "bar") return screen && zenActive(screen) ? a : ""
    // "bar-dashboard" peeks the bar first only where the bar is folded away.
    if (a === "bar-dashboard") return !dashboardOn ? "" : (screen && zenActive(screen) ? a : "dashboard")
    if (a === "dashboard") return dashboardOn ? a : ""
    if (a === "session") return sessionOn ? a : ""
    if (a === "command") return String(zoneCommands[zone] || "").trim() !== "" ? a : ""
    if (isDrawer(a) || a === "glance") return a
    return actionCommands[a] ? a : ""
  }
  readonly property var drawerNames: ["dashboard", "session", "overview", "notifications", "apps"]
  function isDrawer(action) { return drawerNames.indexOf(action) !== -1 }
  // Shell panels that hang off a bar button: on a zen screen the bar is
  // folded away, so it peeks first and the panel has something to hang from.
  readonly property var barPanels: ["quick-settings", "power"]
  function screenNamed(name) {
    var all = Quickshell.screens
    for (var i = 0; i < all.length; i++) if (all[i].name === name) return all[i]
    return null
  }
  function triggerZone(zone, screenName) {
    var a = zoneAction(zone, screenNamed(screenName))
    if (isDrawer(a)) { openDrawer(a, screenName, false, zone); return }
    if (a === "bar") { peekBar(screenName); return }
    if (a === "bar-dashboard") {
      // Bar first; still resting on the edge a beat later, it gives way to
      // the dashboard.
      peekBar(screenName)
      barThenDash.screenName = screenName
      barThenDash.zone = zone
      barThenDash.restart()
      return
    }
    if (a === "glance") { Quickshell.execDetached(["omarchy-shell", "jaf.widgets", "glance", screenName]); return }
    var cmd = a === "command" ? String(zoneCommands[zone]) : actionCommands[a]
    if (!cmd) return
    var scr = screenNamed(screenName)
    if (barPanels.indexOf(a) !== -1 && scr && zenActive(scr))
      cmd = "omarchy-shell omarchy.bar zenPeek " + screenName + "; sleep 0.15; " + cmd
    Quickshell.execDetached(["sh", "-c", cmd])
  }
  function peekBar(screenName) {
    Quickshell.execDetached(["omarchy-shell", "omarchy.bar", "zenPeek", String(screenName)])
  }
  Timer {
    id: barThenDash
    property string screenName: ""
    property string zone: ""
    interval: 700
    onTriggered: {
      if (root.sensorHover !== "dashboard") return
      Quickshell.execDetached(["omarchy-shell", "omarchy.bar", "zenPeek", ""])
      root.openDrawer("dashboard", screenName, false, zone)
    }
  }
  readonly property int dashboardWidth: num(config.dashboardWidth, 880, 400, 2400)
  // A border in the theme's accent round the free area, drawn where the frame
  // or zen is showing, which follows an open drawer out and round it so the
  // drawer reads as part of the screen ("outline": false turns it off).
  property var toastRects: ({})   // screen name -> {x, y, w, h} of the zen toast sheet
  property var notchRects: ({})   // screen name -> {x, y, w, h} of jaf.bar's zen notch
  readonly property bool outline: config.outline !== false
  readonly property int outlineWidth: num(config.outlineWidth, 4, 1, 12)
  // A soft glow round it, in the same accent: off unless "outlineGlow": true
  // (the extra strokes read as several borders).
  readonly property bool outlineGlow: config.outlineGlow === true
  readonly property int radius: config.radius === undefined ? Math.max(0, Commons.Style.cornerRadius) : num(config.radius, 10, 0, 60)
  // The bar's own background rule (see jaf.bar): glassy makes the frame as
  // see-through as the bar, and Hyprland blurs behind both (looknfeel.lua's
  // layer rules follow the bar-glassy toggle).
  readonly property string barLook: barConfig.background || (barConfig.transparent === true ? "none" : "opaque")
  readonly property real glassOpacity: { var n = Number(barConfig.glassOpacity); return isFinite(n) && n >= 0.05 && n <= 1 ? n : 0.35 }
  // At full strength: themes with floating islands make the bar's own
  // background see-through, and the frame, its drawers and sheets need a body.
  readonly property color solid: Qt.rgba(Commons.Color.bar.background.r, Commons.Color.bar.background.g, Commons.Color.bar.background.b, 1)
  readonly property color color: barLook === "glassy"
    ? Qt.rgba(solid.r, solid.g, solid.b, Math.min(solid.a, glassOpacity))
    : solid

  // Whether the frame is up: the bar block's "fused" -- true (always),
  // "rail" (only while the bar is a side rail; the default) or false -- the
  // same rule jaf.bar uses, so the frame and the bar's join come and go
  // together. A transparent ("none") bar has nothing to join, so no frame.
  readonly property var fusedSetting: barConfig.fused === undefined ? "rail" : barConfig.fused
  readonly property bool frameOn: barLook !== "none" && (fusedSetting === true || fusedSetting === "always"
    || (fusedSetting === "rail" && (barPosition === "left" || barPosition === "right")))

  readonly property string barPosition: {
    var p = String(barConfig.position || "top")
    return ["top", "bottom", "left", "right"].indexOf(p) !== -1 ? p : "top"
  }
  readonly property var barMonitors: Array.isArray(barConfig.monitors) ? barConfig.monitors : []
  property bool barHidden: false

  // Same matching as jaf.bar: a bar monitor entry is a connector name or any
  // part of the make/model/serial/description. No match on any screen means
  // the bar falls back to every screen.
  function screenText(screen) {
    var parts = [screen.name, screen.manufacturer, screen.model, screen.serialNumber]
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++)
      if (monitors[i].name === screen.name)
        parts.push(monitors[i].description || (monitors[i].lastIpcObject || {}).description)
    return parts.filter(function(p) { return !!p }).join(" ").toLowerCase()
  }
  function wanted(screen) {
    var text = screenText(screen)
    for (var i = 0; i < barMonitors.length; i++) {
      var want = String(barMonitors[i]).toLowerCase()
      if (want !== "" && (screen.name.toLowerCase() === want || text.indexOf(want) !== -1)) return true
    }
    return false
  }
  readonly property var barScreenNames: {
    var _ = Hyprland.monitors.values.length
    var screens = Quickshell.screens
    var picked = []
    if (barMonitors.length)
      for (var i = 0; i < screens.length; i++)
        if (wanted(screens[i])) picked.push(screens[i].name)
    if (!picked.length)
      for (var j = 0; j < screens.length; j++) picked.push(screens[j].name)
    return picked
  }
  function barShownOn(screen) {
    return !barHidden && barScreenNames.indexOf(screen.name) !== -1 && !zenActive(screen)
  }

  // ---- zen (hypr/zen.lua) ----
  // A zen workspace that has an app takes the whole screen: no frame strips or
  // corners, and the bar folded away (jaf.bar reads the same file), so every
  // edge is free for a zone. With no app it's a home screen and nothing hides.
  property var zenWorkspaces: []   // switched on (zen.lua's "workspaces")
  property var zenOff: []          // switched off while zen is everywhere
  property bool zenAll: false      // rice.json zen.all, copied by zen.lua
  property var zenAuto: []         // zen because a listed app (zen.apps) is on it
  // Same rule as hypr/zen.lua's is_zen: never special workspaces or the spare.
  function zenName(name) {
    name = String(name)
    if (name === "" || name.indexOf("special") === 0 || name === "spare" || name === "name:spare") return false
    if (zenOff.indexOf(name) !== -1) return false
    return zenAll || zenWorkspaces.indexOf(name) !== -1 || zenAuto.indexOf(name) !== -1
  }
  // The Hyprland monitor for a screen, by connector name. Not monitorFor(): it
  // can resolve to null for a screen that just appeared (laptop <-> Dell, a
  // resume) and the binding never asks again; this one re-runs whenever the
  // monitor list or a monitor's active workspace changes.
  function zenMonitorOf(screen) {
    var name = screen && screen.name ? String(screen.name) : ""
    var list = Hyprland.monitors.values
    for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i]
    return null
  }
  // The state file is replaced on every save; if its watch ever goes quiet,
  // a workspace switch reads it again anyway.
  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "workspacev2" || event.name === "focusedmonv2" || event.name === "monitoraddedv2") zenFile.reload()
    }
  }
  FileView {
    id: zenFile
    path: Quickshell.env("HOME") + "/.local/state/jaf/zen.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try {
        var z = JSON.parse(text()) || {}
        root.zenWorkspaces = Array.isArray(z.workspaces) ? z.workspaces.map(String) : []
        root.zenOff = Array.isArray(z.off) ? z.off.map(String) : []
        root.zenAll = z.all === true
        root.zenAuto = Array.isArray(z.auto) ? z.auto.map(String) : []
      } catch (e) { /* mid-write: keep the last good list */ }
    }
    onLoadFailed: { root.zenWorkspaces = []; root.zenOff = []; root.zenAll = false; root.zenAuto = [] }
  }
  function zenActive(screen) {
    var mon = zenMonitorOf(screen)
    var ws = mon ? mon.activeWorkspace : null
    return !!ws && zenName(ws.name) && ws.toplevels.values.length > 0
  }

  // ---- drawers (Drawers.qml) ----
  // One drawer open at a time, on one screen. Pinned = opened from a key or
  // IPC: it holds the keyboard and stays until Esc or a click outside.
  property string drawer: ""
  property string drawerScreen: ""
  // The hot zone that opened the drawer ("" from a key: its usual place).
  property string drawerZone: ""
  property string sensorHover: ""   // the drawer whose edge sensor has the pointer
  property bool drawerPinned: false

  function focusedScreenName() {
    var mon = Hyprland.focusedMonitor
    return mon ? mon.name : (Quickshell.screens.length ? Quickshell.screens[0].name : "")
  }
  function openDrawer(name, screenName, pinned, zone) {
    if ((name === "dashboard" && !dashboardOn) || (name === "session" && !sessionOn)) return
    // A hover never takes over a drawer someone pinned.
    if (!pinned && root.drawerPinned && root.drawer !== "") return
    root.drawerZone = zone || ""
    root.drawerScreen = screenName || focusedScreenName()
    root.drawerPinned = !!pinned
    root.drawer = name
  }
  function closeDrawer() {
    root.drawer = ""
    root.drawerPinned = false
  }
  function toggleDrawer(name) {
    if (root.drawer === name && root.drawerScreen === focusedScreenName()) closeDrawer()
    else openDrawer(name, focusedScreenName(), true)
  }

  IpcHandler {
    target: "jaf.frame"
    function toggle(name: string): void { root.toggleDrawer(String(name)) }
    function open(name: string): void { root.openDrawer(String(name), root.focusedScreenName(), true) }
    function close(): void { root.closeDrawer() }
    // jaf.notifications' toast sheet in zen, for the outline to wrap:
    // JSON {x, y, w, h} in screen coordinates, or "" when it's gone.
    // jaf.bar's zen notch, the same way.
    function notchRect(screen: string, rect: string): void {
      var next = Object.assign({}, root.notchRects)
      try { next[String(screen)] = rect ? JSON.parse(rect) : null } catch (e) { next[String(screen)] = null }
      root.notchRects = next
    }
    function toastRect(screen: string, rect: string): void {
      var next = Object.assign({}, root.toastRects)
      try { next[String(screen)] = rect ? JSON.parse(rect) : null } catch (e) { next[String(screen)] = null }
      root.toastRects = next
    }
    // A big card in the middle of the focused screen that fades out by
    // itself: `omarchy-shell jaf.frame osd <glyph> <title> <subtitle>`
    // (bin/jaf-zen uses it for SUPER + Z).
    function osd(glyph: string, title: string, subtitle: string): void { root.showOsd(glyph, title, subtitle) }
    // Do what a hot edge or corner does, from a key: `omarchy-shell jaf.frame zone top-left`.
    // Drawers open pinned, as from their own keys.
    function zone(name: string): void {
      var a = root.zoneAction(String(name), root.screenNamed(root.focusedScreenName()))
      if (root.isDrawer(a)) {
        // Pinned, at that zone; the same key again closes it.
        if (root.drawer === a && root.drawerScreen === root.focusedScreenName()) root.closeDrawer()
        else root.openDrawer(a, root.focusedScreenName(), true, String(name))
      } else root.triggerZone(String(name), root.focusedScreenName())
    }
  }

  // ---- centred on-screen display ----
  property string osdGlyph: ""
  property string osdTitle: ""
  property string osdSubtitle: ""
  property string osdScreen: ""
  property bool osdOn: false
  property int osdSerial: 0
  Timer { id: osdTimer; interval: 1400; onTriggered: root.osdOn = false }
  function showOsd(glyph, title, subtitle) {
    root.osdGlyph = String(glyph || "")
    root.osdTitle = String(title || "")
    root.osdSubtitle = String(subtitle || "")
    root.osdScreen = focusedScreenName()
    root.osdSerial++
    root.osdOn = true
    osdTimer.restart()
  }

  // World clocks: jaf.clock's own list in the bar layout, so there is one
  // place to edit them.
  readonly property var worldClocks: {
    var layout = barConfig.layout || {}
    var sections = ["left", "center", "right"]
    for (var i = 0; i < sections.length; i++) {
      var list = layout[sections[i]] || []
      for (var j = 0; j < list.length; j++)
        if (list[j] && list[j].id === "jaf.clock" && Array.isArray(list[j].worldClock)) return list[j].worldClock
    }
    return []
  }
  // UTC offsets from tzdata (`TZ=<zone> date +%z`), as jaf.clock does: QML's
  // JavaScript has no Intl time zones. Re-read whenever the dashboard opens.
  property var zoneOffsets: ({})
  Process {
    id: zoneProc
    command: ["sh", "-c", "for z in \"$@\"; do printf '%s %s\\n' \"$z\" \"$(TZ=\"$z\" date +%z)\"; done", "--"]
    stdout: StdioCollector {
      onStreamFinished: {
        var map = ({})
        text.split("\n").forEach(function(line) {
          var m = /^(\S+) ([+-])(\d\d)(\d\d)$/.exec(line.trim())
          if (m) map[m[1]] = (m[2] === "-" ? -1 : 1) * (Number(m[3]) * 60 + Number(m[4]))
        })
        root.zoneOffsets = map
      }
    }
  }
  function refreshZones() {
    var zones = worldClocks.map(function(c) { return String(c.zone || "") }).filter(function(z) { return /^[A-Za-z0-9_+\-\/]+$/.test(z) })
    if (!zones.length || zoneProc.running) return
    zoneProc.command = ["sh", "-c", "for z in \"$@\"; do printf '%s %s\\n' \"$z\" \"$(TZ=\"$z\" date +%z)\"; done", "--"].concat(zones)
    zoneProc.running = true
  }
  function timeIn(zone, date) {
    var off = zoneOffsets[zone]
    if (off === undefined) return "--:--"
    var d = new Date(date.getTime() + date.getTimezoneOffset() * 60000 + off * 60000)
    return Qt.formatTime(d, "HH:mm")
  }

  // Weather at most every ten minutes, and only while the dashboard is open:
  // wttr.in's JSON for Omarchy's own place (omarchy-weather-location, as
  // omarchy-weather-status uses), boiled down to what the card shows.
  property var weatherData: null       // {place, temp, feels, hum, wind, desc, code, days: [{date, max, min, code, rain}]}
  property real weatherAt: 0
  Process {
    id: weatherProc
    command: ["bash", "-c",
      'place=$(omarchy-weather-location 2>/dev/null); [[ -n $place ]] || exit 1; ' +
      'q=$(jq -rn --arg p "$place" \'$p | @uri\'); ' +
      'curl -fsS --max-time 6 "https://wttr.in/${q}?format=j1" | jq -c --arg place "${place^}" \'' +
      '{place: $place, temp: .current_condition[0].temp_C, feels: .current_condition[0].FeelsLikeC, ' +
      'hum: .current_condition[0].humidity, wind: .current_condition[0].windspeedKmph, ' +
      'desc: (.current_condition[0].weatherDesc[0].value | gsub("^\\\\s+|\\\\s+$"; "")), code: .current_condition[0].weatherCode, ' +
      'days: [.weather[] | {date, max: .maxtempC, min: .mintempC, code: .hourly[4].weatherCode, ' +
      'rain: ([.hourly[].chanceofrain | tonumber] | max)}]}\'']
    stdout: StdioCollector {
      onStreamFinished: { try { var w = JSON.parse(text); if (w && w.temp !== undefined) root.weatherData = w } catch (e) {} }
    }
  }
  // wttr.in weather codes to Nerd Font weather glyphs (day/night for clear).
  function weatherGlyph(code, night) {
    var c = Number(code)
    if (c === 113) return night ? "󰖔" : "󰖙"
    if (c === 116) return night ? "󰼱" : "󰖕"
    if (c === 119 || c === 122) return "󰖐"
    if ([143, 248, 260].indexOf(c) !== -1) return "󰖑"
    if ([200, 386, 389, 392, 395].indexOf(c) !== -1) return "󰖓"
    if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371, 374, 377, 350, 362, 365, 317, 320].indexOf(c) !== -1) return "󰖘"
    if (c >= 176) return "󰖗"
    return "󰖐"
  }
  // System readouts for the dashboard, sampled once a second while it's open
  // (one short sh run; nothing runs while it's closed).
  property int cpu: 0
  property var cpuHistory: []          // last 60 samples, %
  property int cpuMhz: 0
  property int cpuTemp: 0
  property int gpu: -1                 // -1: no busy counter (only amdgpu has one)
  property int gpuTemp: 0
  property real memUsed: 0             // GiB
  property real memTotal: 0
  property real swapUsed: 0
  property real swapTotal: 0
  property real diskUsed: 0            // GB, the root filesystem
  property real diskSize: 0
  property real netRx: 0               // bytes/s
  property real netTx: 0
  property int batPct: -1
  property string batStatus: ""
  property real batWatts: 0
  property string loadAvg: ""
  property string uptimeText: ""
  property real prevTotal: -1
  property real prevIdle: -1
  property real prevRx: -1
  property real prevTx: -1
  property real prevNetAt: 0

  function rate(bps) {
    if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
    if (bps >= 1024) return Math.round(bps / 1024) + " KB/s"
    return Math.round(bps) + " B/s"
  }
  function upText(sec) {
    var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60)
    return d > 0 ? d + "d " + h + "h" : h > 0 ? h + "h " + m + "m" : m + "m"
  }

  Process {
    id: loadProc
    command: ["sh", "-c",
      "head -1 /proc/stat; " +
      "grep -E '^(MemTotal|MemAvailable|SwapTotal|SwapFree):' /proc/meminfo; " +
      "echo \"LOAD $(cut -d' ' -f1-3 /proc/loadavg)\"; " +
      "echo \"UP $(cut -d' ' -f1 /proc/uptime)\"; " +
      "echo \"MHZ $(awk '/^cpu MHz/{s+=$4;n++} END{if(n) printf \"%d\", s/n}' /proc/cpuinfo)\"; " +
      "for h in /sys/class/hwmon/hwmon*; do t=$(cat $h/temp1_input 2>/dev/null) && echo \"HW $(cat $h/name 2>/dev/null) $t\"; done; " +
      "for g in /sys/class/drm/card*/device/gpu_busy_percent; do [ -r \"$g\" ] && { echo \"GPU $(cat $g)\"; break; }; done; " +
      "echo \"DISK $(df -Pk / | awk 'NR==2{print $2, $3}')\"; " +
      "awk -F'[: ]+' 'NR>2 && $2!=\"lo\"{rx+=$3; tx+=$11} END{printf \"NET %.0f %.0f\\n\", rx, tx}' /proc/net/dev; " +
      "for b in /sys/class/power_supply/BAT*; do [ -d \"$b\" ] && { echo \"BAT $(cat $b/capacity) $(cat $b/status) $(cat $b/power_now 2>/dev/null || echo 0)\"; break; }; done"]
    stdout: StdioCollector {
      onStreamFinished: {
        var lines = text.split("\n")
        var mem = ({}), hwCpu = 0, hwGpu = 0, hwMax = 0
        for (var k = 0; k < lines.length; k++) {
          var line = lines[k].trim()
          var f = line.split(/\s+/)
          if (f[0] === "cpu") {
            var total = 0
            for (var i = 1; i < f.length; i++) total += Number(f[i]) || 0
            var idle = (Number(f[4]) || 0) + (Number(f[5]) || 0)
            if (root.prevTotal >= 0 && total > root.prevTotal) {
              root.cpu = Math.max(0, Math.min(100, Math.round(100 * (1 - (idle - root.prevIdle) / (total - root.prevTotal)))))
              var hist = root.cpuHistory.slice(-59)
              hist.push(root.cpu)
              root.cpuHistory = hist
            }
            root.prevTotal = total
            root.prevIdle = idle
          } else if (/:$/.test(f[0])) {
            mem[f[0].slice(0, -1)] = Number(f[1]) || 0
          } else if (f[0] === "LOAD") {
            root.loadAvg = f.slice(1, 4).join("  ")
          } else if (f[0] === "UP") {
            root.uptimeText = root.upText(Number(f[1]) || 0)
          } else if (f[0] === "MHZ") {
            root.cpuMhz = Number(f[1]) || 0
          } else if (f[0] === "HW" && f.length >= 3) {
            var deg = Math.round((Number(f[2]) || 0) / 1000)
            if (/^(k10temp|coretemp|zenpower|cpu_thermal)$/.test(f[1])) hwCpu = Math.max(hwCpu, deg)
            else if (/^(amdgpu|nouveau|radeon)$/.test(f[1])) hwGpu = Math.max(hwGpu, deg)
            hwMax = Math.max(hwMax, deg)
          } else if (f[0] === "GPU") {
            root.gpu = Number(f[1])
          } else if (f[0] === "DISK" && f.length >= 3) {
            root.diskSize = (Number(f[1]) || 0) * 1024 / 1e9
            root.diskUsed = (Number(f[2]) || 0) * 1024 / 1e9
          } else if (f[0] === "NET" && f.length >= 3) {
            var rx = Number(f[1]) || 0, tx = Number(f[2]) || 0, now = Date.now()
            if (root.prevRx >= 0 && now > root.prevNetAt) {
              var dt = (now - root.prevNetAt) / 1000
              root.netRx = Math.max(0, (rx - root.prevRx) / dt)
              root.netTx = Math.max(0, (tx - root.prevTx) / dt)
            }
            root.prevRx = rx; root.prevTx = tx; root.prevNetAt = now
          } else if (f[0] === "BAT" && f.length >= 3) {
            root.batPct = Number(f[1])
            root.batStatus = f[2]
            root.batWatts = (Number(f[3]) || 0) / 1e6
          }
        }
        root.cpuTemp = hwCpu || hwMax
        root.gpuTemp = hwGpu
        if (mem.MemTotal) {
          root.memTotal = mem.MemTotal / 1048576
          root.memUsed = (mem.MemTotal - (mem.MemAvailable || 0)) / 1048576
        }
        root.swapTotal = (mem.SwapTotal || 0) / 1048576
        root.swapUsed = ((mem.SwapTotal || 0) - (mem.SwapFree || 0)) / 1048576
      }
    }
  }
  Timer {
    interval: 1000
    repeat: true
    running: root.drawer === "dashboard"
    triggeredOnStart: true
    onTriggered: if (!loadProc.running) loadProc.running = true
  }
  onDrawerChanged: {
    if (drawer === "dashboard") refreshZones()
    if (drawer === "dashboard" && !weatherProc.running && Date.now() - weatherAt > 600000) {
      weatherAt = Date.now()
      weatherProc.running = true
    }
  }

  // The bar's own hide flag (see jaf.bar): present = hidden.
  Process {
    id: hiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/toggles/bar-off ]] && echo yes || echo no"]
    stdout: SplitParser { onRead: function(line) { root.barHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: hiddenProbe.running = true
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      Item {
        id: perScreen
        required property var modelData
        readonly property bool hasBar: root.barShownOn(modelData)

        Repeater {
          model: ["top", "bottom", "left", "right"]
          delegate: Item {
            required property string modelData
            readonly property string side: modelData
            Loader {
              active: root.frameOn && !(perScreen.hasBar && root.barPosition === side) && !root.zenActive(perScreen.modelData)
              sourceComponent: Strip { screen: perScreen.modelData; side: parent.side }
            }
          }
        }

        Drawers {
          screen: perScreen.modelData
          frame: root
        }

        Osd { target: perScreen.modelData }

        Repeater {
          model: ["top-left", "top-right", "bottom-left", "bottom-right"]
          delegate: Item {
            required property string modelData
            Loader {
              active: root.frameOn && root.radius > 0 && !root.zenActive(perScreen.modelData)
              sourceComponent: Corner { screen: perScreen.modelData; corner: modelData }
            }
          }
        }
      }
    }
  }

  component Strip: PanelWindow {
    property string side: "top"
    readonly property bool vertical: side === "left" || side === "right"

    anchors {
      top: side !== "bottom"
      bottom: side !== "top"
      left: side !== "right"
      right: side !== "left"
    }
    implicitWidth: vertical ? root.edge : 0
    implicitHeight: vertical ? 0 : root.edge
    exclusiveZone: root.edge
    color: root.color
    mask: Region {}
    WlrLayershell.namespace: "jaf-frame"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  }

  // An inside corner: the frame colour with a quarter circle bitten out, so
  // the free area's corner reads as rounded.
  component Corner: PanelWindow {
    id: cornerWindow
    property string corner: "top-left"
    readonly property bool isTop: corner.indexOf("top") === 0
    readonly property bool isLeft: corner.indexOf("left") !== -1

    anchors { top: cornerWindow.isTop; bottom: !cornerWindow.isTop; left: cornerWindow.isLeft; right: !cornerWindow.isLeft }
    implicitWidth: root.radius
    implicitHeight: root.radius
    exclusiveZone: 0
    color: "transparent"
    surfaceFormat.opaque: false
    mask: Region {}
    WlrLayershell.namespace: "jaf-frame-corner"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      // Draw the top-left case and mirror it for the rest.
      transform: Scale {
        origin.x: root.radius / 2
        origin.y: root.radius / 2
        xScale: cornerWindow.isLeft ? 1 : -1
        yScale: cornerWindow.isTop ? 1 : -1
      }
      ShapePath {
        strokeWidth: -1
        fillColor: root.color
        startX: 0; startY: 0
        PathLine { x: root.radius; y: 0 }
        PathArc { x: 0; y: root.radius; radiusX: root.radius; radiusY: root.radius; direction: PathArc.Counterclockwise }
        PathLine { x: 0; y: 0 }
      }
    }
  }

  // The OSD card: no anchors, so the compositor centres the surface; click-
  // through and keyboard-free, fading in and out.
  component Osd: PanelWindow {
    id: osdWindow
    property var target: null
    readonly property bool here: root.osdOn && target !== null && root.osdScreen === String(target.name)
    screen: target
    visible: card.opacity > 0.01
    implicitWidth: card.width
    implicitHeight: card.height
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    mask: Region {}
    WlrLayershell.namespace: "jaf-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Rectangle {
      id: card
      width: Math.max(300, column.implicitWidth + 64)
      height: column.implicitHeight + 48
      radius: Math.max(0, Commons.Style.cornerRadius) * 2
      color: Qt.alpha(Commons.Color.background, 0.94)
      border.width: 2
      border.color: Qt.alpha(Commons.Color.accent, 0.6)
      opacity: osdWindow.here ? 1 : 0
      scale: osdWindow.here ? 1 : 0.94
      Behavior on opacity { NumberAnimation { duration: osdWindow.here ? 120 : 260; easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

      Column {
        id: column
        anchors.centerIn: parent
        spacing: 6
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          visible: text !== ""
          text: root.osdGlyph
          color: Commons.Color.accent
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.displayLarge * 1.6
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          text: root.osdTitle
          color: Commons.Color.foreground
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.displayLarge
          font.bold: true
        }
        Text {
          anchors.horizontalCenter: parent.horizontalCenter
          visible: text !== ""
          text: root.osdSubtitle
          color: Qt.alpha(Commons.Color.foreground, 0.65)
          font.family: Commons.Style.font.family
          font.pixelSize: Commons.Style.font.title
        }
      }
    }
  }
}
