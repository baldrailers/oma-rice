import QtQuick
import qs.Commons

// Cut-corner popup cards while the windows cut their corners
// (bin/jaf-window-shape): top-left and bottom-right cut at 45 degrees (or all
// four), like the windows (hypr/shaders/window-shape) and the bar islands.
//
// The popups hanging off the bar islands are Omarchy's own PopupCard and
// KeyboardPanel (package-owned, in $OMARCHY_PATH/shell/Ui), whose card is a
// plain rounded BorderSurface at Style.cornerRadius, with no shape option.
// So this finds those cards among the bar's widgets and restyles them in
// place: the card's own fill and border go transparent and a cut polygon is
// drawn behind its content in the same popup colours. Leaving the theme puts
// the stock fill and border back.
//
// A card is recognised by its window: a PopupCard or KeyboardPanel root has
// anchorItem, bar and borderSpec, and its card is a BorderSurface (borderSpec,
// contentTopInset) sitting directly in that window. If Omarchy changes those
// internals, nothing matches and the cards simply stay rounded.
Item {
  id: cuts

  // The bar's root item: every widget, and so every popup, hangs below it.
  property Item target: null
  property bool active: false
  // All four corners cut (the windows' corners = cut4), not just two.
  property bool all: false
  // Leg of the cut, in px: smaller than a window's, which would swallow a card.
  readonly property real cut: Style.space(16)

  // { card, window, shape } for every card restyled.
  property var patched: []

  function isPatched(card) {
    for (var i = 0; i < patched.length; i++) if (patched[i].card === card) return true
    return false
  }

  function isPopupWindow(o) {
    return !!o && o.contentItem !== undefined && o.anchorItem !== undefined
      && o.bar !== undefined && o.borderSpec !== undefined
  }

  function isCard(o) {
    return !!o && o.borderSpec !== undefined && o.contentTopInset !== undefined && o.radius !== undefined
  }

  // Every popup card below the target, found by walking items, their
  // resources (where windows declared inside an item land) and windows'
  // content items.
  function findCards() {
    var found = []
    var seen = new Set()
    function walk(o, depth) {
      if (!o || depth > 60 || seen.has(o)) return
      seen.add(o)
      if (isPopupWindow(o)) {
        // A window's declared children land in its data (Quickshell
        // windows) or its content item's.
        var pools = [o.data, o.contentItem ? o.contentItem.data : null]
        for (var p = 0; p < pools.length; p++) {
          var kids = pools[p]
          if (!kids || typeof kids.length !== "number") continue
          for (var k = 0; k < kids.length; k++)
            if (isCard(kids[k]) && !found.some(function(f) { return f.card === kids[k] }))
              found.push({ card: kids[k], window: o })
        }
      }
      var lists = [o.data, o.contentItem ? o.contentItem.data : null, o.instances]
      for (var l = 0; l < lists.length; l++) {
        var list = lists[l]
        if (!list || typeof list.length !== "number") continue
        for (var i = 0; i < list.length; i++) walk(list[i], depth + 1)
      }
    }
    walk(target, 0)
    return found
  }

  Component {
    id: shapeComponent
    CutShape {}
  }

  function patch() {
    if (!target) return
    var cards = findCards()
    for (var i = 0; i < cards.length; i++) {
      var c = cards[i].card
      if (isPatched(c)) continue
      var stroke = Math.max(1, Border.top(c.borderSpec))
      var shape = shapeComponent.createObject(c, { card: c, stroke: stroke })
      if (!shape) continue
      shape.cut = Qt.binding(function() { return cuts.cut })
      shape.all = Qt.binding(function() { return cuts.all })
      c.color = "transparent"
      c.borderSpec = Border.none()
      patched.push({ card: c, window: cards[i].window, shape: shape })
    }
  }

  function restore() {
    for (var i = 0; i < patched.length; i++) {
      var c = patched[i].card, w = patched[i].window
      if (patched[i].shape) patched[i].shape.destroy()
      if (!c) continue
      c.color = Qt.binding(function() { return Color.popups.background })
      c.borderSpec = Qt.binding((function(win) { return function() { return win.borderSpec } })(w))
    }
    patched = []
  }

  onActiveChanged: active ? patch() : restore()

  // Widgets (and their popups) come and go as the bar rebuilds; catch new
  // ones. Patched cards are skipped, so a pass is a cheap walk.
  Timer {
    running: cuts.active
    repeat: true
    interval: 2000
    triggeredOnStart: true
    onTriggered: cuts.patch()
  }
}
