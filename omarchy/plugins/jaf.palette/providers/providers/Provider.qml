import Quickshell
import Quickshell.Io
import QtQuick

// The palette's own providers: "providers" lists every one (built-in and
// yours, on or off), Enter turns one on or off (written to the "providers"
// section of jaf-palette.json), and "New command provider…" / "New QML
// provider…" start one of your own in ~/.config/omarchy/extensions/palette/.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  // Shown at once after a toggle, until the settings file is read back.
  property var pending: ({})

  function describe(p) {
    var m = p.manifest
    var how = []
    if (m.prefix) how.push("prefix " + m.prefix)
    if (Array.isArray(m.words) && m.words.length) how.push("“" + m.words.join("”, “") + "”")
    if (m.command) how.push("command")
    var where = p.user ? (p.replaces ? "Yours, replaces the built-in" : "Yours") : "Built-in"
    return [where].concat(how).join("  ·  ")
  }

  function isOn(p) {
    return provider.pending.hasOwnProperty(p.id) ? provider.pending[p.id] : p.enabled
  }

  function rowsNow() {
    var list = (provider.palette.providerList || []).slice()
    list.sort(function(a, b) {
      if (a.user !== b.user) return a.user ? -1 : 1
      return String(a.manifest.name || a.id).toLowerCase() < String(b.manifest.name || b.id).toLowerCase() ? -1 : 1
    })
    var out = list.map(function(p) {
      var on = provider.isOn(p)
      var self = p.id === provider.manifest.id
      return {
        key: "", label: String(p.manifest.name || p.id), detail: provider.describe(p),
        keywords: p.id + " " + (p.manifest.name || "") + (p.user ? " yours mine user" : " built-in builtin"),
        icon: p.user ? "" : "", tag: self ? "Always on" : (on ? "On" : "Off"),
        provId: p.id, dir: p.dir, user: p.user, on: on, self: self,
        // provider.json pretty-printed, since most are written on one line.
        previewKind: "text", previewText: JSON.stringify(p.manifest, null, 2), language: "json"
      }
    })
    return [
      { key: "", label: "New command provider…", detail: "A shell command that prints one result per line", keywords: "new create add command",
        icon: "", tag: "New", create: "command" },
      { key: "", label: "New QML provider…", detail: "Live data, previews, your own actions (see PROVIDERS.md)", keywords: "new create add qml",
        icon: "", tag: "New", create: "qml" }
    ].concat(out)
  }

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    var rows = provider.rowsNow()
    return q ? provider.palette.rank(rows, q) : rows
  }

  function hint() { return "Enter turns on/off   → open its folder or code   Esc back" }

  function setEnabled(row, on) {
    var next = ({})
    for (var k in provider.pending) next[k] = provider.pending[k]
    next[row.provId] = on
    provider.pending = next
    toggleProc.command = ["python3", provider.dir + "/set-enabled.py", provider.palette.configPath, row.provId, on ? "on" : "off"]
    toggleProc.running = true
    provider.palette.update()
  }

  // A starter provider in your folder, opened in the editor.
  function create(kind) {
    var pal = provider.palette
    pal.input(kind === "qml" ? "New QML provider named" : "New command provider named", "", {
      hint: "Lowercase letters, digits and dashes, e.g. my-tools"
    }, function(text) {
      var id = text.trim().toLowerCase()
      if (!/^[a-z0-9][a-z0-9-]*$/.test(id)) { pal.notify("Not a provider name", "Use lowercase letters, digits and dashes"); return }
      if ((pal.providerList || []).some(function(p) { return p.id === id && p.user })) { pal.notify("You already have a provider named " + id); return }
      createProc.target = pal.userProviderDir + "/" + id
      createProc.command = ["bash", "-c",
        "dir=$1; id=$2; kind=$3; tpl=$4; [ -e \"$dir\" ] && { omarchy-notification-send \"$dir already exists\"; exit 1; }; " +
        "mkdir -p \"$dir\" && cp \"$tpl/$kind/\"* \"$dir/\" && sed -i \"s/__ID__/$id/g\" \"$dir\"/* && omarchy-launch-editor \"$dir\"",
        "bash", createProc.target, id, kind, provider.dir + "/templates"]
      createProc.running = true
    })
  }

  function actions(row) {
    var pal = provider.palette
    if (row.create) return [{ label: row.label, icon: "", keep: true, run: function() { provider.create(row.create) } }]
    var acts = []
    if (!row.self) acts.push({ label: row.on ? "Turn off" : "Turn on", icon: row.on ? "" : "", keep: true, run: function() { provider.setEnabled(row, !row.on) } })
    acts.push({ label: row.user ? "Open its folder in the editor" : "Open its code in the editor", icon: "", run: function() { pal.edit(row.user ? row.dir : row.dir + "/Provider.qml") } })
    acts.push({ label: "Open its folder", icon: "", run: function() { pal.runArgv(["xdg-open", row.dir]) } })
    acts.push({ label: "Open the settings file", icon: "", run: function() { pal.edit(pal.configPath) } })
    acts.push({ label: "Open PROVIDERS.md", icon: "", run: function() { pal.edit(pal.pluginDir + "/PROVIDERS.md") } })
    return acts
  }

  Process {
    id: toggleProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (text.trim()) provider.palette.notify("Couldn't change the provider", text.trim())
    }
    // The palette rereads the settings file itself; drop the stand-in state.
    onExited: clearPending.restart()
  }
  Timer { id: clearPending; interval: 1500; onTriggered: provider.pending = ({}) }

  Process {
    id: createProc
    property string target: ""
  }
}
