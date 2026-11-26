"""Shared helpers for the theme wallpaper generators.

The wallpapers are built as SVG and rasterised with rsvg-convert. Glow is faked
by drawing each path several times at increasing width and low opacity rather
than with an SVG filter -- deterministic, and it sidesteps librsvg filter
quirks entirely.
"""

import math
import os
import subprocess

W, H = 2560, 1440

# Draw a path three times: wide faint halo, mid glow, bright core.
BLOOM_PASSES = ((6.0, 0.06), (2.6, 0.14), (1.0, 1.0))


def bloom(d, color, core_w, op=1.0, cap="round", passes=BLOOM_PASSES):
    out = []
    for mul, a in passes:
        out.append(
            f'<path d="{d}" fill="none" stroke="{color}" '
            f'stroke-width="{core_w * mul:.2f}" '
            f'stroke-opacity="{a * op:.3f}" '
            f'stroke-linecap="{cap}" stroke-linejoin="round"/>'
        )
    return "".join(out)


def dot(x, y, color, r, op=1.0):
    """A glowing point: wide halo, mid ring, solid core."""
    return (
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r * 5.0:.1f}" fill="{color}" opacity="{0.07 * op:.3f}"/>'
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r * 2.1:.1f}" fill="{color}" opacity="{0.22 * op:.3f}"/>'
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.1f}" fill="{color}" opacity="{op:.3f}"/>'
    )


def header(defs=""):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
        f'viewBox="0 0 {W} {H}">\n<defs>{defs}</defs>\n'
    )


def hex_pts(cx, cy, r, rot=0.0):
    """Flat-top hexagon vertices: 2r wide, sqrt(3)*r tall."""
    return [
        (cx + r * math.cos(rot + k * math.pi / 3),
         cy + r * math.sin(rot + k * math.pi / 3))
        for k in range(6)
    ]


def poly(pts, close=True):
    d = "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts)
    return d + " Z" if close else d


def vignette(id_="vig", inner=48, alpha=0.66, cx=50, cy=50, r=75):
    return (
        f'<radialGradient id="{id_}" cx="{cx}%" cy="{cy}%" r="{r}%">'
        f'<stop offset="{inner}%" stop-color="#000" stop-opacity="0"/>'
        f'<stop offset="100%" stop-color="#000" stop-opacity="{alpha}"/>'
        f"</radialGradient>"
    )


def render(svg, out_png, width=W, height=H):
    """Write the SVG next to the target and rasterise it."""
    os.makedirs(os.path.dirname(out_png), exist_ok=True)
    svg_path = out_png.rsplit(".", 1)[0] + ".svg"
    with open(svg_path, "w") as f:
        f.write(svg)
    subprocess.run(
        ["rsvg-convert", "-w", str(width), "-h", str(height), "-o", out_png, svg_path],
        check=True,
    )
    os.remove(svg_path)
    print(f"  {os.path.basename(out_png)}  ({os.path.getsize(out_png) // 1024} KB)")
