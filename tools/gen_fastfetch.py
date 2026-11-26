#!/usr/bin/env python3
"""Per-theme fastfetch logos: fastfetch.txt in every theme that has a launcher logo.

The art is the launcher logo itself (omarchy/plugins/jaf.launcher/Logos.js),
rasterised and turned into half-block characters, so each cell is two pixels
tall and the logo keeps its square shape in the terminal. Strokes take the bar's
text colour and filled parts its active colour (shell.bar.toml), as truecolor
escapes -- fastfetch prints it with logo type file-raw, see
fastfetch/config.jsonc.

    ./gen_fastfetch.py [theme ...]     # default: every theme in Logos.js

Requires node (to read Logos.js), rsvg-convert and magick.
"""

import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.join(HERE, "..")
THEMES = os.path.join(REPO, "omarchy", "themes")
LOGOS = os.path.join(REPO, "omarchy", "plugins", "jaf.launcher", "Logos.js")

SIZE = 40   # pixels square: 40 columns by 20 rows; keep in step with config.jsonc


def load_logos():
    """Logos.js is QML-flavoured JavaScript; strip the pragma and evaluate it."""
    js = ("const fs = require('fs');"
          "const src = fs.readFileSync(process.argv[1], 'utf8').replace('.pragma library', '');"
          "eval(src + '; console.log(JSON.stringify(byTheme));');")
    out = subprocess.run(["node", "-e", js, LOGOS], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def bar_colors(theme):
    c = {}
    for line in open(os.path.join(THEMES, theme, "shell.bar.toml")):
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.split("=", 1)
            c[k.strip()] = v.strip().strip('"')
    return c["text"], c["active"]


def mask(parts, which, tmp):
    """Alpha of one layer (strokes or fills) at SIZE x SIZE, row-major 0..255."""
    paths = []
    for p in parts:
        if which == "stroke" and p.get("stroke"):
            paths.append(f'<path d="{p["d"]}" fill="none" stroke="#000" stroke-width="{p["stroke"]}"/>')
        if which == "fill" and p.get("fill"):
            paths.append(f'<path d="{p["d"]}" fill="#000" fill-rule="evenodd"/>')
    svg = os.path.join(tmp, f"{which}.svg")
    png = os.path.join(tmp, f"{which}.png")
    with open(svg, "w") as f:
        f.write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 24 24">'
                + "".join(paths) + "</svg>")
    subprocess.run(["rsvg-convert", "-w", str(SIZE), "-h", str(SIZE), "-o", png, svg], check=True)
    raw = subprocess.run(["magick", png, "-alpha", "extract", "-depth", "8", "gray:-"],
                         check=True, capture_output=True).stdout
    return raw


def sgr(hex_color):
    h = hex_color.lstrip("#")
    return "\033[38;2;{};{};{}m".format(*(int(h[i:i + 2], 16) for i in (0, 2, 4)))


def art(parts, ink, spot):
    with tempfile.TemporaryDirectory() as tmp:
        stroke, fill = mask(parts, "stroke", tmp), mask(parts, "fill", tmp)

    def px(x, y):
        """Which colour a pixel takes: fills sit on top of strokes."""
        i = y * SIZE + x
        if fill[i] > 110:
            return spot
        if stroke[i] > 110:
            return ink
        return None

    lines = []
    for row in range(SIZE // 2):
        out, current = [], None
        for x in range(SIZE):
            top, bot = px(x, row * 2), px(x, row * 2 + 1)
            if top is None and bot is None:
                out.append(" ")
                continue
            # One foreground per cell: when the halves differ, the top wins.
            color = top or bot
            ch = "█" if top and bot else ("▀" if top else "▄")
            if color != current:
                out.append(sgr(color))
                current = color
            out.append(ch)
        lines.append("".join(out).rstrip() + "\033[0m")
    return "\n".join(lines) + "\n"


def main():
    logos = load_logos()
    for theme in sys.argv[1:] or sorted(logos):
        ink, spot = bar_colors(theme)
        with open(os.path.join(THEMES, theme, "fastfetch.txt"), "w") as f:
            f.write(art(logos[theme], ink, spot))
        print(f"  {theme}/fastfetch.txt  (ink {ink}, spot {spot})")


if __name__ == "__main__":
    main()
