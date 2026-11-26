#!/usr/bin/env python3
"""Hexmesh theme wallpapers: Hex Mesh, Attack Graph, Iso Field.

Original generated vector art -- no brand assets. Seeded RNG, so output is
reproducible. Two variants share the artwork:

    dark  Hexmesh      lime light on node black
    day   Hexmesh Day  the same network inked in deep green on pale slate

    ./gen_hexmesh.py [dark|day|all] [outdir]
        # default: all, into ../omarchy/themes/<theme>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, bloom, dot, header, hex_pts, poly, render, vignette

# Lime is light: on a pale ground it washes out, so the day plate inks the
# network in deeper greens and keeps the glow down (bloom on light reads as
# smudge). LINE scales the faint lattice strokes up to stay visible on paper.
VARIANTS = {
    "dark": {
        "theme": "hexmesh",
        "LIME": "#9fef00", "BRIGHT": "#c5f467", "AQUA": "#2ee7b6",
        "AMBER": "#ffaf00", "RED": "#ff3e3e", "BG0": "#0b121f", "BG1": "#111927",
        "VIG": 0.66, "GLOW": 1.0, "LINE": 1.0,
    },
    "day": {
        "theme": "hexmesh-day",
        "LIME": "#4f8f00", "BRIGHT": "#2f6b00", "AQUA": "#0e9c78",
        "AMBER": "#c98a00", "RED": "#d42a2a", "BG0": "#e4e9f0", "BG1": "#f2f5f9",
        "VIG": 0.10, "GLOW": 0.35, "LINE": 1.8,
    },
}
LIME = BRIGHT = AQUA = AMBER = RED = BG0 = BG1 = ""
VIG = GLOW = LINE = 1.0
BASE_DEFS = ""


def use_variant(name):
    """Point the module-level colours at one variant before drawing."""
    global BASE_DEFS
    globals().update({k: v for k, v in VARIANTS[name].items() if k != "theme"})
    BASE_DEFS = f"""
    <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%" stop-color="{BG0}"/>
      <stop offset="55%" stop-color="{BG1}"/>
      <stop offset="100%" stop-color="{BG0}"/>
    </linearGradient>""" + vignette("vig", inner=48, alpha=VIG)


def glow(d, color, w, op=1.0, cap="round"):
    """bloom() with the halo scaled by the variant's GLOW."""
    return bloom(d, color, w, op=op, cap=cap,
                 passes=((6.0, 0.06 * GLOW), (2.6, 0.14 * GLOW), (1.0, 1.0)))


# ------------------------------------------------------------------ 1. Hex Mesh
def hexmesh():
    """Hexagon lattice brightening toward a lime glow, with lit 'owned' cells."""
    R = 78
    gx, gy = W * 0.30, H * 0.38  # where the glow sits
    defs = BASE_DEFS + f"""
    <radialGradient id="lime" cx="30%" cy="38%" r="58%">
      <stop offset="0%" stop-color="{LIME}" stop-opacity="0.20"/>
      <stop offset="45%" stop-color="{AQUA}" stop-opacity="0.06"/>
      <stop offset="100%" stop-color="{LIME}" stop-opacity="0"/>
    </radialGradient>"""

    s = [header(defs),
         f'<rect width="{W}" height="{H}" fill="url(#bg)"/>',
         f'<rect width="{W}" height="{H}" fill="url(#lime)"/>']

    rnd = random.Random(1337)
    maxd = math.hypot(W, H) * 0.62

    # Flat-top hex lattice: columns step 1.5R, alternate columns offset by
    # half a row so the cells interlock.
    cells = []
    col = -1
    x = -R
    while x < W + R * 2:
        col += 1
        y = -R + (R * math.sqrt(3) / 2 if col % 2 else 0)
        while y < H + R * 2:
            cells.append((x, y))
            y += R * math.sqrt(3)
        x += R * 1.5

    def nearness(cx, cy):
        return 1.0 - min(1.0, math.hypot(cx - gx, cy - gy) / maxd)

    for cx, cy in cells:
        op = min(1.0, (0.06 + 0.55 * nearness(cx, cy) ** 1.8) * LINE)
        s.append(f'<path d="{poly(hex_pts(cx, cy, R * 0.94))}" fill="none" '
                 f'stroke="{LIME}" stroke-width="1.15" stroke-opacity="{op:.3f}"/>')

    for cx, cy in cells:
        near = nearness(cx, cy)
        if rnd.random() > 0.055 + 0.10 * near:
            continue
        color, fill = (AQUA, 0.05) if rnd.random() < 0.3 else (LIME, 0.07)
        d = poly(hex_pts(cx, cy, R * 0.94))
        s.append(f'<path d="{d}" fill="{color}" fill-opacity="{fill:.3f}"/>')
        s.append(glow(d, color, 1.7, op=0.45 + 0.45 * near, cap="square"))

    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


# --------------------------------------------------------------- 2. Attack Graph
def graph():
    """A node network with one lit path from an entry node to a root node."""
    s = [header(BASE_DEFS), f'<rect width="{W}" height="{H}" fill="url(#bg)"/>']
    rnd = random.Random(451)

    # Poisson-ish scatter so nodes never clump.
    nodes = []
    tries = 0
    while len(nodes) < 105 and tries < 9000:
        tries += 1
        p = (rnd.uniform(60, W - 60), rnd.uniform(60, H - 60))
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 132 for q in nodes):
            nodes.append(p)

    edges = [(i, j)
             for i, a in enumerate(nodes)
             for j, b in enumerate(nodes[i + 1:], i + 1)
             if math.hypot(a[0] - b[0], a[1] - b[1]) < 235]

    for i, j in edges:
        (x0, y0), (x1, y1) = nodes[i], nodes[j]
        s.append(f'<path d="M{x0:.1f} {y0:.1f} L{x1:.1f} {y1:.1f}" stroke="{LIME}" '
                 f'stroke-width="1" stroke-opacity="{rnd.uniform(0.06, 0.16) * LINE:.3f}"/>')

    # Greedy walk left to right, biased toward the vertical middle so the lit
    # path crosses the plate rather than hugging an edge.
    adj = {}
    for i, j in edges:
        adj.setdefault(i, []).append(j)
        adj.setdefault(j, []).append(i)
    mid = H * 0.5
    start = min(range(len(nodes)),
                key=lambda i: nodes[i][0] + abs(nodes[i][1] - mid) * 1.1)
    path, cur, seen = [start], start, {start}
    while True:
        nxt = [n for n in adj.get(cur, [])
               if n not in seen and nodes[n][0] > nodes[cur][0] - 30]
        if not nxt:
            break
        cur = max(nxt, key=lambda n: nodes[n][0]
                  - abs(nodes[n][1] - nodes[cur][1]) * 0.45
                  - abs(nodes[n][1] - mid) * 0.55)
        path.append(cur)
        seen.add(cur)

    for a, b in zip(path, path[1:]):
        (x0, y0), (x1, y1) = nodes[a], nodes[b]
        s.append(glow(f"M{x0:.1f} {y0:.1f} L{x1:.1f} {y1:.1f}", BRIGHT, 2.0, op=0.85))

    on_path = set(path)
    flagged = set(rnd.sample([i for i in range(len(nodes)) if i not in on_path], 11))
    for i, (x, y) in enumerate(nodes):
        if i in on_path:
            s.append(dot(x, y, BRIGHT, 5.0, 0.95))
        elif i in flagged:
            s.append(dot(x, y, RED if rnd.random() < 0.35 else AMBER, 4.2, 0.85))
        else:
            s.append(dot(x, y, LIME, 3.0, 0.35))

    # Entry and root markers at the ends of the lit path.
    for idx, col in ((path[0], AQUA), (path[-1], RED)):
        x, y = nodes[idx]
        s.append(f'<path d="{poly(hex_pts(x, y, 26))}" fill="none" stroke="{col}" '
                 f'stroke-width="2" stroke-opacity="0.75"/>')
        s.append(f'<path d="{poly(hex_pts(x, y, 34))}" fill="none" stroke="{col}" '
                 f'stroke-width="1" stroke-opacity="0.28"/>')

    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


# ----------------------------------------------------------------- 3. Iso Field
def isofield():
    """Hexagons split into three rhombi read as a field of cubes.

    Density rises toward the bottom so the navy still carries most of the plate.
    """
    R = 74
    defs = BASE_DEFS + f"""
    <radialGradient id="up" cx="50%" cy="88%" r="70%">
      <stop offset="0%" stop-color="{LIME}" stop-opacity="0.17"/>
      <stop offset="55%" stop-color="{AQUA}" stop-opacity="0.05"/>
      <stop offset="100%" stop-color="{LIME}" stop-opacity="0"/>
    </radialGradient>"""

    s = [header(defs),
         f'<rect width="{W}" height="{H}" fill="url(#bg)"/>',
         f'<rect width="{W}" height="{H}" fill="url(#up)"/>']

    rnd = random.Random(90210)
    # Identical geometry everywhere, so the implied lighting stays consistent.
    faces = ((0, 0.075), (2, 0.034), (4, 0.013))

    col = -1
    x = -R
    while x < W + R * 2:
        col += 1
        y = -R + (R * math.sqrt(3) / 2 if col % 2 else 0)
        while y < H + R * 2:
            density = 0.10 + 0.62 * max(0.0, min(1.0, y / H)) ** 1.7
            if rnd.random() < density:
                v = hex_pts(x, y, R)
                hot = rnd.random() < 0.05
                edge = BRIGHT if hot else LIME
                for k, alpha in faces:
                    rhomb = [(x, y), v[k], v[(k + 1) % 6], v[(k + 2) % 6]]
                    s.append(f'<path d="{poly(rhomb)}" fill="{AQUA if hot else LIME}" '
                             f'fill-opacity="{alpha * (2.1 if hot else 1):.3f}"/>')
                s.append(f'<path d="{poly(v)}" fill="none" stroke="{edge}" '
                         f'stroke-width="{1.6 if hot else 1.0}" '
                         f'stroke-opacity="{min(1.0, (0.62 if hot else 0.14) * LINE):.3f}"/>')
                # The three interior spokes that make it read as a cube.
                for k in (0, 2, 4):
                    s.append(f'<path d="M{x:.1f} {y:.1f} L{v[k][0]:.1f} {v[k][1]:.1f}" '
                             f'stroke="{edge}" stroke-width="1" '
                             f'stroke-opacity="{min(1.0, (0.42 if hot else 0.11) * LINE):.3f}"/>')
            y += R * math.sqrt(3)
        x += R * 1.5

    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    names = list(VARIANTS) if which == "all" else [which]
    for name in names:
        use_variant(name)
        theme = VARIANTS[name]["theme"]
        out = sys.argv[2] if len(sys.argv) > 2 else os.path.join(
            here, "..", "omarchy", "themes", theme, "backgrounds")
        out = os.path.abspath(out)
        print(f"{theme} wallpapers -> {out}")
        for fname, fn in (("1-hex-mesh", hexmesh),
                          ("2-attack-graph", graph),
                          ("3-iso-field", isofield)):
            render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
