import Quickshell
import Quickshell.Io
import QtQuick
import "Zones.js" as Zones

// Time zones pinned on top of a search: "3pm new york", "time in tokyo".
// Places come from tzdata (zone1970.tab, iso3166.tab); the answer comes
// from `date`, so the row appears when it lands.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var zoneIndex: []
  property var countryNames: ({})
  property var answer: null
  property string answerQuery: ""

  function query(q, ctx) {
    if (ctx.mode !== "all") return null
    provider.request(q)
    return provider.answer && provider.answerQuery === q ? [provider.answer] : null
  }

  function request(q) {
    var t = Zones.parseTimeQuery(q)
    var zone = t ? Zones.findZone(provider.zoneIndex, t.place) : null
    if (!zone) { provider.answer = null; provider.answerQuery = ""; return }
    if ((provider.answerQuery === q && provider.answer) || (tzProc.running && tzProc.query === q)) return
    tzProc.running = false
    tzProc.query = q
    tzProc.city = zone.city
    tzProc.command = ["bash", "-c",
      "z=$1; t=$2; f='+%-I:%M %p|%a %-d %b|%Z'; " +
      "if [ -z \"$t\" ]; then echo \"NOW|$(TZ=\"$z\" date \"$f\")|$(date '+%-I:%M %p %a')|$(date +%Z)\"; exit; fi; " +
      "d=$(TZ=\"$z\" date +%F); e=$(date -d \"TZ=\\\"$z\\\" $d $t\" +%s 2>/dev/null) || exit 0; " +
      "echo \"AT|$(TZ=\"$z\" date -d @$e \"$f\")|$(date -d @$e '+%-I:%M %p %a')|$(date +%Z)\"",
      "bash", zone.zone, t.time]
    tzProc.running = true
  }

  function load(raw, q, city) {
    var f = String(raw || "").trim().split("|")
    if (f.length < 6) return
    // f: kind, there-time, there-date, there-zone, here-time(+day), here-zone
    var row = f[0] === "NOW"
      ? { label: f[1] + " in " + city, detail: f[2] + "  ·  " + f[3] + "  ·  " + f[4] + " here (" + f[5] + ")", value: f[1] }
      : { label: f[1] + " in " + city + " = " + f[4] + " here", detail: f[2] + " in " + city + " (" + f[3] + ")  ·  your time " + f[5], value: f[4] }
    row.key = ""; row.keywords = ""; row.icon = ""; row.tag = "Copy"; row.display = row.label; row.pinned = true
    provider.answer = row
    provider.answerQuery = q
    provider.palette.update()
  }

  function loadZones() {
    var out = []
    String(zoneTab.text() || "").split("\n").forEach(function(l) {
      if (!l || l.charAt(0) === "#") return
      var p = l.split("\t")
      if (p.length < 3) return
      out.push({ zone: p[2], city: p[2].split("/").pop().replace(/_/g, " "),
                 countries: p[0].split(",").map(function(c) { return provider.countryNames[c] || c }) })
    })
    provider.zoneIndex = out
  }

  function actions(row) {
    var pal = provider.palette
    return [
      { label: "Copy " + row.value, icon: "", run: function() { pal.copy(row.value, "Copied " + row.value) } },
      { label: "Copy “" + row.display + "”", icon: "", run: function() { pal.copy(row.display, "Copied " + row.display) } },
      { label: "Paste " + row.value, icon: "", run: function() { pal.paste(row.value) } }
    ]
  }

  Process {
    id: tzProc
    property string query: ""
    property string city: ""
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text, tzProc.query, tzProc.city)
    }
  }

  FileView {
    path: "/usr/share/zoneinfo/iso3166.tab"
    printErrors: false
    onLoaded: {
      var map = ({})
      String(text()).split("\n").forEach(function(l) {
        if (!l || l.charAt(0) === "#") return
        var p = l.split("\t")
        if (p.length >= 2) map[p[0]] = p[1]
      })
      provider.countryNames = map
      provider.loadZones()   // fills in country names if the zones came first
    }
  }

  FileView {
    id: zoneTab
    path: "/usr/share/zoneinfo/zone1970.tab"
    printErrors: false
    onLoaded: provider.loadZones()
  }
}
