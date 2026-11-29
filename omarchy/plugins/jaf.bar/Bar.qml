import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "BarModel.js" as BarModel
import "hamster"

Item {
  id: root

  // The omarchy-shell host injects omarchyPath from OMARCHY_PATH.
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  // Injected by the host shell so bar slots can resolve enabled widgets.
  property var barWidgetRegistry: fallbackBarWidgetRegistry
  // Read-only registry view for third-party full bars; the built-in bar does
  // not otherwise need it, but declaring it keeps clone construction atomic.
  property var pluginRegistry: null
  // Injected by the host shell every time shell.json is reloaded. Holds the
  // `bar:` subtree: position, centerAnchor, layout. The host owns file IO;
  // the bar just renders whatever it's handed. The bar font follows the
  // OS-level fontconfig monospace binding — it is not stored in shell.json.
  property var barConfig: ({})
  // Injected by the host shell. Used for shell-wide actions such as opening
  // settings and persisting inline widget state.
  property var shell: null
  // Manifest for the active bar option. Present for custom bars and useful for
  // diagnostics; the built-in bar does not otherwise need it.
  property var manifest: null
  QtObject {
    id: fallbackBarWidgetRegistry
    property var widgets: ({})
    property int revision: 0
    function metadataFor(id) { return null }
  }
  // Mirrors the on-disk `bar-off` flag so the user can hide the bar without
  // killing the entire shell. Hidden panels stay mapped but park off-screen
  // without an exclusion zone; updated by the FileView watcher further down.
  property bool barHidden: false
  property string home: Quickshell.env("HOME")
  property string stateHome: home + "/.local/state"
  property string omarchyConfigDir: home + "/.config/omarchy"
  property var fallbackBarConfig: ({
    position: "top",
    transparent: false,
    centerAnchor: "omarchy.clock",
    layout: { left: [], center: [], right: [] }
  })
  property var layoutConfig: fallbackBarConfig.layout
  property string centerAnchor: ""
  property bool requestedTransparent: false
  property bool useTransparentForeground: false
  property bool transparent: false
  // Islands: each section (left, center, right) floats on its own rounded
  // pill over a see-through bar, inset from the screen edge. Horizontal bars
  // only; `"islands": false` in shell.json's bar block restores the flat bar.
  property bool islands: true
  // Fused: the bar is one side of jaf.frame's screen frame, so it paints its
  // whole strip in the bar colour even in island mode (the islands sit on it)
  // instead of leaving the wallpaper showing round them. shell.json's
  // "fused": true (always), "rail" (only as a side rail; the default) or
  // false. jaf.frame applies the same rule, so frame and bar come and go
  // together: a top bar keeps its floating islands and no desktop frame.
  property var fusedSetting: "rail"
  readonly property bool fused: fusedSetting === true || fusedSetting === "always"
    || ((fusedSetting === "rail" || fusedSetting === undefined || fusedSetting === null) && vertical)

  // Bar background, as upstream omarchy.bar: "opaque", "glassy" (see-through,
  // Hyprland blurs behind it through the bar-glassy toggle that
  // `omarchy-bar sync-glass` keeps in step) or "none" (transparent).
  // "glassOpacity" sets how solid glass is (default 0.35).
  property bool glassy: false
  property string glassSyncedLook: ""
  property real glassOpacity: 0.35
  // What the bar draws its surfaces with: the theme's bar colour, see-through
  // when glassy.
  readonly property color fill: glassy
    ? Qt.rgba(background.r, background.g, background.b, Math.min(background.a, glassOpacity))
    : background
  // A pet hamster in the empty stretches between islands (hamster/Hamster.qml).
  // `"hamster": false` in shell.json's bar block sends it home.
  property bool hamster: true
  // Screens that get a bar: `"monitors": [...]` in shell.json's bar block, each
  // entry a connector name ("HDMI-A-1") or part of the monitor's description
  // ("AOC U27G4"), matched case-insensitively so it follows the monitor, not
  // the port. Empty or missing means every screen, and so does a list none of
  // whose monitors is connected (another machine, the laptop alone), so the
  // bar never disappears outright.
  property var barMonitors: []

  function screenText(screen) {
    var parts = [screen.name, screen.manufacturer, screen.model, screen.serialNumber]
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (monitors[i].name === screen.name) parts.push(monitors[i].description || (monitors[i].lastIpcObject || {}).description)
    }
    return parts.filter(function(p) { return !!p }).join(" ").toLowerCase()
  }

  function screenWanted(screen) {
    if (!screen) return false
    var text = root.screenText(screen)
    for (var i = 0; i < root.barMonitors.length; i++) {
      var want = String(root.barMonitors[i]).toLowerCase()
      if (want !== "" && (screen.name.toLowerCase() === want || text.indexOf(want) !== -1)) return true
    }
    return false
  }

  readonly property var barScreens: {
    var screens = Quickshell.screens
    if (!root.barMonitors.length) return screens
    // Touch the Hyprland list so descriptions that arrive later re-run this.
    var _ = Hyprland.monitors.values.length
    var picked = []
    for (var i = 0; i < screens.length; i++) {
      if (root.screenWanted(screens[i])) picked.push(screens[i])
    }
    return picked.length ? picked : screens
  }

  readonly property bool islandMode: islands && !transparent && !vertical
  readonly property int islandGap: islandMode ? Math.max(4, Style.gapsOut) : 0
  readonly property int islandPad: Style.space(8)
  // Per-theme pill look, from the theme's `islands.style` file:
  //   soft  rounded pill, faint outline (default)
  //   ink   comic panel: heavy ink outline, small corners, hard offset shadow
  //   neon  rounded pill with a lit edge and a soft halo in the text colour
  //   hard  terminal box: square-ish corners, thin solid outline
  //   chamfer  cyberdeck tab: top-left and bottom-right corners cut at 45
  //            degrees, solid outline, hard offset shadow in the alert colour
  //   underline  compact panels with a teal line under the active app
  //   instrument  borderless display with active-app corner brackets
  //   hud     "grid operator": no pill at all, corner brackets in the accent
  //            round every island, and brackets round the focused window
  //            (FocusTab) in place of a border (hypr/looknfeel.lua drops it)
  //   heisei  slate-blue panels with a muted yellow title-island stripe
  //            (heisei-titleless: the same, the window stripe without a titlebar)
  property string islandStyle: "soft"
  readonly property bool heiseiStyle: islandStyle === "heisei" || islandStyle === "heisei-titleless"
  readonly property bool focusTabStyle: islandStyle === "underline" || islandStyle === "instrument" || islandStyle === "hud" || heiseiStyle
  // Shadow and halo draw outside the pill, so the panel grows to fit them.
  readonly property int islandShadow: islandMode && (islandStyle === "ink" || islandStyle === "chamfer") ? 3 : 0
  readonly property int islandGlow: islandMode && islandStyle === "neon" ? 3 : 0
  readonly property int islandExtra: islandShadow + islandGlow * 2
  // Within a section, consecutive modules sharing an "island" name in
  // shell.json ({ "id": ..., "island": "controls" }) share one pill, and a
  // change of name opens a gap. Modules without one group by section.
  readonly property int islandGroupGap: islandMode ? Math.max(6, Style.gapsOut * 2) : 0
  property int islandTick: 0

  // Gaps are pushed into the slots here rather than bound in each slot: a
  // binding that calls back into root keeps firing while a slot is torn down
  // on a layout change, and that broke the whole bar on shell.json edits.
  function islandBump() {
    for (var i = 0; i < moduleSlots.length; i++) {
      var s = moduleSlots[i]
      if (!s || s.entry === undefined) continue
      var g = vertical || !s.contentVisible ? 0 : islandLeadGap(s)
      if (s.leadGap !== g) s.leadGap = g
    }
    islandTick++
  }
  // Slots move and resize in bursts; batch the respan into one pass.
  function islandNudge() { Qt.callLater(islandBump) }
  onIslandModeChanged: islandNudge()

  function islandKey(entry, region) {
    var name = entry && typeof entry.island === "string" ? entry.island : ""
    return region + ":" + name
  }

  function islandSlotFor(entry, near) {
    var id = entryId(entry)
    for (var i = 0; i < moduleSlots.length; i++) {
      var s = moduleSlots[i]
      if (s.moduleName === id && s.Window.window === near.Window.window) return s
    }
    return null
  }

  // Leading gap for a slot: it opens a new island when the nearest earlier
  // visible module in its section belongs to a different one.
  function islandLeadGap(slot) {
    if (!islandMode || !slot.entry) return 0
    var entries = layoutEntries(slot.region)
    var id = entryId(slot.entry)
    var idx = -1
    for (var i = 0; i < entries.length; i++) if (entryId(entries[i]) === id) { idx = i; break }
    var key = islandKey(slot.entry, slot.region)
    for (var j = idx - 1; j >= 0; j--) {
      var other = islandSlotFor(entries[j], slot)
      if (!other || !other.contentVisible) continue
      // Clear both pills' padding, then the gap proper.
      return islandKey(entries[j], slot.region) === key ? 0 : islandGroupGap + islandPad * 2
    }
    return 0
  }

  // One span per island on this bar surface, in `layer` coordinates.
  function islandSpans(layer) {
    var tick = islandTick
    var out = []
    if (!islandMode || !layer) return out
    var regions = ["left", "center", "right"]
    for (var r = 0; r < regions.length; r++) {
      var items = []
      for (var i = 0; i < moduleSlots.length; i++) {
        var s = moduleSlots[i]
        if (s.region !== regions[r] || !s.contentVisible || s.width <= 0) continue
        if (s.Window.window !== layer.Window.window) continue
        var p = s.mapToItem(layer, 0, 0)
        items.push({ x: p.x + s.leadGap, w: s.width - s.leadGap, key: islandKey(s.entry, regions[r]), title: s.moduleName === "omarchy.active-window" })
      }
      items.sort(function(a, b) { return a.x - b.x })
      var cur = null
      for (var k = 0; k < items.length; k++) {
        var it = items[k]
        if (cur && cur.key === it.key && it.x <= cur.x + cur.w + 1) {
          cur.w = Math.max(cur.w, it.x + it.w - cur.x)
          cur.title = cur.title || it.title
        } else {
          cur = { x: it.x, w: it.w, key: it.key, title: it.title }
          out.push(cur)
        }
      }
    }
    return out
  }
  // The band's free stretches, in `layer` coordinates: everything between the
  // screen-edge gaps that no island pill (with its shadow or glow) covers, and
  // at least `minWidth` wide. This is the hamster's whole world.
  function freeSpans(layer, minWidth) {
    var tick = islandTick
    var out = []
    if (!islandMode || !layer) return out
    var margin = islandShadow + islandGlow + 3
    var taken = islandSpans(layer).map(function(sp) {
      return { a: sp.x - islandPad - margin, b: sp.x + sp.w + islandPad + margin }
    })
    taken.sort(function(l, r) { return l.a - r.a })
    var x = islandGap
    var end = layer.width - islandGap
    for (var i = 0; i < taken.length; i++) {
      if (taken[i].a - x >= minWidth) out.push({ x0: x, x1: taken[i].a })
      x = Math.max(x, taken[i].b)
    }
    if (end - x >= minWidth) out.push({ x0: x, x1: end })
    return out
  }
  property bool centerSectionHovered: false
  // One bar surface exists per monitor and each reports into this count, so a
  // pointer crossing from one monitor's bar to another's stays counted however
  // the enter and leave interleave. A single shared bool would be left false by
  // whichever event landed last.
  property int barHoverCount: 0
  // True while the pointer is over any bar, widgets included.
  readonly property bool barHovered: barHoverCount > 0
  property bool centerSectionRevealHeld: false
  property bool centerHoverRevealSuppressed: false
  property int barConfigSerial: 0
  property string position: "top"
  // Resolves through fontconfig at paint time (Style.font.family defaults
  // to "monospace"), so changing the system font (via `omarchy-font-set`)
  // updates the bar without a reload.
  property string fontFamily: Style.font.family
  // Bound to the central Color singleton so the bar tracks shell.toml's
  // [bar] section. Property names kept for the rest of this file's bindings.
  property color themeForeground: Commons.Color.bar.text
  property color themeContrastForeground: Commons.Color.background
  property color transparentForeground: Commons.Color.bar.text
  property color foreground: themeForeground
  property color barForeground: useTransparentForeground ? transparentForeground : themeForeground
  property bool foregroundAnimationEnabled: true
  property color background: Commons.Color.bar.background
  property color urgent: Commons.Color.bar.active

  Behavior on barForeground { enabled: root.foregroundAnimationEnabled; ColorAnimation { duration: 420; easing.type: Easing.InOutCubic } }
  Behavior on background { ColorAnimation { duration: 420; easing.type: Easing.InOutCubic } }
  Behavior on urgent { ColorAnimation { duration: 420; easing.type: Easing.InOutCubic } }
  property var tooltipTarget: null
  property var pendingTooltipTarget: null
  property string tooltipText: ""
  property string pendingTooltipText: ""
  property bool tooltipShown: false
  property int tooltipRequest: 0
  property var activePopout: null
  property var barDragSource: null
  property var barDragTarget: null
  property var barDragTargetGeometry: null
  property bool barDragAfter: false
  property var barDragWindow: null
  property var barDragScreen: null
  property url barDragImageUrl: ""
  property real barDragSceneX: 0
  property real barDragSceneY: 0
  property real barDragScreenX: 0
  property real barDragScreenY: 0
  property real barDragOffsetX: 0
  property real barDragOffsetY: 0
  property bool barMoveActive: false
  property string barMoveCandidate: ""
  property var barMoveWindow: null
  property var barMoveScreen: null
  property var clickTargets: []
  property var moduleSlots: []
  property var pluginBarApis: ({})
  // target -> { target, pluginId, clickTarget, popout }. Keyed by object so a
  // registration edits one entry in place instead of copying and rescanning an
  // array in QML; Qt's Map still finds a key by a native linear scan.
  readonly property var pluginObjectOwners: new Map()
  property bool pluginBarApiSyncQueued: false

  Component {
    id: pluginBarApiComponent
    PluginBarApi { }
  }

  function publicLayoutConfig() {
    return JSON.parse(JSON.stringify(root.layoutConfig || {}))
  }

  function bindPluginBarApi(api) {
    if (!api) return
    api.foreground = Qt.binding(function() { return root.foreground })
    api.barForeground = Qt.binding(function() { return root.barForeground })
    api.background = Qt.binding(function() { return root.background })
    api.urgent = Qt.binding(function() { return root.urgent })
    api.fontFamily = Qt.binding(function() { return root.fontFamily })
    api.position = Qt.binding(function() { return root.position })
    api.vertical = Qt.binding(function() { return root.vertical })
    api.barSize = Qt.binding(function() { return root.barSize })
    api.transparent = Qt.binding(function() { return root.transparent })
    api.foregroundAnimationEnabled = Qt.binding(function() { return root.foregroundAnimationEnabled })
    api.centerSectionRevealHeld = Qt.binding(function() { return root.centerSectionRevealHeld })
    api._centerHoverRevealSuppressed = Qt.binding(function() { return root.centerHoverRevealSuppressed })
    root.syncPluginBarApiObjects(api)
  }

  // Each api keeps its own detached copy of the layout. A flush serialises
  // the layout once and passes the string in so it is not re-serialised for
  // every plugin.
  function syncPluginBarApiObjects(api, layoutSnapshot) {
    if (!api) return
    api.activePopout = root.pluginOwnsBarObject(api.pluginId, root.activePopout)
      ? root.activePopout : (root.activePopout ? api.foreignPopoutMarker : null)
    api.clickTargets = root.pluginClickTargets(api.pluginId)
    api.layoutConfig = layoutSnapshot !== undefined
      ? JSON.parse(layoutSnapshot) : root.publicLayoutConfig()
  }

  function pluginObjectRecord(target) {
    return target ? (pluginObjectOwners.get(target) || null) : null
  }

  function markPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    if (!key || !target) return false
    var record = root.pluginObjectRecord(target)
    if (record && record.pluginId !== key) return false
    if (!record) {
      record = { target: target, pluginId: key, clickTarget: false, popout: false }
      pluginObjectOwners.set(target, record)
    }
    record[role] = true
    return true
  }

  function unmarkPluginObject(pluginId, target, role) {
    var key = String(pluginId || "")
    var record = root.pluginObjectRecord(target)
    if (!record || record.pluginId !== key) return
    record[role] = false
    if (!record.clickTarget && !record.popout) pluginObjectOwners.delete(target)
  }

  function pluginOwnsBarObject(pluginId, target) {
    var record = target ? root.pluginObjectRecord(target) : null
    return !!record && record.pluginId === String(pluginId || "")
  }

  function pluginClickTargets(pluginId) {
    var out = []
    for (var i = 0; i < root.clickTargets.length; i++) {
      var target = root.clickTargets[i]
      if (root.pluginOwnsBarObject(pluginId, target)) out.push(target)
    }
    return out
  }

  // Every click target registration, popout change and layout change used to
  // resync every plugin api synchronously. Startup alone is hundreds of
  // registrations, each walking every api and every target, so coalesce them
  // into one resync per event-loop turn (as onModuleSlotsChanged already does
  // for prunePluginBarApis). bindPluginBarApi still syncs a brand-new api
  // directly so a widget never sees an empty api on its first read.
  function schedulePluginBarApiSync() {
    if (pluginBarApiSyncQueued) return
    pluginBarApiSyncQueued = true
    Qt.callLater(root.syncAllPluginBarApiObjects)
  }

  function syncAllPluginBarApiObjects() {
    pluginBarApiSyncQueued = false
    var layoutSnapshot = JSON.stringify(root.layoutConfig || {})
    for (var id in pluginBarApis) {
      var api = pluginBarApis[id]
      if (api) root.syncPluginBarApiObjects(api, layoutSnapshot)
    }
  }

  function registerPluginClickTarget(pluginId, target) {
    if (!root.markPluginObject(pluginId, target, "clickTarget")) return
    root.registerClickTarget(target)
  }

  function unregisterPluginClickTarget(pluginId, target) {
    if (!root.pluginOwnsBarObject(pluginId, target)) return
    root.unregisterClickTarget(target)
    root.unmarkPluginObject(pluginId, target, "clickTarget")
  }

  // A plugin may read api.activePopout right after asking for its popout, so
  // its own api is brought up to date inline; everyone else waits for the
  // coalesced resync.
  function requestPluginPopout(pluginId, owner) {
    if (!root.markPluginObject(pluginId, owner, "popout")) return
    root.requestPopout(owner)
    root.syncPluginBarApiObjects(pluginBarApis[String(pluginId || "")])
  }

  function releasePluginPopout(pluginId, owner) {
    if (!root.pluginOwnsBarObject(pluginId, owner)) return
    root.releasePopout(owner)
    root.unmarkPluginObject(pluginId, owner, "popout")
    root.syncPluginBarApiObjects(pluginBarApis[String(pluginId || "")])
  }

  function pluginBarApiFor(pluginId, moduleName, registered) {
    var key = String(pluginId || "")
    if (!key) return null

    var pluginShell = null
    if (registered && root.shell && typeof root.shell.pluginShellForId === "function") {
      // Only the trusted built-in bar receives ShellRoot and can request a
      // service-capable facade for the widget it is instantiating.
      pluginShell = root.shell.pluginShellForId(moduleName)
    } else if (root.shell && typeof root.shell.pluginShellForBarEntry === "function") {
      // Replacement bars receive a service-less entry facade. Giving an
      // untrusted bar a generic facade factory would let it retrieve another
      // third-party plugin's live service object.
      pluginShell = root.shell.pluginShellForBarEntry(key, moduleName)
    }

    if (pluginBarApis[key]) {
      pluginBarApis[key].shell = pluginShell
      return pluginBarApis[key]
    }

    var api = pluginBarApiComponent.createObject(null, {
      pluginId: key,
      moduleName: String(moduleName || ""),
      shell: pluginShell,
      _showTooltip: function(target, text) { root.showTooltip(target, text) },
      _hideTooltip: function(target) { root.hideTooltip(target) },
      _registerClickTarget: function(target) { root.registerPluginClickTarget(key, target) },
      _unregisterClickTarget: function(target) { root.unregisterPluginClickTarget(key, target) },
      _requestPopout: function(owner) { root.requestPluginPopout(key, owner) },
      _releasePopout: function(owner) { root.releasePluginPopout(key, owner) },
      _switchPanelFrom: function(owner, direction) { return root.switchPanelFrom(owner, direction) },
      _notePopoutCard: function(card) { root.notePopoutCard(card) },
      _popoutCardFor: function(owner) { return root.popoutCardFor(owner) },
      _targetBelongsToWindow: function(target, window) { return root.targetBelongsToWindow(target, window) },
      _moduleWidgets: function(requestedId) {
        return String(requestedId || "") === String(moduleName || "")
          ? root.moduleWidgets(moduleName) : []
      },
      _run: function(command) { root.run(command) },
      _setCenterHoverRevealSuppressed: function(value) {
        root.centerHoverRevealSuppressed = !!value
      }
    })
    if (!api) return null
    root.bindPluginBarApi(api)

    var next = ({})
    for (var id in pluginBarApis) next[id] = pluginBarApis[id]
    next[key] = api
    pluginBarApis = next
    return api
  }

  function pluginBarApiUsed(pluginId) {
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.pluginApiId === pluginId) return true
    }
    return false
  }

  function releasePluginObjects(pluginId) {
    var owned = Array.from(pluginObjectOwners.values())
    for (var i = 0; i < owned.length; i++) {
      var record = owned[i]
      if (!record || record.pluginId !== pluginId) continue
      if (record.clickTarget) root.unregisterClickTarget(record.target)
      if (record.popout && root.activePopout === record.target) root.releasePopout(record.target)
      pluginObjectOwners.delete(record.target)
    }
  }

  function prunePluginBarApis() {
    var next = ({})
    for (var id in pluginBarApis) {
      var api = pluginBarApis[id]
      if (root.pluginBarApiUsed(id)) {
        next[id] = api
        continue
      }
      root.releasePluginObjects(id)
      if (api && typeof api.destroy === "function") api.destroy()
    }
    pluginBarApis = next
  }

  onActivePopoutChanged: schedulePluginBarApiSync()
  onClickTargetsChanged: schedulePluginBarApiSync()
  onLayoutConfigChanged: schedulePluginBarApiSync()
  onModuleSlotsChanged: { Qt.callLater(prunePluginBarApis); islandNudge() }

  Component.onDestruction: {
    for (var id in pluginBarApis) {
      root.releasePluginObjects(id)
      if (pluginBarApis[id] && typeof pluginBarApis[id].destroy === "function")
        pluginBarApis[id].destroy()
    }
    pluginBarApis = ({})
  }

  function registerClickTarget(target) {
    if (!target || clickTargets.indexOf(target) !== -1) return
    var next = clickTargets.slice()
    next.push(target)
    clickTargets = next
  }

  function unregisterClickTarget(target) {
    var next = clickTargets.filter(function(item) { return item !== target })
    clickTargets = next
  }

  function registerModuleSlot(slot) {
    if (!slot || moduleSlots.indexOf(slot) !== -1) return
    var next = moduleSlots.slice()
    next.push(slot)
    moduleSlots = next
  }

  function unregisterModuleSlot(slot) {
    var next = moduleSlots.filter(function(item) { return item !== slot })
    moduleSlots = next
  }

  function debugBarGeometry() {
    var out = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      var point = { x: slot.x, y: slot.y }
      try {
        point = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }
      out.push({
        id: slot.moduleName,
        section: slot.region,
        x: Math.round(point.x),
        y: Math.round(point.y),
        width: Math.round(slot.width),
        height: Math.round(slot.height),
        visible: slot.visible === true && slot.width > 0 && slot.height > 0,
        itemVisible: slot.activeItem.visible === true,
        itemWidth: Math.round(slot.activeItem.implicitWidth || 0),
        itemHeight: Math.round(slot.activeItem.implicitHeight || 0)
      })
    }
    return out
  }

  function targetWindow(target) {
    return target && target.QsWindow ? target.QsWindow.window : null
  }

  function targetBelongsToWindow(target, window) {
    return !!target && !!window && targetWindow(target) === window
  }

  function slotWindow(slot) {
    if (!slot) return null
    return targetWindow(slot.activeItem) || targetWindow(slot)
  }

  function sameWindow(left, right) {
    if (!left || !right) return false
    if (left === right) return true
    return !!left.screen && !!right.screen && !!left.screen.name && !!right.screen.name && left.screen.name === right.screen.name
  }

  function targetTooltipHovered(target) {
    return !!target && target.visible !== false && target.opacity !== 0 && target.tooltipHovered === true
  }

  function clearTooltip() {
    tooltipTimer.stop()
    pendingTooltipTarget = null
    pendingTooltipText = ""
    tooltipTarget = null
    tooltipText = ""
    tooltipShown = false
  }

  function clearBarDrag() {
    barDragSource = null
    barDragWindow = null
    barDragScreen = null
    barDragImageUrl = ""
    barDragTarget = null
    barDragTargetGeometry = null
    barDragAfter = false
    barDragSceneX = 0
    barDragSceneY = 0
    barDragScreenX = 0
    barDragScreenY = 0
    barDragOffsetX = 0
    barDragOffsetY = 0
  }

  function windowScreenPoint(scenePoint, window) {
    var x = scenePoint ? scenePoint.x : 0
    var y = scenePoint ? scenePoint.y : 0
    if (!window || !window.screen) return { x: x, y: y }

    if (root.position === "bottom")
      y += Math.max(0, window.screen.height - window.height)
    else if (root.position === "right")
      x += Math.max(0, window.screen.width - window.width)

    return { x: x, y: y }
  }

  function barDragScreenPoint(scenePoint) {
    return windowScreenPoint(scenePoint, barDragWindow)
  }

  function dropMarkerRect(slot, after) {
    if (!slot) return null

    try {
      var slotPoint = slot.mapToItem(null, 0, 0)
      var screenPoint = barDragScreenPoint(slotPoint)
      var thickness = Style.spacing.xs
      if (vertical) {
        return {
          x: screenPoint.x,
          y: screenPoint.y + (after ? slot.height : 0) - thickness / 2,
          width: slot.width,
          height: thickness
        }
      }

      return {
        x: screenPoint.x + (after ? slot.width : 0) - thickness / 2,
        y: screenPoint.y,
        width: thickness,
        height: slot.height
      }
    } catch (e) {
      return null
    }
  }

  // Split the screen along its diagonals (in normalized space, so widescreens
  // don't bias toward left/right): whichever triangle holds the cursor names
  // the candidate edge.
  function nearestScreenEdge(point, screen) {
    var nx = screen.width > 0 ? Util.clamp(point.x / screen.width, 0, 1) : 0.5
    var ny = screen.height > 0 ? Util.clamp(point.y / screen.height, 0, 1) : 0.5

    var edge = "top"
    var best = ny
    if (1 - ny < best) { edge = "bottom"; best = 1 - ny }
    if (nx < best) { edge = "left"; best = nx }
    if (1 - nx < best) { edge = "right"; best = 1 - nx }
    return edge
  }

  function beginBarMove(window) {
    barMoveWindow = window
    barMoveScreen = window ? window.screen : null
    barMoveCandidate = position
    barMoveActive = true
  }

  function updateBarMove(screenPoint) {
    if (!barMoveActive || !barMoveScreen) return
    barMoveCandidate = nearestScreenEdge(screenPoint, barMoveScreen)
  }

  function clearBarMove() {
    barMoveActive = false
    barMoveCandidate = ""
    barMoveWindow = null
    barMoveScreen = null
  }

  function finishBarMove() {
    var edge = barMoveCandidate
    if (!barMoveActive || !edge || edge === position) {
      clearBarMove()
      return
    }

    clearBarMove()
    setBarPosition(edge)
  }

  function setBarPosition(value) {
    var next = normalizePosition(value)
    if (root.shell && typeof root.shell.mutateShellConfig === "function") {
      root.shell.mutateShellConfig(function(config) {
        if (!Util.isPlainObject(config.bar)) config.bar = {}
        config.bar.position = next
      })
    } else {
      root.position = next
    }
  }

  function captureBarDragGhost(slot) {
    var item = slot && slot.activeItem ? slot.activeItem : null
    barDragImageUrl = ""
    if (!item || typeof item.grabToImage !== "function") return

    var grabWidth = Math.max(1, Math.ceil(item.width || item.implicitWidth || slot.width || 1))
    var grabHeight = Math.max(1, Math.ceil(item.height || item.implicitHeight || slot.height || 1))
    item.grabToImage(function(result) {
      if (root.barDragSource !== slot || !result || !result.url) return
      root.barDragImageUrl = result.url
    }, Qt.size(grabWidth, grabHeight))
  }

  // Where the open panel's card stands (reported by KeyboardPanel through
  // notePopoutCard, as in upstream omarchy.bar), so a fused bar can draw the
  // joint that runs from the bar into the card (PopoutJoint below).
  property var popoutCard: null
  function popoutSectionOf(owner) {
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) return String(slot.region || "")
    }
    return ""
  }
  function notePopoutCard(card) {
    popoutCard = card ? { screen: String(card.screen || ""), section: popoutSectionOf(activePopout),
                          x: Number(card.x) || 0, y: Number(card.y) || 0,
                          width: Number(card.width) || 0, height: Number(card.height) || 0 } : null
  }
  function popoutCardFor(owner) {
    var card = popoutCard
    if (!card || !card.section || card.section !== popoutSectionOf(owner)) return null
    return { screen: card.screen, x: card.x, y: card.y, width: card.width, height: card.height }
  }

  function requestPopout(owner) {
    if (activePopout === owner) return
    if (activePopout) {
      if ("closeForPopoutSwitch" in activePopout) activePopout.closeForPopoutSwitch()
      else if ("close" in activePopout) activePopout.close()
    }
    activePopout = owner
  }

  function releasePopout(owner) {
    if (activePopout === owner) {
      activePopout = null
      popoutCard = null
    }
  }

  readonly property bool vertical: position === "left" || position === "right"
  readonly property int barSize: vertical ? Style.bar.sizeVertical : Style.bar.sizeHorizontal

  function normalizePosition(value) {
    return BarModel.normalizePosition(value)
  }

  // Apply tray-pinning on top of the shared layout normalization so the
  // bar host and scriptable config helpers can't drift on entry shape.
  function normalizeLayout(layout) {
    var normalized = Util.normalizeLayout(Util.isPlainObject(layout) ? layout : fallbackBarConfig.layout)
    return {
      left:   pinTrayToInner(normalized.left,   "left"),
      center: pinTrayToInner(normalized.center, "center"),
      right:  pinTrayToInner(normalized.right,  "right")
    }
  }

  // The tray drawer reveals inward (away from the bar edge). Place it at the
  // section's inner edge: start of the right section, end of the left/center
  // sections. The drawer's reserved space then sits next to the bar center,
  // not stranded mid-section.
  function pinTrayToInner(entries, section) {
    return BarModel.pinTrayToInner(entries, section)
  }

  function applyBarConfig() {
    var config = Util.isPlainObject(barConfig) ? barConfig : fallbackBarConfig

    position = normalizePosition(config.position)
    var look = config.background || (config.transparent === true ? "none" : "opaque")
    setRequestedTransparency(look === "none")
    if (look !== "none") glassy = look === "glassy"
    var opacity = Number(config.glassOpacity)
    glassOpacity = isFinite(opacity) && opacity >= 0.05 && opacity <= 1 ? opacity : 0.35
    if (look !== glassSyncedLook) {
      glassSyncedLook = look
      Util.execDetached("omarchy-bar sync-glass")
    }
    islands = config.islands !== false
    fusedSetting = config.fused === undefined ? "rail" : config.fused
    zenAmbient = config.zenAmbient !== false
    hamster = config.hamster !== false
    var monitors = Array.isArray(config.monitors) ? config.monitors : []
    if (JSON.stringify(monitors) !== JSON.stringify(barMonitors)) barMonitors = monitors
    centerAnchor = Util.canonicalWidgetId(config.centerAnchor || "")

    // layoutEntries feeds plain JS arrays to the module Repeaters, and QML
    // cannot diff those: reassigning layoutConfig rebuilds every widget on
    // every monitor. When a shell.json write only changed inline widget
    // settings, patch the live layout and running widgets in place instead.
    var next = normalizeLayout(config.layout)
    var delta = BarModel.inlineSettingsDelta(layoutConfig, next)
    if (delta) {
      applySettingsDelta(delta)
      return
    }
    layoutConfig = next
    barConfigSerial++
  }

  function applySettingsDelta(delta) {
    for (var i = 0; i < delta.length; i++) {
      var change = delta[i]
      layoutConfig[change.region][change.index] = change.entry
      var settings = entrySettings(change.entry)
      for (var s = 0; s < moduleSlots.length; s++) {
        var slot = moduleSlots[s]
        if (!slot || slot.region !== change.region || slot.moduleName !== entryId(change.entry)) continue
        var item = slot.activeItem
        if (item && "settings" in item) item.settings = settings
      }
    }
  }

  onBarConfigChanged: applyBarConfig()

  // A side rail is short of room, so an entry can stay off it with
  // "rail": false (it still shows on a top or bottom bar). Only what is drawn
  // is filtered; layout edits keep working on the full list.
  function shownEntries(entries) {
    if (!vertical) return entries
    return entries.filter(function(e) { return !(e && typeof e === "object" && e.rail === false) })
  }

  function layoutEntries(region) {
    var serial = barConfigSerial
    var entries = layoutConfig ? layoutConfig[region] : null
    return Array.isArray(entries) ? entries : []
  }

  // Tab order for the panels in one bar region. Scoped to a single bar surface
  // so tabbing walks the bar the open panel belongs to instead of hopping the
  // panel to another monitor's copy of the same widget.
  function panelNavigationSlots(region, window) {
    var entries = layoutEntries(region)
    var slots = []
    for (var i = 0; i < entries.length; i++) {
      var id = entryId(entries[i])
      for (var j = 0; j < moduleSlots.length; j++) {
        var slot = moduleSlots[j]
        if (!slot || slot.region !== region || slot.moduleName !== id) continue
        if (window && !sameWindow(slotWindow(slot), window)) continue
        var item = slot.activeItem
        if (!item || item.visible !== true || slot.visible !== true || slot.width <= 0 || slot.height <= 0) continue
        if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
        slots.push(slot)
        break
      }
    }
    return slots
  }

  // The Nth panel in a bar region, counted the way the bar reads: layout order,
  // and only the panels actually on screen. A widget with no panel (the tray)
  // and one that is hiding itself are passed over, so the number lands on the
  // Nth panel icon the user can see rather than the Nth layout entry.
  // One-based, because it exists for hotkeys; anything else lands on no slot.
  //
  // Counting any bar surface is enough: every monitor lays its bar out from the
  // one layout, and summoning the id routes through pickPanelSlot, which opens
  // the focused monitor's copy whichever surface was counted.
  function panelWidgetIdAt(region, index) {
    var slots = panelNavigationSlots(String(region || ""), null)
    var slot = slots[Math.round(Number(index)) - 1]
    return slot ? String(slot.moduleName || "") : ""
  }

  function switchPanelFrom(owner, direction) {
    if (!owner) return false

    var currentSlot = null
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (slot && slot.activeItem === owner) {
        currentSlot = slot
        break
      }
    }
    if (!currentSlot) return false

    var slots = panelNavigationSlots(currentSlot.region, slotWindow(currentSlot))
    if (slots.length < 2) return false

    var currentIndex = -1
    for (var j = 0; j < slots.length; j++) {
      if (slots[j] === currentSlot) {
        currentIndex = j
        break
      }
    }
    if (currentIndex < 0) return false

    var step = direction < 0 ? -1 : 1
    var nextSlot = slots[(currentIndex + step + slots.length) % slots.length]
    if (!nextSlot || !nextSlot.activeItem || nextSlot.activeItem === owner) return false

    nextSlot.activeItem.open()
    return true
  }

  // Every live instance of a widget id. A bar surface is built per monitor, so
  // a widget that appears once in the layout is still live once per screen.
  function moduleWidgets(pluginId) {
    var id = String(pluginId || "")
    var items = []
    if (!id) return items
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem || slot.moduleName !== id) continue
      items.push(slot.activeItem)
    }
    return items
  }

  function slotScreenName(slot) {
    var window = slotWindow(slot)
    return window && window.screen ? String(window.screen.name || "") : ""
  }

  // The output Hyprland has focused, which is where a keyboard-summoned panel
  // belongs. Empty until Hyprland reports one, which leaves panel routing on
  // its per-monitor fallback rather than guessing at an output.
  function focusedScreenName() {
    var monitor = Hyprland.focusedMonitor
    return monitor ? String(monitor.name || "") : ""
  }

  // Resolve the live bar-widget instance for a plugin id (e.g. "omarchy.bluetooth").
  // Only widgets that expose popup open/close methods count; plain indicators
  // (clock, workspaces, tray) return null. Used by shell.summon/toggle so
  // panel hotkeys route through the bar instead of a per-target IPC handler
  // that only reaches whichever per-monitor instance claimed the target.
  function findPanelWidget(pluginId) {
    var id = String(pluginId || "")
    if (!id) return null
    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || !slot.activeItem) continue
      if (slot.moduleName !== id) continue
      var item = slot.activeItem
      if (typeof item.open !== "function" || typeof item.close !== "function" || item.opened === undefined) continue
      candidates.push({ slot: slot, screenName: slotScreenName(slot), opened: item.opened === true })
    }
    // One copy per monitor, plus a zero-size placeholder for anchored center
    // modules. See BarModel.pickPanelSlot for which one a hotkey acts on.
    var chosen = BarModel.pickPanelSlot(candidates, focusedScreenName())
    return chosen ? chosen.activeItem : null
  }

  function summonBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.open !== "function") return false
    item.open()
    return true
  }

  function hideBarWidget(pluginId) {
    var item = findPanelWidget(pluginId)
    if (!item || typeof item.close !== "function") return false
    item.close()
    return true
  }

  function isBarWidgetOpen(pluginId) {
    var item = findPanelWidget(pluginId)
    return !!item && item.opened === true
  }

  function entrySettings(entry) {
    return BarModel.entrySettings(entry)
  }

  function entryId(entry) {
    return BarModel.entryId(entry)
  }

  function moduleString(entry, key, fallback) {
    return BarModel.moduleString(entry, key, fallback)
  }

  function entryIndex(entries, name) {
    return BarModel.entryIndex(entries, name)
  }

  function entriesBefore(entries, name) {
    return BarModel.entriesBefore(entries, name)
  }

  function entriesAfter(entries, name) {
    return BarModel.entriesAfter(entries, name)
  }

  function canonicalWidgetId(name) {
    return Util.canonicalWidgetId(name)
  }

  function expandPath(path) {
    return BarModel.expandPath(path, home)
  }

  function customModuleSafeName(name) {
    return BarModel.customModuleSafeName(name)
  }

  function customModuleType(entry) {
    return BarModel.customModuleType(entry)
  }

  function customModuleSource(entry) {
    var source = BarModel.customModulePath(entry, home, omarchyConfigDir)
    return source ? Util.fileUrl(source) : ""
  }

  Component.onCompleted: applyBarConfig()

  // Revealing the indicators widens their section, which can slide a neighbour
  // under a stationary pointer. Collapsing on that un-hover would move it back
  // out and re-open the peek, so hold until the pointer leaves the bar.
  function setCenterSectionHovered(hovered) {
    centerSectionHovered = hovered
    if (hovered) {
      centerSectionRevealTimer.stop()
      centerSectionRevealHeld = true
    } else {
      centerSectionRevealTimer.restart()
    }
  }

  function setBarHovered(hovered) {
    barHoverCount = Math.max(0, barHoverCount + (hovered ? 1 : -1))
    if (barHoverCount === 0) centerSectionRevealTimer.restart()
  }

  function setCenterHoverRevealSuppressed(value) {
    centerHoverRevealSuppressed = !!value
  }

  Timer {
    id: centerSectionRevealTimer
    interval: 120
    // Collapse only. Opening the peek is the center section's own gesture, done
    // in setCenterSectionHovered, so a timer left pending by a pointer that dipped
    // off the bar and came back cannot reveal indicators it never pointed at.
    onTriggered: if (!root.centerSectionHovered && !root.barHovered) root.centerSectionRevealHeld = false
  }

  function run(command) {
    if (!command) return

    Util.execDetached(command)
  }

  function toggleTransparency() {
    var nextTransparent = !(root.requestedTransparent === true)
    if (root.shell && typeof root.shell.mutateShellConfig === "function") {
      root.shell.mutateShellConfig(function(config) {
        if (!Util.isPlainObject(config.bar)) config.bar = {}
        config.bar.transparent = nextTransparent
      })
    } else {
      root.setRequestedTransparency(nextTransparent)
    }
  }

  function rawLayoutSection(config, region) {
    if (!Util.isPlainObject(config.bar)) config.bar = {}
    if (!Util.isPlainObject(config.bar.layout)) config.bar.layout = {}
    if (!Array.isArray(config.bar.layout[region])) config.bar.layout[region] = []

    return config.bar.layout[region]
  }

  function rawEntryIndex(entries, name) {
    for (var i = 0; i < entries.length; i++) {
      if (root.entryId(entries[i]) === name) return i
    }

    return -1
  }

  function moveModuleInConfig(config, fromRegion, fromName, toRegion, beforeName) {
    var fromEntries = rawLayoutSection(config, fromRegion)
    var toEntries = rawLayoutSection(config, toRegion)
    var fromIndex = rawEntryIndex(fromEntries, fromName)
    if (fromIndex < 0) return false

    var toIndex = beforeName ? rawEntryIndex(toEntries, beforeName) : toEntries.length
    if (toIndex < 0) toIndex = toEntries.length

    if (fromRegion === toRegion && fromIndex === toIndex) return false

    var movedEntry = fromEntries[fromIndex]
    fromEntries.splice(fromIndex, 1)

    if (fromRegion === toRegion && fromIndex < toIndex) toIndex -= 1
    if (toIndex < 0) toIndex = 0
    if (toIndex > toEntries.length) toIndex = toEntries.length
    if (fromRegion === toRegion && fromIndex === toIndex) {
      fromEntries.splice(fromIndex, 0, movedEntry)
      return false
    }

    toEntries.splice(toIndex, 0, movedEntry)
    return true
  }

  function dropBarModule(source, toRegion, beforeName) {
    if (!source || !source.region || !source.moduleName || !toRegion) return false
    if (source.region === toRegion && source.moduleName === beforeName) return false
    if (!root.shell || typeof root.shell.mutateShellConfig !== "function") return false

    var changed = false
    root.shell.mutateShellConfig(function(config) {
      changed = moveModuleInConfig(config, source.region, source.moduleName, toRegion, beforeName)
    })
    return changed
  }

  function moduleDropAtScene(scenePoint, sourceSlot) {
    var sourceWindow = root.slotWindow(sourceSlot) || root.barDragWindow
    if (sourceWindow && sourceWindow.contentItem) {
      var barPoint = sourceWindow.contentItem.mapFromItem(null, scenePoint.x, scenePoint.y)
      if (barPoint.x < 0 || barPoint.x > sourceWindow.contentItem.width ||
          barPoint.y < 0 || barPoint.y > sourceWindow.contentItem.height)
        return null
    }

    var candidates = []
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || slot === sourceSlot || !slot.visible || slot.width <= 0 || slot.height <= 0) continue
      if (sourceWindow && !root.sameWindow(root.slotWindow(slot), sourceWindow)) continue

      var slotPoint = { x: slot.x, y: slot.y }
      try {
        slotPoint = slot.mapToItem(null, 0, 0)
      } catch (e) {
      }

      candidates.push({
        slot: slot,
        x: slotPoint.x,
        y: slotPoint.y,
        width: slot.width,
        height: slot.height
      })
    }

    return BarModel.nearestDropTarget(candidates, scenePoint, root.vertical)
  }

  function visibleModuleSlot(region, name, sourceSlot) {
    var sourceWindow = root.slotWindow(sourceSlot) || root.barDragWindow
    for (var i = 0; i < moduleSlots.length; i++) {
      var slot = moduleSlots[i]
      if (!slot || slot === sourceSlot || slot.region !== region || slot.moduleName !== name ||
          !slot.visible || slot.width <= 0 || slot.height <= 0) continue
      if (sourceWindow && !root.sameWindow(root.slotWindow(slot), sourceWindow)) continue
      return slot
    }

    return null
  }

  function nextVisibleModuleName(region, afterName, sourceSlot) {
    var entries = layoutEntries(region)
    var found = false
    for (var i = 0; i < entries.length; i++) {
      var name = entryId(entries[i])
      if (!found) {
        found = name === afterName
        continue
      }

      if (visibleModuleSlot(region, name, sourceSlot)) return name
    }

    return ""
  }

  function dropBarModuleAtTarget(sourceSlot, targetSlot, afterTarget) {
    if (!sourceSlot || !targetSlot) return false

    var beforeName = afterTarget ? nextVisibleModuleName(targetSlot.region, targetSlot.moduleName, sourceSlot) : targetSlot.moduleName
    return dropBarModule(sourceSlot, targetSlot.region, beforeName)
  }

  function moduleTargetClickable(target) {
    return target
      && target.visible !== false
      && target.opacity !== 0
      && target.interactive !== false
      && target.pressable !== false
      && target.concealed !== true
      && typeof target.triggerPress === "function"
  }

  function moduleClickTargetAt(slot, localX, localY) {
    for (var i = clickTargets.length - 1; i >= 0; i--) {
      var target = clickTargets[i]
      if (!moduleTargetClickable(target)) continue

      var targetPoint = { x: localX, y: localY }
      try {
        targetPoint = slot.mapToItem(target, localX, localY)
      } catch (e) {
        continue
      }

      if (targetPoint.x >= 0 && targetPoint.x <= target.width &&
          targetPoint.y >= 0 && targetPoint.y <= target.height) {
        return target
      }
    }

    if (moduleTargetClickable(slot.activeItem)) return slot.activeItem
    return null
  }

  function pressModuleClickTarget(slot, button, localX, localY) {
    var target = moduleClickTargetAt(slot, localX, localY)
    if (!target) return false

    target.triggerPress(button)
    return true
  }

  function colorHex(colorValue) {
    var c = colorValue
    if (typeof c === "string") c = Qt.color(c)
    function hexChannel(value) {
      var s = Math.round(Util.clamp(value, 0, 1) * 255).toString(16)
      return s.length < 2 ? "0" + s : s
    }
    return "#" + hexChannel(c.r) + hexChannel(c.g) + hexChannel(c.b)
  }

  function setRequestedTransparency(value) {
    var nextTransparent = value === true
    requestedTransparent = nextTransparent
    if (!nextTransparent) {
      foregroundAnimationEnabled = false
      useTransparentForeground = false
      transparent = false
      transparentForeground = themeForeground
      restoreForegroundAnimation()
      return
    }
    scheduleTransparentForegroundRefresh()
  }

  function restoreForegroundAnimation() {
    Qt.callLater(function() {
      Qt.callLater(function() { root.foregroundAnimationEnabled = true })
    })
  }

  function scheduleTransparentForegroundRefresh() {
    if (!requestedTransparent) {
      transparentForeground = themeForeground
      return
    }
    transparentForegroundTimer.restart()
  }

  function refreshTransparentForeground() {
    if (!requestedTransparent || transparentForegroundProc.running) return

    transparentForegroundProc.command = [
      "omarchy-bar-text-color",
      root.position,
      String(root.barSize),
      colorHex(root.themeForeground),
      colorHex(root.themeContrastForeground)
    ]
    transparentForegroundProc.running = true
  }

  onRequestedTransparentChanged: scheduleTransparentForegroundRefresh()
  onPositionChanged: scheduleTransparentForegroundRefresh()
  onThemeForegroundChanged: scheduleTransparentForegroundRefresh()
  onThemeContrastForegroundChanged: scheduleTransparentForegroundRefresh()

  Timer {
    id: transparentForegroundTimer
    interval: 120
    repeat: false
    onTriggered: root.refreshTransparentForeground()
  }

  Process {
    id: transparentForegroundProc
    stdout: SplitParser {
      onRead: function(line) {
        var value = String(line || "").trim()
        if (!/^#[0-9A-Fa-f]{6}$/.test(value)) return

        root.foregroundAnimationEnabled = false
        root.transparentForeground = value
        if (root.requestedTransparent) {
          root.useTransparentForeground = true
          root.transparent = true
        }
        root.restoreForegroundAnimation()
      }
    }
  }

  FileView {
    path: root.stateHome + "/omarchy/current"
    watchChanges: true
    printErrors: false
    onFileChanged: root.scheduleTransparentForegroundRefresh()
  }

  function runProcess(process) {
    if (!process.running)
      process.running = true
  }

  function showTooltip(target, text) {
    clearTooltip()

    if (!targetTooltipHovered(target) || !text) {
      tooltipRequest += 1
      return
    }

    var request = tooltipRequest + 1
    tooltipRequest = request
    pendingTooltipTarget = target
    pendingTooltipText = text

    Qt.callLater(function() {
      if (request !== tooltipRequest) return
      if (!targetTooltipHovered(pendingTooltipTarget)) {
        clearTooltip()
        return
      }
      tooltipTarget = pendingTooltipTarget
      tooltipText = pendingTooltipText
      pendingTooltipTarget = null
      pendingTooltipText = ""
      tooltipTimer.restart()
    })
  }

  function hideTooltip(target) {
    if (tooltipTarget !== target && pendingTooltipTarget !== target) return

    tooltipRequest += 1
    clearTooltip()
  }

  Timer {
    id: tooltipTimer
    interval: 400
    onTriggered: {
      if (root.targetTooltipHovered(root.tooltipTarget)) root.tooltipShown = true
      else root.clearTooltip()
    }
  }

  Timer {
    interval: 100
    running: root.tooltipShown
    repeat: true
    onTriggered: if (!root.targetTooltipHovered(root.tooltipTarget)) root.hideTooltip(root.tooltipTarget)
  }

  // omarchy-theme-set swaps the whole theme directory, which can strand a watch
  // on a file inside it; theme.name is rewritten on every switch, so watch that
  // and re-read the style from there (same trigger as jaf.workspaces).
  FileView {
    path: root.stateHome + "/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); islandStyleFile.reload() }
  }
  FileView {
    id: islandStyleFile
    path: root.stateHome + "/omarchy/current/theme/islands.style"
    printErrors: false
    onLoaded: {
      var v = text().replace(/^\s+|\s+$/g, "")
      root.islandStyle = ["soft", "ink", "neon", "hard", "chamfer", "underline", "instrument", "hud", "heisei", "heisei-titleless"].indexOf(v) !== -1 ? v : "soft"
    }
    onLoadFailed: root.islandStyle = "soft"
  }

  // Zen mode (hypr/zen.lua): on a zen workspace that has an app, this screen's
  // bar folds away (parked, and never reserving space) until jaf.frame's top
  // edge asks for a peek; with no app the workspace is a home screen and the
  // bar stays. The zen workspaces come from zen.lua's state file.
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
    path: root.home + "/.local/state/jaf/zen.json"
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
  function zenWorkspaceOf(screen) {
    var mon = zenMonitorOf(screen)
    var ws = mon ? mon.activeWorkspace : null
    return ws && root.zenName(ws.name) ? ws : null
  }
  function zenHides(screen) {
    var ws = zenWorkspaceOf(screen)
    return ws !== null && ws.toplevels.values.length > 0
  }
  // The screen whose bar is peeking (jaf.frame's "bar" zone action). It stays
  // while the pointer is on the bar or one of its panels is open.
  property string zenPeekScreen: ""
  // Ambient pill on a zen screen while its bar is folded away: the time and
  // the battery, faint and click-through, at the bar's end of the screen.
  // shell.json bar block "zenAmbient": false turns it off (jaf-rice: In zen).
  property bool zenAmbient: true
  Timer {
    id: zenPeekTimer
    interval: 900
    onTriggered: {
      if (root.barHovered || root.activePopout) restart()
      else root.zenPeekScreen = ""
    }
  }

  // Presence of the `bar-off` flag = bar hidden. Watching the parent toggles
  // directory because FileView can't observe a file that doesn't exist yet,
  // and the flag is created/removed by `omarchy-toggle-bar`.
  Process {
    id: barHiddenProbe
    running: true
    command: ["bash", "-c", "[[ -f $HOME/.local/state/omarchy/toggles/bar-off ]] && echo yes || echo no"]
    stdout: SplitParser { onRead: function(line) { root.barHidden = String(line).trim() === "yes" } }
  }
  FileView {
    path: root.home + "/.local/state/omarchy/toggles"
    watchChanges: true
    printErrors: false
    onFileChanged: barHiddenProbe.running = true
  }

  // The directory watch can permanently stop delivering events after flag
  // changes land in quick succession, stranding the bar off screen until the
  // shell restarts. `omarchy-toggle-bar` nudges this after flipping the flag
  // so the probe re-reads it even when the watch has gone quiet.
  IpcHandler {
    target: "omarchy.bar"

    // Start rather than restart: a probe already in flight was launched by the
    // directory watch after the flag flipped, so its answer is current, and
    // killing it here can swallow the result entirely.
    function syncHidden(): void {
      barHiddenProbe.running = true
    }

    // Zen: show this screen's folded-away bar until the pointer leaves it.
    function zenPeek(screen: string): void {
      root.zenPeekScreen = String(screen)
      zenPeekTimer.restart()
    }
  }

  Variants {
    model: root.barScreens

    delegate: Component {
      BarPanel {
        required property var modelData

        screen: modelData
      }
    }
  }

  Variants {
    model: root.barScreens

    delegate: Component {
      PopoutJoint {
        required property var modelData

        screen: modelData
      }
    }
  }

  Variants {
    model: root.barScreens

    delegate: Component {
      DragGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  Variants {
    model: root.barScreens

    delegate: Component {
      BarMoveGhostPanel {
        required property var modelData

        screen: modelData
        ghostScreen: modelData
      }
    }
  }

  Variants {
    model: root.barScreens

    delegate: Component {
      ZenAmbient {
        required property var modelData

        target: modelData
        screen: modelData
      }
    }
  }

  // Zen's notch: while a zen screen's bar is folded away, the time, the
  // status icons and the battery sit in a notch hanging from the middle of
  // the top edge, in the bar's colour, rounded at the bottom and joined to the
  // edge by inward curves like jaf.frame's drawers (whose outline wraps it:
  // its rectangle goes over by IPC). Click-through; it steps aside while the
  // bar peeks.
  component ZenAmbient: PanelWindow {
    id: ambient
    // The screen from the delegate, not `screen`: reading the window's own
    // screen in the binding that maps it loops.
    property var target: null
    readonly property bool shown: root.zenAmbient && !root.barHidden && target !== null
      && root.zenHides(target) && root.zenPeekScreen !== String(target.name)
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: !!battery && battery.isPresent
    readonly property real level: hasBattery ? Math.max(0, Math.min(1, battery.percentage)) : 0
    readonly property bool low: hasBattery && UPower.onBattery && level < 0.2
    // Charging right now (not plugged in and holding at a charge limit).
    readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
    property date now: new Date()
    // From the status read below.
    property int wifi: -1          // signal %, -1 without Wi-Fi
    property bool ethernet: false
    property int btDevices: 0
    property bool dnd: false
    property bool recording: false
    property real recSince: 0      // when the recording started (ms)
    property date tick: new Date() // a second's tick while recording

    visible: shown
    // Anchored to the top only: layer-shell centres it along the edge, and
    // the surface is the notch plus its two joins.
    anchors { top: true }
    readonly property int fillet: Math.max(Math.max(0, Style.cornerRadius), 8)   // as jaf.frame's fillet0
    readonly property int round: Math.max(0, Style.cornerRadius)
    readonly property real notchW: statusRow.implicitWidth + 28
    readonly property real notchH: 30
    implicitWidth: notchW + fillet * 2
    implicitHeight: notchH
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    color: "transparent"
    surfaceFormat.opaque: false
    mask: Region {}
    WlrLayershell.namespace: "jaf-zen-ambient"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Timer {
      interval: 15000
      repeat: true
      running: ambient.shown
      triggeredOnStart: true
      onTriggered: ambient.now = new Date()
    }
    Process {
      id: statusProc
      command: ["bash", "-c",
        "nmcli -t -f TYPE,STATE dev 2>/dev/null | grep -q '^ethernet:connected' && echo ETH; " +
        "nmcli -t -f IN-USE,SIGNAL dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"*\" {print \"WIFI \" $2; exit}'; " +
        "echo \"BT $(bluetoothctl devices Connected 2>/dev/null | grep -c '^Device')\"; " +
        "echo \"DND $(omarchy-shell notifications isDnd 2>/dev/null)\"; " +
        "if omarchy-capture-screenrecording --status >/dev/null 2>&1; then " +
        "p=$(cat \"${XDG_RUNTIME_DIR:-/tmp}/omarchy-screenrecord-pid\" 2>/dev/null); " +
        "echo \"REC $(ps -o etimes= -p \"${p:-0}\" 2>/dev/null | tr -d ' ')\"; fi; true"]
      stdout: StdioCollector {
        onStreamFinished: {
          var wifi = -1, eth = false, bt = 0, dnd = false, rec = false
          text.split("\n").forEach(function(line) {
            var f = line.trim().split(" ")
            if (f[0] === "ETH") eth = true
            else if (f[0] === "WIFI") wifi = parseInt(f[1]) || 0
            else if (f[0] === "BT") bt = parseInt(f[1]) || 0
            else if (f[0] === "DND") dnd = f[1] === "on"
            else if (f[0] === "REC") {
              rec = true
              // The start from the recorder's own age, read every time.
              var secs = parseInt(f[1])
              if (isFinite(secs)) ambient.recSince = Date.now() - secs * 1000
              else if (ambient.recSince === 0) ambient.recSince = Date.now()
            }
          })
          if (!rec) ambient.recSince = 0
          ambient.wifi = wifi; ambient.ethernet = eth; ambient.btDevices = bt; ambient.dnd = dnd; ambient.recording = rec
        }
      }
    }
    Timer {
      interval: 5000
      repeat: true
      running: ambient.shown
      triggeredOnStart: true
      onTriggered: if (!statusProc.running) statusProc.running = true
    }

    Timer {
      interval: 1000
      repeat: true
      running: ambient.shown && ambient.recording
      onTriggered: ambient.tick = new Date()
    }
    function elapsed() {
      if (!ambient.recording || ambient.recSince <= 0) return "0:00"
      var t = Math.max(0, Math.floor((ambient.tick.getTime() - ambient.recSince) / 1000))
      var h = Math.floor(t / 3600), m = Math.floor(t % 3600 / 60), sec = t % 60
      return (h > 0 ? h + ":" + (m < 10 ? "0" : "") : "") + m + ":" + (sec < 10 ? "0" : "") + sec
    }

    readonly property real iconSize: Style.font.body + 1

    // The notch: body, rounded bottom corners and the two joins in one shape.
    Shape {
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        readonly property real pw: ambient.width
        readonly property real ph: ambient.notchH
        readonly property real pf: ambient.fillet
        readonly property real pr: Math.min(ambient.round > 0 ? ambient.round : 4, ph / 2)
        strokeWidth: -1
        // Solid: the bar's own fill is see-through in island mode.
        fillColor: Commons.Color.bar.background
        PathSvg {
          path: {
            var W = parent.pw, H = parent.ph, f = parent.pf, r = parent.pr
            return "M 0 0 L " + W + " 0 A " + f + " " + f + " 0 0 0 " + (W - f) + " " + f
              + " L " + (W - f) + " " + (H - r) + " A " + r + " " + r + " 0 0 1 " + (W - f - r) + " " + H
              + " L " + (f + r) + " " + H + " A " + r + " " + r + " 0 0 1 " + f + " " + (H - r)
              + " L " + f + " " + f + " A " + f + " " + f + " 0 0 0 0 0 Z"
          }
        }
      }
    }

    // Tell jaf.frame where the notch body is, for its outline.
    Timer {
      id: notchSync
      interval: 60
      onTriggered: Quickshell.execDetached(["omarchy-shell", "jaf.frame", "notchRect", String(ambient.target ? ambient.target.name : ""),
        ambient.shown ? JSON.stringify({ x: Math.round((ambient.screen.width - ambient.notchW) / 2), y: 0, w: ambient.notchW, h: ambient.notchH }) : ""])
    }
    onShownChanged: notchSync.restart()
    onNotchWChanged: notchSync.restart()

    Item {
      id: statusContent
      anchors.fill: parent

      // The time, a dot, then recording, do not disturb, Bluetooth, network
      // and the battery, all on one line: the texts share a baseline, and the
      // drawn shapes and the Nerd Font glyphs are centred on the middle of the
      // digits (their cap height) by their measured ink, not their line box,
      // which centres too high for text and anywhere at all for glyphs.
      FontMetrics { id: statusFont; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }
      // The digits' ink (FontMetrics has no cap height here): how far their
      // tops stand above the baseline.
      TextMetrics { id: digitInk; font: statusFont.font; text: "0" }
      TextMetrics { id: iconInk; font.family: root.fontFamily; font.pixelSize: ambient.iconSize; text: "󰤨" }
      Row {
        id: statusRow
        anchors.horizontalCenter: parent.horizontalCenter
        height: parent.height
        spacing: 9
        // The shared baseline, and the middle of the digits above it.
        readonly property real capH: -digitInk.tightBoundingRect.y
        readonly property real base: Math.round(height / 2 + capH / 2)
        readonly property real mid: base - capH / 2
        // Where a glyph Text's top goes so its ink is centred on `mid`.
        function glyphY(t, ink) { return Math.round(mid - (ink.tightBoundingRect.y + ink.tightBoundingRect.height / 2) - t.baselineOffset) }

        Text {
          id: clock
          y: statusRow.base - baselineOffset
          text: Qt.formatTime(ambient.now, "HH:mm")
          color: root.foreground
          font: statusFont.font
        }
        Item {
          width: 3; height: parent.height
          Rectangle {
            y: Math.round(statusRow.mid - 1.5)
            width: 3; height: 3; radius: 1.5
            color: root.foreground
            opacity: 0.6
          }
        }
        // Recording: a red dot and the time it has run.
        Item {
          visible: ambient.recording
          width: recTime.x + recTime.implicitWidth
          height: parent.height
          Rectangle {
            y: Math.round(statusRow.mid - 4)
            width: 8; height: 8; radius: 4
            color: Commons.Color.urgent
          }
          Text {
            id: recTime
            x: 13
            y: statusRow.base - baselineOffset
            text: ambient.elapsed()
            color: Commons.Color.urgent
            font: statusFont.font
          }
        }
        Text {
          id: dndGlyph
          visible: ambient.dnd
          y: statusRow.glyphY(dndGlyph, dndInk)
          text: "󰂛"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: ambient.iconSize
          TextMetrics { id: dndInk; font: dndGlyph.font; text: dndGlyph.text }
        }
        Text {
          id: btGlyph
          visible: ambient.btDevices > 0
          y: statusRow.glyphY(btGlyph, btInk)
          text: "󰂱"
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: ambient.iconSize
          TextMetrics { id: btInk; font: btGlyph.font; text: btGlyph.text }
        }
        Text {
          id: netGlyph
          y: statusRow.glyphY(netGlyph, netInk)
          text: ambient.ethernet ? "󰈀"
            : ambient.wifi < 0 ? "󰤮"
            : ambient.wifi >= 75 ? "󰤨" : ambient.wifi >= 50 ? "󰤥" : ambient.wifi >= 25 ? "󰤢" : "󰤟"
          color: root.foreground
          opacity: !ambient.ethernet && ambient.wifi < 0 ? 0.55 : 1
          font.family: root.fontFamily
          font.pixelSize: ambient.iconSize
          // The full-strength glyph's ink, so weaker signals (fewer arcs,
          // same frame) keep the same place instead of hopping.
          TextMetrics { id: netInk; font: netGlyph.font; text: ambient.ethernet ? "󰈀" : "󰤨" }
        }
        // The battery, drawn rather than a font glyph so it sits level: a
        // body filled to the charge and a nub, centred on the digits.
        Item {
          visible: ambient.hasBattery
          width: 22; height: parent.height
          Rectangle {
            id: batBody
            y: Math.round(statusRow.mid - height / 2)
            width: 20; height: 11
            radius: 2.5
            color: "transparent"
            border.width: 1.5
            border.color: ambient.low ? Commons.Color.urgent : root.foreground
            Rectangle {
              x: 2.5; y: 2.5
              height: parent.height - 5
              width: Math.max(1.5, (parent.width - 5) * ambient.level)
              radius: 1
              color: ambient.low ? Commons.Color.urgent : (ambient.charging ? Commons.Color.accent : root.foreground)
            }
          }
          Rectangle {
            x: batBody.width
            y: Math.round(statusRow.mid - height / 2)
            width: 2; height: 5
            radius: 1
            color: ambient.low ? Commons.Color.urgent : root.foreground
          }
        }
        Text {
          visible: ambient.hasBattery
          y: statusRow.base - baselineOffset
          text: Math.round(ambient.level * 100) + "%" + (ambient.charging ? "+" : "")
          color: ambient.low ? Commons.Color.urgent : root.foreground
          font: statusFont.font
        }
      }
    }
  }

  component BarPanel: PanelWindow {
    id: barWindow

    // Hiding parks the bar just past its screen edge instead of unmapping it.
    // Unmapping frees the layer surface and the whole scene graph, so every
    // reveal has to rebuild them — new surface, re-shaped glyphs, re-uploaded
    // textures — which measures ~150ms against ~20ms to tear down. Parking
    // keeps the surface alive, so showing is only a margin change.
    visible: !remapGuard.remapping
    // Zen: over the app, never pushing it; parked unless peeking.
    readonly property bool zenHere: root.zenHides(barWindow.screen)
    readonly property bool parked: root.barHidden || (zenHere && root.zenPeekScreen !== barWindow.screen.name)
    exclusionMode: root.barHidden || zenHere ? ExclusionMode.Ignore : ExclusionMode.Auto

    ScreenMoveRemap {
      id: remapGuard
      window: barWindow
    }

    margins {
      top: barWindow.parked && root.position === "top" ? -(root.barSize + root.islandGap + root.islandExtra) : 0
      bottom: barWindow.parked && root.position === "bottom" ? -(root.barSize + root.islandGap + root.islandExtra) : 0
      left: barWindow.parked && root.position === "left" ? -root.barSize : 0
      right: barWindow.parked && root.position === "right" ? -root.barSize : 0
    }

    anchors {
      top: root.position === "top" || root.vertical
      bottom: root.position === "bottom" || root.vertical
      left: root.position === "left" || !root.vertical
      right: root.position === "right" || !root.vertical
    }

    implicitWidth: root.vertical ? root.barSize : 0
    implicitHeight: root.vertical ? 0 : root.barSize + root.islandGap + root.islandExtra
    color: root.transparent || (root.islandMode && !root.fused) ? "transparent" : root.fill
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "omarchy-bar"
    WlrLayershell.layer: WlrLayer.Top

    Loader {
      anchors.fill: parent
      sourceComponent: root.vertical ? verticalBar : horizontalBar

      // A child of the loader, not a sibling of the sections: an ancestor stays
      // hovered while the pointer is over a widget, where a sibling would lose
      // hover to the section the pointer entered.
      HoverHandler {
        onHoveredChanged: root.setBarHovered(hovered)
        // Unplugging a monitor destroys its bar without a leave event, which
        // would strand this surface's tally and hold the peek open for good.
        Component.onDestruction: if (hovered) root.setBarHovered(false)
      }
    }

    PopupWindow {
      id: tooltipWindow

      visible: root.tooltipShown && root.tooltipTarget !== null && root.tooltipText !== "" && root.targetBelongsToWindow(root.tooltipTarget, barWindow)
      color: "transparent"
      // On a fused side rail the tooltip is a popout: it slides out of the
      // rail in the bar's colour, flush with its edge, with the inside
      // corners curving into the rail (after Caelestia's bar popouts).
      readonly property bool railPop: root.fused && root.vertical
      // Joins and corners follow the theme's window rounding; square themes
      // get a square popout.
      readonly property int fillet: railPop ? Math.max(0, Style.cornerRadius) : 0
      implicitWidth: Math.ceil(railPop ? railBubble.bodyWidth : tooltipBubble.implicitWidth)
      implicitHeight: Math.ceil(railPop ? railBubble.bodyHeight + fillet * 2 : tooltipBubble.implicitHeight)
      onVisibleChanged: if (visible && railPop) railSlide.start()

      anchor {
        id: tooltipAnchor
        window: barWindow
        adjustment: PopupAdjustment.Slide
        edges: Edges.Top | Edges.Left
        gravity: Edges.Bottom | Edges.Right
        rect.width: 1
        rect.height: 1

        onAnchoring: {
          var target = root.tooltipTarget
          if (!root.targetBelongsToWindow(target, barWindow)) return

          var popupWidth = tooltipWindow.implicitWidth
          var popupHeight = tooltipWindow.implicitHeight
          var localX = target.width / 2 - popupWidth / 2
          var localY = target.height + 6

          if (tooltipWindow.railPop) {
            // Flush against the rail's outer edge, centred on the widget.
            var mid = barWindow.contentItem.mapFromItem(target, 0, target.height / 2 - popupHeight / 2)
            tooltipAnchor.rect.x = root.position === "left" ? barWindow.width : -popupWidth
            tooltipAnchor.rect.y = Math.round(mid.y)
            return
          }

          if (root.position === "bottom") {
            localY = -popupHeight - 6
          } else if (root.position === "left") {
            localX = target.width + 6
            localY = target.height / 2 - popupHeight / 2
          } else if (root.position === "right") {
            localX = -popupWidth - 6
            localY = target.height / 2 - popupHeight / 2
          }

          var point = barWindow.contentItem.mapFromItem(target, localX, localY)
          tooltipAnchor.rect.x = Math.round(point.x)
          tooltipAnchor.rect.y = Math.round(point.y)
        }
      }

      Item {
        id: railBubble
        visible: tooltipWindow.railPop
        width: tooltipWindow.width
        height: tooltipWindow.height
        clip: true
        readonly property bool onLeft: root.position === "left"
        readonly property int r: tooltipWindow.fillet
        readonly property real bodyWidth: railLabel.implicitWidth + 26
        readonly property real bodyHeight: railLabel.implicitHeight + 16

        Item {
          id: railSheet
          width: parent.width
          height: parent.height

          NumberAnimation {
            id: railSlide
            target: railSheet
            property: "x"
            from: railBubble.onLeft ? -railSheet.width : railSheet.width
            to: 0
            duration: Style.duration(170)
            easing.type: Easing.OutCubic
          }

          // Body: square on the rail side, rounded on the far side.
          Rectangle {
            x: 0; y: railBubble.r
            width: parent.width
            height: parent.height - railBubble.r * 2
            radius: Math.min(Style.cornerRadius, height / 2)
            color: root.fill
          }
          Rectangle {
            x: railBubble.onLeft ? 0 : parent.width - width
            y: railBubble.r
            width: Math.min(Math.max(1, Style.cornerRadius + 2), parent.width / 2)
            height: parent.height - railBubble.r * 2
            color: root.fill
          }
          RailFillet { atTop: true; onLeft: railBubble.onLeft; r: railBubble.r; color: root.fill }
          RailFillet { atTop: false; onLeft: railBubble.onLeft; r: railBubble.r; color: root.fill }

          Text {
            id: railLabel
            textFormat: Text.PlainText
            x: railBubble.onLeft ? 12 : 14
            y: railBubble.r + 8
            text: root.tooltipText
            color: root.barForeground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            lineHeight: 1.15
          }
        }
      }

      BorderSurface {
        id: tooltipBubble
        visible: !tooltipWindow.railPop
        implicitWidth: tooltipLabel.implicitWidth + 20
        implicitHeight: tooltipLabel.implicitHeight + 14
        color: Commons.Color.tooltip.background
        borderSpec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, 1)
        radius: Style.cornerRadius

        Text {
          id: tooltipLabel
          textFormat: Text.PlainText
          anchors.centerIn: parent
          text: root.tooltipText
          color: Commons.Color.tooltip.text
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
        }
      }
    }

    Component {
      id: horizontalBar

      Item {
        // The gap sits between the screen edge and the islands; the bar's
        // own band keeps its usual height so widgets lay out unchanged.
        anchors.fill: parent
        // Halo above and below, shadow below: the band stays barSize tall.
        anchors.topMargin: root.islandGlow + (root.position === "top" ? root.islandGap : 0)
        anchors.bottomMargin: root.islandGlow + root.islandShadow + (root.position === "bottom" ? root.islandGap : 0)

        Item {
          id: islandLayer
          anchors.fill: parent
          onWidthChanged: root.islandNudge()

          Repeater {
            model: root.islandSpans(islandLayer, root.islandTick)
            Island {
              required property var modelData
              spanX: modelData.x
              spanWidth: modelData.w
              titleIsland: modelData.title
            }
          }
        }

        // An ancestor of the modules, so it keeps reporting while the pointer
        // is over a widget (see the Loader's HoverHandler above).
        HoverHandler { id: bandHover }

        Hamster {
          anchors.fill: parent
          // Above the module rows, which may lay full-width input areas over
          // the band; the hamster only ever stands where no widget is.
          z: 1
          active: root.hamster && root.islandMode && !root.barHidden
          visible: active
          gaps: active ? root.freeSpans(islandLayer, 20) : []
          pointerX: bandHover.hovered ? bandHover.point.position.x : -1
          ink: root.themeForeground
          devicePixelRatio: barWindow.screen ? barWindow.screen.devicePixelRatio : 1
        }

        CenterModules { anchors.fill: parent }

        LeftModules {
          id: leftSection
          anchors.left: parent.left
          anchors.leftMargin: root.islandMode ? root.islandGap + root.islandPad : Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }

        RightModules {
          id: rightSection
          anchors.right: parent.right
          anchors.rightMargin: root.islandMode ? root.islandGap + root.islandPad : Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }

    Component {
      id: verticalBar

      Item {
        anchors.fill: parent

        // On a rail the end sections are tall (a status stack can take half
        // the height), so the centre section sits in the gap between them
        // rather than at the screen's midpoint, where it ended up underneath
        // the bottom stack.
        CenterModules {
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: railStart.bottom
          anchors.bottom: railEnd.top
        }

        LeftModules {
          id: railStart
          anchors.top: parent.top
          anchors.topMargin: Style.space(8)
          anchors.horizontalCenter: parent.horizontalCenter
        }

        RightModules {
          id: railEnd
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(8)
          anchors.horizontalCenter: parent.horizontalCenter
        }
      }
    }
  }

  Component { id: emptyModuleComponent; Item { implicitWidth: 0; implicitHeight: 0; visible: false } }

  component DragGhostPanel: PanelWindow {
    id: ghostWindow

    required property var ghostScreen
    readonly property bool screenMatches: root.barDragScreen === ghostScreen ||
      (root.barDragScreen && ghostScreen && root.barDragScreen.name && ghostScreen.name && root.barDragScreen.name === ghostScreen.name)
    readonly property bool active: root.barDragSource && root.barDragScreen && screenMatches
    readonly property var sourceItem: root.barDragSource ? root.barDragSource.activeItem : null
    readonly property int ghostPadding: Style.space(1)
    readonly property int ghostWidth: sourceItem ? Math.max(1, Math.ceil(sourceItem.width)) : 1
    readonly property int ghostHeight: sourceItem ? Math.max(1, Math.ceil(sourceItem.height)) : 1

    visible: active && sourceItem !== null
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-drag-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only drag feedback. Keep the input region empty so the ghost can
    // sit under the cursor without stealing the MouseArea's active pointer grab.
    mask: Region {}

    Item {
      visible: ghostWindow.visible
      x: Math.round(root.barDragScreenX - root.barDragOffsetX - ghostWindow.ghostPadding)
      y: Math.round(root.barDragScreenY - root.barDragOffsetY - ghostWindow.ghostPadding)
      width: ghostWindow.ghostWidth + ghostWindow.ghostPadding * 2
      height: ghostWindow.ghostHeight + ghostWindow.ghostPadding * 2

      BorderSurface {
        anchors.fill: parent
        color: root.transparent ? "transparent" : root.background
        borderSpec: Border.flat(root.barForeground, 1)
        radius: Math.min(Style.cornerRadius, height / 2)
        opacity: root.transparent ? 0.45 : 0.94
      }

      Image {
        anchors.fill: parent
        anchors.margins: ghostWindow.ghostPadding
        source: root.barDragImageUrl
        fillMode: Image.Stretch
        smooth: true
        opacity: 0.84
      }
    }

    Rectangle {
      readonly property var targetRect: root.barDragTargetGeometry

      visible: ghostWindow.active && targetRect !== null
      x: targetRect ? Math.round(targetRect.x) : 0
      y: targetRect ? Math.round(targetRect.y) : 0
      width: targetRect ? targetRect.width : 0
      height: targetRect ? targetRect.height : 0
      color: Commons.Color.accent
      radius: Math.min(width, height) / 2
    }
  }

  component BarMoveGhostPanel: PanelWindow {
    id: moveGhostWindow

    required property var ghostScreen
    readonly property bool screenMatches: root.barMoveScreen === ghostScreen ||
      (root.barMoveScreen && ghostScreen && root.barMoveScreen.name && ghostScreen.name && root.barMoveScreen.name === ghostScreen.name)
    visible: root.barMoveActive && screenMatches
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-bar-move-ghost"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Visual-only preview of the candidate edge. Keep the input region empty
    // so the overlay never steals the gesture area's active pointer grab.
    mask: Region {}

    // One fixed-geometry slab per edge, crossfaded on candidate changes.
    // Resizing a single slab between edges repaints mid-transition and
    // flickers; fading between static ones does not.
    Repeater {
      model: ["top", "bottom", "left", "right"]

      BorderSurface {
        id: edgeSlab

        required property string modelData
        readonly property bool edgeVertical: modelData === "left" || modelData === "right"
        readonly property int edgeSize: edgeVertical ? Style.bar.sizeVertical : Style.bar.sizeHorizontal

        x: modelData === "right" ? parent.width - edgeSize : 0
        y: modelData === "bottom" ? parent.height - edgeSize : 0
        width: edgeVertical ? edgeSize : parent.width
        height: edgeVertical ? parent.height : edgeSize
        color: root.transparent ? "transparent" : root.background
        borderSpec: Border.flat(root.barForeground, 1)
        visible: opacity > 0
        opacity: root.barMoveCandidate === modelData ? (root.transparent ? 0.45 : 0.7) : 0

        Behavior on opacity {
          NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
      }
    }
  }

  function findCenterAnchorEntry() {
    var entries = root.layoutEntries("center")
    var idx = root.entryIndex(entries, root.centerAnchor)
    return idx === -1 ? null : entries[idx]
  }

  // The joint between a fused bar and an open panel's card: a neck in the
  // bar colour across the gap, tucked under the card's bar-side corners, with
  // inward-curving corners where it leaves the bar, so the panel reads as
  // growing out of the bar (after Caelestia). It sits on the Top layer, under
  // the panel's Overlay surface, and takes no input.
  component PopoutJoint: PanelWindow {
    id: joint
    readonly property var card: root.fused && !root.transparent && !root.barHidden && root.activePopout
      && root.popoutCard && screen && root.popoutCard.screen === screen.name ? root.popoutCard : null
    readonly property int r: Math.max(0, Style.cornerRadius)
    readonly property string edge: root.position
    readonly property bool vertical: root.vertical
    // The bar's thickness on its edge, as the bar window is sized.
    readonly property real barEdge: vertical ? root.barSize : root.barSize + root.islandGap + root.islandExtra
    readonly property real screenW: screen ? screen.width : 0
    readonly property real screenH: screen ? screen.height : 0
    // Gap between the bar's edge and the card's near side.
    readonly property real gapSize: !card ? 0
      : edge === "left" ? card.x - barEdge
      : edge === "right" ? (screenW - barEdge) - (card.x + card.width)
      : edge === "top" ? card.y - barEdge
      : (screenH - barEdge) - (card.y + card.height)
    readonly property real tuck: Math.max(2, r)

    visible: card !== null && gapSize >= 0 && gapSize < 40
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    surfaceFormat.opaque: false
    mask: Region {}
    WlrLayershell.namespace: "jaf-bar-joint"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
      top: edge !== "bottom"
      bottom: edge === "bottom"
      left: edge !== "right"
      right: edge === "right"
    }
    margins {
      left: !card ? 0 : edge === "left" ? barEdge : edge === "right" ? 0 : Math.max(0, card.x - r)
      right: edge === "right" ? barEdge : 0
      top: !card ? 0 : edge === "top" ? barEdge : edge === "bottom" ? 0 : Math.max(0, card.y - r)
      bottom: edge === "bottom" ? barEdge : 0
    }
    implicitWidth: !card ? 1 : vertical ? gapSize + tuck : card.width + r * 2
    implicitHeight: !card ? 1 : vertical ? card.height + r * 2 : gapSize + tuck

    Rectangle {
      x: joint.vertical ? 0 : joint.r
      y: joint.vertical ? joint.r : 0
      width: joint.vertical ? parent.width : parent.width - joint.r * 2
      height: joint.vertical ? parent.height - joint.r * 2 : parent.height
      color: root.fill
    }
    // Fill toward the bar and away from the neck.
    JointFillet {
      r: joint.r; color: root.fill
      x: joint.edge === "right" ? parent.width - joint.r : 0
      y: joint.edge === "bottom" ? parent.height - joint.r : 0
      fillX: joint.vertical ? joint.edge : "right"
      fillY: joint.vertical ? "bottom" : joint.edge
    }
    JointFillet {
      r: joint.r; color: root.fill
      x: joint.vertical ? (joint.edge === "right" ? parent.width - joint.r : 0) : parent.width - joint.r
      y: joint.vertical ? parent.height - joint.r : (joint.edge === "bottom" ? parent.height - joint.r : 0)
      fillX: joint.vertical ? joint.edge : "left"
      fillY: joint.vertical ? "top" : joint.edge
    }
  }

  // A quarter-square of colour with a quarter circle taken out, filled
  // toward (fillX, fillY): the inward curve where a joint leaves the bar.
  component JointFillet: Shape {
    id: jf
    property int r: 10
    property color color: "black"
    property string fillX: "left"
    property string fillY: "top"
    visible: r > 0
    width: r
    height: r
    preferredRendererType: Shape.CurveRenderer
    transform: Scale {
      origin.x: jf.r / 2
      origin.y: jf.r / 2
      xScale: jf.fillX === "left" ? 1 : -1
      yScale: jf.fillY === "top" ? 1 : -1
    }
    ShapePath {
      strokeWidth: -1
      fillColor: jf.color
      startX: 0; startY: 0
      PathLine { x: jf.r; y: 0 }
      PathArc { x: 0; y: jf.r; radiusX: jf.r; radiusY: jf.r; direction: PathArc.Counterclockwise }
      PathLine { x: 0; y: 0 }
    }
  }

  // An inside corner where a rail popout meets the rail: bar colour with a
  // quarter circle taken out, so the join curves inward like jaf.frame's.
  component RailFillet: Shape {
    id: fillet
    property bool atTop: true
    property bool onLeft: true
    property int r: 10
    property color color: "black"
    visible: r > 0
    x: onLeft ? 0 : parent.width - r
    y: atTop ? 0 : parent.height - r
    width: r
    height: r
    preferredRendererType: Shape.CurveRenderer
    // Drawn for the bottom-left join and mirrored for the rest.
    transform: Scale {
      origin.x: fillet.r / 2
      origin.y: fillet.r / 2
      xScale: fillet.onLeft ? 1 : -1
      yScale: fillet.atTop ? -1 : 1
    }
    ShapePath {
      strokeWidth: -1
      fillColor: fillet.color
      startX: 0; startY: 0
      PathLine { x: fillet.r; y: 0 }
      PathArc { x: 0; y: fillet.r; radiusX: fillet.r; radiusY: fillet.r; direction: PathArc.Counterclockwise }
      PathLine { x: 0; y: 0 }
    }
  }

  // Rounded pill drawn behind one island's span (see islandSpans).
  component Island: Item {
    id: island
    property real spanX: 0
    property real spanWidth: 0
    property bool titleIsland: false

    readonly property string kind: root.islandStyle
    readonly property color ink: root.themeForeground
    readonly property real corner: kind === "ink" ? 4 : kind === "hard" ? 3 : (kind === "underline" || kind === "instrument") ? 6 : height / 2

    visible: root.islandMode && spanWidth > 0
    x: spanX - root.islandPad
    width: spanWidth + root.islandPad * 2
    height: parent ? parent.height : 0

    // chamfer: a polygon rather than a rounded rectangle (after the CybrShape
    // idea in AndreaNec/Cyberpunk-quickshell). Cut corners top-left and
    // bottom-right; the offset shadow takes the theme's alert colour so the
    // outline and shadow read as a chromatic split.
    readonly property real cut: Math.min(height * 0.42, 10)
    function chamferPoints(w, h, inset) {
      var c = island.cut, i = inset
      return [Qt.point(c + i, i), Qt.point(w - i, i), Qt.point(w - i, h - c - i),
              Qt.point(w - c - i, h - i), Qt.point(i, h - i), Qt.point(i, c + i), Qt.point(c + i, i)]
    }
    Shape {
      visible: island.kind === "chamfer"
      x: root.islandShadow
      y: root.islandShadow
      width: island.width
      height: island.height
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeWidth: 0
        strokeColor: "transparent"
        fillColor: Color.bar.active
        PathPolyline { path: island.chamferPoints(island.width, island.height, 0) }
      }
    }
    Shape {
      visible: island.kind === "chamfer"
      anchors.fill: parent
      preferredRendererType: Shape.CurveRenderer
      ShapePath {
        strokeWidth: 2
        strokeColor: island.ink
        fillColor: root.fill
        joinStyle: ShapePath.MiterJoin
        PathPolyline { path: island.chamferPoints(island.width, island.height, 1) }
      }
    }

    // ink: solid offset shadow, printed rather than blurred
    Rectangle {
      visible: root.islandShadow > 0 && island.kind !== "chamfer"
      x: root.islandShadow
      y: root.islandShadow
      width: island.width
      height: island.height
      radius: island.corner
      color: island.ink
    }

    // neon: concentric fading rings stand in for a blur halo
    Repeater {
      model: root.islandGlow
      Rectangle {
        required property int index
        readonly property int d: index + 1
        x: -d
        y: -d
        width: island.width + d * 2
        height: island.height + d * 2
        radius: island.corner + d
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(island.ink, 0.30 / d)
      }
    }

    Rectangle {
      visible: island.kind !== "chamfer" && island.kind !== "instrument" && island.kind !== "hud" && !root.heiseiStyle
      anchors.fill: parent
      radius: island.corner
      color: root.fill
      border.width: island.kind === "ink" ? 2 : 1
      border.color: island.kind === "soft" ? Qt.alpha(island.ink, 0.12)
                  : island.kind === "hard" ? Qt.alpha(island.ink, 0.55)
                  : island.kind === "neon" ? Qt.alpha(island.ink, 0.85)
                  : island.kind === "underline" ? Qt.alpha(island.ink, 0.26)
                  : island.ink
    }

    Rectangle {
      visible: island.kind === "instrument" || root.heiseiStyle
      anchors.fill: parent
      radius: root.heiseiStyle ? 4 : island.titleIsland ? 0 : island.corner
      color: root.fill
    }

    Rectangle {
      visible: root.heiseiStyle && island.titleIsland
      width: 3
      height: Math.max(0, island.height - 4)
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      radius: 1
      color: Commons.Color.accent
    }

    Repeater {
      model: (island.kind === "instrument" && island.titleIsland) || island.kind === "hud" ? 4 : 0

      Item {
        id: islandBracket
        required property int index
        readonly property bool rightCorner: index % 2 === 1
        readonly property bool bottomCorner: index >= 2

        width: Math.min(island.kind === "hud" ? 7 : 10, island.width / 3, island.height / 3)
        height: width
        x: rightCorner ? island.width - width : 0
        y: bottomCorner ? island.height - height : 0

        Rectangle {
          width: parent.width
          height: 2
          y: islandBracket.bottomCorner ? parent.height - height : 0
          color: Commons.Color.accent
        }

        Rectangle {
          width: 2
          height: parent.height
          x: islandBracket.rightCorner ? parent.width - width : 0
          color: Commons.Color.accent
        }
      }
    }

    Rectangle {
      visible: island.kind === "underline" && island.titleIsland
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 2
      width: Math.max(0, Math.min(parent.width - 12, 96))
      height: 2
      radius: 1
      color: Commons.Color.accent
    }
  }

  Loader {
    active: root.focusTabStyle
    sourceComponent: FocusTab {
      accent: Commons.Color.accent
      cornerBrackets: root.islandStyle === "instrument" || root.islandStyle === "hud"
      leftStripe: root.heiseiStyle
      // Keep in step with the native bar height in hypr/heisei-retro.lua.
      titlebarHeight: root.islandStyle === "heisei" ? 30 : 0
    }
  }

  component LeftModules: ModuleList {
    entries: root.shownEntries(root.layoutEntries("left"))
    region: "left"
  }

  component RightModules: ModuleList {
    entries: root.shownEntries(root.layoutEntries("right"))
    region: "right"
  }

  component CenterModules: Item {
    id: centerRoot

    property var entries: root.shownEntries(root.layoutEntries("center"))
    readonly property bool hasAnchor: root.entryIndex(entries, root.centerAnchor) !== -1
    readonly property var anchorEntry: root.findCenterAnchorEntry()

    Loader {
      anchors.fill: parent
      sourceComponent: root.vertical ? verticalCenterModules : horizontalCenterModules
    }

    Component {
      id: horizontalCenterModules

      Item {
        anchors.fill: parent

        CenterGestureArea { anchors.fill: parent }

        HoverHandler {
          onHoveredChanged: root.setCenterSectionHovered(hovered)
        }

        ModuleList {
          id: centerPlain
          visible: !centerRoot.hasAnchor
          entries: centerRoot.entries
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          id: centerBefore
          visible: centerRoot.hasAnchor
          entries: root.entriesBefore(centerRoot.entries, root.centerAnchor)
          region: "center"
          anchors.right: centerAnchorModule.left
          anchors.verticalCenter: centerAnchorModule.verticalCenter
        }

        ModuleSlot {
          id: centerAnchorModule
          visible: centerRoot.hasAnchor
          entry: centerRoot.anchorEntry
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          id: centerAfter
          visible: centerRoot.hasAnchor
          entries: root.entriesAfter(centerRoot.entries, root.centerAnchor)
          region: "center"
          anchors.left: centerAnchorModule.right
          anchors.verticalCenter: centerAnchorModule.verticalCenter
        }
      }
    }

    Component {
      id: verticalCenterModules

      Item {
        anchors.fill: parent

        CenterGestureArea { anchors.fill: parent }

        HoverHandler {
          onHoveredChanged: root.setCenterSectionHovered(hovered)
        }

        ModuleList {
          visible: !centerRoot.hasAnchor
          entries: centerRoot.entries
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          visible: centerRoot.hasAnchor
          entries: root.entriesBefore(centerRoot.entries, root.centerAnchor)
          region: "center"
          anchors.bottom: centerAnchorModule.top
          anchors.horizontalCenter: centerAnchorModule.horizontalCenter
        }

        ModuleSlot {
          id: centerAnchorModule
          visible: centerRoot.hasAnchor
          entry: centerRoot.anchorEntry
          region: "center"
          anchors.centerIn: parent
        }

        ModuleList {
          visible: centerRoot.hasAnchor
          entries: root.entriesAfter(centerRoot.entries, root.centerAnchor)
          region: "center"
          anchors.top: centerAnchorModule.bottom
          anchors.horizontalCenter: centerAnchorModule.horizontalCenter
        }
      }
    }
  }

  component CenterGestureArea: MouseArea {
    id: gestureArea

    property bool dragging: false
    property bool suppressClick: false
    property real pressedX: 0
    property real pressedY: 0
    readonly property real dragThreshold: Style.space(4)

    acceptedButtons: Qt.LeftButton
    cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
    pressAndHoldInterval: 200

    function startDrag(x, y) {
      if (dragging) return
      dragging = true
      root.beginBarMove(root.targetWindow(gestureArea))
      var scenePoint = gestureArea.mapToItem(null, x, y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onPressed: function(mouse) {
      dragging = false
      suppressClick = false
      pressedX = mouse.x
      pressedY = mouse.y
    }

    onPressAndHold: function(mouse) {
      // A widget above us propagates its composed press-and-hold down here without
      // ever handing over the grab, so we'd get no release or cancel to end the move.
      if (!gestureArea.pressed) return
      startDrag(mouse.x, mouse.y)
    }

    onPositionChanged: function(mouse) {
      if (!(mouse.buttons & Qt.LeftButton)) return

      if (!dragging) {
        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance < dragThreshold) return
        startDrag(mouse.x, mouse.y)
        return
      }

      var scenePoint = gestureArea.mapToItem(null, mouse.x, mouse.y)
      root.updateBarMove(root.windowScreenPoint(scenePoint, root.barMoveWindow))
    }

    onReleased: function(mouse) {
      if (!dragging) return
      dragging = false
      suppressClick = true
      root.finishBarMove()
      mouse.accepted = true
    }

    onCanceled: {
      dragging = false
      suppressClick = false
      root.clearBarMove()
    }

    onClicked: function(mouse) {
      if (suppressClick) {
        suppressClick = false
        mouse.accepted = true
      }
    }

    onDoubleClicked: function(mouse) {
      if (suppressClick) {
        suppressClick = false
        return
      }
      if (mouse.button === Qt.LeftButton) {
        root.toggleTransparency()
        mouse.accepted = true
      }
    }
  }

  component ModuleList: Loader {
    id: moduleListRoot

    property var entries: []
    property string region: ""

    visible: entries.length > 0
    // A hidden list must not build its modules. The center section declares
    // both an anchored and an unanchored arrangement and shows whichever
    // fits, so leaving the other one loaded mounts every center module
    // twice — two IPC handlers registered for the same target, two clocks
    // ticking, two of every timer and fetch behind them.
    active: visible && entries.length > 0
    sourceComponent: root.vertical ? verticalModuleList : horizontalModuleList
    width: item ? item.implicitWidth : 0
    height: item ? item.implicitHeight : 0

    Component {
      id: horizontalModuleList

      Row {
        spacing: 0

        Repeater {
          model: moduleListRoot.entries

          ModuleSlot {
            required property var modelData
            entry: modelData
            region: moduleListRoot.region
          }
        }
      }
    }

    Component {
      id: verticalModuleList

      Column {
        spacing: 0

        Repeater {
          model: moduleListRoot.entries

          ModuleSlot {
            required property var modelData
            entry: modelData
            region: moduleListRoot.region
          }
        }
      }
    }
  }

  component ModuleSlot: Item {
    id: slot

    required property var entry
    property string region: ""
    readonly property string moduleName: root.entryId(entry)
    readonly property var moduleSettings: root.entrySettings(entry)
    readonly property string customType: root.customModuleType(entry)
    readonly property var registryMetadata: root.barWidgetRegistry.metadataFor(root.canonicalWidgetId(moduleName))
    readonly property bool firstParty: registryMetadata && registryMetadata.firstParty === true
    readonly property string pluginApiId: registered ? root.canonicalWidgetId(moduleName) : "bar-entry:" + moduleName
    // Re-evaluate when the registry mutates (Component reference changes,
    // plugin enabled/disabled, etc.). Reading the `widgets` property creates
    // the binding dependency — the wrapped function call alone wouldn't.
    readonly property var registryComponent: {
      var w = root.barWidgetRegistry.widgets
      if (customType) return null
      var registryName = root.canonicalWidgetId(moduleName)
      return w[registryName] ? w[registryName].component : null
    }
    readonly property bool qmlCustom: customType === "qml"
    readonly property bool commandCustom: customType === "command"
    readonly property bool registered: registryComponent !== null
    readonly property var activeItem: {
      if (registered) return registryLoader.item
      if (qmlCustom) return qmlLoader.item
      return componentLoader.item
    }
    readonly property bool hovered: moduleHover.hovered
    readonly property bool dragSource: root.barDragSource === slot
    readonly property bool panelOpen: root.activePopout === slot.activeItem
    // Modules bigger than the mark they want (a text label in a padded slot,
    // a multi-line stack on a vertical bar) can say how long the open-panel
    // dot should be along the bar, so it tracks what the module paints
    // instead of a fraction of whatever slot it happens to fill.
    readonly property real panelIndicatorExtent: {
      var key = root.vertical ? "openPanelIndicatorHeight" : "openPanelIndicatorWidth"
      var hint = activeItem && key in activeItem ? activeItem[key] : undefined
      if (hint !== undefined && hint !== null && hint > 0) return Math.round(hint)
      return Math.max(Style.space(10), Math.round((root.vertical ? slot.height : slot.width) * 0.55))
    }
    readonly property bool contentVisible: !!activeItem && activeItem.visible && activeItem.implicitWidth > 0
    // Room before this module when it starts a new island (see islandLeadGap).
    property real leadGap: 0
    onWidthChanged: root.islandNudge()
    onXChanged: root.islandNudge()
    onContentVisibleChanged: root.islandNudge()
    implicitWidth: activeItem && activeItem.visible ? (root.vertical ? root.barSize : activeItem.implicitWidth + leadGap) : 0
    implicitHeight: activeItem && activeItem.visible ? activeItem.implicitHeight : 0
    width: implicitWidth
    height: implicitHeight
    z: modulePointer.dragging ? 100 : 0

    Component.onCompleted: root.registerModuleSlot(slot)
    Component.onDestruction: {
      if (root.barDragSource === slot) root.clearBarDrag()
      root.unregisterModuleSlot(slot)
    }

    HoverHandler { id: moduleHover }

    BorderSurface {
      visible: slot.dragSource
      anchors.fill: parent
      anchors.margins: Style.space(1)
      color: root.transparent ? "transparent" : root.background
      borderSpec: Border.flat(root.barForeground, 1)
      radius: Math.min(Style.cornerRadius, height / 2)
      opacity: root.transparent ? 0.22 : 0.32
    }

    Loader {
      id: componentLoader
      active: !slot.qmlCustom && !slot.registered
      sourceComponent: slot.commandCustom ? customCommandModuleComponent : emptyModuleComponent
      anchors.fill: parent
      anchors.leftMargin: slot.leadGap
      opacity: slot.dragSource ? 0.22 : 1.0
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Loader {
      id: registryLoader
      active: slot.registered
      sourceComponent: slot.registered ? slot.registryComponent : null
      anchors.fill: parent
      anchors.leftMargin: slot.leadGap
      opacity: slot.dragSource ? 0.22 : 1.0
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Loader {
      id: qmlLoader
      active: slot.qmlCustom
      source: slot.qmlCustom ? root.customModuleSource(slot.entry) : ""
      anchors.fill: parent
      anchors.leftMargin: slot.leadGap
      opacity: slot.dragSource ? 0.22 : 1.0
      onLoaded: {
        slot.injectProps()
        Qt.callLater(slot.injectProps)
      }
    }

    Rectangle {
      id: openPanelIndicator

      readonly property int inset: Style.space(2)

      visible: opacity > 0
      opacity: slot.panelOpen && !slot.dragSource ? 0.9 : 0
      color: Commons.Color.accent
      radius: Math.min(width, height) / 2
      width: root.vertical ? Style.space(2) : slot.panelIndicatorExtent
      height: root.vertical ? slot.panelIndicatorExtent : Style.space(2)
      // The mark sits on the module's inner edge — the one facing the
      // desktop — so it underlines a top bar, overlines a bottom one, and
      // points inward from a left or right one. It reads as pointing at the
      // panel that opens on that side.
      // Snap toward the start of the slot, matching native glyph rendering.
      x: root.vertical
        ? (root.position === "left" ? parent.width - width - inset : inset)
        : slot.leadGap + Math.floor((parent.width - slot.leadGap - width) / 2)
      y: root.vertical
        ? Math.floor((parent.height - height) / 2)
        : (root.position === "top" ? parent.height - height - inset : inset)
      z: 50

      Behavior on opacity {
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
      }
    }

    MouseArea {
      id: modulePointer

      property bool dragging: false
      property bool suppressClick: false
      property real pressedX: 0
      property real pressedY: 0
      readonly property bool canReorder: root.shell && typeof root.shell.mutateShellConfig === "function"
      readonly property real dragThreshold: Style.space(4)

      anchors.fill: parent
      anchors.leftMargin: slot.leadGap
      acceptedButtons: Qt.LeftButton
      enabled: slot.visible && slot.width > 0 && slot.height > 0
      propagateComposedEvents: true
      // Only the hovered slot needs the hit test; without the guard every
      // slot on every monitor re-ran it on each click target change.
      cursorShape: moduleHover.hovered && root.moduleClickTargetAt(slot, mouseX, mouseY) ? Qt.PointingHandCursor : Qt.ArrowCursor
      // Do not assign drag.target here: ModuleSlot is owned by Row/Column
      // positioners, and mutating slot.x/slot.y can leave stale offsets that
      // make neighboring modules overlap after a small aborted drag.

      onPressed: function(mouse) {
        dragging = false
        suppressClick = false
        pressedX = mouse.x
        pressedY = mouse.y
        root.clearBarDrag()
      }

      onPositionChanged: function(mouse) {
        if (!canReorder || !(mouse.buttons & Qt.LeftButton)) return

        var distance = Math.abs(mouse.x - pressedX) + Math.abs(mouse.y - pressedY)
        if (distance >= dragThreshold) {
          if (!dragging) {
            root.barDragWindow = root.targetWindow(slot.activeItem) || root.targetWindow(slot)
            root.barDragScreen = root.barDragWindow ? root.barDragWindow.screen : null
            root.barDragOffsetX = pressedX
            root.barDragOffsetY = pressedY
            root.captureBarDragGhost(slot)
            root.barDragSource = slot
          }
          dragging = true
          root.hideTooltip(slot.activeItem)
        }

        if (dragging) {
          var scenePoint = slot.mapToItem(null, mouse.x, mouse.y)
          var screenPoint = root.barDragScreenPoint(scenePoint)
          root.barDragSceneX = scenePoint.x
          root.barDragSceneY = scenePoint.y
          root.barDragScreenX = screenPoint.x
          root.barDragScreenY = screenPoint.y

          var drop = root.moduleDropAtScene(scenePoint, slot)
          root.barDragTarget = drop ? drop.slot : null
          root.barDragAfter = drop ? drop.after : false
          root.barDragTargetGeometry = drop ? root.dropMarkerRect(drop.slot, drop.after) : null
        }
      }

      onReleased: function(mouse) {
        var wasDragging = dragging
        var targetSlot = root.barDragTarget
        var afterTarget = root.barDragAfter

        if (wasDragging) suppressClick = true

        dragging = false
        root.clearBarDrag()

        if (wasDragging && targetSlot) {
          root.dropBarModuleAtTarget(slot, targetSlot, afterTarget)
          mouse.accepted = true
        } else if (!wasDragging) {
          mouse.accepted = false
        }
      }

      onCanceled: {
        dragging = false
        suppressClick = false
        root.clearBarDrag()
      }

      onClicked: function(mouse) {
        if (suppressClick) {
          suppressClick = false
          mouse.accepted = true
          return
        }

        if (!root.pressModuleClickTarget(slot, mouse.button, mouse.x, mouse.y)) mouse.accepted = false
      }
    }

    onActiveItemChanged: Qt.callLater(injectProps)
    onModuleSettingsChanged: injectProps()

    function injectProps() {
      var target = activeItem
      if (!target) return
      if ("bar" in target) target.bar = firstParty
        ? root : root.pluginBarApiFor(pluginApiId, moduleName, registered)
      if ("moduleName" in target) target.moduleName = moduleName
      if ("settings" in target) target.settings = moduleSettings
    }

    Component {
      id: customCommandModuleComponent
      CustomCommandModule { entry: slot.entry }
    }
  }

  component CustomCommandModule: WidgetButton {
    id: customRoot

    required property var entry
    readonly property string moduleName: root.entryId(entry)
    readonly property var settings: root.entrySettings(entry)
    property string outputText: ""
    property string outputTooltip: ""
    property bool outputActive: false

    function setting(name, fallback) {
      var value = settings ? settings[name] : undefined
      return value === undefined || value === null ? fallback : value
    }

    function update(raw) {
      var data = Util.parseModuleJson(raw)
      var klass = data.class || data.alt || ""

      outputText = data.text || String(raw || "").trim()
      outputTooltip = data.tooltip || String(setting("tooltip", ""))
      outputActive = klass === "active" || (Array.isArray(klass) && klass.indexOf("active") !== -1)
    }

    bar: root
    text: outputText || String(setting("text", ""))
    tooltipText: outputTooltip || String(setting("tooltip", ""))
    active: outputActive
    keepSpace: setting("keepSpace", false) === true
    horizontalMargin: Number(setting("horizontalMargin", 7.5))
    verticalPadding: Number(setting("verticalPadding", 6))
    fontSize: Number(setting("fontSize", 12))

    onPressed: function(button) {
      var command = ""
      if (button === Qt.RightButton)
        command = String(setting("onRightClick", ""))
      else if (button === Qt.MiddleButton)
        command = String(setting("onMiddleClick", ""))
      else
        command = String(setting("onClick", ""))

      if (command) root.run(command)
    }

    Process {
      id: customProc
      command: ["bash", "-lc", String(customRoot.setting("exec", ""))]
      stdout: StdioCollector {
        waitForEnd: true
        onStreamFinished: customRoot.update(text)
      }
    }

    Timer {
      interval: Math.max(1, Number(customRoot.setting("interval", 5))) * 1000
      running: String(customRoot.setting("exec", "")) !== ""
      repeat: true
      triggeredOnStart: true
      onTriggered: root.runProcess(customProc)
    }
  }
}
