// One picture from the folder at a time, filling the card (or shown whole),
// with its file name if asked. Click to open it; the arrow skips ahead.
import QtQuick
import Quickshell
import qs.Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md); source is this folder's Source.qml.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1

  readonly property string current: source ? source.current : ""
  readonly property bool editing: host ? host.editing : false

  Picture {
    id: pic
    anchors.fill: parent
    anchors.bottomMargin: name.visible ? name.height + 4 * w.s : 0
    s: w.s
    src: w.current
    fit: w.settings.fit === "contain" ? "contain" : "cover"
    radius: Math.max(0, w.radius - w.borderWidth - 2) * 0.6
    MouseArea {
      anchors.fill: parent
      enabled: !w.editing && w.current !== ""
      cursorShape: Qt.PointingHandCursor
      onClicked: Quickshell.execDetached(["xdg-open", w.current])
    }
  }

  Label {
    visible: !!w.source && w.source.files.length === 0
    anchors.centerIn: parent
    s: w.s
    px: 13
    dim: true
    text: w.source && w.source.folder === "" ? "Set a folder in its settings" : "No pictures in " + String(w.settings.folder || "~/Walls")
  }

  Label {
    id: name
    visible: w.settings.showName === true && w.current !== ""
    anchors.bottom: parent.bottom
    s: w.s
    px: 11
    dim: true
    width: parent.width - next.width
    text: w.current.split("/").pop()
  }

  Rectangle {
    id: next
    visible: !!w.source && w.source.files.length > 1
    anchors.right: pic.right
    anchors.bottom: pic.bottom
    anchors.margins: 6 * w.s
    width: 24 * w.s
    height: width
    radius: width / 2
    color: Util.alpha(Color.popups.background, nextArea.containsMouse ? 0.95 : 0.6)
    Label { anchors.centerIn: parent; s: w.s; px: 13; strong: true; text: "›" }
    MouseArea {
      id: nextArea
      anchors.fill: parent
      hoverEnabled: true
      enabled: !w.editing
      cursorShape: Qt.PointingHandCursor
      onClicked: w.source.next()
    }
  }
}
