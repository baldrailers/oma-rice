#!/usr/bin/env python3
"""Render the Dotmatrix themes' wallpapers: dot-matrix art on true black, or
black ink on paper white for Dotmatrix Day.

    1-ring      a dot-matrix ring lit most of the way round, like a timer,
                with a red dot leading it, over a faint dot field
    2-sphere    a sphere in halftone: each grid dot sized by the light on it
                (on Dotmatrix Day by the shade, as printed halftone)
    3-signal    a waveform of dot columns along the bottom, the last one red

Everything sits on one dot grid, so the pieces read as an LED panel. Colours
come from the theme's colors.toml. Original art; nothing here is a brand mark.

    ./gen_dotmatrix.py [theme ...]     # default: dotmatrix dotmatrix-day
"""

import math
import random
import sys
from pathlib import Path

from dotmatrix import circle, grid
from wallpaper import H, W, header, render

THEMES = Path(__file__).resolve().parents[1] / "omarchy/themes"
PITCH = 32


def mix(a, b, p):
    """p of colour a over colour b."""
    a = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    b = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x * p + y * (1 - p)):02x}" for x, y in zip(a, b))


def colors(theme):
    c = {}
    for line in open(THEMES / theme / "colors.toml"):
        if line.lstrip().startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        c[k.strip()] = v.strip().strip('"')
    # The faint field every piece sits on, and unlit dots a step above it.
    c["field"] = mix(c["foreground"], c["background"], 0.11)
    c["unlit"] = mix(c["foreground"], c["background"], 0.2)
    return c


def snap(v):
    """Nearest grid-cell centre."""
    return PITCH / 2 + round((v - PITCH / 2) / PITCH) * PITCH


def ground(c):
    return header() + f'<rect width="{W}" height="{H}" fill="{c["background"]}"/>'


def ring(c):
    """Dots evenly round the circle (not snapped to the grid, which would
    double the line on the diagonals); the field stays clear of it."""
    cx, cy, R, lit, n = snap(W / 2), snap(H / 2), 400, 0.78, 84
    head = int(n * lit)
    out = [ground(c), grid(W, H, PITCH, 2.2, c["field"],
                           skip=lambda x, y: abs(math.hypot(x - cx, y - cy) - R) < PITCH)]
    for k in range(n):
        a = k / n * math.tau
        x, y = cx + R * math.sin(a), cy - R * math.cos(a)
        if k == head:
            out.append(circle(x, y, 10, c["accent"]))
        elif k < head:
            # The trail brightens towards its head.
            out.append(circle(x, y, 6.5, c["bright_foreground"], 0.3 + 0.7 * (k / head)))
        else:
            out.append(circle(x, y, 5, c["unlit"]))
    return "".join(out) + "</svg>"


def sphere(c):
    pitch = 24
    cx, cy, R = snap(W * 0.64), snap(H * 0.47), 21 * pitch
    light = (-0.55, -0.6, 0.58)
    n = math.sqrt(sum(v * v for v in light))
    light = [v / n for v in light]
    out = [ground(c), grid(W, H, PITCH, 2.2, c["field"],
                           skip=lambda x, y: math.hypot(x - cx, y - cy) < R + PITCH)]
    y = cy - R
    while y <= cy + R:
        x = cx - R
        while x <= cx + R:
            dx, dy = (x - cx) / R, (y - cy) / R
            if dx * dx + dy * dy < 0.99:  # the poles would stand alone
                dz = math.sqrt(1 - dx * dx - dy * dy)
                lum = max(0.0, dx * light[0] + dy * light[1] + dz * light[2])
                if c.get("mode") == "light":
                    lum = 1.0 - lum  # ink where the shade is
                r = (pitch * 0.46) * lum ** 1.4
                if r > 1.6:
                    out.append(circle(x, y, r, c["bright_foreground"]))
                else:
                    # The dark side keeps its outline in dim dots.
                    out.append(circle(x, y, 2.2, c["unlit"]))
            x += pitch
        y += pitch
    # A red dot in orbit, at the sphere's lower right.
    out.append(circle(snap(cx + R * 0.95), snap(cy + R * 0.62), 10, c["accent"]))
    return "".join(out) + "</svg>"


def signal(c):
    rnd = random.Random(7)
    base = snap(H * 0.84)
    cols = int(W / PITCH)
    phase = [rnd.uniform(0, math.tau) for _ in range(3)]

    def level(i):
        t = i / cols
        v = (0.55 * math.sin(t * 9 + phase[0]) + 0.3 * math.sin(t * 23 + phase[1])
             + 0.15 * math.sin(t * 51 + phase[2]))
        env = math.sin(math.pi * min(1, t * 1.15)) ** 0.7
        return max(1, round((0.5 + 0.5 * v) * env * 14))

    heights = {i: level(i) for i in range(cols)}
    last = int(cols * 0.86)
    out = [ground(c), grid(W, H, PITCH, 2.2, c["field"],
                           skip=lambda x, y: y <= base and y > base - heights.get(int(x // PITCH), 0) * PITCH
                           and int(x // PITCH) <= last)]
    for i in range(last + 1):
        x = PITCH / 2 + i * PITCH
        for k in range(heights[i]):
            y = base - k * PITCH
            top = k == heights[i] - 1
            if i == last:
                out.append(circle(x, y, 6, c["accent"]))
            else:
                out.append(circle(x, y, 6 if top else 5, c["bright_foreground"], 1.0 if top else 0.55))
    return "".join(out) + "</svg>"


def main():
    for theme in sys.argv[1:] or ["dotmatrix", "dotmatrix-day"]:
        c = colors(theme)
        for name, build in (("1-ring", ring), ("2-sphere", sphere), ("3-signal", signal)):
            render(build(c), str(THEMES / theme / "backgrounds" / f"{name}.png"))


if __name__ == "__main__":
    main()
