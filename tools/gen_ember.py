#!/usr/bin/env python3
"""Cyberpunk Ember wallpapers: Cyberdeck, Circuit, Monolith.

Original generated vector art -- no film, game or brand assets. Built around
Ember's own motif: hard angles and chamfered corners (the same cut-corner shape
as its bar islands), neon orange with cyan as the cool second. Seeded RNG, so
output is reproducible. Two variants share the artwork:

    ember      Cyberpunk Ember      orange and cyan on warm near-black
    ember-day  Cyberpunk Ember Day  the same pieces on warm off-white

    ./gen_ember.py [ember|ember-day|all] [outdir]
        # default: all, into ../omarchy/themes/<theme>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, bloom, dot, header, poly, render, vignette

VARIANTS = {
    "ember": {
        "theme": "cyberpunk-ember",
        "BG": "#0f0a08", "BG2": "#22160f", "DEEP": "#050302", "LINE": "#3a1a08",
        "ORANGE": "#ff7a00", "HOT": "#ffb066", "CYAN": "#00e5ff", "YELLOW": "#fcee0a",
        "TEXT": "#ffe8d6", "SKY_TOP": "#050302", "SKY_LOW": "#5a2208", "SUN": "#ff4d00",
        "FAR": "#2a1a12", "MID": "#140c08", "NEAR": "#050302",
        "VIG": 1.0, "GLOW": 1.0,
    },
    "ember-day": {
        "theme": "cyberpunk-ember-day",
        "BG": "#f5efe9", "BG2": "#e0d6cb", "DEEP": "#1f1410", "LINE": "#d6c6b6",
        "ORANGE": "#e85d00", "HOT": "#b84a00", "CYAN": "#0089a6", "YELLOW": "#fcee0a",
        "TEXT": "#1f1410", "SKY_TOP": "#e9d8c6", "SKY_LOW": "#f8c79a", "SUN": "#ff7a1a",
        "FAR": "#c9b8a8", "MID": "#7a6556", "NEAR": "#1f1410",
        "VIG": 0.3, "GLOW": 0.45,
    },
}
BG = BG2 = DEEP = LINE = ORANGE = HOT = CYAN = YELLOW = TEXT = ""
SKY_TOP = SKY_LOW = SUN = FAR = MID = NEAR = ""
VIG = GLOW = 1.0

HUD = "Chakra Petch, sans-serif"
DISPLAY = "Oxanium, Chakra Petch, sans-serif"


def use_variant(name):
    globals().update({k: v for k, v in VARIANTS[name].items() if k != "theme"})


def glow(d, color, w, op=1.0, cap="round"):
    """bloom() with the halo scaled down on light grounds, where it would muddy."""
    passes = ((6.0, 0.06 * GLOW), (2.6, 0.14 * GLOW), (1.0, 1.0))
    return bloom(d, color, w, op=op, cap=cap, passes=passes)


def chamfer(x, y, w, h, c):
    """Ember's cut-corner box: top-left and bottom-right corners at 45 degrees."""
    return [(x + c, y), (x + w, y), (x + w, y + h - c), (x + w - c, y + h), (x, y + h), (x, y + c)]


def panel(x, y, w, h, c, stroke=None, fill=None, shadow=True, sw=3):
    """A chamfered panel with the cyan offset shadow, as on the bar."""
    s = []
    if shadow:
        s.append(f'<path d="{poly(chamfer(x + 10, y + 10, w, h, c))}" fill="{CYAN}" opacity="0.9"/>')
    s.append(f'<path d="{poly(chamfer(x, y, w, h, c))}" fill="{fill or BG}" stroke="{stroke or ORANGE}" '
             f'stroke-width="{sw}" stroke-linejoin="miter"/>')
    return "".join(s)


def text(x, y, t, size, color=None, anchor="start", weight=600, spacing=3, op=1.0, font=HUD):
    return (f'<text x="{x:.1f}" y="{y:.1f}" font-family="{font}" font-weight="{weight}" font-size="{size}" '
            f'fill="{color or TEXT}" text-anchor="{anchor}" letter-spacing="{spacing}" opacity="{op}">{t}</text>')


def hazard(x, y, w, h, step=28, color=None, op=1.0):
    """Diagonal warning stripes clipped to a box."""
    cid = f"hz{int(x)}{int(y)}"
    s = [f'<clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}"/></clipPath><g clip-path="url(#{cid})" opacity="{op}">']
    k = -h
    while k < w + h:
        s.append(f'<path d="{poly([(x + k, y + h), (x + k + step / 2, y + h), (x + k + step / 2 + h, y), (x + k + h, y)])}" fill="{color or ORANGE}"/>')
        k += step
    s.append("</g>")
    return "".join(s)


# ---------------------------------------------------------------- 1. Cyberdeck
def cyberdeck():
    """An abstract HUD: chamfered panels holding a radar, a waveform, meters."""
    rng = random.Random(451)
    defs = vignette("vig", inner=52, alpha=0.7 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="{BG}"/>']

    # Dot grid on the page.
    s.append(f'<g fill="{LINE}">' + "".join(
        f'<circle cx="{x}" cy="{y}" r="1.6"/>' for x in range(40, W, 48) for y in range(40, H, 48)) + "</g>")

    # Main panel: radar on the left, waveform and bars on the right.
    px, py, pw, ph = 470, 300, 1620, 840
    s.append(panel(px, py, pw, ph, 60, sw=4))
    s.append(hazard(px + 60, py + 20, 520, 26, op=0.9))
    s.append(text(px + 620, py + 44, "EMBER // CYBERDECK v0.7", 26, ORANGE, weight=700))
    s.append(text(px + pw - 40, py + 44, "LINK ▮▮▮▯", 22, CYAN, anchor="end"))

    # Radar: rings, ticks, sweep, contacts.
    cx, cy, R = px + 400, py + 470, 300
    for r, op in ((R, 1.0), (R * 0.66, 0.5), (R * 0.33, 0.35)):
        s.append(f'<circle cx="{cx}" cy="{cy}" r="{r:.1f}" fill="none" stroke="{ORANGE}" stroke-width="2" opacity="{op}"/>')
    for i in range(72):
        a = i * math.pi / 36
        l = 18 if i % 6 == 0 else 8
        s.append(f'<path d="M{cx + R * math.cos(a):.1f} {cy + R * math.sin(a):.1f} L{cx + (R - l) * math.cos(a):.1f} {cy + (R - l) * math.sin(a):.1f}" '
                 f'stroke="{ORANGE}" stroke-width="{2.4 if i % 6 == 0 else 1.2}"/>')
    s.append(f'<path d="M{cx - R} {cy} H{cx + R} M{cx} {cy - R} V{cy + R}" stroke="{ORANGE}" stroke-width="1" opacity="0.4"/>')
    sweep = -0.6
    s.append(f'<path d="M{cx} {cy} L{cx + R * math.cos(sweep):.1f} {cy + R * math.sin(sweep):.1f} '
             f'A{R} {R} 0 0 0 {cx + R * math.cos(sweep - 0.55):.1f} {cy + R * math.sin(sweep - 0.55):.1f} Z" fill="{ORANGE}" opacity="0.18"/>')
    s.append(glow(f"M{cx} {cy} L{cx + R * math.cos(sweep):.1f} {cy + R * math.sin(sweep):.1f}", HOT, 3))
    for _ in range(6):
        a, r = rng.uniform(0, 2 * math.pi), rng.uniform(0.2, 0.9) * R
        s.append(dot(cx + r * math.cos(a), cy + r * math.sin(a), CYAN, 5, op=0.9 * GLOW + 0.1))

    # Waveform.
    wx, wy, ww = px + 820, py + 250, 720
    pts = []
    for i in range(121):
        t = i / 120
        y = wy + 70 * math.sin(t * 9) * math.exp(-((t - 0.55) ** 2) * 6) + 18 * math.sin(t * 41)
        pts.append(f"{wx + ww * t:.1f} {y:.1f}")
    s.append(f'<path d="M{wx} {wy} H{wx + ww}" stroke="{LINE}" stroke-width="2"/>')
    s.append(glow("M" + " L".join(pts), CYAN, 3))
    s.append(text(wx, wy - 110, "SIGNAL", 22, TEXT, op=0.7))

    # Bar graph.
    bx, by = px + 820, py + 700
    for i in range(18):
        h = 40 + 220 * abs(math.sin(i * 0.7 + 0.4)) * rng.uniform(0.6, 1)
        c = ORANGE if h < 200 else YELLOW
        s.append(f'<path d="{poly([(bx + i * 40, by), (bx + i * 40 + 26, by), (bx + i * 40 + 32, by - h), (bx + i * 40 + 6, by - h)])}" fill="{c}" opacity="0.92"/>')
    s.append(text(bx, by + 50, "HEAT // NOMINAL", 24, ORANGE, weight=700))
    s.append(text(bx + 720, by + 50, "SYS.TEMP 0451", 22, TEXT, anchor="end", op=0.7))

    # Side panels with segmented meters.
    for i, (x, y) in enumerate(((140, 420), (2190, 420))):
        s.append(panel(x, y, 230, 600, 30, sw=3))
        for k in range(14):
            lit = k < [10, 6][i]
            s.append(f'<rect x="{x + 40}" y="{y + 540 - k * 36}" width="150" height="24" '
                     f'fill="{(YELLOW if k > 8 else ORANGE) if lit else LINE}" opacity="{0.95 if lit else 0.6}"/>')
        s.append(text(x + 115, y + 590, ["CORE", "COOLANT"][i], 22, TEXT, anchor="middle", op=0.8))

    # Corner brackets and coordinates.
    m, L = 70, 110
    for (x, y, sx, sy) in ((m, m, 1, 1), (W - m, m, -1, 1), (m, H - m, 1, -1), (W - m, H - m, -1, -1)):
        s.append(glow(f"M{x} {y + sy * L} V{y} H{x + sx * L}", ORANGE, 3, cap="square"))
    s.append(text(m + 20, H - m - 20, "N 35.6812 // E 139.7671 // ALT 0412", 20, CYAN, spacing=4))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


# ---------------------------------------------------------------- 2. Circuit
def circuit():
    """Board traces routed at 45 degrees into a chamfered chip."""
    rng = random.Random(1337)
    defs = vignette("vig2", inner=45, alpha=0.75 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="{BG}"/>']

    # Faint routing grid.
    s.append(f'<g stroke="{LINE}" stroke-width="1" opacity="0.6">' +
             "".join(f'<path d="M{x} 0 V{H}"/>' for x in range(0, W, 64)) +
             "".join(f'<path d="M0 {y} H{W}"/>' for y in range(0, H, 64)) + "</g>")

    cx, cy, cw, ch = W / 2, H / 2, 520, 360
    chip = (cx - cw / 2, cy - ch / 2)

    # Traces: from pins on the chip outward, each with one 45-degree jog.
    def route(sx, sy, dx, dy, length, jog, color, w):
        mid = length * rng.uniform(0.25, 0.55)
        x1, y1 = sx + dx * mid, sy + dy * mid
        # 45-degree jog perpendicular to the run.
        px_, py_ = -dy, dx
        x2, y2 = x1 + (dx + px_ * jog) * 60, y1 + (dy + py_ * jog) * 60
        x3, y3 = x2 + dx * (length - mid), y2 + dy * (length - mid)
        d = f"M{sx:.1f} {sy:.1f} L{x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f} L{x3:.1f} {y3:.1f}"
        out = [glow(d, color, w, op=0.95)]
        out.append(f'<circle cx="{x3:.1f}" cy="{y3:.1f}" r="{w * 2.6:.1f}" fill="{BG}" stroke="{color}" stroke-width="{w:.1f}"/>')
        return "".join(out)

    for side, (dx, dy) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
        n = 9 if dx else 7
        for k in range(n):
            t = (k + 1) / (n + 1)
            if dx:
                sx = chip[0] + (cw if dx > 0 else 0)
                sy = chip[1] + ch * t
                length = rng.uniform(500, 900)
            else:
                sx = chip[0] + cw * t
                sy = chip[1] + (ch if dy > 0 else 0)
                length = rng.uniform(250, 480)
            color = CYAN if rng.random() < 0.18 else ORANGE
            s.append(route(sx, sy, dx, dy, length, rng.choice((-1, 1)), color, rng.choice((2.2, 3, 3.8))))

    # Scattered vias and pads.
    for _ in range(90):
        x, y = rng.uniform(80, W - 80), rng.uniform(80, H - 80)
        if abs(x - cx) < cw * 0.7 and abs(y - cy) < ch * 0.8:
            continue
        s.append(f'<circle cx="{x:.0f}" cy="{y:.0f}" r="5" fill="none" stroke="{ORANGE}" stroke-width="2" opacity="0.45"/>')

    # The chip: chamfered body, pin stubs, heat-sink fins, label.
    s.append(panel(chip[0], chip[1], cw, ch, 44, sw=4))
    for i in range(9):
        y = chip[1] + 70 + i * 26
        s.append(f'<path d="M{chip[0] + 70} {y} H{chip[0] + cw - 70}" stroke="{LINE}" stroke-width="10"/>')
    s.append(text(cx, cy + 22, "EMBER-01", 64, ORANGE, anchor="middle", weight=800, spacing=10, font=DISPLAY))
    s.append(text(cx, cy + 74, "THERMAL CORE // 7nm", 22, TEXT, anchor="middle", op=0.7))
    s.append(hazard(chip[0] + 70, chip[1] + 22, cw - 140, 18, op=0.9))

    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig2)"/>')
    s.append("</svg>")
    return "".join(s)


# ---------------------------------------------------------------- 3. Monolith
def monolith():
    """An angular megastructure at dusk, stepped and cut, with searchlights."""
    rng = random.Random(2088)
    horizon = H * 0.80
    defs = f"""
    <linearGradient id="sky3" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{SKY_TOP}"/><stop offset="100%" stop-color="{SKY_LOW}"/>
    </linearGradient>
    <radialGradient id="sunglow" cx="50%" cy="80%" r="45%">
      <stop offset="0%" stop-color="{SUN}" stop-opacity="0.75"/>
      <stop offset="100%" stop-color="{SUN}" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="beam" x1="0" y1="1" x2="0" y2="0">
      <stop offset="0%" stop-color="{CYAN}" stop-opacity="0.35"/>
      <stop offset="100%" stop-color="{CYAN}" stop-opacity="0"/>
    </linearGradient>""" + vignette("vig3", inner=55, alpha=0.6 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#sky3)"/>',
         f'<rect width="{W}" height="{H}" fill="url(#sunglow)"/>']

    # Searchlight beams from the base, crossing the sky.
    for x0, ang, w in ((W * 0.42, -0.35, 70), (W * 0.58, 0.28, 60), (W * 0.30, -0.12, 40)):
        tx = x0 + math.tan(ang) * horizon
        s.append(f'<path d="{poly([(x0 - 6, horizon), (x0 + 6, horizon), (tx + w, 0), (tx - w, 0)])}" fill="url(#beam)"/>')

    # Flanking towers, far then mid.
    for color, hmax, count, seed_off in ((FAR, 520, 26, 0), (MID, 380, 20, 7)):
        r2 = random.Random(2088 + seed_off)
        for _ in range(count):
            w = r2.uniform(60, 150)
            x = r2.uniform(-60, W)
            if abs(x + w / 2 - W / 2) < 330:
                continue
            h = r2.uniform(0.35, 1) * hmax
            c = min(w * 0.4, 30)
            s.append(f'<path d="{poly([(x, horizon), (x, horizon - h + c), (x + c, horizon - h), (x + w, horizon - h), (x + w, horizon)])}" fill="{color}"/>')

    # The monolith: stepped setbacks, chamfered crown, light strips.
    mx, top = W / 2, H * 0.06
    tiers = [(300, horizon, H * 0.55), (240, H * 0.55, H * 0.34), (180, H * 0.34, H * 0.16), (120, H * 0.16, top)]
    for half, y_low, y_high in tiers:
        c = half * 0.5 if y_high == top else 0
        pts = [(mx - half, y_low), (mx - half, y_high + c), (mx - half + c, y_high), (mx + half, y_high), (mx + half, y_low)]
        s.append(f'<path d="{poly(pts)}" fill="{NEAR}"/>')
        s.append(f'<path d="M{mx - half} {y_low} V{y_high + c} L{mx - half + c} {y_high} H{mx + half}" fill="none" stroke="{ORANGE}" stroke-width="2.5" opacity="0.9"/>')
        # Vertical light strips.
        for k in range(-2, 3):
            x = mx + k * half * 0.38
            s.append(glow(f"M{x:.1f} {y_low - 20:.1f} V{y_high + c + 30:.1f}", ORANGE if k else HOT, 2.2, op=0.85))
        # Window ticks.
        for _ in range(int(half / 6)):
            x = rng.uniform(mx - half + 20, mx + half - 20)
            y = rng.uniform(y_high + c + 40, y_low - 30)
            s.append(f'<rect x="{x:.0f}" y="{y:.0f}" width="6" height="10" fill="{YELLOW}" opacity="{rng.uniform(0.4, 0.95):.2f}"/>')
    s.append(dot(mx, top - 40, CYAN, 6))
    s.append(f'<path d="M{mx} {top} V{top - 40}" stroke="{NEAR}" stroke-width="5"/>')
    s.append(text(mx, H * 0.45, "螢", 120, ORANGE, anchor="middle", weight=900, spacing=0, op=0.9,
                  font="Noto Sans CJK JP, sans-serif"))

    # Smog in halftone over the base, then the near ground.
    s.append('<g fill="' + (SKY_LOW) + '" opacity="0.55">' + "".join(
        f'<circle cx="{x}" cy="{y}" r="{max(0.0, 5 * (1 - (horizon - y) / 260)):.2f}"/>'
        for y in range(int(horizon - 260), int(horizon), 14) for x in range(0, W, 14)
        if (horizon - y) < 260) + "</g>")
    s.append(f'<rect x="0" y="{horizon:.1f}" width="{W}" height="{H - horizon:.1f}" fill="{NEAR}"/>')
    s.append(glow(f"M0 {horizon:.1f} H{W}", ORANGE, 2, op=0.9, cap="butt"))
    s.append(hazard(0, horizon + 50, W, 22, step=40, op=0.5))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig3)"/>')
    s.append("</svg>")
    return "".join(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    names = list(VARIANTS) if which == "all" else [which]
    for name in names:
        use_variant(name)
        theme = VARIANTS[name]["theme"]
        out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(here, "..", "omarchy", "themes", theme, "backgrounds")
        out = os.path.abspath(out)
        print(f"{theme} wallpapers -> {out}")
        for fname, fn in (("1-cyberdeck", cyberdeck), ("2-circuit", circuit), ("3-monolith", monolith)):
            render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
