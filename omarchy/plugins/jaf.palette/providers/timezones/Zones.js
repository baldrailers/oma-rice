.pragma library

// ---------------------------------------------------------------------------
// Time zones: "3pm new york", "15:30 in tokyo", "time in london",
// "tokyo time", "now in sydney". Places resolve against tzdata's zone1970.tab
// (cities) with country names from iso3166.tab, as the world clock does.
// ---------------------------------------------------------------------------

// Returns { time: "3pm" | "", place } or null.
function parseTimeQuery(text) {
  var s = String(text || "").trim()
  var m = /^(?:time|now)\s+in\s+(.{2,})$/i.exec(s) || /^(.{2,}?)\s+time$/i.exec(s)
  if (m) return { time: "", place: m[1] }
  // A clock time needs am/pm or a colon, so "3 kg" never reads as one.
  m = /^(\d{1,2}(?::\d{2})\s*(?:am|pm)?|\d{1,2}\s*(?:am|pm))\s+(?:in\s+|at\s+)?(.{2,})$/i.exec(s)
  if (m) return { time: m[1].replace(/\s+/g, ""), place: m[2] }
  return null
}

// Short names people type, and the city that stands for a country with
// several zones (tzdata would otherwise pick whichever comes first).
var COUNTRY_ALIASES = { usa: "new york", us: "new york", america: "new york", "united states": "new york",
                        australia: "sydney", canada: "toronto", brazil: "sao paulo", russia: "moscow",
                        china: "shanghai", india: "kolkata", indonesia: "jakarta", mexico: "mexico city",
                        argentina: "buenos aires", kazakhstan: "almaty", spain: "madrid", portugal: "lisbon",
                        uk: "britain", england: "britain", scotland: "britain", wales: "britain",
                        uae: "united arab emirates", holland: "netherlands", korea: "korea (south)",
                        nyc: "new york", la: "los angeles", sf: "los angeles", "san francisco": "los angeles",
                        "washington": "new york", boston: "new york", miami: "new york", chicago: "chicago",
                        seattle: "los angeles", beijing: "shanghai", delhi: "kolkata", "new delhi": "kolkata",
                        mumbai: "kolkata", bangalore: "kolkata", manila: "manila", cebu: "manila",
                        philippines: "manila", ph: "manila", sydney: "sydney", melbourne: "melbourne" }

// zoneIndex: [{ zone, city, countries[] }]. Best single match or null.
function findZone(zoneIndex, place) {
  var q = String(place || "").trim().toLowerCase()
  if (q.length < 2) return null
  if (COUNTRY_ALIASES[q]) q = COUNTRY_ALIASES[q]
  var best = null
  for (var i = 0; i < zoneIndex.length; i++) {
    var z = zoneIndex[i]
    var city = z.city.toLowerCase(), rank = -1, country = z.countries[0]
    if (city === q) rank = 0
    else if (city.indexOf(q) === 0) rank = 1
    else {
      for (var k = 0; k < z.countries.length; k++) {
        var c = z.countries[k].toLowerCase()
        // A zone whose own country it is beats one that also covers it
        // (Germany → Berlin, not Zurich).
        if (c === q) { rank = k === 0 ? 2 : 2.5; country = z.countries[k]; break }
        if (c.indexOf(q) === 0 && rank < 0) { rank = 3; country = z.countries[k] }
      }
      if (rank < 0 && q.length >= 4 && city.indexOf(q) > 0) rank = 4
    }
    if (rank >= 0 && (!best || rank < best.rank)) best = { zone: z.zone, city: z.city, country: country, rank: rank }
  }
  return best
}
