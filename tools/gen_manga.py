#!/usr/bin/env python3
"""Manga theme wallpapers: Focus Lines, Page Panels, Impact.

Original generated vector art -- black ink on newsprint with a red spot colour,
in the manner of a manga page or a comic-book splash. Seeded RNG, so output is
reproducible. Two variants share the artwork:

    light  Manga        ink on newsprint
    night  Manga Night  the page printed white-on-black, as manga does for night

    updraft-day  Updraft Day  the light pages in Updraft's colours: navy ink on
                                 cool newsprint, an ice teal-cyan spot

    ./gen_manga.py [light|night|updraft-day|all] [outdir]
        # default: all, into ../omarchy/themes/<theme>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, header, poly, render

# PAPER is the page ground and INK what is drawn on it; night swaps them. The
# rest are the few things that must not simply invert: a negative skyline reads
# as a photo negative, and a pale "shadow" on a dark page reads as a glow.
VARIANTS = {
    "light": {
        "theme": "manga",
        "PAPER": "#f6f1e4", "PAPER_SHADE": "#e9e1cc", "INK": "#141414",
        "RED": "#d62828", "YELLOW": "#ffd23f",
        "SHADOW": "#141414", "MOON": "#d62828",
        "BUILDING": "#141414", "BUILDING_EDGE": "none", "WINDOW": "#f6f1e4",
        "MENACE_DOT": 4.4,
    },
    # Updraft Day: the same pages in Updraft's colours -- cool newsprint,
    # navy ink, an ice teal-cyan spot colour in place of the red. Same art,
    # nothing from the game.
    "updraft-day": {
        "theme": "updraft-day",
        "PAPER": "#eef3f6", "PAPER_SHADE": "#dbe5eb", "INK": "#0f1d2e",
        "RED": "#0e8fae", "YELLOW": "#7fe3f3",
        "SHADOW": "#0f1d2e", "MOON": "#0e8fae",
        "BUILDING": "#0f1d2e", "BUILDING_EDGE": "none", "WINDOW": "#eef3f6",
        "MENACE_DOT": 4.4,
    },
    "night": {
        "theme": "manga-night",
        "PAPER": "#141414", "PAPER_SHADE": "#1f1f1f", "INK": "#efe8d8",
        "RED": "#e63946", "YELLOW": "#ffd23f",
        "SHADOW": "#3a3a3a", "MOON": "#efe8d8",
        "BUILDING": "#050505", "BUILDING_EDGE": "#efe8d8", "WINDOW": "#ffd23f",
        # Pale dots on a dark page lighten it: the menacing panel has to stay
        # the darkest, so its tone is much finer at night.
        "MENACE_DOT": 2.0,
    },
}

PAPER = PAPER_SHADE = INK = RED = YELLOW = SHADOW = MOON = BUILDING = BUILDING_EDGE = WINDOW = ""
MENACE_DOT = 0.0


def use_variant(name):
    """Point the module-level colours at one variant before drawing."""
    globals().update({k: v for k, v in VARIANTS[name].items() if k != "theme"})

# Sound effects are lettered in heavy Japanese gothic, as in print manga.
SFX_FONT = "Noto Sans CJK JP, Noto Sans CJK KR, sans-serif"


def paper():
    return f'<rect width="{W}" height="{H}" fill="{PAPER}"/>'


def halftone(x0, y0, x1, y1, step, radius, color=None, op=1.0):
    """Screentone: dots on a 45-degree lattice, sized by radius(x, y)."""
    color = color or INK
    out = []
    row = 0
    y = y0
    while y <= y1 + step:
        x = x0 + (step / 2 if row % 2 else 0)
        while x <= x1 + step:
            r = radius(x, y)
            if r > 0.4:
                out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}"/>')
            x += step
        y += step / 2
        row += 1
    return f'<g fill="{color}" opacity="{op}">' + "".join(out) + "</g>"


def focus_lines(rng, cx, cy, rx, ry, n, reach=(1.0, 1.9), width=(0.003, 0.016)):
    """Shuchusen: ink wedges converging on (cx, cy), stopping short of an
    rx-by-ry ellipse so the centre stays clean paper."""
    R = math.hypot(W, H) * 1.2
    out = []
    for _ in range(n):
        a = rng.uniform(0, 2 * math.pi)
        hw = rng.uniform(*width)
        k = rng.uniform(*reach)
        tip = (cx + rx * k * math.cos(a), cy + ry * k * math.sin(a))
        p1 = (cx + R * math.cos(a - hw), cy + R * math.sin(a - hw))
        p2 = (cx + R * math.cos(a + hw), cy + R * math.sin(a + hw))
        out.append(f'<path d="{poly([p1, tip, p2])}"/>')
    return f'<g fill="{INK}">' + "".join(out) + "</g>"


def burst(cx, cy, r_out, r_in, spikes, rng, rot=0.0):
    """Jagged comic-book explosion outline."""
    pts = []
    for i in range(spikes * 2):
        a = rot + i * math.pi / spikes
        r = r_out * rng.uniform(0.82, 1.0) if i % 2 == 0 else r_in * rng.uniform(0.9, 1.08)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def sfx(text, x, y, size, rot=0, fill=None, stroke=None, sw=None, vertical=False):
    """Lettered sound effect with a knocked-out paper outline."""
    fill = fill or INK
    stroke = stroke or PAPER
    sw = sw if sw is not None else size * 0.09
    mode = ' writing-mode="vertical-rl"' if vertical else ""
    return (
        f'<text x="{x}" y="{y}" font-family="{SFX_FONT}" font-weight="900" '
        f'font-size="{size}" fill="{fill}" stroke="{stroke}" stroke-width="{sw:.1f}" '
        f'stroke-linejoin="round" paint-order="stroke" text-anchor="middle"{mode} '
        f'transform="rotate({rot} {x} {y})">{text}</text>'
    )


# -------------------------------------------------------------- 1. Focus Lines
def focus():
    """Concentrated speed lines closing in on a halftone red sun."""
    rng = random.Random(7)
    cx, cy = W * 0.62, H * 0.46
    s = [header(), paper()]

    # Sun: solid disc inside a ring of red dots that thin out with distance.
    def sun_dots(x, y):
        d = math.hypot(x - cx, y - cy)
        if d < 250 or d > 560:
            return 0
        return 6.5 * (1 - (d - 250) / 310) ** 1.4

    s.append(halftone(cx - 580, cy - 580, cx + 580, cy + 580, 18, sun_dots, RED))
    s.append(f'<circle cx="{cx}" cy="{cy}" r="232" fill="{RED}"/>')

    s.append(focus_lines(rng, cx, cy, 640, 470, 460))

    # A screentone fade along the bottom edge grounds the composition.
    def floor_tone(x, y):
        t = (y - H * 0.80) / (H * 0.20)
        return 0 if t <= 0 else 4.6 * min(1.0, t)

    s.append(halftone(0, H * 0.78, W, H, 14, floor_tone, INK, op=0.9))
    s.append("</svg>")
    return "".join(s)


# -------------------------------------------------------------- 2. Page Panels
def panels():
    """A manga page: slanted panel grid, screentone, speed lines, lettering."""
    rng = random.Random(23)
    M, G, B = 64, 30, 7  # page margin, gutter, panel border
    mid = H * 0.50
    top = (M, mid - G / 2)
    bot = (mid + G / 2, H - M)

    # Gutters slant: each divider is (x at top edge, x at bottom edge).
    def cut(x, lean, y0, y1):
        return (x + lean, x - lean, y0, y1)

    a_b = cut(1480, 70, *top)
    c_d = cut(800, -50, *bot)
    d_e = cut(1820, 60, *bot)

    def quad(left, right, y0, y1):
        """Panel between two dividers (None = page edge)."""
        lt = left[0] + G / 2 if left else M
        lb = left[1] + G / 2 if left else M
        rt = right[0] - G / 2 if right else W - M
        rb = right[1] - G / 2 if right else W - M
        return [(lt, y0), (rt, y0), (rb, y1), (lb, y1)]

    P = {
        "A": quad(None, a_b, *top),
        "B": quad(a_b, None, *top),
        "C": quad(None, c_d, *bot),
        "D": quad(c_d, d_e, *bot),
        "E": quad(d_e, None, *bot),
    }

    defs = "".join(f'<clipPath id="p{k}"><path d="{poly(v)}"/></clipPath>' for k, v in P.items())
    s = [header(defs), paper()]

    def bbox(pts):
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        return min(xs), min(ys), max(xs), max(ys)

    def panel(k, body):
        s.append(f'<g clip-path="url(#p{k})">{body}</g>')

    # A: establishing shot -- tone sky, red sun, ink skyline.
    x0, y0, x1, y1 = bbox(P["A"])
    sky = halftone(x0, y0, x1, y1, 16, lambda x, y: 5.2 * max(0.0, 1 - (y - y0) / (y1 - y0) * 1.25))
    sun = f'<circle cx="{x0 + 1040}" cy="{y0 + 330}" r="150" fill="{MOON}"/>'
    sky_line = []
    x = x0 - 20
    while x < x1:
        w = rng.uniform(70, 190)
        h = rng.uniform(90, 330)
        sky_line.append(f'<rect x="{x:.0f}" y="{y1 - h:.0f}" width="{w:.0f}" height="{h + 10:.0f}" '
                        f'fill="{BUILDING}" stroke="{BUILDING_EDGE}" stroke-width="3"/>')
        # Lit windows knocked out of the silhouette.
        for wy in range(int(y1 - h + 22), int(y1 - 20), 34):
            for wx in range(int(x + 14), int(x + w - 18), 26):
                if rng.random() < 0.35:
                    sky_line.append(f'<rect x="{wx}" y="{wy}" width="10" height="14" fill="{WINDOW}"/>')
        x += w + rng.uniform(-10, 18)
    panel("A", sky + sun + "".join(sky_line))

    # B: menace -- dark screentone and a column of rumbling ゴゴゴ.
    x0, y0, x1, y1 = bbox(P["B"])
    dense = halftone(x0, y0, x1, y1, 12, lambda x, y: MENACE_DOT)
    rumble = "".join(
        sfx("ゴ", x0 + 250 + i * 165, y0 + 190 + i * 105, 175, rot=-12 + i * 4)
        for i in range(4)
    )
    panel("B", f'<rect x="{x0}" y="{y0}" width="{x1 - x0}" height="{y1 - y0}" fill="{PAPER_SHADE}"/>' + dense + rumble)

    # C: focus lines on an empty centre -- the beat before the reveal.
    x0, y0, x1, y1 = bbox(P["C"])
    pcx, pcy = (x0 + x1) / 2, (y0 + y1) / 2
    lines = []
    for _ in range(260):
        a = rng.uniform(0, 2 * math.pi)
        hw = rng.uniform(0.004, 0.02)
        k = rng.uniform(150, 330)
        R = 900
        tip = (pcx + k * math.cos(a), pcy + k * 0.8 * math.sin(a))
        lines.append(poly([(pcx + R * math.cos(a - hw), pcy + R * math.sin(a - hw)), tip,
                           (pcx + R * math.cos(a + hw), pcy + R * math.sin(a + hw))]))
    panel("C", f'<path d="{" ".join(lines)}" fill="{INK}"/>' + sfx("！", pcx, pcy + 70, 210, fill=RED))

    # D: horizontal speed lines with a red slash of motion through them.
    x0, y0, x1, y1 = bbox(P["D"])
    streaks = []
    for _ in range(170):
        y = rng.uniform(y0, y1)
        L = rng.uniform(200, 900)
        x = rng.uniform(x0 - 200, x1)
        t = rng.uniform(1.0, 6.5)
        streaks.append(f'<path d="M{x:.0f} {y:.0f} L{x + L:.0f} {y:.0f}" stroke="{INK}" '
                       f'stroke-width="{t:.1f}" stroke-linecap="round"/>')
    slash = poly([(x0 + 120, y1 - 70), (x1 - 160, y0 + 120), (x1 - 110, y0 + 170), (x0 + 170, y1 - 20)])
    panel("D", "".join(streaks) + f'<path d="{slash}" fill="{RED}" stroke="{INK}" stroke-width="6"/>'
          + sfx("シュッ", x0 + 400, y0 + 210, 150, rot=-8))

    # E: Ben-Day dots behind a stacked exclamation, comic-book style.
    x0, y0, x1, y1 = bbox(P["E"])
    benday = halftone(x0, y0, x1, y1, 22, lambda x, y: 6.0, RED, op=0.85)
    panel("E", benday + sfx("ドン", (x0 + x1) / 2, (y0 + y1) / 2 + 80, 220, rot=6))

    # Panel borders last, so ink sits on top of every fill.
    for v in P.values():
        s.append(f'<path d="{poly(v)}" fill="none" stroke="{INK}" stroke-width="{B}" stroke-linejoin="miter"/>')
    s.append("</svg>")
    return "".join(s)


# ------------------------------------------------------------------- 3. Impact
def impact():
    """Comic-book splash: Ben-Day field, action lines, a lettered burst."""
    rng = random.Random(41)
    cx, cy = W * 0.5, H * 0.48
    s = [header(), paper()]

    # Ben-Day dots swell toward the edges, leaving the middle clean.
    def edge_dots(x, y):
        d = math.hypot((x - cx) / W, (y - cy) / H)
        return max(0.0, min(7.5, (d - 0.24) * 30))

    s.append(halftone(0, 0, W, H, 24, edge_dots, RED, op=0.9))
    s.append(focus_lines(rng, cx, cy, 700, 520, 180, reach=(1.0, 1.5), width=(0.002, 0.008)))

    outer = burst(cx, cy, 600, 380, 16, rng, rot=0.1)
    inner = burst(cx, cy, 440, 300, 13, rng, rot=0.3)
    shadow = [(x + 26, y + 26) for x, y in outer]
    s.append(f'<path d="{poly(shadow)}" fill="{SHADOW}"/>')
    s.append(f'<path d="{poly(outer)}" fill="{YELLOW}" stroke="{INK}" stroke-width="12" stroke-linejoin="miter"/>')
    s.append(f'<path d="{poly(inner)}" fill="{RED}" stroke="{INK}" stroke-width="8" stroke-linejoin="miter"/>')
    s.append(sfx("ドン！", cx + 20, cy + 85, 230, rot=-8, fill=PAPER, stroke=INK, sw=22))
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
        render(focus(), os.path.join(out, "1-focus-lines.png"))
        render(panels(), os.path.join(out, "2-page-panels.png"))
        render(impact(), os.path.join(out, "3-impact.png"))


if __name__ == "__main__":
    main()
