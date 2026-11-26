import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// World clock section of the calendar drop-down (jaf.clock, a clone of
// omarchy.clock). Lives here rather than in the bar: the bar's centre is
// anchored on the clock and has no room to grow, and the calendar is where you
// already look for dates.
//
// Cities are the "worldClock" list on the clock's bar entry in shell.json:
//   [ { "zone": "Europe/Rome", "label": "ROM", "name": "Rome, Italy" } ]
// "+" opens a search over the system tzdata (zone1970.tab + iso3166.tab), so
// "italy" finds Rome as readily as "rome" does; hovering a city shows its
// remove button. Changes are saved through the shell's own entry writer.
//
// UTC offsets come from tzdata via `TZ=<zone> date +%z`, re-read whenever the
// drop-down opens and every 15 minutes while it is open, so daylight-saving
// changes need nothing from us.
Column {
  id: root

  // From the panel.
  property var cities: []
  property color foreground: Commons.Color.foreground
  property string fontFamily: Style.font.family
  property bool active: false          // panel open
  property Item focusReturn: null      // where keyboard focus goes after editing
  signal citiesEdited(var list)

  spacing: Style.space(8)

  property var zoneInfo: ({})
  property string localZone: ""
  property int localOffset: -new Date().getTimezoneOffset()
  property date now: new Date()
  property bool adding: false

  // ------------------------------------------------------------ the maths
  function offsetOf(zone) { var i = zoneInfo[zone]; return i ? i.offset : null }
  function wallClock(zone) {
    var off = offsetOf(zone)
    return off === null ? null : new Date(now.getTime() + off * 60000)
  }
  function pad(n) { return n < 10 ? "0" + n : String(n) }
  function timeText(zone) {
    var d = wallClock(zone)
    return d ? pad(d.getUTCHours()) + ":" + pad(d.getUTCMinutes()) : "--:--"
  }
  readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
  function dateText(zone) {
    var d = wallClock(zone)
    return d ? dayNames[d.getUTCDay()] + " " + d.getUTCDate() + " " + monthNames[d.getUTCMonth()] : ""
  }
  function diffText(zone) {
    var off = offsetOf(zone)
    if (off === null) return ""
    var diff = off - localOffset
    if (diff === 0) return "same time"
    var a = Math.abs(diff), h = Math.floor(a / 60), m = a % 60
    var s = (diff > 0 ? "+" : "−") + h + "h" + (m ? " " + m + "m" : "")
    var there = wallClock(zone), here = new Date(now.getTime() + localOffset * 60000)
    var dd = Math.round((Date.UTC(there.getUTCFullYear(), there.getUTCMonth(), there.getUTCDate())
                       - Date.UTC(here.getUTCFullYear(), here.getUTCMonth(), here.getUTCDate())) / 86400000)
    return s + (dd === 1 ? " · tomorrow" : dd === -1 ? " · yesterday" : "")
  }
  function isDay(zone) {
    var d = wallClock(zone)
    if (!d) return true
    var h = d.getUTCHours()
    return h >= 6 && h < 18
  }

  // --------------------------------------------------------- offsets feed
  readonly property string zoneScript:
    'readlink -f /etc/localtime | sed "s|.*/zoneinfo/||;s/^/LOCAL /"; ' +
    'for z in "$@"; do [ -f "/usr/share/zoneinfo/$z" ] || continue; ' +
    'printf "ZONE %s %s %s\\n" "$z" "$(TZ=$z date +%z)" "$(TZ=$z date +%Z)"; done'
  property var pendingInfo: ({})

  function refreshZones() {
    if (zoneProc.running) return
    zoneProc.command = ["sh", "-c", zoneScript, "worldclock"].concat(cities.map(function(c) { return String(c.zone) }))
    zoneProc.running = true
  }

  Process {
    id: zoneProc
    stdout: SplitParser {
      onRead: function(line) {
        var f = String(line).trim().split(/\s+/)
        if (f[0] === "LOCAL" && f[1]) root.localZone = f[1]
        else if (f[0] === "ZONE" && f.length >= 3) {
          var sign = f[2][0] === "-" ? -1 : 1
          root.pendingInfo[f[1]] = { offset: sign * (Number(f[2].substr(1, 2)) * 60 + Number(f[2].substr(3, 2))), abbr: f[3] || "" }
        }
      }
    }
    onExited: {
      root.zoneInfo = root.pendingInfo
      root.pendingInfo = ({})
      root.localOffset = -new Date().getTimezoneOffset()
    }
  }

  onActiveChanged: if (active) { now = new Date(); refreshZones() } else cancelAdd()
  onCitiesChanged: refreshZones()
  Component.onCompleted: refreshZones()

  Timer {
    interval: 15 * 60 * 1000
    repeat: true
    running: root.active
    onTriggered: root.refreshZones()
  }
  // Ticks on the minute boundary, and only while the drop-down is open.
  Timer {
    running: root.active
    repeat: false
    interval: 60000 - (Date.now() % 60000) + 50
    onTriggered: {
      root.now = new Date()
      interval = 60000 - (Date.now() % 60000) + 50
      restart()
    }
  }

  // ------------------------------------------------------------ search index
  property var countryNames: ({})
  property var zoneIndex: []

  FileView {
    path: "/usr/share/zoneinfo/iso3166.tab"
    printErrors: false
    onLoaded: {
      var map = {}
      text().split("\n").forEach(function(l) {
        if (!l || l[0] === "#") return
        var p = l.split("\t")
        if (p.length >= 2) map[p[0]] = p[1]
      })
      root.countryNames = map
      zoneTab.reload()
    }
  }
  FileView {
    id: zoneTab
    path: "/usr/share/zoneinfo/zone1970.tab"
    printErrors: false
    onLoaded: {
      var out = []
      text().split("\n").forEach(function(l) {
        if (!l || l[0] === "#") return
        var p = l.split("\t")
        if (p.length < 3) return
        var zone = p[2]
        out.push({
          zone: zone,
          city: zone.split("/").pop().replace(/_/g, " "),
          countries: p[0].split(",").map(function(c) { return root.countryNames[c] || c })
        })
      })
      root.zoneIndex = out
    }
  }

  // Short names people actually type, mapped to tzdata's country names.
  readonly property var countryAliases: ({
    "usa": "united states", "us": "united states", "america": "united states",
    "uk": "britain", "england": "britain", "scotland": "britain", "wales": "britain",
    "uae": "united arab emirates", "holland": "netherlands", "korea": "korea (south)"
  })

  function search(q) {
    q = String(q || "").trim().toLowerCase()
    if (q.length < 2) return []
    var alias = countryAliases[q]
    if (alias) q = alias
    var taken = {}
    cities.forEach(function(c) { taken[c.zone] = true })
    var hits = []
    for (var i = 0; i < zoneIndex.length; i++) {
      var z = zoneIndex[i]
      if (taken[z.zone]) continue
      var city = z.city.toLowerCase(), rank = -1, country = z.countries[0]
      if (city.indexOf(q) === 0) rank = 0
      else {
        for (var k = 0; k < z.countries.length; k++)
          if (z.countries[k].toLowerCase().indexOf(q) === 0) { rank = 1; country = z.countries[k]; break }
        // Mid-word matches only for longer queries: "usa" inside "Jerusalem"
        // is noise, "angeles" inside "Los Angeles" is not.
        if (rank < 0 && q.length >= 4 && (city.indexOf(q) > 0 || z.zone.toLowerCase().indexOf(q) >= 0)) rank = 2
      }
      if (rank >= 0) hits.push({ zone: z.zone, city: z.city, country: country, rank: rank })
    }
    hits.sort(function(a, b) { return a.rank - b.rank || a.city.localeCompare(b.city) })
    return hits.slice(0, 6)
  }
  property var matches: []

  // ------------------------------------------------------------- editing
  function startAdd() {
    adding = true
    Qt.callLater(function() { cityField.text = ""; cityField.forceActiveFocus() })
  }
  function cancelAdd() {
    if (!adding) return
    adding = false
    matches = []
    if (focusReturn) Qt.callLater(function() { root.focusReturn.forceActiveFocus() })
  }
  function addCity(hit) {
    // A country search names the city with its country ("Rome, Italy"),
    // because that is how you were thinking of it.
    var viaCountry = hit.rank === 1
    var entry = {
      zone: hit.zone,
      label: hit.city.replace(/[^A-Za-z]/g, "").substr(0, 3).toUpperCase(),
      name: viaCountry ? hit.city + ", " + hit.country : hit.city
    }
    citiesEdited(cities.concat([entry]))
    cancelAdd()
  }
  function removeCity(zone) {
    citiesEdited(cities.filter(function(c) { return c.zone !== zone }))
  }

  // -------------------------------------------------------------- layout
  Item {
    width: parent.width
    height: header.implicitHeight + Style.space(4)

    Text {
      id: header
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: "WORLD CLOCK"
      color: Qt.darker(root.foreground, 1.4)
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      font.letterSpacing: 1
    }

    PanelActionButton {
      anchors.right: parent.right
      anchors.rightMargin: -Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      iconText: root.adding ? "󰅖" : "󰐕"   // md-close / md-plus
      tooltipText: root.adding ? "Cancel" : "Add a city"
      foreground: root.foreground
      fontFamily: root.fontFamily
      onClicked: root.adding ? root.cancelAdd() : root.startAdd()
    }
  }

  // Search box and its matches.
  Column {
    visible: root.adding
    width: parent.width
    spacing: Style.space(4)

    TextField {
      id: cityField
      width: parent.width
      placeholderText: "City or country…"
      foreground: root.foreground
      font.family: root.fontFamily
      onTextChanged: root.matches = root.search(text)
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) { root.cancelAdd(); event.accepted = true }
        else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.matches.length > 0) {
          root.addCity(root.matches[0]); event.accepted = true
        }
      }
    }

    Repeater {
      model: root.matches
      Rectangle {
        required property var modelData
        required property int index
        width: parent.width
        height: hitLabel.implicitHeight + Style.space(10)
        radius: Style.cornerRadius
        color: hitMouse.containsMouse || index === 0 ? Qt.alpha(root.foreground, 0.08) : "transparent"

        Text {
          id: hitLabel
          anchors.left: parent.left
          anchors.leftMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.city + "  ·  " + modelData.country
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
        Text {
          anchors.right: parent.right
          anchors.rightMargin: Style.space(8)
          anchors.verticalCenter: parent.verticalCenter
          text: modelData.zone
          color: root.foreground
          opacity: 0.45
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
        MouseArea {
          id: hitMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.addCity(modelData)
        }
      }
    }

    Text {
      visible: cityField.text.trim().length >= 2 && root.matches.length === 0
      text: "No match. Try a bigger city nearby, or the country."
      color: root.foreground
      opacity: 0.5
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }
  }

  Repeater {
    model: root.cities

    Item {
      id: row
      required property var modelData
      readonly property string zone: String(modelData.zone)
      readonly property bool here: zone === root.localZone
      width: root.width
      implicitHeight: Math.max(info.implicitHeight, timeLabel.implicitHeight) + Style.space(4)

      HoverHandler { id: rowHover }

      Column {
        id: info
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.spacing.labelGap

        Text {
          text: (root.isDay(row.zone) ? "󰖙  " : "󰖔  ") + (row.modelData.name || row.zone.split("/").pop().replace(/_/g, " "))
                + (row.here ? "  · here" : "")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: row.here
        }
        Text {
          text: root.dateText(row.zone) + "  ·  "
                + (row.here ? (root.zoneInfo[row.zone] ? root.zoneInfo[row.zone].abbr : "") : root.diffText(row.zone))
          color: root.foreground
          opacity: 0.6
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      Text {
        id: timeLabel
        anchors.right: removeButton.visible ? removeButton.left : parent.right
        anchors.rightMargin: removeButton.visible ? Style.space(4) : 0
        anchors.verticalCenter: parent.verticalCenter
        text: root.timeText(row.zone)
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.title
        font.bold: true
      }

      PanelActionButton {
        id: removeButton
        visible: rowHover.hovered
        anchors.right: parent.right
        anchors.rightMargin: -Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        iconText: "󰅖"
        tooltipText: "Remove " + (row.modelData.name || row.zone)
        foreground: root.foreground
        fontFamily: root.fontFamily
        onClicked: root.removeCity(row.zone)
      }
    }
  }

  Text {
    visible: root.cities.length === 0 && !root.adding
    text: "No cities yet. Press + to add one."
    color: root.foreground
    opacity: 0.5
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
  }
}
