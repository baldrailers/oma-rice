import QtQuick

// Commands from "commands" in jaf-palette.json:
//   { "label": "Update system", "command": "omarchy update", "terminal": true,
//     "keywords": "upgrade", "icon": "", "description": "…" }
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property var rows: {
    var cmds = provider.palette && Array.isArray(provider.palette.config.commands) ? provider.palette.config.commands : []
    return cmds.filter(function(c) { return c && c.label && c.command }).map(function(c) {
      return {
        key: "cmd:" + c.label, label: String(c.label),
        detail: String(c.description || c.command), keywords: String(c.keywords || "") + " " + c.command,
        icon: c.icon || "\uf120", tag: "Command", command: String(c.command), terminal: !!c.terminal
      }
    })
  }

  function actions(row) {
    var pal = provider.palette
    var runIt = function(inTerm) { return function() { if (inTerm) pal.terminal(row.command); else pal.run(row.command) } }
    return [
      { label: row.terminal ? "Run in a terminal" : "Run", icon: "\uf04b", run: runIt(row.terminal) },
      { label: row.terminal ? "Run in the background" : "Run in a terminal", icon: "\uf120", run: runIt(!row.terminal) },
      { label: "Copy command", icon: "\uf0c5", run: function() { pal.copy(row.command) } }
    ]
  }
}
