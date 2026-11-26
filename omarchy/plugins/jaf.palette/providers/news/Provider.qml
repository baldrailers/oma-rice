import Quickshell
import Quickshell.Io
import QtQuick

// Calm news: "news" lists today's stories from a short list of sober sources,
// newest first, a story several of them carry shown once. Nothing runs in the
// background and nothing counts or notifies: it fetches when you look (and the
// last fetch is over 30 minutes old), and that's all.
//
//   news               everything
//   news asia          world / asia / ph (philippines) narrows to a region
//   news bbc           a source by its id (wiki, bbc, dw, cna, gma, …)
//   news ph inflation  words filter what's left
//   news refresh       fetch again now
//
// The preview shows the summary, so most stories need no click; Enter opens
// the article. Wikipedia's Current events leads the list of sources because
// its one-line, plainly worded entries are about as unsensational as news
// gets. Sources and words to mute go in providers.news in jaf-palette.json:
//   "news": { "mute": ["lotto"], "sources": [ { "id", "name", "region", "url" } ] }
// (a "sources" list replaces the one below; "kind": "wikipedia" for the portal).
//
// fetch.py does the fetching and parsing, with time and size limits; this
// side only validates what it prints.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property var defaultSources: [
    { id: "wiki", name: "Wikipedia", region: "World", kind: "wikipedia", url: "https://en.wikipedia.org/wiki/Portal:Current_events" },
    { id: "bbc", name: "BBC", region: "World", url: "https://feeds.bbci.co.uk/news/world/rss.xml" },
    { id: "npr", name: "NPR", region: "World", url: "https://feeds.npr.org/1004/rss.xml" },
    { id: "dw", name: "DW", region: "World", url: "https://rss.dw.com/rdf/rss-en-top" },
    { id: "csm", name: "CS Monitor", region: "World", url: "https://rss.csmonitor.com/feeds/world" },
    { id: "bbc-asia", name: "BBC Asia", region: "Asia", url: "https://feeds.bbci.co.uk/news/world/asia/rss.xml" },
    { id: "dw-asia", name: "DW Asia", region: "Asia", url: "https://rss.dw.com/rdf/rss-en-asia" },
    { id: "cna", name: "CNA", region: "Asia", url: "https://www.channelnewsasia.com/api/v1/rss-outbound-feed?_format=xml&category=6511" },
    { id: "gma", name: "GMA News", region: "Philippines", url: "https://data.gmanetwork.com/gno/rss/news/nation/feed.xml" },
    { id: "rappler", name: "Rappler", region: "Philippines", url: "https://www.rappler.com/feed/" },
    { id: "philstar", name: "Philstar", region: "Philippines", url: "https://www.philstar.com/rss/headlines" },
    { id: "bworld", name: "BusinessWorld", region: "Philippines", url: "https://www.bworldonline.com/feed/" }
  ]
  readonly property var defaultMute: ["lotto", "pcso"]

  readonly property var sources: Array.isArray(provider.settings.sources) && provider.settings.sources.length
    ? provider.settings.sources : provider.defaultSources
  readonly property var mute: Array.isArray(provider.settings.mute) ? provider.settings.mute : provider.defaultMute
  readonly property var regionWords: ({ world: "World", asia: "Asia", ph: "Philippines", philippines: "Philippines", pinas: "Philippines" })
  readonly property var regionTags: ({ World: "World", Asia: "Asia", Philippines: "PH" })

  readonly property string cacheFile: provider.palette.cacheDir + "/news.json"
  readonly property string imageDir: provider.palette.cacheDir + "/news-images"

  property var rows: []          // nothing for plain searches (searchAll: false)
  property var stories: []
  property var failed: []
  property real fetchedAt: 0     // ms; 0 = never this session
  property bool fetching: false

  // ---------------------------------------------------------------- fetching

  function refresh(force) {
    if (provider.fetching) return
    if (!force && provider.fetchedAt && Date.now() - provider.fetchedAt < 30 * 60 * 1000) return
    provider.fetching = true
    fetchProc.command = ["bash", "-c",
      "find \"$5\" -type f -mmin +2880 -delete 2>/dev/null; " +
      "mkdir -p \"${4%/*}\" && python3 -I \"$1\" \"$2\" \"$3\" > \"$4.part\" && mv -f \"$4.part\" \"$4\"",
      "bash", provider.dir + "/fetch.py", JSON.stringify(provider.sources),
      provider.mute.map(function(m) { return String(m).replace(/,/g, " ") }).join(","), provider.cacheFile, provider.imageDir]
    fetchProc.running = true
    provider.palette.update()
  }

  Process {
    id: fetchProc
    onExited: function(code) {
      provider.fetching = false
      if (code === 0) { provider.fetchedAt = Date.now(); cacheView.reload() }
      else provider.failed = ["every source (offline?)"]
      provider.palette.update()
    }
  }

  // The last fetch, shown at once while a new one runs (and across restarts).
  FileView {
    id: cacheView
    path: provider.cacheFile
    printErrors: false
    onLoaded: provider.load(text())
  }

  function age(t) {
    var s = Math.max(0, Date.now() / 1000 - t)
    if (s < 3600) return Math.max(1, Math.round(s / 60)) + " min ago"
    if (s < 86400) return Math.round(s / 3600) + " h ago"
    return "yesterday"
  }

  function str(v, max) { return String(v === undefined || v === null ? "" : v).substring(0, max) }

  function load(raw) {
    var list = null
    try { list = JSON.parse(raw) } catch (e) { list = null }
    if (!Array.isArray(list)) return
    var tail = list.length && list[list.length - 1] && list[list.length - 1].failed ? list.pop() : null
    provider.failed = tail && Array.isArray(tail.failed) ? tail.failed.slice(0, 20).map(function(n) { return provider.str(n, 40) }) : []
    var out = []
    list.slice(0, 500).forEach(function(s) {
      if (!s || typeof s !== "object") return
      var title = provider.str(s.title, 240)
      var link = provider.str(s.link, 2000)
      if (!title || !/^https?:\/\/[^\s"'<>]+$/.test(link)) return
      var regions = Array.isArray(s.regions) ? s.regions.map(function(r) { return provider.str(r, 20) }) : []
      var also = Array.isArray(s.also) ? s.also.slice(0, 8).map(function(a) { return provider.str(a, 40) }) : []
      var t = Number(s.time) || 0
      var name = provider.str(s.name, 40)
      var wiki = s.source === "wiki"
      var when = !t ? "" : (wiki ? (Date.now() / 1000 - t < 86400 ? "today" : "yesterday") : provider.age(t))
      var summary = provider.str(s.summary, 1500)
      var by = name + (also.length ? " · also " + also.join(", ") : "")
      out.push({
        key: "", label: title,
        detail: [by, when].filter(function(x) { return x }).join("   ·   "),
        keywords: regions.join(" ") + " " + name, icon: "",
        tag: regions.map(function(r) { return provider.regionTags[r] || r }).join(" · "),
        previewKind: "article",
        previewTitle: title,
        previewMeta: [by, when, provider.host(link)].filter(function(x) { return x }).join("   ·   "),
        previewBody: summary && summary !== title ? summary : "",
        preview: provider.imageHave[Qt.md5(link)] ? provider.imageDir + "/" + Qt.md5(link) + ".jpg" : "",
        images: Array.isArray(s.images) ? s.images.slice(0, 3).map(function(u) { return provider.str(u, 2000) })
                  .filter(function(u) { return /^https:\/\/[^\s"'<>]+$/.test(u) }) : [],
        link: link, source: provider.str(s.source, 30), name: name, regions: regions
      })
    })
    provider.stories = out
    provider.palette.update()
  }

  // Only when you switch to it: opening the palette for anything else fetches nothing.
  function entered() { provider.refresh(false); imageScan.running = true }

  function host(link) {
    var m = /^https?:\/\/(?:www\.)?([^\/:?#]+)/.exec(link)
    return m ? m[1] : ""
  }

  // ---------------------------------------------------------------- pictures

  // Fetched only for the story under the cursor (and the one below it), one
  // at a time, shrunk to 960 px wide -- which also turns away anything that
  // isn't really an image -- and kept two days. A story without one just
  // shows its text.
  property var imageHave: ({})    // md5(link) -> true
  property var imageNone: ({})    // tried, nothing found (this session)
  property var imageQueue: []     // rows, next first
  property var imageCurrent: null

  function wantImage(row, first) {
    if (!row || !row.link) return
    var key = Qt.md5(row.link)
    if (provider.imageHave[key]) { provider.showImage(row.link); return }
    if (provider.imageNone[key]) return
    if (provider.imageCurrent && provider.imageCurrent.link === row.link) return
    var rest = provider.imageQueue.filter(function(r) { return r.link !== row.link })
    // Moving on drops what you passed; only the newest two stay queued.
    provider.imageQueue = (first ? [row].concat(rest) : rest.concat([row])).slice(0, 2)
    provider.nextImage()
  }

  function nextImage() {
    if (imageProc.running || !provider.imageQueue.length) return
    var row = provider.imageQueue[0]
    provider.imageQueue = provider.imageQueue.slice(1)
    provider.imageCurrent = row
    var out = provider.imageDir + "/" + Qt.md5(row.link) + ".jpg"
    imageProc.command = ["bash", "-c",
      // Not ".raw": vips would take that for a camera RAW file.
      "raw=$1.download; python3 -I \"$2\" \"$raw\" \"${@:3}\" || exit 1; " +
      "vipsthumbnail \"$raw\" --size 960x -o \"$1.part.jpg[Q=85,strip]\" 2>/dev/null && mv -f \"$1.part.jpg\" \"$1\"; " +
      "ok=$?; rm -f \"$raw\" \"$1.part.jpg\"; exit $ok",
      "bash", out, provider.dir + "/lead_image.py", row.link].concat(row.images || [])
    imageProc.running = true
  }

  Process {
    id: imageProc
    onExited: function(code) {
      var row = provider.imageCurrent
      provider.imageCurrent = null
      if (row) {
        var key = Qt.md5(row.link)
        var map = {}
        var src = code === 0 ? provider.imageHave : provider.imageNone
        for (var k in src) map[k] = true
        map[key] = true
        if (code === 0) provider.imageHave = map
        else provider.imageNone = map
        if (code === 0) provider.showImage(row.link)
      }
      provider.nextImage()
    }
  }

  // Only the one row changes, so the list keeps its place.
  function showImage(link) {
    var path = provider.imageDir + "/" + Qt.md5(link) + ".jpg"
    var changed = false
    provider.stories = provider.stories.map(function(r) {
      if (r.link !== link || r.preview === path) return r
      var copy = {}
      for (var k in r) copy[k] = r[k]
      copy.preview = path
      changed = true
      return copy
    })
    if (changed) provider.palette.update()
  }

  function selectionChanged(row) {
    if (!row || row.provider !== provider.manifest.id || !row.link) return
    provider.wantImage(row, true)
    var list = provider.stories
    for (var i = 0; i < list.length; i++) {
      if (list[i].link === row.link) { if (list[i + 1]) provider.wantImage(list[i + 1], false); break }
    }
  }

  Process {
    id: imageScan
    command: ["bash", "-c", "mkdir -p \"$1\" && cd \"$1\" && find . -maxdepth 1 -name '*.jpg' ! -name '*.part.jpg' -printf '%f\\n'", "bash", provider.imageDir]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var map = {}
        String(text || "").split("\n").forEach(function(f) { if (/^[0-9a-f]{32}\.jpg$/.test(f)) map[f.substring(0, 32)] = true })
        provider.imageHave = map
      }
    }
  }

  // ---------------------------------------------------------------- the list

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    var terms = String(q || "").trim().split(/\s+/).filter(function(t) { return t })
    if (terms.length === 1 && terms[0].toLowerCase() === "refresh") {
      return [{ key: "", label: provider.fetching ? "Fetching the news…" : "Fetch the news again now", detail: provider.status(),
                icon: "", tag: "", refreshRow: true }]
    }
    var region = "", source = "", words = []
    var ids = {}
    provider.sources.forEach(function(s) { ids[String(s.id).toLowerCase()] = String(s.id) })
    terms.forEach(function(t) {
      var l = t.toLowerCase()
      if (!region && provider.regionWords[l]) region = provider.regionWords[l]
      else if (!source && ids[l]) source = ids[l]
      else words.push(t)
    })
    var list = provider.stories.filter(function(s) {
      return (!region || s.regions.indexOf(region) !== -1) && (!source || s.source === source)
    })
    // Words narrow without reordering: newest stays first.
    if (words.length) list = provider.palette.filter(list, words.join(" "))
    if (!list.length && provider.fetching)
      return [{ key: "", label: "Fetching the news…", detail: "", icon: "", tag: "", refreshRow: true }]
    return list
  }

  function status() {
    var parts = []
    if (provider.fetchedAt) parts.push("Fetched " + provider.age(provider.fetchedAt / 1000))
    if (provider.failed.length) parts.push("couldn't reach " + provider.failed.join(", "))
    return parts.join("   ·   ")
  }

  function emptyText() { return provider.stories.length ? "No stories match" : "No news yet: “news refresh” fetches it" }

  function hint() {
    var s = provider.fetching ? "Fetching…   " : (provider.failed.length ? "Couldn't reach " + provider.failed.join(", ") + "   " : "")
    return s + "world · asia · ph   bbc · wiki · gma …   Enter opens   → more"
  }

  function actions(row) {
    var pal = provider.palette
    if (row.refreshRow) return [{ label: "Fetch again", icon: "", keep: true, run: function() { provider.refresh(true) } }]
    return [
      { label: "Open the article", icon: "", run: function() { pal.runArgv(["xdg-open", row.link]) } },
      { label: "Copy link", icon: "", run: function() { pal.copy(row.link, "Copied the link") } },
      { label: "Only " + row.name, icon: "", keep: true, run: function() { pal.setQuery("news " + row.source) } },
      { label: "Fetch again now", icon: "", keep: true, run: function() { provider.refresh(true) } }
    ]
  }
}
