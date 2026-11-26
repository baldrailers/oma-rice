// One widget by provider id: loads its Widget.qml (or the command widget) and
// hands it host, source, manifest and settings. Reloads when a rescan finds
// the provider changed; follows its source when that is remade.
import QtQuick

Loader {
  id: slot
  property var host
  property string widgetId: ""

  readonly property var entry: host ? (host.providerById[widgetId] || null) : null
  readonly property string url: entry ? String(entry.widgetUrl) : ""
  // Command widgets all share one file, so reload on the provider's file
  // times, not just its URL.
  readonly property string version: entry ? entry.stamp + " " + url : ""
  readonly property var sourceObj: host ? host.sourceFor(widgetId) : null

  function reload() {
    if (!entry) { setSource("", {}); return }
    setSource(url, { host: host, source: sourceObj, manifest: entry.manifest, settings: host.settingsFor(widgetId) })
  }

  onVersionChanged: reload()
  Component.onCompleted: reload()
  onSourceObjChanged: if (item) item.source = sourceObj
  // A widget built on kit's Card takes the frame style and Hyprland's decoration.
  // A widget that sets preferredHeight gets that height instead of its widget.json size.
  readonly property real asked: item && item.preferredHeight !== undefined ? item.preferredHeight : 0
  onAskedChanged: if (host) host.reportHeight(widgetId, asked)

  onLoaded: {
    item.settings = Qt.binding(function () { return slot.host ? slot.host.settingsFor(slot.widgetId) : ({}) })
    if ("frame" in item) item.frame = Qt.binding(function () { return slot.host ? slot.host.frame : "card" })
    if ("decor" in item) item.decor = Qt.binding(function () { return slot.host ? slot.host.decor : null })
  }
  onStatusChanged: if (status === Loader.Error) console.warn("jaf.desktop-widgets: " + widgetId + " widget failed to load")
}
