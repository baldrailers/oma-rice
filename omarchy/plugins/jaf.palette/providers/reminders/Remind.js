.pragma library

// ---------------------------------------------------------------------------
// Reminders in plain words: "remind 15 pickup Jack", "remind me in 1h30m to
// stretch", "remind me to call mom at 3pm", "timer 25m", "in 20m check oven".
// ---------------------------------------------------------------------------

var DURATION_UNITS = { h: 3600, hr: 3600, hrs: 3600, hour: 3600, hours: 3600,
                       m: 60, min: 60, mins: 60, minute: 60, minutes: 60,
                       s: 1, sec: 1, secs: 1, second: 1, seconds: 1 }

// "15", "15m", "1h30m", "1.5 hours", "90s" → whole minutes (at least 1), or -1.
function parseDuration(text) {
  var s = String(text || "").toLowerCase().trim()
  if (!s) return -1
  var re = /(\d+(?:\.\d+)?)\s*([a-z]*)\s*/g
  var total = 0, consumed = 0, m
  while ((m = re.exec(s)) !== null && m[0].length > 0) {
    if (m.index !== consumed) return -1
    var unit = m[2] ? DURATION_UNITS[m[2]] : 60
    if (!unit) return -1
    total += parseFloat(m[1]) * unit
    consumed = m.index + m[0].length
  }
  if (consumed !== s.length || total <= 0) return -1
  return Math.max(1, Math.ceil(total / 60))
}

// "3pm", "15:30", "9:05am" → minutes from now to its next occurrence, or -1.
function parseClock(text, now) {
  var m = /^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/i.exec(String(text || "").trim())
  if (!m) return -1
  var hour = parseInt(m[1], 10), minute = m[2] ? parseInt(m[2], 10) : 0
  var suffix = (m[3] || "").toLowerCase()
  if (!m[2] && !suffix) return -1          // a bare "3" is a duration, not a time
  if (minute > 59 || hour > 23 || (suffix && (hour < 1 || hour > 12))) return -1
  if (suffix === "pm" && hour < 12) hour += 12
  if (suffix === "am" && hour === 12) hour = 0
  var at = new Date(now)
  at.setHours(hour, minute, 0, 0)
  if (at.getTime() <= now) at.setDate(at.getDate() + 1)
  return Math.max(1, Math.ceil((at.getTime() - now) / 60000))
}

function capitalize(text) {
  var t = String(text || "").trim()
  return t ? t.charAt(0).toUpperCase() + t.substring(1) : ""
}

// Returns { minutes, message } or null.
function parseReminder(text, now) {
  var s = String(text || "").trim()
  var lead = "(?:remind(?:\\s+me)?|reminder)"
  var when = "(\\d[\\d.]*\\s*[a-z]*(?:\\s*\\d[\\d.]*\\s*[a-z]*)*)"
  var clock = "(\\d{1,2}(?::\\d{2})?\\s*(?:am|pm)?)"
  var tries = [
    { re: new RegExp("^" + lead + "\\s+(?:in\\s+)?" + when + "(?:\\s+(?:to\\s+)?(.*))?$", "i"), kind: "dur", w: 1, msg: 2 },
    { re: new RegExp("^" + lead + "\\s+at\\s+" + clock + "(?:\\s+(?:to\\s+)?(.*))?$", "i"), kind: "clock", w: 1, msg: 2 },
    { re: new RegExp("^" + lead + "\\s+(?:to\\s+)?(.+?)\\s+in\\s+" + when + "$", "i"), kind: "dur", w: 2, msg: 1 },
    { re: new RegExp("^" + lead + "\\s+(?:to\\s+)?(.+?)\\s+at\\s+" + clock + "$", "i"), kind: "clock", w: 2, msg: 1 },
    { re: new RegExp("^timer\\s+" + when + "(?:\\s+(.*))?$", "i"), kind: "dur", w: 1, msg: 2, timer: true },
    { re: new RegExp("^in\\s+" + when + "\\s+(?:to\\s+)?(.+)$", "i"), kind: "dur", w: 1, msg: 2 }
  ]
  for (var i = 0; i < tries.length; i++) {
    var m = tries[i].re.exec(s)
    if (!m) continue
    // The duration pattern is greedy about trailing words ("15 pickup"), so
    // peel words off its end until what remains parses.
    var w = m[tries[i].w], msg = m[tries[i].msg] || ""
    var minutes = -1
    if (tries[i].kind === "clock") minutes = parseClock(w, now)
    else {
      var parts = w.split(/\s+/)
      while (parts.length > 0) {
        minutes = parseDuration(parts.join(" "))
        if (minutes > 0) break
        msg = parts.pop() + (msg ? " " + msg : "")
      }
    }
    if (minutes <= 0) continue
    msg = capitalize(msg.replace(/^to\s+/i, ""))
    if (!msg) msg = tries[i].timer ? minutes + " min timer" : ""
    return { minutes: minutes, message: msg }
  }
  return null
}

function describeMinutes(minutes) {
  var h = Math.floor(minutes / 60), m = minutes % 60
  if (h && m) return h + " h " + m + " min"
  if (h) return h + (h === 1 ? " hour" : " hours")
  return m + " min"
}
