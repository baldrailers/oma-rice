// The MPRIS player to show: the one playing, else the first with a track.
// MPRIS doesn't push position, so it's asked for every second while playing.
import QtQuick
import Quickshell.Services.Mpris

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""          // the provider's folder

  readonly property var player: {
    var list = Mpris.players ? Mpris.players.values : []
    var withTrack = null
    for (var i = 0; i < list.length; ++i) {
      var p = list[i]
      if (!p || !(p.trackTitle || p.trackArtist)) continue
      if (p.isPlaying) return p
      if (!withTrack) withTrack = p
    }
    return withTrack
  }

  Timer {
    interval: 1000
    repeat: true
    running: src.player !== null && src.player.isPlaying && src.player.positionSupported
    onTriggered: src.player.positionChanged()
  }
}
