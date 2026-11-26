import Quickshell
import Quickshell.Io
import QtQuick

// Open windows. Enter switches to one; the empty palette lists them under
// "Windows". focused() is the window you were in, for window commands.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  readonly property string switchIcon: ""

  function refresh() {
    if (!clientsProc.running) clientsProc.running = true
  }

  function load(raw) {
    var clients = []
    try { clients = JSON.parse(raw) } catch (e) { clients = [] }
    clients.sort(function(a, b) { return (a.focusHistoryID || 0) - (b.focusHistoryID || 0) })
    var apps = provider.palette.provider("apps")
    var out = []
    for (var i = 0; i < clients.length; i++) {
      var c = clients[i]
      if (!c || !c.mapped || !c.address) continue
      var app = apps ? apps.forClass(c.class) : null
      // Without a desktop entry (browser web apps, scratch terminals) the
      // title says more than the class does.
      var name = app ? app.label : (c.title || c.class || "Window")
      var info = app ? (c.title || "") : (c.class || "")
      var ws = c.workspace && c.workspace.name ? c.workspace.name : ""
      if (ws.indexOf("special:") === 0) ws = ws.substring(8)
      var focused = c.focusHistoryID === 0
      out.push({
        key: "win:" + String(c.class || "").toLowerCase(),
        label: name,
        detail: info + (ws ? "  ·  workspace " + ws : ""),
        keywords: [c.title, c.class, c.initialClass].join(" "),
        icon: "",
        appIcon: app ? app.appIcon : "",
        tag: focused ? "Focused" : "Window",
        address: c.address,
        title: c.title || "",
        focused: focused,
        appId: app ? app.appId : "",
        // A running app's window stands in for its launcher (unless it's the
        // window you're in); Ctrl+Enter still opens a new one.
        supersedes: app && !focused ? [app.key] : [],
        // The window you're in ranks below the others.
        boost: focused ? -200 : 0
      })
    }
    provider.rows = out
    provider.palette.update()
  }

  function focused() {
    for (var i = 0; i < provider.rows.length; i++) if (provider.rows[i].focused) return provider.rows[i]
    return null
  }

  function opened() { refresh() }

  function home() {
    return [{ section: "Windows", order: 100, rows: provider.rows.filter(function(w) { return !w.focused }) }]
  }

  // The most recently used window of an app, other than the one you're in.
  function forApp(appId) {
    for (var i = 0; i < provider.rows.length; i++) {
      var w = provider.rows[i]
      if (w.appId === appId && !w.focused) return w
    }
    return null
  }

  function switchTo(row) {
    provider.palette.hypr("hl.dsp.focus({ window = \"address:" + row.address + "\" })")
  }

  function actions(row) {
    var ref = "address:" + row.address
    var apps = provider.palette.provider("apps")
    var list = [
      { label: "Switch to window", icon: "", run: function() { provider.palette.hypr("hl.dsp.focus({ window = \"" + ref + "\" })") } },
      { label: "Bring to this workspace", icon: "", run: function() {
        provider.palette.runArgv(["bash", "-c", "ws=$(hyprctl activeworkspace -j | jq -r .id) && hyprctl dispatch \"hl.dsp.window.move({ workspace = '$ws', window = '$1' })\"", "bash", ref])
      } },
      { label: "Close window", icon: "", run: function() { provider.palette.hypr("hl.dsp.window.close({ window = \"" + ref + "\" })") } },
      { label: "Copy title", icon: "", run: function() { provider.palette.copy(row.title || row.label) } }
    ]
    if (row.appId && apps)
      list.splice(1, 0, { label: "Open new window", icon: apps.newWindowIcon, run: function() { apps.launch(row.appId, row.label) } })
    return list
  }

  Component.onCompleted: refresh()

  Process {
    id: clientsProc
    command: ["hyprctl", "-j", "clients"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
