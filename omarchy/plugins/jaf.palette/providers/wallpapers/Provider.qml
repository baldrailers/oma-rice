import Quickshell
import Quickshell.Io
import QtQuick

// Theme wallpapers. "wallpaper" (or "bg") lists the current theme's: its own
// and the ones you added in ~/.config/omarchy/backgrounds/<theme>/, then the
// ones in your global folders (shown for every theme, searched 4 folders
// deep), with a preview; Enter sets one. The global folders are
// providers.wallpapers "folders" in jaf-palette.json, ["~/Walls"] when unset.
// Image files anywhere else in the palette (the file browser, recent files)
// get "Set as wallpaper" and "Add to … wallpapers" in their actions, through
// extraActions().
//
// Adding copies the image into the theme's user folder, which Omarchy reads
// alongside the theme's own and updates never touch. Setting a file in place
// only links to it, so it breaks if the file later moves.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property string theme: ""          // current theme slug
  property string current: ""        // current wallpaper's real path
  property var walls: []

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (provider.palette.home + "/.local/state")) + "/omarchy/current"
  readonly property string userRoot: provider.palette.home + "/.config/omarchy/backgrounds"
  readonly property var folders: {
    var f = provider.settings && provider.settings.folders
    if (typeof f === "string") f = [f]
    if (!Array.isArray(f)) f = ["~/Walls"]
    return f.map(function(d) { return String(d).replace(/^~(?=\/|$)/, provider.palette.home).replace(/\/+$/, "") })
  }

  function isImage(path) { return /\.(png|jpe?g|webp|gif|bmp)$/i.test(String(path || "")) }

  // A theme's display name, from the themes provider when it's loaded.
  function themeTitle(slug) {
    var themes = provider.palette.provider("themes")
    var row = themes ? themes.rows.filter(function(r) { return r.slug === slug })[0] : null
    return row ? row.label : slug.replace(/(^|-)([a-z])/g, function(m, a, b) { return a + b.toUpperCase() }).replace(/-/g, " ")
  }

  function refresh() {
    if (!listProc.running) listProc.running = true
  }

  function load(raw) {
    var lines = String(raw || "").split("\n")
    provider.current = (lines.shift() || "").replace(/^CURRENT\t/, "")
    provider.walls = lines.filter(function(l) { return l }).map(function(l) {
      var f = l.split("\t")
      var path = f[1]
      var mine = f[0] === "user"
      var global = f[0] === "global"
      var row = {
        key: "wp:" + path, label: path.substring(path.lastIndexOf("/") + 1),
        detail: mine ? "Added by you  ·  " + provider.palette.tildePath(path.substring(0, path.lastIndexOf("/"))) : "Comes with the theme",
        keywords: mine ? "mine added user" : "theme", icon: "",
        tag: path === provider.current ? "Current" : "", path: path, mine: mine,
        previewKind: "image", preview: path, global: global
      }
      if (global) {
        var folder = provider.palette.tildePath(path.substring(0, path.lastIndexOf("/")))
        row.detail = "Global  ·  " + folder
        row.keywords = "global walls folder " + folder
      }
      return row
    })
    provider.palette.update()
  }

  function entered() { refresh() }

  // With no query the current wallpaper leads, so opening the list doesn't
  // change the desktop until you move.
  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    if (q) return provider.palette.rank(provider.walls, q).concat([provider.browseRow(q)])
    return provider.walls.filter(function(w) { return w.path === provider.current })
      .concat(provider.walls.filter(function(w) { return w.path !== provider.current }))
      .concat([provider.browseRow("")])
  }

  // Last row: on to the wallhaven provider ("wh"), with the search carried over.
  function browseRow(q) {
    return {
      key: "", label: q ? "Search wallhaven.cc for “" + q + "”" : "Browse wallhaven.cc…",
      detail: "Online wallpapers, with the same live preview", keywords: "", icon: "",
      tag: "Online", browse: true, browseQuery: q
    }
  }

  function emptyText() { return "No wallpapers for " + provider.themeTitle(provider.theme) }

  function setWallpaper(path) {
    provider.committed = true
    provider.previewing = ""
    provider.palette.runArgv(["omarchy", "theme", "bg", "set", path])
  }

  // Spanned wallpapers (bin/jaf-wallspan): open the framing editor on PATH.
  // Across two or more monitors it lines the image up over the bezels; on
  // one it picks the crop and zoom for that screen. Its Enter saves the framing and sets the
  // image; Esc leaves the wallpaper as it was. Not committed here, so the
  // palette's preview still falls back to the saved wallpaper underneath.
  // The short wait lets the palette give up the keyboard first.
  readonly property bool spanning: Quickshell.screens.length >= 2
  readonly property string frameLabel: spanning ? "Set & frame across monitors…" : "Set & frame (crop and zoom)…"
  function frame(path) {
    provider.palette.runArgv(["bash", "-c", "sleep 0.25; exec jaf-wallspan frame \"$1\"", "bash", path])
  }

  // Live preview: the desktop shows the wallpaper under the cursor (through
  // the shell's background service, so the saved choice is untouched). Enter
  // keeps it; leaving the list or closing the palette puts the saved one back.
  property string previewing: ""     // path shown on the desktop, "" = the saved one
  property string pendingPreview: ""
  property bool committed: false

  function selectionChanged(row) {
    var path = row && row.provider === provider.manifest.id && row.path ? row.path : ""
    if (path === provider.current) path = ""
    if (path === provider.pendingPreview && previewTimer.running) return
    provider.pendingPreview = path
    previewTimer.restart()
  }

  // setInstant skips Omarchy's 840ms reveal, which made each step lag; Enter
  // then sets the same path, which the service treats as a no-op. Closing
  // without Enter fades back to the saved wallpaper (refresh reads the link).
  function showPreview(path, closing) {
    if (provider.committed || path === provider.previewing) return
    provider.previewing = path
    var shown = path || provider.current
    if (closing || !shown) provider.palette.runArgv(["omarchy-shell", "-q", "background", "refresh"])
    else provider.palette.runArgv(["omarchy-shell", "-q", "background", "setInstant", shown])
  }

  function opened() { provider.committed = false; refresh() }

  // The palette closes before Enter's action runs, so wait for it: a
  // wallpaper set by Enter must not flash the old one back first.
  function closed() {
    previewTimer.stop()
    provider.pendingPreview = ""
    Qt.callLater(function() {
      if (!provider.committed) provider.showPreview("", true)
      provider.previewing = ""
    })
  }

  // Waits out held-down arrows so the desktop doesn't decode every row passed.
  Timer { id: previewTimer; interval: 60; onTriggered: provider.showPreview(provider.pendingPreview) }

  // Copies an image into a theme's user folder (never overwriting: a
  // different file with the same name gets a number), then sets it when the
  // theme is the current one.
  function addTo(path, slug, andSet) {
    provider.copyTo(path, provider.userRoot + "/" + slug, "Added to " + provider.themeTitle(slug) + " wallpapers", andSet)
  }

  // Copies an image into any folder (a global one, say), the same way.
  // andSet: true sets the copy; "frame" opens the span framing editor on it.
  function copyTo(path, dir, message, andSet) {
    addProc.command = ["bash", "-c",
      "src=$1; dir=$2; set=$3; mkdir -p \"$dir\" || exit 1; name=${src##*/}; dst=\"$dir/$name\"; " +
      "if [ -e \"$dst\" ] && ! cmp -s \"$src\" \"$dst\"; then base=${name%.*}; ext=${name##*.}; n=2; " +
      "  while [ -e \"$dir/$base-$n.$ext\" ]; do n=$((n+1)); done; dst=\"$dir/$base-$n.$ext\"; fi; " +
      "[ -e \"$dst\" ] || cp -- \"$src\" \"$dst\" || { omarchy-notification-send \"Couldn't copy the image\"; exit 1; }; " +
      "[ \"$set\" = yes ] && omarchy theme bg set \"$dst\"; " +
      "[ \"$set\" = frame ] && { sleep 0.25; setsid -f jaf-wallspan frame \"$dst\"; }; " +
      "omarchy-notification-send -u low \"$4\" \"${dst/#$HOME/\\~}\"",
      "bash", path, dir, andSet === "frame" ? "frame" : andSet ? "yes" : "no", message]
    addProc.running = true
  }

  // Moves an image into any folder, numbering a clash the same way; a copy
  // already there byte for byte means the source just goes to the trash. When
  // the moved file is the wallpaper in use, it's set again from its new place
  // (setting in place only links to it).
  function moveTo(path, dir, message) {
    addProc.command = ["bash", "-c",
      "src=$1; dir=$2; mkdir -p \"$dir\" || exit 1; name=${src##*/}; dst=\"$dir/$name\"; " +
      "cur=$(readlink -f \"$4/background\" 2>/dev/null); real=$(readlink -f -- \"$src\"); " +
      "if [ -e \"$dst\" ] && cmp -s \"$src\" \"$dst\"; then gio trash -- \"$src\" || { omarchy-notification-send \"Couldn't move the image\"; exit 1; }; " +
      "else if [ -e \"$dst\" ]; then base=${name%.*}; ext=${name##*.}; n=2; " +
      "  while [ -e \"$dir/$base-$n.$ext\" ]; do n=$((n+1)); done; dst=\"$dir/$base-$n.$ext\"; fi; " +
      "  mv -n -- \"$src\" \"$dst\" || { omarchy-notification-send \"Couldn't move the image\"; exit 1; }; fi; " +
      "[ \"$cur\" = \"$real\" ] && omarchy theme bg set \"$dst\"; " +
      "omarchy-notification-send -u low \"$3\" \"${dst/#$HOME/\\~}\"",
      "bash", path, dir, message, provider.stateDir]
    addProc.running = true
  }

  // "Save to" (copy) and, where the file is yours to move, "Move to" for each
  // global folder the image isn't already in.
  function globalActions(path, canMove) {
    var acts = []
    provider.folders.forEach(function(dir) {
      if (path.indexOf(dir + "/") === 0) return
      var shown = provider.palette.tildePath(dir)
      acts.push({ label: "Save to " + shown, icon: "", run: function() {
        provider.copyTo(path, dir, "Saved to " + shown, false)
      } })
      if (canMove) acts.push({ label: "Move to " + shown, icon: "", run: function() {
        provider.moveTo(path, dir, "Moved to " + shown)
      } })
    })
    return acts
  }

  function pickTheme(path) {
    var themes = provider.palette.provider("themes")
    var choices = (themes ? themes.rows : []).map(function(r) {
      return { label: r.label, value: r.slug, detail: r.slug === provider.theme ? "Current theme" : "", icon: "" }
    })
    var name = path.substring(path.lastIndexOf("/") + 1)
    provider.palette.input("Add " + name + " to", "", { choices: choices, hint: "No theme matches" }, function(slug) {
      if (slug) provider.addTo(path, slug, slug === provider.theme)
    })
  }

  // Actions on this provider's own rows (the "wallpaper" list).
  function actions(row) {
    var pal = provider.palette
    if (row.browse) return [{ label: "Browse wallhaven.cc", icon: "", keep: true, run: function() {
      pal.setQuery("wh " + (row.browseQuery || ""))
    } }]
    var acts = [
      { label: "Set as wallpaper", icon: "", run: function() { provider.setWallpaper(row.path) } },
      // Second, so Ctrl+Enter frames it straight away.
      { label: provider.frameLabel, icon: "", run: function() { provider.frame(row.path) } },
      { label: "Add to another theme…", icon: "", keep: true, run: function() { provider.pickTheme(row.path) } },
      { label: "Open folder", icon: "", run: function() { pal.runArgv(["xdg-open", row.path.substring(0, row.path.lastIndexOf("/"))]) } }
    ]
    // Global folder images: copy into the current theme, or trash the file.
    if (row.global) acts.splice(1, 0, { label: "Add to " + provider.themeTitle(provider.theme) + " wallpapers", icon: "", run: function() {
      provider.addTo(row.path, provider.theme, true)
    } })
    // To the global folders: the theme's own images can only be copied out
    // (the theme ships them); yours and global ones can move.
    acts = acts.concat(provider.globalActions(row.path, row.mine || row.global))
    if (row.global) acts.push({ label: "Move to trash", icon: "", keep: true, run: function() {
      pal.confirm("Move " + row.label + " to trash?", function() {
        pal.runArgv(["gio", "trash", "--", row.path])
        refreshLater.restart()
      })
    } })
    if (row.mine) acts.push({ label: "Remove from " + provider.themeTitle(provider.theme), icon: "", keep: true, run: function() {
      pal.confirm("Move " + row.label + " to trash?", function() {
        pal.runArgv(["gio", "trash", "--", row.path])
        refreshLater.restart()
      })
    } })
    return acts
  }

  // Added to image files that other providers show.
  function extraActions(row) {
    if (row.provider === provider.manifest.id || row.isDir || !row.path || !provider.isImage(row.path)) return []
    var title = provider.themeTitle(provider.theme)
    var frames = [
      { label: provider.frameLabel, icon: "", early: true, run: function() { provider.frame(row.path) } },
      { label: "Add to " + title + " wallpapers & frame…", icon: "", early: true, run: function() { provider.addTo(row.path, provider.theme, "frame") } }
    ]
    return [
      { label: "Set as wallpaper", icon: "", early: true, run: function() { provider.setWallpaper(row.path) } }
    ].concat(frames).concat([
      { label: "Add to " + title + " wallpapers", icon: "", early: true, run: function() { provider.addTo(row.path, provider.theme, true) } },
      { label: "Add to a theme's wallpapers…", icon: "", early: true, keep: true, run: function() { provider.pickTheme(row.path) } }
    ].concat(provider.globalActions(row.path, true).map(function(a) { a.early = true; return a })))
  }

  Component.onCompleted: refresh()

  Timer { id: refreshLater; interval: 600; onTriggered: provider.refresh() }

  FileView {
    path: provider.stateDir + "/theme.name"
    watchChanges: true
    printErrors: false
    onLoaded: { provider.theme = text().trim(); provider.refresh() }
    onFileChanged: reload()
  }

  // First line: the current wallpaper; then "theme|user|global <TAB> path".
  // The global folders are the arguments after the user root.
  Process {
    id: listProc
    command: ["bash", "-c",
      "st=$1; printf 'CURRENT\\t%s\\n' \"$(readlink -f \"$st/background\" 2>/dev/null)\"; " +
      "theme=$(cat \"$st/theme.name\" 2>/dev/null); " +
      "for src in theme user; do " +
      "  if [ $src = theme ]; then d=\"$st/theme/backgrounds\"; else d=\"$2/$theme\"; fi; " +
      "  [ -d \"$d\" ] || continue; " +
      "  find -L \"$d\" -maxdepth 1 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.webp' \\) " +
      "    -printf \"$src\\t%p\\n\" 2>/dev/null | sort; done; " +
      "shift 2; for d in \"$@\"; do [ -d \"$d\" ] || continue; " +
      "  find -L \"$d\" -maxdepth 4 -type f \\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.gif' -o -iname '*.bmp' -o -iname '*.webp' \\) " +
      "    -printf \"global\\t%p\\n\" 2>/dev/null | sort; done",
      "bash", provider.stateDir, provider.userRoot].concat(provider.folders)
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }

  Process {
    id: addProc
    property string slug: ""
    onExited: provider.refresh()
  }
}
