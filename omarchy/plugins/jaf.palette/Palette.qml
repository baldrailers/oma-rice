import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Search.js" as Search

// Command palette core. It owns the search box, ranking and pick history,
// the result list, the preview pane, action lists and the confirm / text
// prompts. Everything you can find comes from providers: small plugins in
// providers/<id>/ (built in) and ~/.config/omarchy/extensions/palette/<id>/
// (yours), each a provider.json plus a Provider.qml, or a provider.json that
// names a shell command. PROVIDERS.md describes how to write one.
//
// Settings live in ~/.config/omarchy/extensions/jaf-palette.json and apply
// on save; its "providers" section turns providers off or passes them
// settings.
Item {
  id: root

  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  readonly property var appLibrary: root.shell ? root.shell.appLibrary : null
  readonly property string pluginId: (root.manifest && root.manifest.id) || "jaf.palette"
  readonly property string home: Quickshell.env("HOME")
  readonly property string pluginDir: String(Qt.resolvedUrl(".")).replace(/^file:\/\//, "").replace(/\/$/, "")
  readonly property string userProviderDir: home + "/.config/omarchy/extensions/palette"
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/jaf/palette"
  readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/jaf/palette"
  readonly property string configPath: home + "/.config/omarchy/extensions/jaf-palette.json"
  property int maxResults: 60
  property int maxVisibleRows: 8

  property bool opened: false
  property string filterText: ""
  property int selectedIndex: 0
  // Hover only moves the selection once the pointer really moves, so a
  // cursor resting where the card opens doesn't steal it from the keyboard.
  property bool pointerArmed: false
  property var pointerOrigin: null

  property var results: []
  // How the current text routes: { provider, id, q, raw } (provider null for
  // a plain search across everything).
  property var route: ({ provider: null, id: "", q: "", raw: "" })
  property bool previewForced: false

  // Loaded providers in load order: { id, manifest, obj, dir, stamp }.
  property var providers: []
  property var providerById: ({})
  // Every provider found on disk, loaded or turned off: { id, manifest, dir,
  // user, enabled, replaces }.
  property var discovered: []
  property bool scanning: false

  property var config: ({})
  property var history: Search.emptyHistory()

  // Rows marked for a batch action (multiSelect providers), by markKey.
  property var marked: ({})
  property int markedCount: 0
  // A yes/no question in the header ({ text, run }); Enter runs it.
  property var confirmPending: null
  // A line of text asked for in the header ({ prompt, text, path, hint,
  // submit }). With `path`, the list suggests folders and Tab completes them.
  property var inputPending: null
  // Set while the action list for one row is showing instead of results.
  property var actionRow: null
  property var actionList: []

  readonly property var selectedRow: root.selectedIndex >= 0 && root.selectedIndex < root.results.length ? root.results[root.selectedIndex] : null
  // Providers with selectionChanged(row) hear which row the cursor is on (the
  // row whose actions are showing, null during a question or with nothing),
  // e.g. for a live preview.
  function notifySelection() {
    var row = root.opened && !root.inputPending ? (root.actionRow || root.selectedRow) : null
    root.eachProvider(function(p) { if (typeof p.obj.selectionChanged === "function") p.obj.selectionChanged(row) })
  }
  // (onSelectedRowChanged, with the side preview below, also calls it.)
  onActionRowChanged: root.notifySelection()
  onInputPendingChanged: root.notifySelection()
  // The side preview: open in modes made of previewable rows (a provider with
  // "preview": "always", or a result that asks for it) so the card keeps its
  // width as you move; elsewhere only while the selected row has a preview.
  readonly property bool previewMode: {
    if (root.actionRow || root.inputPending || root.results.length === 0) return false
    if (root.previewForced) return true
    return !!(root.selectedRow && root.selectedRow.previewKind)
  }
  // Wide enough for ~70 columns of code in foot's font; narrower screens
  // get what's left beside the list.
  property int previewWidth: Style.space(620)
  property string previewImage: ""
  property string previewText: ""
  property string previewNote: ""
  property bool previewWrap: true
  property string previewPath: ""
  // Highlighted code (rich text) when bat recognised the language.
  property string previewRich: ""
  // previewKind "article": a picture, a headline, a dim byline and prose.
  property bool previewArticle: false
  property string previewTitle: ""
  property string previewMeta: ""
  property string previewBody: ""
  property var previewCommand: []
  // The current theme's colors.toml, for highlighting and providers.
  property var themeColors: ({})
  // The preview's code font is foot's (font=Family:size=N in foot.ini), at
  // "previewFontSize" points from the settings file (10 by default).
  property string codeFontFamily: "monospace"
  readonly property real codePointSize: root.config.previewFontSize > 0 ? root.config.previewFontSize : 10
  // "iconTint" from the settings file: app icons "mono" (greyscale, the
  // default, matching jaf.dock), "accent" (the theme's accent) or "off".
  readonly property string iconTint: ["mono", "accent", "off"].indexOf(root.config.iconTint) >= 0 ? root.config.iconTint : "mono"

  // [menu] surface tokens, so themes that style the menu style this too.
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var menuBorderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  // "windowBorder": true in the settings draws the card's edge like the
  // focused window's: Hyprland's live col.active_border (colours and angle)
  // and border_size, read on every open. Otherwise it's the [menu] border.
  readonly property bool windowBorder: root.config.windowBorder === true
  property var windowBorderSpec: null
  property var borderSpec: windowBorder && windowBorderSpec ? windowBorderSpec : menuBorderSpec
  // Stroke colours for the cut card's edge: two or more for a gradient.
  readonly property var borderColors: borderSpec.gradient && borderSpec.gradient.enabled
    ? borderSpec.gradient.colors : [Border.color(borderSpec), Border.color(borderSpec)]
  property color scrim: Commons.Color.menu.scrim
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  property color selectedBorder: Commons.Color.menu.selectedBorder
  property color accent: Commons.Color.accent
  property var selectedBorderSpec: Border.surfaceSpec("menu", "selected-border", selectedBorder, 0)
  readonly property int cornerRadius: Style.cornerRadius
  // While the windows cut their corners (bin/jaf-window-shape), the card
  // takes the same shape.
  property bool cutCard: false
  readonly property real cardCut: Style.space(20)
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding
  property int headerHeight: Math.max(Style.space(38), Style.font.title + Style.spacing.controlPaddingY * 2)
  property int footerHeight: Style.font.caption + Style.space(6)
  property int contentSpacing: Style.spacing.md
  property int rowHeight: Math.max(Style.space(54), Style.font.heading + Style.font.bodySmall + Style.spacing.rowPaddingX * 2)
  property int rowSpacing: Style.spacing.xs
  property int sectionHeight: Style.font.caption + Style.space(12)
  property int cardWidth: Math.min(Style.space(640), panel.width - Style.gapsOut * 2)

  // ------------------------------------------------------------------
  // Lifecycle (called by the shell on summon / hide) and IPC
  // ------------------------------------------------------------------

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }

    root.selectedIndex = 0
    root.actionRow = null
    root.inputPending = null
    root.clearMarks()
    root.pointerArmed = false
    root.pointerOrigin = null
    root.opened = true
    themeColorsFile.reload()
    if (root.windowBorder) windowBorderProc.running = true
    // Changed or new providers load now; the list refreshes when they land.
    root.scanProviders()
    // Folder listings from an earlier open are shown at once but relisted.
    var listings = root.listings
    for (var dir in listings) listings[dir].at = 0
    root.eachProvider(function(p) { if (typeof p.obj.opened === "function") p.obj.opened() })
    root.setFilter(String(payload.query || ""))
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    root.filterText = ""
    root.route = ({ provider: null, id: "", q: "", raw: "" })
    root.actionRow = null
    root.inputPending = null
    root.clearMarks()
    root.eachProvider(function(p) { if (typeof p.obj.closed === "function") p.obj.closed() })
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function") root.shell.hide(root.pluginId)
  }

  function ping() { return "ok" }

  // Runs the top result for a query without showing the palette:
  //   omarchy-shell shell call jaf.palette run '#show time'
  function run(query) {
    root.setFilter(String(query || ""))
    var top = root.results.length > 0 ? root.results[0].label : ""
    root.activateIndex(0, false)
    return top || "no match"
  }

  // The top results for a query, without running anything:
  //   omarchy-shell shell call jaf.palette peek 'kill foot'
  function peek(query) {
    root.setFilter(String(query || ""))
    return JSON.stringify(root.results.slice(0, 5).map(function(r) { return r.label + (r.pid ? " (" + r.pid + ")" : "") }))
  }

  // Top results with their provider and score, for debugging ranking.
  function peekScores(query) {
    root.setFilter(String(query || ""))
    var now = Date.now()
    return JSON.stringify(root.results.slice(0, 8).map(function(r) {
      return r.provider + ":" + r.label + " = " + Math.round(Search.matchScore(root.route.q, r) + root.biasOf(r) + (Number(r.boost) || 0) + Search.historyBoost(root.history, r.key, root.route.q, now))
    }))
  }

  // The → actions of the top result for a query.
  function peekActions(query) {
    root.setFilter(String(query || ""))
    var row = root.results[0]
    return JSON.stringify(row ? root.actionsFor(row).map(function(a) { return a.label }) : [])
  }

  // Loaded providers, for checking a new one was picked up. Pass "stamps"
  // to see the file time each was loaded at.
  function listProviders(what) {
    return JSON.stringify(root.providers.map(function(p) { return p.id + (p.user ? " (yours)" : "") + (what === "stamps" ? " @" + p.stamp : "") }))
  }

  Component.onCompleted: root.scanProviders()

  // ------------------------------------------------------------------
  // Providers
  // ------------------------------------------------------------------

  function eachProvider(fn) {
    for (var i = 0; i < root.providers.length; i++) if (root.providers[i].obj) fn(root.providers[i])
  }

  function providerObj(id) {
    var p = root.providerById[id]
    return p ? p.obj : null
  }

  function providerOf(row) {
    return row ? root.providerObj(row.provider) : null
  }

  function providerSettings(id) {
    var all = root.config.providers || {}
    return all[id] && typeof all[id] === "object" ? all[id] : ({})
  }

  // Lists provider folders with their newest file time, so a changed one
  // reloads. Built-ins come first; a provider of yours with the same id
  // replaces the built-in.
  function scanProviders() {
    if (scanProc.running) return
    scanProc.running = true
  }

  function loadScan(raw) {
    var found = []
    var lines = String(raw || "").split("\n")
    for (var i = 0; i + 1 < lines.length; i += 2) {
      var head = lines[i].split("\t")
      if (head[0] !== "P" || head.length < 5) continue
      var m = null
      try { m = JSON.parse(lines[i + 1]) } catch (e) { console.warn("jaf.palette: bad provider.json in " + head[1] + ": " + e); continue }
      if (!m || !m.id) continue
      found.push({ id: String(m.id), manifest: m, dir: head[1].replace(/\/$/, ""), stamp: head[2], user: head[3] === "user", loadDir: head[4] })
    }
    // Later entries (yours) win over built-ins with the same id.
    var byId = ({})
    var order = []
    var replaced = ({})
    found.forEach(function(f) { if (!byId[f.id]) order.push(f.id); else replaced[f.id] = true; byId[f.id] = f })
    root.discovered = order.map(function(id) {
      var f = byId[id]
      return { id: id, manifest: f.manifest, dir: f.dir, user: f.user, replaces: !!replaced[id],
               enabled: root.providerSettings(id).enabled !== false }
    })

    var next = []
    var nextById = ({})
    var changed = false
    order.forEach(function(id) {
      var f = byId[id]
      var settings = root.providerSettings(id)
      var old = root.providerById[id]
      if (settings.enabled === false) return
      if (old && old.obj && old.stamp === f.stamp && old.dir === f.dir) {
        next.push(old); nextById[id] = old; return
      }
      var obj = root.instantiate(f, settings)
      changed = true
      if (!obj) return
      if (root.opened && typeof obj.opened === "function") obj.opened()
      var entry = { id: id, manifest: f.manifest, obj: obj, dir: f.dir, stamp: f.stamp, user: f.user }
      next.push(entry); nextById[id] = entry
    })
    // Replaced, turned off or gone from disk: drop the old instance.
    for (var id in root.providerById) {
      var was = root.providerById[id]
      if (was.obj && (!nextById[id] || nextById[id] !== was)) { was.obj.destroy(); changed = true }
    }
    root.providers = next
    root.providerById = nextById
    if (changed && root.opened) root.rebuildDisplay()
  }

  function instantiate(f, settings) {
    // Loaded from the scan's copy (a path named after the file times): the
    // engine caches compiled files by path, so an edited provider must come
    // from a new one to be read afresh.
    var file = f.manifest.command ? root.pluginDir + "/CommandProvider.qml" : f.loadDir + "/" + (f.manifest.entry || "Provider.qml")
    var comp = Qt.createComponent(Util.fileUrl(file))
    if (comp.status !== Component.Ready) {
      console.warn("jaf.palette: provider " + f.id + " failed to load: " + comp.errorString())
      return null
    }
    var obj = comp.createObject(root, { palette: api, manifest: f.manifest, settings: settings, dir: f.dir })
    if (!obj) console.warn("jaf.palette: provider " + f.id + " failed to start")
    return obj
  }

  // ------------------------------------------------------------------
  // Settings, foot's font, theme colours
  // ------------------------------------------------------------------

  // JSONC: whole-line // comments and trailing commas are allowed.
  function stripJsonc(raw) {
    return String(raw || "").replace(/^\s*\/\/[^\n]*(\n|$)/gm, "").replace(/,(\s*[}\]])/g, "$1")
  }

  // hyprctl's two answers, one JSON object per line: the active border
  // ("ff000000 ffd71921 45deg", or one colour) and border_size.
  function applyWindowBorder(raw) {
    var lines = String(raw || "").split("\n").filter(function(l) { return l.trim().length > 0 })
    var grad = "", width = 0
    for (var i = 0; i < lines.length; i++) {
      var o = null
      try { o = JSON.parse(lines[i]) } catch (e) { continue }
      if (o.option === "general:col.active_border") grad = String(o.gradient || o.str || "")
      else if (o.option === "general:border_size") width = Number(o.int) || 0
    }
    var colors = [], angle = 0
    var parts = grad.trim().split(/\s+/)
    for (var j = 0; j < parts.length; j++) {
      var m = parts[j].match(/^(?:0x)?([0-9a-fA-F]{8})$/)
      if (m) colors.push(Qt.color("#" + m[1]))
      else if (/^-?\d+(\.\d+)?deg$/.test(parts[j])) angle = Number(parts[j].replace(/deg$/, ""))
    }
    if (colors.length === 0 || width <= 0) { root.windowBorderSpec = null; return }
    var spec = Border.flat(colors[0], width)
    spec.gradient = { colors: colors, angle: angle, enabled: colors.length > 1 }
    root.windowBorderSpec = spec
  }

  function applyConfig(raw) {
    var next = ({})
    try { next = JSON.parse(root.stripJsonc(raw)) || ({}) }
    catch (e) { console.warn("jaf.palette: can't read " + root.configPath + ": " + e) }
    root.config = next
    root.maxVisibleRows = next.maxVisibleRows > 0 ? Math.round(next.maxVisibleRows) : 8
    if (next.windowBorder === true) windowBorderProc.running = true
    root.eachProvider(function(p) { p.obj.settings = root.providerSettings(p.id) })
    // Turning a provider on or off takes a rescan.
    root.scanProviders()
    if (root.opened) root.rebuildDisplay()
  }

  function applyFootConfig(raw) {
    var m = /^\s*font\s*=\s*([^:,\n]+)(?::[^\n]*?size=([\d.]+))?/m.exec(String(raw || ""))
    root.codeFontFamily = m ? m[1].trim() : "monospace"
  }

  function applyThemeColors(raw) {
    var colors = ({})
    var re = /^([a-z_]+)\s*=\s*"(#[0-9a-fA-F]{6})"/gm
    var m
    while ((m = re.exec(String(raw || ""))) !== null) colors[m[1]] = m[2]
    root.themeColors = colors
  }

  // A word at the start of a search that the config expands, e.g.
  // "gh omarchy" → "?site:github.com omarchy".
  function expandAlias(text) {
    var aliases = root.config.aliases
    if (!aliases) return text
    var space = text.indexOf(" ")
    var head = space < 0 ? text : text.substring(0, space)
    if (!aliases.hasOwnProperty(head) || typeof aliases[head] !== "string") return text
    return aliases[head] + (space < 0 ? "" : text.substring(space))
  }

  // ------------------------------------------------------------------
  // Routing and results
  // ------------------------------------------------------------------

  // Which provider the text belongs to: a trigger word ("kill foot") or a
  // prefix ("@foot"), else everyone. Longer prefixes are tried first.
  function parseRoute(text) {
    text = root.expandAlias(String(text || ""))
    var best = null
    for (var i = 0; i < root.providers.length; i++) {
      var p = root.providers[i]
      var m = p.manifest
      var words = Array.isArray(m.words) ? m.words : []
      for (var w = 0; w < words.length; w++) {
        var re = new RegExp("^" + String(words[w]).replace(/[.*+?^${}()|[\]\\]/g, "\\$&") + "(?:\\s+([\\s\\S]*))?$", "i")
        var wm = re.exec(text)
        if (wm) return { provider: p.obj, id: p.id, q: String(wm[1] || "").trim(), raw: String(wm[1] || "") }
      }
      var prefix = typeof m.prefix === "string" ? m.prefix : ""
      if (prefix && text.indexOf(prefix) === 0 && (!best || prefix.length > best.prefix.length)) best = { p: p, prefix: prefix }
    }
    if (best) {
      var raw = text.substring(best.prefix.length)
      return { provider: best.p.obj, id: best.p.id, q: raw.trim(), raw: raw }
    }
    return { provider: null, id: "", q: text.trim(), raw: text }
  }

  // Rows come from providers as plain objects; the core tags them with their
  // provider and the text it matches on, once.
  function adopt(rows, id) {
    if (!rows) return []
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      if (!r) continue
      if (!r.provider) r.provider = id
      if (r.labelLower === undefined) Search.indexRow(r)
    }
    return rows
  }

  function biasOf(row) {
    var p = root.providerById[row.provider]
    return (p && Number(p.manifest.bias)) || 0
  }

  function rankRows(rows, q, now) {
    var scored = []
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      if (!row) continue
      var match = Search.matchScore(q, row)
      if (match < 0) continue
      var score = match + root.biasOf(row) + (Number(row.boost) || 0) + Search.historyBoost(root.history, row.key, q, now)
      scored.push({ row: row, score: score, bias: root.biasOf(row), at: i })
    }
    // Ties go by label, then by the provider's weight, then by position, so
    // the order never depends on how the engine sorts equal items.
    scored.sort(function(a, b) {
      if (b.score !== a.score) return b.score - a.score
      if (a.row.labelLower !== b.row.labelLower) return a.row.labelLower < b.row.labelLower ? -1 : 1
      if (b.bias !== a.bias) return b.bias - a.bias
      return a.at - b.at
    })
    var out = []
    for (var j = 0; j < scored.length && j < root.maxResults; j++) out.push(scored[j].row)
    return out
  }

  function withSection(rows, section) {
    return rows.map(function(row) {
      var copy = {}
      for (var k in row) copy[k] = row[k]
      copy.section = section
      return copy
    })
  }

  function orderOf(id) {
    var p = root.providerById[id]
    return p && p.manifest.order !== undefined ? Number(p.manifest.order) : 1000
  }

  // A provider's query() may answer with an array, or with
  // { rows, exclusive, preview }; null means "nothing special".
  function normalizeAnswer(answer) {
    if (!answer) return { rows: [] }
    if (Array.isArray(answer)) return { rows: answer }
    return { rows: answer.rows || [], exclusive: !!answer.exclusive, preview: !!answer.preview }
  }

  function buildResults() {
    var r = root.parseRoute(root.filterText)
    root.route = r
    root.previewForced = false
    var q = r.q
    var now = Date.now()

    // One provider's own mode ("@", "kill", "/" …).
    if (r.provider) {
      var p = root.providerById[r.id]
      root.previewForced = p.manifest.preview === "always"
      var own = typeof r.provider.query === "function" ? r.provider.query(q, { mode: "prefix", raw: r.raw }) : null
      if (own) {
        var ans = root.normalizeAnswer(own)
        return root.adopt(ans.rows, r.id)
      }
      var rows = root.adopt(r.provider.rows || [], r.id)
      return q ? root.rankRows(rows, q, now) : rows.slice(0, 300)
    }

    // Nothing typed: each provider's home sections and what you use most.
    if (!q) {
      var sections = [{ order: 50, name: "Recent", rows: root.recentRows(now) }]
      root.eachProvider(function(pp) {
        if (typeof pp.obj.home !== "function") return
        var hs = pp.obj.home() || []
        hs.forEach(function(h) { sections.push({ order: h.order !== undefined ? h.order : 100, name: h.section || "", rows: root.adopt(h.rows || [], pp.id) }) })
      })
      sections.sort(function(a, b) { return a.order - b.order })
      var home = []
      sections.forEach(function(s) { home = home.concat(root.withSection(s.rows, s.name)) })
      return home
    }

    // A plain search: ask every provider, rank everything together.
    var pinned = []
    var candidates = []
    var fallback = []
    var exclusive = null
    root.eachProvider(function(pp) {
      if (exclusive) return
      if (typeof pp.obj.query === "function") {
        var a = root.normalizeAnswer(pp.obj.query(q, { mode: "all", raw: r.raw }))
        root.adopt(a.rows, pp.id)
        if (a.exclusive) { exclusive = a; return }
        a.rows.forEach(function(row) {
          if (row.pinned) pinned.push(row)
          else if (row.fallback) fallback.push(row)
          else candidates.push(row)
        })
      }
      if (pp.manifest.searchAll !== false && pp.obj.rows) candidates = candidates.concat(root.adopt(pp.obj.rows, pp.id))
    })
    if (exclusive) {
      root.previewForced = exclusive.preview
      return exclusive.rows
    }
    // A row can stand in for others (a window command for the keybinding it
    // runs): those leave the list.
    var superseded = ({})
    pinned.concat(candidates).forEach(function(row) {
      (row.supersedes || []).forEach(function(k) { superseded[k] = true })
    })
    candidates = candidates.filter(function(row) { return !row.key || !superseded[row.key] })
    pinned.sort(function(a, b) { return root.orderOf(a.provider) - root.orderOf(b.provider) })
    return pinned.concat(root.rankRows(candidates, q, now), fallback)
  }

  // The rows you pick most, for the empty palette (windows excluded: they
  // have their own section).
  function recentRows(now) {
    var byKey = ({})
    root.eachProvider(function(pp) {
      if (pp.manifest.recent === false) return
      root.adopt(pp.obj.rows || [], pp.id).forEach(function(row) { if (row.key && !byKey[row.key]) byKey[row.key] = row })
    })
    var out = []
    var keys = Search.recentKeys(root.history, now, 30)
    for (var j = 0; j < keys.length && out.length < 6; j++) if (byKey[keys[j]]) out.push(byKey[keys[j]])
    return out
  }

  property bool rebuildQueued: false
  function scheduleRebuild() {
    if (!root.opened || root.rebuildQueued) return
    root.rebuildQueued = true
    Qt.callLater(function() {
      root.rebuildQueued = false
      if (!root.opened) return
      var keep = root.selectedIndex
      root.rebuildDisplay()
      // Async data shouldn't yank the selection back to the top.
      if (keep < root.results.length) root.selectedIndex = keep
      root.skipSelect()
    })
  }

  function rebuildDisplay() {
    var rows = root.actionRow ? root.actionDisplayRows() : (root.inputPending ? root.inputRows() : root.buildResults())
    root.results = rows
    var hl = root.actionRow || root.inputPending ? "" : root.route.q
    displayModel.clear()
    for (var i = 0; i < rows.length; i++) {
      var row = rows[i]
      displayModel.append({
        label: String(row.label || ""),
        labelMarkup: hl ? Search.highlightMarkup(String(row.label || ""), hl) : Search.escapeHtml(String(row.label || "")),
        detail: String(row.detail || ""),
        icon: String(row.icon || ""),
        iconFont: String(row.iconFont || ""),
        appIcon: String(row.appIcon || ""),
        source: String(row.provider || ""),
        tag: String(row.tag || ""),
        section: String(row.section || ""),
        marked: !!(row.markKey && root.marked[row.markKey])
      })
    }
    if (root.selectedIndex >= rows.length) root.selectedIndex = Math.max(0, rows.length - 1)
    Qt.callLater(function() {
      if (displayModel.count > 0) resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
    })
  }

  function setFilter(text) {
    var nextRoute = root.parseRoute(text)
    if (root.markedCount > 0 && nextRoute.id !== root.route.id) root.clearMarks()
    // Entering a provider's own mode is its cue to refresh ("kill" lists
    // processes as you get there).
    if (nextRoute.provider && nextRoute.id !== root.route.id && typeof nextRoute.provider.entered === "function")
      nextRoute.provider.entered()
    root.filterText = text
    root.selectedIndex = 0
    root.rebuildDisplay()
    root.skipSelect()
  }

  // Start on the first real row rather than one marked skipSelect (a
  // folder's ".."), so Tab goes further in, not straight back out.
  function skipSelect() {
    if (root.selectedIndex === 0 && root.results.length > 1 && root.results[0].skipSelect) root.selectedIndex = 1
  }

  function select(delta) {
    if (displayModel.count === 0) return
    root.selectedIndex = (root.selectedIndex + delta + displayModel.count) % displayModel.count
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  function selectClamped(delta) {
    if (displayModel.count === 0) return
    root.selectedIndex = Math.max(0, Math.min(displayModel.count - 1, root.selectedIndex + delta))
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)
  }

  // Tab: the selected row's provider may turn it into a new query (a folder
  // becomes its listing).
  function completeSelected() {
    var row = root.results[root.selectedIndex]
    var p = root.providerOf(row)
    if (!p || typeof p.complete !== "function") return false
    var next = p.complete(row)
    if (typeof next !== "string") return false
    root.setFilter(next)
    return true
  }

  // ←: the current mode's provider may step back (up a folder).
  function goBack() {
    var p = root.route.provider
    if (!p || typeof p.back !== "function") return false
    var next = p.back(root.route.raw)
    if (typeof next !== "string") return false
    root.setFilter(next)
    return true
  }

  // The line under the list: what the keys do here, or the prefixes.
  function footerText() {
    if (root.confirmPending) return "Enter confirm   Esc cancel"
    if (root.inputPending) return root.inputPending.path ? "Tab into folder   Enter confirm   Esc cancel"
      : root.inputPending.choices ? "Type to filter   Tab fill in   Enter choose   Esc cancel" : "Enter confirm   Esc cancel"
    if (root.actionRow) return "Enter run   ← back"
    var p = root.route.provider
    if (p && root.inMarkMode())
      return (root.markedCount > 0 ? root.markedCount + " selected   " : "") + "Ctrl+Space mark   Ctrl+A mark all   Del remove   → actions"
    if (p && typeof p.hint === "function") { var h = p.hint(root.route.q, root.route.raw); if (h) return h }
    var withPrefix = root.providers.filter(function(x) { return x.manifest.prefix && x.manifest.hint })
    withPrefix.sort(function(a, b) { return root.orderOf(a.id) - root.orderOf(b.id) })
    return withPrefix.map(function(x) { return x.manifest.prefix + " " + x.manifest.hint }).join("  ") + "   → actions"
  }

  // ------------------------------------------------------------------
  // Activation
  // ------------------------------------------------------------------

  function remember(row) {
    if (!row.key) return
    root.history = Search.recordPick(root.history, row.key, row.label, root.route.q, Date.now())
    historyFile.setText(JSON.stringify(root.history) + "\n")
  }

  // Everything a row can do, primary first. Enter runs the first, Ctrl+Enter
  // the second, → lists them all. `keep` leaves the palette open.
  function actionsFor(row) {
    var p = root.providerOf(row)
    if (!p) return []
    if (root.markedCount > 0 && root.inMarkMode() && typeof p.markedActions === "function")
      return p.markedActions(root.markedRows()) || []
    var acts = typeof p.actions === "function" ? (p.actions(row) || []) : []
    // Other providers may add actions to this row (wallpapers adds "Set as
    // wallpaper" to image files). They come after the row's own, or right
    // after its first (Enter) action when marked `early`.
    var early = []
    var late = []
    root.eachProvider(function(other) {
      if (other.obj === p || typeof other.obj.extraActions !== "function") return
      ;(other.obj.extraActions(row) || []).forEach(function(a) { (a.early ? early : late).push(a) })
    })
    return acts.slice(0, 1).concat(early, acts.slice(1), late)
  }

  function actionDisplayRows() {
    return root.actionList.map(function(a, i) {
      return { label: a.label, detail: "", icon: a.icon, provider: "", tag: i === 0 ? "Enter" : (i === 1 ? "Ctrl+Enter" : "") }
    })
  }

  function openActions(index) {
    if (root.actionRow || index < 0 || index >= root.results.length) return
    var row = root.results[index]
    var acts = root.actionsFor(row)
    if (acts.length === 0) return
    root.actionRow = row
    root.actionList = acts
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  function closeActions() {
    if (!root.actionRow) return
    var row = root.actionRow
    root.actionRow = null
    root.actionList = []
    root.rebuildDisplay()
    var at = root.results.indexOf(row)
    root.selectedIndex = at >= 0 ? at : 0
  }

  function runAction(row, action) {
    if (!action) return
    if (action.keep) {
      action.run()
      if (root.actionRow) root.closeActions()
      else root.rebuildDisplay()
      return
    }
    root.remember(row)
    root.dismiss()
    action.run()
  }

  function activateIndex(index, alternate) {
    if (index < 0 || index >= root.results.length) return
    if (root.actionRow) {
      root.runAction(root.actionRow, root.actionList[index])
      return
    }
    var row = root.results[index]
    var acts = root.actionsFor(row)
    root.runAction(row, alternate && acts.length > 1 ? acts[1] : acts[0])
  }

  // ------------------------------------------------------------------
  // Marking rows for batch actions (providers with "multiSelect": true)
  // ------------------------------------------------------------------

  function inMarkMode() {
    if (root.actionRow || !root.route.provider) return false
    var p = root.providerById[root.route.id]
    return !!(p && p.manifest.multiSelect)
  }

  function markedRows() {
    var p = root.route.provider
    var all = p && typeof p.markable === "function" ? p.markable() : root.results
    return all.filter(function(r) { return r.markKey && root.marked[r.markKey] })
  }

  function clearMarks() {
    root.marked = ({})
    root.markedCount = 0
    root.confirmPending = null
    for (var i = 0; i < displayModel.count; i++) displayModel.setProperty(i, "marked", false)
  }

  function setMarked(index, on) {
    var row = root.results[index]
    if (!row || !row.markKey || !!root.marked[row.markKey] === on) return
    var next = ({})
    for (var k in root.marked) next[k] = true
    if (on) next[row.markKey] = true
    else delete next[row.markKey]
    root.marked = next
    root.markedCount = Object.keys(next).length
    displayModel.setProperty(index, "marked", on)
  }

  function toggleMark(index) {
    var row = root.results[index]
    if (row && row.markKey) root.setMarked(index, !root.marked[row.markKey])
  }

  // Ctrl+A: mark every row shown, or unmark them if all are.
  function toggleMarkAll() {
    var all = root.results.length > 0
    for (var i = 0; i < root.results.length; i++)
      if (!root.marked[root.results[i].markKey]) { all = false; break }
    for (var j = 0; j < root.results.length; j++) root.setMarked(j, !all)
  }

  // Delete: the marked rows, or the selected one. More than one asks first.
  function requestRemove() {
    var p = root.route.provider
    if (!p || typeof p.remove !== "function") return
    var rows = root.markedCount > 0 ? root.markedRows() : []
    if (!rows.length) {
      var row = root.results[root.selectedIndex]
      if (!row || !row.markKey) return
      rows = [row]
    }
    var doIt = function() { p.remove(rows); root.clearMarks() }
    if (rows.length === 1) { doIt(); return }
    var text = typeof p.removeQuestion === "function" ? p.removeQuestion(rows.length) : "Remove " + rows.length + " items?"
    root.askConfirm(text, doIt)
  }

  // ------------------------------------------------------------------
  // Prompts
  // ------------------------------------------------------------------

  function askConfirm(text, run) {
    root.confirmPending = { text: text, run: run }
  }

  function askInput(prompt, initial, opts, submit) {
    var o = opts || {}
    // choices: [{ label, value, detail, icon }] (or plain strings) offered
    // as you type; Tab fills in the selected one, Enter submits its value.
    var choices = Array.isArray(o.choices) ? o.choices.map(function(c) {
      return typeof c === "string" ? { label: c, value: c } : c
    }) : null
    root.inputPending = { prompt: prompt, text: String(initial || ""), path: !!o.path, choices: choices, hint: o.hint || "", submit: submit }
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  function setInputText(text) {
    var next = {}
    for (var k in root.inputPending) next[k] = root.inputPending[k]
    next.text = text
    root.inputPending = next
    root.selectedIndex = 0
    root.rebuildDisplay()
  }

  function closeInput() {
    root.inputPending = null
    root.setFilter(root.filterText)
  }

  // Folder suggestions under the destination being typed.
  function inputRows() {
    var inp = root.inputPending
    if (inp.choices) {
      var rows = inp.choices.map(function(c) {
        return { key: "", provider: "", label: String(c.label), detail: c.detail || "", keywords: c.keywords || "",
                 icon: c.icon || "", tag: c.tag || "", value: c.value !== undefined ? c.value : c.label, choice: true }
      })
      root.adopt(rows, "")
      return inp.text.trim() ? root.rankRows(rows, inp.text, Date.now()) : rows
    }
    if (!inp.path) return []
    var full = root.expandPath(inp.text, root.home)
    var cut = full.lastIndexOf("/")
    var dir = full.substring(0, cut) || "/"
    var prefix = full.substring(cut + 1).toLowerCase()
    var listing = root.folder(dir)
    if (!listing) return []
    return listing.entries.filter(function(e) {
      return e.isDir && (prefix.charAt(0) === "." || e.name.charAt(0) !== ".") && e.name.toLowerCase().indexOf(prefix) === 0
    }).map(function(e) {
      var path = root.joinPath(dir, e.name)
      return Search.indexRow({ key: "", provider: "", label: e.name, detail: "Tab to go in", keywords: "", icon: "", tag: "Folder", path: path, isDir: true })
    })
  }

  // ------------------------------------------------------------------
  // Folder listings, shared by the file browser and path prompts
  // ------------------------------------------------------------------

  property var listings: ({})       // dir → { entries, error, at }
  property var listingWaiters: ({}) // dir → [callbacks]
  property var listingQueue: []

  function cachedListing(dir) {
    return root.listings[dir] || null
  }

  // A folder's listing for drawing results: the cached one at once (null the
  // first time), refreshed in the background when missing or a few seconds
  // old; the results redraw when it lands.
  function folder(dir) {
    var cached = root.listings[dir] || null
    if (!cached || Date.now() - cached.at > 3000) root.listFolder(dir, function() { root.scheduleRebuild() }, true)
    return cached
  }

  // Lists a folder (dotfiles included, folders first, newest first) and calls back with
  // { entries: [{ name, isDir }], error }. `force` skips the cache.
  function listFolder(dir, callback, force) {
    if (!force && root.listings[dir]) { if (callback) callback(root.listings[dir]); return }
    // Already being listed: just wait for it.
    var waiters = root.listingWaiters
    if (!waiters[dir]) waiters[dir] = []
    if (callback) waiters[dir].push(callback)
    root.listingWaiters = waiters
    if (root.listingQueue.indexOf(dir) < 0) root.listingQueue = root.listingQueue.concat([dir])
    root.nextListing()
  }

  function nextListing() {
    if (listProc.running || root.listingQueue.length === 0) return
    var dir = root.listingQueue[0]
    root.listingQueue = root.listingQueue.slice(1)
    listProc.dir = dir
    listProc.running = true
  }

  function loadListing(raw, dir) {
    var lines = String(raw || "").split("\n")
    var result = lines[0] !== "OK"
      ? { entries: [], error: "Can't open " + root.tildePath(dir), at: Date.now() }
      : { entries: lines.slice(1).filter(function(l) { return l }).map(function(l) {
          return { name: l.replace(/\/$/, ""), isDir: l.charAt(l.length - 1) === "/" }
        }), error: "", at: Date.now() }
    var all = root.listings
    all[dir] = result
    root.listings = all
    var waiters = root.listingWaiters[dir] || []
    var w = root.listingWaiters
    delete w[dir]
    root.listingWaiters = w
    waiters.forEach(function(cb) { cb(result) })
    Qt.callLater(root.nextListing)
  }

  // ------------------------------------------------------------------
  // Preview of the selected row
  // ------------------------------------------------------------------

  onSelectedRowChanged: { root.updatePreview(); root.notifySelection() }

  function updatePreview() {
    var row = root.actionRow ? null : root.selectedRow
    root.previewImage = ""
    root.previewText = ""
    root.previewNote = ""
    root.previewPath = ""
    root.previewRich = ""
    root.previewArticle = false
    root.previewTitle = ""
    root.previewMeta = ""
    root.previewBody = ""
    previewDelay.stop()
    if (!row || !row.previewKind) return
    if (row.previewKind === "article") {
      root.previewArticle = true
      root.previewImage = row.preview || ""
      root.previewTitle = String(row.previewTitle || row.label || "").substring(0, 400)
      root.previewMeta = String(row.previewMeta || "").substring(0, 400)
      root.previewBody = String(row.previewBody || "").substring(0, 6000)
    } else if (row.previewKind === "image" || row.previewKind === "theme") {
      root.previewImage = row.preview || ""
    } else if (row.previewKind === "text") {
      root.previewText = String(row.previewText || "").substring(0, 20000)
      root.previewWrap = true
      // Code shows plain at once, highlighted once bat answers.
      var lang = row.language || (row.highlight ? Search.guessLanguage(row.previewText) : "")
      if (lang) {
        root.previewNote = lang
        root.previewPath = "text:" + (row.markKey || row.label)
        root.previewCommand = ["bash", "-c",
          "echo \"TEXT $1\"; printf '%s' \"$2\" | bat --color=always --theme=ansi --style=plain --paging=never --language \"$1\" 2>/dev/null",
          "bash", lang, root.previewText]
        previewDelay.restart()
      }
    } else if (row.previewKind === "file") {
      if (row.preview) { root.previewImage = row.preview; return }
      root.previewPath = row.path
      root.previewNote = "Loading…"
      root.previewCommand = ["bash", "-c", root.filePreviewScript, "bash", row.path, root.cacheDir]
      previewDelay.restart()
    }
  }

  function loadFilePreview(raw, path) {
    if (path !== root.previewPath) return
    var text = String(raw || "")
    var nl = text.indexOf("\n")
    var head = nl < 0 ? text : text.substring(0, nl)
    var body = nl < 0 ? "" : text.substring(nl + 1)
    if (head === "DIR") {
      var entries = body.split("\n").filter(function(l) { return l })
      root.previewNote = entries.length ? entries.length + (entries.length >= 200 ? "+" : "") + " items" : "Empty folder"
      root.previewText = entries.join("\n")
      root.previewWrap = false
      return
    }
    if (/^VIDEO /.test(head)) {
      var thumb = head.substring(6)
      var info = ({})
      body.split("\n").forEach(function(l) { var kv = l.split("="); if (kv.length === 2) info[kv[0]] = kv[1] })
      var secs = Math.round(Number(info.duration) || 0)
      var hms = secs >= 3600 ? Math.floor(secs / 3600) + ":" + ("0" + Math.floor(secs % 3600 / 60)).slice(-2) : String(Math.floor(secs / 60))
      var parts = [hms + ":" + ("0" + secs % 60).slice(-2)]
      if (info.width && info.height) parts.push(info.width + "×" + info.height)
      if (info.codec_name) parts.push(info.codec_name)
      if (Number(info.size)) parts.push((Number(info.size) / 1048576).toFixed(Number(info.size) >= 104857600 ? 0 : 1) + " MB")
      root.previewImage = thumb
      root.previewNote = "Video  ·  " + parts.join("  ·  ")
      return
    }
    var mime = head.replace(/^MIME /, "")
    // The type check can call a binary "text"; bat knows better.
    if (/^TEXT /.test(head) && /^\[bat warning\]: Binary content/.test(body.replace(/\x1b\[[\d;]*m/g, ""))) {
      root.previewNote = "No text preview  ·  binary content"
      return
    }
    if (/^TEXT /.test(head)) {
      mime = head.substring(5)
      root.previewNote = mime
      if (body.indexOf("\x1b[") >= 0) {
        var fg = String(root.foreground)
        root.previewRich = Search.ansiToRichText(body, Search.ansiPalette(root.themeColors, fg), fg)
        root.previewText = ""
      } else {
        root.previewText = body
        root.previewWrap = path.indexOf("text:") === 0
      }
    } else {
      root.previewNote = "No text preview  ·  " + mime
    }
  }

  // First line says what it is (DIR, TEXT <mime>, or MIME <mime>); the rest
  // is the folder listing or the start of the file, coloured by bat when it
  // knows the language (a plain head of the file otherwise).
  readonly property string filePreviewScript:
    "p=$1; if [ -d \"$p\" ]; then echo DIR; ls -1p --group-directories-first \"$p\" 2>/dev/null | head -200; exit; fi; " +
    "m=$(file -b --mime-type \"$p\" 2>/dev/null); " +
    "case $m in text/*|application/json|application/javascript|application/xml|application/x-shellscript|application/toml|application/x-yaml|application/x-ndjson|inode/x-empty) " +
    "  echo \"TEXT $m\"; bat --color=always --theme=ansi --style=plain --paging=never --line-range=:400 \"$p\" 2>/dev/null || head -c 12000 \"$p\";; " +
    // Videos: one cached thumbnail (a frame ~10% in) and a line of details.
    "  video/*) t=\"$2/thumbs/$(stat -c '%n%Y%s' \"$p\" | md5sum | cut -c1-16).jpg\"; mkdir -p \"${t%/*}\"; " +
    "    [ -s \"$t\" ] || ffmpegthumbnailer -i \"$p\" -o \"$t\" -s 640 -t 10% -q 7 >/dev/null 2>&1; " +
    "    echo \"VIDEO $t\"; ffprobe -v error -select_streams v:0 -show_entries stream=width,height,codec_name:format=duration,size " +
    "      -of default=nw=1 \"$p\" 2>/dev/null;; " +
    "  *) echo \"MIME $m\";; esac"

  // ------------------------------------------------------------------
  // Helpers behind the provider API
  // ------------------------------------------------------------------

  // An app icon name (or path) as an image URL, through the apps provider's
  // icon lookup when it's loaded.
  function appIconSource(icon) {
    var apps = root.providerObj("apps")
    if (apps && typeof apps.iconSource === "function") return apps.iconSource(icon)
    var value = String(icon || "")
    if (value.charAt(0) === "/") return Util.fileUrl(value)
    return Quickshell.iconPath(value, "application-x-executable")
  }

  function tildePath(path) {
    var p = String(path || "")
    if (p === root.home) return "~"
    return p.indexOf(root.home + "/") === 0 ? "~" + p.substring(root.home.length) : p
  }

  // A typed path: "~/x" and "~" from home, relative ones from `base`.
  function expandPath(text, base) {
    var t = String(text || "").trim()
    if (t === "~") return root.home
    if (t.indexOf("~/") === 0) return root.home + t.substring(1)
    if (t.charAt(0) === "/") return t
    return root.joinPath(base || root.home, t)
  }

  function joinPath(dir, name) {
    return (dir === "/" ? "" : dir) + "/" + name
  }

  function parentOf(dir) {
    if (dir === "/") return "/"
    return dir.substring(0, dir.lastIndexOf("/")) || "/"
  }

  function copyText(text, note) {
    Util.execArgv(["bash", "-c", "printf %s \"$1\" | wl-copy && omarchy-notification-send -u low \"$2\"", "bash", String(text), note || "Copied"])
  }

  function inTerminal(command, dir) {
    var argv = ["uwsm-app", "--", "xdg-terminal-exec", "--app-id=org.omarchy.palette-run"]
    if (command) argv = argv.concat(["-e", "bash", "-lc", command + "; status=$?; echo; read -rsn1 -p \"[exit $status] press any key to close\""])
    if (dir) Util.execArgv(["bash", "-c", "cd \"$1\" && shift && exec \"$@\"", "bash", dir].concat(argv))
    else Util.execArgv(argv)
  }

  // Focuses the terminal window with this app id, or opens one running argv.
  function terminalFor(appId, argv) {
    Util.execArgv(["bash", "-c",
      "cls=$1; shift; addr=$(hyprctl clients -j | jq -r --arg c \"$cls\" '[.[] | select(.class == $c)][0].address // empty'); " +
      "if [ -n \"$addr\" ]; then hyprctl dispatch \"hl.dsp.focus({ window = 'address:$addr' })\"; " +
      "else exec setsid uwsm-app -- xdg-terminal-exec --app-id=\"$cls\" -e \"$@\"; fi",
      "bash", appId].concat(argv))
  }

  // Text and code open in the Omarchy editor (nvim in a terminal): most code
  // types have no default app, so xdg-open would do nothing or hand them to
  // the browser. Anything else xdg-open can't place says so.
  function openPath(path) {
    Util.execArgv(["bash", "-c",
      "p=$1; m=$(file -b --mime-type \"$p\" 2>/dev/null); " +
      "case $m in text/*|application/json|application/javascript|application/xml|application/x-shellscript|application/toml|application/x-yaml|application/x-ndjson|inode/x-empty) " +
      "  exec omarchy-launch-editor \"$p\";; esac; " +
      "[ -d \"$p\" ] || [ -n \"$(xdg-mime query default \"$m\")\" ] || { omarchy-notification-send \"No app opens $m files\" \"Use → Open in editor for ${p##*/}\"; exit 0; }; " +
      "exec xdg-open \"$p\"",
      "bash", path])
  }

  // The API handed to every provider as `palette`.
  QtObject {
    id: api
    readonly property string home: root.home
    readonly property string omarchyPath: root.omarchyPath
    readonly property string pluginDir: root.pluginDir
    readonly property string stateDir: root.stateDir
    readonly property string cacheDir: root.cacheDir
    readonly property string configPath: root.configPath
    readonly property string userProviderDir: root.userProviderDir
    // Every provider found, loaded or not: [{ id, manifest, dir, user,
    // enabled, replaces }].
    readonly property var providerList: root.discovered
    readonly property var config: root.config
    readonly property var themeColors: root.themeColors
    readonly property var appLibrary: root.appLibrary
    readonly property bool opened: root.opened
    readonly property string text: root.filterText
    // The provider whose own mode is active ("" for a plain search), and the
    // text after its prefix or trigger word.
    readonly property string routeId: root.route.id
    readonly property string routeRaw: root.route.raw

    // Results changed (async data landed): redraw if the palette is open.
    function update() { root.scheduleRebuild() }
    function setQuery(text) { root.setFilter(String(text || "")) }
    function dismiss() { root.dismiss() }
    function provider(id) { return root.providerObj(id) }
    // Ranks rows for a query the way plain searches do.
    function rank(rows, q) { return root.rankRows(root.adopt(rows, ""), q, Date.now()) }
    // The rows that match a query, in their own order.
    function filter(rows, q) {
      root.adopt(rows, "")
      return rows.filter(function(r) { return r && Search.matchScore(q, r) >= 0 })
    }

    function run(command) { Util.execDetached(String(command)) }
    function runArgv(argv) { Util.execArgv(argv) }
    function terminal(command, dir) { root.inTerminal(command || "", dir || "") }
    function terminalFor(appId, argv) { root.terminalFor(appId, argv) }
    function hypr(dispatch) { Util.execArgv(["hyprctl", "dispatch", String(dispatch)]) }
    // Runs an Omarchy keybinding by its description; `delayMs` lets the
    // palette unmap first so it acts on the window you were in.
    function runBind(description, delayMs) {
      var kb = root.providerObj("keybindings")
      if (kb && typeof kb.runByLabel === "function") return kb.runByLabel(description, delayMs || 0)
      return false
    }
    function copy(text, note) { root.copyText(text, note) }
    function paste(text) { Util.execArgv([root.omarchyPath + "/bin/omarchy-clipboard-paste-text", "--shift-insert", String(text)]) }
    function notify(title, body) { Util.execArgv(["omarchy-notification-send", String(title)].concat(body ? [String(body)] : [])) }
    function open(path) { root.openPath(path) }
    function edit(path) { Util.execArgv(["omarchy-launch-editor", path]) }

    function confirm(text, run) { root.askConfirm(text, run) }
    // opts: { path: bool (folder suggestions + Tab), choices: [{ label, value,
    // detail, icon }] (pick one), hint: string }
    function input(prompt, initial, opts, submit) { root.askInput(prompt, initial, opts, submit) }
    function listFolder(dir, callback, force) { root.listFolder(dir, callback, force) }
    // { entries: [{ name, isDir }], error } or null while it's first listed.
    function folder(dir) { return root.folder(dir) }

    function tildePath(path) { return root.tildePath(path) }
    function expandPath(text, base) { return root.expandPath(text, base) }
    function joinPath(dir, name) { return root.joinPath(dir, name) }
    function parentOf(path) { return root.parentOf(path) }
    function shellQuote(value) { return Util.shellQuote(value) }
    function fileUrl(path) { return Util.fileUrl(path) }
    function iconPath(name) { return Quickshell.iconPath(String(name || ""), "application-x-executable") }
  }

  // ------------------------------------------------------------------
  // Data plumbing
  // ------------------------------------------------------------------

  ListModel { id: displayModel }

  // Each provider folder: "P <dir> <newest mtime> <builtin|user> <copy>",
  // then its provider.json on one line. <copy> is a snapshot of the folder
  // under the cache, named after the file times, made when they change.
  Process {
    id: scanProc
    command: ["bash", "-c",
      "cache=$3; mkdir -p \"$cache\"; " +
      "for kind in builtin user; do " +
      "  if [ $kind = builtin ]; then base=$1; else base=$2; fi; " +
      "  for d in \"$base\"/*/; do f=\"$d/provider.json\"; [ -f \"$f\" ] || continue; " +
      "    stamp=$(find \"$d\" -maxdepth 2 -type f -printf '%T@\\n' | sort -n | tail -1); " +
      "    name=$(basename \"$d\"); name=${name//[^A-Za-z0-9._-]/_}; copy=\"$cache/$kind-$name-${stamp//./_}\"; " +
      "    if [ ! -d \"$copy\" ]; then rm -rf \"$cache/$kind-$name-\"*; cp -r \"$d\" \"$copy\"; fi; " +
      "    printf 'P\\t%s\\t%s\\t%s\\t%s\\n' \"$d\" \"$stamp\" $kind \"$copy\"; " +
      "    tr -d '\\n' < \"$f\"; echo; done; done",
      "bash", root.pluginDir + "/providers", root.userProviderDir, root.cacheDir + "/providers"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadScan(text)
    }
  }

  Process {
    id: windowBorderProc
    command: ["bash", "-c", "hyprctl getoption -j general:col.active_border | tr -d '\\n'; echo; hyprctl getoption -j general:border_size | tr -d '\\n'; echo"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyWindowBorder(text)
    }
  }

  Process {
    id: listProc
    property string dir: ""
    command: ["bash", "-c", "cd -- \"$1\" 2>/dev/null || exit 0; echo OK; ls -1Apt --group-directories-first", "bash", listProc.dir]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadListing(text, listProc.dir)
    }
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || (root.home + "/.local/state")) + "/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); if (root.windowBorder) windowBorderTimer.restart() }
  }
  // Hyprland reloads its config a moment after the theme switches.
  Timer {
    id: windowBorderTimer
    interval: 1500
    onTriggered: windowBorderProc.running = true
  }
  // The windows' shape (bin/jaf-window-shape): cut windows get a cut card.
  property bool jafCutAll: false
  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/jaf/window-shape.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      var corners = ""
      try { corners = JSON.parse(text()).corners || "" } catch (e) {}
      root.cutCard = corners === "cut2" || corners === "cut4"
      root.jafCutAll = corners === "cut4"
    }
    onLoadFailed: { root.cutCard = false; root.jafCutAll = false }
  }
  // Cut-corner polygon, inset by i: top-left and bottom-right cut by c, or
  // all four when the windows cut all four.
  function jafCutPoints(w, h, i, c) {
    if (jafCutAll)
      return [Qt.point(c + i, i), Qt.point(w - c - i, i), Qt.point(w - i, c + i), Qt.point(w - i, h - c - i),
              Qt.point(w - c - i, h - i), Qt.point(c + i, h - i), Qt.point(i, h - c - i), Qt.point(i, c + i), Qt.point(c + i, i)]
    return [Qt.point(c + i, i), Qt.point(w - i, i), Qt.point(w - i, h - c - i),
            Qt.point(w - c - i, h - i), Qt.point(i, h - i), Qt.point(i, c + i), Qt.point(c + i, i)]
  }


  FileView {
    id: historyFile
    path: root.stateDir + "/history.json"
    atomicWrites: true
    printErrors: false
    onLoaded: root.history = Search.parseHistory(text())
    onLoadFailed: root.history = Search.emptyHistory()
  }

  Process {
    running: true
    command: ["mkdir", "-p", root.stateDir, root.cacheDir, root.userProviderDir]
  }

  FileView {
    path: root.configPath
    watchChanges: true
    printErrors: false
    onLoaded: root.applyConfig(text())
    onLoadFailed: root.applyConfig("{}")
    onFileChanged: reload()
  }

  FileView {
    path: root.home + "/.config/foot/foot.ini"
    watchChanges: true
    printErrors: false
    onLoaded: root.applyFootConfig(text())
    onFileChanged: reload()
  }

  FileView {
    id: themeColorsFile
    path: (Quickshell.env("XDG_STATE_HOME") || (root.home + "/.local/state")) + "/omarchy/current/theme/colors.toml"
    printErrors: false
    onLoaded: root.applyThemeColors(text())
  }

  Timer {
    id: previewDelay
    interval: 60
    onTriggered: {
      if (previewProc.running) return   // onExited comes back for the newest
      previewProc.path = root.previewPath
      previewProc.command = root.previewCommand
      previewProc.running = true
    }
  }

  Process {
    id: previewProc
    property string path: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.loadFilePreview(text, previewProc.path)
    }
    // The selection moved on while this ran: preview the new one.
    onExited: if (root.previewPath && previewProc.path !== root.previewPath) previewDelay.restart()
  }

  // ------------------------------------------------------------------
  // UI
  // ------------------------------------------------------------------

  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "jaf-palette"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card

      // Room the list may take: everything below the header, above the footer.
      readonly property int listRoom: panel.height - y - Style.gapsOut - contentTopInset - contentBottomInset
        - root.headerHeight - root.contentSpacing * 2 - root.footerHeight
      readonly property int previewSpace: root.previewMode ? Math.min(root.previewWidth, panel.width - Style.gapsOut * 2 - root.cardWidth) : 0

      readonly property int listHeight: {
        var h = 0
        var cap = root.maxVisibleRows
        var shown = Math.min(displayModel.count, cap)
        var lastSection = ""
        for (var i = 0; i < shown; i++) {
          var s = displayModel.get(i).section
          if (s && s !== lastSection) h += root.sectionHeight
          lastSection = s
          h += root.rowHeight + (i > 0 ? root.rowSpacing : 0)
        }
        // Peek at the next row so a longer list reads as scrollable.
        if (displayModel.count > cap) h += Math.round(root.rowHeight * 0.5)
        // A preview wants some height even when there are only a few rows.
        var floor = root.previewMode ? Style.space(320) : (displayModel.count === 0 ? root.rowHeight : 0)
        return Math.min(Math.max(h, floor), Math.max(root.rowHeight, listRoom))
      }

      width: root.cardWidth + previewSpace
      height: Math.min(contentTopInset + contentBottomInset + root.headerHeight + root.contentSpacing * 2 + listHeight + root.footerHeight,
                       panel.height - y - Style.gapsOut)
      radius: root.cutCard ? 0 : root.cornerRadius
      anchors.horizontalCenter: parent.horizontalCenter
      // Fixed top edge: the card grows downward as results change instead of
      // re-centering on every keystroke.
      y: Math.round(panel.height * 0.18)
      color: root.cutCard ? "transparent" : root.background
      borderSpec: root.cutCard ? Border.none() : root.borderSpec
      padding: root.contentMargin

      // The cut card, drawn behind the content in the card's own colours.
      Shape {
        visible: root.cutCard
        anchors.fill: parent
        z: -1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
          strokeWidth: -1
          fillColor: root.background
          PathPolyline {
            path: {
              var w = card.width, h = card.height, c = Math.min(root.cardCut, h / 3, w / 3)
              return root.jafCutPoints(w, h, 0, c)
            }
          }
        }
        // The edge as a filled ring (outer outline minus the inset one), so a
        // gradient border can colour it.
        ShapePath {
          id: cutPath
          readonly property real w: Math.max(1, Border.top(root.borderSpec))
          readonly property var ends: {
            var a = (root.borderSpec.gradient && root.borderSpec.gradient.enabled ? root.borderSpec.gradient.angle : 0) * Math.PI / 180
            var dx = Math.cos(a), dy = Math.sin(a)
            var len = (Math.abs(card.width * dx) + Math.abs(card.height * dy)) / 2
            return { x1: card.width / 2 - dx * len, y1: card.height / 2 - dy * len,
                     x2: card.width / 2 + dx * len, y2: card.height / 2 + dy * len }
          }
          strokeWidth: -1
          fillRule: ShapePath.OddEvenFill
          fillGradient: LinearGradient {
            x1: cutPath.ends.x1; y1: cutPath.ends.y1
            x2: cutPath.ends.x2; y2: cutPath.ends.y2
            GradientStop { position: 0; color: root.borderColors[0] }
            GradientStop { position: root.borderColors.length > 2 ? 0.5 : 1; color: root.borderColors[root.borderColors.length > 2 ? 1 : root.borderColors.length - 1] }
            GradientStop { position: 1; color: root.borderColors[root.borderColors.length - 1] }
          }
          PathSvg {
            path: {
              var w = card.width, h = card.height, b = cutPath.w, c = Math.min(root.cardCut, h / 3, w / 3)
              // The inner outline is the outer one moved in by b; its cuts are
              // shorter by b(2 - sqrt 2), so the diagonal is as thick as the rest.
              function poly(pts) {
                return "M " + pts.map(function(p) { return p.x + " " + p.y }).join(" L ") + " Z "
              }
              var ci = c - b * (2 - Math.SQRT2)
              return poly(root.jafCutPoints(w, h, 0, c)) + poly(root.jafCutPoints(w, h, b, Math.max(0, ci)))
            }
          }
        }
      }

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          var ctrl = event.modifiers & Qt.ControlModifier
          if (root.confirmPending) {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              var confirmed = root.confirmPending.run
              root.confirmPending = null
              confirmed()
            } else if (event.key === Qt.Key_Escape) root.confirmPending = null
          } else if (root.inputPending) {
            var inp = root.inputPending
            if (event.key === Qt.Key_Escape) root.closeInput()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              // With choices, Enter takes the selected one.
              var picked = inp.choices ? root.results[root.selectedIndex] : null
              if (inp.choices && !picked) return
              root.closeInput()
              inp.submit(picked ? picked.value : inp.text)
            }
            else if (event.key === Qt.Key_Tab && inp.path && root.results[root.selectedIndex])
              root.setInputText(root.tildePath(root.results[root.selectedIndex].path) + "/")
            else if (event.key === Qt.Key_Tab && inp.choices && root.results[root.selectedIndex])
              root.setInputText(root.results[root.selectedIndex].label)
            else if (event.key === Qt.Key_Up) root.select(-1)
            else if (event.key === Qt.Key_Down) root.select(1)
            else if (Util.editsFilter(event, inp.text)) root.setInputText(Util.editedFilter(event, inp.text))
            else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
                     && (event.modifiers === Qt.NoModifier || event.modifiers === Qt.ShiftModifier))
              root.setInputText(inp.text + event.text)
          } else if (root.inMarkMode() && event.key === Qt.Key_Delete) {
            root.requestRemove()
          } else if (root.inMarkMode() && ctrl && event.key === Qt.Key_Space) {
            root.toggleMark(root.selectedIndex)
            root.selectClamped(1)
          } else if (root.inMarkMode() && ctrl && event.key === Qt.Key_A) {
            root.toggleMarkAll()
          } else if (event.key === Qt.Key_Escape && root.markedCount > 0 && !root.actionRow) {
            root.clearMarks()
          } else if (root.actionRow && (event.key === Qt.Key_Escape || event.key === Qt.Key_Left || event.key === Qt.Key_Backspace)) {
            root.closeActions()
          } else if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.dismiss()
          } else if (event.key === Qt.Key_Tab && root.completeSelected()) {
            // stepped into a folder / completed a path
          } else if (event.key === Qt.Key_Left && root.goBack()) {
            // up a folder
          } else if (event.key === Qt.Key_Right) {
            root.openActions(root.selectedIndex)
          } else if (root.actionRow && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32) {
            // The action list has no search; swallow typing rather than
            // editing the query behind it.
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
          } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K))) {
            root.select(-1)
          } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J))) {
            root.select(1)
          } else if (event.key === Qt.Key_PageUp) {
            root.selectClamped(-root.maxVisibleRows)
          } else if (event.key === Qt.Key_PageDown) {
            root.selectClamped(root.maxVisibleRows)
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.activateIndex(root.selectedIndex, (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0)
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
                     && (event.modifiers === Qt.NoModifier || event.modifiers === Qt.ShiftModifier)) {
            root.setFilter(root.filterText + event.text)
          } else {
            return
          }
          event.accepted = true
        }
      }

      Column {
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        // Search line: the typed text with a caret, or the placeholder.
        Item {
          width: parent.width
          height: root.headerHeight

          Text {
            id: promptGlyph
            text: "\uf002"
            color: root.foreground
            opacity: 0.6
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            id: queryText
            textFormat: Text.PlainText
            anchors.left: promptGlyph.right
            anchors.leftMargin: Style.space(12)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: root.confirmPending ? root.confirmPending.text
              : root.inputPending ? root.inputPending.prompt + "  " + root.inputPending.text
              : root.actionRow ? root.actionRow.label + "  ›" : (root.filterText || "Search apps, windows, actions, keys…")
            color: root.foreground
            opacity: root.filterText || root.actionRow ? 1 : 0.5
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            elide: Text.ElideLeft

            Rectangle {
              visible: root.opened && !root.actionRow && !root.confirmPending
              x: root.filterText || root.inputPending ? Math.min(queryText.contentWidth, queryText.width) + Style.space(2) : 0
              anchors.verticalCenter: parent.verticalCenter
              width: Math.max(1, Style.space(2))
              height: Style.font.title + Style.space(4)
              color: root.foreground
              SequentialAnimation on opacity {
                running: panel.visible
                loops: Animation.Infinite
                NumberAnimation { to: 0; duration: 530; easing.type: Easing.InOutQuad }
                NumberAnimation { to: 1; duration: 530; easing.type: Easing.InOutQuad }
              }
            }
          }
        }

        Rectangle {
          width: parent.width
          height: Style.spacing.hairline
          color: Util.alpha(root.foreground, 0.15)
        }

        Row {
          width: parent.width
          height: card.listHeight
          spacing: root.previewMode ? root.contentSpacing * 2 : 0

        Item {
          width: parent.width - card.previewSpace
          height: card.listHeight

          ListView {
            id: resultList
            anchors.fill: parent
            model: displayModel
            clip: true
            spacing: root.rowSpacing
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0

            section.property: "section"
            section.criteria: ViewSection.FullString
            section.delegate: Item {
              required property string section
              width: ListView.view.width
              height: section ? root.sectionHeight : 0
              visible: section.length > 0

              Text {
                textFormat: Text.PlainText
                text: parent.section.toUpperCase()
                color: root.foreground
                opacity: 0.45
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.space(1)
                anchors.left: parent.left
                anchors.leftMargin: Style.space(10)
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Style.space(4)
              }
            }

            delegate: BorderSurface {
              id: row
              required property int index
              required property string label
              required property string labelMarkup
              required property string detail
              required property string icon
              required property string iconFont
              required property string appIcon
              required property string source
              required property string tag
              required property bool marked

              readonly property bool hasCursor: row.index === root.selectedIndex
              readonly property bool usesImage: row.appIcon.length > 0 && !row.marked

              width: ListView.view.width
              height: root.rowHeight
              radius: root.cornerRadius
              color: row.hasCursor ? root.selectedBackground : (row.marked ? Util.alpha(root.selectedBackground, 0.45) : "transparent")
              borderSpec: row.hasCursor ? root.selectedBorderSpec : Border.none()

              Item {
                id: iconBox
                width: Style.space(40)
                height: parent.height
                anchors.left: parent.left
                anchors.leftMargin: Style.space(6)

                Image {
                  visible: row.usesImage
                  anchors.centerIn: parent
                  width: Style.font.iconLarge + Style.space(4)
                  height: width
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: width * Screen.devicePixelRatio
                  sourceSize.height: height * Screen.devicePixelRatio
                  source: row.usesImage ? root.appIconSource(row.appIcon) : ""
                  asynchronous: true
                  layer.enabled: root.iconTint !== "off"
                  layer.smooth: true
                  layer.effect: MultiEffect {
                    saturation: -1.0
                    colorization: root.iconTint === "accent" ? 1.0 : 0.0
                    colorizationColor: Commons.Color.accent
                    brightness: root.iconTint === "accent" ? 0.1 : 0.0
                    contrast: root.iconTint === "mono" ? 0.15 : 0.0
                  }
                }

                Text {
                  visible: !row.usesImage
                  anchors.centerIn: parent
                  textFormat: Text.PlainText
                  text: row.marked ? "\uf14a" : (row.icon || (row.source === "window" ? "\uf2d0" : "\uf1b2"))
                  color: row.hasCursor ? root.selectedText : root.foreground
                  font.family: row.iconFont.length > 0 ? row.iconFont : root.fontFamily
                  font.pixelSize: Style.font.iconLarge
                }
              }

              Column {
                anchors.left: iconBox.right
                anchors.leftMargin: Style.space(8)
                anchors.right: tagText.left
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Text {
                  // Matched letters: bold in the accent colour, or bold and
                  // underlined on the selected row, where the accent may clash.
                  textFormat: Text.StyledText
                  width: parent.width
                  text: row.labelMarkup.split("§O§").join(row.hasCursor ? "<b><u>" : "<b><font color=\"" + root.accent + "\">")
                                       .split("§E§").join(row.hasCursor ? "</u></b>" : "</font></b>")
                  color: row.hasCursor ? root.selectedText : root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.heading
                  font.weight: Font.Medium
                  elide: Text.ElideRight
                }

                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  visible: row.detail.length > 0
                  text: row.detail
                  color: row.hasCursor ? root.selectedText : root.foreground
                  opacity: 0.55
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                }
              }

              Text {
                id: tagText
                textFormat: Text.PlainText
                anchors.right: parent.right
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                text: row.tag
                color: row.hasCursor ? root.selectedText : root.foreground
                opacity: 0.5
                font.family: root.fontFamily
                font.pixelSize: Style.font.bodySmall
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: function(mouse) {
                  if (!root.pointerArmed) {
                    var p = mapToItem(null, mouse.x, mouse.y)
                    if (!root.pointerOrigin) root.pointerOrigin = p
                    else if (Math.abs(p.x - root.pointerOrigin.x) + Math.abs(p.y - root.pointerOrigin.y) > Style.space(6)) root.pointerArmed = true
                    if (!root.pointerArmed) return
                  }
                  root.selectedIndex = row.index
                }
                onClicked: function(mouse) {
                  root.selectedIndex = row.index
                  if ((mouse.modifiers & Qt.ControlModifier) && root.inMarkMode()) {
                    root.toggleMark(row.index)
                    return
                  }
                  root.activateIndex(row.index, (mouse.modifiers & Qt.ShiftModifier) !== 0)
                }
              }
            }
          }

          Text {
            anchors.centerIn: parent
            visible: displayModel.count === 0
            textFormat: Text.PlainText
            text: {
              if (root.inputPending) return root.inputPending.hint || (root.inputPending.path ? "No folders here" : "")
              var p = root.route.provider
              if (p && typeof p.emptyText === "function") { var t = p.emptyText(root.route.q, root.route.raw); if (t) return t }
              return root.filterText ? "No matches" : "Start typing"
            }
            color: root.foreground
            opacity: 0.55
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }
        }

        // Side preview of the selected row: a theme's picture and colours, an
        // image, a text file's start, a folder's contents, or long text.
        Rectangle {
          id: previewPane
          width: card.previewSpace - root.contentSpacing * 2
          height: card.listHeight
          visible: root.previewMode
          radius: root.cornerRadius
          color: Util.alpha(root.foreground, 0.05)
          clip: true

          readonly property var row: root.selectedRow
          readonly property bool isTheme: !!(row && row.previewKind === "theme")

          Column {
            anchors.fill: parent
            anchors.margins: Style.space(12)
            spacing: Style.space(10)

            Image {
              id: previewImageItem
              visible: root.previewImage.length > 0
              width: parent.width
              height: visible ? (previewPane.isTheme ? Math.round(width * 9 / 16)
                               : root.previewArticle ? Math.round(Math.min(width * 9 / 16, parent.height * 0.45))
                               : parent.height - (previewNoteText.visible ? previewNoteText.height + parent.spacing : 0)) : 0
              fillMode: previewPane.isTheme || root.previewArticle ? Image.PreserveAspectCrop : Image.PreserveAspectFit
              asynchronous: true
              sourceSize.width: width * Screen.devicePixelRatio
              sourceSize.height: height * Screen.devicePixelRatio
              source: root.previewImage ? Util.fileUrl(root.previewImage) : ""
            }

            Text {
              visible: previewPane.isTheme
              textFormat: Text.PlainText
              width: parent.width
              text: previewPane.row ? previewPane.row.label : ""
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              elide: Text.ElideRight
            }

            Flow {
              visible: previewPane.isTheme
              width: parent.width
              spacing: Style.space(6)
              Repeater {
                model: previewPane.isTheme && previewPane.row.swatches ? previewPane.row.swatches : []
                Rectangle {
                  required property string modelData
                  width: Style.space(28)
                  height: Style.space(28)
                  radius: Math.min(root.cornerRadius, Style.space(6))
                  color: modelData
                  border.width: Math.max(1, Style.space(1))
                  border.color: Util.alpha(root.foreground, 0.25)
                }
              }
            }

            // Article: headline, byline, then the summary as prose (UI font,
            // wrapped at words, faded out at the bottom rather than cut).
            Text {
              visible: root.previewArticle && root.previewTitle.length > 0
              textFormat: Text.PlainText
              width: parent.width
              text: root.previewTitle
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Math.round(Style.font.body * 1.2)
              font.weight: Font.DemiBold
              wrapMode: Text.WordWrap
              maximumLineCount: 4
              elide: Text.ElideRight
              lineHeight: 1.1
            }

            Text {
              id: previewMetaText
              visible: root.previewArticle && root.previewMeta.length > 0
              textFormat: Text.PlainText
              width: parent.width
              text: root.previewMeta
              color: root.foreground
              opacity: 0.55
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              maximumLineCount: 2
              elide: Text.ElideRight
            }

            Text {
              id: previewBodyText
              visible: root.previewArticle && root.previewBody.length > 0
              textFormat: Text.PlainText
              width: parent.width
              height: Math.max(0, parent.height - y)
              text: root.previewBody
              color: root.foreground
              opacity: 0.85
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              wrapMode: Text.WordWrap
              lineHeight: 1.25
              clip: true
            }

            Text {
              id: previewNoteText
              visible: root.previewNote.length > 0
              textFormat: Text.PlainText
              width: parent.width
              text: root.previewNote
              color: root.foreground
              opacity: 0.5
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
            }

            Text {
              visible: root.previewText.length > 0 || root.previewRich.length > 0
              width: parent.width
              height: parent.height - y
              textFormat: root.previewRich ? Text.RichText : Text.PlainText
              // <pre> would otherwise pick its own fixed-pitch font.
              text: root.previewRich ? root.previewRich.replace("<pre>", "<pre style=\"font-family: '" + root.codeFontFamily + "'\">")
                                     : root.previewText
              color: root.foreground
              opacity: 0.9
              font.family: root.codeFontFamily
              font.pointSize: root.codePointSize
              wrapMode: root.previewWrap ? Text.WrapAnywhere : Text.NoWrap
              clip: true
            }
          }

          Text {
            anchors.centerIn: parent
            visible: !root.previewImage && !root.previewText && !root.previewRich && !root.previewNote && !previewPane.isTheme && !root.previewArticle
            textFormat: Text.PlainText
            text: "No preview"
            color: root.foreground
            opacity: 0.35
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }
        }
        }

        Text {
          width: parent.width
          height: root.footerHeight
          verticalAlignment: Text.AlignBottom
          horizontalAlignment: Text.AlignRight
          textFormat: Text.PlainText
          text: root.footerText()
          color: root.foreground
          opacity: 0.4
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
