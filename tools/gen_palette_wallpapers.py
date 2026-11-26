#!/usr/bin/env python3
"""Palette wallpapers: Survey, Horizon, Current, Tiles, Celestial, Orrery, Dither.

Original generated art for every theme at once. Each piece is drawn from the
theme's own colors.toml (ground, ink, accent and its spot hues), so one set
fits all of them, light and dark. Seeded RNG, so output is reproducible.

    4-survey     topographic contours, accented index lines, a map legend
    5-horizon    mountain ranges receding into haze under a banded sun
    6-current    a flow field of streamlines pooling into the theme's hues
    7-tiles      Truchet arcs knotted into a maze, the accent flooding in
    8-celestial  a star chart with six invented constellations
    9-orrery     a drafted solar system with a degree scale and a comet
    99-dither    a Bayer-dithered glow rising from the horizon

Omarchy orders a theme's backgrounds with a plain sort, so the last piece is
99 rather than 10 (which would land between 1 and 2), and the theme's own
1-3 stay first.

Saved as WebP: lossless, except Current and Tiles, whose thousands of fine
strokes are lossy at q92 (a quarter of the size, no visible change).

The drawing code is JavaScript (palette_wallpapers.js), shared with the
proposals page on pages; this script renders it at 2560x1440 in headless
Chromium, one screenshot per piece, then converts it with magick.

    ./gen_palette_wallpapers.py [theme ...] [--only slug,slug] [--out DIR]
        # default: every theme in ../omarchy/themes, into <theme>/backgrounds

Requires chromium (or google-chrome-stable) and magick.
"""

import argparse
import concurrent.futures
import json
import os
import shutil
import subprocess
import sys
import tempfile
import tomllib

HERE = os.path.dirname(os.path.abspath(__file__))
THEMES = os.path.abspath(os.path.join(HERE, "..", "omarchy", "themes"))
LIB = os.path.join(HERE, "palette_wallpapers.js")
SLUGS = ["survey", "horizon", "current", "tiles", "celestial", "orrery", "dither"]
NUMBERS = ["4", "5", "6", "7", "8", "9", "99"]  # the themes' own pieces are 1-3
LOSSY = {"current", "tiles"}
W, H = 2560, 1440

PAGE = """<!doctype html><html><head><meta charset="utf-8">
<style>html,body{margin:0;overflow:hidden;background:#000}canvas{display:block;width:%(w)dpx;height:%(h)dpx}</style>
</head><body><canvas id="c" width="%(w)d" height="%(h)d"></canvas>
<script>const PALETTES = %(palettes)s;
%(lib)s
const [theme, slug] = location.hash.slice(1).split("/");
const ctx = document.getElementById("c").getContext("2d");
Promise.all([document.fonts.load('700 18px "JetBrainsMono Nerd Font"'), document.fonts.load('700 18px "JetBrains Mono"')]).catch(() => {}).then(() => {
  Q = 1; ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.lineJoin = "round";
  CONCEPTS.find(c => c.slug === slug).draw(ctx, palette(theme));
});
</script></body></html>"""


def browser():
    for name in ("chromium", "google-chrome-stable", "google-chrome"):
        path = shutil.which(name)
        if path:
            return path
    sys.exit("chromium not found")


def palettes():
    out = {}
    for theme in sorted(os.listdir(THEMES)):
        path = os.path.join(THEMES, theme, "colors.toml")
        if os.path.isfile(path):
            with open(path, "rb") as f:
                out[theme] = {k: v for k, v in tomllib.load(f).items() if isinstance(v, str)}
    return out


def render(chrome, page, theme, slug, dst, profile):
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    cmd = [chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
           f"--user-data-dir={profile}", "--virtual-time-budget=20000", f"--window-size={W},{H}",
           f"--screenshot={dst}", f"file://{page}#{theme}/{slug}"]
    png = os.path.join(profile + ".png")
    cmd[cmd.index(f"--screenshot={dst}")] = f"--screenshot={png}"
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=180)
    webp = ["-quality", "92"] if slug in LOSSY else ["-define", "webp:lossless=true"]
    subprocess.run(["magick", png, *webp, dst], check=True)
    os.remove(png)
    return dst


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("themes", nargs="*")
    ap.add_argument("--only", help="comma-separated slugs")
    ap.add_argument("--out", help="write every PNG here as <theme>-<n>-<slug>.webp instead")
    ap.add_argument("-j", "--jobs", type=int, default=4)
    args = ap.parse_args()

    pals = palettes()
    themes = args.themes or list(pals)
    for t in themes:
        if t not in pals:
            sys.exit(f"unknown theme: {t}")
    slugs = args.only.split(",") if args.only else SLUGS
    for s in slugs:
        if s not in SLUGS:
            sys.exit(f"unknown piece: {s}")

    chrome = browser()
    with tempfile.TemporaryDirectory() as tmp:
        page = os.path.join(tmp, "render.html")
        with open(LIB, encoding="utf-8") as f:
            lib = f.read()
        with open(page, "w", encoding="utf-8") as f:
            f.write(PAGE % {"w": W, "h": H, "palettes": json.dumps(pals), "lib": lib})

        jobs = []
        for t in themes:
            for s in slugs:
                name = f"{NUMBERS[SLUGS.index(s)]}-{s}.webp"
                dst = os.path.join(args.out, f"{t}-{name}") if args.out else os.path.join(THEMES, t, "backgrounds", name)
                jobs.append((t, s, dst))
        with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
            futures = [pool.submit(render, chrome, page, t, s, dst, os.path.join(tmp, f"profile-{i % args.jobs}-{i}"))
                       for i, (t, s, dst) in enumerate(jobs)]
            for fut in concurrent.futures.as_completed(futures):
                print(os.path.relpath(fut.result()))


if __name__ == "__main__":
    main()
