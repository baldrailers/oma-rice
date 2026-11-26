import Quickshell
import Quickshell.Io
import QtQuick

// wallhaven.cc: "wh <search>" (or "wallhaven …") browses wallpapers online
// with the same live preview as the "bg" list: move the cursor and the
// desktop shows that wallpaper, Esc puts yours back. Enter saves it to the
// current theme's wallpapers (~/.config/omarchy/backgrounds/<theme>/, through
// the wallpapers provider) and sets it; → offers another theme, setting it
// without saving, or opening it on the site.
//
//   wh                 the default search (providers.wallhaven.query)
//   wh manga ink       a search of your own
//   wh manga p25       jump to page 25; the last row loads the next page
//   wh hot             wallhaven's Hot, Latest, Toplist or Random over your
//   wh latest          categories; words after narrow it ("wh hot manga"),
//   wh toplist 1w      and the toplist takes a range (1d 3d 1w 1M 3M 6M 1y)
//   wh random
//   wh hot people      general, anime, people (or all) anywhere pick the
//   wh people portrait categories, combined ("general people"); on their
//                      own they browse Hot. Without any, the default applies.
//   wh 21x9 city       aspect ratios anywhere (16x9, 21x9, 32x9, 16x10, 4x3,
//   wh uw hot          9x16, …; uw/ultrawide = 21x9, wide = landscape, tall
//                      = portrait), combined ("16x9 21x9"); they replace the
//                      default ratios for that search.
//
// Filters come from providers.wallhaven in jaf-palette.json (categories,
// purity, ratios, sorting, order: wallhaven's own search parameters). The API
// key, optional for SFW results, is read from ~/.config/jaf/wallhaven-key,
// outside the repo.
//
// Keeping it light, since the palette and the desktop share one process:
//   - the list shows wallhaven's thumbnails, fetched once per page;
//   - the desktop previews a copy shrunk to the screen (vipsthumbnail), never
//     the 4K original, which is only kept for saving;
//   - previews follow the cursor, not new results: a search landing doesn't
//     touch the desktop until you move;
//   - one download at a time; moving on drops the one you passed, and only
//     the next row down is fetched ahead;
//   - finished downloads don't redraw the list.
// Cached under ~/.cache/jaf/palette/wallhaven: a minute after the palette
// closes (time for a save to finish copying) the originals and screen copies
// go, since what you keep lives in the theme folders; thumbnails stay two days,
// at most 300. API data is validated (ids; URLs only on wallhaven's own hosts) and
// downloads have time and size limits.
Item {
  id: provider

  property var palette
  property var manifest
  property var settings: ({})
  property string dir: ""

  readonly property string keyPath: provider.palette.home + "/.config/jaf/wallhaven-key"
  readonly property string cache: provider.palette.cacheDir + "/wallhaven"
  property string apiKey: ""

  function opt(name, fallback) {
    var v = provider.settings ? provider.settings[name] : undefined
    return v === undefined || v === null || v === "" ? fallback : String(v)
  }

  function wallpapers() { return provider.palette.provider("wallpapers") }
  function themeTitle() {
    var wp = provider.wallpapers()
    return wp ? wp.themeTitle(wp.theme) : "theme"
  }

  // ---------------------------------------------------------------- search

  property var rows: []          // nothing for plain searches (searchAll: false)
  property var results: []
  property string wanted: ""     // the parsed search asked for, as JSON
  property string loaded: ""     // the one `results` holds
  property string running: ""    // the one in flight
  property int generation: 0     // bumped when `results` gets a new set
  property int nextPage: 0       // 0 when there's no further page
  property int lastPage: 0
  property int total: 0
  property string error: ""
  property string seed: ""      // random's, for its next pages

  // A leading keyword picks wallhaven's sort, like its own pages:
  //   hot, latest (date_added), toplist [1d 3d 1w 1M 3M 6M 1y], random
  // With no words after it, it browses the whole of your categories; words
  // narrow it ("hot manga"). Without a keyword it's a search, by
  // providers.wallhaven.sorting (relevance), and "wh" alone is the default one.
  readonly property var sortWords: ({ hot: "hot", latest: "date_added", new: "date_added", toplist: "toplist", top: "toplist", random: "random" })
  readonly property var sortNames: ({ hot: "Hot", date_added: "Latest", toplist: "Toplist", random: "Random" })

  function parse(q) {
    var terms = String(q || "").trim().split(/\s+/).filter(function(t) { return t })
    var page = 1
    if (terms.length && /^p\d{1,4}$/i.test(terms[terms.length - 1]))
      page = Math.max(1, parseInt(terms.pop().substring(1), 10))
    // Category words, anywhere: general / anime / people / all.
    var bits = [0, 0, 0], picked = false
    terms = terms.filter(function(t) {
      var i = provider.categoryWords[t.toLowerCase()]
      if (i === undefined) return true
      if (i === -1) bits = [1, 1, 1]
      else bits[i] = 1
      picked = true
      return false
    })
    var categories = picked ? bits.join("") : ""
    // Ratio words, anywhere: "21x9", "uw", "wide"...
    var ratios = []
    terms = terms.filter(function(t) {
      var r = provider.ratioWord(t)
      if (!r) return true
      if (ratios.indexOf(r) < 0) ratios.push(r)
      return false
    })
    var sorting = "", range = ""
    var first = terms.length ? terms[0].toLowerCase() : ""
    if (provider.sortWords[first]) {
      sorting = provider.sortWords[first]
      terms.shift()
      // A range only means something to the toplist; case matters (1m isn't a month).
      if (sorting === "toplist" && terms.length && /^(1d|3d|1w|1M|3M|6M|1y)$/.test(terms[0])) range = terms.shift()
    }
    var text = terms.join(" ")
    // Categories alone browse what's hot in them; nothing at all is the default search.
    if (!sorting && !text) {
      if (picked) sorting = "hot"
      else text = provider.opt("query", "manga")
    }
    return { text: text, page: page, sorting: sorting, range: range, categories: categories, ratios: ratios.join(",") }
  }

  readonly property var ratioAliases: ({ uw: "21x9", ultrawide: "21x9", superwide: "32x9", wide: "landscape", landscape: "landscape", tall: "portrait", portrait: "portrait" })

  // "21x9" / "21:9" -> "21x9"; aliases by name; anything else -> "".
  function ratioWord(t) {
    t = String(t).toLowerCase()
    var m = /^(\d{1,2})[x:](\d{1,2})$/.exec(t)
    if (m) return m[1] + "x" + m[2]
    return provider.ratioAliases[t] || ""
  }

  readonly property var categoryWords: ({ general: 0, anime: 1, people: 2, all: -1 })

  function categoryNames(bits) {
    if (bits === "111") return "All"
    var names = ["General", "Anime", "People"]
    return names.filter(function(n, i) { return bits.charAt(i) === "1" }).join(" + ")
  }

  // "Hot", "Toplist, past week", "“manga”", "Hot “manga”"
  function describe(p) {
    var ranges = { "1d": "past day", "3d": "past 3 days", "1w": "past week", "1M": "past month", "3M": "past 3 months", "6M": "past 6 months", "1y": "past year" }
    var name = p.sorting ? provider.sortNames[p.sorting] + (p.range ? ", " + ranges[p.range] : "") : ""
    var words = p.text ? "“" + p.text + "”" : ""
    var cats = p.categories ? "in " + provider.categoryNames(p.categories) : ""
    var ratios = p.ratios ? "at " + p.ratios.replace(/x/g, ":").replace(/,/g, ", ") : ""
    return [name, words, cats, ratios].filter(function(s) { return s }).join(" ")
  }

  function searchUrl(p) {
    var params = {
      q: p.text,
      categories: p.categories || provider.opt("categories", "010"),
      purity: provider.opt("purity", "100"),
      ratios: p.ratios || provider.opt("ratios", "16x9"),
      sorting: p.sorting || provider.opt("sorting", "relevance"),
      order: provider.opt("order", "desc"),
      page: String(p.page)
    }
    if (p.range) params.topRange = p.range
    if (p.seed) params.seed = p.seed
    var parts = []
    for (var k in params) parts.push(k + "=" + encodeURIComponent(params[k]))
    return "https://wallhaven.cc/api/v1/search?" + parts.join("&")
  }

  function startSearch(want, append) {
    if (searchProc.running) return   // its end picks up what's wanted next
    provider.running = want
    searchProc.append = !!append
    // The exit status rides on the last line, so it arrives with the output.
    var curl = ["curl", "-fsS", "--max-time", "15", "--max-filesize", "2000000"]
    if (provider.apiKey) curl.push("-H", "X-API-Key: " + provider.apiKey)
    curl.push(provider.searchUrl(JSON.parse(want)))
    searchProc.command = ["bash", "-c", "\"$@\"; printf '\\n__EXIT %s' $?", "bash"].concat(curl)
    searchProc.running = true
  }

  function query(q, ctx) {
    if (ctx.mode !== "prefix") return null
    var p = provider.parse(q)
    var want = JSON.stringify(p)
    if (want !== provider.wanted) {
      provider.wanted = want
      provider.error = ""
      searchTimer.restart()
    }
    if (provider.error) return []
    // A search under way says so, rather than leaving the last one up.
    var what = provider.describe(p)
    if (provider.loaded !== provider.wanted)
      return [{ key: "", label: (p.sorting && !p.text ? "Loading " + what : "Searching wallhaven.cc for " + what) + (p.page > 1 ? ", page " + p.page : "") + "…",
                detail: "", icon: "", tag: "", searching: true }]
    var out = provider.results.slice()
    if (provider.nextPage > 0)
      out.push({
        key: "", label: (provider.running ? "Loading page " : "Load page ") + provider.nextPage + " of " + provider.lastPage,
        detail: provider.total + " wallpapers   ·   " + what, icon: "", tag: "More", more: true
      })
    return out
  }

  function emptyText() {
    if (provider.error) return "wallhaven: " + provider.error
    return "No wallpapers match"
  }

  function hint() {
    return "Enter saves to " + provider.themeTitle() + "   → more   hot · latest · toplist 1w · random   general · anime · people   21x9 · uw   p<N>"
  }

  function human(n) {
    n = Number(n) || 0
    if (n >= 1e6) return (n / 1e6).toFixed(1) + "M"
    if (n >= 1e3) return (n / 1e3).toFixed(1) + "k"
    return String(n)
  }

  // One API wallpaper -> a row, or null if anything about it looks off.
  function rowFor(w) {
    if (!w || typeof w !== "object") return null
    var id = String(w.id || "")
    var full = String(w.path || "")
    var thumb = w.thumbs ? String(w.thumbs.large || "") : ""
    var short = String(w.short_url || "")
    if (!/^[a-z0-9]{4,12}$/.test(id)) return null
    var fm = /^https:\/\/w\.wallhaven\.cc\/full\/[a-z0-9]{2}\/wallhaven-([a-z0-9]{4,12})\.(jpg|png)$/.exec(full)
    if (!fm || fm[1] !== id) return null
    if (!/^https:\/\/th\.wallhaven\.cc\/lg\/[a-z0-9]{2}\/[a-z0-9]{4,12}\.jpg$/.test(thumb)) thumb = ""
    if (!/^https:\/\/whvn\.cc\/[a-z0-9]{4,12}$/.test(short)) short = "https://wallhaven.cc/w/" + id
    var res = /^\d{2,5}x\d{2,5}$/.test(String(w.resolution || "")) ? String(w.resolution).replace("x", "×") : "?"
    var mb = (Number(w.file_size) || 0) / 1048576
    var thumbPath = provider.cache + "/thumbs/" + id + ".jpg"
    return {
      key: "", label: res + "   " + id,
      detail: "♥ " + provider.human(w.favorites) + "   ·   " + provider.human(w.views) + " views   ·   "
              + mb.toFixed(1) + " MB " + fm[2].toUpperCase(),
      keywords: "", icon: "", tag: "",
      previewKind: "image", preview: provider.thumbsHave[id] ? thumbPath : "",
      whId: id, fullUrl: full, thumbUrl: thumb, link: short, thumbPath: thumbPath,
      fullPath: provider.cache + "/full/wallhaven-" + id + "." + fm[2],
      screenPath: provider.cache + "/screen/" + id + ".jpg",
      fileName: "wallhaven-" + id + "." + fm[2]
    }
  }

  function loadResults(raw, append) {
    var j = null
    try { j = JSON.parse(raw) } catch (e) { j = null }
    if (!j || !Array.isArray(j.data)) { provider.error = "couldn't read the search results"; provider.palette.update(); return }
    var list = j.data.slice(0, 64).map(provider.rowFor).filter(function(r) { return r })
    var meta = j.meta || {}
    var cur = Math.max(1, parseInt(meta.current_page, 10) || 1)
    provider.lastPage = Math.max(cur, parseInt(meta.last_page, 10) || cur)
    provider.total = Math.max(0, parseInt(meta.total, 10) || 0)
    provider.nextPage = cur < provider.lastPage ? cur + 1 : 0
    // Random's later pages need its seed, or they reshuffle.
    provider.seed = /^[A-Za-z0-9]{6}$/.test(String(meta.seed || "")) ? String(meta.seed) : ""
    provider.results = append ? provider.results.concat(list) : list
    if (!append) provider.generation++
    provider.loaded = provider.wanted
    provider.fetchThumbs(list)
    provider.palette.update()
  }

  function loadMore() {
    if (!provider.nextPage || searchProc.running) return
    var p = JSON.parse(provider.loaded)
    p.page = provider.nextPage
    if (provider.seed) p.seed = provider.seed
    provider.startSearch(JSON.stringify(p), true)
    provider.palette.update()
  }

  Timer {
    id: searchTimer
    interval: 350
    onTriggered: if (provider.wanted && provider.wanted !== provider.loaded) provider.startSearch(provider.wanted, false)
  }

  Process {
    id: searchProc
    property bool append: false
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var out = String(text || "")
        var at = out.lastIndexOf("\n__EXIT ")
        var code = at >= 0 ? parseInt(out.substring(at + 8), 10) : -1
        var was = provider.running
        provider.running = ""
        if (code !== 0) {
          provider.error = code === 22 ? "the search was refused (check the API key)" : "no answer (offline?)"
          provider.palette.update()
        } else if (searchProc.append || was === provider.wanted) {
          provider.loadResults(out.substring(0, at), searchProc.append)
        }
        // Typed on while that ran: search for what's wanted now.
        if (provider.wanted !== provider.loaded && provider.wanted !== was) searchTimer.restart()
      }
    }
  }

  // ---------------------------------------------------------------- thumbnails

  property var thumbsHave: ({})   // id -> true
  property var thumbQueue: []     // commands waiting for thumbProc

  function fetchThumbs(list) {
    var argv = ["curl", "-fsS", "--parallel", "--parallel-max", "6", "--max-time", "30",
                "--max-filesize", "3000000", "--create-dirs"]
    var n = 0
    list.forEach(function(r) {
      if (!r.thumbUrl || provider.thumbsHave[r.whId]) return
      argv.push("-o", r.thumbPath, r.thumbUrl)
      n++
    })
    if (!n) return
    var cmd = ["bash", "-c", "\"$@\"; exit 0", "bash"].concat(argv)
    if (thumbProc.running) { provider.thumbQueue = provider.thumbQueue.concat([cmd]); return }
    thumbProc.command = cmd
    thumbProc.running = true
  }

  Process {
    id: thumbProc
    onExited: scanProc.running = true
  }

  // What's on disk (and drop thumbnails over two days old). One redraw per page of
  // thumbnails; nothing else here redraws the list.
  Process {
    id: scanProc
    command: ["bash", "-c",
      "mkdir -p \"$1/thumbs\" \"$1/full\" \"$1/screen\"; " +
      "find \"$1/thumbs\" -type f -mmin +2880 -delete 2>/dev/null; " +
      "cd \"$1\" && find thumbs screen full -maxdepth 1 -type f ! -name '*.part' -printf '%h\\t%f\\n'", "bash", provider.cache]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var th = {}, sc = {}, full = {}
        String(text || "").split("\n").forEach(function(l) {
          var f = l.split("\t"), m
          if (f[0] === "thumbs") th[f[1].replace(/\.jpg$/, "")] = true
          else if (f[0] === "screen") sc[f[1].replace(/\.jpg$/, "")] = true
          else if (f[0] === "full" && (m = /^wallhaven-([a-z0-9]+)\./.exec(f[1] || ""))) full[m[1]] = true
        })
        provider.screenHave = sc
        provider.fullHave = full
        var added = false
        for (var id in th) if (!provider.thumbsHave[id]) { added = true; break }
        provider.thumbsHave = th
        if (added && provider.results.length) {
          provider.results = provider.results.map(function(r) {
            if (r.preview || !th[r.whId]) return r
            var copy = {}
            for (var k in r) copy[k] = r[k]
            copy.preview = r.thumbPath
            return copy
          })
          provider.palette.update()
        }
        if (provider.thumbQueue.length) {
          thumbProc.command = provider.thumbQueue[0]
          provider.thumbQueue = provider.thumbQueue.slice(1)
          thumbProc.running = true
        }
      }
    }
  }

  // ---------------------------------------------------------------- full images

  // A fetch downloads the original and makes the screen-sized copy from it.
  // One runs at a time; `fetchFor` says which kind is wanted:
  //   "screen"  the copy, for the desktop preview
  //   "full"    the original, for saving
  property var screenHave: ({})   // id -> true
  property var fullHave: ({})     // id -> true
  property var current: null      // { row, kind, cbs } running
  property var pending: []        // [{ row, kind, cbs }] waiting, first goes next
  property string screenSize: "1920x1080"

  function have(row, kind) {
    return kind === "screen" ? !!provider.screenHave[row.whId] : !!provider.fullHave[row.whId]
  }

  function pathOf(row, kind) { return kind === "screen" ? row.screenPath : row.fullPath }

  // `urgent` puts it first and drops waiting prefetches and previews, which is
  // what moving the cursor wants; saves are never dropped.
  function fetch(row, kind, cb, urgent) {
    if (provider.have(row, kind)) { if (cb) cb(provider.pathOf(row, kind)); return }
    // Every job makes both files, so each callback is handed the one it asked for.
    var call = cb ? function() { cb(provider.pathOf(row, kind)) } : null
    var cur = provider.current
    if (cur && cur.row.whId === row.whId) {
      if (call) cur.cbs.push(call)
      if (kind === "full") cur.kind = "full"
      return
    }
    var same = provider.pending.filter(function(j) { return j.row.whId === row.whId })[0]
    var rest = provider.pending.filter(function(j) {
      return j.row.whId !== row.whId && (!urgent || j.kind === "full")
    })
    var job = { row: row, kind: same && same.kind === "full" ? "full" : kind, cbs: (same ? same.cbs : []).concat(call ? [call] : []) }
    provider.pending = urgent ? [job].concat(rest) : rest.concat([job])
    // A prefetch nobody waits on gives way to what's under the cursor.
    if (urgent && cur && !cur.cbs.length && cur.kind === "screen") fetchProc.running = false
    provider.nextFetch()
  }

  function nextFetch() {
    if (fetchProc.running || !provider.pending.length) return
    var job = provider.pending[0]
    provider.pending = provider.pending.slice(1)
    if (provider.have(job.row, job.kind)) { provider.finish(job, true); return }
    provider.current = job
    var r = job.row
    // The original once, then the copy from it; both land atomically.
    fetchProc.command = ["bash", "-c",
      "full=$2 screen=$3; mkdir -p \"${full%/*}\" \"${screen%/*}\" || exit 1; " +
      "if [ ! -s \"$full\" ]; then curl -fsS --max-time 120 --max-filesize 80000000 -o \"$full.part\" \"$1\" " +
      "  && mv -f \"$full.part\" \"$full\" || { rm -f \"$full.part\"; exit 1; }; fi; " +
      "[ -s \"$screen\" ] || { VIPS_CONCURRENCY=2 vipsthumbnail \"$full\" --size \"$4\" -o \"$screen.part.jpg[Q=88,strip]\" " +
      "  && mv -f \"$screen.part.jpg\" \"$screen\"; } || { rm -f \"$screen.part.jpg\"; exit 1; }",
      "bash", r.fullUrl, r.fullPath, r.screenPath, provider.screenSize]
    fetchProc.running = true
  }

  function finish(job, ok) {
    if (ok) {
      var sc = {}, fu = {}
      for (var a in provider.screenHave) sc[a] = true
      for (var b in provider.fullHave) fu[b] = true
      sc[job.row.whId] = true
      fu[job.row.whId] = true
      provider.screenHave = sc
      provider.fullHave = fu
      job.cbs.forEach(function(call) { call() })
    } else if (job.kind === "full" && job.cbs.length) {
      provider.palette.notify("Couldn't download " + job.row.fileName, "wallhaven.cc didn't answer in time")
    }
    provider.current = null
    provider.nextFetch()
  }

  Process {
    id: fetchProc
    onExited: function(code) { if (provider.current) provider.finish(provider.current, code === 0) }
  }

  // The largest screen, for the preview copy.
  Process {
    id: sizeProc
    command: ["bash", "-c", "hyprctl monitors -j | jq -r '\"\\(map(.width) | max)x\\(map(.height) | max)\"'"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: { var s = String(text || "").trim(); if (/^\d{3,5}x\d{3,5}$/.test(s)) provider.screenSize = s }
    }
  }

  // ---------------------------------------------------------------- live preview

  // As in the "bg" list, through the shell's background service: the saved
  // wallpaper is untouched until Enter, and leaving or closing puts it back.
  property var cursorRow: null
  property string cursorId: ""
  property int cursorGeneration: -1
  property string previewing: ""   // id on the desktop, "" = the saved one
  property bool committed: false

  function selectionChanged(row) {
    var mine = row && row.provider === provider.manifest.id && row.whId ? row : null
    var id = mine ? mine.whId : ""
    // A new set of results moves the cursor without you; only note where it is.
    if (mine && provider.cursorGeneration !== provider.generation) {
      provider.cursorGeneration = provider.generation
      provider.cursorId = id
      provider.cursorRow = mine
      return
    }
    if (id === provider.cursorId) { provider.cursorRow = mine; return }  // same row, redrawn
    provider.cursorId = id
    provider.cursorRow = mine
    previewTimer.restart()
  }

  function showPreview() {
    if (provider.committed) return
    var row = provider.cursorRow
    if (!row) {
      if (provider.previewing) provider.palette.runArgv(["omarchy-shell", "-q", "background", "refresh"])
      provider.previewing = ""
      return
    }
    provider.fetch(row, "screen", function(path) {
      // Still under the cursor once it's here?
      if (provider.committed || provider.cursorId !== row.whId || !provider.palette.opened) return
      if (provider.previewing === row.whId) return
      provider.previewing = row.whId
      provider.palette.runArgv(["omarchy-shell", "-q", "background", "setInstant", path])
      // The next row down, ahead of time (dropped if you move on first).
      var at = -1
      for (var i = 0; i < provider.results.length; i++) if (provider.results[i].whId === row.whId) { at = i; break }
      var next = at >= 0 ? provider.results[at + 1] : null
      if (next && next.whId) provider.fetch(next, "screen", null, false)
    }, true)
  }

  Timer { id: previewTimer; interval: 180; onTriggered: provider.showPreview() }

  function opened() {
    provider.committed = false
    provider.cursorGeneration = -1
    provider.cursorId = ""
    cleanupTimer.stop()
    scanProc.running = true
    sizeProc.running = true
  }

  // The palette closes before Enter's action runs; wait for it.
  function closed() {
    previewTimer.stop()
    provider.cursorRow = null
    provider.cursorId = ""
    Qt.callLater(function() {
      if (!provider.committed && provider.previewing)
        provider.palette.runArgv(["omarchy-shell", "-q", "background", "refresh"])
      provider.previewing = ""
      // Prefetches and previews can go; a pending save stays.
      provider.pending = provider.pending.filter(function(j) { return j.kind === "full" && j.cbs.length })
      cleanupTimer.restart()
    })
  }

  // A minute after closing, with nothing still downloading for a save: the
  // originals and screen copies go (saves were copied out by then), and the
  // thumbnails are cut to the newest 300.
  Timer {
    id: cleanupTimer
    interval: 60000
    onTriggered: {
      if (provider.palette.opened) return
      if (fetchProc.running || provider.pending.length) { cleanupTimer.restart(); return }
      cleanupProc.running = true
    }
  }

  Process {
    id: cleanupProc
    command: ["bash", "-c",
      "case $1 in */jaf/palette/wallhaven) ;; *) exit 1 ;; esac; " +
      "rm -rf -- \"$1/full\" \"$1/screen\"; " +
      "find \"$1/thumbs\" -type f -mmin +2880 -delete 2>/dev/null; " +
      "cd \"$1/thumbs\" 2>/dev/null && ls -1t | tail -n +301 | while IFS= read -r f; do rm -f -- \"$f\"; done; exit 0",
      "bash", provider.cache]
    onExited: { provider.fullHave = ({}); provider.screenHave = ({}) }
  }

  // ---------------------------------------------------------------- actions

  function actions(row) {
    var pal = provider.palette
    if (row.searching) return [{ label: "Searching…", icon: "", keep: true, run: function() {} }]
    if (row.more) return [{ label: "Load page " + provider.nextPage, icon: "", keep: true, run: provider.loadMore }]
    var wp = provider.wallpapers()
    var title = provider.themeTitle()
    return [
      { label: "Save to " + title + " wallpapers and set it", icon: "", run: function() {
        provider.committed = true
        provider.fetch(row, "full", function(path) { if (wp) wp.addTo(path, wp.theme, true) }, false)
      } },
      // Ctrl+Enter: download, save to the theme, and open the span framing
      // editor (jaf-wallspan); its Enter sets it, Esc leaves it unset.
      { label: "Save to " + title + " wallpapers & " + (wp && wp.spanning ? "frame across monitors…" : "frame (crop and zoom)…"), icon: "", frame: true, run: function() {
        provider.fetch(row, "full", function(path) { if (wp) wp.addTo(path, wp.theme, "frame") }, false)
      } },
      { label: "Save to a theme's wallpapers…", icon: "", keep: true, run: function() {
        provider.fetch(row, "full", function(path) { if (wp) wp.pickTheme(path) }, false)
      } }
    ].concat((wp ? wp.folders : []).map(function(dir) {
      // The global wallpaper folders (providers.wallpapers.folders), for every theme.
      var shown = pal.tildePath(dir)
      return { label: "Save to " + shown + " and set it", icon: "", run: function() {
        provider.committed = true
        provider.fetch(row, "full", function(path) { wp.copyTo(path, dir, "Saved to " + shown, true) }, false)
      } }
    })).concat([
      { label: "Set without saving to a theme", icon: "", run: function() {
        provider.committed = true
        provider.fetch(row, "full", function(path) {
          // Kept in ~/Pictures/Wallhaven, so the cache's pruning can't pull it out from under you.
          pal.runArgv(["bash", "-c", "d=\"$HOME/Pictures/Wallhaven\"; mkdir -p \"$d\" && cp -f -- \"$1\" \"$d/$2\" && omarchy theme bg set \"$d/$2\"",
                       "bash", path, row.fileName])
        }, false)
      } },
      { label: "Open on wallhaven.cc", icon: "", run: function() { pal.runArgv(["xdg-open", row.link]) } },
      { label: "Copy link", icon: "", run: function() { pal.copy(row.link, "Copied " + row.link) } }
    ]).filter(function(a) { return !a.frame || wp })
  }

  FileView {
    path: provider.keyPath
    watchChanges: true
    printErrors: false
    onLoaded: provider.apiKey = text().trim().replace(/[^A-Za-z0-9]/g, "")
    onLoadFailed: provider.apiKey = ""
    onFileChanged: reload()
  }
}
