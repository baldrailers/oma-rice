import Quickshell
import Quickshell.Io
import QtQuick

// Omarchy themes, with a preview of each (picture and colours). Enter
// applies one; "themes" lists them all, current first.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []

  function refresh() {
    if (!themesProc.running) themesProc.running = true
  }

  function title(slug) {
    return slug.replace(/(^|-)([a-z])/g, function(m, a, b) { return a + b.toUpperCase() }).replace(/-/g, " ")
  }

  function load(raw) {
    var current = ""
    var themes = []
    var bySlug = ({})
    var t = null
    String(raw || "").split("\n").forEach(function(line) {
      var f = line.split("\t")
      if (f[0] === "CURRENT") current = f[1] || ""
      else if (f[0] === "THEME") {
        // User themes are listed first and win, as with omarchy theme set.
        t = bySlug[f[1]] ? null : { slug: f[1], dir: f[2], colors: {}, preview: "" }
        if (t) { bySlug[f[1]] = t; themes.push(t) }
      } else if (t && f[0] === "COLOR") t.colors[f[1]] = f[2]
      else if (t && f[0] === "PREVIEW") t.preview = f[1] || ""
    })
    var order = ["background", "foreground", "accent", "red", "yellow", "green", "cyan", "blue", "magenta"]
    provider.rows = themes.map(function(th) {
      var isCurrent = th.slug === current
      return {
        key: "theme:" + th.slug, label: provider.title(th.slug),
        detail: isCurrent ? "Current theme" : "Theme  ·  Enter applies it", keywords: "theme colors " + th.slug,
        icon: "\uf1fc", tag: isCurrent ? "Current" : "Theme", slug: th.slug, dir: th.dir, current: isCurrent,
        previewKind: "theme", preview: th.preview,
        swatches: order.filter(function(k) { return th.colors[k] }).map(function(k) { return th.colors[k] })
      }
    })
    provider.palette.update()
  }

  function opened() { refresh() }

  function query(q, ctx) {
    if (ctx.mode !== "all" || !/^themes?$/i.test(q)) return null
    return {
      exclusive: true, preview: true,
      rows: provider.rows.slice().sort(function(a, b) {
        return a.current !== b.current ? (a.current ? -1 : 1) : (a.label.toLowerCase() < b.label.toLowerCase() ? -1 : 1)
      })
    }
  }

  function actions(row) {
    return [
      { label: row.current ? "Re-apply " + row.label : "Apply " + row.label, icon: "\uf1fc", run: function() { provider.palette.runArgv(["omarchy", "theme", "set", row.slug]) } },
      { label: "Open theme folder", icon: "\uf07c", run: function() { provider.palette.runArgv(["xdg-open", row.dir]) } }
    ]
  }

  Component.onCompleted: refresh()

  Process {
    id: themesProc
    command: ["bash", "-c",
      "printf 'CURRENT\\t%s\\n' \"$(cat \"${XDG_STATE_HOME:-$HOME/.local/state}/omarchy/current/theme.name\" 2>/dev/null)\"; " +
      "for d in \"$HOME\"/.config/omarchy/themes/*/ \"$OMARCHY_PATH\"/themes/*/; do " +
      "  [ -d \"$d\" ] || continue; d=${d%/}; " +
      "  printf 'THEME\\t%s\\t%s\\n' \"${d##*/}\" \"$d\"; " +
      "  [ -f \"$d/colors.toml\" ] && sed -n 's/^\\([a-z_]*\\) *= *\"\\(#[0-9a-fA-F]\\{6\\}\\)\".*/COLOR\\t\\1\\t\\2/p' \"$d/colors.toml\"; " +
      "  p=\"$d/preview.png\"; [ -f \"$p\" ] || p=$(ls \"$d\"/backgrounds/* 2>/dev/null | head -1); " +
      "  printf 'PREVIEW\\t%s\\n' \"$p\"; " +
      "done"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
