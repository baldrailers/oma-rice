// herdr agents, as the palette's herdr provider reads them: every enabled
// herdr machine (`herdr machine list`, e.g. the NUC) and the local herdr
// session if one is running, each workspace's panes and their agents. A
// workspace is as urgent as its most urgent agent: waiting (needs input),
// done, working, idle. open() focuses the workspace on its machine and
// focuses or opens a terminal attached to it, like the palette does.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  // [{ machine, host, workspaceId, label, agent, status, rank, cwd }], most urgent first
  property var agents: []
  property bool noHerdr: false
  property bool loaded: false

  // 0 waiting, 1 done, 2 working, 9 idle
  function rank(status) {
    var s = String(status || "")
    if (!s || s === "idle" || s === "unknown") return 9
    if (/wait|block|input|permission|attention|ask/.test(s)) return 0
    if (s === "done") return 1
    return 2
  }

  function load(raw) {
    var lines = String(raw || "").split("\n")
    if (lines.indexOf("NOHERDR") >= 0) { noHerdr = true; agents = []; loaded = true; return }
    noHerdr = false
    var panes = ({}), out = []
    lines.forEach(function (line) {
      var f = line.split("\t")
      if (f[0] !== "PANES" || f.length < 3) return
      var list = []
      try { list = JSON.parse(f[2]).result.panes || [] } catch (e) {}
      list.slice(0, 200).forEach(function (p) {
        var key = f[1] + "/" + p.workspace_id
        ;(panes[key] = panes[key] || []).push(p)
      })
    })
    lines.forEach(function (line) {
      var f = line.split("\t")
      if (f[0] !== "WS" || f.length < 4) return
      var list = []
      try { list = JSON.parse(f[3]).result.workspaces || [] } catch (e) {}
      list.slice(0, 100).forEach(function (w) {
        var lead = null
        ;(panes[f[1] + "/" + w.workspace_id] || []).forEach(function (p) {
          if (p.agent && (!lead || rank(p.agent_status) < rank(lead.agent_status))) lead = p
        })
        if (!lead) return
        out.push({
          machine: f[1], host: f[2], workspaceId: String(w.workspace_id),
          label: String(w.label === "~" ? "~" : (w.label || w.workspace_id)).slice(0, 40),
          agent: String(lead.agent).slice(0, 20), status: String(lead.agent_status || "idle").slice(0, 20),
          rank: rank(lead.agent_status), cwd: String(lead.cwd || "")
        })
      })
    })
    out.sort(function (a, b) { return a.rank - b.rank || a.label.localeCompare(b.label) })
    agents = out
    loaded = true
  }

  Process {
    id: scan
    command: ["bash", "-c",
      "command -v herdr >/dev/null || { echo NOHERDR; exit 0; }; " +
      "emit() { label=$1; host=$2; shift 2; " +
      "  printf 'WS\\t%s\\t%s\\t%s\\n' \"$label\" \"$host\" \"$(timeout 4 herdr \"$@\" workspace list 2>/dev/null | tr -d '\\n')\"; " +
      "  printf 'PANES\\t%s\\t%s\\n' \"$label\" \"$(timeout 4 herdr \"$@\" pane list 2>/dev/null | tr -d '\\n')\"; }; " +
      "herdr machine list 2>/dev/null | while IFS=$'\\t' read -r id label host session state; do " +
      "  [ \"$state\" = enabled ] && emit \"$label\" \"$host\" --machine \"$label\"; done; " +
      "herdr session list 2>/dev/null | awk 'NR > 1 && $1 == \"default\" && $2 == \"running\" { found = 1 } END { exit !found }' && emit local ''"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: src.load(text)
    }
  }

  Timer {
    interval: Math.max(10, Number(src.settings.interval) || 20) * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!scan.running) scan.running = true
  }

  // Focus the workspace on its machine, then focus the terminal attached to
  // that machine, or open one.
  function open(row) {
    if (!row) return
    var remote = row.host !== ""
    var focus = remote ? ["herdr", "--machine", row.machine, "workspace", "focus", row.workspaceId] : ["herdr", "workspace", "focus", row.workspaceId]
    var attach = remote ? ["herdr", "--remote", row.host] : ["herdr"]
    Quickshell.execDetached(["bash", "-c",
      "cls=$1; n=$2; shift 2; \"${@:1:$n}\" >/dev/null 2>&1; shift \"$n\"; " +
      "addr=$(hyprctl clients -j | jq -r --arg c \"$cls\" '[.[] | select(.class == $c)][0].address // empty'); " +
      "if [ -n \"$addr\" ]; then hyprctl dispatch \"hl.dsp.focus({ window = 'address:$addr' })\"; " +
      "else exec setsid uwsm-app -- xdg-terminal-exec --app-id=\"$cls\" -e \"$@\"; fi",
      "bash", "org.omarchy.herdr-" + (remote ? row.machine : "local-default"), String(focus.length)].concat(focus).concat(attach))
    scan.running = true
  }
}
