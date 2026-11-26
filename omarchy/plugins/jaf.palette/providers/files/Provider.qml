import Quickshell
import Quickshell.Io
import QtQuick

// Files. "/name" searches $HOME with fd (skipping hidden and git-ignored
// files); "/" followed by a path (/~/Downloads/, //etc/) browses a folder,
// the rest of the path filtering it: Tab steps into a folder, ← goes up.
// Recently opened files also turn up in plain searches. → has rename, move,
// copy, trash and new folder / file.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  // Recent files (GTK's recently-used list), searched everywhere.
  property var rows: []
  property var found: []
  property string foundQuery: ""
  property double foundAt: 0

  // ---- Paths

  // A browse query's folder and filter, or null for a name search.
  function browseTarget(raw) {
    var rest = String(raw || "").replace(/^\s+/, "")
    if (rest.charAt(0) !== "~" && rest.indexOf("/") < 0) return null
    var full = rest === "~" ? provider.palette.home + "/" : rest
    if (full.charAt(0) === "~") full = provider.palette.home + full.substring(1)
    else if (full.charAt(0) !== "/") full = provider.palette.home + "/" + full
    var cut = full.lastIndexOf("/")
    return { dir: full.substring(0, cut) || "/", filter: full.substring(cut + 1) }
  }

  // The query that browses a folder, shown with ~ for home.
  function browseQuery(path) {
    var shown = provider.palette.tildePath(path)
    return "/" + shown + (shown === "/" ? "" : "/")
  }

  function fileRow(path, isDir) {
    var clean = String(path).replace(/\/+$/, "")
    var slash = clean.lastIndexOf("/")
    return {
      key: "file:" + clean,
      label: clean.substring(slash + 1) || clean,
      detail: provider.palette.tildePath(clean.substring(0, slash) || "/"),
      keywords: provider.palette.tildePath(clean),
      icon: isDir ? "" : "",
      tag: isDir ? "Folder" : "File",
      path: clean,
      isDir: isDir,
      preview: !isDir && /\.(png|jpe?g|webp|gif|bmp)$/i.test(clean) ? clean : "",
      previewKind: "file"
    }
  }

  // ---- Results

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    var target = provider.browseTarget(ctx.raw)
    if (target) return provider.browse(target)
    if (!q) return provider.rows
    if (q !== provider.foundQuery) { searchDelay.q = q; searchDelay.restart(); return [] }
    // Results a few seconds old are shown while fd runs again for new files.
    if (Date.now() - provider.foundAt > 3000 && !fdProc.running && !searchDelay.running) { searchDelay.q = q; searchDelay.start() }
    // fd only filtered on the longest term; every term must be in the path.
    var terms = q.toLowerCase().split(/\s+/).filter(function(t) { return t })
    var hits = provider.found.filter(function(r) {
      var path = r.path.toLowerCase()
      for (var t = 0; t < terms.length; t++) if (path.indexOf(terms[t]) < 0) return false
      return true
    })
    // Good name matches first; files that only match mid-word or in a parent
    // folder follow in fd's order.
    var ranked = provider.palette.rank(hits, q)
    return ranked.concat(hits.filter(function(r) { return ranked.indexOf(r) < 0 })).slice(0, 60)
  }

  function opened() { provider.foundAt = 0 }

  function browse(target) {
    var pal = provider.palette
    var listing = pal.folder(target.dir)
    if (!listing) return []
    provider.browseError = listing.error
    var filter = target.filter.toLowerCase()
    // Dotfiles only once the filter starts with a dot, as in a shell.
    var out = listing.entries.filter(function(e) { return filter.charAt(0) === "." || e.name.charAt(0) !== "." }).map(function(e) {
      var row = provider.fileRow(pal.joinPath(target.dir, e.name), e.isDir)
      row.detail = e.isDir ? "Folder" : ""
      return row
    })
    if (filter) {
      // Names that start with the filter, in listing order (folders first, newest first),
      // then looser matches by score.
      var starts = out.filter(function(r) { return r.label.toLowerCase().indexOf(filter) === 0 })
      var loose = pal.rank(out.filter(function(r) { return starts.indexOf(r) < 0 }), target.filter)
      out = starts.concat(loose)
    } else if (target.dir !== "/") {
      out.unshift({
        key: "", label: "..", detail: "Up to " + pal.tildePath(pal.parentOf(target.dir)), keywords: "",
        icon: "", tag: "", path: pal.parentOf(target.dir), isDir: true, isParent: true,
        previewKind: "file", skipSelect: true
      })
    }
    return out.slice(0, 300)
  }
  property string browseError: ""

  function emptyText(q, raw) {
    var target = provider.browseTarget(raw)
    if (target) return provider.browseError || (target.filter ? "Nothing here matches “" + target.filter + "”" : "Empty folder")
    return q ? (q === provider.foundQuery ? "No files match" : "Searching…") : "Type part of a file name"
  }

  function hint(q, raw) {
    return provider.browseTarget(raw) ? "Tab into folder   ← up   Enter open   → actions   . shows hidden"
                                      : "Tab browses a folder   Enter open   → actions   /~/ browses home"
  }

  // Tab: into a folder, or a file's full path.
  function complete(row) {
    if (!row.path) return null
    return row.isDir ? provider.browseQuery(row.path) : "/" + provider.palette.tildePath(row.path)
  }

  // ←: up a folder, when the query ends at one.
  function back(raw) {
    var target = provider.browseTarget(raw)
    if (!target || target.filter) return null
    return provider.browseQuery(provider.palette.parentOf(target.dir))
  }

  // ---- fd search

  function search(q) {
    var terms = q.toLowerCase().split(/\s+/).filter(function(t) { return t })
    if (!terms.length) return
    // A run in flight is stopped first; the new search starts once it exits.
    if (fdProc.running) { fdProc.pending = q; fdProc.running = false; return }
    var longest = terms.slice().sort(function(a, b) { return b.length - a.length })[0]
    fdProc.query = q
    fdProc.command = ["fd", "--ignore-case", "--fixed-strings", "--absolute-path", "--max-results", "300",
                      "--type", "f", "--type", "d", longest, provider.palette.home]
    fdProc.running = true
  }

  function loadFound(raw, q) {
    provider.found = String(raw || "").split("\n").filter(function(l) { return l }).map(function(l) {
      return provider.fileRow(l, l.charAt(l.length - 1) === "/")
    })
    provider.foundQuery = q
    provider.foundAt = Date.now()
    provider.palette.update()
  }

  // Files recently opened in GTK apps.
  function loadRecent(raw) {
    var out = []
    var seen = ({})
    var re = /<bookmark\s+href="file:\/\/([^"]+)"[^>]*modified="([^"]*)"/g
    var list = []
    var m
    while ((m = re.exec(String(raw || ""))) !== null) list.push({ path: decodeURIComponent(m[1]), modified: m[2] })
    list.sort(function(a, b) { return a.modified < b.modified ? 1 : -1 })
    for (var i = 0; i < list.length && out.length < 40; i++) {
      if (seen[list[i].path]) continue
      seen[list[i].path] = true
      var row = provider.fileRow(list[i].path, false)
      row.section = "Recent files"
      out.push(row)
    }
    provider.rows = out
  }

  // ---- Actions

  function actions(row) {
    var pal = provider.palette
    // "Here" is the folder being browsed, else the row's own folder.
    var browsing = pal.routeId === provider.manifest.id ? provider.browseTarget(pal.routeRaw) : null
    var here = browsing ? browsing.dir : (row.isParent ? row.path : pal.parentOf(row.path))
    if (row.isParent) return [{ label: "Up to " + pal.tildePath(row.path), icon: "", keep: true, run: function() {
      pal.setQuery(provider.browseQuery(row.path))
    } }].concat(provider.newHere(here))
    var dirOf = row.isDir ? row.path : pal.parentOf(row.path)
    var acts = [{ label: "Open", icon: "", run: function() { pal.open(row.path) } }]
    if (!row.isDir) {
      acts.push({ label: "Open in editor", icon: "", run: function() { pal.edit(row.path) } })
      acts.push({ label: "Open containing folder", icon: "", run: function() { pal.runArgv(["xdg-open", dirOf]) } })
    }
    acts.push({ label: "Copy path", icon: "", run: function() { pal.copy(row.path) } })
    acts.push({ label: "Terminal here", icon: "", run: function() { pal.terminal("", dirOf) } })
    return acts.concat(provider.fileOps(row, here), provider.newHere(here))
  }

  function fileOps(row, here) {
    var pal = provider.palette
    var name = row.label
    return [
      { label: "Rename…", icon: "", keep: true, run: function() {
        pal.input("Rename to", name, { hint: "A new name for " + name }, function(text) {
          var t = text.trim()
          if (!t || t === name) return
          if (t.indexOf("/") >= 0) { pal.notify("A name can't contain /"); return }
          provider.fileOp("rename", row.path, pal.joinPath(pal.parentOf(row.path), t))
        })
      } },
      { label: "Move to…", icon: "", keep: true, run: function() {
        pal.input("Move to", pal.tildePath(here) + "/", { path: true }, function(text) {
          if (text.trim()) provider.fileOp("move", row.path, pal.expandPath(text, here))
        })
      } },
      { label: "Copy to…", icon: "", keep: true, run: function() {
        pal.input("Copy to", pal.tildePath(here) + "/", { path: true }, function(text) {
          if (text.trim()) provider.fileOp("copy", row.path, pal.expandPath(text, here))
        })
      } },
      { label: "Move to trash", icon: "", keep: true, run: function() {
        pal.confirm("Move " + name + " to trash?", function() { provider.fileOp("trash", row.path) })
      } }
    ]
  }

  function newHere(here) {
    var pal = provider.palette
    return [
      { label: "New folder here…", icon: "", keep: true, run: function() {
        pal.input("New folder in " + pal.tildePath(here), "", { hint: "Name of the new folder" }, function(text) {
          if (text.trim()) provider.fileOp("mkdir", pal.expandPath(text, here))
        })
      } },
      { label: "New file here…", icon: "", keep: true, run: function() {
        pal.input("New file in " + pal.tildePath(here), "", { hint: "Name of the new file" }, function(text) {
          if (text.trim()) provider.fileOp("touch", pal.expandPath(text, here))
        })
      } }
    ]
  }

  // Runs in the background; nothing is ever overwritten. The listing
  // refreshes after.
  function fileOp(mode, src, dst) {
    opProc.dirs = [provider.palette.parentOf(src), dst ? provider.palette.parentOf(dst) : "", dst || ""]
    opProc.command = ["bash", "-c",
      "mode=$1; src=$2; dst=$3; short() { printf '%s' \"${1/#$HOME/\\~}\"; }; " +
      "case $mode in " +
      "  move|copy) [ -d \"$dst\" ] && dst=\"${dst%/}/${src##*/}\";; esac; " +
      "case $mode in " +
      "  trash) gio trash -- \"$src\" 2>/dev/null || omarchy-notification-send \"Couldn't move to trash\" \"$(short \"$src\")\"; exit 0;; " +
      "  mkdir|touch) [ -e \"$src\" ] && { omarchy-notification-send \"Already exists\" \"$(short \"$src\")\"; exit 0; }; " +
      "    if [ $mode = mkdir ]; then mkdir -p -- \"$src\"; else mkdir -p -- \"${src%/*}\" && : > \"$src\"; fi; exit 0;; esac; " +
      "[ -e \"$dst\" ] && { omarchy-notification-send \"Not done: already exists\" \"$(short \"$dst\")\"; exit 0; }; " +
      "mkdir -p -- \"${dst%/*}\" || exit 0; " +
      "if [ $mode = copy ]; then cp -r -- \"$src\" \"$dst\"; else mv -- \"$src\" \"$dst\"; fi " +
      "  || omarchy-notification-send \"Couldn't $mode\" \"$(short \"$src\")\"",
      "bash", mode, src, dst || ""]
    opProc.running = true
  }

  Process {
    id: opProc
    property var dirs: []
    onExited: {
      // Re-list the folders involved; the open listing redraws.
      opProc.dirs.forEach(function(d) { if (d) provider.palette.listFolder(d, function() { provider.palette.update() }, true) })
      if (provider.foundQuery) provider.search(provider.foundQuery)
    }
  }

  Timer {
    id: searchDelay
    property string q: ""
    interval: 120
    onTriggered: provider.search(searchDelay.q)
  }

  Process {
    id: fdProc
    property string query: ""
    property string pending: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.loadFound(text, fdProc.query)
    }
    onExited: {
      if (!fdProc.pending) return
      var next = fdProc.pending
      fdProc.pending = ""
      Qt.callLater(function() { provider.search(next) })
    }
  }

  FileView {
    path: provider.palette.home + "/.local/share/recently-used.xbel"
    watchChanges: true
    printErrors: false
    onLoaded: provider.loadRecent(text())
    onFileChanged: reload()
  }
}
