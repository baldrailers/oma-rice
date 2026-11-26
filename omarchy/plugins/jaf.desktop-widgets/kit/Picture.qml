// An image for widgets: a local file (absolute, or starting with ~/) or an
// https:// URL, cropped to fill ("cover", the default) or fitted whole
// ("contain"), with rounded corners. A soft placeholder shows while it loads
// or if it can't. Anything else as a source (http://, qrc:, data:...) is
// refused, so a widget can't be talked into loading from odd places.
import QtQuick
import QtQuick.Effects
import Quickshell
import qs.Commons

Item {
  id: pic
  property string src: ""
  property string fit: "cover"      // cover | contain
  property real radius: 8
  property real s: 1
  readonly property bool ready: img.status === Image.Ready

  readonly property url url: {
    var v = String(src || "").trim()
    if (/^https:\/\/[^\s]+$/.test(v)) return v
    if (v.indexOf("~/") === 0) v = Quickshell.env("HOME") + v.slice(1)
    if (v.indexOf("file://") === 0) v = v.slice(7)
    if (v.indexOf("/") === 0 && v.indexOf("/../") < 0) return "file://" + v
    return ""
  }

  Rectangle {
    anchors.fill: parent
    radius: pic.radius
    color: Util.alpha(Color.popups.text, 0.08)
    visible: !pic.ready
    Text {
      anchors.centerIn: parent
      text: img.status === Image.Error || pic.url === "" ? "✕" : ""
      color: Util.alpha(Color.popups.text, 0.4)
      font.pixelSize: Math.round(14 * pic.s)
    }
  }

  Image {
    id: img
    anchors.fill: parent
    source: pic.url
    fillMode: pic.fit === "contain" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
    asynchronous: true
    cache: true
    smooth: true
    mipmap: true
    sourceSize.width: Math.round(pic.width * 2)
    sourceSize.height: Math.round(pic.height * 2)
    visible: false
    layer.enabled: true
  }

  Rectangle {
    id: mask
    anchors.fill: parent
    radius: pic.radius
    antialiasing: true
    visible: false
    layer.enabled: true
  }

  MultiEffect {
    anchors.fill: parent
    source: img
    visible: pic.ready
    maskEnabled: true
    maskSource: mask
    maskThresholdMin: 0.5
    maskSpreadAtMin: 1.0
  }
}
