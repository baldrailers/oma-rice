import Quickshell
import Quickshell.Io
import QtQuick
import "Remind.js" as Remind

// Reminders in plain words, pinned on top ("remind 15 pickup Jack",
// "remind me to call mom at 3pm", "timer 25m"), through omarchy reminder.
// Reminders already set are searchable, with "Clear all reminders".
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  property var rows: []

  function refresh() {
    if (!listProc.running) listProc.running = true
  }

  function load(raw) {
    var data = {}
    try { data = JSON.parse(raw) } catch (e) { data = {} }
    var list = Array.isArray(data.reminders) ? data.reminders : []
    var out = list.map(function(r) {
      return { key: "", label: "Reminder: " + r.label, detail: "in " + r.remaining + "  ·  at " + r.atTime,
               keywords: "reminder remind timer", icon: "", tag: "Reminder" }
    })
    if (list.length > 0) out.push({
      key: "", clear: true, label: "Clear all reminders",
      detail: list.length + (list.length === 1 ? " reminder set" : " reminders set"),
      keywords: "reminder remind timer cancel", icon: "", tag: "Reminder"
    })
    provider.rows = out
    provider.palette.update()
  }

  function opened() { refresh() }

  function query(q, ctx) {
    if (ctx.mode !== "all") return null
    var r = Remind.parseReminder(q, Date.now())
    if (!r) return null
    var at = new Date(Date.now() + r.minutes * 60000)
    var hhmm = at.getHours() + ":" + (at.getMinutes() < 10 ? "0" : "") + at.getMinutes()
    return [{
      key: "", isNew: true, label: "Remind me in " + Remind.describeMinutes(r.minutes) + (r.message ? ": " + r.message : ""),
      detail: "at " + hhmm + "  ·  Enter sets it", keywords: "", icon: "", tag: "Remind",
      minutes: r.minutes, message: r.message, pinned: true
    }]
  }

  function actions(row) {
    var pal = provider.palette
    if (row.isNew) return [{ label: "Set reminder", icon: "", run: function() {
      pal.runArgv(["omarchy", "reminder", String(row.minutes)].concat(row.message ? [row.message] : []))
    } }]
    var clear = { label: "Clear all reminders", icon: "", run: function() { pal.runArgv(["omarchy", "reminder", "clear"]) } }
    if (row.clear) return [clear]
    return [{ label: "Show reminders", icon: "", run: function() { pal.runArgv(["omarchy", "reminder", "show"]) } }, clear]
  }

  Component.onCompleted: refresh()

  Process {
    id: listProc
    command: ["omarchy", "reminder", "show", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: provider.load(text)
    }
  }
}
