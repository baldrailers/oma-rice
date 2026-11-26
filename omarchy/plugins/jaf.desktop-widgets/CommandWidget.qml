// A command widget: its output drawn by LayoutView (a JSON layout, or its
// label<TAB>value lines as a list), titled with widget.json's `title` or
// `name` unless the layout sets its own. Grows to fit what it shows.
import QtQuick
import qs.Commons
import "kit"

Card {
  id: w
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1

  readonly property real preferredHeight: content.implicitHeight + 2 * pad + shadowY + (bare ? 0 : 2 * borderWidth)

  LayoutView {
    id: content
    width: parent.width
    s: w.s
    editing: w.host ? w.host.editing : false
    spec: w.source ? w.source.view : ({})
    fallbackTitle: w.manifest ? (w.manifest.title || w.manifest.name || w.manifest.id || "") : ""
  }

  Label {
    visible: !!w.source && w.source.failed && (!w.source.view.items || w.source.view.items.length === 0)
    anchors.bottom: parent.bottom
    s: w.s
    px: 11
    color: Color.urgent
    width: parent.width
    text: w.source ? "Command failed" + (w.source.error ? ": " + w.source.error : "") : ""
  }
}
