// Weather data for the widget, made once however many screens show it.
//
// Open-Meteo every 30 minutes for the location Omarchy's weather panel uses:
// its weather.json, or geo.omarchy.org when none is set. That lookup also gives
// the country, which picks the unit the way the panel does (Fahrenheit in the
// US, Liberia and Myanmar, else Celsius; the locale when the country is
// unknown). Fetched in Celsius; temp() converts for display. Responses are
// size-capped and validated; a failed refresh keeps the last good report.
//
// Both sources are asked, and combined the way Omarchy's weather panel does,
// so the widget agrees with the bar: current conditions from wttr.in (else
// Open-Meteo's), today's high/low and the next days from Open-Meteo (else
// wttr.in's, which has two). Either one alone is enough. Seen 2026-11-18:
// from the T14's ISP, api.open-meteo.com accepted the connection and never
// answered the TLS handshake while wttr.in was fine. When neither answers it
// tries again in 2 minutes rather than waiting out the 30.
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

Item {
  id: src
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""          // the provider's folder

  // { ok, failed, place, temp, code, isDay, max, min, days: [{ date, code, max, min }] }
  property var report: null
  property var detected: null
  property string country: ""
  readonly property bool imperial: country !== ""
    ? ["US", "LR", "MM"].indexOf(country) >= 0
    : Qt.locale(I18n.formatLocale).measurementSystem === Locale.ImperialUSSystem
  function temp(c) { return imperial ? c * 9 / 5 + 32 : c }

  FileView {
    id: locationFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: src.fetch()
  }

  function configured() {
    try {
      var data = JSON.parse(locationFile.text() || "{}")
      var lat = parseFloat(data.latitude), lon = parseFloat(data.longitude)
      if (!isNaN(lat) && !isNaN(lon)) return { name: String(data.name || "").slice(0, 80), latitude: lat, longitude: lon }
    } catch (e) {}
    return null
  }
  function location() { return configured() || detected }

  function fetch() {
    if (weatherProc.running || wttrProc.running) return
    var loc = location()
    if ((!loc || country === "") && !geoProc.running) geoProc.running = true
    if (!loc) return
    pending = 2
    omReport = null
    wttrReport = null
    wttrProc.command = ["curl", "-fsS", "--max-time", "10", "--max-filesize", "262144",
      "https://wttr.in/" + encodeURIComponent(loc.latitude.toFixed(4) + "," + loc.longitude.toFixed(4)) + "?format=j1"]
    wttrProc.running = true
    weatherProc.place = loc.name
    weatherProc.command = ["curl", "-fsS", "--max-time", "8", "--max-filesize", "65536",
      "https://api.open-meteo.com/v1/forecast"
      + "?latitude=" + encodeURIComponent(String(loc.latitude))
      + "&longitude=" + encodeURIComponent(String(loc.longitude))
      + "&current=temperature_2m,weather_code,is_day"
      + "&daily=weather_code,temperature_2m_max,temperature_2m_min"
      + "&forecast_days=5&timezone=auto"]
    weatherProc.running = true
  }

  Process {
    id: geoProc
    command: ["curl", "-fsS", "--max-time", "5", "--max-filesize", "4096", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          var data = JSON.parse(text)
          if (/^[A-Z]{2}$/.test(String(data.country || ""))) src.country = String(data.country)
          var lat = parseFloat(data.latitude), lon = parseFloat(data.longitude)
          if (!isNaN(lat) && !isNaN(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180) {
            var had = src.location() !== null
            src.detected = { name: String(data.name || "").slice(0, 80), latitude: lat, longitude: lon }
            if (!had) src.fetch()
            return
          }
        } catch (e) {}
        if (src.location() === null) src.failedFetch()
      }
    }
  }

  // This round's answers, combined once both are in.
  property int pending: 0
  property var omReport: null
  property var wttrReport: null

  Process {
    id: weatherProc
    property string place: ""
    stdout: StdioCollector {
      onStreamFinished: { src.omReport = src.parse(text, weatherProc.place); src.settle() }
    }
  }

  Process {
    id: wttrProc
    stdout: StdioCollector {
      onStreamFinished: { src.wttrReport = src.parseWttr(text, weatherProc.place); src.settle() }
    }
  }

  function settle() {
    if (--pending > 0) return
    var om = omReport && omReport.ok ? omReport : null
    var wt = wttrReport && wttrReport.ok ? wttrReport : null
    if (!om && !wt) { failedFetch(); return }
    var now = wt || om, daily = om || wt
    report = {
      ok: true, place: now.place,
      temp: now.temp, code: now.code, isDay: om ? om.isDay : now.isDay,
      max: daily.max, min: daily.min, days: daily.days
    }
  }

  // Keep the last good report on screen; with none, say so. Try again soon.
  function failedFetch() {
    if (!src.report || !src.report.ok) src.report = { ok: false, failed: true }
    retry.restart()
  }

  Timer {
    id: retry
    interval: 2 * 60 * 1000
    onTriggered: src.fetch()
  }

  // wttr.in's own condition codes, as the WMO codes the rest of this uses.
  function wmoFromWttr(code) {
    var c = Number(code)
    if (c === 113) return 0
    if (c === 116) return 2
    if (c === 119 || c === 122) return 3
    if (c === 143 || c === 248 || c === 260) return 45
    if (c === 263 || c === 266 || c === 281 || c === 284) return 51
    if (c === 176 || c === 293 || c === 296 || c === 353) return 61
    if ([299, 302, 305, 308, 356, 359, 311, 314, 317, 320, 350, 362, 365, 374, 377, 182, 185].indexOf(c) >= 0) return 63
    if ([179, 227, 230, 323, 326, 329, 332, 335, 338, 368, 371].indexOf(c) >= 0) return 71
    if (c === 200 || (c >= 386 && c <= 395)) return 95
    return 3
  }

  function parseWttr(raw, place) {
    try {
      if (String(raw).length > 262144) throw "too large"
      var data = JSON.parse(raw)
      var cur = (data.current_condition || [])[0] || {}
      var weather = Array.isArray(data.weather) ? data.weather : []
      var noon = function (day) {
        var hours = Array.isArray(day.hourly) ? day.hourly : []
        for (var i = 0; i < hours.length; ++i) if (String(hours[i].time) === "1200") return wmoFromWttr(hours[i].weatherCode)
        return hours.length ? wmoFromWttr(hours[0].weatherCode) : 3
      }
      var days = []
      for (var i = 1; i < weather.length && days.length < 4; ++i) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(String(weather[i].date))) continue
        days.push({ date: String(weather[i].date), code: noon(weather[i]), max: num(weather[i].maxtempC), min: num(weather[i].mintempC) })
      }
      if (isNaN(num(cur.temp_C))) throw "no current temperature"
      var hour = new Date().getHours()
      return {
        ok: true, place: String(place || ""),
        temp: num(cur.temp_C), code: wmoFromWttr(cur.weatherCode), isDay: hour >= 6 && hour < 18,
        max: num((weather[0] || {}).maxtempC), min: num((weather[0] || {}).mintempC),
        days: days
      }
    } catch (e) {
      return { ok: false, failed: true }
    }
  }

  function num(v) { var n = Number(v); return isFinite(n) ? n : NaN }

  function parse(raw, place) {
    try {
      if (String(raw).length > 65536) throw "too large"
      var data = JSON.parse(raw)
      var cur = data.current || {}, daily = data.daily || {}
      var dates = Array.isArray(daily.time) ? daily.time : []
      var days = []
      for (var i = 1; i < dates.length && days.length < 4; ++i) {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(String(dates[i]))) continue
        days.push({ date: String(dates[i]), code: num(daily.weather_code[i]), max: num(daily.temperature_2m_max[i]), min: num(daily.temperature_2m_min[i]) })
      }
      if (isNaN(num(cur.temperature_2m))) throw "no current temperature"
      return {
        ok: true, place: String(place || ""),
        temp: num(cur.temperature_2m), code: num(cur.weather_code), isDay: Number(cur.is_day) !== 0,
        max: num((daily.temperature_2m_max || [])[0]), min: num((daily.temperature_2m_min || [])[0]),
        days: days
      }
    } catch (e) {
      return { ok: false, failed: true }
    }
  }

  Timer {
    interval: 30 * 60 * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: src.fetch()
  }

  // Omarchy's weather glyphs (its Model.js), keyed by WMO code.
  function icon(code, night) {
    var c = Number(code)
    if (c === 0) return night ? "" : ""
    if (c === 1 || c === 2) return night ? "" : ""
    if (c === 45 || c === 48) return night ? "" : ""
    if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return ""
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return ""
    if (c >= 95) return ""
    return ""
  }

  // The i18n key for a WMO code's condition.
  function conditionKey(code) {
    var c = Number(code)
    if (c === 0) return "wmo.clear"
    if (c === 1) return "wmo.mainlyClear"
    if (c === 2) return "wmo.partlyCloudy"
    if (c === 45 || c === 48) return "wmo.fog"
    if (c >= 51 && c <= 57) return "wmo.drizzle"
    if (c >= 61 && c <= 67) return "wmo.rain"
    if (c >= 80 && c <= 82) return "wmo.showers"
    if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "wmo.snow"
    if (c >= 95) return "wmo.thunder"
    return "wmo.overcast"
  }
}
