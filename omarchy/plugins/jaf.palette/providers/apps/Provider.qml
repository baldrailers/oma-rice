import Quickshell
import QtQuick
import qs.Commons

// Installed apps (desktop entries). Other providers ask it for a window's
// or process's app: forClass(name) gives its name and icon.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []
  readonly property string newWindowIcon: ""

  // The shell hands menu plugins its app library, but a user plugin can get
  // null there, so fall back to reading desktop entries directly and
  // launching them the way the library does.
  readonly property var appLibrary: provider.palette ? provider.palette.appLibrary : null

  function entries() {
    if (provider.appLibrary) return provider.appLibrary.sortedEntries("").map(function(r) { return r.entry })
    var values = DesktopEntries.applications.values || []
    return values.filter(function(e) { return e && !e.noDisplay && e.name })
  }

  function iconSource(icon) {
    if (provider.appLibrary) return provider.appLibrary.iconSource(icon)
    var value = String(icon || "")
    if (value.charAt(0) === "/") return Util.fileUrl(value)
    return Quickshell.iconPath(value, "application-x-executable")
  }

  function launch(desktopId, name) {
    if (provider.appLibrary) provider.appLibrary.launch(desktopId, name)
    else provider.palette.run("uwsm-app -- gtk-launch " + Util.shellQuote(desktopId + ".desktop"))
  }

  function refresh() {
    var list = provider.entries()
    var out = []
    for (var i = 0; i < list.length; i++) {
      var entry = list[i]
      var id = String(entry.id || "")
      if (!id) continue
      var generic = String(entry.genericName || "")
      var keywords = [generic, entry.comment || "", id]
      try {
        if (entry.keywords && typeof entry.keywords.join === "function") keywords.push(entry.keywords.join(" "))
      } catch (e) { }
      out.push({
        key: "app:" + id,
        label: String(entry.name || id),
        detail: generic || String(entry.comment || ""),
        keywords: keywords.join(" "),
        icon: "",
        appIcon: String(entry.icon || ""),
        startupClass: String(entry.startupClass || ""),
        tag: "App",
        appId: id
      })
    }
    provider.rows = out
  }

  // The desktop entry for a window class or program name.
  function forClass(windowClass) {
    var cls = String(windowClass || "").toLowerCase()
    if (!cls) return null
    for (var i = 0; i < provider.rows.length; i++) {
      var app = provider.rows[i]
      // Some ids really end in .desktop (org.telegram.desktop).
      var full = app.appId.toLowerCase()
      var id = full.replace(/\.desktop$/, "")
      if (full === cls || id === cls || app.startupClass.toLowerCase() === cls) return app
    }
    var tail = cls.split(".").pop()
    for (var j = 0; j < provider.rows.length; j++) {
      var a = provider.rows[j]
      var aid = a.appId.toLowerCase().replace(/\.desktop$/, "")
      if (aid.split(".").pop() === tail || a.label.toLowerCase() === tail) return a
    }
    return null
  }

  function opened() { refresh() }

  // An app that's already running switches to its window (from Recent, say);
  // Ctrl+Enter launches another.
  function actions(row) {
    var list = [
      { label: "Launch", icon: "", run: function() { provider.launch(row.appId, row.label) } },
      { label: "Copy desktop ID", icon: "", run: function() { provider.palette.copy(row.appId) } }
    ]
    var windows = provider.palette.provider("windows")
    var win = windows ? windows.forApp(row.appId) : null
    if (win) list.unshift({ label: "Switch to window", icon: windows.switchIcon, run: function() { windows.switchTo(win) } })
    return list
  }

  Component.onCompleted: refresh()

  Connections {
    target: provider.appLibrary
    ignoreUnknownSignals: true
    function onAppsChanged() { provider.refresh(); provider.palette.update() }
  }
}
