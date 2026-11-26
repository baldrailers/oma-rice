import QtQuick

// Commands for the window you were in ("float", "center", "move to 3"),
// each naming its target. They run the matching Omarchy keybindings, and
// stand in for those keybindings in the results.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property var defs: [
    { label: "Float or tile window", bind: "Toggle window floating/tiling", keywords: "float tile floating tiling toggle" },
    { label: "Fullscreen window", bind: "Full screen", keywords: "fullscreen maximize" },
    { label: "Tiled fullscreen", bind: "Tiled full screen", keywords: "fullscreen maximize tiled" },
    { label: "Full-width window", bind: "Full width", keywords: "wide width maximize" },
    { label: "Pop window out (float & pin)", bind: "Pop window out (float & pin)", keywords: "pin float sticky pip pop" },
    { label: "Center window", center: true, keywords: "center middle centre" },
    { label: "Close window", bind: "Close window", keywords: "close quit" },
    { label: "Toggle split direction", bind: "Toggle window split", keywords: "split horizontal vertical" },
    { label: "Pseudo-tile window", bind: "Pseudo window", keywords: "pseudo tile" },
    { label: "Group window", bind: "Toggle window grouping", keywords: "group tabs tabbed" },
    { label: "Move window to scratchpad", bind: "Move window to scratchpad", keywords: "scratchpad hide stash" },
    { label: "Swap window left", bind: "Swap window to the left", keywords: "swap move left" },
    { label: "Swap window right", bind: "Swap window to the right", keywords: "swap move right" },
    { label: "Swap window up", bind: "Swap window up", keywords: "swap move up" },
    { label: "Swap window down", bind: "Swap window down", keywords: "swap move down" }
  ]

  function target() {
    var windows = provider.palette.provider("windows")
    return windows ? windows.focused() : null
  }

  function rowFor(def, target, pinned) {
    return {
      key: "wincmd:" + def.label,
      label: def.label,
      detail: "Applies to " + target.label + (target.title && target.title !== target.label ? "  ·  " + target.title : ""),
      keywords: def.keywords + " window",
      icon: "",
      tag: "Window",
      def: def,
      address: target.address,
      pinned: !!pinned,
      supersedes: def.bind ? ["key:" + def.bind] : []
    }
  }

  // One row per command for the focused window; follows the windows
  // provider as it refreshes.
  readonly property var rows: {
    var windows = provider.palette ? provider.palette.provider("windows") : null
    var t = windows && windows.rows ? windows.focused() : null
    return t ? provider.defs.map(function(d) { return provider.rowFor(d, t, false) }) : []
  }

  // "move all to N" / "move all new": every window on the workspace, through
  // jaf-workspace-move. "move all" alone means a new (empty) workspace.
  function allRow(q) {
    var m = /^(?:move|send|put)\s+(?:all|everything)(?:\s+windows)?(?:\s+(silently|quietly))?(?:\s+to)?(?:\s+(?:workspace|ws))?(?:\s+(\d{1,2}|new))?$/i.exec(q)
    if (!m) return null
    var to = (m[2] || "new").toLowerCase()
    if (to !== "new" && (parseInt(to, 10) < 1 || parseInt(to, 10) > 10)) return null
    return {
      key: "wincmd:move-all", label: "Move all windows " + (m[1] ? "silently " : "") + "to " + (to === "new" ? "a new workspace" : "workspace " + to),
      detail: "Every window on this workspace, in the same order", icon: "\uf2d2", tag: "Workspace",
      pinned: true, argv: ["jaf-workspace-move", to].concat(m[1] ? ["--silent"] : [])
    }
  }

  // "move to N", pinned on top when typed.
  function query(q, ctx) {
    var all = provider.allRow(q)
    if (all) return [all]
    var t = provider.target()
    var m = t ? /^(?:move|send|put)(?:\s+window)?(?:\s+(silently|quietly))?(?:\s+to)?(?:\s+(?:workspace|ws))?\s+(\d{1,2})$/i.exec(q) : null
    if (!m || parseInt(m[2], 10) < 1 || parseInt(m[2], 10) > 10) return null
    var label = "Move window " + (m[1] ? "silently " : "") + "to workspace " + m[2]
    return [provider.rowFor({ label: label, bind: label, keywords: "" }, t, true)]
  }

  function actions(row) {
    return [{ label: row.label, icon: "", run: function() {
      if (row.argv) provider.palette.runArgv(row.argv)
      else if (row.def.center) provider.palette.hypr("hl.dsp.window.center({ window = \"address:" + row.address + "\" })")
      else provider.palette.runBind(row.def.bind, 150)
    } }]
  }
}
