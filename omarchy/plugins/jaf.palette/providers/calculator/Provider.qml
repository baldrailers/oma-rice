import QtQuick
import "Calc.js" as Calc

// Arithmetic: "=2^10", or plain "3.5*12" pinned on top of a search. Enter
// copies the result.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  function calcRow(expression, pinned) {
    var result = Calc.calculate(expression)
    if (!result.ok) return null
    return {
      key: "", label: "= " + result.display, detail: expression + "  ·  Enter copies the result", keywords: "",
      icon: "", tag: "Copy", value: result.value, pinned: pinned
    }
  }

  function query(q, ctx) {
    if (ctx.mode === "prefix") { var r = provider.calcRow(q, false); return r ? [r] : [] }
    if (!Calc.looksLikeMath(q)) return null
    var row = provider.calcRow(q, true)
    return row ? [row] : null
  }

  function emptyText() { return "Type an expression, e.g. 3.5 * 12" }

  function actions(row) {
    return [
      { label: "Copy result", icon: "", run: function() { provider.palette.copy(row.value, "Copied " + row.value) } },
      { label: "Paste result", icon: "", run: function() { provider.palette.paste(row.value) } }
    ]
  }
}
