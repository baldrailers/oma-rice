.pragma library

function formatNumber(v) {
  if (!isFinite(v)) return String(v)
  if (Math.abs(v) >= 1e15 || (Math.abs(v) < 1e-6 && v !== 0)) return v.toExponential(6).replace(/\.?0+e/, "e")
  var rounded = Math.round(v * 1e10) / 1e10
  var parts = String(rounded).split(".")
  parts[0] = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",")
  return parts.join(".")
}

// Returns { ok, value, display } or { ok: false }.

// ---------------------------------------------------------------------------
// Conversions: "5 km in mi", "72f to c", "100 usd to php", "$20 in eur".
// Units convert through a base unit per kind; currencies through USD rates.
// ---------------------------------------------------------------------------

function unitTable() {
  var kinds = {
    length: { m: 1, mm: 0.001, cm: 0.01, km: 1000, "in": 0.0254, ft: 0.3048, yd: 0.9144, mi: 1609.344, nmi: 1852 },
    mass: { kg: 1, mg: 1e-6, g: 0.001, t: 1000, oz: 0.028349523125, lb: 0.45359237, st: 6.35029318 },
    volume: { l: 1, ml: 0.001, cl: 0.01, dl: 0.1, tsp: 0.00492892159375, tbsp: 0.01478676478125,
              floz: 0.0295735295625, cup: 0.2365882365, pt: 0.473176473, qt: 0.946352946, gal: 3.785411784 },
    area: { m2: 1, cm2: 1e-4, km2: 1e6, ha: 1e4, acre: 4046.8564224, ft2: 0.09290304, mi2: 2589988.110336 },
    speed: { "m/s": 1, "km/h": 0.2777777777777778, mph: 0.44704, kn: 0.5144444444444445 },
    data: { b: 1, bit: 0.125, kb: 1e3, mb: 1e6, gb: 1e9, tb: 1e12, kib: 1024, mib: 1048576, gib: 1073741824, tib: 1099511627776 },
    time: { s: 1, ms: 0.001, min: 60, h: 3600, d: 86400, wk: 604800, yr: 31557600 }
  }
  var aliases = {
    meter: "m", meters: "m", metre: "m", metres: "m", millimeter: "mm", millimeters: "mm", centimeter: "cm",
    centimeters: "cm", kilometer: "km", kilometers: "km", kms: "km", inch: "in", inches: "in", "\"": "in",
    foot: "ft", feet: "ft", "'": "ft", yard: "yd", yards: "yd", yds: "yd", mile: "mi", miles: "mi",
    gram: "g", grams: "g", kilo: "kg", kilos: "kg", kilogram: "kg", kilograms: "kg", kgs: "kg", ton: "t",
    tons: "t", tonne: "t", tonnes: "t", ounce: "oz", ounces: "oz", pound: "lb", pounds: "lb", lbs: "lb",
    stone: "st", liter: "l", liters: "l", litre: "l", litres: "l", milliliter: "ml", milliliters: "ml",
    teaspoon: "tsp", teaspoons: "tsp", tablespoon: "tbsp", tablespoons: "tbsp", "fl oz": "floz", cups: "cup",
    pint: "pt", pints: "pt", quart: "qt", quarts: "qt", gallon: "gal", gallons: "gal",
    sqm: "m2", sqkm: "km2", hectare: "ha", hectares: "ha", acres: "acre", sqft: "ft2", sqmi: "mi2",
    mps: "m/s", kmh: "km/h", kph: "km/h", "km/hr": "km/h", knot: "kn", knots: "kn", kt: "kn",
    byte: "b", bytes: "b", bits: "bit", kilobyte: "kb", megabyte: "mb", gigabyte: "gb", terabyte: "tb",
    sec: "s", secs: "s", second: "s", seconds: "s", millisecond: "ms", milliseconds: "ms", mins: "min",
    minute: "min", minutes: "min", hr: "h", hrs: "h", hour: "h", hours: "h", day: "d", days: "d",
    week: "wk", weeks: "wk", year: "yr", years: "yr",
    c: "°c", celsius: "°c", f: "°f", fahrenheit: "°f", k: "°k", kelvin: "°k"
  }
  return { kinds: kinds, aliases: aliases }
}

var UNITS = unitTable()
var CURRENCY_WORDS = { "$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₱": "PHP", "₹": "INR", "₩": "KRW",
                       dollar: "USD", dollars: "USD", euro: "EUR", euros: "EUR", peso: "PHP", pesos: "PHP",
                       yen: "JPY", rupee: "INR", rupees: "INR" }

var UNIT_LABELS = { b: "B", kb: "kB", mb: "MB", gb: "GB", tb: "TB", kib: "KiB", mib: "MiB", gib: "GiB", tib: "TiB",
                    m2: "m²", cm2: "cm²", km2: "km²", ft2: "ft²", mi2: "mi²", l: "L", ml: "mL", cl: "cL", dl: "dL", floz: "fl oz" }

function normalizeUnit(token) {
  var t = String(token || "").toLowerCase().replace(/²/g, "2").replace(/^°/, "").trim()
  if (UNITS.aliases[t]) return UNITS.aliases[t]
  if (t === "c" || t === "f" || t === "k") return "°" + t
  return t
}

function unitKind(unit) {
  if (unit === "°c" || unit === "°f" || unit === "°k") return "temperature"
  for (var kind in UNITS.kinds) if (UNITS.kinds[kind].hasOwnProperty(unit)) return kind
  return ""
}

function toKelvin(v, u) { return u === "°c" ? v + 273.15 : (u === "°f" ? (v - 32) * 5 / 9 + 273.15 : v) }
function fromKelvin(v, u) { return u === "°c" ? v - 273.15 : (u === "°f" ? (v - 273.15) * 9 / 5 + 32 : v) }

function currencyCode(token, rates) {
  var t = String(token || "").trim()
  var word = CURRENCY_WORDS[t.toLowerCase()] || CURRENCY_WORDS[t]
  if (word) return rates && rates[word] ? word : ""
  var code = t.toUpperCase()
  return /^[A-Z]{3}$/.test(code) && rates && rates[code] ? code : ""
}

function roundNice(v, decimals) {
  var abs = Math.abs(v)
  var places = decimals !== undefined ? decimals : (abs >= 100 ? 2 : (abs >= 1 ? 4 : 6))
  var f = Math.pow(10, places)
  return Math.round(v * f) / f
}

// Returns { value, display, detail } or null. `rates` is units per 1 USD.
function parseConversion(text, rates) {
  var s = String(text || "").trim()
  var m = /^([$€£¥₱₹₩])?\s*(-?[\d][\d,]*(?:\.\d+)?)\s*([^\s\d][^\s]*(?:\s(?:oz|ft|in))?)?\s+(?:to|in|into|as|=)\s+([^\s]+(?:\s(?:oz))?)$/i.exec(s)
  if (!m) return null
  var amount = parseFloat(m[2].replace(/,/g, ""))
  if (isNaN(amount)) return null
  var fromTok = m[1] || m[3] || ""
  var toTok = m[4]
  // Currency first: "$20", "100 usd", "100 pesos".
  var fromCur = currencyCode(fromTok, rates), toCur = currencyCode(toTok, rates)
  if (fromCur && toCur) {
    var converted = amount / rates[fromCur] * rates[toCur]
    var rate = rates[toCur] / rates[fromCur]
    return {
      value: String(roundNice(converted, 2)),
      display: formatNumber(roundNice(converted, 2)) + " " + toCur,
      detail: formatNumber(amount) + " " + fromCur + "  ·  1 " + fromCur + " = " + formatNumber(roundNice(rate)) + " " + toCur
    }
  }
  var from = normalizeUnit(fromTok), to = normalizeUnit(toTok)
  var kind = unitKind(from)
  if (!kind || kind !== unitKind(to)) return null
  var result
  if (kind === "temperature") result = fromKelvin(toKelvin(amount, from), to)
  else result = amount * UNITS.kinds[kind][from] / UNITS.kinds[kind][to]
  var shown = roundNice(result, kind === "temperature" ? 1 : undefined)
  var label = function(u) {
    if (u.charAt(0) === "°") return u === "°k" ? "K" : "°" + u.charAt(1).toUpperCase()
    return UNIT_LABELS[u] || u
  }
  return { value: String(shown), display: formatNumber(shown) + " " + label(to), detail: formatNumber(amount) + " " + label(from) + "  ·  " + kind }
}
