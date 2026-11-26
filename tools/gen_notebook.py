#!/usr/bin/env python3
"""Notebook theme wallpapers: Ruled, Graph, Sticky Notes.

Original generated vector art -- a notebook left open on the desk: pencil and
ballpoint on cream paper, every stroke drawn with a slight hand wobble. Seeded
RNG, so output is reproducible.

    ./gen_notebook.py [outdir]
        # default: ../omarchy/themes/notebook/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, header, render

PAPER = "#fbf9f1"
PAPER_SHADE = "#f1eee2"
DESK = "#d9d4c0"
RULE = "#9fbcd9"
MARGIN = "#e08585"
GRID = "#a9cbd6"
GRAPHITE = "#3a3d42"
BALLPOINT = "#2453b8"
RED_PEN = "#c0392b"
HIGHLIGHT = "#fff07a"
COFFEE = "#8a5a2b"

HAND = "Patrick Hand, Comic Neue, sans-serif"


def esc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


class Hand:
    """Draws the way a hand does: lines that drift a little and never quite
    meet, circles that overshoot where they close."""

    def __init__(self, rng):
        self.rng = rng

    def _noise(self, amp):
        r = self.rng
        waves = [(r.uniform(0.5, 2.2), r.uniform(0, 2 * math.pi), r.uniform(0.3, 1.0)) for _ in range(3)]
        total = sum(w[2] for w in waves)
        return lambda t: amp * sum(a * math.sin(f * t * math.pi * 2 + p) for f, p, a in waves) / total

    def line_d(self, x0, y0, x1, y1, amp=None):
        length = math.hypot(x1 - x0, y1 - y0)
        amp = amp if amp is not None else min(4.0, 0.6 + length * 0.004)
        n = max(6, int(length / 14))
        nx, ny = (-(y1 - y0) / length, (x1 - x0) / length) if length else (0, 0)
        off = self._noise(amp)
        pts = []
        for i in range(n + 1):
            t = i / n
            o = off(t)
            pts.append((x0 + (x1 - x0) * t + nx * o, y0 + (y1 - y0) * t + ny * o))
        return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts)

    def ellipse_d(self, cx, cy, rx, ry, rot=0.0, overshoot=0.18):
        wob = self._noise(0.045)
        a0 = self.rng.uniform(0, 2 * math.pi)
        sweep = 2 * math.pi * (1 + overshoot)
        n = 72
        pts = []
        cr, sr = math.cos(rot), math.sin(rot)
        for i in range(n + 1):
            t = i / n
            a = a0 + sweep * t
            k = 1 + wob(t)
            x, y = rx * k * math.cos(a), ry * k * math.sin(a)
            pts.append((cx + x * cr - y * sr, cy + x * sr + y * cr))
        return "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts)

    def path_d(self, pts, amp=1.2):
        """A polyline through pts, each leg drawn separately by hand."""
        return " ".join(self.line_d(*a, *b, amp=amp) for a, b in zip(pts, pts[1:]))


def pencil(d, w=2.6, color=GRAPHITE, op=0.85):
    """Graphite: a core stroke and a fainter, slightly wider grain pass."""
    return (
        f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w * 1.8:.1f}" '
        f'stroke-opacity="{op * 0.18:.2f}" stroke-linecap="round" stroke-linejoin="round"/>'
        f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w:.1f}" '
        f'stroke-opacity="{op:.2f}" stroke-linecap="round" stroke-linejoin="round"/>'
    )


def pen(d, w=3.0, color=BALLPOINT, op=0.92):
    return (f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w:.1f}" '
            f'stroke-opacity="{op:.2f}" stroke-linecap="round" stroke-linejoin="round"/>')


def write(x, y, text, size=46, color=GRAPHITE, op=0.9, rot=0.0, anchor="start"):
    return (f'<text x="{x:.1f}" y="{y:.1f}" font-family="{HAND}" font-size="{size}" '
            f'fill="{color}" fill-opacity="{op}" text-anchor="{anchor}" '
            f'transform="rotate({rot:.2f} {x:.1f} {y:.1f})">{esc(text)}</text>')


def paper_defs():
    """Lamp light: the page dims a touch toward the corners. (No noise-based
    paper grain: it costs megabytes per PNG for texture no one can see.)"""
    return ('<radialGradient id="light" cx="45%" cy="40%" r="80%">'
            '<stop offset="55%" stop-color="#000" stop-opacity="0"/>'
            '<stop offset="100%" stop-color="#5a4a30" stop-opacity="0.10"/>'
            '</radialGradient>')


def finish():
    return f'<rect width="{W}" height="{H}" fill="url(#light)"/>'


def checkbox(hand, x, y, s, checked, color=GRAPHITE):
    out = pencil(hand.path_d([(x, y), (x + s, y), (x + s, y + s), (x, y + s), (x, y + 2)], amp=0.8), w=2.4, color=color)
    if checked:
        out += pen(hand.path_d([(x + s * 0.15, y + s * 0.5), (x + s * 0.42, y + s * 0.85), (x + s * 1.15, y - s * 0.25)], amp=1.0),
                   w=3.6, color=BALLPOINT)
    return out


def coffee_ring(rng, hand, cx, cy, r):
    out = []
    for k in range(5):
        rr = r * rng.uniform(0.96, 1.03)
        out.append(f'<path d="{hand.ellipse_d(cx + rng.uniform(-3, 3), cy + rng.uniform(-3, 3), rr, rr * 0.98, overshoot=0.0)}" '
                   f'fill="none" stroke="{COFFEE}" stroke-width="{rng.uniform(2, 7):.1f}" stroke-opacity="{rng.uniform(0.05, 0.12):.2f}"/>')
    out.append(f'<circle cx="{cx}" cy="{cy}" r="{r * 0.97}" fill="{COFFEE}" opacity="0.025"/>')
    return "".join(out)


def ruled():
    """A college-ruled page: blue rules, a red margin, three punched holes, and
    the morning's to-do list in pencil and pen."""
    rng = random.Random(11)
    hand = Hand(rng)
    s = [header(paper_defs())]
    s.append(f'<rect width="{W}" height="{H}" fill="{PAPER}"/>')

    top, gap = 200, 52
    s.append(f'<g stroke="{RULE}" stroke-width="2" opacity="0.75">')
    y = top
    while y < H - 20:
        s.append(f'<path d="M0 {y} H{W}"/>')
        y += gap
    s.append("</g>")
    mx = 330
    s.append(f'<path d="M{mx} 0 V{H}" stroke="{MARGIN}" stroke-width="2.5" opacity="0.85"/>')
    s.append(f'<path d="M{mx + 7} 0 V{H}" stroke="{MARGIN}" stroke-width="1.2" opacity="0.45"/>')

    # Punched holes show the desk through the page.
    for hy in (H * 0.18, H * 0.5, H * 0.82):
        s.append(f'<circle cx="130" cy="{hy:.0f}" r="30" fill="{DESK}"/>')
        s.append(f'<circle cx="130" cy="{hy:.0f}" r="30" fill="none" stroke="#b8b19a" stroke-width="2"/>')
        s.append(f'<path d="M104 {hy - 14:.0f} A30 30 0 0 1 150 {hy - 22:.0f}" fill="none" stroke="#a69f88" stroke-width="3" opacity="0.6"/>')

    def line_y(i):
        return top + gap * i - 12

    x0 = mx + 60
    s.append(write(x0, line_y(0) - 40, "to do", size=64, color=BALLPOINT, rot=-1.2))
    s.append(pen(hand.line_d(x0 - 6, line_y(0) - 26, x0 + 150, line_y(0) - 30), w=3.0))
    items = [
        (True, "install omarchy"),
        (True, "pick a theme"),
        (True, "...pick another theme"),
        (False, "write it down somewhere"),
        (False, "touch grass"),
    ]
    for i, (done, text) in enumerate(items):
        y = line_y(i * 1 + 1)
        s.append(checkbox(hand, x0, y - 26, 30, done))
        s.append(write(x0 + 52, y, text, size=44, rot=rng.uniform(-0.6, 0.6)))
        if done:
            w = len(text) * 17.5
            s.append(pencil(hand.line_d(x0 + 48, y - 14, x0 + 58 + w, y - 16, amp=1.5), w=2.2, op=0.6))

    # Highlighted reminder further down the page.
    hy = line_y(9)
    s.append(f'<path d="{hand.line_d(x0 - 10, hy - 14, x0 + 560, hy - 18, amp=2.5)}" stroke="{HIGHLIGHT}" '
             f'stroke-width="40" stroke-opacity="0.75" stroke-linecap="butt" fill="none"/>')
    s.append(write(x0, hy, "back up dotfiles before tinkering", size=44))
    s.append(write(x0 + 8, line_y(10), "(again)", size=38, color=RED_PEN, rot=-2))

    # Margin doodles: a spiral and an underlined star.
    spiral = []
    cx, cy = mx + 260, line_y(15)
    for i in range(260):
        a = i * 0.11
        r = 3 + a * 6.2
        spiral.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    s.append(pencil("M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in spiral), w=2.2, op=0.55))

    sx, sy, sr = W - 420, line_y(17), 70
    star = [(sx + sr * math.cos(-math.pi / 2 + k * 4 * math.pi / 5), sy + sr * math.sin(-math.pi / 2 + k * 4 * math.pi / 5)) for k in range(6)]
    s.append(pen(hand.path_d(star, amp=1.6), w=3.2))
    s.append(write(sx + 100, sy + 18, "good idea", size=46, color=BALLPOINT, rot=-4))
    s.append(pen(hand.line_d(sx + 96, sy + 34, sx + 300, sy + 28), w=2.6))

    # Arrow from the margin note to the list.
    s.append(write(W - 520, line_y(2), "start here", size=44, color=RED_PEN, rot=3))
    ax0, ay0, ax1, ay1 = W - 540, line_y(2) - 10, x0 + 470, line_y(4) - 14
    s.append(pen(hand.line_d(ax0, ay0, ax1, ay1, amp=6), w=3, color=RED_PEN))
    ang = math.atan2(ay1 - ay0, ax1 - ax0)
    for da in (0.45, -0.45):
        s.append(pen(hand.line_d(ax1, ay1, ax1 - 30 * math.cos(ang + da), ay1 - 30 * math.sin(ang + da), amp=0.5), w=3, color=RED_PEN))

    s.append(coffee_ring(rng, hand, W - 300, 230, 120))
    s.append(write(W - 120, H - 60, "p. 42", size=36, color=GRAPHITE, op=0.55, anchor="end"))
    s.append(finish())
    s.append("</svg>")
    return "".join(s)


def graph():
    """Engineering grid with geometry worked out in pencil."""
    rng = random.Random(23)
    hand = Hand(rng)
    s = [header(paper_defs())]
    s.append(f'<rect width="{W}" height="{H}" fill="{PAPER}"/>')

    minor = 32
    s.append(f'<g stroke="{GRID}" stroke-width="1" opacity="0.55">')
    for x in range(0, W + 1, minor):
        s.append(f'<path d="M{x} 0 V{H}"/>')
    for y in range(0, H + 1, minor):
        s.append(f'<path d="M0 {y} H{W}"/>')
    s.append("</g>")
    s.append(f'<g stroke="{GRID}" stroke-width="2" opacity="0.8">')
    for x in range(0, W + 1, minor * 5):
        s.append(f'<path d="M{x} 0 V{H}"/>')
    for y in range(0, H + 1, minor * 5):
        s.append(f'<path d="M0 {y} H{W}"/>')
    s.append("</g>")

    # Compass circle with its centre and a labelled radius.
    cx, cy, r = 640, 480, 240
    s.append(pencil(hand.ellipse_d(cx, cy, r, r, overshoot=0.06), w=2.4))
    s.append(pencil(hand.line_d(cx - 10, cy, cx + 10, cy, amp=0.2) + " " + hand.line_d(cx, cy - 10, cx, cy + 10, amp=0.2), w=2))
    ex, ey = cx + r * math.cos(-0.6), cy + r * math.sin(-0.6)
    s.append(pencil(hand.line_d(cx, cy, ex, ey, amp=0.8), w=2.2))
    s.append(write((cx + ex) / 2 - 20, (cy + ey) / 2 - 30, "r = 4", size=44, anchor="end"))
    s.append(pencil(hand.ellipse_d(cx, cy, r * 0.62, r * 0.62, overshoot=0.04), w=1.6, op=0.35))

    # Right triangle with its angle marks.
    ta, tb, tc = (1180, 1100), (1660, 1100), (1180, 760)
    s.append(pencil(hand.path_d([ta, tb, tc, ta], amp=1.0), w=2.6))
    s.append(pencil(hand.path_d([(1180, 1068), (1212, 1068), (1212, 1100)], amp=0.4), w=2))
    hyp = math.atan2(tc[1] - tb[1], tc[0] - tb[0])
    arc = [(tb[0] + 80 * math.cos(math.pi + (hyp + math.pi) * t), tb[1] + 80 * math.sin(math.pi + (hyp + math.pi) * t))
           for t in [i / 12 for i in range(13)]]
    s.append(pencil(hand.path_d(arc, amp=0.2), w=2, op=0.7))
    s.append(write(1545, 1080, "θ", size=40))
    s.append(write(1140, 940, "a", size=46, anchor="end"))
    s.append(write(1420, 1150, "b", size=46, anchor="middle"))
    s.append(write(1450, 900, "c", size=46))
    s.append(f'<path d="{hand.line_d(1170, 1225, 1460, 1222, amp=2)}" stroke="{HIGHLIGHT}" stroke-width="38" '
             f'stroke-opacity="0.7" fill="none"/>')
    s.append(write(1180, 1240, "a² + b² = c²", size=52, color=BALLPOINT))

    # A cube in two-point-ish perspective.
    ox, oy, e, dx, dy = 1980, 340, 220, 110, -80
    front = [(ox, oy), (ox + e, oy), (ox + e, oy + e), (ox, oy + e), (ox, oy)]
    back = [(x + dx, y + dy) for x, y in front]
    s.append(pencil(hand.path_d(front, amp=0.9), w=2.6))
    s.append(pencil(hand.path_d(back[:3], amp=0.9), w=2.6))
    s.append(pencil(hand.path_d([back[2], back[3], back[0]], amp=0.9), w=1.6, op=0.35))
    for (a, b), op in zip(zip(front[:4], back[:4]), (0.85, 0.85, 0.85, 0.35)):
        s.append(pencil(hand.line_d(*a, *b, amp=0.6), w=2.6 if op > 0.5 else 1.6, op=op))

    # Dimension line under the cube.
    y = oy + e + 60
    s.append(pencil(hand.line_d(ox, y, ox + e, y, amp=0.4), w=1.8))
    for x, sgn in ((ox, 1), (ox + e, -1)):
        s.append(pencil(hand.line_d(x, y, x + 18 * sgn, y - 9, amp=0.2) + " " + hand.line_d(x, y, x + 18 * sgn, y + 9, amp=0.2), w=1.8))
        s.append(pencil(hand.line_d(x, y - 22, x, y + 22, amp=0.2), w=1.4, op=0.5))
    s.append(write(ox + e / 2, y - 16, "120", size=40, anchor="middle"))

    # A sine wave sketched along the bottom.
    pts = [(x, 1240 + 70 * math.sin((x - 200) / 140)) for x in range(200, 980, 6)]
    s.append(pen(hand.path_d(pts, amp=0.3), w=3))
    s.append(pencil(hand.line_d(180, 1240, 1000, 1240, amp=0.5), w=1.8, op=0.6))
    s.append(write(1010, 1252, "x", size=42))
    s.append(write(200, 1120, "y = sin x", size=46, color=BALLPOINT, rot=-2))

    s.append(write(W - 140, 130, "rev. 3", size=40, color=RED_PEN, op=0.85, anchor="end", rot=2))
    s.append(pen(hand.ellipse_d(W - 205, 118, 95, 42, rot=0.05, overshoot=0.15), w=2.6, color=RED_PEN))
    s.append(finish())
    s.append("</svg>")
    return "".join(s)


def sticky_notes():
    """A dot-grid page with sticky notes, tape and a paper clip."""
    rng = random.Random(5)
    hand = Hand(rng)
    s = [header(paper_defs())]
    s.append(f'<rect width="{W}" height="{H}" fill="{PAPER}"/>')
    step = 44
    s.append(f'<g fill="#b9b4a4">' + "".join(
        f'<circle cx="{x}" cy="{y}" r="2.6"/>' for x in range(step, W, step) for y in range(step, H, step)) + "</g>")

    def note(cx, cy, size, rot, color, lines, ink=GRAPHITE):
        half = size / 2
        g = [f'<g transform="rotate({rot} {cx} {cy})">']
        # Soft shadow: stacked translucent rects, heavier toward the curled bottom.
        for k, op in ((14, 0.04), (9, 0.05), (5, 0.06)):
            g.append(f'<rect x="{cx - half - k / 2 + 6}" y="{cy - half + k}" width="{size + k}" height="{size}" '
                     f'rx="{k}" fill="#3a2f1a" opacity="{op}"/>')
        g.append(f'<rect x="{cx - half}" y="{cy - half}" width="{size}" height="{size}" fill="{color}"/>')
        # The adhesive strip along the top is a shade darker.
        g.append(f'<rect x="{cx - half}" y="{cy - half}" width="{size}" height="{size * 0.16}" fill="#000" opacity="0.035"/>')
        y = cy - half + size * 0.28
        for text, kind in lines:
            if kind == "check":
                g.append(checkbox(hand, cx - half + 34, y - 24, 26, text.startswith("x ")))
                g.append(write(cx - half + 76, y, text[2:], size=40, color=ink))
            else:
                g.append(write(cx - half + 34, y, text, size=46 if kind == "title" else 40, color=ink))
                if kind == "title":
                    g.append(pen(hand.line_d(cx - half + 30, y + 12, cx - half + 34 + len(text) * 19, y + 9), w=2.6, color=ink))
            y += 58
        g.append("</g>")
        return "".join(g)

    def tape(cx, cy, w, rot):
        h = 46
        return (f'<g transform="rotate({rot} {cx} {cy})">'
                f'<rect x="{cx - w / 2}" y="{cy - h / 2}" width="{w}" height="{h}" fill="#e9e4cf" opacity="0.72"/>'
                f'<path d="M{cx - w / 2} {cy - h / 2} l6 6 l-6 6 l6 6 l-6 6 l6 6 l-6 6 l6 4" fill="none" stroke="{PAPER}" stroke-width="3" opacity="0.8"/>'
                f'</g>')

    s.append(note(560, 470, 420, -4, "#ffe680", [
        ("today", "title"), ("x coffee", "check"), ("x stand-up", "check"), ("- ship the theme", "check"), ("- inbox zero?", "check")]))
    s.append(tape(560, 268, 170, -6))
    s.append(note(1960, 380, 380, 5, "#ffc4d3", [("don't forget", "title"), ("charge limit", "text"), ("is at 80%", "text"), ("♥", "text")],
                  ink="#7a1f3a"))
    s.append(note(2120, 1060, 360, -3, "#b9e1f5", [("ideas", "title"), ("paper theme", "text"), ("→ dark mode?", "text")],
                  ink="#1d3f73"))
    s.append(tape(2120, 885, 150, 8))
    s.append(note(860, 1120, 330, 7, "#cdeab0", [("call back", "title"), ("tue 3pm", "text")], ink="#2c5a1d"))

    # Paper clip over the pink note's corner.
    px, py = 2080, 120
    clip = (f"M{px} {py + 160} V{py + 30} a26 26 0 0 1 52 0 V{py + 190} a38 38 0 0 1 -76 0 "
            f"V{py + 60} a14 14 0 0 1 28 0 V{py + 170}")
    s.append(f'<g transform="rotate(12 {px} {py}) translate({px} {py}) scale(0.75) translate({-px} {-py})">'
             f'<path d="{clip}" fill="none" stroke="#7d8189" stroke-width="7" stroke-linecap="round" opacity="0.9"/>'
             f'<path d="{clip}" fill="none" stroke="#e5e7eb" stroke-width="2" stroke-linecap="round" opacity="0.7" transform="translate(-1 -1)"/>'
             f'</g>')

    # Pencil scribbles on the page itself.
    s.append(write(1260, 260, "meeting notes →", size=48, rot=-3))
    s.append(coffee_ring(rng, hand, 1450, 1250, 110))
    s.append(finish())
    s.append("</svg>")
    return "".join(s)


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, "..", "omarchy", "themes", "notebook", "backgrounds")
    out = os.path.abspath(out)
    print(f"notebook wallpapers -> {out}")
    for fname, fn in (("1-ruled", ruled), ("2-graph", graph), ("3-sticky-notes", sticky_notes)):
        render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
