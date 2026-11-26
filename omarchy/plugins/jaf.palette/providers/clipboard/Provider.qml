import Quickshell
import Quickshell.Io
import QtQuick

// Omarchy's clipboard history (" prefix). Pasting and copying go through
// Omarchy's own scripts by index into the history file. Delete removes an
// entry; Ctrl+Space / Ctrl+A mark several for a batch.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var clips: []
  readonly property string historyPath: provider.palette.home + "/.local/state/omarchy/clipboard-history.json"

  function load(raw) {
    var entries = []
    try { entries = JSON.parse(raw) } catch (e) { entries = [] }
    if (!Array.isArray(entries)) entries = []
    var out = []
    for (var i = 0; i < entries.length; i++) {
      var e = entries[i]
      if (!e) continue
      if (e.type === "image" && e.path) {
        out.push({
          key: "", label: "Image", detail: (e.mime || "image") + (e.capturedAt ? "  ·  " + e.capturedAt : ""),
          keywords: "image picture screenshot", icon: "", appIcon: e.path, tag: "Image",
          historyIndex: i, isImage: true, mime: e.mime || "image/png", path: e.path, markKey: "image:" + e.path,
          preview: e.path, previewKind: "image"
        })
      } else if (e.type === "text" && typeof e.text === "string" && e.text.trim()) {
        var text = e.text
        var lines = text.split("\n")
        var first = lines.filter(function(l) { return l.trim() })[0] || text
        out.push({
          key: "", label: first.trim().replace(/\s+/g, " ").substring(0, 200),
          detail: lines.length > 1 ? lines.length + " lines  ·  " + text.length + " characters" : text.length + " characters",
          keywords: text.substring(0, 2000), icon: "", tag: "Clip", historyIndex: i, text: text, markKey: "text:" + text,
          previewKind: "text", previewText: text, highlight: true
        })
      }
    }
    provider.clips = out
    provider.palette.update()
  }

  // Newest first among matches, as in the clipboard panel.
  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    if (!q) return provider.clips.slice(0, 60)
    return provider.palette.filter(provider.clips, q).slice(0, 60)
  }

  // Marks span searches, so batch actions see every entry.
  function markable() { return provider.clips }

  function emptyText() { return "Clipboard history is empty" }

  // Removes entries by their markKey, rewriting the history file.
  function remove(rows) {
    var drop = ({})
    rows.forEach(function(r) { drop[r.markKey] = true })
    var entries = []
    try { entries = JSON.parse(historyFile.text()) } catch (e) { return }
    if (!Array.isArray(entries)) return
    var kept = entries.filter(function(e) {
      var key = e && e.type === "image" ? "image:" + e.path : "text:" + (e && e.text)
      return !drop[key]
    })
    historyFile.setText(JSON.stringify(kept, null, 2) + "\n")
    provider.load(JSON.stringify(kept))
  }

  function removeQuestion(n) { return "Remove " + n + " entries from clipboard history?" }

  function markedActions(rows) {
    var pal = provider.palette
    var n = rows.length
    var text = rows.filter(function(r) { return !r.isImage }).map(function(r) { return r.text }).join("\n")
    return [
      { label: "Remove " + n + " selected from history", icon: "", keep: true, run: function() {
        pal.confirm(provider.removeQuestion(n), function() { provider.remove(rows) })
      } },
      { label: "Copy " + n + " selected, one per line", icon: "", run: function() { pal.copy(text, "Copied " + n + " entries") } }
    ]
  }

  function actions(row) {
    var pal = provider.palette
    var bin = pal.omarchyPath + "/bin/"
    var removeIt = { label: "Remove from history", icon: "", keep: true, run: function() { provider.remove([row]) } }
    if (row.isImage) return [
      { label: "Paste", icon: "", run: function() { pal.runArgv([bin + "omarchy-clipboard-paste-file", row.mime, row.path]) } },
      { label: "Copy", icon: "", run: function() { pal.runArgv([bin + "omarchy-clipboard-paste-file", "--copy-only", row.mime, row.path]) } },
      removeIt
    ]
    return [
      { label: "Paste", icon: "", run: function() { pal.runArgv([bin + "omarchy-clipboard-paste-text", "--shift-insert", "--history-index", String(row.historyIndex)]) } },
      { label: "Copy", icon: "", run: function() { pal.runArgv([bin + "omarchy-clipboard-paste-text", "--copy-only", "--history-index", String(row.historyIndex)]) } },
      removeIt
    ]
  }

  FileView {
    id: historyFile
    path: provider.historyPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: provider.load(text())
    onFileChanged: reload()
  }
}
