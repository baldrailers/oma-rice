import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import qs.Ui

// Workspaces rendered as shaped pips instead of numbers. The shape belongs to
// the theme: a theme folder may ship a `workspaces.style` file naming one of
//
//   hex    flat-top hexagons with a bloom   (Hexmesh's hex mesh)
//   disc   glowing rings with a core        (Lightgrid's identity discs)
//   panel  inked squares, hard shadow       (Manga's comic panels)
//   slant  inked parallelograms, hard shadow (Cyberpunk Ember's cyberdeck tabs)
//   dot    plain circles, no glow           (default for every other theme)
//
// Colors come from the palette, so the pips follow whatever theme is active
// rather than hardcoding a hue.
BarWidget {
  id: root
  moduleName: "jaf.workspaces"

  // ---- per-theme style ----

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy/current"
  property string pipStyle: "dot"
  readonly property bool glow: pipStyle === "hex" || pipStyle === "disc"
  // Printed rather than lit: ink outlines, solid fills, offset shadow.
  readonly property bool ink: pipStyle === "panel" || pipStyle === "slant"

  // omarchy-theme-set swaps the whole theme directory, which can strand a watch
  // on a file inside it. theme.name is rewritten on every switch, so watch that
  // and re-read the style file from there -- the same trigger jaf.ui-font uses.
  FileView {
    path: root.stateDir + "/theme.name"
    watchChanges: true
    printErrors: false
    onFileChanged: { reload(); styleFile.reload() }
  }

  FileView {
    id: styleFile
    path: root.stateDir + "/theme/workspaces.style"
    printErrors: false
    onLoaded: {
      var s = text().replace(/^\s+|\s+$/g, "")
      root.pipStyle = ["hex", "disc", "panel", "slant", "dot"].indexOf(s) !== -1 ? s : "dot"
    }
    onLoadFailed: root.pipStyle = "dot"
  }

  // ---- pip geometry ----

  // r is the pip's nominal radius; the focused pip grows by `grow`. Every box
  // is sized for the grown radius so the pip never shifts or clips.
  readonly property real pipRadius: 7
  readonly property real grow: 1.4
  readonly property real maxRadius: pipRadius + grow
  readonly property real pipWidth: pipRadius * 2
  // A flat-top hexagon is 2r wide and sqrt(3)*r tall; the rest are square.
  readonly property real boxWidth: maxRadius * 2
  readonly property real boxHeight: pipStyle === "hex" ? maxRadius * Math.sqrt(3) : maxRadius * 2

  // ---- per-monitor workspace blocks (Omarchy 4.5) ----
  //
  // Each monitor owns a block of ten workspaces (block 0 is 1-10, block 2 is
  // 21-30; see $OMARCHY_PATH/default/hypr/monitor-workspaces.lua). Each bar
  // shows its own monitor's block and marks the one that monitor shows. This
  // follows the stock omarchy.workspaces widget.
  readonly property int slots: 10

  // jaf: when an output drops and returns (lock + DPMS, suspend, replug), Qt
  // briefly hands the bar a placeholder screen with no name. A plain binding
  // resolved that to null and was never asked again (Hyprland kept the monitor,
  // so its list never changed), and the bar fell back to block 0 (1-5) with
  // nothing marked. So: re-resolve on every Hyprland event and screen change,
  // and keep the last connector while the screen has no answer.
  property var monitor: null
  property string monitorName: ""

  function resolveMonitor() {
    var monitors = Hyprland.monitors.values
    var window = root.QsWindow.window
    var screen = window ? window.screen : null
    var found = screen && screen.name ? Hyprland.monitorFor(screen) : null
    var wanted = found ? found.name : (screen && screen.name ? screen.name : root.monitorName)
    if (wanted) {
      for (var i = 0; i < monitors.length; i++) {
        if (monitors[i].name === wanted) { found = monitors[i]; break }
      }
    }
    if (!found && !wanted) found = Hyprland.focusedMonitor
    if (!found) return
    if (found !== root.monitor) {
      if (found.name !== root.monitorName)
        console.log("jaf.workspaces: monitor " + (root.monitorName || "(none)") + " -> " + found.name +
                    " (screen " + (screen ? "'" + screen.name + "'" : "null") + ")")
      root.monitor = found
      root.monitorName = found.name
    }
  }

  Connections {
    target: root.QsWindow.window
    ignoreUnknownSignals: true
    function onScreenChanged() { root.resolveMonitor() }
  }
  Connections {
    target: Quickshell
    function onScreensChanged() { root.resolveMonitor() }
  }
  Connections {
    target: Hyprland
    function onFocusedMonitorChanged() { root.resolveMonitor() }
  }

  // Connector -> block, from the file Hyprland keeps them in.
  property var blocks: ({})

  function readBlocks(text) {
    var next = {}
    var lines = String(text || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var fields = lines[i].split("\t")
      if (fields.length >= 3 && fields[1] !== "") next[fields[1]] = parseInt(fields[0], 10)
    }
    root.blocks = next
  }

  FileView {
    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/omarchy/monitor-workspaces"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.readBlocks(text())
    onLoadFailed: root.readBlocks("")
  }

  // ---- global workspace plan (hyprmoncfg) ----
  //
  // hyprmoncfg can replace the blocks with one global numbering (e.g.
  // "interleave": odd workspaces on one monitor, even on the other), pinned
  // with workspace rules; SUPER+N then means workspace N wherever it lives.
  // Omarchy's blocks never set monitor rules, so numbered rules with a monitor
  // mean a plan is in charge. Connector -> [planned ids]; {} means blocks.
  property var plan: ({})
  readonly property bool globalPlan: Object.keys(root.plan).length > 0

  Process {
    id: planProc
    command: ["bash", "-c",
      "jq -cn --argjson m \"$(hyprctl -j monitors all)\" --argjson r \"$(hyprctl -j workspacerules)\" '" +
      "reduce ($r[] | select(.monitor != null and (.workspaceString | test(\"^[0-9]+$\")))) as $w ({};" +
      " $w.monitor as $sel" +
      " | ([$m[] | select(if ($sel | startswith(\"desc:\")) then (.description | startswith($sel[5:])) else .name == $sel end) | .name][0]) as $n" +
      " | if $n then .[$n] += [$w.workspaceString | tonumber] else . end)'"]
    running: true
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        try { root.plan = JSON.parse(text) || {} } catch (e) { root.plan = {} }
      }
    }
  }

  function refreshPlan() { if (!planProc.running) planProc.running = true }

  function blockOf(id) { return Math.floor((id - 1) / root.slots) }
  function slotOf(id) { return (id - 1) % root.slots + 1 }

  function activeWorkspaceId() {
    return root.monitor && root.monitor.activeWorkspace ? root.monitor.activeWorkspace.id : -1
  }

  // Until Hyprland has written the file, the workspace a monitor shows is in
  // its own block.
  readonly property int block: {
    var block = root.blocks[root.monitorName]
    if (block !== undefined) return block
    var active = root.activeWorkspaceId()
    return active > 0 ? root.blockOf(active) : 0
  }

  function workspaceById(id) {
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      if (values[i].id === id) return values[i]
    }

    return null
  }

  // The first five of the monitor's block, any others of it that exist, then
  // workspaces only visiting (from an unplugged monitor).
  function workspaceIds() {
    if (root.globalPlan) return root.planIds()
    var base = root.block * root.slots
    var ids = [base + 1, base + 2, base + 3, base + 4, base + 5]
    var guests = []
    var values = Hyprland.workspaces.values

    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id <= 0) continue
      if (root.blockOf(id) === root.block) {
        if (ids.indexOf(id) === -1) ids.push(id)
      } else if (values[i].monitor && values[i].monitor.name === root.monitorName) {
        guests.push(id)
      }
    }

    ids.sort(function(left, right) { return left - right })
    guests.sort(function(left, right) { return left - right })
    return ids.concat(guests)
  }

  // Under a global plan: this monitor's planned workspaces that SUPER+1..0
  // reach (1-10), then any other workspace that is on this monitor right now.
  function planIds() {
    var ids = []
    var planned = root.plan[root.monitorName] || []
    for (var p = 0; p < planned.length; p++) {
      if (planned[p] <= root.slots && ids.indexOf(planned[p]) === -1) ids.push(planned[p])
    }
    var values = Hyprland.workspaces.values
    for (var i = 0; i < values.length; i++) {
      var id = values[i].id
      if (id > 0 && ids.indexOf(id) === -1 && values[i].monitor && values[i].monitor.name === root.monitorName) ids.push(id)
    }
    ids.sort(function(left, right) { return left - right })
    return ids
  }

  // Workspace ids currently flagged urgent, as an id -> true map.
  //
  // misc:focus_on_activate is off (see hypr/hyprland.lua), so a window asking
  // for attention no longer steals focus -- Hyprland emits an `urgent` event
  // instead. Quickshell surfaces those through Hyprland.rawEvent, which carries
  // the toplevel address; resolve that to its workspace and light the pip.
  property var urgentIds: ({})

  // While SUPER is held the pips turn into the number you'd press to reach
  // them. hypr/bindings.lua sends "custom>>jaf-super>>1" on press and ">>0" on
  // release. Showing waits a beat so quick chords (SUPER+1, SUPER+RETURN) don't
  // flash numbers across the bar; hiding is immediate.
  property bool showNumbers: false

  Timer {
    id: numbersDelay
    interval: 180
    onTriggered: root.showNumbers = true
  }

  // The release can go missing (seen 2026-12-05 on Omarchy 4.6; probably a
  // SUPER chord that hands the keyboard to a shell surface), which left the
  // bar showing numbers instead of pips for good. Hyprland exposes no
  // live modifier state to check against, so numbers stay up at most this long
  // per press.
  Timer {
    id: numbersFailsafe
    interval: 5000
    onTriggered: {
      // Logged so a lost release shows up: journalctl --user | grep "jaf.workspaces: SUPER"
      console.log("jaf.workspaces: SUPER release missed, numbers hidden by the failsafe (focused " +
                  (Hyprland.activeToplevel ? Hyprland.activeToplevel.title : "none") + ")")
      root.setSuperHeld(false)
    }
  }

  // Hyprland 0.57 drops the release after a SUPER chord that switches
  // workspace when SUPER registered as press-release-press just before it
  // (seen with SUPER + TAB, recorded 2026-12-05). People let go of SUPER right
  // after such a switch, so a switch while the numbers are up hides them a
  // moment later; another SUPER press or switch in that moment keeps them.
  Timer {
    id: numbersAfterSwitch
    interval: 700
    onTriggered: root.setSuperHeld(false)
  }

  function setSuperHeld(held) {
    if (held) {
      numbersDelay.restart()
      numbersFailsafe.restart()
      numbersAfterSwitch.stop()
    } else {
      numbersDelay.stop()
      numbersFailsafe.stop()
      numbersAfterSwitch.stop()
      root.showNumbers = false
    }
  }

  // The key that reaches a workspace: its slot in this monitor's block (10 is
  // the 0 key). Visiting workspaces from another block show their real id.
  function numberLabel(id) {
    if (root.globalPlan) return id === 10 ? "0" : String(id)
    if (root.blockOf(id) !== root.block) return String(id)
    var slot = root.slotOf(id)
    return slot === 10 ? "0" : String(slot)
  }

  function markUrgent(address) {
    var values = Hyprland.toplevels.values
    for (var i = 0; i < values.length; i++) {
      var t = values[i]
      if (!t || !t.address) continue
      // Hyprland reports the address bare, Quickshell prefixes it with 0x.
      var a = String(t.address).replace(/^0x/, "")
      if (a !== String(address).replace(/^0x/, "")) continue
      var ws = t.workspace
      if (!ws || ws.id === undefined) return
      if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id === ws.id) return
      var next = {}
      for (var k in root.urgentIds) next[k] = root.urgentIds[k]
      next[ws.id] = true
      root.urgentIds = next  // reassign so bindings re-evaluate
      return
    }
  }

  function clearUrgent(id) {
    if (!root.urgentIds[id]) return
    var next = {}
    for (var k in root.urgentIds) if (Number(k) !== Number(id)) next[k] = root.urgentIds[k]
    root.urgentIds = next
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "custom") {
        var parts = String(event.data).split(">>")
        if (parts[0] === "jaf-super") root.setSuperHeld(parts[1] === "1")
        return
      }
      root.resolveMonitor()
      if (event.name === "workspacev2" && (root.showNumbers || numbersDelay.running))
        numbersAfterSwitch.restart()
      if (event.name === "urgent") {
        root.markUrgent(event.data)
      } else if (event.name === "workspace" || event.name === "workspacev2") {
        // Arriving on a workspace acknowledges whatever wanted attention.
        if (Hyprland.focusedWorkspace) root.clearUrgent(Hyprland.focusedWorkspace.id)
      }
      // Quickshell credits every switch to the focused monitor and misses
      // renumbered or moved workspaces, so ask Hyprland (as the stock widget does).
      //
      // Monitor changes too: after unplugging the external display, the laptop
      // panel comes back (from FALLBACK) as a fresh monitor object with no
      // active workspace, and nothing else refreshes it, so the bar showed no
      // focused pip until the next workspace switch.
      var name = String(event.name)
      var switched = name === "workspacev2" && (root.monitor === null || root.monitor.focused)
      var monitorChange = /^(monitoradded|monitorremoved|focusedmon)/.test(name) || name === "configreloaded"
      // A reload or plug-in can bring a new plan (hyprmoncfg applies profiles
      // by reloading); a moved workspace can carry a new rule with it.
      if (monitorChange || name === "moveworkspacev2") root.refreshPlan()
      if (switched || monitorChange || name === "moveworkspacev2" || name === "changeworkspaceid") {
        Hyprland.refreshMonitors()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  // A bar created for a monitor that just appeared starts from the same stale
  // state, so ask once on creation.
  Component.onCompleted: {
    root.resolveMonitor()
    Hyprland.refreshMonitors()
    Hyprland.refreshWorkspaces()
  }

  // A workspace of this monitor's block goes through Omarchy's slot helper,
  // so it lands on this monitor; a visiting one is focused by id.
  function focusWorkspace(id) {
    if (!root.bar) return
    var expr = !root.globalPlan && root.blockOf(id) === root.block
      ? "o.workspaces.focus(" + root.slotOf(id) + ", \"" + root.monitorName + "\")"
      : "hl.dsp.focus({ workspace = \"" + id + "\" })"
    root.bar.run("hyprctl dispatch " + Util.shellQuote(expr))
  }

  // Closed outline of the current style at radius r, centred in the pip box
  // (offset by dx/dy, used for the panel's drop shadow).
  function shapePoints(r, dx, dy) {
    var cx = root.boxWidth / 2 + (dx || 0)
    var cy = root.boxHeight / 2 + (dy || 0)
    var pts = []
    if (root.pipStyle === "hex") {
      for (var k = 0; k <= 6; k++) {
        var a = k * Math.PI / 3
        pts.push(Qt.point(cx + r * Math.cos(a), cy + r * Math.sin(a)))
      }
    } else if (root.pipStyle === "panel") {
      // Slightly inset so a square carries the same visual weight as a circle.
      var h = r * 0.8
      pts = [Qt.point(cx - h, cy - h), Qt.point(cx + h, cy - h), Qt.point(cx + h, cy + h),
             Qt.point(cx - h, cy + h), Qt.point(cx - h, cy - h)]
    } else if (root.pipStyle === "slant") {
      // Leaning right; half-width plus skew stays inside the grown box.
      var hw = r * 0.55, hh = r * 0.72, sk = r * 0.4
      pts = [Qt.point(cx - hw + sk, cy - hh), Qt.point(cx + hw + sk, cy - hh), Qt.point(cx + hw - sk, cy + hh),
             Qt.point(cx - hw - sk, cy + hh), Qt.point(cx - hw + sk, cy - hh)]
    } else {
      pts = root.circlePoints(cx, cy, r * 0.86)
    }
    return pts
  }

  function circlePoints(cx, cy, r) {
    var pts = []
    for (var k = 0; k <= 40; k++) {
      var a = k * 2 * Math.PI / 40
      pts.push(Qt.point(cx + r * Math.cos(a), cy + r * Math.sin(a)))
    }
    return pts
  }

  // Scroll over the pips to step through workspaces: down = next, up =
  // previous, clamped to the pips on the bar rather than wrapping. Touchpads
  // send many small deltas, so they accumulate to one wheel notch (120) per
  // step instead of racing across every workspace in one swipe.
  property real wheelAccum: 0

  function scrollWorkspaces(delta) {
    if ((delta > 0) !== (wheelAccum > 0)) wheelAccum = 0
    wheelAccum += delta
    if (Math.abs(wheelAccum) < 120) return
    var step = wheelAccum > 0 ? -1 : 1
    wheelAccum = 0

    var ids = root.workspaceIds()
    var current = root.activeWorkspaceId() > 0 ? root.activeWorkspaceId() : ids[0]
    var i = ids.indexOf(current)
    var next = i === -1 ? ids[0] : ids[Math.max(0, Math.min(ids.length - 1, i + step))]
    if (next !== current) root.focusWorkspace(next)
  }

  // The gaps between pips: the pips themselves report through wheelMoved.
  WheelHandler {
    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
    onWheel: function(event) { root.scrollWorkspaces(event.angleDelta.y) }
  }

  readonly property real trailingGap: root.vertical ? 0 : Style.spaceReal(1.5)

  // On a side rail an occupied workspace shows the icons of the apps on it
  // (up to two, one per app) on a small tile instead of a pip, so the rail
  // says where Telegram or Chrome is. Empty workspaces keep their pip.
  // "railIcons" in this widget's shell.json entry: icons per tile, 0 turns
  // the tiles off (pips everywhere).
  readonly property int railIconMax: { var n = Number(setting("railIcons", 2)); return isFinite(n) ? Math.max(0, Math.min(4, Math.round(n))) : 2 }
  readonly property bool railIcons: root.vertical && railIconMax > 0
  readonly property int railIconSize: Math.max(12, Math.round(root.barSize * 0.62))
  readonly property int railIconGap: Style.space(3)
  function appIdOf(toplevel) {
    if (!toplevel) return ""
    var w = toplevel.wayland
    var id = w && w.appId ? w.appId : ((toplevel.lastIpcObject || {})["class"] || "")
    return String(id)
  }
  function appsOn(workspace) {
    if (!workspace) return []
    var seen = ({}), out = []
    var list = workspace.toplevels.values
    for (var i = 0; i < list.length && out.length < root.railIconMax; i++) {
      var id = root.appIdOf(list[i])
      if (!id || seen[id]) continue
      seen[id] = true
      out.push(id)
    }
    return out
  }
  // "" when neither a desktop entry nor the icon theme knows the app (herdr's
  // org.omarchy.* windows, Chrome web apps); the tile shows a letter then.
  function appIcon(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry && entry.icon) return Quickshell.iconPath(entry.icon, true) || Quickshell.iconPath(entry.icon, "application-x-executable")
    return Quickshell.iconPath(appId, true)
  }
  // Web apps are chrome-<host>__<path>-Profile_N; herdr is org.omarchy.herdr-<host>.
  function appLetter(appId) {
    var id = String(appId)
    var web = /^(?:chrome|brave|msedge)-(?:www\.)?([a-z0-9-]+)/i.exec(id)
    if (web) id = web[1]
    else id = id.replace(/^(?:org|com|io|net)\.[^.]+\./i, "")
    return (id.charAt(0) || "?").toUpperCase()
  }

  implicitWidth: grid.implicitWidth + trailingGap
  implicitHeight: grid.implicitHeight

  GridLayout {
    id: grid
    anchors.fill: parent
    anchors.rightMargin: root.trailingGap
    columns: root.vertical ? 1 : root.workspaceIds().length
    columnSpacing: root.vertical ? 0 : Style.space(1)
    rowSpacing: root.vertical ? Style.space(2) : 0

    Repeater {
      model: root.workspaceIds()

      WidgetButton {
        id: pip
        required property int modelData

        readonly property var workspace: root.workspaceById(modelData)
        readonly property bool occupied: workspace !== null && workspace.toplevels.values.length > 0
        // The workspace this bar's monitor shows, whichever monitor has focus.
        readonly property bool focused: root.activeWorkspaceId() === modelData
        readonly property bool urgent: !focused && root.urgentIds[modelData] === true
        readonly property var apps: root.railIcons ? root.appsOn(workspace) : []
        readonly property bool iconMode: apps.length > 0 && !root.showNumbers

        bar: root.bar
        // The base component keys visibility and layout off `text`; this pip
        // draws itself instead, so declare the content and hide the label.
        text: ""
        hasVisualContent: true
        labelVisible: false
        tooltipText: pip.urgent ? "Workspace " + modelData + " \u2014 wants attention"
                                : "Workspace " + modelData

        // Slow breath on the urgent fill, so it draws the eye without the
        // twitchiness of a hard blink.
        property real urgentPulse: 1.0
        SequentialAnimation on urgentPulse {
          running: pip.urgent
          loops: Animation.Infinite
          NumberAnimation { to: 0.25; duration: 900; easing.type: Easing.InOutSine }
          NumberAnimation { to: 1.0; duration: 900; easing.type: Easing.InOutSine }
        }

        horizontalMargin: 5
        verticalPadding: 6
        fixedWidth: root.vertical ? root.barSize : root.pipWidth + Style.spaceReal(9)
        fixedHeight: pip.iconMode
                     ? Math.max(root.barSize, apps.length * root.railIconSize
                                + (apps.length - 1) * root.railIconGap + Style.space(10))
                     : root.barSize
        onPressed: function() { root.focusWorkspace(modelData) }
        onWheelMoved: function(delta) { root.scrollWorkspaces(delta) }

        // Bloom source: a hidden copy of the focused silhouette, existing only
        // to be sampled as a texture.
        //
        // MultiEffect must NOT source the visible Shape directly, even though
        // that appears to work: pointing it at a visible item that also carries
        // layer.enabled made the first pip render as a tiny dot while the others
        // were fine. A dedicated hidden source is the documented arrangement and
        // behaves consistently across every pip.
        Item {
          id: glowSource
          anchors.centerIn: parent
          width: hex.width
          height: hex.height
          visible: false
          layer.enabled: pip.focused && root.glow

          Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
              strokeColor: "transparent"
              strokeWidth: 0
              fillColor: Color.accent
              PathPolyline { path: root.shapePoints(root.maxRadius) }
            }
          }
        }

        // Real gaussian bloom, rather than the stroke-it-several-times trick the
        // wallpapers use. Declared before the crisp Shape so it draws underneath,
        // and gated on focus so the blur cost is paid once, not per pip.
        MultiEffect {
          anchors.fill: glowSource
          source: glowSource
          visible: pip.focused && root.glow && !root.showNumbers && !pip.iconMode
          blurEnabled: true
          autoPaddingEnabled: true
          blur: 1.0
          blurMax: 20
          brightness: 0.10
          saturation: 0.10
          opacity: 0.9
        }

        // Panel style: a hard, unblurred ink shadow offset down-right under the
        // focused pip -- the printed counterpart of the bloom above.
        Shape {
          anchors.centerIn: parent
          width: hex.width
          height: hex.height
          visible: root.ink && pip.focused && !root.showNumbers && !pip.iconMode
          preferredRendererType: Shape.CurveRenderer
          ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillColor: Color.foreground
            PathPolyline { path: root.shapePoints(hex.r, 2.2, 2.2) }
          }
        }

        Shape {
          id: hex
          anchors.centerIn: parent
          visible: !root.showNumbers && !pip.iconMode
          // Sized for the largest state so the focused pip never gets clipped.
          width: root.boxWidth
          height: root.boxHeight
          preferredRendererType: Shape.CurveRenderer

          // The focused pip grows a touch rather than wearing a halo ring; at
          // this size a concentric ring just reads as a muddy double wall.
          // Not readonly: a Behavior can only animate a writable property.
          property real r: pip.focused ? root.maxRadius : root.pipRadius
          // Empty workspaces stay faint; occupied ones read clearly; the
          // focused one fills solid.
          readonly property real dim: pip.focused ? 1.0 : (pip.urgent ? 1.0 : (pip.occupied ? 0.8 : 0.28))
          // Empty pips take the palette foreground rather than the bar's, so
          // they stay legible as "empty" even when bar.text is set to the
          // accent -- otherwise every pip reads as the same colour. Urgent pips
          // use the bar's attention colour (program orange under Lightgrid).
          // Ink style outlines everything in the foreground ink and saves the
          // accent for the focused fill, as a comic spot colour would.
          readonly property color line: pip.urgent ? (pip.bar ? pip.bar.urgent : Color.urgent)
                        : (root.ink ? Color.foreground
                        : (pip.focused || pip.occupied ? Color.accent : Color.foreground))

          Behavior on r {
            NumberAnimation { duration: 170; easing.type: Easing.OutBack }
          }

          ShapePath {
            strokeColor: Qt.alpha(hex.line, hex.dim * (pip.tooltipHovered ? 1.0 : 0.92))
            strokeWidth: root.ink ? (pip.focused ? 2.0 : 1.6) : (pip.focused ? 1.6 : 1.3)
            fillColor: pip.focused ? Qt.alpha(Color.accent, 0.95)
                                   : (pip.urgent ? Qt.alpha(hex.line, 0.45 * pip.urgentPulse)
                                   : (pip.occupied ? Qt.alpha(Color.accent, 0.12)
                                                   : Qt.alpha(hex.line, pip.tooltipHovered ? 0.10 : 0.0)))
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap

            Behavior on strokeColor { ColorAnimation { duration: 160 } }
            Behavior on fillColor { ColorAnimation { duration: 160 } }

            // Centre the polyline in the box, which is sized for the focused
            // radius, so growing the pip doesn't shift it off-centre.
            PathPolyline { path: root.shapePoints(hex.r) }
          }

          // Disc style: the inner core ring of an light disc. Knocked out in
          // the background colour on the focused (filled) disc.
          ShapePath {
            strokeColor: root.pipStyle !== "disc" ? "transparent"
                       : (pip.focused ? Qt.alpha(Color.background, 0.9) : Qt.alpha(hex.line, hex.dim))
            strokeWidth: 1.2
            fillColor: "transparent"
            PathPolyline {
              path: root.circlePoints(root.boxWidth / 2, root.boxHeight / 2, hex.r * 0.42)
            }
          }
        }

        // Rail: the app tile. Focused in the accent, others a faint wash.
        Rectangle {
          visible: pip.iconMode
          anchors.centerIn: parent
          width: root.barSize - Style.space(5)
          height: pip.height - Style.space(4)
          radius: Math.min(Style.cornerRadius, width / 3)
          color: pip.focused ? Color.accent : Qt.alpha(Color.foreground, 0.10)
          border.width: pip.urgent ? 1.5 : 0
          border.color: pip.bar ? pip.bar.urgent : Color.urgent
          Behavior on color { ColorAnimation { duration: Style.duration(160) } }

          Column {
            anchors.centerIn: parent
            spacing: root.railIconGap
            Repeater {
              model: pip.apps
              Item {
                id: appTile
                required property string modelData
                readonly property string icon: root.appIcon(modelData)
                width: root.railIconSize
                height: width
                opacity: pip.focused || pip.urgent ? 1 : 0.8

                Image {
                  anchors.fill: parent
                  visible: appTile.icon !== ""
                  sourceSize.width: width * 2
                  sourceSize.height: height * 2
                  fillMode: Image.PreserveAspectFit
                  asynchronous: true
                  source: appTile.icon
                }
                Rectangle {
                  anchors.fill: parent
                  visible: appTile.icon === ""
                  radius: Style.cornerRadius > 0 ? width / 2 : 0
                  color: pip.focused ? Color.background : Color.accent
                  Text {
                    anchors.centerIn: parent
                    textFormat: Text.PlainText
                    text: root.appLetter(appTile.modelData)
                    font.family: Style.font.family
                    font.pixelSize: Math.round(parent.width * 0.55)
                    font.bold: true
                    color: pip.focused ? Color.accent : Color.background
                  }
                }
              }
            }
          }
        }

        // Shown in place of the pip while SUPER is held. Same colour logic as
        // the pip: focused in the accent, occupied in full ink, empty faint.
        Text {
          anchors.centerIn: parent
          visible: root.showNumbers
          textFormat: Text.PlainText
          text: root.numberLabel(pip.modelData)
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: pip.focused
          color: pip.urgent ? (pip.bar ? pip.bar.urgent : Color.urgent)
               : pip.focused ? Color.accent
               : Qt.alpha(Color.foreground, pip.occupied ? 0.9 : 0.4)
        }
      }
    }
  }
}
