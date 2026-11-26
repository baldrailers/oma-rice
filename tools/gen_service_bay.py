#!/usr/bin/env python3
"""Service Bay wallpapers: Service Bay, Tread, Redline.

Original generated vector art -- no logo, wordmark or photography from the
brand. A car-service shop after hours, in its colours: coverall navy, signage
yellow, lift-arm red. Flat painted shapes, hard edges and speed lines rather
than glow. Seeded RNG, so output is reproducible.

    1-service-bay  a bay seen from above: painted lane lines, a hazard band,
                   four red lift pads and a floor-painted bay number
    2-tread        a wheel at the edge of the frame: tread blocks, a drilled
                   rotor, a red caliper and yellow lug nuts
    3-redline      a tachometer swept to the red zone, with speed streaks

Two variants share the artwork. The wheel and the gauge are dark objects in
both; only the ground and what is painted on it change:

    night  Service Bay      the bay after hours, on coverall navy
    day    Service Bay Day  the same bay by daylight, on pale concrete, navy paint

    ./gen_service_bay.py [night|day|all] [outdir]
        # default: all, into ../omarchy/themes/<theme>/backgrounds
"""

import math
import os
import random
import sys

from wallpaper import W, H, header, poly, render, vignette

NAVY0 = "#070b16"
NAVY1 = "#0d1322"
NAVY2 = "#182039"
LINE = "#2c3554"
STEEL = "#4d5878"
YELLOW = "#f7e332"
RED = "#ff000a"
DEEP_RED = "#b30007"
WHITE = "#e4e6ec"

FONT = "Saira, sans-serif"

# Ground roles: the floor, what is painted or printed on it, and how the speed
# lines and vignette read against it.
VARIANTS = {
    "night": {
        "theme": "service-bay",
        "BG0": "#070b16", "BG1": "#0d1322", "JOINT": "#2c3554", "SCUFF": "#4d5878",
        "INK": "#e4e6ec", "LANE": "#f7e332", "NUMBER": "#f7e332", "TAG": "#f7e332",
        "STREAK": "#f7e332", "STREAK_OP": 1.0, "VIG": 0.55,
    },
    "day": {
        "theme": "service-bay-day",
        "BG0": "#dcdcd6", "BG1": "#f4f4f1", "JOINT": "#c6c6c0", "SCUFF": "#8d93a3",
        "INK": "#141b2e", "LANE": "#f2d900", "NUMBER": "#141b2e", "TAG": "#d4000a",
        "STREAK": "#c9b000", "STREAK_OP": 1.3, "VIG": 0.12,
    },
}
BG0 = BG1 = JOINT = SCUFF = INK = LANE = NUMBER = TAG = STREAK = ""
STREAK_OP = VIG = 1.0


def use_variant(name):
    """Point the module-level ground colours at one variant before drawing."""
    globals().update({k: v for k, v in VARIANTS[name].items() if k != "theme"})


def ground(defs_extra=""):
    defs = f"""
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%" stop-color="{BG1}"/><stop offset="100%" stop-color="{BG0}"/>
    </linearGradient>""" + vignette("vig", inner=50, alpha=VIG) + defs_extra
    return [header(defs), f'<rect width="{W}" height="{H}" fill="url(#bg)"/>']


def finish(s):
    s.append(f'<rect width="{W}" height="{H}" fill="url(#vig)"/>')
    s.append("</svg>")
    return "".join(s)


def label(x, y, t, size, color, anchor="start", weight=800, op=1.0, spacing=2, italic=True, extra=""):
    esc = t.replace("&", "&amp;").replace("<", "&lt;")
    style = ' font-style="italic"' if italic else ""
    return (f'<text x="{x:.1f}" y="{y:.1f}" font-family="{FONT}" font-size="{size}" font-weight="{weight}"'
            f'{style} text-anchor="{anchor}" letter-spacing="{spacing}" fill="{color}" opacity="{op:.2f}" {extra}>{esc}</text>')


def hazard(x, y, w, h, stripe=60, op=1.0):
    """A yellow/navy chevron hazard band, clipped to its rectangle."""
    cid = f"hz{int(x)}{int(y)}"
    stripes = []
    k = -h
    while k < w + h:
        stripes.append(f'<path d="M{x + k:.1f} {y + h:.1f} L{x + k + h:.1f} {y:.1f} '
                       f'L{x + k + h + stripe:.1f} {y:.1f} L{x + k + stripe:.1f} {y + h:.1f} Z"/>')
        k += stripe * 2
    return (f'<clipPath id="{cid}"><rect x="{x}" y="{y}" width="{w}" height="{h}"/></clipPath>'
            f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{NAVY0}" opacity="{op:.2f}"/>'
            f'<g clip-path="url(#{cid})" fill="{YELLOW}" opacity="{op:.2f}">{"".join(stripes)}</g>')


def streaks(rng, n, x0, x1, y0, y1, color, op=(0.15, 0.6), slant=0.0):
    """Horizontal speed lines with a slight slant, longest in the middle band."""
    out = []
    for _ in range(n):
        y = rng.uniform(y0, y1)
        a = min(rng.uniform(*op) * STREAK_OP, 1.0) if color == STREAK else rng.uniform(*op)
        length = rng.uniform(120, 620)
        x = rng.uniform(x0, x1 - length)
        w = rng.choice((2, 3, 4, 6))
        out.append(f'<path d="M{x:.1f} {y:.1f} L{x + length:.1f} {y - length * slant:.1f}" stroke="{color}" '
                   f'stroke-width="{w}" stroke-linecap="round" opacity="{a:.2f}"/>')
    return "".join(out)


# ---------------------------------------------------------------- 1. Service Bay
def service_bay():
    """A bay from above: lane lines, a hazard band, four lift pads, a bay number."""
    rng = random.Random(3)
    s = ground()

    # Concrete: faint expansion joints and a scatter of scuffs.
    joints = "".join(f'<path d="M{x} 0 V{H}"/>' for x in range(0, W, 640))
    joints += "".join(f'<path d="M0 {y} H{W}"/>' for y in range(0, H, 640))
    s.append(f'<g stroke="{JOINT}" stroke-width="2" opacity="0.6">{joints}</g>')
    for _ in range(260):
        x, y = rng.uniform(0, W), rng.uniform(0, H)
        s.append(f'<ellipse cx="{x:.0f}" cy="{y:.0f}" rx="{rng.uniform(2, 14):.1f}" ry="{rng.uniform(1, 4):.1f}" '
                 f'fill="{SCUFF}" opacity="{rng.uniform(0.05, 0.18):.2f}" '
                 f'transform="rotate({rng.uniform(-30, 30):.0f} {x:.0f} {y:.0f})"/>')

    # Painted lane lines either side of the bay, with a gap for the door.
    bx0, bx1 = 760, 1800
    for x in (bx0, bx1):
        s.append(f'<rect x="{x - 14}" y="120" width="28" height="{H - 400}" fill="{LANE}" opacity="0.92"/>')
    # Wheel stop at the head of the bay.
    s.append(f'<rect x="{bx0 + 140}" y="150" width="{bx1 - bx0 - 280}" height="40" fill="{LANE}"/>')
    s.append(f'<rect x="{bx0 + 140}" y="190" width="{bx1 - bx0 - 280}" height="10" fill="{NAVY0}" opacity="0.6"/>')

    # Lift: two posts beside the lanes, four arms swung in to the pads.
    posts = [(bx0 - 120, 560), (bx1 + 120, 560)]
    for px, py in posts:
        s.append(f'<rect x="{px - 55}" y="{py - 55}" width="110" height="110" fill="{YELLOW}"/>')
        s.append(f'<rect x="{px - 30}" y="{py - 30}" width="60" height="60" fill="{BG1}"/>')
    pads = [(bx0 + 230, 380), (bx1 - 230, 380), (bx0 + 230, 760), (bx1 - 230, 760)]
    for (px, py), (tx, ty) in zip([posts[0], posts[1], posts[0], posts[1]], pads):
        s.append(f'<path d="M{px} {py} L{tx} {ty}" stroke="{DEEP_RED}" stroke-width="46" stroke-linecap="square"/>')
        s.append(f'<path d="M{px} {py} L{tx} {ty}" stroke="{RED}" stroke-width="30" stroke-linecap="square"/>')
    for tx, ty in pads:
        s.append(f'<circle cx="{tx}" cy="{ty}" r="58" fill="{RED}"/>')
        s.append(f'<circle cx="{tx}" cy="{ty}" r="38" fill="{NAVY0}" opacity="0.55"/>')
        s.append(f'<circle cx="{tx}" cy="{ty}" r="10" fill="{WHITE}" opacity="0.8"/>')

    # Bay number painted on the floor, leaning like the shop's lettering.
    s.append(label((bx0 + bx1) / 2, 1060, "03", 300, NUMBER, anchor="middle", weight=900, op=0.95, spacing=0))
    s.append(label((bx0 + bx1) / 2, 1120, "SERVICE BAY", 52, INK, anchor="middle", weight=700, op=0.55, spacing=18))

    # Direction arrows into the bay.
    for ax in (420, 2140):
        for k in range(3):
            y = 360 + k * 170
            s.append(f'<path d="M{ax - 60} {y + 40} L{ax} {y - 30} L{ax + 60} {y + 40}" fill="none" '
                     f'stroke="{INK}" stroke-width="18" stroke-linejoin="miter" opacity="{0.25 + k * 0.12:.2f}"/>')

    # Hazard band across the door line.
    s.append(hazard(0, H - 210, W, 90, stripe=56))
    s.append(f'<rect x="0" y="{H - 120}" width="{W}" height="120" fill="{NAVY0}"/>')
    return finish(s)


# ---------------------------------------------------------------- 2. Tread
def tread():
    """A wheel cut by the right edge: tyre, drilled rotor, caliper, lug nuts."""
    rng = random.Random(11)
    s = ground()
    cx, cy = W * 0.70, H * 0.52

    # Speed lines streaming off the left, behind the wheel.
    s.append(streaks(rng, 70, -100, cx - 300, 120, H - 120, STREAK, op=(0.08, 0.5)))
    s.append(streaks(rng, 18, -100, cx - 500, 200, H - 200, RED, op=(0.25, 0.7)))

    # Tyre: dark ring with tread blocks round its face.
    R_out, R_in = 760, 560
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R_out}" fill="{NAVY0}"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R_out}" fill="none" stroke="{LINE}" stroke-width="4"/>')
    blocks = []
    n = 64
    for k in range(n):
        a0 = 2 * math.pi * k / n
        a1 = a0 + 2 * math.pi / n * 0.62
        for r0, r1, shift in ((R_out - 90, R_out - 10, 0.0), (R_out - 175, R_out - 100, 0.5)):
            b0, b1 = a0 + shift * 2 * math.pi / n, a1 + shift * 2 * math.pi / n
            pts = [(cx + r0 * math.cos(b0), cy + r0 * math.sin(b0)), (cx + r1 * math.cos(b0 + 0.02), cy + r1 * math.sin(b0 + 0.02)),
                   (cx + r1 * math.cos(b1 + 0.02), cy + r1 * math.sin(b1 + 0.02)), (cx + r0 * math.cos(b1), cy + r0 * math.sin(b1))]
            blocks.append(f'<path d="{poly(pts)}"/>')
    s.append(f'<g fill="{NAVY2}" stroke="{LINE}" stroke-width="2">{"".join(blocks)}</g>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R_in}" fill="{NAVY1}" stroke="{STEEL}" stroke-width="6"/>')

    # Rim: a yellow pinstripe just inside the bead.
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R_in - 26}" fill="none" stroke="{YELLOW}" stroke-width="8"/>')

    # Rotor with drilled holes in three staggered rings, and its vented face.
    Rr = 420
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{Rr}" fill="{NAVY2}" stroke="{STEEL}" stroke-width="4"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{Rr - 140}" fill="{NAVY1}" stroke="{LINE}" stroke-width="3"/>')
    holes = []
    for ring, (rad, count, off) in enumerate(((Rr - 40, 36, 0.0), (Rr - 75, 36, 0.33), (Rr - 110, 36, 0.66))):
        for k in range(count):
            a = 2 * math.pi * (k + off) / count
            holes.append(f'<circle cx="{cx + rad * math.cos(a):.1f}" cy="{cy + rad * math.sin(a):.1f}" r="9"/>')
    s.append(f'<g fill="{NAVY0}">{"".join(holes)}</g>')

    # Caliper: a red arc block clamped over the rotor at upper left.
    a0, a1 = math.radians(196), math.radians(244)
    ro, ri = Rr + 30, Rr - 150
    cal = (f"M{cx + ro * math.cos(a0):.1f} {cy + ro * math.sin(a0):.1f} "
           f"A{ro} {ro} 0 0 1 {cx + ro * math.cos(a1):.1f} {cy + ro * math.sin(a1):.1f} "
           f"L{cx + ri * math.cos(a1):.1f} {cy + ri * math.sin(a1):.1f} "
           f"A{ri} {ri} 0 0 0 {cx + ri * math.cos(a0):.1f} {cy + ri * math.sin(a0):.1f} Z")
    s.append(f'<path d="{cal}" fill="{DEEP_RED}" transform="translate(10 10)"/>')
    s.append(f'<path d="{cal}" fill="{RED}"/>')

    # Hub and five lug nuts.
    s.append(f'<circle cx="{cx}" cy="{cy}" r="150" fill="{NAVY2}" stroke="{STEEL}" stroke-width="5"/>')
    for k in range(5):
        a = -math.pi / 2 + 2 * math.pi * k / 5
        lx, ly = cx + 95 * math.cos(a), cy + 95 * math.sin(a)
        hexa = [(lx + 26 * math.cos(math.pi / 6 + j * math.pi / 3), ly + 26 * math.sin(math.pi / 6 + j * math.pi / 3)) for j in range(6)]
        s.append(f'<path d="{poly(hexa)}" fill="{YELLOW}"/>')
        s.append(f'<circle cx="{lx:.1f}" cy="{ly:.1f}" r="10" fill="{NAVY0}" opacity="0.6"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="40" fill="{NAVY0}" stroke="{YELLOW}" stroke-width="6"/>')

    # Spec plate, lower left.
    s.append(f'<rect x="150" y="{H - 300}" width="14" height="150" fill="{YELLOW}"/>')
    s.append(label(190, H - 240, "BRAKES · TIRES · ALIGNMENT", 54, INK, weight=800, op=0.9, spacing=4))
    s.append(label(192, H - 172, "QUICK SERVICE  —  BAY 03", 36, TAG, weight=600, op=0.8, spacing=10))
    return finish(s)


# ---------------------------------------------------------------- 3. Redline
def redline():
    """A tachometer swept into the red, speed streaks behind it."""
    rng = random.Random(7)
    s = ground()
    cx, cy, R = W * 0.5, H * 0.56, 560

    # Diagonal speed streaks in yellow and red across the whole plate.
    s.append(streaks(rng, 60, -200, W + 200, 60, H - 60, STREAK, op=(0.05, 0.28), slant=0.18))
    s.append(streaks(rng, 16, -200, W + 200, 60, H - 60, RED, op=(0.15, 0.45), slant=0.18))

    # Bezel and face.
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R + 40}" fill="{NAVY0}" stroke="{STEEL}" stroke-width="6"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="{R}" fill="{NAVY1}" stroke="{YELLOW}" stroke-width="10"/>')

    # Sweep 225 deg from 0 to 8 (x1000 RPM), starting lower left.
    start, sweep, top = math.radians(135), math.radians(270), 8.0

    def ang(v):
        return start + sweep * v / top

    def pt(v, r):
        a = ang(v)
        return cx + r * math.cos(a), cy + r * math.sin(a)

    # Red zone band from 6.5 to 8.
    r0, r1 = R - 20, R - 90
    (x0, y0), (x1, y1) = pt(6.5, r0), pt(8, r0)
    (x2, y2), (x3, y3) = pt(8, r1), pt(6.5, r1)
    large = 1 if (ang(8) - ang(6.5)) > math.pi else 0
    s.append(f'<path d="M{x0:.1f} {y0:.1f} A{r0} {r0} 0 {large} 1 {x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f} '
             f'A{r1} {r1} 0 {large} 0 {x3:.1f} {y3:.1f} Z" fill="{RED}"/>')

    # Ticks: majors with numerals, minors between.
    ticks = []
    for i in range(0, int(top * 5) + 1):
        v = i / 5
        major = i % 5 == 0
        (ax, ay), (bx, by) = pt(v, R - 20), pt(v, R - (110 if major else 60))
        col = WHITE if v < 6.5 else NAVY0
        ticks.append(f'<path d="M{ax:.1f} {ay:.1f} L{bx:.1f} {by:.1f}" stroke="{col}" '
                     f'stroke-width="{12 if major else 5}" stroke-linecap="butt"/>')
        if major:
            nx, ny = pt(v, R - 175)
            ticks.append(label(nx, ny + 34, str(int(v)), 96, RED if v >= 7 else WHITE, anchor="middle", weight=800))
    s.append("".join(ticks))

    s.append(label(cx, cy + 190, "×1000 r/min", 44, WHITE, anchor="middle", weight=600, op=0.6, spacing=6))
    s.append(label(cx, cy + 430, "SERVICE BAY", 88, YELLOW, anchor="middle", weight=900, spacing=10))

    # Needle at 7.4, with a hard red shadow.
    v = 7.4
    tx, ty = pt(v, R - 40)
    a = ang(v)
    bx, by = cx - 90 * math.cos(a), cy - 90 * math.sin(a)
    px, py = 18 * math.cos(a + math.pi / 2), 18 * math.sin(a + math.pi / 2)
    needle = f"M{bx + px:.1f} {by + py:.1f} L{tx:.1f} {ty:.1f} L{bx - px:.1f} {by - py:.1f} Z"
    s.append(f'<path d="{needle}" fill="{DEEP_RED}" transform="translate(10 10)"/>')
    s.append(f'<path d="{needle}" fill="{YELLOW}"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="56" fill="{NAVY2}" stroke="{YELLOW}" stroke-width="8"/>')
    s.append(f'<circle cx="{cx}" cy="{cy}" r="16" fill="{RED}"/>')

    # Shift light, top right of the bezel.
    s.append(f'<circle cx="{cx + R * 0.82}" cy="{cy - R * 0.82}" r="36" fill="{RED}"/>')
    s.append(label(cx + R * 0.82 + 60, cy - R * 0.82 + 16, "SHIFT", 44, RED, weight=800, spacing=6))
    return finish(s)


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
        for fname, fn in (("1-service-bay", service_bay), ("2-tread", tread), ("3-redline", redline)):
            render(fn(), os.path.join(out, fname + ".png"))


if __name__ == "__main__":
    main()
