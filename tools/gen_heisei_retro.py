#!/usr/bin/env python3
"""Render Faded Sun, the Heisei Retro theme's original wallpaper."""

import argparse
from pathlib import Path

from wallpaper import H, W, header, render


def faded_sun():
    defs = """
    <linearGradient id="sky" x2="0" y2="1">
      <stop stop-color="#4c6a83"/><stop offset="1" stop-color="#273c50"/>
    </linearGradient>
    <pattern id="grid" width="42" height="42" patternUnits="userSpaceOnUse">
      <path d="M42 0H0v42" stroke="#c5d5d8" stroke-opacity=".08" fill="none"/>
    </pattern>
    <pattern id="scan" width="4" height="4" patternUnits="userSpaceOnUse">
      <path d="M0 3.5H4" stroke="#111c2a" stroke-opacity=".15"/>
    </pattern>"""
    shapes = """
    <rect width="1600" height="900" fill="url(#sky)"/>
    <circle cx="1265" cy="332" r="204" fill="#d9bf7e" opacity=".72"/>
    <rect width="1600" height="900" fill="url(#grid)"/>
    <path d="M0 720l290-114 214 35 293-71 234 89 569-124v365H0z" fill="#3a5368"/>
    <path d="M0 800l287-87 352 7 220-38 344 38 397-81v261H0z" fill="#32495e"/>
    <path d="M0 832l371-63 258 34 404-18 567-50" fill="none" stroke="#dac489" stroke-opacity=".29"/>
    <rect width="1600" height="900" fill="url(#scan)"/>"""
    return header(defs) + f'<g transform="scale({W / 1600} {H / 900})">{shapes}</g></svg>'


def main():
    themes = Path(__file__).resolve().parents[1] / "omarchy/themes"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("outdir", nargs="?", type=Path)
    args = parser.parse_args()
    outputs = [args.outdir] if args.outdir else [
        themes / name / "backgrounds" for name in ("heisei-retro", "heisei-retro-titleless")
    ]
    for output in outputs:
        render(faded_sun(), str(output / "1-faded-sun.png"))


if __name__ == "__main__":
    main()
