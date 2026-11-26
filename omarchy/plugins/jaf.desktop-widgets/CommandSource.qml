// The data side of a command widget: runs the widget.json `command` with sh
// in the widget's folder every `interval` seconds (default 60, at least 5),
// and again whenever one of its settings changes. Each setting is in the
// command's environment as W_<KEY> (key upper-cased, other characters as _).
//
// Output is either JSON, a layout (PROVIDERS.md, "Layouts"), or plain text:
// up to 12 lines, each "label<TAB>value" or a line shown whole, which becomes
// a list layout of kv items. Either way the widget gets `view`. Output is
// capped at 256 KB.
import QtQuick
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  // The layout to draw: { title?, layout, columns, gap, items }.
  property var view: ({ layout: "list", items: [] })
  property bool failed: false
  property string error: ""

  readonly property int interval: Math.max(5, Number(manifest && manifest.interval) || 60)

  function envFor(settings) {
    var env = ({})
    for (var k in settings || {}) {
      var v = settings[k]
      env["W_" + String(k).toUpperCase().replace(/[^A-Z0-9]/g, "_")] = typeof v === "object" ? JSON.stringify(v) : String(v)
    }
    return env
  }

  function parse(raw) {
    var text = String(raw || "")
    if (text.length > 262144) return { layout: "list", items: [{ type: "text", value: "Output too large", tone: "urgent" }] }
    var trimmed = text.trim()
    if (trimmed.charAt(0) === "{") {
      try {
        var spec = JSON.parse(trimmed)
        if (spec && typeof spec === "object" && !Array.isArray(spec)) return spec
      } catch (e) {
        return { layout: "list", items: [{ type: "text", value: "Bad JSON: " + String(e).slice(0, 80), tone: "urgent", wrap: true }] }
      }
    }
    return {
      layout: "list",
      gap: 6,
      items: text.split("\n").filter(function (l) { return l.trim() !== "" }).slice(0, 12).map(function (l) {
        var f = l.split("\t")
        return f.length > 1 ? { type: "kv", label: f[0].slice(0, 60), value: f.slice(1).join(" ").slice(0, 80) }
                            : { type: "kv", label: "", value: l.slice(0, 120) }
      })
    }
  }

  Process {
    id: proc
    workingDirectory: src.dir
    environment: src.envFor(src.settings)
    command: ["sh", "-c", String(src.manifest && src.manifest.command || "true")]
    stdout: StdioCollector {
      onStreamFinished: src.view = src.parse(text)
    }
    stderr: StdioCollector {
      onStreamFinished: src.error = String(text).trim().slice(0, 200)
    }
    onExited: function (code) { src.failed = code !== 0 }
  }

  function run() { if (!proc.running) proc.running = true; else rerun.restart() }

  // A settings change while it runs: go again once it's done.
  Timer { id: rerun; interval: 500; onTriggered: src.run() }

  onSettingsChanged: run()

  Timer {
    interval: src.interval * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: src.run()
  }
}
