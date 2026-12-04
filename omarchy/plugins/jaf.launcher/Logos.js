// Per-theme launcher logos, drawn on a 24x24 grid in the bar's text colour.
//
// Each logo is a list of parts: an SVG path, drawn as a stroke of the given
// width and/or filled. Fills use the odd-even rule, so a closed shape inside a
// filled one cuts a hole (Manga's exclamation mark). Original shapes; nothing
// here is a brand logo. Themes not listed keep Omarchy's own glyph.
// tools/gen_fastfetch.py turns these same logos into each theme's fastfetch.txt,
// so re-run it after changing one.
.pragma library

function circle(cx, cy, r) {
  return "M" + (cx - r) + " " + cy + " A" + r + " " + r + " 0 1 0 " + (cx + r) + " " + cy
       + " A" + r + " " + r + " 0 1 0 " + (cx - r) + " " + cy + " Z"
}

// Lightgrid: an light disc -- rim, inner track, four ticks, a lit core.
var disc = [
  { d: circle(12, 12, 9.5), stroke: 1.6 },
  { d: circle(12, 12, 5.2), stroke: 1.1 },
  { d: "M12 2.5 V5.5 M12 18.5 V21.5 M2.5 12 H5.5 M18.5 12 H21.5", stroke: 1.6 },
  { d: circle(12, 12, 2), fill: true }
]

// Hexmesh: a hex node with a shell prompt inside.
var hexPrompt = [
  { d: "M12 2 L20.66 7 L20.66 17 L12 22 L3.34 17 L3.34 7 Z", stroke: 1.6 },
  { d: "M8 9 L11 12 L8 15", stroke: 1.6 },
  { d: "M12.5 15.5 H16", stroke: 1.6 }
]

// Manga: a speech burst with an exclamation mark cut out of it.
var burst = [
  { d: "M12.00 2.01 L13.56 5.86 L16.56 3.49 L16.36 7.07 L20.68 5.77 L18.31 9.27 L22.24 9.90 L19.00 12.00 L22.82 14.22 L18.31 14.73 L20.21 17.89 L16.36 16.93 L16.82 21.00 L13.56 18.14 L12.00 21.45 L10.44 18.14 L7.18 21.00 L7.64 16.93 L3.79 17.89 L5.69 14.73 L1.18 14.22 L5.00 12.00 L1.76 9.90 L5.69 9.27 L3.32 5.77 L7.64 7.07 L7.44 3.49 L10.44 5.86 Z"
     + " M11 6.6 H13 V13 H11 Z M11 14.6 H13 V16.6 H11 Z", fill: true }
]

// Cyberpunk: an optic implant -- almond lens, iris, two torn scanlines.
var optic = [
  { d: "M2 12 Q12 3.5 22 12 Q12 20.5 2 12 Z", stroke: 1.6 },
  { d: circle(12, 12, 3.4), fill: true },
  { d: "M14.5 4.5 H21.5 M2.5 19.5 H8", stroke: 1.4 }
]

// Ember: a cyberdeck chip, chamfered like Ember's bar islands.
var chip = [
  { d: "M8 4 H20 V16 L16 20 H4 V8 Z", stroke: 1.6 },
  { d: "M9.5 9.5 H14.5 V14.5 H9.5 Z", fill: true },
  { d: "M8 1.5 V4 M12 1.5 V4 M16 1.5 V4 M8 20 V22.5 M12 20 V22.5 M16 20 V22.5 M1.5 12 H4 M20 12 H22.5", stroke: 1.4 }
]

// Matrix: four columns of falling code, each with a bright head.
var rain = [
  { d: "M4.5 2 V9 M4.5 13 V15 M9.5 6 V14 M9.5 19 V22 M14.5 2 V5 M14.5 9 V17 M19.5 4 V10 M19.5 14 V16", stroke: 1.8 },
  { d: "M3.3 10.3 H5.7 V12.2 H3.3 Z M8.3 15.3 H10.7 V17.2 H8.3 Z M13.3 18.3 H15.7 V20.2 H13.3 Z M18.3 11.3 H20.7 V13.2 H18.3 Z", fill: true }
]

// Notebook: a pencil, mid-stroke.
var pencil = [
  { d: "M15.5 3.5 L20.5 8.5 L9 20 L3.5 20.5 L4 15 Z", stroke: 1.5 },
  { d: "M13.3 5.7 L18.3 10.7", stroke: 1.5 },
  { d: "M4 15 L9 20", stroke: 1.1 }
]

// Phosphor: a CRT monitor -- curved screen, a block cursor lit on it, a stand.
var monitor = [
  { d: "M3 4 Q12 2.6 21 4 Q22 10 21 16 Q12 17.4 3 16 Q2 10 3 4 Z", stroke: 1.6 },
  { d: "M7 7.5 H9.6 V12.5 H7 Z", fill: true },
  { d: "M11 12.5 H14", stroke: 1.4 },
  { d: "M9 20.5 H15 M12 17 V20.5", stroke: 1.6 }
]

// Service Bay: an open-end wrench on a hex nut.
var wrench = [
  { d: "M4.5 19.5 L13.2 10.8", stroke: 3 },
  { d: "M21.03 6.7 A4.6 4.6 0 1 1 17.3 2.97", stroke: 2.2 },
  { d: "M18.3 7.5 L17.4 9.06 L15.6 9.06 L14.7 7.5 L15.6 5.94 L17.4 5.94 Z", fill: true }
]

// Updraft: a gust -- three wind strokes, the top two curling back on
// themselves. A generic wind mark, original; nothing from the game.
var gust = [
  { d: "M3 8.5 H14.5 A3 3 0 1 0 11.6 4.6", stroke: 2.2 },
  { d: "M3 13 H18.5 A3 3 0 1 1 15.6 16.9", stroke: 2.2 },
  { d: "M5 17.5 H11", stroke: 2.2 }
]

// Heisei Retro: a faded sun setting behind three horizon bands.
var setSun = [
  { d: "M5 13 A7 7 0 0 1 19 13 Z", fill: true },
  { d: "M2.5 15.5 H21.5 M5 18.5 H19 M8 21.5 H16", stroke: 1.6 }
]

// Teal Stage: a pair of beamed eighth notes over a stage-light waveform.
var notes = [
  { d: "M8.5 15 V4.5 L18.5 2.5 V13", stroke: 1.6 },
  { d: "M8.5 7.3 L18.5 5.3", stroke: 1.6 },
  { d: circle(6.4, 15.4, 2.2) + " " + circle(16.4, 13.4, 2.2), fill: true },
  { d: "M2 21 L5 19 L8 21.5 L11 18.5 L14 21.5 L17 19 L20 21 L22 20", stroke: 1.2 }
]

// Fieldkit: a survey dial -- bezel, tick marks, a needle and its hub.
var dial = [
  { d: "M3 6 H21 V20 H3 Z", stroke: 1.6 },
  { d: "M6 16 A6.5 6.5 0 0 1 18 16", stroke: 1.4 },
  { d: "M6.4 12.1 L7.7 12.9 M12 9.5 V11 M17.6 12.1 L16.3 12.9", stroke: 1.4 },
  { d: "M12 16 L15.4 11.4", stroke: 1.6 },
  { d: circle(12, 16, 1.6), fill: true },
  { d: "M7 2.5 V6 M17 2.5 V6", stroke: 1.6 }
]

// Dotmatrix: a ring of twelve LED dots round a red one.
var dotRing = (function() {
  var parts = []
  for (var k = 0; k < 12; k++) {
    var a = k * Math.PI / 6
    parts.push({ d: circle(+(12 + 8.6 * Math.sin(a)).toFixed(2), +(12 - 8.6 * Math.cos(a)).toFixed(2), 0.75), stroke: 1.5 })
  }
  parts.push({ d: circle(12, 12, 2.6), fill: true })
  return parts
})()

var byTheme = {
  "lightgrid": disc,
  "lightgrid-red": disc,
  "hexmesh": hexPrompt,
  "hexmesh-day": hexPrompt,
  "manga": burst,
  "manga-night": burst,
  "cyberpunk": optic,
  "cyberpunk-day": optic,
  "cyberpunk-ember": chip,
  "cyberpunk-ember-day": chip,
  "cyberpunk-matrix": rain,
  "cyberpunk-matrix-day": rain,
  "cyberpunk-noir": optic,
  "cyberpunk-noir-day": optic,
  "notebook": pencil,
  "phosphor": monitor,
  "service-bay": wrench,
  "service-bay-day": wrench,
  "updraft": gust,
  "updraft-day": gust,
  "heisei-retro": setSun,
  "heisei-retro-titleless": setSun,
  "teal-stage": notes,
  "fieldkit": dial,
  "dotmatrix": dotRing,
  "dotmatrix-day": dotRing
}

function forTheme(name) {
  return byTheme[name] || null
}
