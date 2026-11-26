import Quickshell
import Quickshell.Io
import QtQuick

// Your processes, for "kill <name>" (or "ps"). Enter asks, then ends one
// with SIGTERM; Ctrl+Enter force-kills; with several matches a last row ends
// them all.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var procs: []

  function refresh() {
    if (!psProc.running) psProc.running = true
  }

  // Entering "kill" mode lists processes afresh.
  function entered() { refresh() }

  function load(raw) {
    var apps = provider.palette.provider("apps")
    var out = []
    String(raw || "").split("\n").forEach(function(line) {
      var m = /^\s*(\d+)\s+([\d.]+)\s+(\d+)\s+(.{32})\s(.*)$/.exec(line)
      if (!m) return
      var comm = m[4].trim()
      var args = m[5].trim()
      if (comm === "ps" && /\bps -u\b/.test(args)) return
      var mb = Math.round(parseInt(m[3], 10) / 1024)
      // Name it after what was invoked (argv[0]), which says more than the
      // kernel's 15-character comm for scripts and renamed processes.
      var argv0 = args.split(/\s+/)[0] || comm
      var name = argv0.charAt(0) === "[" ? comm : argv0.substring(argv0.lastIndexOf("/") + 1) || comm
      var app = apps ? (apps.forClass(name) || apps.forClass(comm)) : null
      out.push({
        key: "", label: name, pid: parseInt(m[1], 10), cpu: parseFloat(m[2]), comm: comm,
        detail: "PID " + m[1] + "  ·  " + m[2] + "% CPU  ·  " + mb + " MB  ·  " + args,
        // Only the program names count as keywords; a match deep in another
        // process's arguments (a shell running a command that mentions it)
        // must not rank with the process itself.
        keywords: comm, argsText: args.toLowerCase(), icon: "", appIcon: app ? app.appIcon : "", tag: m[2] + "%",
        previewKind: "text", previewText: args + "\n\nPID " + m[1] + "\nCPU " + m[2] + "%\nMemory " + mb + " MB"
      })
    })
    provider.procs = out
    provider.palette.update()
  }

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    if (!q) return provider.procs.slice(0, 60)
    var found = provider.palette.rank(provider.procs, q)
    // Then processes that only mention it in their arguments (a script run
    // by an interpreter, an app started with a flag), busiest first. The
    // term must start a word there and be at least 3 letters, so "fo" can't
    // match inside "--force".
    var terms = q.toLowerCase().split(/\s+/).filter(function(t) { return t })
    var esc = function(t) { return t.replace(/[.*+?^${}()|[\]\\]/g, "\\$&") }
    var wordStart = terms.map(function(t) { return new RegExp("(^|[\\s/=_.-])" + esc(t)) })
    var byArgs = terms.every(function(t) { return t.length >= 3 }) ? provider.procs.filter(function(r) {
      if (found.indexOf(r) >= 0) return false
      return wordStart.every(function(re) { return re.test(r.argsText) })
    }).map(function(r) {
      var copy = {}
      for (var k in r) copy[k] = r[k]
      copy.tag = "in args  ·  " + r.cpu + "%"
      copy.viaArgs = true
      return copy
    }) : []
    // Several processes with that name: offer to end them all at once, last,
    // so the default selection is always a single process. Argument-only
    // matches never join it.
    if (found.length > 1) {
      var pids = found.map(function(r) { return r.pid })
      var named = found.slice()
      found.push({
        key: "", killAll: true, pids: pids, label: "End all " + pids.length + " named “" + q + "”",
        detail: named.slice(0, 6).map(function(r) { return r.label + " " + r.pid }).join(", ") + (pids.length > 6 ? ", …" : ""),
        keywords: "", icon: "\uf00d", tag: "All", previewKind: "text",
        previewText: named.map(function(r) { return r.pid + "  " + r.label + "  " + r.cpu + "%" }).join("\n")
      })
    }
    found = found.concat(byArgs)
    return found
  }

  function emptyText(q) { return q ? "No process of yours matches" : "Loading processes…" }

  function signal(pids, force) {
    provider.palette.runArgv(["kill"].concat(force ? ["-KILL"] : ["-TERM"]).concat(pids.map(String)))
    settle.restart()
  }

  function actions(row) {
    var pal = provider.palette
    if (row.killAll) return [
      { label: "End all " + row.pids.length, icon: "", keep: true, run: function() {
        pal.confirm("End " + row.pids.length + " processes?", function() { provider.signal(row.pids, false) })
      } },
      { label: "Force kill all " + row.pids.length, icon: "", keep: true, run: function() {
        pal.confirm("Force kill " + row.pids.length + " processes? Unsaved work in them is lost.", function() { provider.signal(row.pids, true) })
      } }
    ]
    return [
      { label: "End " + row.label, icon: "", keep: true, run: function() {
        pal.confirm("End " + row.label + " (PID " + row.pid + ")?", function() { provider.signal([row.pid], false) })
      } },
      { label: "Force kill " + row.label, icon: "", keep: true, run: function() {
        pal.confirm("Force kill " + row.label + " (PID " + row.pid + ")? Unsaved work in it is lost.", function() { provider.signal([row.pid], true) })
      } },
      { label: "Copy PID", icon: "", run: function() { pal.copy(String(row.pid)) } }
    ]
  }

  Timer { id: settle; interval: 600; onTriggered: provider.refresh() }

  Process {
    id: psProc
    command: ["bash", "-c", "ps -u \"$USER\" -o pid=,pcpu=,rss=,comm:32=,args= --sort=-pcpu"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
