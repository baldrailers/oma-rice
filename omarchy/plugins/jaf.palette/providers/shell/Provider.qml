import QtQuick

// ">command" runs it in a terminal (Ctrl+Enter: in the background).
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    return [{
      key: "", label: q ? "Run " + q : "Type a command to run",
      detail: q ? "Enter: in a terminal  ·  Shift+Enter: in the background" : "Runs in your login shell",
      keywords: "", icon: "", tag: q ? "Run" : "", command: q
    }]
  }

  function actions(row) {
    if (!row.command) return []
    var pal = provider.palette
    return [
      { label: "Run in a terminal", icon: "", run: function() { pal.terminal(row.command) } },
      { label: "Run in the background", icon: "", run: function() { pal.run(row.command) } },
      { label: "Copy command", icon: "", run: function() { pal.copy(row.command) } }
    ]
  }
}
