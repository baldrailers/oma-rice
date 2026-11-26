#!/usr/bin/env python3
"""Lightgrid theme wallpapers: The Grid, Light Trails, Light Disc.

Original generated vector art -- no film or brand assets. Seeded RNG, so output
is reproducible. The same three pieces render in either palette: classic Lightgrid
(cyan, program orange) or Lightgrid Red (Ares red, grid ice blue).

    ./gen_lightgrid.py [lightgrid|lightgrid-red] [outdir]
                                # default: lightgrid, ../omarchy/themes/<slug>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, header, hex_pts, poly, render, vignette
from wallpaper import bloom as _bloom

# Lightgrid's halo runs slightly hotter than the Hexmesh default.
LIGHTGRID_PASSES = ((6.0, 0.07), (2.6, 0.16), (1.0, 1.0))


def bloom(d, color, core_w, op=1.0, cap="round", passes=LIGHTGRID_PASSES):
    return _bloom(d, color, core_w, op=op, cap=cap, passes=passes)

# CYAN is the lead light, PALE its white-hot core, ORANGE the counterpoint.
# The names are Lightgrid's; under Ares they carry red, pale red and ice blue.
PALETTES = {
    "lightgrid": {
        "CYAN": "#00d9ff", "PALE": "#7df9ff", "ORANGE": "#ff9d2e",
        "BG0": "#04070a", "BG1": "#0a0f14",
        "STAR": "#dff6ff", "FLOOR": "#0d1c26", "TRAIL_TOP": "#060b10",
        "TRAIL_BOTTOM": "#050a0e", "DISC_BG": "#0b141b",
    },
    "lightgrid-red": {
        "CYAN": "#ff2a3a", "PALE": "#ff8c94", "ORANGE": "#4fd8ff",
        "BG0": "#070304", "BG1": "#0f0708",
        "STAR": "#ffe3e3", "FLOOR": "#24090c", "TRAIL_TOP": "#0d0506",
        "TRAIL_BOTTOM": "#090304", "DISC_BG": "#1a0a0c",
    },
}


def use_palette(name):
    globals().update(PALETTES[name])


use_palette("lightgrid")


# ----------------------------------------------------------------- 1. The Grid
def grid():
    """Perspective grid receding to a lit horizon, under a few cold stars."""
    horizon = H * 0.46
    cx = W / 2
    depth = H - horizon

    defs = f"""
    <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{BG0}"/>
      <stop offset="70%" stop-color="{BG1}"/>
      <stop offset="100%" stop-color="{FLOOR}"/>
    </linearGradient>
    <radialGradient id="hglow" cx="50%" cy="100%" r="75%">
      <stop offset="0%" stop-color="{CYAN}" stop-opacity="0.42"/>
      <stop offset="45%" stop-color="{CYAN}" stop-opacity="0.10"/>
      <stop offset="100%" stop-color="{CYAN}" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="floorfade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{BG1}" stop-opacity="0.95"/>
      <stop offset="35%" stop-color="{BG1}" stop-opacity="0.35"/>
      <stop offset="100%" stop-color="{BG1}" stop-opacity="0"/>
    </linearGradient>""" + vignette("vig", inner=55, alpha=0.62, cy=52, r=78)

    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#sky)"/>']
    # Horizon bloom sits behind the grid.
    s.append(f'<rect x="0" y="0" width="{W}" height="{horizon}" fill="url(#hglow)"/>')

    rnd = random.Random(1982)
    for _ in range(160):
        x = rnd.uniform(0, W)
        y = rnd.uniform(0, horizon * 0.92)
        r = rnd.uniform(0.6, 1.7)
        a = rnd.uniform(0.06, 0.4) * (1 - y / horizon) ** 0.4
        s.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}" fill="{STAR}" opacity="{a:.3f}"/>')

    s.append("<g>")
    # Receding horizontals: y = horizon + depth / z, so they compress upward.
    z = 1.0
    while z < 34:
        y = horizon + depth / z
        if y - horizon < 1.2:
            break
        fade = min(1.0, (y - horizon) / depth) ** 0.62
        s.append(bloom(f"M0 {y:.2f} H{W}", CYAN, 1.3 + 1.9 * fade,
                       op=0.18 + 0.62 * fade, cap="butt"))
        z *= 1.30
    # Verticals converging on the vanishing point.
    span = 26
    for k in range(-span, span + 1):
        xb = cx + k * (W / 9.0)
        fade = 1.0 - min(1.0, abs(k) / (span * 1.15)) ** 1.7
        s.append(bloom(f"M{xb:.1f} {H} L{cx:.1f} {horizon:.2f}", CYAN,
                       1.1 + 1.5 * fade, op=0.20 + 0.55 * fade, cap="butt"))
    s.append("</g>")

    # Wash the far grid back into the haze, then lay the hottest line on top.
    s.append(f'<rect x="0" y="{horizon}" width="{W}" height="{depth * 0.55:.1f}" fill="url(#floorfade)"/>')
    s.append(bloom(f"M0 {horizon:.2f} H{W}", PALE, 2.2, op=0.9, cap="butt"))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


# ------------------------------------------------------------- 2. Light Trails
def trails():
    """Light-cycle jetwalls: right-angle trails with fading tails and hot heads."""
    cell = 80
    defs = f"""
    <linearGradient id="bg2" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="{TRAIL_TOP}"/>
      <stop offset="55%" stop-color="{BG1}"/>
      <stop offset="100%" stop-color="{TRAIL_BOTTOM}"/>
    </linearGradient>""" + vignette("vig2", inner=50, alpha=0.6, r=76)

    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#bg2)"/>']

    # Substrate grid, barely there.
    s.append(f'<g stroke="{CYAN}" stroke-opacity="0.055" stroke-width="1">')
    for x in range(0, W + 1, cell):
        s.append(f'<path d="M{x} 0 V{H}"/>')
    for y in range(0, H + 1, cell):
        s.append(f'<path d="M0 {y} H{W}"/>')
    s.append("</g>")

    rnd = random.Random(11)
    cols, rows = W // cell, H // cell

    def ride(head, axis, sign, legs, lateral_span):
        """Right-angle trail that only ever advances along `axis`, so it reads as
        a cycle crossing the frame rather than a closed box. Built backwards from
        `head` so the hot cycle always lands inside the frame."""
        x, y = head
        pts = [(x, y)]
        on_axis = True  # alternate: retreat along the axis, then jink sideways
        for _ in range(legs):
            if on_axis:
                run = rnd.randint(3, 8)
                if axis == "x":
                    x -= sign * run
                else:
                    y -= sign * run
            else:
                run = rnd.randint(2, 5) * rnd.choice((-1, 1))
                if axis == "x":
                    y = max(-lateral_span, min(rows + lateral_span, y + run))
                else:
                    x = max(-lateral_span, min(cols + lateral_span, x + run))
            pts.append((x, y))
            on_axis = not on_axis
        pts.reverse()
        return pts

    def draw_trail(pts, color, w):
        """Segment by segment, so the tail fades out and the head burns."""
        n = len(pts) - 1
        out = []
        for i in range(n):
            t = (i + 1) / n  # 0 at tail, 1 at head
            op = 0.05 + 0.95 * t ** 2.2
            (x0, y0), (x1, y1) = pts[i], pts[i + 1]
            out.append(bloom(f"M{x0 * cell} {y0 * cell} L{x1 * cell} {y1 * cell}",
                             color, w * (0.55 + 0.45 * t), op=op, cap="square"))
        hx, hy = pts[-1]
        # The cycle itself: hot core inside a wide halo.
        out.append(f'<circle cx="{hx * cell}" cy="{hy * cell}" r="{w * 5.5:.1f}" fill="{color}" opacity="0.10"/>')
        out.append(f'<circle cx="{hx * cell}" cy="{hy * cell}" r="{w * 2.2:.1f}" fill="{color}" opacity="0.30"/>')
        out.append(f'<circle cx="{hx * cell}" cy="{hy * cell}" r="{w * 0.85:.1f}" fill="#ffffff" opacity="0.95"/>')
        return "".join(out)

    # head cell, advance axis, direction, legs, lateral clamp, colour, width
    riders = [
        ((int(cols * 0.70), int(rows * 0.30)), "x", 1, 13, 3, CYAN, 5.0),
        ((int(cols * 0.34), int(rows * 0.66)), "x", -1, 11, 3, ORANGE, 4.4),
        ((int(cols * 0.82), int(rows * 0.82)), "y", 1, 9, 4, PALE, 2.8),
        ((int(cols * 0.22), int(rows * 0.88)), "x", 1, 10, 3, CYAN, 3.4),
        ((int(cols * 0.10), int(rows * 0.52)), "y", 1, 8, 3, ORANGE, 2.2),
    ]
    for head, axis, sign, legs, span, color, w in riders:
        s.append(draw_trail(ride(head, axis, sign, legs, span), color, w))

    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig2)"/>')
    s.append("</svg>")
    return "".join(s)


# ------------------------------------------------------------ 3. Light Disc
def disc():
    """Concentric ticked rings on a dark field, cut by a faint horizon."""
    cx, cy = W / 2, H / 2
    defs = f"""
    <radialGradient id="bg3" cx="50%" cy="50%" r="70%">
      <stop offset="0%" stop-color="{DISC_BG}"/>
      <stop offset="100%" stop-color="{BG0}"/>
    </radialGradient>
    <radialGradient id="core" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="{CYAN}" stop-opacity="0.22"/>
      <stop offset="60%" stop-color="{CYAN}" stop-opacity="0.05"/>
      <stop offset="100%" stop-color="{CYAN}" stop-opacity="0"/>
    </radialGradient>""" + vignette("vig3", inner=45, alpha=0.7, r=72)

    s = [header(defs), f'<rect width="{W}" height="{H}" fill="url(#bg3)"/>']
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{H * 0.42:.1f}" fill="url(#core)"/>')

    # Concentric rings, drawn as two arcs so the bloom helper can stroke them.
    for r, w, op in ((H * 0.30, 3.4, 1.0), (H * 0.255, 1.2, 0.5),
                     (H * 0.335, 1.0, 0.34), (H * 0.13, 1.6, 0.6)):
        s.append(bloom(
            f"M{cx - r:.1f} {cy:.1f} "
            f"a{r:.1f} {r:.1f} 0 1 0 {2 * r:.1f} 0 "
            f"a{r:.1f} {r:.1f} 0 1 0 {-2 * r:.1f} 0", CYAN, w, op=op))

    # Radial ticks between the two inner rings, every sixth one hot.
    R0, R1 = H * 0.255, H * 0.30
    for i in range(48):
        a = i * math.pi / 24
        hot = (i % 6 == 0)
        x0, y0 = cx + R0 * math.cos(a), cy + R0 * math.sin(a)
        x1, y1 = cx + R1 * math.cos(a), cy + R1 * math.sin(a)
        s.append(bloom(f"M{x0:.1f} {y0:.1f} L{x1:.1f} {y1:.1f}",
                       PALE if hot else CYAN, 2.4 if hot else 1.1,
                       op=0.85 if hot else 0.3, cap="butt"))

    s.append(bloom(f"M0 {cy:.1f} H{W}", CYAN, 1.4, op=0.30, cap="butt"))
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig3)"/>')
    s.append("</svg>")
    return "".join(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    args = sys.argv[1:]
    slug = args.pop(0) if args and args[0] in PALETTES else "lightgrid"
    use_palette(slug)
    out = args[0] if args else os.path.join(
        here, "..", "omarchy", "themes", slug, "backgrounds")
    out = os.path.abspath(out)
    print(f"{slug} wallpapers -> {out}")
    for name, fn in (("1-the-grid", grid),
                     ("2-light-trails", trails),
                     ("3-light-disc", disc)):
        render(fn(), os.path.join(out, name + ".png"))


if __name__ == "__main__":
    main()
