import Quickshell
import Quickshell.Io
import QtQuick

// Example QML provider: quick notes kept in a text file, one per line.
//
//   note buy milk     pinned row "Add note: buy milk"; Enter saves it
//   note / notes      lists your notes (newest first); they also turn up in
//                     plain searches
//
// Settings (jaf-palette.json → "providers": { "notes": { "file": "…" } }):
// "file" is where notes live (default ~/notes.txt).
Item {
  id: provider

  // Set by the palette when it loads the provider.
  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  // Rows searched in plain searches. Assigning a new array updates them.
  property var rows: []

  readonly property string file: provider.palette.expandPath(provider.settings.file || "~/notes.txt")

  function load(text) {
    var lines = String(text || "").split("\n").filter(function(l) { return l.trim() })
    provider.rows = lines.reverse().map(function(line, i) {
      return {
        key: "note:" + line,        // remembered when picked; "" to skip
        label: line,
        detail: "Note  ·  " + provider.palette.tildePath(provider.file),
        keywords: "note",
        icon: "",
        tag: "Note",
        text: line
      }
    })
    provider.palette.update()       // redraw if the palette is open
  }

  // Called for every search. ctx.mode is "prefix" in this provider's own
  // mode (after "note "), "all" in a plain search. Return rows, null, or
  // { rows, exclusive, preview }.
  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    if (!q) return provider.rows
    // "note <text>": offer to add it, above any matching notes.
    var add = { key: "", label: "Add note: " + q, detail: "Enter saves it to " + provider.palette.tildePath(provider.file),
                keywords: "", icon: "", tag: "New", adding: q, pinned: true }
    return [add].concat(provider.palette.rank(provider.rows, q))
  }

  // What a row can do; Enter runs the first, Ctrl+Enter the second.
  function actions(row) {
    var pal = provider.palette
    if (row.adding) return [{ label: "Save note", icon: "", run: function() {
      pal.runArgv(["bash", "-c", "printf '%s\\n' \"$2\" >> \"$1\"", "bash", provider.file, row.adding])
      pal.notify("Note saved", row.adding)
    } }]
    return [
      { label: "Copy", icon: "", run: function() { pal.copy(row.text) } },
      { label: "Open notes file", icon: "", run: function() { pal.edit(provider.file) } },
      { label: "Delete note", icon: "", keep: true, run: function() {
        pal.confirm("Delete this note?", function() {
          pal.runArgv(["bash", "-c", "grep -vxF -- \"$2\" \"$1\" > \"$1.tmp\"; mv \"$1.tmp\" \"$1\"", "bash", provider.file, row.text])
        })
      } }
    ]
  }

  function emptyText(q) { return q ? "" : "No notes yet: type note <text>" }

  FileView {
    path: provider.file
    watchChanges: true
    printErrors: false
    onLoaded: provider.load(text())
    onLoadFailed: provider.load("")
    onFileChanged: reload()
  }
}
