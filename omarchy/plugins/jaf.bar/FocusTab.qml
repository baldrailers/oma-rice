pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

Item {
  id: root
  required property color accent
  property bool cornerBrackets: false
  property bool leftStripe: false
  property int titlebarHeight: 0

  readonly property var client: Hyprland.activeToplevel
    ? Hyprland.activeToplevel.lastIpcObject : null
  readonly property var monitor: Hyprland.focusedMonitor
  readonly property string clientAddress: addressOf(client && client.address)
  // Null means the overlay has just started and can use the initial snapshot.
  // An empty address from Hyprland explicitly means nothing has focus.
  property var focusedAddress: null

  function addressOf(value) {
    const address = String(value || "").trim().toLowerCase().replace(/^0x/, "")
    return /^0+$/.test(address) ? "" : address
  }

  Connections {
    target: Hyprland

    function onRawEvent(event) {
      if (event.name === "activewindowv2") {
        root.focusedAddress = root.addressOf(event.data)
      } else if (event.name === "closewindow") {
        const current = root.focusedAddress ?? root.clientAddress
        // A close can arrive before Quickshell clears its last IPC snapshot.
        if (current && root.addressOf(event.data) === current)
          root.focusedAddress = ""
      }
    }
  }

  readonly property bool canDraw: !!client && !!monitor && !!client.at && !!client.size
    && clientAddress && (focusedAddress === null || clientAddress === focusedAddress)
    && client.mapped && !client.hidden && !client.fullscreen
    && !client.grouped?.length && client.monitor === monitor.id

  // Window moves and resizes do not always produce an IPC event.
  Timer {
    running: !!Hyprland.activeToplevel && focusedAddress !== ""
    repeat: true
    interval: 160
    triggeredOnStart: true
    onTriggered: Hyprland.refreshToplevels()
  }

  Variants {
    // Small surfaces keep the transparent area and redraw cost local to
    // each corner. The model changes on output or style changes only.
    model: {
      const screens = Quickshell.screens
      const markers = []
      const corners = root.cornerBrackets ? [0, 1, 2, 3] : [-1]
      for (let output = 0; output < screens.length; output++) {
        for (const corner of corners)
          markers.push({ screen: screens[output], corner })
      }
      return markers
    }

    PanelWindow {
      id: tab
      required property var modelData
      screen: modelData.screen

      readonly property bool bracket: modelData.corner >= 0
      readonly property bool right: modelData.corner === 1 || modelData.corner === 3
      readonly property bool bottom: modelData.corner >= 2
      // PanelWindow.screen can change when the surface hides. Use the model's
      // screen for geometry so visible never depends on its own surface.
      readonly property bool focusedScreen: root.canDraw && root.monitor.name === modelData.screen.name
      readonly property int windowLeft: focusedScreen ? root.client.at[0] - root.monitor.x : 0
      readonly property int windowTop: focusedScreen ? root.client.at[1] - root.monitor.y : 0
      readonly property int windowWidth: focusedScreen ? root.client.size[0] : 0
      readonly property int windowHeight: focusedScreen ? root.client.size[1] : 0
      readonly property int arm: Math.min(26, Math.floor(Math.min(windowWidth, windowHeight) / 3))
      readonly property int stroke: 3
      readonly property int cornerOutset: stroke + 2
      readonly property int markerWidth: bracket ? arm : root.leftStripe ? 4 : Math.min(96, Math.floor(windowWidth / 3))
      readonly property int markerHeight: bracket ? arm : root.leftStripe ? windowHeight + root.titlebarHeight : 4
      readonly property int markerLeft: windowLeft + (bracket
        ? (right ? windowWidth - arm + cornerOutset : -cornerOutset)
        : root.leftStripe ? 0 : 16)
      readonly property int markerTop: windowTop + (bracket
        ? (bottom ? windowHeight - arm + cornerOutset : -cornerOutset)
        : root.leftStripe ? -root.titlebarHeight : -2)

      visible: focusedScreen && markerWidth >= (root.leftStripe ? 4 : 12) && markerLeft >= 0 && markerTop >= 0
        && markerLeft + markerWidth <= modelData.screen.width && markerTop + markerHeight <= modelData.screen.height
      implicitWidth: Math.max(1, markerWidth)
      implicitHeight: Math.max(1, markerHeight)
      anchors { top: true; left: true }
      margins { left: Math.max(0, tab.markerLeft); top: Math.max(0, tab.markerTop) }
      exclusionMode: ExclusionMode.Ignore
      color: "transparent"
      WlrLayershell.namespace: "jaf-focus-tab"
      WlrLayershell.layer: WlrLayer.Top
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      mask: Region {}

      Rectangle {
        width: parent.width
        height: tab.bracket ? tab.stroke : parent.height
        y: tab.bottom ? parent.height - height : 0
        radius: tab.bracket || root.leftStripe ? 0 : 2
        color: root.accent
      }

      Rectangle {
        visible: tab.bracket
        width: tab.stroke
        height: parent.height
        x: tab.right ? parent.width - width : 0
        color: root.accent
      }
    }
  }
}
