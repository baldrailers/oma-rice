import Quickshell
import Quickshell.Io
import QtQuick

// Local projects: git repos under $HOME (not inside hidden folders) and the
// folders matching "projectRoots" (shell globs, default ~/Work/*). Enter
// opens a terminal there; the preview lists the folder.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  property real scannedAt: 0

  function globList(roots) {
    return roots.map(function(r) { return String(r).replace(/^~(?=\/|$)/, "$HOME").replace(/\/+$/, "") + "/" }).join(" ")
  }

  function refresh() {
    if (scanProc.running) return
    provider.scannedAt = Date.now()
    var roots = provider.settings.roots || provider.palette.config.projectRoots
    if (!Array.isArray(roots)) roots = ["~/Work/*"]
    scanProc.command = ["bash", "-c",
      "fd --hidden --no-ignore --type d --max-depth 4 --prune --glob .git \"$HOME\" " +
      "--exclude .cache --exclude .local --exclude node_modules --exclude .npm --exclude .cargo --exclude .rustup 2>/dev/null; " +
      "shopt -s nullglob; for d in " + provider.globList(roots) + "; do printf '%s\\n' \"$d\"; done"]
    scanProc.running = true
  }

  function load(raw) {
    var home = provider.palette.home
    var seen = ({})
    var found = []
    String(raw || "").split("\n").forEach(function(line) {
      line = line.trim()
      if (!line) return
      var isGit = /\/\.git\/?$/.test(line)
      var path = line.replace(/\/\.git\/?$/, "").replace(/\/+$/, "")
      // Skip repos inside hidden folders (tmux plugins, tool caches).
      if (path.substring(home.length).indexOf("/.") >= 0) return
      if (seen[path] !== undefined) { if (isGit) found[seen[path]].isGit = true; return }
      seen[path] = found.length
      found.push({ path: path, isGit: isGit })
    })
    provider.rows = found.map(function(r) {
      return {
        key: "proj:" + r.path, label: r.path.substring(r.path.lastIndexOf("/") + 1),
        detail: provider.palette.tildePath(r.path) + (r.isGit ? "  ·  git" : ""),
        keywords: provider.palette.tildePath(r.path) + " project repo",
        icon: r.isGit ? "\uf1d3" : "\uf07b", tag: "Project", path: r.path, previewKind: "file"
      }
    })
    provider.palette.update()
  }

  function opened() { if (Date.now() - provider.scannedAt > 60000) refresh() }
  onSettingsChanged: if (provider.palette) refresh()

  function actions(row) {
    var pal = provider.palette
    return [
      { label: "Terminal here", icon: "\uf120", run: function() { pal.terminal("", row.path) } },
      { label: "Open in editor", icon: "\uf044", run: function() { pal.edit(row.path) } },
      { label: "Open in file manager", icon: "\uf07c", run: function() { pal.runArgv(["xdg-open", row.path]) } },
      { label: "Copy path", icon: "\uf0c5", run: function() { pal.copy(row.path) } }
    ]
  }

  Component.onCompleted: refresh()

  Process {
    id: scanProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
