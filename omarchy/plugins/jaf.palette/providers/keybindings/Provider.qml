import Quickshell
import Quickshell.Io
import QtQuick

// Omarchy's keybindings, run by name. Hyprland keeps them as Lua closures,
// so hypr/palette.lua records each described one (jaf_palette_binds /
// jaf_palette_run). Other providers run bindings through runByLabel().
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []

  function refresh() {
    if (!bindsProc.running) bindsProc.running = true
  }

  function prettyKeys(keys) {
    return String(keys || "")
      .replace(/\bSUPER\b/g, "Super").replace(/\bSHIFT\b/g, "Shift")
      .replace(/\bCTRL\b/g, "Ctrl").replace(/\bALT\b/g, "Alt")
      .replace(/\bcode:(1\d)\b/g, function(m, n) { return String((parseInt(n, 10) - 9) % 10) })
      .replace(/\s*\+\s*/g, "+")
  }

  function load(raw) {
    var lines = String(raw || "").split("\n")
    var out = []
    var seen = ({})
    for (var i = 0; i < lines.length; i++) {
      var parts = lines[i].split("\t")
      if (parts.length < 3) continue
      var description = parts.slice(2).join("\t").trim()
      if (!description || seen[description]) continue
      seen[description] = true
      var keys = provider.prettyKeys(parts[1])
      out.push({
        key: "key:" + description,
        label: description,
        detail: "Keybinding",
        keywords: keys,
        icon: "",
        tag: keys,
        bindIndex: parseInt(parts[0], 10)
      })
    }
    provider.rows = out
    provider.palette.update()
  }

  // Runs the binding with this description. A delay lets the palette unmap
  // first, so the binding acts on the window that had focus.
  function runByLabel(description, delayMs) {
    var row = provider.rows.filter(function(r) { return r.label === description })[0]
    if (!row) return false
    provider.runIndex(row.bindIndex, delayMs)
    return true
  }

  function runIndex(index, delayMs) {
    var call = "hyprctl eval 'jaf_palette_run(" + index + ")'"
    provider.palette.run(delayMs ? "sleep " + (delayMs / 1000) + "; " + call : call)
  }

  function opened() { refresh() }

  // "#" alone lists every binding alphabetically.
  function query(q, ctx) {
    if (ctx.mode !== "prefix" || q) return null
    return provider.rows.slice().sort(function(a, b) { return a.label.toLowerCase() < b.label.toLowerCase() ? -1 : 1 })
  }

  function actions(row) {
    return [
      { label: "Run", icon: "", run: function() { provider.runIndex(row.bindIndex, 150) } },
      { label: "Copy keys", icon: "", run: function() { provider.palette.copy(row.tag) } }
    ]
  }

  Component.onCompleted: refresh()

  Process {
    id: bindsProc
    command: ["hyprctl", "repl", "return jaf_palette_binds and jaf_palette_binds() or ''"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
