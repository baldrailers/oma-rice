import QtQuick

// Omarchy 4.6 dropped its shared ScreenMoveRemap, so each jaf plugin that
// needs it keeps this local copy (jaf.bar, jaf.dock, jaf.background).
//
// When a layer-shell window is reassigned to a different screen, the
// compositor keeps the old surface on the old output. Bind the window's
// visible to !remapping: flipping it for one turn unmaps the surface and maps
// a fresh one on the new output.
QtObject {
  id: guard

  property var window: null
  property bool remapping: false

  readonly property var trackedScreen: window ? window.screen : null
  property var lastScreen: null

  onTrackedScreenChanged: {
    var next = trackedScreen
    var prev = lastScreen
    lastScreen = next
    if (!prev || !next || prev === next || remapping) return
    remapping = true
    Qt.callLater(function() { guard.remapping = false })
  }

  Component.onCompleted: lastScreen = trackedScreen
}
