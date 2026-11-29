// Desktop widgets, the macOS way, sitting on the wallpaper.
//
// Every widget is a provider, as in jaf.palette: a folder with a widget.json
// and a Widget.qml (plus an optional Source.qml for its data), or a widget.json
// with a `command` and no QML at all. Built-ins are in providers/ (clock,
// calendar, weather, system, now playing); yours go in
// ~/.config/omarchy/extensions/widgets/<id>/, and one with a built-in's id
// replaces it. PROVIDERS.md has the contract; examples/ has two to copy.
//
// Each widget on each screen is its own small layer surface on the Bottom
// layer -- above the wallpaper, below every window -- so windows cover them
// for free and only the widgets take clicks. A widget's Source is made once,
// while the widget is on, however many screens show it.
//
// SUPER + ALT + W (`omarchy-shell jaf.widgets edit`) opens the edit overlay on
// every screen: widgets come forward over a scrim, drag to move (8 px grid),
// the toolbar switches each on or off, Auto-arrange re-packs that screen,
// Your widgets opens your providers folder, Esc or Done leaves.
// Opening it rescans the providers, so a new or edited one shows up there;
// like the palette, providers load from a copy named after their file times,
// so that needs no shell restart (this file and kit/ still do).
//
// The widgets can be hidden as a whole (SUPER + ALT + SHIFT + W, or the edit
// toolbar), and by default they hide while the machine runs on battery and
// come back on AC (UPower). Hidden means gone: no surfaces, and every widget's
// Source stops, so nothing samples or fetches on battery. Edit mode still
// shows them all.
//
// Frames (kit/Card.qml) come in three styles, picked in the edit toolbar:
// "theme" (the default) draws each widget like the theme's windows, with
// Hyprland's rounding, active-border colours and width, and shadow, read from
// Hyprland on load and on every config reload (a theme switch is one); "card"
// is the softer popup look; "none" leaves just the content on the wallpaper.
//
// State lives in ~/.local/state/jaf/desktop-widgets.json, per machine and out
// of the repo: which widgets are on (a widget.json's "default", true unless
// set), each one's position per monitor (keyed by model and serial, so it
// keeps its layout on any port), and per-widget settings. A widget with no
// saved spot joins a column down the right edge.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import Quickshell.Hyprland
import qs.Commons
import qs.Commons as Commons
import "kit"

Item {
  id: root

  // Injected by the shell host.
  property var shell: null
  property var manifest: null
  property string omarchyPath: ""

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(key) { return strings.t(key) }

  // ---------------------------------------------------------------- host API
  // What a widget or source sees as `host` (PROVIDERS.md): s, now, editing,
  // and settingsFor(id). Everything else here is internal.

  readonly property real s: Style.fontScale
  property bool editing: false

  // Whether the widgets are on the desktop right now: the master switch, and
  // not on battery while hideOnBattery is set. Edit mode shows them anyway.
  readonly property bool shown: root.state.shown !== false
  readonly property bool hideOnBattery: root.state.hideOnBattery !== false
  readonly property bool onBattery: UPower.onBattery
  // A glance asks for them, so it brings them out on battery too.
  readonly property bool active: shown && (!(hideOnBattery && onBattery) || glanceScreen !== "")
  onActiveChanged: syncSources()

  // ---------------------------------------------------------------- frames

  readonly property var frameStyles: ["theme", "card", "none"]
  readonly property string frame: frameStyles.indexOf(root.state.frame) >= 0 ? root.state.frame : "theme"

  // Hyprland's window decoration, for the "theme" frame.
  property var decor: null

  function parseGradient(value) {
    // "ff141414ffd6282845deg", or with spaces: "991a1d2e 0deg".
    var m = /^((?:[0-9a-fA-F]{8})+)(-?\d+)deg$/.exec(String(value || "").replace(/\s+/g, ""))
    if (!m) return null
    var colors = []
    for (var i = 0; i < m[1].length; i += 8) {
      var c = m[1].substr(i, 8)   // AARRGGBB
      colors.push("#" + c)
    }
    return { colors: colors, angle: Number(m[2]) }
  }

  function loadDecor(raw) {
    var opt = ({})
    String(raw || "").split("\n").forEach(function (line) {
      try { var o = JSON.parse(line); if (o && o.option) opt[o.option] = o } catch (e) {}
    })
    var border = parseGradient(opt["general:col.active_border"] && opt["general:col.active_border"].gradient)
    var shadowColor = parseGradient(opt["decoration:shadow:color"] && opt["decoration:shadow:color"].gradient)
    var offset = opt["decoration:shadow:offset"] && opt["decoration:shadow:offset"].vec2 || [0, 0]
    root.decor = {
      rounding: Number(opt["decoration:rounding"] && opt["decoration:rounding"].int) || 0,
      border: Number(opt["general:border_size"] && opt["general:border_size"].int) || 0,
      colors: border ? border.colors : [],
      angle: border ? border.angle : 0,
      shadow: {
        enabled: !!(opt["decoration:shadow:enabled"] && opt["decoration:shadow:enabled"].bool),
        x: Number(offset[0]) || 0, y: Number(offset[1]) || 0,
        color: shadowColor ? shadowColor.colors[0] : "#00000000",
        range: Number(opt["decoration:shadow:range"] && opt["decoration:shadow:range"].int) || 0
      }
    }
  }

  Process {
    id: decorProc
    command: ["sh", "-c",
      "for o in decoration:rounding general:border_size general:col.active_border " +
      "decoration:shadow:enabled decoration:shadow:offset decoration:shadow:color decoration:shadow:range; do " +
      "hyprctl getoption \"$o\" -j | tr -d '\\n'; echo; done"]
    stdout: StdioCollector { onStreamFinished: root.loadDecor(text) }
  }

  function refreshDecor() { if (!decorProc.running) decorProc.running = true }

  Connections {
    target: Hyprland
    function onRawEvent(event) { if (event.name === "configreloaded") root.refreshDecor() }
  }
  SystemClock { id: clock; precision: SystemClock.Minutes }
  readonly property date now: clock.date

  // ---------------------------------------------------------------- providers

  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property string userDir: Quickshell.env("HOME") + "/.config/omarchy/extensions/widgets"
  readonly property string cacheDir: Quickshell.env("HOME") + "/.cache/jaf/desktop-widgets"

  // Every provider found, in `order`: { id, manifest, dir, loadDir, stamp, user, widgetUrl, sourceUrl }.
  property var discovered: []
  property var providerById: ({})

  function rescan() { if (!scanProc.running) scanProc.running = true }

  function loadScan(raw) {
    var found = []
    var lines = String(raw || "").split("\n")
    for (var i = 0; i + 1 < lines.length; i += 2) {
      var head = lines[i].split("\t")
      if (head[0] !== "W" || head.length < 5) continue
      var m = null
      try { m = JSON.parse(lines[i + 1]) } catch (e) { console.warn("jaf.desktop-widgets: bad widget.json in " + head[1] + ": " + e); continue }
      if (!m || !/^[A-Za-z0-9._-]+$/.test(String(m.id || ""))) { console.warn("jaf.desktop-widgets: widget.json without a usable id in " + head[1]); continue }
      var loadDir = head[4]
      var command = typeof m.command === "string" && m.command !== ""
      found.push({
        id: String(m.id), manifest: m, dir: head[1].replace(/\/$/, ""), stamp: head[2], user: head[3] === "user", loadDir: loadDir,
        widgetUrl: Util.fileUrl(command ? root.pluginDir + "/CommandWidget.qml" : loadDir + "/" + (m.entry || "Widget.qml")),
        sourceUrl: command ? Util.fileUrl(root.pluginDir + "/CommandSource.qml") : (m.source ? Util.fileUrl(loadDir + "/" + m.source) : "")
      })
    }
    // Yours (scanned last) replace built-ins with the same id.
    var byId = ({})
    found.forEach(function (f) { byId[f.id] = f })
    var list = Object.keys(byId).map(function (id) { return byId[id] })
    list.sort(function (a, b) { return (Number(a.manifest.order) || 100) - (Number(b.manifest.order) || 100) || a.id.localeCompare(b.id) })
    root.providerById = byId
    root.discovered = list
    root.syncSources()
  }

  // Each provider folder: "W <dir> <newest mtime> <builtin|user> <copy>", then
  // its widget.json on one line. <copy> is a snapshot under the cache, named
  // after the file times; the engine caches compiled QML by path, so an edited
  // provider has to come from a new one. kit/ is copied beside them, so a
  // provider imports it as "../../kit" either way.
  Process {
    id: scanProc
    command: ["bash", "-c",
      "cache=$3; mkdir -p \"$cache/providers\" \"$cache/kit\"; cp -r \"$4/kit/.\" \"$cache/kit/\"; " +
      "for kind in builtin user; do " +
      "  if [ $kind = builtin ]; then base=$1; else base=$2; fi; " +
      "  for d in \"$base\"/*/; do f=\"$d/widget.json\"; [ -f \"$f\" ] || continue; " +
      "    stamp=$(find \"$d\" -maxdepth 3 -type f -printf '%T@\\n' | sort -n | tail -1); " +
      "    name=$(basename \"$d\"); name=${name//[^A-Za-z0-9._-]/_}; copy=\"$cache/providers/$kind-$name-${stamp//./_}\"; " +
      "    if [ ! -d \"$copy\" ]; then rm -rf \"$cache/providers/$kind-$name-\"*; cp -r \"$d\" \"$copy\"; fi; " +
      "    printf 'W\\t%s\\t%s\\t%s\\t%s\\n' \"$d\" \"$stamp\" $kind \"$copy\"; " +
      "    tr -d '\\n' < \"$f\"; echo; done; done",
      "bash", root.pluginDir + "/providers", root.userDir, root.cacheDir, root.pluginDir]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadScan(text)
    }
  }

  Component.onCompleted: { rescan(); refreshDecor() }
  onEditingChanged: {
    if (editing) rescan()
    syncSources()
  }

  // ---------------------------------------------------------------- sources

  // id -> { obj, stamp }; replaced wholesale so bindings on it update.
  property var sources: ({})

  function sourceFor(id) { var e = root.sources[id]; return e ? e.obj : null }

  function syncSources() {
    var next = ({})
    var changed = false
    root.discovered.forEach(function (p) {
      if (!root.isEnabled(p.id) || !p.sourceUrl || !(root.active || root.editing)) return
      var old = root.sources[p.id]
      if (old && old.obj && old.stamp === p.stamp) { old.obj.settings = root.settingsFor(p.id); next[p.id] = old; return }
      var comp = Qt.createComponent(p.sourceUrl)
      if (comp.status !== Component.Ready) { console.warn("jaf.desktop-widgets: " + p.id + " source failed to load: " + comp.errorString()); return }
      var obj = comp.createObject(root, { host: root, manifest: p.manifest, settings: root.settingsFor(p.id), dir: p.dir })
      if (!obj) { console.warn("jaf.desktop-widgets: " + p.id + " source failed to start"); return }
      next[p.id] = { obj: obj, stamp: p.stamp }
      changed = true
    })
    for (var id in root.sources) {
      var was = root.sources[id]
      if (was.obj && next[id] !== was) { was.obj.destroy(); changed = true }
    }
    if (changed) root.sources = next
  }

  // ---------------------------------------------------------------- layout

  readonly property real grid: 8

  function sizeOf(id) {
    var p = root.providerById[id]
    var b = p && Array.isArray(p.manifest.size) ? p.manifest.size : [300, 140]
    var w = Math.max(120, Math.min(900, Number(b[0]) || 300)), h = Math.max(60, Math.min(900, Number(b[1]) || 140))
    var asked = root.heights[id] || 0
    return { w: Math.round(w * s), h: asked > 0 ? Math.min(Math.round(900 * s), asked) : Math.round(h * s) }
  }

  // ---------------------------------------------------------------- state

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/jaf"
  readonly property string statePath: stateDir + "/desktop-widgets.json"
  property var state: ({ enabled: {}, positions: {}, settings: {} })

  function parseState(raw) {
    try {
      var data = JSON.parse(String(raw || "{}"))
      var obj = function (v) { return v && typeof v === "object" && !Array.isArray(v) ? v : {} }
      // Keep every key (arrange, layouts, currentLayout, and anything the
      // Widgets app adds), normalising the ones read here.
      var next = obj(data)
      next.enabled = obj(next.enabled)
      next.positions = obj(next.positions)
      next.settings = obj(next.settings)
      next.shown = next.shown !== false
      next.hideOnBattery = next.hideOnBattery !== false
      next.frame = typeof next.frame === "string" ? next.frame : "theme"
      root.state = next
    } catch (e) {
      console.warn("jaf.desktop-widgets: unreadable state, starting fresh:", e)
      root.state = { enabled: {}, positions: {}, settings: {}, shown: true, hideOnBattery: true, frame: "theme" }
    }
  }
  onStateChanged: {
    syncSources()
    layoutVersion++
  }

  function saveState(next) {
    root.state = next
    stateFile.setText(JSON.stringify(next, null, 2) + "\n")
  }

  function isEnabled(id) {
    var p = root.providerById[id]
    if (!p) return false
    var set = root.state.enabled[id]
    return set !== undefined ? set !== false : p.manifest.default !== false
  }
  readonly property var enabledIds: discovered.filter(function (p) { return root.isEnabled(p.id) }).map(function (p) { return p.id })

  // ---------------------------------------------------------------- per screen
  //
  // An enabled widget shows on every screen except the ones it's hidden on:
  // "hidden" -> screen key (model and serial, as for positions) -> [ids].
  // Each screen's edit toolbar manages that screen: switching a widget off
  // there hides it there (or turns it off when no other screen shows it), and
  // switching on a widget that was off everywhere brings it up on that screen
  // alone.
  function hiddenOn(screen) {
    var h = root.state.hidden && root.state.hidden[screenKey(screen)]
    return Array.isArray(h) ? h : []
  }

  function idsFor(screen) {
    var hidden = hiddenOn(screen)
    return root.enabledIds.filter(function (id) { return hidden.indexOf(id) < 0 })
  }

  function shownOn(screen, id) { return root.isEnabled(id) && hiddenOn(screen).indexOf(id) < 0 }

  function setHidden(next, screen, id, hide) {
    next.hidden = next.hidden && typeof next.hidden === "object" ? next.hidden : {}
    var key = screenKey(screen)
    var list = (Array.isArray(next.hidden[key]) ? next.hidden[key] : []).filter(function (x) { return x !== id })
    if (hide) list.push(id)
    if (list.length) next.hidden[key] = list; else delete next.hidden[key]
  }

  function setOnScreen(screen, id, on) {
    var next = JSON.parse(JSON.stringify(root.state))
    var others = root.screens.filter(function (s) { return screenKey(s) !== screenKey(screen) })
    if (on) {
      if (!root.isEnabled(id)) {
        // Off everywhere: bring it up here only.
        next.enabled[id] = true
        others.forEach(function (s) { setHidden(next, s, id, true) })
      }
      setHidden(next, screen, id, false)
    } else {
      var elsewhere = others.some(function (s) { return root.hiddenOn(s).indexOf(id) < 0 })
      if (elsewhere) setHidden(next, screen, id, true)
      else {
        // Nowhere else either: switch it off and forget where it was hidden.
        next.enabled[id] = false
        root.screens.forEach(function (s) { setHidden(next, s, id, false) })
      }
    }
    saveState(next)
  }

  function screenByName(name) {
    for (var i = 0; i < root.screens.length; ++i) if (root.screens[i].name === name) return root.screens[i]
    return null
  }

  // A widget's settings: the defaults from its widget.json "settings" schema,
  // overlaid with what's saved under "settings" -> id in the state file (the
  // jaf-widgets app and hand edits both write there). Widgets and sources get
  // this live.
  function settingsFor(id) {
    var out = ({})
    var p = root.providerById[id]
    var schema = p && Array.isArray(p.manifest.settings) ? p.manifest.settings : []
    schema.forEach(function (f) { if (f && typeof f.key === "string" && f.default !== undefined) out[f.key] = f.default })
    var saved = root.state.settings[id]
    if (saved && typeof saved === "object") for (var k in saved) out[k] = saved[k]
    return out
  }

  // Heights widgets ask for (the clock grows with its time zones), already scaled.
  property var heights: ({})
  function reportHeight(id, h) {
    h = Math.round(Number(h) || 0)
    if ((root.heights[id] || 0) === h) return
    var next = JSON.parse(JSON.stringify(root.heights))
    next[id] = h
    root.heights = next
  }

  function setFlag(key, value) {
    var next = JSON.parse(JSON.stringify(root.state))
    next[key] = !!value
    saveState(next)
  }

  function setFrame(style) {
    if (root.frameStyles.indexOf(style) < 0) return
    var next = JSON.parse(JSON.stringify(root.state))
    next.frame = style
    saveState(next)
  }

  function setShown(on) {
    setFlag("shown", on)
    Quickshell.execDetached(["omarchy-osd", "-m", on ? root.t("osd.shown") : root.t("osd.hidden")])
  }

  function setEnabled(id, on) {
    var next = JSON.parse(JSON.stringify(root.state))
    next.enabled[id] = !!on
    saveState(next)
  }

  function screenKey(screen) {
    if (!screen) return ""
    var key = [screen.model || "", screen.serialNumber || ""].join(" ").trim()
    return key !== "" ? key : (screen.name || "")
  }

  // ---------------------------------------------------------------- arranging

  // Where auto-arrange starts: columns run from that side, widgets from that
  // edge. Set in the Widgets app (General) or `omarchy-shell jaf.widgets arrange`.
  readonly property var corners: ["top-right", "top-left", "bottom-right", "bottom-left"]
  readonly property string corner: corners.indexOf(root.state.arrange) >= 0 ? root.state.arrange : "top-right"

  // Each screen's computed layout, rebuilt when anything it depends on changes.
  property int layoutVersion: 0
  property var layoutCache: ({})
  onHeightsChanged: layoutVersion++
  onEnabledIdsChanged: layoutVersion++
  onDiscoveredChanged: layoutVersion++

  // Auto-arrange, aware of the screen's size. Widgets you've dragged keep
  // their spot (kept on screen); every other one, in widget order, goes into
  // the first column, from the starting side, with a free slot for it anywhere
  // in it, so small widgets fill the gaps lower down; a new column starts only
  // when none has room. Nothing overlaps what's already placed. A widget that
  // fits nowhere goes to the starting corner.
  function layoutFor(screen) {
    var key = screenKey(screen) + "|" + (screen ? screen.width + "x" + screen.height : "")
    var cached = root.layoutCache[key]
    if (cached && cached.version === root.layoutVersion) return cached.pos

    var sw = screen ? screen.width : 1920, sh = screen ? screen.height : 1080
    // 40 px in from the side, below the bar at the top, and only a gap's
    // width from the bottom, so a widget that just fits there goes in.
    var margin = Math.round(40 * s), gap = Math.round(16 * s), top = Math.round(64 * s), bottom = sh - gap
    var fromRight = corner.indexOf("right") >= 0, fromBottom = corner.indexOf("bottom") === 0
    var saved = root.state.positions[screenKey(screen)] || {}
    var ids = idsFor(screen)
    var pos = ({}), taken = []

    function clash(x, y, w, h) {
      for (var i = 0; i < taken.length; ++i) {
        var t = taken[i]
        if (x < t.x + t.w + gap && x + w + gap > t.x && y < t.y + t.h + gap && y + h + gap > t.y) return t
      }
      return null
    }

    ids.forEach(function (id) {
      var z = sizeOf(id), p = saved[id]
      if (p && isFinite(p.x) && isFinite(p.y)) {
        pos[id] = { x: Math.max(0, Math.min(sw - z.w, p.x)), y: Math.max(0, Math.min(sh - z.h, p.y)) }
        taken.push({ x: pos[id].x, y: pos[id].y, w: z.w, h: z.h })
      }
    })

    var colWidth = 0
    ids.forEach(function (id) { if (!pos[id]) colWidth = Math.max(colWidth, sizeOf(id).w) })

    ids.forEach(function (id) {
      if (pos[id]) return
      var z = sizeOf(id)
      for (var c = 0; ; ++c) {
        var edge = margin + c * (colWidth + gap)
        if (edge + z.w > sw - margin && c > 0) break
        var x = fromRight ? sw - edge - z.w : edge
        // Walk down (or up) the column, hopping past whatever is in the way.
        var y = fromBottom ? bottom - z.h : top
        while (fromBottom ? y >= top : y + z.h <= bottom) {
          var hit = clash(x, y, z.w, z.h)
          if (!hit) {
            pos[id] = { x: x, y: y }
            taken.push({ x: x, y: y, w: z.w, h: z.h })
            return
          }
          y = fromBottom ? hit.y - gap - z.h : hit.y + hit.h + gap
        }
      }
      pos[id] = { x: fromRight ? Math.max(0, sw - margin - z.w) : margin, y: fromBottom ? Math.max(0, bottom - z.h) : top }
    })

    var next = root.layoutCache
    next[key] = { version: root.layoutVersion, pos: pos }
    return pos
  }

  function posFor(screen, id) {
    root.layoutVersion   // rebuild when the layout's inputs change
    var p = layoutFor(screen)[id]
    return p || { x: 0, y: 0 }
  }

  // ---------------------------------------------------------------- saved layouts

  // Named snapshots of the desktop: which widgets are on, every screen's
  // dragged spots, the frame and where auto-arrange starts (not widget
  // settings). Kept in the state file under "layouts"; the Widgets app saves,
  // loads and deletes them too.
  readonly property var layoutKeys: ["enabled", "hidden", "positions", "frame", "arrange"]
  readonly property var savedLayouts: {
    var all = root.state.layouts
    return all && typeof all === "object" ? Object.keys(all).sort() : []
  }

  function cleanName(name) { return String(name || "").trim().slice(0, 40) }

  function saveLayout(name) {
    name = cleanName(name)
    if (name === "") return
    var next = JSON.parse(JSON.stringify(root.state))
    var snap = { savedAt: new Date().toISOString() }
    root.layoutKeys.forEach(function (k) { if (next[k] !== undefined) snap[k] = JSON.parse(JSON.stringify(next[k])) })
    next.layouts = next.layouts && typeof next.layouts === "object" ? next.layouts : {}
    next.layouts[name] = snap
    next.currentLayout = name
    saveState(next)
  }

  function loadLayout(name) {
    name = cleanName(name)
    var snap = root.state.layouts && root.state.layouts[name]
    if (!snap) return
    var next = JSON.parse(JSON.stringify(root.state))
    root.layoutKeys.forEach(function (k) {
      if (snap[k] !== undefined) next[k] = JSON.parse(JSON.stringify(snap[k])); else delete next[k]
    })
    next.currentLayout = name
    saveState(next)
    Quickshell.execDetached(["omarchy-osd", "-m", root.t("osd.layout").arg(name)])
  }

  function deleteLayout(name) {
    name = cleanName(name)
    if (!root.state.layouts || !root.state.layouts[name]) return
    var next = JSON.parse(JSON.stringify(root.state))
    delete next.layouts[name]
    if (next.currentLayout === name) delete next.currentLayout
    saveState(next)
  }

  // "Layout 1", "Layout 2"... the first name not taken.
  function freshLayoutName() {
    for (var i = 1; ; ++i) if (root.savedLayouts.indexOf("Layout " + i) < 0) return "Layout " + i
  }

  function setArrange(c) {
    if (root.corners.indexOf(c) < 0) return
    var next = JSON.parse(JSON.stringify(root.state))
    next.arrange = c
    saveState(next)
  }

  function setPos(screen, id, x, y) {
    var next = JSON.parse(JSON.stringify(root.state))
    var key = screenKey(screen)
    next.positions[key] = next.positions[key] || {}
    next.positions[key][id] = { x: Math.round(x / grid) * grid, y: Math.round(y / grid) * grid }
    saveState(next)
  }

  function resetLayout(screen) {
    var next = JSON.parse(JSON.stringify(root.state))
    delete next.positions[screenKey(screen)]
    saveState(next)
  }

  function openFolder() {
    Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && exec xdg-open \"$1\"", "sh", root.userDir])
  }

  Process {
    running: true
    command: ["mkdir", "-p", root.stateDir]
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.parseState(text())
    onFileChanged: reload()
  }

  // Glance (jaf.frame's "glance" zone action, zen's bottom-left corner): this
  // screen's widgets come forward over the app, on a dimmed backdrop, for as
  // long as the pointer is on one of them (a moment to reach them first).
  property string glanceScreen: ""
  property int glanceHover: 0
  Timer {
    id: glanceTimer
    interval: 700
    onTriggered: {
      if (root.glanceHover > 0) restart()
      else root.glanceScreen = ""
    }
  }
  function glance(screenName) {
    if (!root.shown) return
    root.glanceScreen = String(screenName)
    glanceTimer.interval = 1600   // time to reach a widget
    glanceTimer.restart()
  }

  // The Widgets settings app (jaf-widgets) is a separate install: its buttons
  // only show where it's on PATH.
  property bool hasApp: false
  Process {
    running: true
    command: ["sh", "-c", "command -v jaf-widgets >/dev/null"]
    onExited: function(code) { root.hasApp = code === 0 }
  }

  IpcHandler {
    target: "jaf.widgets"
    function edit(): void { root.editing = !root.editing }
    function glance(screen: string): void { root.glance(screen) }
    function unglance(): void { root.glanceScreen = "" }
    // The widgets as a whole: on, off, or the other way round.
    function show(): void { root.setShown(true) }
    function hide(): void { root.setShown(false) }
    function toggleShown(): void { root.setShown(!root.shown) }
    function toggleHideOnBattery(): void { root.setFlag("hideOnBattery", !root.hideOnBattery) }
    // Frame style: theme, card or none.
    function frame(style: string): void { root.setFrame(style) }
    // Auto-arrange's starting corner: top-right, top-left, bottom-right, bottom-left.
    function arrange(corner: string): void { root.setArrange(corner) }
    // Saved layouts: every widget's on/off and spots, the frame and corner.
    function saveLayout(name: string): void { root.saveLayout(name) }
    function loadLayout(name: string): void { root.loadLayout(name) }
    function deleteLayout(name: string): void { root.deleteLayout(name) }
    function layouts(): string { return JSON.stringify({ saved: root.savedLayouts, current: root.state.currentLayout || "" }) }
    // Clear every screen's dragged spots and auto-arrange them all.
    function autoArrange(): void { var next = JSON.parse(JSON.stringify(root.state)); next.positions = {}; root.saveState(next) }
    function status(): string { return JSON.stringify({ shown: root.shown, hideOnBattery: root.hideOnBattery, onBattery: root.onBattery, active: root.active }) }
    function done(): void { root.editing = false }
    function rescan(): void { root.rescan() }
    function toggle(id: string): void { if (root.providerById[id]) root.setEnabled(id, !root.isEnabled(id)) }
    // Per screen, by connector name (see screens()): show, hide or flip a
    // widget on that screen only.
    function showOn(id: string, screen: string): void { var s = root.screenByName(screen); if (s && root.providerById[id]) root.setOnScreen(s, id, true) }
    function hideOn(id: string, screen: string): void { var s = root.screenByName(screen); if (s && root.providerById[id]) root.setOnScreen(s, id, false) }
    function toggleOn(id: string, screen: string): void { var s = root.screenByName(screen); if (s && root.providerById[id]) root.setOnScreen(s, id, !root.shownOn(s, id)) }
    // Every provider, on or off, and where it came from.
    function list(): string {
      return JSON.stringify(root.discovered.map(function (p) { return { id: p.id, name: p.manifest.name || p.id, on: root.isEnabled(p.id), user: p.user, dir: p.dir } }))
    }
    // The key each screen's layout is saved under, for hand edits.
    function screens(): string { return JSON.stringify(root.screens.map(function (s) { return { name: s.name, key: root.screenKey(s), widgets: root.idsFor(s) } })) }
  }

  // ---------------------------------------------------------------- desktop

  // Real screens only: not Hyprland's FALLBACK or the Nitro's SPARE
  // (hypr/spare-output.lua), which nobody sees.
  readonly property var screens: Quickshell.screens.filter(function (s) { return s.name !== "FALLBACK" && s.name !== "SPARE" })

  Variants {
    model: root.screens

    Scope {
      id: perScreen
      required property var modelData
      readonly property var screen: modelData

      // The widgets on the wallpaper.
      Variants {
        model: root.active ? root.idsFor(perScreen.screen) : []

        PanelWindow {
          id: desk
          required property string modelData
          readonly property var size: root.sizeOf(modelData)
          readonly property var pos: root.posFor(perScreen.screen, modelData)

          screen: perScreen.screen
          visible: !root.editing
          color: "transparent"
          exclusionMode: ExclusionMode.Ignore
          WlrLayershell.namespace: "jaf-widgets"
          WlrLayershell.layer: root.glanceScreen === perScreen.screen.name ? WlrLayer.Overlay : WlrLayer.Bottom

          HoverHandler {
            onHoveredChanged: {
              root.glanceHover = Math.max(0, root.glanceHover + (hovered ? 1 : -1))
              if (root.glanceScreen !== "" && !hovered) { glanceTimer.interval = 700; glanceTimer.restart() }
            }
          }
          WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
          anchors { top: true; left: true }
          margins { top: desk.pos.y; left: desk.pos.x }
          implicitWidth: desk.size.w
          implicitHeight: desk.size.h

          WidgetHost {
            anchors.fill: parent
            widgetId: desk.modelData
            host: root
          }
        }
      }

      // The glance backdrop: dims the app under the widgets brought forward.
      // Click-through; the widgets sit above it on the Overlay layer.
      PanelWindow {
        screen: perScreen.screen
        visible: root.glanceScreen === perScreen.screen.name && !root.editing
        color: Util.alpha(Color.background, 0.6)
        exclusionMode: ExclusionMode.Ignore
        mask: Region {}
        WlrLayershell.namespace: "jaf-widgets-glance"
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }
      }

      // The edit overlay: everything forward, draggable, with the toolbar.
      PanelWindow {
        id: editor
        screen: perScreen.screen
        visible: root.editing
        color: Util.alpha(Color.background, 0.55)
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "jaf-widgets-edit"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.editing ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }

        Item {
          anchors.fill: parent
          focus: true
          Keys.onEscapePressed: root.editing = false

          Repeater {
            model: root.idsFor(perScreen.screen)

            Item {
              id: tile
              required property string modelData
              readonly property var size: root.sizeOf(modelData)
              readonly property var pos: root.posFor(perScreen.screen, modelData)
              property real dx: 0
              property real dy: 0

              x: Math.max(0, Math.min(editor.width - width, pos.x + dx))
              y: Math.max(0, Math.min(editor.height - height, pos.y + dy))
              width: size.w
              height: size.h
              z: drag.pressed ? 2 : 1

              WidgetHost {
                anchors.fill: parent
                widgetId: tile.modelData
                host: root
              }

              Rectangle {
                anchors.fill: parent
                anchors.margins: -4 * root.s
                color: "transparent"
                radius: Math.min(Style.cornerRadius * 1.6, 22 * root.s) + 4 * root.s
                border.width: Math.max(1, 2 * root.s)
                border.color: drag.pressed || drag.containsMouse ? Color.accent : Util.alpha(Color.accent, 0.4)
              }

              // Take this one off this screen without the toolbar.
              Rectangle {
                width: 22 * root.s
                height: width
                radius: width / 2
                x: -width / 3
                y: -width / 3
                color: Color.popups.background
                border.width: 1
                border.color: Util.alpha(Color.popups.text, 0.4)
                Label {
                  anchors.centerIn: parent
                  s: root.s
                  px: 12
                  strong: true
                  text: "−"
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.setOnScreen(perScreen.screen, tile.modelData, false)
                }
                z: 3
              }

              // Its settings, in the Widgets app (only for a widget that has some).
              Rectangle {
                readonly property var entry: root.providerById[tile.modelData]
                visible: root.hasApp && !!entry && Array.isArray(entry.manifest.settings) && entry.manifest.settings.length > 0
                width: 22 * root.s
                height: width
                radius: width / 2
                x: tile.width - width * 2 / 3
                y: -width / 3
                color: Color.popups.background
                border.width: 1
                border.color: Util.alpha(Color.popups.text, 0.4)
                Label {
                  anchors.centerIn: parent
                  s: root.s
                  px: 12
                  text: String.fromCodePoint(0xf0493)
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    Quickshell.execDetached(["jaf-widgets", "--widget", tile.modelData])
                    root.editing = false
                  }
                }
                z: 3
              }

              MouseArea {
                id: drag
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point start
                onPressed: function (mouse) { start = mapToItem(tile.parent, mouse.x, mouse.y) }
                onPositionChanged: function (mouse) {
                  if (!pressed) return
                  var p = mapToItem(tile.parent, mouse.x, mouse.y)
                  tile.dx = p.x - start.x
                  tile.dy = p.y - start.y
                }
                onReleased: {
                  if (tile.dx !== 0 || tile.dy !== 0) root.setPos(perScreen.screen, tile.modelData, tile.x, tile.y)
                  tile.dx = 0
                  tile.dy = 0
                }
              }
            }
          }

          // Toolbar: a chip per widget (on/off), Reset, Done.
          Rectangle {
            id: bar
            // Narrow screens (the portrait Dell) wrap the rows instead of cutting
            // the toolbar off at both ends.
            readonly property real maxW: editor.width - 2 * Math.round(24 * root.s) - 2 * Math.round(14 * root.s)
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.round(60 * root.s)
            width: barCol.implicitWidth + 2 * Math.round(14 * root.s)
            height: barCol.implicitHeight + 2 * Math.round(10 * root.s)
            radius: Math.min(Style.cornerRadius * 1.6, 14 * root.s)
            color: Color.popups.background
            border.width: 1
            border.color: Util.alpha(Color.popups.border, 0.6)
            z: 10

            Column {
              id: barCol
              anchors.centerIn: parent
              spacing: Math.round(8 * root.s)

            Flow {
              // As wide as its contents, up to the screen.
              readonly property real natural: { var w = 0, n = 0; for (var i = 0; i < children.length; ++i) if (children[i].visible && children[i].width > 0) { w += children[i].width; ++n } return w + Math.max(0, n - 1) * spacing }
              width: Math.min(bar.maxW, natural)
              id: barRow
              spacing: Math.round(8 * root.s)

              Column {
                rightPadding: Math.round(8 * root.s)
                Label { s: root.s; px: 14; strong: true; text: root.t("title") }
                Label { s: root.s; px: 11; dim: true; text: root.t("hint") }
              }

              Repeater {
                model: root.discovered
                Rectangle {
                  id: chip
                  required property var modelData
                  // On this screen. A widget that's on but hidden here
                  // shows dashed, so it's clear it lives on another screen.
                  readonly property bool on: { root.state; return root.shownOn(perScreen.screen, modelData.id) }
                  readonly property bool elsewhere: !on && root.isEnabled(modelData.id)
                  width: chipText.implicitWidth + 2 * Math.round(12 * root.s)
                  height: chipText.implicitHeight + 2 * Math.round(6 * root.s)
                  radius: height / 2
                  color: on ? Color.accent : "transparent"
                  border.width: 1
                  border.color: on ? Color.accent : elsewhere ? Util.alpha(Color.accent, 0.6) : Util.alpha(Color.popups.text, 0.35)
                  Label {
                    id: chipText
                    anchors.centerIn: parent
                    s: root.s
                    px: 12
                    strong: chip.on
                    color: chip.on ? Color.popups.background : chip.elsewhere ? Color.accent : Color.popups.text
                    text: (chip.on ? "✓ " : chip.elsewhere ? "◌ " : "+ ") + (chip.modelData.manifest.name || chip.modelData.id)
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setOnScreen(perScreen.screen, chip.modelData.id, !chip.on)
                  }
                }
              }

              Item { width: Math.round(6 * root.s); height: 1 }

              Repeater {
                model: (root.hasApp ? [{ key: "settings", act: function () { Quickshell.execDetached(["jaf-widgets", "--tab", "widgets"]); root.editing = false } }] : []).concat([
                  { key: "folder", act: function () { root.openFolder(); root.editing = false } },
                  { key: "reset", act: function () { root.resetLayout(perScreen.screen) } },
                  { key: "done", act: function () { root.editing = false } }
                ])
                Rectangle {
                  required property var modelData
                  width: btnText.implicitWidth + 2 * Math.round(12 * root.s)
                  height: btnText.implicitHeight + 2 * Math.round(6 * root.s)
                  radius: Math.min(Style.cornerRadius, height / 2)
                  color: btn.containsMouse ? Util.alpha(Color.popups.text, 0.1) : "transparent"
                  border.width: 1
                  border.color: modelData.key === "done" ? Color.accent : Util.alpha(Color.popups.text, 0.35)
                  Label {
                    id: btnText
                    anchors.centerIn: parent
                    s: root.s
                    px: 12
                    strong: modelData.key === "done"
                    color: modelData.key === "done" ? Color.accent : Color.popups.text
                    text: root.t(modelData.key)
                  }
                  MouseArea {
                    id: btn
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: modelData.act()
                  }
                }
              }
            }

            // Saved layouts: click one to switch to it; + saves this one.
            Flow {
              // As wide as its contents, up to the screen.
              readonly property real natural: { var w = 0, n = 0; for (var i = 0; i < children.length; ++i) if (children[i].visible && children[i].width > 0) { w += children[i].width; ++n } return w + Math.max(0, n - 1) * spacing }
              width: Math.min(bar.maxW, natural)
              spacing: Math.round(8 * root.s)
              Label {
                s: root.s
                px: 12
                text: root.t("layouts")
              }
              Repeater {
                model: root.savedLayouts
                Rectangle {
                  id: lay
                  required property string modelData
                  readonly property bool on: root.state.currentLayout === modelData
                  width: layText.implicitWidth + 2 * Math.round(12 * root.s)
                  height: layText.implicitHeight + 2 * Math.round(6 * root.s)
                  radius: height / 2
                  color: on ? Util.alpha(Color.accent, 0.18) : "transparent"
                  border.width: 1
                  border.color: on ? Color.accent : Util.alpha(Color.popups.text, 0.35)
                  Label {
                    id: layText
                    anchors.centerIn: parent
                    s: root.s
                    px: 12
                    color: lay.on ? Color.accent : Color.popups.text
                    text: lay.modelData
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.loadLayout(lay.modelData)
                  }
                }
              }
              Rectangle {
                width: saveText.implicitWidth + 2 * Math.round(12 * root.s)
                height: saveText.implicitHeight + 2 * Math.round(6 * root.s)
                radius: height / 2
                color: saveArea.containsMouse ? Util.alpha(Color.popups.text, 0.1) : "transparent"
                border.width: 1
                border.color: Util.alpha(Color.popups.text, 0.35)
                Label {
                  id: saveText
                  anchors.centerIn: parent
                  s: root.s
                  px: 12
                  text: root.state.currentLayout ? root.t("layout.update").arg(root.state.currentLayout) : root.t("layout.save")
                }
                MouseArea {
                  id: saveArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.saveLayout(root.state.currentLayout || root.freshLayoutName())
                }
              }
              Rectangle {
                visible: !!root.state.currentLayout
                width: newText.implicitWidth + 2 * Math.round(12 * root.s)
                height: newText.implicitHeight + 2 * Math.round(6 * root.s)
                radius: height / 2
                color: newArea.containsMouse ? Util.alpha(Color.popups.text, 0.1) : "transparent"
                border.width: 1
                border.color: Util.alpha(Color.popups.text, 0.35)
                Label { id: newText; anchors.centerIn: parent; s: root.s; px: 12; text: root.t("layout.saveNew") }
                MouseArea {
                  id: newArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: root.saveLayout(root.freshLayoutName())
                }
              }
              Label {
                s: root.s
                px: 11
                dim: true
                text: root.t("layout.hint")
              }
            }

            // The widgets as a whole.
            Flow {
              // As wide as its contents, up to the screen.
              readonly property real natural: { var w = 0, n = 0; for (var i = 0; i < children.length; ++i) if (children[i].visible && children[i].width > 0) { w += children[i].width; ++n } return w + Math.max(0, n - 1) * spacing }
              width: Math.min(bar.maxW, natural)
              spacing: Math.round(8 * root.s)
              Repeater {
                model: [
                  { key: "switch.shown", on: root.shown, act: function () { root.setShown(!root.shown) } },
                  { key: "switch.battery", on: root.hideOnBattery, act: function () { root.setFlag("hideOnBattery", !root.hideOnBattery) } }
                ]
                Rectangle {
                  id: sw
                  required property var modelData
                  width: swText.implicitWidth + 2 * Math.round(12 * root.s)
                  height: swText.implicitHeight + 2 * Math.round(6 * root.s)
                  radius: height / 2
                  color: modelData.on ? Util.alpha(Color.accent, 0.18) : "transparent"
                  border.width: 1
                  border.color: modelData.on ? Color.accent : Util.alpha(Color.popups.text, 0.35)
                  Label {
                    id: swText
                    anchors.centerIn: parent
                    s: root.s
                    px: 12
                    color: sw.modelData.on ? Color.accent : Color.popups.text
                    text: (sw.modelData.on ? "\u25cf " : "\u25cb ") + root.t(sw.modelData.key)
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sw.modelData.act()
                  }
                }
              }
              Item { width: Math.round(10 * root.s); height: 1 }

              Label {
                s: root.s
                px: 12
                text: root.t("frame")
              }
              Repeater {
                model: root.frameStyles
                Rectangle {
                  id: seg
                  required property string modelData
                  readonly property bool on: root.frame === modelData
                  width: segText.implicitWidth + 2 * Math.round(12 * root.s)
                  height: segText.implicitHeight + 2 * Math.round(6 * root.s)
                  radius: height / 2
                  color: on ? Color.accent : "transparent"
                  border.width: 1
                  border.color: on ? Color.accent : Util.alpha(Color.popups.text, 0.35)
                  Label {
                    id: segText
                    anchors.centerIn: parent
                    s: root.s
                    px: 12
                    strong: seg.on
                    color: seg.on ? Color.popups.background : Color.popups.text
                    text: root.t("frame." + seg.modelData)
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setFrame(seg.modelData)
                  }
                }
              }

              Item { width: Math.round(10 * root.s); height: 1 }

              Label {
                s: root.s
                px: 11
                dim: true
                text: !root.shown ? root.t("status.off")
                    : root.hideOnBattery && root.onBattery ? root.t("status.battery")
                    : root.t("status.on")
              }
            }
            }
          }
        }
      }
    }
  }
}
