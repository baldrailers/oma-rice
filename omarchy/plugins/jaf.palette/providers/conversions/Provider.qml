import Quickshell
import Quickshell.Io
import QtQuick
import "Convert.js" as Convert

// Conversions pinned on top of a search: "5 km in mi", "72f to c",
// "100 usd to php". Currency rates come from open.er-api.com (free, no key),
// cached for a day.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rates: ({})
  property real ratesUpdated: 0
  readonly property string ratesPath: provider.palette.cacheDir + "/rates.json"

  function query(q, ctx) {
    if (ctx.mode !== "all") return null
    var c = Convert.parseConversion(q, provider.rates)
    if (!c) return null
    var isCurrency = /[A-Z]{3}$/.test(c.display)
    var updated = isCurrency && provider.ratesUpdated ? "  ·  rates of " + new Date(provider.ratesUpdated * 1000).toDateString().substring(4, 10) : ""
    return [{
      key: "", label: "= " + c.display, detail: c.detail + updated, keywords: "",
      icon: isCurrency ? "" : "", tag: "Copy", value: c.value, display: c.display, pinned: true
    }]
  }

  function actions(row) {
    var pal = provider.palette
    return [
      { label: "Copy " + row.value, icon: "", run: function() { pal.copy(row.value, "Copied " + row.value) } },
      { label: "Copy “" + row.display + "”", icon: "", run: function() { pal.copy(row.display, "Copied " + row.display) } },
      { label: "Paste " + row.value, icon: "", run: function() { pal.paste(row.value) } }
    ]
  }

  function loadRates(raw) {
    var data = {}
    try { data = JSON.parse(raw) } catch (e) { data = {} }
    provider.rates = data.rates || {}
    provider.ratesUpdated = data.time_last_update_unix || 0
    // Older than a day (or missing): fetch fresh ones in the background.
    if (!provider.ratesUpdated || Date.now() / 1000 - provider.ratesUpdated > 86400) {
      if (!ratesProc.running) ratesProc.running = true
    }
  }

  FileView {
    id: ratesFile
    path: provider.ratesPath
    printErrors: false
    onLoaded: provider.loadRates(text())
    onLoadFailed: provider.loadRates("{}")
  }

  Process {
    id: ratesProc
    command: ["bash", "-c",
      "f=$1; mkdir -p \"${f%/*}\"; t=$(mktemp \"$f.XXXXXX\") && curl -fsS --max-time 10 https://open.er-api.com/v6/latest/USD -o \"$t\" " +
      "&& grep -q '\"result\":\"success\"' \"$t\" && mv \"$t\" \"$f\" || rm -f \"$t\"",
      "bash", provider.ratesPath]
    // The new file arrives by rename; read it again.
    onExited: ratesFile.reload()
  }
}
