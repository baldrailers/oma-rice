import Quickshell
import Quickshell.Io
import QtQuick

// Emoji (: prefix) from Omarchy's emoji list; Enter types one into the
// focused app.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var data: []
  property var built: null

  // Rows are built the first time ":" is typed.
  function emojiRows() {
    if (provider.built) return provider.built
    var out = []
    for (var i = 0; i < provider.data.length; i++) {
      var e = provider.data[i]
      if (!e || !e.e) continue
      var k = String(e.k || "")
      // Keywords repeat the name in snake_case ("fire_engine fire engine").
      var seen = ({})
      var name = k.replace(/_/g, " ").split(/\s+/).filter(function(w) {
        if (!w || seen[w]) return false
        seen[w] = true
        return true
      }).join(" ")
      out.push({ key: "emoji:" + e.e, label: name.charAt(0).toUpperCase() + name.substring(1), detail: "", keywords: k, icon: e.e, tag: "", emoji: e.e })
    }
    provider.built = out
    return out
  }

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    return q ? provider.palette.rank(provider.emojiRows(), q) : provider.emojiRows().slice(0, 60)
  }

  function actions(row) {
    var pal = provider.palette
    return [
      { label: "Type " + row.emoji, icon: row.emoji, run: function() { pal.runArgv([pal.omarchyPath + "/bin/omarchy-menu-emoji-insert", row.emoji]) } },
      { label: "Copy " + row.emoji, icon: "", run: function() { pal.copy(row.emoji, "Copied " + row.emoji) } }
    ]
  }

  FileView {
    path: provider.palette.omarchyPath + "/shell/plugins/emojis/emojis.json"
    printErrors: false
    onLoaded: {
      try { provider.data = JSON.parse(text()) } catch (e) { provider.data = [] }
      provider.built = null
    }
  }
}
