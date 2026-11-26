import QtQuick

// Web search: "?query", and the last row of every search. The engine is
// "webSearch" in jaf-palette.json (or providers.web.url).
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property string url: provider.settings.url || (provider.palette && provider.palette.config.webSearch) || "https://www.google.com/search?q="

  function webRow(q, fallback) {
    return {
      key: "", label: "Search the web for “" + q + "”", detail: provider.url.replace(/^https?:\/\//, "").split("/")[0],
      keywords: "", icon: "", tag: "Web", query: q, fallback: fallback
    }
  }

  function query(q, ctx) {
    if (ctx.mode === "prefix") return q ? [provider.webRow(q, false)] : []
    return [provider.webRow(q, true)]
  }

  function actions(row) {
    var pal = provider.palette
    var link = provider.url + encodeURIComponent(row.query)
    return [
      { label: "Search", icon: "", run: function() { pal.runArgv(["xdg-open", link]) } },
      { label: "Copy link", icon: "", run: function() { pal.copy(link) } }
    ]
  }
}
