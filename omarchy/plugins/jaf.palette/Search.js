.pragma library

// The palette core's pure helpers: matching and ranking, the pick history,
// highlighting, and code colouring for the preview. Nothing here touches QML,
// so every provider's rows score alike.

// ---------------------------------------------------------------------------
// Matching
// ---------------------------------------------------------------------------

// Whitespace and ASCII punctuation separate words; other letters (é, ñ,
// emoji) stay part of them.
var SEPARATORS = /[\s!-\/:-@\[-`{-~]+/

function words(text) {
  return String(text || "")
    .replace(/([a-z0-9])([A-Z])/g, "$1 $2")
    .toLowerCase()
    .split(SEPARATORS)
    .filter(function(w) { return w })
}

// Characters of `term` appear in order in `text`, starting at the beginning
// of a word and without straying far ("frfx" → Firefox, but not "chr" →
// "switCH to gRoup"). Returns -1 when they don't.
function subsequenceScore(term, text) {
  for (var start = 0; start < text.length; start++) {
    if (text.charAt(start) !== term.charAt(0)) continue
    if (start > 0 && /[a-z0-9]/.test(text.charAt(start - 1))) continue
    var t = 1, gaps = 0, last = start
    for (var i = start + 1; i < text.length && t < term.length; i++) {
      if (text.charAt(i) === term.charAt(t)) {
        gaps += i - last - 1
        last = i
        t++
      }
    }
    if (t === term.length && gaps <= term.length * 2) return Math.max(1, 200 - gaps * 10)
  }
  return -1
}

// How well one search term matches a row. Label hits beat keyword hits;
// keywords (aliases, descriptions, the window title) still count.
function termScore(term, row) {
  var label = row.labelLower
  if (label === term) return 1000
  if (label.indexOf(term) === 0) return 900 - Math.min(label.length, 100)
  var labelWords = row.labelWords
  for (var i = 0; i < labelWords.length; i++)
    if (labelWords[i].indexOf(term) === 0) return 800 - i * 10
  var at = label.indexOf(term)
  if (at >= 0) return 650 - at
  if (term.length >= 2 && term.length <= 6 && row.acronym.indexOf(term) === 0) return 600
  for (var j = 0; j < row.keywordWords.length; j++)
    if (row.keywordWords[j].indexOf(term) === 0) return 450
  if (term.length >= 3) {
    var fuzzy = subsequenceScore(term, label)
    if (fuzzy > 0) return fuzzy
  }
  return -1
}

// Every term must match; the row's score is the weakest term's score, so a
// two-word query can't ride on one strong word.
function matchScore(query, row) {
  // Split like words() so "palette-probe" finds a title split the same way.
  var terms = String(query || "").toLowerCase().split(SEPARATORS)
  var worst = Infinity
  for (var i = 0; i < terms.length; i++) {
    if (!terms[i]) continue
    var s = termScore(terms[i], row)
    if (s < 0) return -1
    worst = Math.min(worst, s)
  }
  return worst === Infinity ? 0 : worst
}

// Precomputes the lowercase text a row is matched on.
function indexRow(row) {
  var lw = words(row.label)
  row.labelLower = String(row.label || "").toLowerCase()
  row.labelWords = lw
  row.acronym = lw.map(function(w) { return w.charAt(0) }).join("")
  row.keywordWords = words(row.keywords)
  return row
}

// ---------------------------------------------------------------------------
// History: how often and how recently each row was picked, and which rows a
// given query led to. Stored as JSON in the plugin's state file.
// ---------------------------------------------------------------------------

var HALF_LIFE_DAYS = 14

function emptyHistory() {
  return { version: 1, items: {}, queries: {} }
}

function parseHistory(raw) {
  try {
    var h = JSON.parse(raw)
    if (h && h.items && h.queries) return h
  } catch (e) { }
  return emptyHistory()
}

function decayedCount(item, now) {
  if (!item) return 0
  var days = (now - (item.last || 0)) / 86400000
  return (item.count || 0) * Math.pow(0.5, Math.max(0, days) / HALF_LIFE_DAYS)
}

// Boost added to a row's match score. Frequency/recency counts a little;
// having picked this exact row for this exact query counts a lot.
function historyBoost(history, key, query, now) {
  var boost = Math.min(160, 50 * Math.log(1 + decayedCount(history.items[key], now)) / Math.LN2)
  var q = String(query || "").toLowerCase().trim()
  if (q) {
    var picks = history.queries[q]
    if (picks && picks[key]) boost += Math.min(500, 250 * picks[key])
  }
  return boost
}

function recordPick(history, key, label, query, now) {
  var next = JSON.parse(JSON.stringify(history || emptyHistory()))
  var item = next.items[key] || { count: 0 }
  item.count = decayedCount(item, now) + 1
  item.last = now
  item.label = label
  next.items[key] = item

  var q = String(query || "").toLowerCase().trim()
  if (q) {
    var picks = next.queries[q] || {}
    picks[key] = (picks[key] || 0) + 1
    next.queries[q] = picks
  }

  // Keep the file small: drop the faintest items and the oldest queries.
  var keys = Object.keys(next.items)
  if (keys.length > 400) {
    keys.sort(function(a, b) { return decayedCount(next.items[b], now) - decayedCount(next.items[a], now) })
    for (var i = 400; i < keys.length; i++) delete next.items[keys[i]]
  }
  var qs = Object.keys(next.queries)
  if (qs.length > 600) {
    for (var j = 0; j < qs.length - 600; j++) delete next.queries[qs[j]]
  }
  return next
}

// Most-used rows for the empty query, best first.
function recentKeys(history, now, limit) {
  var keys = Object.keys(history.items)
  keys.sort(function(a, b) { return decayedCount(history.items[b], now) - decayedCount(history.items[a], now) })
  return keys.slice(0, limit)
}

// ---------------------------------------------------------------------------
// Highlighting: which characters of a label the query matched, as styled
// text with §O§ / §E§ around each run for the caller to swap for real tags.
// ---------------------------------------------------------------------------

function matchMask(label, query) {
  var text = String(label || "").toLowerCase()
  var mask = []
  for (var z = 0; z < text.length; z++) mask.push(false)
  var terms = String(query || "").toLowerCase().split(SEPARATORS).filter(function(t) { return t })
  for (var i = 0; i < terms.length; i++) {
    var term = terms[i]
    // Prefer an occurrence at the start of a word, then any occurrence.
    var at = -1, from = 0, first = -1
    while ((from = text.indexOf(term, from)) >= 0) {
      if (first < 0) first = from
      if (from === 0 || SEPARATORS.test(text.charAt(from - 1))) { at = from; break }
      from++
    }
    if (at < 0) at = first
    if (at >= 0) {
      for (var k = at; k < at + term.length; k++) mask[k] = true
      continue
    }
    // Acronym: "vs" lights the V and S of Visual Studio.
    var starts = []
    for (var w = 0; w < text.length; w++)
      if (/[a-z0-9]/.test(text.charAt(w)) && (w === 0 || SEPARATORS.test(text.charAt(w - 1)))) starts.push(w)
    var acro = starts.map(function(x) { return text.charAt(x) }).join("")
    if (term.length >= 2 && acro.indexOf(term) === 0) {
      for (var a2 = 0; a2 < term.length; a2++) mask[starts[a2]] = true
      continue
    }
    // Fuzzy: the same word-start subsequence subsequenceScore accepts.
    for (var start = 0; start < text.length; start++) {
      if (text.charAt(start) !== term.charAt(0)) continue
      if (start > 0 && /[a-z0-9]/.test(text.charAt(start - 1))) continue
      var picks = [start], t = 1
      for (var j = start + 1; j < text.length && t < term.length; j++)
        if (text.charAt(j) === term.charAt(t)) { picks.push(j); t++ }
      if (t === term.length) { for (var p = 0; p < picks.length; p++) mask[picks[p]] = true; break }
    }
  }
  return mask
}

function escapeHtml(text) {
  return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
}

function highlightMarkup(label, query) {
  var s = String(label || "")
  var mask = matchMask(s, query)
  var out = "", open = false
  for (var i = 0; i < s.length; i++) {
    if (mask[i] && !open) { out += "§O§"; open = true }
    if (!mask[i] && open) { out += "§E§"; open = false }
    out += escapeHtml(s.charAt(i))
  }
  if (open) out += "§E§"
  return out
}

// ---------------------------------------------------------------------------
// Code highlighting: bat (--theme=ansi) colours code with the 16 terminal
// colours; this turns its escape codes into rich text, with those colours
// taken from the current Omarchy theme.
// ---------------------------------------------------------------------------

var ANSI_KEYS = ["dark_foreground", "red", "green", "yellow", "blue", "magenta", "cyan", "foreground",
                 "muted", "bright_red", "bright_green", "bright_yellow", "bright_blue", "bright_magenta", "bright_cyan", "bright_foreground"]

// The theme's colors.toml values in terminal-colour order, falling back to
// the plain colour, then to the text colour.
function ansiPalette(colors, fallback) {
  return ANSI_KEYS.map(function(key) {
    return colors[key] || colors[key.replace(/^bright_/, "")] || fallback
  })
}

function ansiToRichText(text, palette, fallback) {
  var out = ""
  var fg = null, bold = false, italic = false
  var re = /\x1b\[([\d;]*)m/g
  var last = 0, m
  var src = String(text || "").replace(/\x1b\[[\d;?]*[A-Za-ln-z]/g, "").replace(/\t/g, "    ")
  function emit(chunk) {
    if (!chunk) return
    var piece = escapeHtml(chunk)
    if (bold) piece = "<b>" + piece + "</b>"
    if (italic) piece = "<i>" + piece + "</i>"
    out += "<font color=\"" + (fg || fallback) + "\">" + piece + "</font>"
  }
  while ((m = re.exec(src)) !== null) {
    emit(src.substring(last, m.index))
    last = m.index + m[0].length
    var codes = m[1] === "" ? [0] : m[1].split(";").map(Number)
    for (var i = 0; i < codes.length; i++) {
      var c = codes[i]
      if (c === 0) { fg = null; bold = false; italic = false }
      else if (c === 1) bold = true
      else if (c === 3) italic = true
      else if (c === 22) bold = false
      else if (c === 23) italic = false
      else if (c === 39) fg = null
      else if (c >= 30 && c <= 37) fg = palette[c - 30]
      else if (c >= 90 && c <= 97) fg = palette[c - 90 + 8]
      else if (c === 38 && codes[i + 1] === 5) { var n = codes[i + 2]; fg = n < 16 ? palette[n] : fg; i += 2 }
      else if (c === 38 && codes[i + 1] === 2) i += 4
    }
  }
  emit(src.substring(last))
  return "<pre>" + out + "</pre>"
}

// A guess at the language of pasted text, for bat's --language, or "".
function guessLanguage(text) {
  var t = String(text || "").trim()
  if (t.length < 12 || t.indexOf("\n") < 0 && t.length < 40) return ""
  if (/^#!.*\b(ba|z)?sh\b/.test(t)) return "bash"
  if (/^#!.*python/.test(t)) return "python"
  if (/^[\[{]/.test(t)) { try { JSON.parse(t); return "json" } catch (e) { } }
  if (/^\s*<(!doctype|html|div|span|body|head|svg|template)\b/i.test(t)) return "html"
  if (/^\s*(def |class \w+.*:|import \w+$|from \w+ import |if __name__)/m.test(t)) return "python"
  if (/^\s*(package \w+|func \w+\(|import \()/m.test(t)) return "go"
  if (/^\s*(fn \w+|let mut |use \w+::|impl )/m.test(t)) return "rust"
  if (/^\s*(interface \w+|type \w+ = |export (type|interface) )/m.test(t)) return "typescript"
  if (/^\s*(const |let |function |export |import .* from |async )|=>/m.test(t)) return "javascript"
  if (/^\s*local \w+\s*=|^\s*function .*\)\s*$[\s\S]*^\s*end\b/m.test(t)) return "lua"
  if (/^\s*(SELECT|INSERT|UPDATE|DELETE|CREATE TABLE|WITH)\b/im.test(t)) return "sql"
  if (/^[\w.#:\-\[\]\s,>*]+\{[^}]*:[^}]*;/m.test(t)) return "css"
  if (/^\s*(sudo |cd |ls |git |echo |export \w+=|for \w+ in |if \[|\$ )/m.test(t)) return "bash"
  if (/^\s*[\w-]+:\s.*$/m.test(t) && /^\s*-\s/m.test(t)) return "yaml"
  if (/^\[[\w.]+\]\s*$/m.test(t) && /^\w+\s*=/m.test(t)) return "toml"
  return ""
}
