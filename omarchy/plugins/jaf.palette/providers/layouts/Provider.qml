import Quickshell
import Quickshell.Io
import QtQuick

// Saved workspace layouts (jaf-workspace-layout): "save layout <name>" saves
// the workspace you were in, a layout's row restores it (starting apps that
// aren't running), and "layouts" lists them all.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []

  function refresh() {
    if (!listProc.running) listProc.running = true
  }

  function load(raw) {
    provider.rows = String(raw || "").split("\n").filter(function(l) { return l }).map(function(line) {
      var f = line.split("\t")
      var saved = new Date(f[4])
      return {
        key: "layout:" + f[0], label: "Layout: " + f[0],
        detail: "Workspace " + f[1] + "  ·  " + f[2] + " windows: " + f[3] + "  ·  saved " + saved.toLocaleDateString(Qt.locale(), "d MMM"),
        keywords: "layout restore workspace " + f[0] + " " + f[3], icon: "", tag: "Layout",
        name: f[0], workspace: f[1]
      }
    })
    provider.palette.update()
  }

  function opened() { refresh() }

  function names() { return provider.rows.map(function(r) { return r.name }) }

  function run(argv) {
    provider.palette.dismiss()
    provider.palette.runArgv(["jaf-workspace-layout"].concat(argv))
  }

  function save(name) {
    name = String(name || "").trim()
    if (!name) return
    if (!/^[A-Za-z0-9][A-Za-z0-9 _-]*$/.test(name)) {
      provider.palette.notify("Layout not saved", "Names use letters, digits, spaces, - and _")
      return
    }
    if (provider.names().indexOf(name) >= 0)
      provider.palette.confirm("Replace layout “" + name + "” with this workspace?", function() { provider.run(["save", name]) })
    else provider.run(["save", name])
  }

  function saveRow(name) {
    return {
      key: "", isSave: true, name: name, pinned: true, icon: "", tag: "Layout",
      label: name ? "Save this workspace as layout “" + name + "”" : "Save this workspace as a layout…",
      detail: provider.names().indexOf(name) >= 0 ? "Replaces the saved one" : "Its windows, their order and how to start each app"
    }
  }

  function query(q, ctx) {
    if (ctx.mode !== "all") return null
    var m = /^save\s+(?:this\s+)?(?:workspace\s+)?(?:as\s+)?layout(?:\s+(.+))?$/i.exec(q)
    if (m) return [provider.saveRow(m[1] ? m[1].trim() : "")]
    if (/^(layouts?|restore(\s+layout)?)$/i.test(q))
      return { exclusive: true, rows: provider.rows.concat([provider.saveRow("")]) }
    m = /^(?:restore|load)\s+(?:layout\s+)?(.+)$/i.exec(q)
    if (m) return { exclusive: true, rows: provider.palette.filter(provider.rows, m[1]) }
    return null
  }

  function actions(row) {
    var pal = provider.palette
    if (row.isSave) return [{ label: row.label, icon: "", keep: true, run: function() {
      if (row.name) provider.save(row.name)
      else pal.input("Layout name", "", { hint: "Letters, digits, spaces, - and _" }, provider.save)
    } }]
    return [
      { label: "Restore on workspace " + row.workspace, icon: "", run: function() { pal.runArgv(["jaf-workspace-layout", "restore", row.name]) } },
      { label: "Restore on this workspace", icon: "", run: function() { pal.runArgv(["jaf-workspace-layout", "restore", row.name, "--to", "here"]) } },
      { label: "Replace with this workspace", icon: "", keep: true, run: function() { provider.save(row.name) } },
      { label: "Delete layout", icon: "", keep: true, run: function() {
        pal.confirm("Delete layout “" + row.name + "”?", function() { provider.run(["delete", row.name]) })
      } }
    ]
  }

  Component.onCompleted: refresh()

  Process {
    id: listProc
    command: ["jaf-workspace-layout", "list"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
