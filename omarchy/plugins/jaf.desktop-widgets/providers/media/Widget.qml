// The playing track: cover art, title and artist, progress, and
// previous / play-pause / next. The buttons work on the desktop as they are.
import QtQuick
import qs.Commons
import qs.Commons as Commons
import "../../kit"

Card {
  id: w
  // Set by the host (see PROVIDERS.md); source is this folder's Source.qml.
  property var host
  property var source
  property var manifest
  property var settings: ({})
  s: host ? host.s : 1
  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  readonly property var player: source ? source.player : null
  readonly property real art: contentHeight

  Row {
    visible: w.player === null
    anchors.centerIn: parent
    spacing: 10 * w.s
    Label { s: w.s; px: 22; dim: true; text: String.fromCodePoint(0xf075a) }
    Label { s: w.s; px: 14; dim: true; text: strings.t("nothing"); anchors.verticalCenter: parent.verticalCenter }
  }

  Row {
    visible: w.player !== null
    anchors.fill: parent
    spacing: 14 * w.s

    Rectangle {
      width: w.art
      height: w.art
      radius: Math.min(w.radius, 10 * w.s)
      color: Util.alpha(Color.popups.text, 0.08)
      clip: true
      Label {
        anchors.centerIn: parent
        s: w.s
        px: 30
        dim: true
        text: String.fromCodePoint(0xf075a)
        visible: cover.status !== Image.Ready
      }
      Image {
        id: cover
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: width * 2
        sourceSize.height: height * 2
        source: w.player && w.player.trackArtUrl ? w.player.trackArtUrl : ""
      }
    }

    Column {
      width: parent.width - w.art - parent.spacing
      anchors.verticalCenter: parent.verticalCenter
      spacing: 3 * w.s

      Label { s: w.s; px: 15; strong: true; width: parent.width; text: w.player ? (w.player.trackTitle || w.player.identity || "") : "" }
      Label { s: w.s; px: 12; dim: true; width: parent.width; text: w.player ? (w.player.trackArtist || "") : "" }

      Item { width: 1; height: 4 * w.s }

      Rectangle {
        width: parent.width
        height: 3 * w.s
        radius: height / 2
        color: Util.alpha(Color.popups.text, 0.12)
        visible: w.player && w.player.lengthSupported && w.player.length > 0
        Rectangle {
          height: parent.height
          radius: parent.radius
          color: Color.accent
          width: w.player && w.player.length > 0 ? parent.width * Math.min(1, w.player.position / w.player.length) : 0
        }
      }

      Row {
        spacing: 18 * w.s
        topPadding: 4 * w.s
        Repeater {
          model: [
            { glyph: String.fromCodePoint(0xf04ae), act: "previous", on: w.player && w.player.canGoPrevious },
            { glyph: w.player && w.player.isPlaying ? String.fromCodePoint(0xf03e4) : String.fromCodePoint(0xf040a), act: "toggle", on: w.player && w.player.canTogglePlaying },
            { glyph: String.fromCodePoint(0xf04ad), act: "next", on: w.player && w.player.canGoNext }
          ]
          Label {
            required property var modelData
            s: w.s
            px: modelData.act === "toggle" ? 24 : 18
            text: modelData.glyph
            opacity: modelData.on ? (tap.containsMouse ? 1 : 0.85) : 0.3
            color: tap.containsMouse && modelData.on ? Color.accent : Color.popups.text
            anchors.verticalCenter: parent.verticalCenter
            MouseArea {
              id: tap
              anchors.fill: parent
              anchors.margins: -6 * w.s
              hoverEnabled: true
              enabled: modelData.on && !(w.host && w.host.editing)
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                if (modelData.act === "previous") w.player.previous()
                else if (modelData.act === "next") w.player.next()
                else w.player.togglePlaying()
              }
            }
          }
        }
      }
    }
  }
}
