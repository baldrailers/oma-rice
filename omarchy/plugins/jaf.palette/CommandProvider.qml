import Quickshell
import Quickshell.Io
import QtQuick

// A provider made from a shell command, for provider.json files that set
// "command" instead of shipping a Provider.qml. The command prints one
// result per line, fields separated by tabs:
//
//   label <TAB> detail <TAB> command to run <TAB> icon
//
// Only the label is required. A line without a command copies its label.
// With "dynamic": true the command runs again as you type in this
// provider's own mode, with the query as $1; otherwise it runs when the
// palette opens and its lines are searched like any other rows.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  property var dynamicRows: []
  property string dynamicQuery: ""
  property string pendingQuery: ""

  readonly property bool dynamic: !!(manifest && manifest.dynamic)
  readonly property bool terminal: !!(manifest && manifest.terminal)

  function parse(raw) {
    var out = []
    String(raw || "").split("\n").forEach(function(line) {
      if (!line.trim()) return
      var f = line.split("\t")
      out.push({
        key: (manifest.id || "cmd") + ":" + f[0],
        label: f[0],
        detail: f[1] || "",
        keywords: f[1] || "",
        command: f[2] || "",
        icon: f[3] || manifest.icon || "",
        tag: manifest.tag || manifest.name || ""
      })
    })
    return out
  }

  function refresh() {
    if (provider.dynamic || staticProc.running) return
    staticProc.running = true
  }

  function opened() { refresh() }

  function query(q, ctx) {
    if (!provider.dynamic || ctx.mode !== "prefix") return null
    if (q !== provider.dynamicQuery) {
      provider.pendingQuery = q
      delay.restart()
    }
    return provider.dynamicRows
  }

  function actions(row) {
    var acts = []
    if (row.command) {
      var inTerm = function(t) { return function() { if (t) provider.palette.terminal(row.command); else provider.palette.run(row.command) } }
      acts.push({ label: provider.terminal ? "Run in a terminal" : "Run", icon: "", run: inTerm(provider.terminal) })
      acts.push({ label: provider.terminal ? "Run in the background" : "Run in a terminal", icon: "", run: inTerm(!provider.terminal) })
    }
    acts.push({ label: "Copy “" + row.label + "”", icon: "", run: function() { provider.palette.copy(row.label) } })
    if (row.command) acts.push({ label: "Copy command", icon: "", run: function() { provider.palette.copy(row.command) } })
    return acts
  }

  function emptyText(q) {
    return provider.dynamic && q !== provider.dynamicQuery ? "Searching…" : ""
  }

  Component.onCompleted: refresh()

  Process {
    id: staticProc
    command: ["bash", "-c", provider.manifest ? String(provider.manifest.command) : "true"]
    workingDirectory: provider.dir
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { provider.rows = provider.parse(text); provider.palette.update() }
    }
  }

  Timer {
    id: delay
    interval: 150
    onTriggered: {
      if (dynamicProc.running) { dynamicProc.running = false }
      dynamicProc.q = provider.pendingQuery
      dynamicProc.running = true
    }
  }

  Process {
    id: dynamicProc
    property string q: ""
    command: ["bash", "-c", provider.manifest ? String(provider.manifest.command) : "true", "bash", dynamicProc.q]
    workingDirectory: provider.dir
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        provider.dynamicRows = provider.parse(text)
        provider.dynamicQuery = dynamicProc.q
        provider.palette.update()
      }
    }
  }
}
