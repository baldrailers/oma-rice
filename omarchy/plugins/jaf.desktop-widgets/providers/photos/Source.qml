// The pictures in the Photos widget's folder (jpg, jpeg, png, webp, gif, bmp;
// two levels deep, at most 2000), listed again every 10 minutes and when the
// folder setting changes; `current` steps through them every `interval`.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var files: []
  property int index: 0
  readonly property string current: files.length > 0 ? files[index % files.length] : ""

  readonly property string folder: {
    var f = String(settings.folder || "~/Walls").trim()
    if (f.indexOf("~/") === 0 || f === "~") f = Quickshell.env("HOME") + f.slice(1)
    return f.indexOf("/") === 0 ? f : ""
  }

  function shuffled(list) {
    var a = list.slice()
    for (var i = a.length - 1; i > 0; --i) {
      var j = Math.floor(Math.random() * (i + 1))
      var t = a[i]; a[i] = a[j]; a[j] = t
    }
    return a
  }

  Process {
    id: list
    command: ["sh", "-c", 'find "$1" -maxdepth 2 -type f \\( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" -o -iname "*.gif" -o -iname "*.bmp" \\) 2>/dev/null | head -2000', "sh", src.folder]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var found = String(text).split("\n").filter(function (l) { return l.indexOf("/") === 0 })
        found.sort()
        src.files = src.settings.shuffle === false ? found : src.shuffled(found)
        src.index = 0
      }
    }
  }

  function rescan() { if (src.folder !== "") { list.running = false; list.running = true } else src.files = [] }
  onFolderChanged: rescan()
  Component.onCompleted: rescan()

  Timer {
    interval: 10 * 60 * 1000
    repeat: true
    running: true
    onTriggered: src.rescan()
  }

  Timer {
    interval: Math.max(5, Number(src.settings.interval) || 60) * 1000
    repeat: true
    running: src.files.length > 1
    onTriggered: src.index = (src.index + 1) % src.files.length
  }

  function next() { if (files.length > 0) index = (index + 1) % files.length }
}
