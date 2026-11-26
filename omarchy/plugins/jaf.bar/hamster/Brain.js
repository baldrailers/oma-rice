// The hamster's behaviour, as a pure function of a world snapshot.
//
// Modelled on Navbar Cat's brain (github.com/tallsam/omarchy-navbar-cat, MIT):
// a priority ladder, a settling chain and a deterministic RNG, so it holds no
// QML and reads no clock of its own. The difference is the ground. The cat
// walks the whole bar and only guesses where the clock is; the hamster is
// handed the bar's actual free gaps -- the stretches between islands -- and
// never sets foot on a widget. To get from one gap to another it burrows: digs
// in, travels as a heap of bedding, and pops up on the other side.
.pragma library

var PET_MS = 3500
var STARTLE_MS = 900
var ARRIVE = 1.5
var WALK_PX_S = 38
var RUN_PX_S = 110
// Burrowing phases, in order.
var DIG_MS = 900
var UNDER_MS = 650
var EMERGE_MS = 800
var BURROW_COOLDOWN_MS = 5000
// How long the pointer has to linger in another gap before the hamster
// tunnels over to it. Sweeping across the bar should not drag it about.
var POINTER_DWELL_MS = 700
// Of the wander targets it picks, how many are in another gap.
var BURROW_CHANCE = 0.3

// What a settled hamster does, in order. Rounds of this end in a nap.
var CHAIN = [
  { pose: "sit", ms: 1400 },
  { pose: "wash", ms: 2600 },
  { pose: "sit", ms: 900 },
  { pose: "eat", ms: 3200 },
  { pose: "sit", ms: 1200 },
]

function freshState(seed) {
  return {
    seed: seed === undefined ? 123456789 : seed,
    pose: "sit",
    facing: 1,
    target: null,
    restAt: null,
    rounds: 0,
    napUntil: null,
    burrow: null,
    lastBurrowAt: -1e15,
    pointerGap: -1,
    pointerGapSince: 0,
    placed: false,
  }
}

function rand(state) {
  state.seed = (state.seed * 1103515245 + 12345) % 2147483648
  return state.seed / 2147483648
}

function clamp(v, lo, hi) { return v < lo ? lo : (v > hi ? hi : v) }

// Hamsters are nocturnal: lively at night, napping most of the day. Returns
// how many rounds of the chain it gets through before a nap, and how long the
// nap lasts.
function rhythm(hour) {
  var h = ((Math.floor(Number(hour)) % 24) + 24) % 24
  if (!isFinite(h)) h = 12
  if (h >= 20 || h < 5) return { rounds: 6, napMs: 25000 }
  if (h < 9 || h >= 17) return { rounds: 4, napMs: 45000 }
  return { rounds: 2, napMs: 90000 }
}

// Index of the gap the sprite at x stands in, or -1.
function gapAt(gaps, x, size) {
  for (var i = 0; i < gaps.length; i++) {
    if (x >= gaps[i].x0 - 0.5 && x + size <= gaps[i].x1 + 0.5) return i
  }
  return -1
}

// Index of the gap holding the point px, or -1.
function gapOfPoint(gaps, px) {
  for (var i = 0; i < gaps.length; i++) {
    if (px >= gaps[i].x0 && px <= gaps[i].x1) return i
  }
  return -1
}

function nearestGap(gaps, x) {
  var best = 0, bestD = Infinity
  for (var i = 0; i < gaps.length; i++) {
    var d = x < gaps[i].x0 ? gaps[i].x0 - x : (x > gaps[i].x1 ? x - gaps[i].x1 : 0)
    if (d < bestD) { bestD = d; best = i }
  }
  return best
}

function spotIn(state, gap, size) {
  return gap.x0 + rand(state) * Math.max(0, gap.x1 - gap.x0 - size)
}

function clampIn(gap, x, size) {
  return clamp(x, gap.x0, Math.max(gap.x0, gap.x1 - size))
}

// A gap other than `cur`, picked in proportion to its width: wide stretches of
// empty bar are where a hamster would rather be.
function otherGap(state, gaps, cur) {
  var total = 0
  for (var i = 0; i < gaps.length; i++) if (i !== cur) total += gaps[i].x1 - gaps[i].x0
  if (total <= 0) return -1
  var roll = rand(state) * total
  for (var j = 0; j < gaps.length; j++) {
    if (j === cur) continue
    roll -= gaps[j].x1 - gaps[j].x0
    if (roll <= 0) return j
  }
  return gaps.length - 1 === cur ? gaps.length - 2 : gaps.length - 1
}

function startBurrow(state, now, fromX, toX, emergeOnly) {
  state.burrow = { start: emergeOnly ? now - DIG_MS - 2 * UNDER_MS : now, fromX: fromX, toX: toX }
  state.facing = toX >= fromX ? 1 : -1
  state.target = null
  state.restAt = null
}

function out(state, x, pose, extra) {
  state.pose = pose
  var r = { x: x, pose: pose, facing: state.facing, wheel: false, idle: false, wakeIn: 0, visible: true, state: state }
  if (extra) for (var k in extra) r[k] = extra[k]
  return r
}

// input: { now, dt, gaps: [{x0, x1}], x, size, wheelSize, pointerX (or null),
//          pettedAt, startledAt, music, hour }
function decide(input, state) {
  state = state || freshState()
  var now = input.now, size = input.size, gaps = input.gaps || []
  var x = input.x

  if (gaps.length === 0) return out(state, x, "sit", { visible: false })

  // First sight of the bar: pop up somewhere rather than always at the left.
  if (!state.placed) {
    state.placed = true
    var g0 = gaps[Math.floor(rand(state) * gaps.length) % gaps.length]
    x = spotIn(state, g0, size)
    startBurrow(state, now, x, x, true)
  }

  // ------------------------------------------------------------ burrowing
  if (state.burrow) {
    var b = state.burrow, t = now - b.start
    // The destination may have been taken by a widget meanwhile.
    var dest = gapAt(gaps, b.toX, size)
    if (dest < 0) b.toX = clampIn(gaps[nearestGap(gaps, b.toX)], b.toX, size)
    if (t < DIG_MS) return out(state, b.fromX, "dig")
    if (t < DIG_MS + UNDER_MS) return out(state, b.fromX, "mound")
    if (t < DIG_MS + 2 * UNDER_MS) return out(state, b.toX, "mound")
    if (t < DIG_MS + 2 * UNDER_MS + EMERGE_MS) return out(state, b.toX, "emerge")
    state.burrow = null
    state.lastBurrowAt = now
    state.restAt = now
    return out(state, b.toX, "alert")
  }

  var cur = gapAt(gaps, x, size)
  // The layout changed under it (a widget grew, an island appeared): resurface
  // in the nearest free stretch instead of standing on a widget.
  if (cur < 0) {
    var ng = gaps[nearestGap(gaps, x)]
    var nx = clampIn(ng, x, size)
    if (ng.x1 - ng.x0 >= size) {
      startBurrow(state, now, nx, nx, true)
      return out(state, nx, "emerge")
    }
    return out(state, x, "sit", { visible: false })
  }
  var gap = gaps[cur]

  function walkTo(tx, speed) {
    tx = clampIn(gap, tx, size)
    var step = speed * input.dt / 1000
    var d = tx - x
    if (Math.abs(d) <= Math.max(ARRIVE, step)) return { x: tx, arrived: true }
    state.facing = d > 0 ? 1 : -1
    return { x: x + (d > 0 ? step : -step), arrived: false }
  }

  // ------------------------------------------------------------- petted
  if (input.pettedAt !== null && now - input.pettedAt < PET_MS) {
    state.napUntil = null
    state.restAt = null
    return out(state, x, "happy")
  }

  // ------------------------------------------------------------- pointer
  if (input.pointerX !== null && input.pointerX !== undefined) {
    state.napUntil = null
    var px = input.pointerX
    var pg = gapOfPoint(gaps, px)
    if (pg !== state.pointerGap) { state.pointerGap = pg; state.pointerGapSince = now }
    if (pg === cur) {
      var w = walkTo(px - size / 2, RUN_PX_S)
      if (!w.arrived) return out(state, w.x, "walk", { fast: true })
      state.restAt = null
      return out(state, w.x, "alert")
    }
    if (pg >= 0 && gaps[pg].x1 - gaps[pg].x0 >= size
        && now - state.pointerGapSince >= POINTER_DWELL_MS
        && now - state.lastBurrowAt >= BURROW_COOLDOWN_MS) {
      startBurrow(state, now, x, clampIn(gaps[pg], px - size / 2, size), false)
      return out(state, x, "dig")
    }
    // Over a widget, or not lingering yet: stand up and look its way.
    state.facing = px >= x + size / 2 ? 1 : -1
    return out(state, x, "alert")
  }
  state.pointerGap = -1

  // ------------------------------------------------------------ startled
  if (input.startledAt !== null && now - input.startledAt < STARTLE_MS) {
    state.napUntil = null
    return out(state, x, "alert")
  }

  // --------------------------------------------------------------- music
  // Something playing gets it into its wheel, if this gap has room for one;
  // otherwise it nibbles along in time.
  if (input.music) {
    state.napUntil = null
    state.restAt = null
    var ws = input.wheelSize
    if (gap.x1 - gap.x0 >= ws) {
      var inset = (ws - size) / 2
      var wx = clamp(x, gap.x0 + inset, gap.x1 - inset - size)
      return out(state, wx, "walk", { wheel: true, fast: true })
    }
    return out(state, x, "eat")
  }

  // ---------------------------------------------------------------- nap
  if (state.napUntil !== null) {
    if (now < state.napUntil) return out(state, x, "sleep", { idle: true, wakeIn: state.napUntil - now })
    state.napUntil = null
    state.rounds = 0
    state.restAt = now
    state.target = null
  }

  // -------------------------------------------------------------- wander
  if (state.target === null) {
    if (gaps.length > 1 && now - state.lastBurrowAt >= BURROW_COOLDOWN_MS && rand(state) < BURROW_CHANCE) {
      var og = otherGap(state, gaps, cur)
      if (og >= 0 && gaps[og].x1 - gaps[og].x0 >= size) {
        startBurrow(state, now, x, spotIn(state, gaps[og], size), false)
        return out(state, x, "dig")
      }
    }
    state.target = spotIn(state, gap, size)
    state.restAt = null
  }

  var mv = walkTo(state.target, WALK_PX_S)
  if (!mv.arrived) return out(state, mv.x, "walk")

  // Settled: run the chain, then either wander on or curl up.
  if (state.restAt === null) state.restAt = now
  var elapsed = now - state.restAt, acc = 0
  for (var i = 0; i < CHAIN.length; i++) {
    acc += CHAIN[i].ms
    if (elapsed < acc) return out(state, mv.x, CHAIN[i].pose)
  }
  state.rounds++
  state.restAt = null
  state.target = null
  var rh = rhythm(input.hour)
  if (state.rounds >= rh.rounds) {
    state.napUntil = now + rh.napMs * (0.7 + 0.6 * rand(state))
    return out(state, mv.x, "sleep", { idle: true, wakeIn: state.napUntil - now })
  }
  return out(state, mv.x, "sit")
}
