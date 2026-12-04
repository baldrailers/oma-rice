#!/usr/bin/env python3
"""Boot splash (Plymouth) art for every theme: unlock.png and preview-unlock.png.

Omarchy's splash is also the disk-unlock screen: the theme's logo centred on its
background colour, with the password box 40px below it, drawn in the theme's
text colour. `omarchy plymouth set-by-theme <theme>` installs a theme's
unlock.png as that logo; themes only appear in Omarchy's splash switcher when
they also carry preview-unlock.png.

    unlock.png          800x200 transparent logo, in the theme's own style
    preview-unlock.png  1920x1080 mock of the real screen, built from Omarchy's
                        own entry/lock/bullet assets, recoloured exactly the
                        way omarchy-plymouth-set recolours them

Colours come from each theme's colors.toml, so the art follows any palette
change. Original vector art; nothing here is a brand logo.

    ./gen_unlock.py [theme ...]     # default: every theme that has a style
"""

import math
import os
import random
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
THEMES = os.path.join(HERE, "..", "omarchy", "themes")
PLYMOUTH = "/usr/share/plymouth/themes/omarchy"

LW, LH = 800, 200          # logo canvas
PW, PH = 1920, 1080        # preview canvas
WORD = "OMARCHY"


def colors(theme):
    out = {}
    for line in open(os.path.join(THEMES, theme, "colors.toml")):
        if line.lstrip().startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        v = v.strip().strip('"')
        if v.startswith("#") or v.startswith("rgb"):
            out[k.strip()] = v
    return out


def is_light(c):
    """Light ground? Glow reads as blur on paper, so light themes draw flat."""
    h = c["background"].lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 140


def svg(body, w=LW, h=LH, defs=""):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {w} {h}"><defs>{defs}</defs>{body}</svg>')


def text(x, y, s, font, size, fill, weight=400, spacing=0, anchor="middle", extra=""):
    return (f'<text x="{x}" y="{y}" font-family="{font}" font-size="{size}" font-weight="{weight}" '
            f'letter-spacing="{spacing}" text-anchor="{anchor}" fill="{fill}" {extra}>{s}</text>')


def glow_text(x, y, s, font, size, color, core, weight=700, spacing=0):
    """Neon lettering: wide faint strokes under a bright core, as the wallpapers' bloom."""
    out = []
    for sw, op in ((18, 0.05), (10, 0.10), (5, 0.22)):
        out.append(text(x, y, s, font, size, "none", weight, spacing,
                        extra=f'stroke="{color}" stroke-width="{sw}" stroke-opacity="{op}" stroke-linejoin="round"'))
    out.append(text(x, y, s, font, size, core, weight, spacing,
                    extra=f'stroke="{color}" stroke-width="1.5"'))
    return "".join(out)


def glow_path(d, color, w, op=1.0):
    return "".join(
        f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{w * m:.1f}" '
        f'stroke-opacity="{a * op:.2f}" stroke-linecap="round"/>'
        for m, a in ((6, 0.06), (2.6, 0.16), (1, 1.0)))


# ------------------------------------------------------------------ styles

def neon(c):
    """Lightgrid pair: an light disc beside Orbitron lettering, all in light."""
    acc, core = c["accent"], c["foreground"]
    cx, cy, r = 92, 100, 62
    disc = []
    # Outer ring broken into four arcs, the way the disc's rim is segmented.
    for k in range(4):
        a0 = math.radians(k * 90 + 12)
        a1 = math.radians(k * 90 + 78)
        x0, y0 = cx + r * math.cos(a0), cy + r * math.sin(a0)
        x1, y1 = cx + r * math.cos(a1), cy + r * math.sin(a1)
        disc.append(glow_path(f"M{x0:.1f} {y0:.1f} A{r} {r} 0 0 1 {x1:.1f} {y1:.1f}", acc, 5))
    disc.append(glow_path(f"M{cx - 30} {cy} A30 30 0 1 1 {cx - 30} {cy + 0.1}", acc, 3, 0.85))
    disc.append(f'<circle cx="{cx}" cy="{cy}" r="9" fill="{core}"/>')
    disc.append(f'<circle cx="{cx}" cy="{cy}" r="22" fill="{acc}" opacity="0.10"/>')
    word = glow_text(480, 128, WORD, "Orbitron", 84, acc, core, weight=900, spacing=8)
    return svg("".join(disc) + word)


def terminal(c):
    """Hexmesh: a shell prompt typing the name, cursor waiting."""
    acc, fg = c["accent"], c["foreground"]
    body = [
        text(112, 128, "&gt;", "Chakra Petch", 84, acc, 700, anchor="start"),
        (text(430, 128, WORD, "Chakra Petch", 92, acc, 700, 6) if is_light(c)
         else glow_text(430, 128, WORD, "Chakra Petch", 92, acc, acc, weight=700, spacing=6)),
        f'<rect x="688" y="58" width="34" height="76" fill="{acc}" opacity="0.9"/>',
        text(400, 178, "root@omarchy:~#  decrypt --disk", "Chakra Petch", 20, fg, 500, 2,
             extra='opacity="0.55"'),
    ]
    return svg("".join(body))


def crt(c):
    """Phosphor: the name glowing in VT323 behind scanlines, a READY prompt and
    a block cursor under it, as an amber terminal boots."""
    acc, fg = c["accent"], c["foreground"]
    body = [
        glow_text(400, 118, WORD, "VT323", 132, fg, acc, weight=400, spacing=10),
        text(150, 176, "READY.", "VT323", 34, fg, 400, 3, anchor="start", extra='opacity="0.8"'),
        f'<rect x="262" y="152" width="18" height="28" fill="{acc}" opacity="0.9"/>',
        # Scanlines over the lettering.
        "".join(f'<rect x="0" y="{y}" width="{LW}" height="2" fill="#000" opacity="0.35"/>'
                for y in range(20, 186, 5)),
    ]
    return svg("".join(body))


def ink(c, night=False):
    """Manga pair: the name lettered in a comic panel with a hard offset shadow
    and a red spot-colour burst."""
    ink_c, paper, red = c["foreground"], c["background"], c["accent"]
    shadow = "#3a3a3a" if night else ink_c
    rng = random.Random(3)
    body = [f'<rect x="72" y="30" width="660" height="140" fill="{shadow}" transform="translate(12 12)"/>',
            f'<rect x="72" y="30" width="660" height="140" fill="{paper}" stroke="{ink_c}" stroke-width="7"/>']
    # Screentone fading in from the panel's lower-left corner.
    dots = []
    for row in range(9):
        for col in range(26):
            x, y = 82 + col * 9 + (4.5 if row % 2 else 0), 162 - row * 8
            rr = 3.2 * (1 - (col / 26)) * (1 - row / 9)
            if rr > 0.5:
                dots.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{rr:.2f}"/>')
    body.append(f'<g fill="{ink_c}" opacity="0.35">{"".join(dots)}</g>')
    # Red burst behind the panel's right end.
    pts = []
    for k in range(24):
        a = k * math.pi / 12
        rad = 62 if k % 2 == 0 else 36 + rng.uniform(-6, 6)
        pts.append(f"{688 + rad * math.cos(a):.1f},{100 + rad * math.sin(a):.1f}")
    body.append(f'<polygon points="{" ".join(pts)}" fill="{red}"/>')
    body.append(text(688, 122, "!", "Comic Neue", 72, paper, 700))
    body.append(text(370, 134, WORD, "Comic Neue", 96, ink_c, 700, 4, extra='font-style="italic"'))
    return svg("".join(body))


def glitch(c, split="blue", bar="#fcee0a"):
    """Cyberpunk pair: chromatic split -- the name printed three times out of
    register, cyan and magenta either side of the ink -- over a cut bar. The
    Matrix pair splits in green instead (split="green"); the Noir pair splits in
    grey over a red bar, its one colour."""
    # The bar is the theme's signal yellow on both variants (the day palette's
    # "yellow" is darkened for text and reads olive as a fill).
    fg, pink, cyan, yel = c["foreground"], c["accent"], c[split], bar
    body = [
        f'<polygon points="120,150 700,150 680,170 100,170" fill="{yel}"/>',
        text(406, 126, WORD, "Oxanium", 104, cyan, 800, 6, extra='opacity="0.9"'),
        text(394, 126, WORD, "Oxanium", 104, pink, 800, 6, extra='opacity="0.9"'),
        text(400, 126, WORD, "Oxanium", 104, fg, 800, 6),
        # Torn scanlines either side of the word, as a glitch tears the frame;
        # kept off the letters so they never read as a strikethrough.
        f'<rect x="520" y="30" width="150" height="7" fill="{pink}" opacity="0.85"/>',
        f'<rect x="590" y="42" width="70" height="4" fill="{cyan}" opacity="0.85"/>',
        f'<rect x="130" y="180" width="120" height="5" fill="{cyan}" opacity="0.85"/>',
    ]
    return svg("".join(body))


def chamfer(c):
    """Ember pair: the name in a cut-corner frame, Ember's bar-island shape,
    with the cyan hard shadow the theme uses everywhere."""
    acc, sh, fg = c["accent"], c["blue"], c["foreground"]

    def box(x, y, w, h, k):
        return f"M{x + k} {y} H{x + w} V{y + h - k} L{x + w - k} {y + h} H{x} V{y + k} Z"

    body = [
        f'<path d="{box(84, 34, 640, 132, 30)}" fill="{sh}" transform="translate(10 10)"/>',
        f'<path d="{box(84, 34, 640, 132, 30)}" fill="{c["background"]}" stroke="{acc}" stroke-width="6"/>',
        text(404, 132, WORD, "Oxanium", 96, acc, 800, 8),
        f'<path d="M110 150 H200" stroke="{fg}" stroke-width="4" opacity="0.6"/>',
        f'<path d="M610 50 H700" stroke="{fg}" stroke-width="4" opacity="0.6"/>',
    ]
    return svg("".join(body))


def scrawl(c):
    """Notebook: the name in ballpoint over a highlighter stroke, underlined in
    pencil, with a doodled star -- the same hand as the wallpapers."""
    sys.path.insert(0, HERE)
    from gen_notebook import Hand, pen, pencil
    hand = Hand(random.Random(9))
    acc, fg = c["accent"], c["foreground"]
    star_pts = [(694 + 34 * math.cos(-math.pi / 2 + k * 4 * math.pi / 5),
                 96 + 34 * math.sin(-math.pi / 2 + k * 4 * math.pi / 5)) for k in range(6)]
    body = [
        f'<path d="{hand.line_d(140, 112, 620, 106, amp=3)}" stroke="{c["selection"]}" '
        f'stroke-width="64" stroke-opacity="0.9" fill="none"/>',
        text(380, 138, "omarchy", "Patrick Hand", 128, acc, 400, 2),
        pencil(hand.line_d(150, 162, 610, 158, amp=2), w=4, color=fg),
        pen(hand.path_d(star_pts, amp=1.2), w=4, color=acc),
    ]
    return svg("".join(body))


def signage(c):
    """Service Bay: the name in heavy italic signage yellow, a red underline slash and
    speed lines trailing off the left, like lettering on a service-shop sign.
    Service Bay Day letters it in navy over a yellow slash instead: yellow type
    vanishes on a pale ground."""
    if is_light(c):
        acc, red, fg = c["foreground"], c["selection"], c["foreground"]
    else:
        acc, red, fg = c["accent"], c["red"], c["foreground"]
    body = [
        "".join(f'<rect x="{x}" y="{y}" width="{w}" height="6" fill="{fg}" opacity="{op}"/>'
                for x, y, w, op in ((40, 70, 90, 0.35), (20, 96, 130, 0.55), (60, 122, 70, 0.3))),
        text(420, 132, WORD, "Saira", 108, acc, 900, 4, extra='font-style="italic"'),
        f'<polygon points="200,152 700,152 688,172 188,172" fill="{red}"/>',
    ]
    return svg("".join(body))


def gale(c):
    """Updraft: the name in Rajdhani, ice cyan with a white core, with
    three wind arcs sweeping past it from the left. Original; no game art."""
    acc, core = c["accent"], c["foreground"]
    arcs = [
        glow_path("M20 82 Q150 52 270 80", acc, 4, 0.9),
        glow_path("M0 112 Q170 88 300 112", core, 3, 0.7),
        glow_path("M40 142 Q160 124 250 140", acc, 3, 0.6),
    ]
    word = glow_text(500, 128, WORD, "Rajdhani", 96, acc, core, weight=700, spacing=10)
    return svg("".join(arcs) + word)


def faded(c):
    """Heisei Retro: the name on a slate window with a native-style titlebar,
    three square buttons and the yellow focus stripe down its left edge."""
    acc, fg, bar = c["accent"], c["foreground"], c["lighter_background"]
    body = [
        f'<rect x="125" y="37" width="560" height="140" rx="3" fill="{c["darker_background"]}"/>',
        f'<rect x="120" y="30" width="560" height="140" rx="3" fill="{c["background"]}" stroke="{bar}" stroke-width="2"/>',
        f'<rect x="120" y="30" width="560" height="30" rx="3" fill="{bar}"/>',
        "".join(f'<rect x="{644 - i * 26}" y="36" width="18" height="18" rx="2" fill="{c["dark_background"]}"/>'
                for i in range(3)),
        f'<rect x="120" y="30" width="5" height="140" fill="{acc}"/>',
        text(402, 140, WORD, "DejaVu Sans", 64, fg, 400, 10),
    ]
    return svg("".join(body))


def field(c):
    """Fieldkit: the name in green phosphor inside four corner brackets, with a
    signal meter under it -- the theme's focus brackets around a readout."""
    acc, fg = c["accent"], c["foreground"]
    x0, y0, x1, y1, k = 110, 26, 690, 174, 30
    brackets = (f"M{x0} {y0 + k}V{y0}H{x0 + k} M{x1 - k} {y0}H{x1}V{y0 + k} "
                f"M{x1} {y1 - k}V{y1}H{x1 - k} M{x0 + k} {y1}H{x0}V{y1 - k}")
    body = [
        f'<path d="{brackets}" fill="none" stroke="{acc}" stroke-width="5"/>',
        glow_text(400, 118, WORD, "VT323", 112, acc, fg, weight=400, spacing=12),
        "".join(f'<rect x="{300 + i * 26}" y="140" width="18" height="12" fill="{acc}" '
                f'opacity="{0.9 if i < 6 else 0.25}"/>' for i in range(8)),
    ]
    return svg("".join(body))


def stage(c):
    """Teal Stage: the name lit turquoise on a stage, a magenta cue light beside it
    and an equaliser rising under the letters."""
    acc, core, cue = c["accent"], c["foreground"], c["red"]
    heights = [10, 18, 28, 20, 34, 24, 14, 30, 22, 12, 26, 16]
    body = [
        "".join(f'<rect x="{214 + i * 32}" y="{176 - h}" width="20" height="{h}" rx="2" fill="{acc}" opacity="0.45"/>'
                for i, h in enumerate(heights)),
        glow_text(400, 122, WORD, "Rajdhani", 96, acc, core, weight=700, spacing=10),
        f'<circle cx="706" cy="62" r="9" fill="{cue}"/>',
        f'<circle cx="706" cy="62" r="20" fill="{cue}" opacity="0.18"/>',
    ]
    return svg("".join(body))


def matrix(c):
    """Dotmatrix: the name on an LED dot panel, lit cells white, the rest faintly
    there, and a red dot for a full stop."""
    from dotmatrix import text, text_width, circle as dot_circle
    pitch, r = 14, 5
    w = text_width(WORD, pitch) + 2 * pitch
    x0, y0 = (LW - w) / 2 + r, (LH - 6 * pitch) / 2
    body = [
        text(WORD, x0, y0, pitch, r, c["bright_foreground"], off=c["foreground"], off_op=0.12),
        dot_circle(x0 + text_width(WORD, pitch) + pitch, y0 + 6 * pitch, r + 1, c["accent"]),
    ]
    return svg("".join(body))


STYLES = {
    "lightgrid": neon,
    "lightgrid-red": neon,
    "hexmesh": terminal,
    "hexmesh-day": terminal,
    "manga": ink,
    "manga-night": lambda c: ink(c, night=True),
    "cyberpunk": glitch,
    "cyberpunk-day": glitch,
    "cyberpunk-matrix": lambda c: glitch(c, split="green"),
    "cyberpunk-matrix-day": lambda c: glitch(c, split="green"),
    "cyberpunk-noir": lambda c: glitch(c, split="magenta", bar=c["red"]),
    "cyberpunk-noir-day": lambda c: glitch(c, split="magenta", bar=c["red"]),
    "cyberpunk-ember": chamfer,
    "cyberpunk-ember-day": chamfer,
    "notebook": scrawl,
    "phosphor": crt,
    "service-bay": signage,
    "service-bay-day": signage,
    "updraft": gale,
    "updraft-day": ink,
    "heisei-retro": faded,
    "heisei-retro-titleless": faded,
    "teal-stage": stage,
    "fieldkit": field,
    "dotmatrix": matrix,
    "dotmatrix-day": matrix,
}


# ------------------------------------------------------------------ output

def rasterise(svg_text, out, w, h):
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as f:
        f.write(svg_text)
        path = f.name
    try:
        subprocess.run(["rsvg-convert", "-w", str(w), "-h", str(h), "-o", out, path], check=True)
    finally:
        os.remove(path)


def preview(theme, c, logo, out):
    """The unlock screen as Plymouth draws it (omarchy.script): logo centred,
    entry 40px below, lock to its left at 80% of the entry's height, bullets
    7px with 5px gaps from 20px in. Assets recoloured to the text colour with
    the same +level-colors omarchy-plymouth-set uses."""
    bg, fg = c["background"], c["foreground"]
    with tempfile.TemporaryDirectory() as tmp:
        def tint(name):
            p = os.path.join(tmp, name)
            subprocess.run(["magick", os.path.join(PLYMOUTH, name), "-channel", "RGB",
                            "+level-colors", f"{fg},{fg}", p], check=True)
            return p
        entry, lock, bullet = tint("entry.png"), tint("lock.png"), tint("bullet.png")
        lx, ly = PW // 2 - LW // 2, PH // 2 - LH // 2
        ex, ey = PW // 2 - 286 // 2, ly + LH + 40
        lh = round(48 * 0.8)
        lw = round(84 * lh / 96)
        cmd = ["magick", "-size", f"{PW}x{PH}", f"xc:{bg}",
               logo, "-geometry", f"+{lx}+{ly}", "-composite",
               entry, "-geometry", f"+{ex}+{ey}", "-composite",
               "(", lock, "-resize", f"{lw}x{lh}!", ")", "-geometry", f"+{ex - lw - 15}+{ey + 24 - lh // 2}", "-composite"]
        for i in range(4):
            cmd += ["(", bullet, "-resize", "7x7!", ")", "-geometry", f"+{ex + 20 + i * 12}+{ey + 24 - 4}", "-composite"]
        cmd.append(out)
        subprocess.run(cmd, check=True)


def main():
    names = sys.argv[1:] or list(STYLES)
    for theme in names:
        if theme not in STYLES:
            print(f"  skip {theme}: no splash style")
            continue
        c = colors(theme)
        d = os.path.join(THEMES, theme)
        logo = os.path.join(d, "unlock.png")
        rasterise(STYLES[theme](c), logo, LW, LH)
        preview(theme, c, logo, os.path.join(d, "preview-unlock.png"))
        print(f"  {theme}: unlock.png ({os.path.getsize(logo) // 1024} KB), preview-unlock.png")


if __name__ == "__main__":
    main()
