#!/usr/bin/env python3
"""Updraft theme wallpapers: Updraft, Dash, Tailwind.

Original generated vector art -- no character, logo, ability icon or any other
game asset; only the mood: wind, speed and cold air in an ice-cyan, white and
mint palette on deep night navy. Seeded RNG, so output is reproducible.

    1-updraft   wind ribbons rising from the bottom edge and curling away,
                with drifting motes, like air pulled up a cliff face
    2-dash      a burst of horizontal speed streaks, bright at the leading
                edge and thinning out behind, over a faint horizon line
    3-tailwind  a gust spiralling in from the edge: long ribbons wound round
                an empty centre, small slivers of light caught in the turn

    ./gen_updraft.py [outdir]     # default: ../omarchy/themes/updraft/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import H, W, bloom, dot, header, render, vignette

BG0 = "#060b12"     # darker_background
BG1 = "#10203a"     # a lighter navy toward the top
ICE = "#67e8f9"     # accent
WHITE = "#f2fbff"
MINT = "#5eead4"
STEEL = "#3e5570"   # muted


def ground(defs_extra=""):
    defs = f"""
    <linearGradient id="bg" x1="0" y1="0" x2="0.4" y2="1">
      <stop offset="0%" stop-color="{BG1}"/><stop offset="100%" stop-color="{BG0}"/>
    </linearGradient>""" + vignette("vig", inner=52, alpha=0.6) + defs_extra
    return [header(defs), f'<rect width="{W}" height="{H}" fill="url(#bg)"/>']


def finish(s):
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


def ribbon(points):
    """A smooth path through points (Catmull-Rom as cubic Beziers)."""
    d = f"M{points[0][0]:.1f} {points[0][1]:.1f}"
    for i in range(len(points) - 1):
        p0 = points[max(0, i - 1)]
        p1, p2 = points[i], points[i + 1]
        p3 = points[min(len(points) - 1, i + 2)]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f" C{c1[0]:.1f} {c1[1]:.1f} {c2[0]:.1f} {c2[1]:.1f} {p2[0]:.1f} {p2[1]:.1f}"
    return d


def motes(rng, n, x0, x1, y0, y1, colors):
    return "".join(dot(rng.uniform(x0, x1), rng.uniform(y0, y1), rng.choice(colors), rng.uniform(1.2, 3.2),
                       rng.uniform(0.25, 0.8)) for _ in range(n))


# ------------------------------------------------------------------ 1 updraft

def updraft():
    rng = random.Random(11)
    s = ground()
    # Faint cold haze rising off the bottom.
    s.append(f'<rect y="{H * 0.55:.0f}" width="{W}" height="{H * 0.45:.0f}" fill="{ICE}" opacity="0.035"/>')
    for k in range(26):
        x = rng.uniform(-100, W + 100)
        sway = rng.uniform(140, 420) * rng.choice((-1, 1))
        top = rng.uniform(H * 0.05, H * 0.45)
        pts = []
        for j in range(7):
            t = j / 6
            y = H + 40 - t * (H + 40 - top)
            pts.append((x + math.sin(t * math.pi * rng.uniform(0.8, 1.4)) * sway + t * t * sway * 0.6, y))
        color = rng.choice((ICE, ICE, WHITE, MINT))
        w = rng.uniform(1.2, 4.2)
        s.append(bloom(ribbon(pts), color, w, op=rng.uniform(0.35, 0.95)))
    s.append(motes(rng, 140, 0, W, 0, H, (WHITE, ICE, MINT)))
    return finish(s)


# ------------------------------------------------------------------ 2 dash

def dash():
    rng = random.Random(22)
    s = ground()
    horizon = H * 0.62
    s.append(f'<path d="M0 {horizon:.0f} L{W} {horizon:.0f}" stroke="{STEEL}" stroke-width="2" opacity="0.5"/>')
    cy = H * 0.5
    head = W * 0.74
    for k in range(70):
        y = cy + rng.gauss(0, H * 0.13)
        length = rng.uniform(W * 0.15, W * 0.62) * (1 - abs(y - cy) / (H * 0.6))
        x1 = head + rng.uniform(-80, 60) - abs(y - cy) * 0.35
        x0 = x1 - length
        color = rng.choice((ICE, ICE, WHITE, MINT))
        w = rng.uniform(1.0, 5.0)
        grad = f"g{k}"
        # Absolute coordinates: a bounding-box gradient on a horizontal line
        # (zero height) doesn't render at all.
        s.append(f'<defs><linearGradient id="{grad}" gradientUnits="userSpaceOnUse" x1="{x0:.1f}" y1="{y:.1f}" x2="{x1:.1f}" y2="{y:.1f}">'
                 f'<stop offset="0%" stop-color="{color}" stop-opacity="0"/>'
                 f'<stop offset="85%" stop-color="{color}" stop-opacity="0.75"/>'
                 f'<stop offset="100%" stop-color="{WHITE}" stop-opacity="1"/></linearGradient></defs>')
        s.append(f'<path d="M{x0:.1f} {y:.1f} L{x1:.1f} {y:.1f}" stroke="url(#{grad})" stroke-width="{w:.1f}" '
                 f'stroke-linecap="round"/>')
    # The leading edge: a bright sliver of air pushed ahead.
    arc = f"M{head + 60:.0f} {cy - 260:.0f} Q{head + 210:.0f} {cy:.0f} {head + 60:.0f} {cy + 260:.0f}"
    s.append(bloom(arc, WHITE, 3.0, op=0.9))
    s.append(bloom(f"M{head + 20:.0f} {cy - 200:.0f} Q{head + 150:.0f} {cy:.0f} {head + 20:.0f} {cy + 200:.0f}", ICE, 2.0, op=0.7))
    s.append(motes(rng, 90, head - 200, W, cy - 340, cy + 340, (WHITE, ICE)))
    return finish(s)


# ------------------------------------------------------------------ 3 tailwind

def tailwind():
    rng = random.Random(33)
    s = ground()
    cx, cy = W * 0.6, H * 0.5
    for k in range(22):
        a0 = rng.uniform(0, 2 * math.pi)
        r0 = rng.uniform(H * 0.7, H * 1.1)
        r1 = rng.uniform(H * 0.12, H * 0.28)
        turns = rng.uniform(0.7, 1.3)
        pts = []
        for j in range(14):
            t = j / 13
            a = a0 + t * turns * 2 * math.pi
            r = r0 + (r1 - r0) * (t ** 0.8)
            pts.append((cx + math.cos(a) * r * 1.35, cy + math.sin(a) * r))
        color = rng.choice((ICE, ICE, WHITE, MINT))
        s.append(bloom(ribbon(pts), color, rng.uniform(1.0, 3.6), op=rng.uniform(0.3, 0.9)))
    # Slivers of light caught in the turn: short tapered strokes along the flow.
    for k in range(34):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(H * 0.25, H * 0.6)
        x, y = cx + math.cos(a) * r * 1.35, cy + math.sin(a) * r
        tang = a + math.pi / 2
        l = rng.uniform(26, 70)
        x2, y2 = x + math.cos(tang) * l, y + math.sin(tang) * l
        nx, ny = math.cos(a) * 4, math.sin(a) * 4
        s.append(f'<path d="M{x:.1f} {y:.1f} Q{(x + x2) / 2 + nx:.1f} {(y + y2) / 2 + ny:.1f} {x2:.1f} {y2:.1f} '
                 f'Q{(x + x2) / 2 - nx:.1f} {(y + y2) / 2 - ny:.1f} {x:.1f} {y:.1f} Z" fill="{WHITE}" '
                 f'opacity="{rng.uniform(0.35, 0.85):.2f}"/>')
    s.append(motes(rng, 120, 0, W, 0, H, (WHITE, ICE, MINT)))
    return finish(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "omarchy", "themes", "updraft", "backgrounds")
    out = os.path.abspath(out)
    print(f"updraft wallpapers -> {out}")
    for fname, fn in (("1-updraft", updraft), ("2-dash", dash), ("3-tailwind", tailwind)):
        render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
