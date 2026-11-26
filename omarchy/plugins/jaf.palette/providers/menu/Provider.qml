import Quickshell
import Quickshell.Io
import QtQuick
// The stock menu's JSONC parser, merge and `when:` guards, imported in place
// so this reads omarchy-menu.jsonc exactly as the menu does.
import "file:///usr/share/omarchy/shell/plugins/menu/MenuModel.js" as MenuModel

// Every Omarchy menu action. Submenus open in the Omarchy menu itself.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []

  property var defaultItems: []
  property var userItems: []
  property var items: ({})
  property var order: []
  property var whenResults: ({})
  property var checkedResults: ({})
  property real guardsCheckedAt: 0

  function rebuildItems() {
    var merged = MenuModel.mergeMenuSources(provider.defaultItems, provider.userItems)
    provider.items = merged.items
    provider.order = merged.itemOrder
    provider.rebuildRows()
    provider.evaluateGuards()
  }

  function rebuildRows() {
    var out = []
    for (var i = 0; i < provider.order.length; i++) {
      var entry = provider.items[provider.order[i]]
      if (!entry || entry.id === "root") continue
      // Apps come from the apps provider; provider submenus (fonts, power
      // profiles) open in the menu, where their rows are generated.
      if (entry.id === "apps" || entry.id.indexOf("apps.") === 0) continue
      if (!MenuModel.isVisible(provider.items, provider.order, provider.whenResults, entry)) continue
      var isMenu = entry.kind === "menu" || entry.kind === "link"
      var aliases = Array.isArray(entry.aliases) ? entry.aliases.join(" ") : ""
      var depth = MenuModel.depthFor(provider.items, entry.id)
      out.push({
        key: "menu:" + entry.id,
        label: MenuModel.labelFor(entry, provider.checkedResults),
        detail: MenuModel.parentPathFor(provider.items, entry.id) || entry.description || "Omarchy",
        keywords: [aliases, entry.description, MenuModel.parentPathFor(provider.items, entry.id), entry.id.replace(/[._-]+/g, " ")].join(" "),
        icon: entry.icon || "",
        iconFont: entry.iconFont || "",
        tag: isMenu ? "Menu ›" : "Omarchy",
        isMenu: isMenu,
        action: entry.action || "",
        route: entry.kind === "link" ? entry.target : entry.id,
        // Submenus sort after actions; equal labels: Style beats Install › Style.
        boost: (isMenu ? -15 : 0) - depth * 5
      })
    }
    provider.rows = out
    provider.palette.update()
  }

  function evaluateGuards() {
    if (guardProc.running) return
    var script = MenuModel.guardScript(provider.items)
    provider.guardsCheckedAt = Date.now()
    if (!script) return
    guardProc.collected = ""
    guardProc.command = ["bash", "-lc", script]
    guardProc.running = true
  }

  function applyGuards(output) {
    var nextWhen = ({})
    var nextChecked = ({})
    var lines = String(output || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      var colon = line.lastIndexOf(":")
      if (colon < 0) continue
      var rest = line.substring(0, colon)
      var tagAt = rest.lastIndexOf(":")
      if (tagAt < 0) continue
      var id = rest.substring(0, tagAt)
      var tag = rest.substring(tagAt + 1)
      var value = line.substring(colon + 1) === "1"
      if (tag === "w") nextWhen[id] = value
      else if (tag === "c") nextChecked[id] = value
    }
    provider.whenResults = nextWhen
    provider.checkedResults = nextChecked
    provider.rebuildRows()
  }

  function opened() {
    if (Date.now() - provider.guardsCheckedAt > 60000) provider.evaluateGuards()
  }

  function actions(row) {
    if (row.isMenu) return [{ label: "Open in Omarchy menu", icon: "", run: function() { provider.palette.runArgv(["omarchy-menu", "summon", row.route]) } }]
    return [
      // Like keybindings: give the palette 150 ms to unmap first, or a
      // screenshot (which freezes the screen) catches it still showing.
      { label: "Run", icon: "", run: function() { provider.palette.run("sleep 0.15; " + row.action) } },
      { label: "Copy command", icon: "", run: function() { provider.palette.copy(row.action) } }
    ]
  }

  FileView {
    path: provider.palette.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onLoaded: { provider.defaultItems = MenuModel.parseMenuJsonc(text()); provider.rebuildItems() }
    onFileChanged: reload()
  }

  FileView {
    path: provider.palette.home + "/.config/omarchy/extensions/omarchy-menu.jsonc"
    watchChanges: true
    printErrors: false
    onLoaded: { provider.userItems = MenuModel.parseMenuJsonc(text()); provider.rebuildItems() }
    onLoadFailed: { provider.userItems = []; provider.rebuildItems() }
    onFileChanged: reload()
  }

  Process {
    id: guardProc
    property string collected: ""
    stdout: SplitParser {
      onRead: function(data) { guardProc.collected += data + "\n" }
    }
    onExited: function(exitCode, exitStatus) {
      if (exitCode === 0 && exitStatus === 0) provider.applyGuards(guardProc.collected)
    }
  }
}
