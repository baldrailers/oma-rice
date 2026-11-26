#!/usr/bin/env python3
"""Render the Fieldkit theme's original field survey wallpaper."""

import argparse
import math
from pathlib import Path

from wallpaper import H, W, header, poly, render


def field_survey():
    defs = """
    <radialGradient id="screen" cx="69%" cy="49%" r="72%">
      <stop stop-color="#263c2a"/><stop offset="1" stop-color="#0c1511"/>
    </radialGradient>
    <pattern id="grid" width="52" height="52" patternUnits="userSpaceOnUse">
      <path d="M0 52V0H52" fill="none" stroke="#86c875" opacity=".09"/>
    </pattern>
    <pattern id="scan" width="8" height="6" patternUnits="userSpaceOnUse">
      <path d="M0 5.5H8" stroke="#a9f88a" opacity=".055"/>
    </pattern>"""
    layers = [
        header(defs),
        f'<rect width="{W}" height="{H}" fill="url(#screen)"/>',
        f'<rect width="{W}" height="{H}" fill="url(#grid)"/>',
    ]
    for index in range(10):
        radius = 78 + index * 51
        points = []
        for step in range(160):
            angle = step * math.tau / 160
            contour = radius * (1 + 0.08 * math.sin(3 * angle + index * 0.12)
                                + 0.035 * math.cos(7 * angle))
            points.append((1860 + contour * math.cos(angle) * 1.12,
                           703 + contour * math.sin(angle)))
        opacity = 0.37 if index % 3 == 0 else 0.23
        layers.append(f'<path d="{poly(points)}" fill="none" stroke="#7baa6f" opacity="{opacity}"/>')

    layers.extend([
        '<path d="M1800 703h120M1860 643v120" stroke="#8ab57e" opacity=".4"/>',
        '<circle cx="1860" cy="703" r="8" fill="none" stroke="#e1b77c" opacity=".58"/>',
        '<text x="155" y="1270" fill="#77a66b" font-family="DejaVu Sans Mono" '
        'font-size="25" letter-spacing="5">FIELD SURVEY / SECTOR 04</text>',
        '<path d="M155 1294h285m-285 -8v16m57 -8v8m57 -8v8m57 -8v8m57 -8v8m57 -16v16" '
        'stroke="#77a66b" opacity=".58"/>',
        f'<rect width="{W}" height="{H}" fill="url(#scan)"/>',
        '</svg>',
    ])
    return "".join(layers)


def main():
    default = Path(__file__).resolve().parents[1] / "omarchy/themes/fieldkit/backgrounds"
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("outdir", nargs="?", type=Path, default=default)
    args = parser.parse_args()
    render(field_survey(), str(args.outdir / "1-field-survey.png"))


if __name__ == "__main__":
    main()
