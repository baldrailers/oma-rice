"""Dot-matrix drawing for the Dotmatrix theme: a 5x7 LED font and a dot grid.

Everything is plain SVG circles on a fixed pitch, so the lettering needs no
font installed and renders the same in the wallpapers, the splash and the
preview card. Only the glyphs the art uses are defined.
"""

GLYPHS = {
    "A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "Y": ["#...#", "#...#", ".#.#.", "..#..", "..#..", "..#..", "..#.."],
    " ": ["....."] * 7,
}


def circle(x, y, r, fill, op=1.0):
    o = f' opacity="{op:.3f}"' if op < 1 else ""
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{r:.2f}" fill="{fill}"{o}/>'


def text_width(word, pitch):
    """Width in px of a word: 5 columns a letter, 1 column between letters."""
    return (len(word) * 6 - 1) * pitch


def text(word, x, y, pitch, r, on, off=None, off_op=1.0):
    """Lettering with its top-left dot centred on (x, y). Unlit cells are drawn
    in `off` when given, as on an LED panel."""
    out = []
    for i, ch in enumerate(word):
        rows = GLYPHS[ch]
        for row, line in enumerate(rows):
            for col, cell in enumerate(line):
                cx, cy = x + (i * 6 + col) * pitch, y + row * pitch
                if cell == "#":
                    out.append(circle(cx, cy, r, on))
                elif off:
                    out.append(circle(cx, cy, r, off, off_op))
    return "".join(out)


def grid(w, h, pitch, r, fill, op=1.0, skip=None):
    """A full field of dots, cell centres at pitch/2 + k*pitch. `skip(x, y)`
    leaves a cell out (where something brighter will be drawn)."""
    out = []
    y = pitch / 2
    while y < h:
        x = pitch / 2
        while x < w:
            if not (skip and skip(x, y)):
                out.append(circle(x, y, r, fill, op))
            x += pitch
        y += pitch
    return "".join(out)
