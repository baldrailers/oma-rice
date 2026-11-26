#!/usr/bin/env python3
"""Cyberpunk theme wallpapers: Neon Alley, Skyline, Glitch, Digital Rain.

Original generated vector art -- no film, game or brand assets. Drawn in the
Manga family's ink-and-screentone manner (flat fills, halftone, hard outlines)
but lit in neon. Seeded RNG, so output is reproducible. Two variants share the
artwork, as Manga and Manga Night do:

    night       Cyberpunk             neon on violet-black
    day         Cyberpunk Day         the same city under a pale haze; dark
                                      silhouettes, neon still lit, inks deepened
                                      so they read on a light ground
    matrix      Cyberpunk Matrix      the city taken over by green code: Digital
                                      Rain replaces the alley, Skyline and Glitch
                                      re-lit in phosphor green with magenta
    matrix-day  Cyberpunk Matrix Day  the same three on pale green-white paper
    noir        Cyberpunk Noir        the city on black-and-white film: white neon
                                      on true black, every colour drained to
                                      grey but one red sign
    noir-day    Cyberpunk Noir Day    the same three printed on newsprint white

    ./gen_cyberpunk.py [night|day|matrix|matrix-day|noir|noir-day|all] [outdir]

(Cyberpunk Ember and Ember Day have their own scenes: gen_ember.py.)
        # default: all, into ../omarchy/themes/<theme>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, bloom, dot, header, poly, render, vignette

# Colours by role, so one drawing serves both variants. Night is the original;
# day keeps the silhouettes dark (they're the ink) and lifts sky, page and water.
VARIANTS = {
    "night": {
        "theme": "cyberpunk",
        "CYAN": "#00f0ff", "MAGENTA": "#ff2a6d", "YELLOW": "#fcee0a",
        "SKY_TOP": "#05040c", "SKY_LOW": "#3b1f5c", "SKY_TINT_OP": 0.55,
        "HAZE_OP": 0.45, "TONE_OP": 0.55,
        "WALL": "#05040c", "LINE": "#3b1f5c", "ROAD": "#0d0b1a", "ROAD_OP": 0.6, "RAIN_OP": 0.22,
        "STAR": "#e0f7ff", "STAR_OP": 1.0,
        "FAR": "#1d1838", "MID": "#0d0b1a", "NEAR": "#05040c", "WATER": "#05040c",
        "PAGE": "#0d0b1a", "CORE": "#f4fdff", "INK_DARK": "#05040c", "GRID": "#3b1f5c",
        "SIDEWALK": None,
        "SCAN": "#000", "SCAN_OP": 0.28, "VIG": 1.0,
    },
    "day": {
        "theme": "cyberpunk-day",
        "CYAN": "#00b8d4", "MAGENTA": "#e6195a", "YELLOW": "#fcee0a",
        "SKY_TOP": "#c3cbdb", "SKY_LOW": "#f2eef0", "SKY_TINT_OP": 0.35,
        "HAZE_OP": 0.30, "TONE_OP": 0.40,
        "WALL": "#1a1d2e", "LINE": "#3a4160", "ROAD": "#2a2e40", "ROAD_OP": 0.9, "RAIN_OP": 0.14,
        "STAR": "#ffffff", "STAR_OP": 0.0,
        "FAR": "#aab3c5", "MID": "#5d6582", "NEAR": "#1a1d2e", "WATER": "#2a2e40",
        "PAGE": "#eef1f5", "CORE": "#1a1d2e", "INK_DARK": "#1a1d2e", "GRID": "#c9d0dc",
        # At night the ground beside the road is lost in the dark; by day it
        # would show as bare sky, so it gets a pavement.
        "SIDEWALK": "#8c93a8",
        "SCAN": "#1a1d2e", "SCAN_OP": 0.06, "VIG": 0.35,
    },
    # Green-led: the CYAN role carries matrix green, so every neon edge, rain
    # streak and HUD bracket turns phosphor; the MAGENTA role (glitch splits,
    # torn slabs, beacons) becomes white-green, so the whole scene is one phosphor.
    "matrix": {
        "theme": "cyberpunk-matrix",
        "CYAN": "#00ff41", "MAGENTA": "#d4ffe0", "YELLOW": "#fcee0a",
        "SKY_TOP": "#010302", "SKY_LOW": "#0a2a14", "SKY_TINT_OP": 0.55,
        "HAZE_OP": 0.40, "TONE_OP": 0.5,
        "WALL": "#010302", "LINE": "#133d22", "ROAD": "#050a07", "ROAD_OP": 0.6, "RAIN_OP": 0.22,
        "STAR": "#c8ffd4", "STAR_OP": 1.0,
        "FAR": "#0f1d14", "MID": "#050a07", "NEAR": "#010302", "WATER": "#010302",
        "PAGE": "#050a07", "CORE": "#eafff0", "INK_DARK": "#010302", "GRID": "#0f2a18",
        "SIDEWALK": None,
        "SCAN": "#000", "SCAN_OP": 0.28, "VIG": 1.0,
        "SUN": "#00ff41", "HAZE": "#00ff41",
        "TITLE": "コード", "CAPTION": "SIGNAL // ONLINE // 0x00FF41",
        "SCENES": ("1-digital-rain", "2-skyline", "3-glitch"),
    },
    "matrix-day": {
        "theme": "cyberpunk-matrix-day",
        "CYAN": "#00a832", "MAGENTA": "#0d5c2a", "YELLOW": "#fcee0a",
        "SKY_TOP": "#c5d9cb", "SKY_LOW": "#f0f5ef", "SKY_TINT_OP": 0.35,
        "HAZE_OP": 0.30, "TONE_OP": 0.40,
        "WALL": "#0d2416", "LINE": "#2f5a3d", "ROAD": "#1f3d2a", "ROAD_OP": 0.9, "RAIN_OP": 0.14,
        "STAR": "#ffffff", "STAR_OP": 0.0,
        "FAR": "#a9c2b0", "MID": "#4f7a5c", "NEAR": "#0d2416", "WATER": "#1f3d2a",
        "PAGE": "#eef5ef", "CORE": "#0d2416", "INK_DARK": "#0d2416", "GRID": "#cfe0d3",
        "SIDEWALK": "#8aa592",
        "SCAN": "#0d2416", "SCAN_OP": 0.06, "VIG": 0.35,
        "SUN": "#00a832", "HAZE": "#00a832",
        "TITLE": "コード", "CAPTION": "SIGNAL // ONLINE // 0x00FF41",
        "SCENES": ("1-digital-rain", "2-skyline", "3-glitch"),
    },
    # Black and white: the CYAN role is white neon, MAGENTA (glitch splits, torn
    # slabs, beacons) a mid grey, and YELLOW (signs) the one red left in the city.
    "noir": {
        "theme": "cyberpunk-noir",
        "CYAN": "#ffffff", "MAGENTA": "#8a8a8a", "YELLOW": "#ff2a3d",
        "SKY_TOP": "#000000", "SKY_LOW": "#2a2a2a", "SKY_TINT_OP": 0.55,
        "HAZE_OP": 0.35, "TONE_OP": 0.5,
        "WALL": "#000000", "LINE": "#2e2e2e", "ROAD": "#0b0b0b", "ROAD_OP": 0.6, "RAIN_OP": 0.22,
        "STAR": "#e6e6e6", "STAR_OP": 1.0,
        "FAR": "#1c1c1c", "MID": "#0b0b0b", "NEAR": "#000000", "WATER": "#000000",
        "PAGE": "#0b0b0b", "CORE": "#ffffff", "INK_DARK": "#000000", "GRID": "#262626",
        "SIDEWALK": None,
        "SCAN": "#000", "SCAN_OP": 0.28, "VIG": 1.0,
        "SUN": "#bdbdbd", "HAZE": "#ffffff",
        "TITLE": "ノワール", "CAPTION": "SIGNAL // MONO // 0x000000",
    },
    "noir-day": {
        "theme": "cyberpunk-noir-day",
        "CYAN": "#3a3a3a", "MAGENTA": "#8c8c8c", "YELLOW": "#c8102e",
        "SKY_TOP": "#c4c4c4", "SKY_LOW": "#f4f4f4", "SKY_TINT_OP": 0.35,
        "HAZE_OP": 0.30, "TONE_OP": 0.40,
        "WALL": "#111111", "LINE": "#3d3d3d", "ROAD": "#2a2a2a", "ROAD_OP": 0.9, "RAIN_OP": 0.14,
        "STAR": "#ffffff", "STAR_OP": 0.0,
        "FAR": "#b0b0b0", "MID": "#626262", "NEAR": "#111111", "WATER": "#2a2a2a",
        "PAGE": "#f2f2f2", "CORE": "#111111", "INK_DARK": "#111111", "GRID": "#d0d0d0",
        "SIDEWALK": "#909090",
        "SCAN": "#111111", "SCAN_OP": 0.06, "VIG": 0.35,
        "SUN": "#5e5e5e", "HAZE": "#5e5e5e",
        "TITLE": "ノワール", "CAPTION": "SIGNAL // MONO // 0xFFFFFF",
    },
}
CYAN = MAGENTA = YELLOW = SKY_TOP = SKY_LOW = WALL = LINE = ROAD = STAR = ""
FAR = MID = NEAR = WATER = PAGE = CORE = INK_DARK = SCAN = GRID = ""
SIDEWALK = None
SUN = HAZE = None   # optional: sunset and sky glow; MAGENTA when unset
TITLE = CAPTION = ""
SKY_TINT_OP = HAZE_OP = TONE_OP = ROAD_OP = RAIN_OP = STAR_OP = SCAN_OP = VIG = 0.0
NEONS = ()


def use_variant(name):
    """Point the module-level colours at one variant before drawing."""
    v = VARIANTS[name]
    globals().update({k: x for k, x in v.items() if k != "theme"})
    globals()["NEONS"] = (CYAN, MAGENTA, YELLOW)
    globals()["SUN"] = v.get("SUN") or v["MAGENTA"]
    globals()["HAZE"] = v.get("HAZE") or v["MAGENTA"]
    globals()["TITLE"] = v.get("TITLE", "サイバー")
    globals()["CAPTION"] = v.get("CAPTION", "SYSTEM // BREACH // 0xDEAD")

JP = "Noto Sans CJK JP, sans-serif"
HUD = "Chakra Petch, sans-serif"


def halftone(x0, y0, x1, y1, step, radius, color, op=1.0):
    """Screentone dots on a 45-degree lattice, sized by radius(x, y)."""
    out = []
    row, y = 0, y0
    while y <= y1 + step:
        x = x0 + (step / 2 if row % 2 else 0)
        while x <= x1 + step:
            r = radius(x, y)
            if r > 0.35:
                out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}"/>')
            x += step
        y += step / 2
        row += 1
    return f'<g fill="{color}" opacity="{op}">' + "".join(out) + "</g>"


def rain(rng, n, color, op, slant=0.18, length=(30, 90)):
    out = [f'<g stroke="{color}" stroke-opacity="{op}" stroke-width="1.4" stroke-linecap="round">']
    for _ in range(n):
        x, y = rng.uniform(-200, W), rng.uniform(-100, H)
        L = rng.uniform(*length)
        out.append(f'<path d="M{x:.1f} {y:.1f} l{L * slant:.1f} {L:.1f}"/>')
    out.append("</g>")
    return "".join(out)


def sign(x, y, w, h, text, color, size, vertical=True):
    """A neon sign: dark box, glowing frame, lettering lit in the same colour."""
    s = [f'<rect x="{x:.1f}" y="{y:.1f}" width="{w:.1f}" height="{h:.1f}" fill="{WALL}"/>',
         bloom(poly([(x, y), (x + w, y), (x + w, y + h), (x, y + h)]), color, max(1.5, w * 0.03))]
    if vertical:
        step = h / (len(text) + 0.6)
        for i, ch in enumerate(text):
            cy = y + step * (i + 0.95)
            for sw, a in ((size * 0.22, 0.18), (0, 1.0)):
                stroke = f'stroke="{color}" stroke-width="{sw:.1f}" stroke-opacity="{a}"' if sw else ""
                s.append(f'<text x="{x + w / 2:.1f}" y="{cy:.1f}" font-family="{JP}" font-weight="900" '
                         f'font-size="{size:.1f}" text-anchor="middle" fill="{color}" {stroke}>{ch}</text>')
    else:
        for sw, a in ((size * 0.22, 0.18), (0, 1.0)):
            stroke = f'stroke="{color}" stroke-width="{sw:.1f}" stroke-opacity="{a}"' if sw else ""
            s.append(f'<text x="{x + w / 2:.1f}" y="{y + h * 0.7:.1f}" font-family="{JP}" font-weight="900" '
                     f'font-size="{size:.1f}" text-anchor="middle" fill="{color}" {stroke}>{text}</text>')
    return "".join(s)


# ---------------------------------------------------------------- 1. Neon Alley
def alley():
    """One-point-perspective street at night: signs, cables, rain, wet road."""
    rng = random.Random(2020)
    vx, vy = W * 0.5, H * 0.44          # vanishing point
    far_w = 150                         # half-width of the street at the far end
    defs = f"""
    <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{SKY_TOP}"/><stop offset="100%" stop-color="{SKY_LOW}"/>
    </linearGradient>
    <radialGradient id="haze" cx="50%" cy="44%" r="35%">
      <stop offset="0%" stop-color="{HAZE}" stop-opacity="{HAZE_OP}"/>
      <stop offset="100%" stop-color="{HAZE}" stop-opacity="0"/>
    </radialGradient>""" + vignette("vig", inner=50, alpha=0.7 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#sky)"/>',
         f'<rect width="{W}" height="{H}" fill="url(#haze)"/>']

    # Sky screentone, densest at the glow.
    s.append(halftone(vx - 500, 0, vx + 500, vy, 22,
                      lambda x, y: 3.2 * max(0.0, 1 - math.hypot(x - vx, (y - vy) * 1.6) / 520),
                      HAZE, TONE_OP))

    # Walls: each side a quad from the screen edge to the far opening.
    top_far, bot_far = vy - 330, vy + 120
    for side in (-1, 1):
        near_x = 0 if side < 0 else W
        far_x = vx + side * far_w
        s.append(f'<path d="{poly([(near_x, -40), (far_x, top_far), (far_x, bot_far), (near_x, H + 40)])}" fill="{WALL}"/>')
        # Floor lines on the wall, converging on the vanishing point.
        for k in range(1, 14):
            t = k / 14
            y0 = -40 + t * (H + 80)
            yf = top_far + t * (bot_far - top_far)
            s.append(f'<path d="M{near_x} {y0:.1f} L{far_x:.1f} {yf:.1f}" stroke="{LINE}" stroke-width="2" opacity="0.9"/>')

    # Signs hang off both walls at perspective depths, nearest largest.
    words = ["ネオン", "夜市", "ラーメン", "電脳", "ホテル", "酒場", "未来", "義体", "ゲーム", "BAR"]
    for i, depth in enumerate([0.08, 0.2, 0.33, 0.47, 0.6, 0.72, 0.82, 0.9]):
        for side in (-1, 1):
            scale = 1 - depth * 0.92
            x_wall = (0 if side < 0 else W) + (vx + side * far_w - (0 if side < 0 else W)) * depth
            h = 520 * scale
            w = 120 * scale
            x = x_wall + side * (30 * scale) - (w if side > 0 else 0)
            y = vy - 330 * (1 - depth) * 0.55 - h * 0.65 + rng.uniform(-60, 60) * scale
            word = words[(i * 2 + (side > 0)) % len(words)]
            color = NEONS[(i + (side > 0)) % 3]
            s.append(sign(x, y, w, h, word, color, w * 0.62, vertical=word != "BAR"))
            # The sign's light, smeared down the wet road.
            ry = vy + 120 + (H - vy - 120) * (1 - scale) * 0.0 + (H - vy) * (1 - depth) * 0.75
            s.append(f'<rect x="{x:.1f}" y="{ry:.1f}" width="{w:.1f}" height="{h * 0.7:.1f}" fill="{color}" opacity="{0.10 * scale + 0.03:.3f}"/>')

    # Road: dark wedge with reflective streaks and a centre line.
    if SIDEWALK:
        s.append(f'<path d="{poly([(vx - far_w, bot_far), (vx + far_w, bot_far), (W, H), (0, H)])}" fill="{SIDEWALK}"/>')
    s.append(f'<path d="{poly([(vx - far_w, bot_far), (vx + far_w, bot_far), (W * 0.82, H), (W * 0.18, H)])}" fill="{ROAD}" opacity="{ROAD_OP}"/>')
    for k in range(8):
        z = (k + 1) / 9
        y = bot_far + (H - bot_far) * z ** 1.6
        hw = far_w + (W * 0.32 - far_w) * z ** 1.6
        s.append(bloom(f"M{vx:.1f} {y:.1f} l0 {18 * z + 6:.1f}", YELLOW, 4 * z + 1, op=0.8, cap="butt"))
        s.append(f'<path d="M{vx - hw:.1f} {y:.1f} H{vx + hw:.1f}" stroke="{CYAN}" stroke-opacity="{0.08 + 0.1 * z:.2f}" stroke-width="2"/>')

    # Overhead cables sagging across the street.
    for k in range(5):
        y = 60 + k * 70
        sag = 90 + k * 25
        s.append(f'<path d="M-20 {y} Q{vx} {y + sag} {W + 20} {y + 15}" fill="none" stroke="{WALL}" stroke-width="5"/>')

    s.append(rain(rng, 900, CYAN, RAIN_OP))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


# ---------------------------------------------------------------- 2. Skyline
def skyline():
    """Megacity silhouette in three planes against a banded sun, over water."""
    rng = random.Random(1988)
    horizon = H * 0.66
    sx, sy, sr = W * 0.6, horizon - 330, 380
    defs = f"""
    <linearGradient id="sky2" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{SKY_TOP}"/><stop offset="70%" stop-color="{SKY_LOW}"/>
      <stop offset="100%" stop-color="{HAZE}" stop-opacity="{SKY_TINT_OP}"/>
    </linearGradient>
    <linearGradient id="sun" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{YELLOW}"/><stop offset="100%" stop-color="{SUN}"/>
    </linearGradient>
    <clipPath id="sunbands">""" + "".join(
        f'<rect x="0" y="{sy - sr + i * 28 + (i * i * 0.9):.1f}" width="{W}" height="{max(4, 26 - i * 1.6):.1f}"/>'
        for i in range(30)) + """</clipPath>""" + vignette("vig2", inner=55, alpha=0.6 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#sky2)"/>']

    # Stars thinning toward the haze.
    for _ in range(140):
        x, y = rng.uniform(0, W), rng.uniform(0, horizon * 0.6)
        s.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rng.uniform(0.8, 2):.1f}" fill="{STAR}" opacity="{rng.uniform(0.1, 0.5) * STAR_OP:.2f}"/>')

    # Banded sun, cut by horizontal slats that widen toward the horizon.
    s.append(f'<circle cx="{sx}" cy="{sy}" r="{sr * 1.5}" fill="{SUN}" opacity="0.10"/>')
    s.append(f'<circle cx="{sx}" cy="{sy}" r="{sr}" fill="url(#sun)" clip-path="url(#sunbands)"/>')

    # Three planes of towers, far (lifted violet) to near (black, cyan-edged).
    # The near plane stays low so the sun clears it.
    planes = [(FAR, 0.55, 420, 90, 0.0), (MID, 0.8, 380, 70, 0.35), (NEAR, 1.0, 300, 55, 0.9)]
    for color, hmul, hmax, wmean, edge in planes:
        x = -40
        while x < W + 40:
            w = rng.uniform(wmean * 0.6, wmean * 1.9)
            h = rng.uniform(hmax * 0.3, hmax) * hmul
            top = horizon - h
            s.append(f'<rect x="{x:.1f}" y="{top:.1f}" width="{w + 1:.1f}" height="{h + 2:.1f}" fill="{color}"/>')
            if edge:
                s.append(f'<path d="M{x:.1f} {horizon:.1f} V{top:.1f} H{x + w:.1f}" fill="none" stroke="{CYAN}" stroke-opacity="{0.35 * edge:.2f}" stroke-width="1.5"/>')
                # Lit windows: a sparse grid, mostly yellow, a few cyan.
                for wy in range(int(top + 14), int(horizon - 10), 22):
                    for wx in range(int(x + 8), int(x + w - 10), 16):
                        if rng.random() < 0.18 * edge:
                            c = YELLOW if rng.random() < 0.8 else CYAN
                            s.append(f'<rect x="{wx}" y="{wy}" width="7" height="10" fill="{c}" opacity="{rng.uniform(0.55, 1):.2f}"/>')
                # Some towers carry an antenna with a beacon.
                if h > hmax * 0.6 and rng.random() < 0.5:
                    ax = x + w / 2
                    s.append(f'<path d="M{ax:.1f} {top:.1f} v-{h * 0.25:.1f}" stroke="{color}" stroke-width="4"/>')
                    s.append(dot(ax, top - h * 0.25, MAGENTA, 4))
            x += w + rng.uniform(-6, 10)

    # A flying-car light trail arcing across the city.
    s.append(bloom(f"M{W * 0.08:.1f} {horizon - 700:.1f} Q{W * 0.22:.1f} {horizon - 800:.1f} {W * 0.36:.1f} {horizon - 760:.1f}",
                   CYAN, 3, op=0.9))
    s.append(dot(W * 0.36, horizon - 760, "#ffffff", 5))

    # Water: the city mirrored, broken into ripples.
    s.append(f'<rect x="0" y="{horizon:.1f}" width="{W}" height="{H - horizon:.1f}" fill="{WATER}"/>')
    for k in range(60):
        y = horizon + 4 + k * (H - horizon) / 60
        for _ in range(6):
            x = rng.uniform(0, W)
            near_sun = abs(x - sx) < sr
            c = rng.choice((SUN, YELLOW) if near_sun else NEONS)
            s.append(f'<path d="M{x:.1f} {y:.1f} h{rng.uniform(30, 160):.1f}" stroke="{c}" stroke-width="2" stroke-opacity="{rng.uniform(0.15, 0.55) * (1 - k / 75):.2f}"/>')
    for k in range(26):
        y = horizon + 10 + k * 15
        hw = sr * (1 - k / 34) * rng.uniform(0.5, 1.0)
        s.append(f'<path d="M{sx - hw:.1f} {y:.1f} H{sx + hw:.1f}" stroke="{YELLOW if k < 8 else SUN}" '
                 f'stroke-width="{6 - k * 0.15:.1f}" stroke-opacity="{0.75 - k * 0.025:.2f}"/>')
    s.append(bloom(f"M0 {horizon:.1f} H{W}", SUN, 2, op=0.8, cap="butt"))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig2)"/>')
    s.append("</svg>")
    return "".join(s)


# ---------------------------------------------------------------- 3. Glitch
def glitch():
    """A sliced, colour-split title card with scanlines and HUD furniture."""
    rng = random.Random(404)
    cx, cy = W / 2, H * 0.52
    title = f'<text x="{cx}" y="{cy}" font-family="{JP}" font-weight="900" font-size="300" text-anchor="middle" letter-spacing="10">{TITLE}</text>'
    bands = []
    y = cy - 260
    while y < cy + 80:
        h = rng.uniform(14, 70)
        bands.append((y, h, rng.choice((0, 0, 0, rng.uniform(-90, 90)))))
        y += h
    defs = "".join(f'<clipPath id="b{i}"><rect x="0" y="{y:.1f}" width="{W}" height="{h:.1f}"/></clipPath>'
                   for i, (y, h, _) in enumerate(bands))
    defs += f'<g id="title">{title}</g>' + vignette("vig3", inner=50, alpha=0.75 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="{PAGE}"/>']

    # Background: faint grid and columns of scrolling hex.
    s.append(f'<g stroke="{GRID}" stroke-width="1" opacity="0.7">' +
             "".join(f'<path d="M{x} 0 V{H}"/>' for x in range(0, W, 80)) +
             "".join(f'<path d="M0 {y} H{W}"/>' for y in range(0, H, 80)) + "</g>")
    for col in range(0, W, 46):
        if abs(col - cx) < 620:
            continue
        rows = []
        for r in range(rng.randint(8, 28)):
            rows.append(f'<tspan x="{col}" dy="26">{rng.getrandbits(16):04X}</tspan>')
        s.append(f'<text x="{col}" y="{rng.uniform(-200, 600):.0f}" font-family="{HUD}" font-size="18" '
                 f'fill="{CYAN}" opacity="{rng.uniform(0.08, 0.3):.2f}">{"".join(rows)}</text>')

    # Title: magenta and cyan split copies, then the white core, band by band.
    for i, (_, _, dx) in enumerate(bands):
        for color, off, op in ((MAGENTA, 12, 0.85), (CYAN, -12, 0.85), (CORE, 0, 1.0)):
            s.append(f'<g clip-path="url(#b{i})"><use href="#title" x="{dx + off:.1f}" fill="{color}" opacity="{op}"/></g>')

    # Displaced slabs of pure colour, as if the frame tore.
    for _ in range(14):
        y = rng.uniform(cy - 320, cy + 160)
        s.append(f'<rect x="{rng.uniform(0, W - 600):.0f}" y="{y:.0f}" width="{rng.uniform(80, 600):.0f}" height="{rng.uniform(3, 14):.0f}" '
                 f'fill="{rng.choice(NEONS)}" opacity="{rng.uniform(0.35, 0.9):.2f}"/>')

    # Caption strip and HUD brackets.
    s.append(f'<rect x="{cx - 430}" y="{cy + 70}" width="860" height="64" fill="{YELLOW}"/>')
    s.append(f'<text x="{cx}" y="{cy + 115}" font-family="{HUD}" font-weight="700" font-size="34" text-anchor="middle" '
             f'fill="{INK_DARK}" letter-spacing="8">{CAPTION}</text>')
    m, L = 90, 120
    for (x, y, sx, sy) in ((m, m, 1, 1), (W - m, m, -1, 1), (m, H - m, 1, -1), (W - m, H - m, -1, -1)):
        s.append(bloom(f"M{x} {y + sy * L} V{y} H{x + sx * L}", CYAN, 3, cap="square"))
    s.append(f'<text x="{m + 20}" y="{H - m - 20}" font-family="{HUD}" font-size="22" fill="{MAGENTA}" letter-spacing="4">NODE 07 // SIGNAL LOST</text>')

    # Scanlines over everything.
    s.append(f'<g fill="{SCAN}" opacity="{SCAN_OP}">' + "".join(f'<rect x="0" y="{y}" width="{W}" height="2"/>' for y in range(0, H, 6)) + "</g>")
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig3)"/>')
    s.append("</svg>")
    return "".join(s)


# ---------------------------------------------------------------- 4. Digital Rain
def digital_rain():
    """Columns of falling code in three depths: each stream a bright head and a
    fading tail of katakana and digits, a few streams in the spot colour as glitches,
    the city a dark silhouette at the foot of the rain."""
    rng = random.Random(1999)
    glyphs = "ｱｲｳｴｵｶｷｸｹｺｻｼｽｾｿﾀﾁﾂﾃﾄﾅﾆﾇﾈﾉﾊﾋﾌﾍﾎﾏﾐﾑﾒﾓﾔﾕﾖﾗﾘﾙﾚﾛﾜﾝ0123456789Z:.=*+"
    defs = f"""
    <linearGradient id="rsky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{SKY_TOP}"/><stop offset="100%" stop-color="{SKY_LOW}"/>
    </linearGradient>
    <radialGradient id="rhaze" cx="50%" cy="100%" r="70%">
      <stop offset="0%" stop-color="{HAZE}" stop-opacity="{HAZE_OP * 0.6}"/>
      <stop offset="100%" stop-color="{HAZE}" stop-opacity="0"/>
    </radialGradient>""" + vignette("rvig", inner=45, alpha=0.75 * VIG)
    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#rsky)"/>',
         f'<rect width="{W}" height="{H}" fill="url(#rhaze)"/>']

    def stream(x, size, op, color, head):
        """One column: a run of glyphs ending in a bright head, fading upward."""
        n = rng.randint(8, 34)
        y_end = rng.uniform(-100, H + 200)
        out = [f'<g font-family="{JP}" font-weight="700" font-size="{size:.0f}" text-anchor="middle">']
        for k in range(n):
            y = y_end - (n - 1 - k) * size * 1.05
            if y < -size or y > H + size:
                continue
            fade = (k + 1) / n
            ch = rng.choice(glyphs)
            if k == n - 1:
                out.append(f'<text x="{x:.1f}" y="{y:.1f}" fill="{color}" opacity="{0.35 * op:.2f}" '
                           f'stroke="{color}" stroke-width="{size * 0.25:.1f}" stroke-opacity="{0.25 * op:.2f}">{ch}</text>')
                out.append(f'<text x="{x:.1f}" y="{y:.1f}" fill="{head}" opacity="{op:.2f}">{ch}</text>')
            else:
                out.append(f'<text x="{x:.1f}" y="{y:.1f}" fill="{color}" opacity="{op * fade ** 1.6:.2f}">{ch}</text>')
        out.append("</g>")
        return "".join(out)

    # Far to near: small and dim, then larger and brighter. A few streams in
    # each plane take the spot colour: the glitch in the code.
    for size, op, pitch, chance in ((18, 0.35, 22, 0.75), (28, 0.6, 38, 0.55), (44, 0.95, 70, 0.4)):
        x = rng.uniform(0, pitch)
        while x < W:
            if rng.random() < chance:
                color = MAGENTA if rng.random() < 0.06 else CYAN
                s.append(stream(x, size, op, color, CORE if color == CYAN else "#ffffff"))
            x += pitch

    # Torn scan slabs, as Glitch tears its title.
    for _ in range(10):
        s.append(f'<rect x="{rng.uniform(0, W - 500):.0f}" y="{rng.uniform(0, H):.0f}" width="{rng.uniform(80, 500):.0f}" '
                 f'height="{rng.uniform(2, 8):.0f}" fill="{rng.choice((CYAN, MAGENTA, YELLOW))}" opacity="{rng.uniform(0.3, 0.8):.2f}"/>')

    # The city at the foot of the rain: one dark plane, its edges traced in code green.
    horizon = H * 0.9
    x = -40
    while x < W + 40:
        w = rng.uniform(40, 130)
        h = rng.uniform(60, 260)
        s.append(f'<rect x="{x:.1f}" y="{horizon - h:.1f}" width="{w + 1:.1f}" height="{H - horizon + h + 2:.1f}" fill="{NEAR}"/>')
        s.append(f'<path d="M{x:.1f} {horizon:.1f} V{horizon - h:.1f} H{x + w:.1f}" fill="none" stroke="{CYAN}" stroke-opacity="0.35" stroke-width="1.5"/>')
        x += w + rng.uniform(-6, 8)

    # HUD brackets, as on Glitch.
    m, L = 90, 120
    for (x0, y0, sx, sy) in ((m, m, 1, 1), (W - m, m, -1, 1)):
        s.append(bloom(f"M{x0} {y0 + sy * L} V{y0} H{x0 + sx * L}", CYAN, 3, cap="square"))
    s.append(f'<text x="{W - m - 20}" y="{m + 50}" font-family="{HUD}" font-size="22" fill="{MAGENTA}" '
             f'letter-spacing="4" text-anchor="end">STREAM 0x1F // DECODING</text>')

    s.append(f'<g fill="{SCAN}" opacity="{SCAN_OP}">' + "".join(f'<rect x="0" y="{y}" width="{W}" height="2"/>' for y in range(0, H, 6)) + "</g>")
    s.append(f'<rect width="{W}" height="{H}" fill="url(#rvig)"/>')
    s.append("</svg>")
    return "".join(s)


SCENE_FNS = {"1-neon-alley": alley, "2-skyline": skyline, "3-glitch": glitch, "1-digital-rain": digital_rain}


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
        for fname in VARIANTS[name].get("SCENES", ("1-neon-alley", "2-skyline", "3-glitch")):
            render(SCENE_FNS[fname](), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
