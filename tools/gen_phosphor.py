#!/usr/bin/env python3
"""Phosphor wallpapers: Boot, Vector, Scope.

Original generated vector art -- no film, game or brand assets. Everything is
drawn as an amber CRT would show it: one phosphor at different drive levels,
glowing lines and lettering, scanlines over the top and a vignette toward the
tube's edge. Seeded RNG, so output is reproducible.

    1-boot     a terminal cold-booting: ROM banner, memory test, READY prompt
    2-vector   vector-arcade wireframe: mountains, a perspective grid, a moon
    3-scope    an oscilloscope: graticule, a Lissajous figure and a sine trace

    ./gen_phosphor.py [outdir]
        # default: ../omarchy/themes/phosphor/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, bloom, header, poly, render, vignette

BG = "#0c0700"
GLOW_BG = "#1f1303"
AMBER = "#ffb000"
HOT = "#ffd480"
DIM = "#7a4d00"
FAINT = "#3d2600"

TERM = "VT323, monospace"


def tube(defs_extra=""):
    """Background: warm black with the faint centre glow of a lit tube."""
    defs = f"""
    <radialGradient id="lit" cx="50%" cy="48%" r="70%">
      <stop offset="0%" stop-color="{GLOW_BG}"/><stop offset="100%" stop-color="{BG}"/>
    </radialGradient>""" + vignette("tvig", inner=55, alpha=0.8) + defs_extra
    return [header(defs), f'<rect width="{W}" height="{H}" fill="url(#lit)"/>']


def finish(s):
    """Scanlines and the tube's vignette over everything."""
    s.append('<g fill="#000" opacity="0.32">' +
             "".join(f'<rect x="0" y="{y}" width="{W}" height="2"/>' for y in range(0, H, 5)) + "</g>")
    s.append(f'<rect width="{W}" height="{H}" fill="url(#tvig)"/>')
    s.append("</svg>")
    return "".join(s)


def glow_text(x, y, t, size, color=AMBER, anchor="start", op=1.0, spacing=2):
    """Lettering with a phosphor halo: a wide faint stroke under the core."""
    esc = t.replace("&", "&amp;").replace("<", "&lt;")
    base = (f'x="{x:.1f}" y="{y:.1f}" font-family="{TERM}" font-size="{size}" text-anchor="{anchor}" '
            f'letter-spacing="{spacing}" xml:space="preserve"')
    return (f'<text {base} fill="{color}" stroke="{color}" stroke-width="{min(size * 0.18, 9):.1f}" '
            f'opacity="{0.16 * op:.2f}">{esc}</text>'
            f'<text {base} fill="{color}" opacity="{op:.2f}">{esc}</text>')


# ---------------------------------------------------------------- 1. Boot
def boot():
    """A terminal cold-booting, the screen filling top-down."""
    s = tube()
    x0, y, lh = 200, 230, 54
    lines = [
        ("PHOSPHOR SYSTEMS  ROM MONITOR V2.1", HOT, 1.0),
        ("(C) 1984  ALL CIRCUITS RESERVED", DIM, 1.0),
        ("", None, 0),
        ("MEMORY TEST ........ 640K OK", AMBER, 1.0),
        ("VIDEO .............. 80x25 AMBER", AMBER, 1.0),
        ("DRIVE A: ........... READY", AMBER, 1.0),
        ("DRIVE B: ........... NO DISK", DIM, 1.0),
        ("SERIAL 0 ........... 2400 BAUD", AMBER, 1.0),
        ("", None, 0),
        ("LOADING KERNEL", AMBER, 1.0),
        ("[################################      ]  84%", AMBER, 1.0),
        ("", None, 0),
        ("READY.", HOT, 1.0),
    ]
    for t, color, op in lines:
        if t:
            s.append(glow_text(x0, y, t, 52, color, op=op))
        y += lh
    # Block cursor after READY.
    s.append(f'<rect x="{x0 + 192}" y="{y - lh - 40}" width="26" height="46" fill="{HOT}"/>')
    s.append(f'<rect x="{x0 + 184}" y="{y - lh - 48}" width="42" height="62" fill="{HOT}" opacity="0.12"/>')

    # A big banner down the right, lettered like a terminal's double-size line.
    s.append(glow_text(W - 200, H - 230, "PHOSPHOR", 230, AMBER, anchor="end", op=0.85, spacing=14))
    s.append(glow_text(W - 205, H - 160, "80 COLUMN  ·  P3 AMBER  ·  HIGH PERSISTENCE", 40, DIM, anchor="end"))
    return finish(s)


# ---------------------------------------------------------------- 2. Vector
def vector():
    """Vector-arcade wireframe: grid floor to the horizon, mountains, a moon."""
    rng = random.Random(1980)
    s = tube()
    hz = H * 0.58
    vx = W / 2

    # Perspective floor: rays to the vanishing point and rungs closing up.
    for k in range(-14, 15):
        x = vx + k * 260
        s.append(bloom(f"M{vx + k * 18:.1f} {hz:.1f} L{x:.1f} {H + 40}", AMBER, 1.6, op=0.45))
    for i in range(1, 14):
        t = (i / 14) ** 2.2
        y = hz + (H - hz) * t
        s.append(bloom(f"M0 {y:.1f} H{W}", AMBER, 1.6, op=0.25 + 0.5 * t))

    # Mountain range in two outlines, the far one dimmer.
    for depth, color, amp, op in ((0, DIM, 260, 0.9), (1, AMBER, 200, 1.0)):
        pts, x = [(-40, hz)], -40
        while x < W + 40:
            x += rng.uniform(90, 220)
            pts.append((x, hz - rng.uniform(0.15, 1.0) * amp * (0.6 if abs(x - vx) < 380 else 1.0)))
        pts.append((W + 40, hz))
        s.append(bloom(poly(pts, close=False), color, 2.2, op=op))

    # Moon: a crescent outline, hatched like vector shading.
    mx, my, r = W * 0.73, H * 0.2, 120
    s.append(bloom(f"M{mx} {my - r} A{r} {r} 0 1 0 {mx} {my + r} A{r * 0.7} {r} 0 1 1 {mx} {my - r} Z", HOT, 2.4))
    for k in range(-3, 4):
        yy = my + k * 28
        s.append(f'<path d="M{mx - r * 0.9:.1f} {yy:.1f} h{r * 0.45:.1f}" stroke="{AMBER}" stroke-width="1.4" opacity="0.35"/>')

    # A wireframe pyramid on the plain, and a few stars.
    px, py, pw, ph = W * 0.3, hz + 150, 260, 230
    apex = (px, py - ph)
    base = [(px - pw / 2, py), (px + pw / 2, py), (px + pw * 0.15, py + 60)]
    s.append(bloom(poly(base), AMBER, 2.2))
    for b in base:
        s.append(bloom(f"M{apex[0]:.1f} {apex[1]:.1f} L{b[0]:.1f} {b[1]:.1f}", AMBER, 2.2))
    for _ in range(70):
        x, y = rng.uniform(0, W), rng.uniform(0, hz - 300)
        s.append(f'<rect x="{x:.0f}" y="{y:.0f}" width="3" height="3" fill="{AMBER}" opacity="{rng.uniform(0.2, 0.8):.2f}"/>')

    s.append(glow_text(120, 130, "SCORE 004980", 48, AMBER))
    s.append(glow_text(W - 120, 130, "HI 031415", 48, DIM, anchor="end"))
    return finish(s)


# ---------------------------------------------------------------- 3. Scope
def scope():
    """An oscilloscope screen: graticule, a Lissajous figure, a sine trace."""
    s = tube()
    gx, gy, gw, gh = 300, 180, W - 600, H - 360
    div = gw / 10

    # Graticule: 10 x 8 divisions, a ticked centre cross.
    grid = []
    for i in range(11):
        grid.append(f'<path d="M{gx + i * div:.1f} {gy} V{gy + gh}"/>')
    for j in range(9):
        grid.append(f'<path d="M{gx} {gy + j * gh / 8:.1f} H{gx + gw}"/>')
    s.append(f'<g stroke="{DIM}" stroke-width="1.5" opacity="0.7">' + "".join(grid) + "</g>")
    cx, cy = gx + gw / 2, gy + gh / 2
    ticks = "".join(f'<path d="M{gx + k * div / 5:.1f} {cy - 8} V{cy + 8}"/>' for k in range(51))
    ticks += "".join(f'<path d="M{cx - 8} {gy + k * gh / 40:.1f} H{cx + 8}"/>' for k in range(41))
    s.append(f'<g stroke="{DIM}" stroke-width="1.5">' + ticks + "</g>")

    # Lissajous figure, 3:2, centred. (A pi/4 phase retraces itself as an open
    # curve; pi/6 gives the closed knot.)
    pts = []
    for k in range(721):
        t = k / 720 * 2 * math.pi
        pts.append((cx + math.sin(3 * t + math.pi / 6) * gh * 0.36, cy + math.sin(2 * t) * gh * 0.36))
    s.append(bloom(poly(pts, close=False), HOT, 2.6))

    # A damped sine sweeping across the lower half.
    pts = []
    for k in range(401):
        x = gx + gw * k / 400
        u = k / 400
        pts.append((x, gy + gh * 0.8 + math.sin(u * 2 * math.pi * 6) * gh * 0.08 * (1 - u * 0.7)))
    s.append(bloom(poly(pts, close=False), AMBER, 2.2, op=0.85))

    # Readouts.
    s.append(glow_text(gx, gy - 40, "CH1  2V/DIV   CH2  2V/DIV   X-Y", 44, AMBER))
    s.append(glow_text(gx + gw, gy - 40, "TRIG ▲ AUTO", 44, DIM, anchor="end"))
    s.append(glow_text(gx, gy + gh + 80, "TIME/DIV 500µs   FREQ 1.000kHz : 1.500kHz", 44, AMBER))
    return finish(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "omarchy", "themes", "phosphor", "backgrounds")
    out = os.path.abspath(out)
    print(f"phosphor wallpapers -> {out}")
    for fname, fn in (("1-boot", boot), ("2-vector", vector), ("3-scope", scope)):
        render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
