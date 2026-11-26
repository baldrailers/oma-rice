import Quickshell
import Quickshell.Io
import QtQuick

// Terminal sessions: every herdr workspace on each saved herdr machine (the
// NUC), with its agent's status and task; local herdr and tmux sessions; and
// project folders on those machines, which open (or create) a workspace.
// The empty palette leads with agents that are done or waiting ("Agents");
// "agents" lists every workspace with one.
//
// Settings: "machineProjectRoots": { "<machine>": ["/srv/work/*/*", …] } at
// the top of jaf-palette.json, or "projectRoots" in providers.herdr.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var sessionRows: []
  property var remoteProjectRows: []
  property var machines: []
  property real remoteScannedAt: 0
  readonly property var rows: provider.sessionRows.concat(provider.remoteProjectRows)

  readonly property var defaultMachineRoots: ["/srv/work/*/*", "~/Work/*", "~/Projects/*"]

  function refresh() {
    if (!sessionsProc.running) sessionsProc.running = true
  }

  // Agent states that want a look, most urgent first. Anything else not
  // idle counts as busy.
  function agentRank(status) {
    var s = String(status || "")
    if (!s || s === "idle" || s === "unknown") return 9
    if (/wait|block|input|permission|attention|ask/.test(s)) return 0
    if (s === "done") return 1
    return 2
  }

  function load(raw) {
    var out = []
    var machines = []
    var lines = String(raw || "").split("\n")
    // Panes first: they carry each agent's status, task title and folder.
    var panesByWs = ({})
    for (var p = 0; p < lines.length; p++) {
      var pf = lines[p].split("\t")
      if (pf[0] !== "PANES" || pf.length < 3) continue
      var panes = []
      try { panes = JSON.parse(pf[2]).result.panes || [] } catch (e) { panes = [] }
      for (var q = 0; q < panes.length; q++) {
        var key = pf[1] + "/" + panes[q].workspace_id
        if (!panesByWs[key]) panesByWs[key] = []
        panesByWs[key].push(panes[q])
      }
    }
    for (var i = 0; i < lines.length; i++) {
      var f = lines[i].split("\t")
      if (f[0] === "MACHINE" && f.length >= 3) {
        machines.push({ label: f[1], host: f[2] })
        out.push({
          key: "herdr:" + f[1], kind: "machine", label: "herdr on " + f[1],
          detail: "Attach over SSH (" + f[2] + ")", keywords: "herdr remote ssh session " + f[1] + " " + f[2],
          icon: "\uf233", tag: f[1], machine: f[1], host: f[2]
        })
      } else if (f[0] === "WS" && f.length >= 4) {
        var list = []
        try { list = JSON.parse(f[3]).result.workspaces || [] } catch (e) { list = [] }
        for (var j = 0; j < list.length; j++) {
          var w = list[j]
          var name = w.label === "~" ? "~ (home)" : String(w.label || w.workspace_id)
          var wsPanes = panesByWs[f[1] + "/" + w.workspace_id] || []
          // The pane whose agent most wants attention speaks for the workspace.
          var lead = null
          for (var k = 0; k < wsPanes.length; k++)
            if (wsPanes[k].agent && (!lead || provider.agentRank(wsPanes[k].agent_status) < provider.agentRank(lead.agent_status))) lead = wsPanes[k]
          var rank = lead ? provider.agentRank(lead.agent_status) : 9
          var task = lead ? String(lead.terminal_title_stripped || "").replace(/^[^A-Za-z0-9]+/, "") : ""
          var agentText = lead ? lead.agent + " " + lead.agent_status + (task ? ": " + task : "") + "  ·  " : ""
          out.push({
            key: "herdr:" + f[1] + ":" + w.label, kind: "workspace", label: name, rawLabel: w.label,
            detail: agentText + "herdr " + w.number + " on " + f[1] + (w.focused ? "  ·  focused" : ""),
            keywords: "herdr workspace session " + f[1] + (lead ? " agent " + lead.agent + " " + lead.agent_status + " " + task : ""),
            icon: rank === 0 ? "\uf128" : (rank === 1 ? "\uf00c" : (rank === 2 ? "\uf110" : "\uf233")),
            tag: lead && rank < 9 ? lead.agent_status : f[1],
            machine: f[1], host: f[2], workspaceId: w.workspace_id, hasAgent: !!lead, agentRank: rank,
            cwds: wsPanes.map(function(x) { return String(x.foreground_cwd || x.cwd || "") })
          })
        }
      } else if (f[0] === "LOCAL" && f.length >= 3) {
        out.push({
          key: "herdr-local:" + f[1], kind: "local", label: "herdr · " + f[1],
          detail: "Local herdr session  ·  " + f[2], keywords: "herdr session local terminal",
          icon: "\uf120", tag: "herdr", session: f[1]
        })
      } else if (f[0] === "TMUX" && f.length >= 3) {
        out.push({
          key: "tmux:" + f[1], kind: "tmux", label: "tmux · " + f[1],
          detail: f[2] + " windows" + (f[3] === "1" ? "  ·  attached" : ""), keywords: "tmux session terminal",
          icon: "\uf120", tag: "tmux", session: f[1]
        })
      }
    }
    provider.sessionRows = out
    provider.machines = machines
    if (Date.now() - provider.remoteScannedAt > 300000) provider.refreshRemoteProjects()
    provider.palette.update()
  }

  // Shell globs, "~" allowed; each must name folders.
  function globList(roots) {
    return roots.map(function(r) { return String(r).replace(/^~(?=\/|$)/, "$HOME").replace(/\/+$/, "") + "/" }).join(" ")
  }

  // Project folders on each machine, listed over SSH (key auth only, so it
  // never prompts). The script travels base64-encoded to dodge quoting.
  function refreshRemoteProjects() {
    if (remoteProc.running || provider.machines.length === 0) return
    provider.remoteScannedAt = Date.now()
    var conf = provider.settings.projectRoots || provider.palette.config.machineProjectRoots || {}
    var parts = provider.machines.map(function(m) {
      var roots = Array.isArray(conf[m.label]) ? conf[m.label] : provider.defaultMachineRoots
      var script = "shopt -s nullglob; for d in " + provider.globList(roots) + "; do printf '%s\\n' \"$d\"; done"
      return "timeout 8 ssh -o BatchMode=yes -o ConnectTimeout=3 " + provider.palette.shellQuote(m.host) + " " +
        provider.palette.shellQuote("echo " + Qt.btoa(script) + " | base64 -d | bash") + " 2>/dev/null | sed " +
        provider.palette.shellQuote("s|^|" + m.label + "\t" + m.host + "\t|")
    })
    remoteProc.command = ["bash", "-c", parts.join("; ")]
    remoteProc.running = true
  }

  function loadRemoteProjects(raw) {
    var out = []
    String(raw || "").split("\n").forEach(function(line) {
      var f = line.split("\t")
      if (f.length < 3 || !f[2]) return
      var path = f[2].replace(/\/+$/, "")
      var name = path.substring(path.lastIndexOf("/") + 1)
      if (!name || name.charAt(0) === ".") return
      out.push({
        key: "rproj:" + f[0] + ":" + path, kind: "project", label: name,
        detail: path + "  ·  " + f[0], keywords: path + " project repo " + f[0],
        icon: "\uf233", tag: f[0], machine: f[0], host: f[1], path: path,
        // Below a workspace of the same name.
        boost: -15
      })
    })
    provider.remoteProjectRows = out
    provider.palette.update()
  }

  // The open workspace for a remote folder: a pane working inside it, or a
  // workspace named after it.
  function workspaceForPath(machine, path) {
    var name = path.substring(path.lastIndexOf("/") + 1)
    var byName = null
    for (var i = 0; i < provider.sessionRows.length; i++) {
      var r = provider.sessionRows[i]
      if (r.kind !== "workspace" || r.machine !== machine) continue
      for (var j = 0; j < r.cwds.length; j++)
        if (r.cwds[j] === path || r.cwds[j].indexOf(path + "/") === 0) return r
      if (!byName && r.rawLabel === name) byName = r
    }
    return byName
  }

  // herdr workspaces with an agent, most urgent first.
  function agentRows(attentionOnly) {
    return provider.sessionRows.filter(function(r) {
      return r.hasAgent && (!attentionOnly || r.agentRank <= 1)
    }).sort(function(a, b) { return a.agentRank - b.agentRank })
  }

  function opened() { refresh() }

  function home() {
    return [{ section: "Agents", order: 0, rows: provider.agentRows(true) }]
  }

  function query(q, ctx) {
    if (ctx.mode === "all" && /^(agents?|claude)$/i.test(q)) return { rows: provider.agentRows(false), exclusive: true }
    return null
  }

  function attach(row) {
    // Focus the workspace on the server first, so the terminal that attaches
    // (or is already attached) shows it.
    if (row.workspaceId) provider.palette.runArgv(["herdr", "--machine", row.machine, "workspace", "focus", row.workspaceId])
    provider.palette.terminalFor("org.omarchy.herdr-" + row.machine, ["herdr", "--remote", row.host])
  }

  function actions(row) {
    var pal = provider.palette
    if (row.kind === "project") {
      var openIn = function(create) {
        return function() {
          var ws = create ? null : provider.workspaceForPath(row.machine, row.path)
          if (ws) provider.attach(ws)
          else {
            // Create (and focus) the workspace first, then attach.
            pal.runArgv(["bash", "-c",
              "herdr --machine \"$1\" workspace create --cwd \"$2\" --label \"$3\" --focus >/dev/null; " +
              "cls=\"$4\"; addr=$(hyprctl clients -j | jq -r --arg c \"$cls\" '[.[] | select(.class == $c)][0].address // empty'); " +
              "if [ -n \"$addr\" ]; then hyprctl dispatch \"hl.dsp.focus({ window = 'address:$addr' })\"; " +
              "else exec setsid uwsm-app -- xdg-terminal-exec --app-id=\"$cls\" -e herdr --remote \"$5\"; fi",
              "bash", row.machine, row.path, row.label, "org.omarchy.herdr-" + row.machine, row.host])
          }
          provider.refresh()
        }
      }
      var existing = provider.workspaceForPath(row.machine, row.path)
      return [
        { label: existing ? "Open herdr workspace “" + existing.label + "”" : "New herdr workspace on " + row.machine, icon: "\uf233", run: openIn(false) },
        { label: "New herdr workspace here", icon: "\uf067", run: openIn(true) },
        { label: "SSH shell here", icon: "\uf120", run: function() {
          pal.terminal("ssh -t " + pal.shellQuote(row.host) + " " + pal.shellQuote("cd " + pal.shellQuote(row.path) + " && exec $SHELL -l"))
        } },
        { label: "Copy path", icon: "\uf0c5", run: function() { pal.copy(row.path) } }
      ]
    }
    if (row.kind === "workspace" || row.kind === "machine") return [
      { label: row.kind === "workspace" ? "Open in herdr on " + row.machine : "Attach", icon: "\uf233", run: function() { provider.attach(row) } },
      { label: "SSH shell on " + row.host, icon: "\uf120", run: function() { pal.terminal("ssh " + pal.shellQuote(row.host)) } },
      { label: "Copy attach command", icon: "\uf0c5", run: function() { pal.copy("herdr --remote " + row.host) } }
    ]
    if (row.kind === "local") return [
      { label: "Attach", icon: "\uf120", run: function() {
        pal.terminalFor("org.omarchy.herdr-local-" + row.session, row.session === "default" ? ["herdr"] : ["herdr", "--session", row.session])
      } }
    ]
    return [{ label: "Attach", icon: "\uf120", run: function() { pal.terminalFor("org.omarchy.tmux-" + row.session, ["tmux", "attach", "-t", row.session]) } }]
  }

  Component.onCompleted: refresh()

  Process {
    id: sessionsProc
    command: ["bash", "-c",
      "herdr session list 2>/dev/null | tail -n +2 | awk '{ printf \"LOCAL\\t%s\\t%s\\n\", $1, $2 }'; " +
      "herdr machine list 2>/dev/null | while IFS=$'\\t' read -r id label host session state; do " +
      "  [ \"$state\" = enabled ] || continue; " +
      "  printf 'MACHINE\\t%s\\t%s\\n' \"$label\" \"$host\"; " +
      "  printf 'WS\\t%s\\t%s\\t%s\\n' \"$label\" \"$host\" \"$(timeout 3 herdr --machine \"$label\" workspace list 2>/dev/null | tr -d '\\n')\"; " +
      "  printf 'PANES\\t%s\\t%s\\n' \"$label\" \"$(timeout 3 herdr --machine \"$label\" pane list 2>/dev/null | tr -d '\\n')\"; " +
      "done; " +
      "tmux ls -F '#{session_name}\t#{session_windows}\t#{session_attached}' 2>/dev/null | sed 's/^/TMUX\t/'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }

  Process {
    id: remoteProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.loadRemoteProjects(text)
    }
  }
}
