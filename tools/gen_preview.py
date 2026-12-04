#!/usr/bin/env python3
"""Theme-picker preview cards.

Composites a mock terminal window, lit in the theme's accent, over the theme's
first wallpaper. `omarchy-theme-switcher` shows preview.png in the theme picker.

    ./gen_preview.py [lightgrid|lightgrid-red|hexmesh|hexmesh-day|manga|manga-night|cyberpunk|cyberpunk-day|cyberpunk-matrix|cyberpunk-matrix-day|cyberpunk-noir|cyberpunk-noir-day|cyberpunk-ember|cyberpunk-ember-day|notebook|phosphor|service-bay|service-bay-day|updraft|updraft-day|nothing|dotmatrix-day|all]
"""

import os
import subprocess
import sys
import tempfile
import unicodedata

PW, PH = 1800, 1012
MONO = "JetBrains Mono, CaskaydiaMono Nerd Font, DejaVu Sans Mono, monospace"

THEMES = {
    "dotmatrix-day": {
        "label": "",
        "wallpaper": "1-ring.png",
        "style": "dotmatrix",
        # Paper white, hairline grey edge, the same red recording dot.
        "edge": "#d4d4d4",
        "accent": "#d71921",
        "pale": "#000000",
        "bg": "#f2f2f2",
        "darkbg": "#f2f2f2",
        "fg": "#1a1a1a",
        "dim": "#8a8a8a",
        "red": "#a3121a",
        "orange": "#5a5a5a",
        "yellow": "#3d3d3d",
        "green": "#1f1f1f",
        "blue": "#6b6b6b",
        "magenta": "#7d7d7d",
        "rows": [
            [("dim", "~/"), ("accent", " ● "), ("fg", "omarchy theme set dotmatrix-day")],
            [("fg", "  as little design as possible.")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("fg", "ls glyphs/")],
            [("blue", "  matrix/"), ("dim", "  "), ("fg", "ring.svg"), ("dim", "  "), ("orange", "dots.toml")],
            [("blue", "  sounds/"), ("dim", "  "), ("green", "tick.wav"), ("dim", "  "), ("yellow", "beep.wav")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("fg", "record --mono")],
            [("green", "  ok "), ("dim", "00:42 captured"), ("red", "  ● rec")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("pale", "█")],
        ],
    },
    "dotmatrix": {
        "label": "",
        "wallpaper": "1-ring.png",
        "style": "dotmatrix",
        # True black, hairline grey edge, one red recording dot.
        "edge": "#2b2b2b",
        "accent": "#d71921",
        "pale": "#ffffff",
        "bg": "#000000",
        "darkbg": "#000000",
        "fg": "#e8e8e8",
        "dim": "#6b6b6b",
        "red": "#ff453a",
        "orange": "#a8a8a8",
        "yellow": "#d4d4d4",
        "green": "#f2f2f2",
        "blue": "#9a9a9a",
        "magenta": "#808080",
        "rows": [
            [("dim", "~/"), ("accent", " ● "), ("fg", "omarchy theme set nothing")],
            [("fg", "  less, but better.")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("fg", "ls glyphs/")],
            [("blue", "  matrix/"), ("dim", "  "), ("fg", "ring.svg"), ("dim", "  "), ("orange", "dots.toml")],
            [("blue", "  sounds/"), ("dim", "  "), ("green", "tick.wav"), ("dim", "  "), ("yellow", "beep.wav")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("fg", "record --mono")],
            [("green", "  ok "), ("dim", "00:42 captured"), ("red", "  ● rec")],
            [],
            [("dim", "~/"), ("accent", " ● "), ("pale", "█")],
        ],
    },
    "heisei-retro": {
        "label": "Terminal / evening session",
        "wallpaper": "1-faded-sun.png",
        "style": "heisei",
        "accent": "#d8bd76", "pale": "#e9d498",
        "bg": "#2b4359", "darkbg": "#263c50",
        "fg": "#e4e4d3", "dim": "#adbec5",
        "red": "#e2a59d", "orange": "#d5aa8c", "yellow": "#d8bd76",
        "green": "#b0c7a6", "blue": "#a4bfdb", "magenta": "#c5b3ca",
        "rows": [
            [("accent", "~/sessions $ "), ("fg", "ls")],
            [("blue", "  evening-mix/    field-recordings/"), ("fg", "    notes.txt")],
            [],
            [("accent", "~/sessions $ "), ("fg", "cat notes.txt")],
            [("fg", "  16:42  Evening session")],
            [("dim", "  Side A  /  Room tone")],
            [("dim", "  Side B  /  Station ambience")],
            [],
            [("accent", "~/sessions $ "), ("pale", "▏")],
        ],
    },
    "fieldkit": {
        "label": "FIELD TERMINAL / SECTOR 04",
        "wallpaper": "1-field-survey.png",
        "style": "focus-tab",
        "bezel": "#657354",
        "accent": "#a9f88a", "pale": "#caffb8",
        "bg": "#111c15", "darkbg": "#0d1710",
        "fg": "#bdedaa", "dim": "#82ab76",
        "red": "#e1b77c", "orange": "#dda467", "yellow": "#f8d299",
        "green": "#a9f88a", "blue": "#86bac4", "magenta": "#bcadcf",
        "rows": [
            [("accent", "> "), ("fg", "inspect --receiver")],
            [("dim", "  Signal strength  "), ("green", "██████░░"), ("fg", "  76%")],
            [("dim", "  Local cache      "), ("fg", "READY")],
            [],
            [("accent", "> "), ("fg", "catalog --recent")],
            [("dim", "  survey-04.map    repair.log")],
            [],
            [("accent", "> "), ("pale", "█")],
        ],
    },
    "teal-stage": {
        "label": "TEAL STAGE / UNDERLINE",
        "wallpaper": "1-stage.webp",
        "style": "focus-tab",
        "accent": "#39d9ce", "pale": "#83fff1",
        "bg": "#101821", "darkbg": "#0b1119",
        "fg": "#d9f1f0", "dim": "#7f9ba6",
        "red": "#ff6099", "orange": "#ffa474", "yellow": "#f2d584",
        "green": "#77deaf", "blue": "#81afff", "magenta": "#e774bf",
        "rows": [
            [("accent", "~/ ❯ "), ("fg", "omarchy theme set teal-stage")],
            [],
            [("accent", "~/ ❯ "), ("fg", "ls ~/Music")],
            [("blue", "  sessions/"), ("dim", "    "), ("magenta", "voicebank/")],
            [("yellow", "  01-stage.wav"), ("dim", "  "), ("green", "mix.flac")],
            [],
            [("accent", "~/ ❯ "), ("pale", "█")],
        ],
    },
    "lightgrid": {
        "label": "LIGHTGRID",
        "wallpaper": "1-the-grid.png",
        "accent": "#00d9ff",
        "pale": "#7df9ff",
        "bg": "#0a0f14",
        "darkbg": "#070b0f",
        "fg": "#c8e7f5",
        "dim": "#4a6b7c",
        "red": "#ff4d5a",
        "orange": "#ff9d2e",
        "yellow": "#ffcc33",
        "green": "#3dffb0",
        "blue": "#3ba9ff",
        "magenta": "#a97bff",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set lightgrid")],
            [("green", "  ▸ "), ("fg", "greetings, programs.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls --tree src")],
            [("blue", "  src/"), ("dim", " ── "), ("magenta", "grid.rs"), ("dim", "  "), ("yellow", "disc.rs")],
            [("blue", "      "), ("dim", " ── "), ("orange", "cycle.rs"), ("dim", "  "), ("red", "core.rs")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "cargo test")],
            [("green", "  ok "), ("dim", "48 passed"), ("red", "  0 failed")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "lightgrid-red": {
        "label": "LIGHTGRID RED",
        "wallpaper": "1-the-grid.png",
        "accent": "#ff2a3a",
        "pale": "#ff8c94",
        "bg": "#0f0708",
        "darkbg": "#0a0405",
        "fg": "#f2d4d5",
        "dim": "#7c4a4d",
        "red": "#ff4d5a",
        "orange": "#ff7a2e",
        "yellow": "#ffc23d",
        "green": "#3dff9e",
        "blue": "#4fd8ff",
        "magenta": "#ff5cae",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set lightgrid-red")],
            [("green", "  ▸ "), ("fg", "permanence code: located.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls --tree src")],
            [("blue", "  src/"), ("dim", " ── "), ("magenta", "ares.rs"), ("dim", "  "), ("yellow", "athena.rs")],
            [("blue", "      "), ("dim", " ── "), ("orange", "dillinger.rs"), ("dim", "  "), ("red", "lattice.rs")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "cargo test")],
            [("green", "  ok "), ("dim", "48 passed"), ("red", "  0 failed")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "hexmesh": {
        "label": "HEXMESH",
        "wallpaper": "1-hex-mesh.png",
        "accent": "#9fef00",
        "pale": "#c5f467",
        "bg": "#111927",
        "darkbg": "#0b121f",
        "fg": "#a4b1cd",
        "dim": "#313f55",
        "red": "#ff3e3e",
        "orange": "#ff7a1f",
        "yellow": "#ffaf00",
        "green": "#2ee7b6",
        "blue": "#5cb2ff",
        "magenta": "#c16cfa",
        "rows": [
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("fg", "nmap -sC -sV 10.10.11.42")],
            [("green", "  open "), ("dim", " 22/tcp  "), ("fg", "ssh   "), ("blue", "OpenSSH 8.9p1")],
            [("green", "  open "), ("dim", " 80/tcp  "), ("fg", "http  "), ("blue", "nginx 1.18.0")],
            [],
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("fg", "./exploit.py --rev 10.10.14.7")],
            [("accent", "  [+] "), ("fg", "shell as "), ("magenta", "www-data")],
            [("accent", "  [+] "), ("fg", "user.txt  "), ("pale", "captured")],
            [("yellow", "  [!] "), ("fg", "root.txt  "), ("orange", "pending")],
            [("red", "  [-] "), ("dim", "sudo -l: no cached creds")],
            [],
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "hexmesh-day": {
        "label": "HEXMESH DAY",
        "wallpaper": "1-hex-mesh.png",
        "accent": "#4f8f00",
        "pale": "#2f6b00",
        "bg": "#f2f5f9",
        "darkbg": "#e6ebf2",
        "fg": "#1a2332",
        "dim": "#7d8aa0",
        "red": "#d42a2a",
        "orange": "#c85a0c",
        "yellow": "#a87400",
        "green": "#0e9c78",
        "blue": "#1f6fc4",
        "magenta": "#8a3fd1",
        "rows": [
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("fg", "nmap -sC -sV 10.10.11.42")],
            [("green", "  open "), ("dim", " 22/tcp  "), ("fg", "ssh   "), ("blue", "OpenSSH 8.9p1")],
            [("green", "  open "), ("dim", " 80/tcp  "), ("fg", "http  "), ("blue", "nginx 1.18.0")],
            [],
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("fg", "./exploit.py --rev 10.10.14.7")],
            [("accent", "  [+] "), ("fg", "shell as "), ("magenta", "www-data")],
            [("accent", "  [+] "), ("fg", "user.txt  "), ("pale", "captured")],
            [("yellow", "  [!] "), ("fg", "root.txt  "), ("orange", "pending")],
            [("red", "  [-] "), ("dim", "sudo -l: no cached creds")],
            [],
            [("dim", "~/hexmesh"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "manga": {
        "label": "MANGA",
        "wallpaper": "1-focus-lines.png",
        # Printed, not lit: a solid ink frame with a hard offset shadow
        # instead of the bloom the dark themes use.
        "style": "ink",
        "accent": "#d62828",
        "pale": "#141414",
        "bg": "#f6f1e4",
        "darkbg": "#ece5d3",
        "fg": "#1a1a1a",
        "dim": "#8a8273",
        "red": "#c81d25",
        "orange": "#c4540c",
        "yellow": "#9a6b00",
        "green": "#2e7d32",
        "blue": "#1f57b8",
        "magenta": "#9c2d86",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set manga")],
            [("red", "  ドン！ "), ("fg", "theme applied.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls chapters/")],
            [("blue", "  ch01/"), ("dim", "  "), ("magenta", "panels.svg"), ("dim", "  "), ("orange", "tones.png")],
            [("blue", "  ch02/"), ("dim", "  "), ("green", "script.md"), ("dim", "  "), ("yellow", "sfx.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "make print")],
            [("green", "  ok "), ("dim", "24 pages inked"), ("red", "  0 smudged")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "manga-night": {
        "label": "MANGA NIGHT",
        "wallpaper": "2-page-panels.png",
        "style": "ink",
        # Paper-white frame; the hard shadow is screentone grey, since a pale
        # shadow on a dark page reads as a glow.
        "shadow": "#4a4a4a",
        "accent": "#e63946",
        "pale": "#efe8d8",
        "bg": "#141414",
        "darkbg": "#0e0e0e",
        "fg": "#efe8d8",
        "dim": "#7d776b",
        "red": "#ff5c5c",
        "orange": "#ff8c42",
        "yellow": "#ffd23f",
        "green": "#7bc96f",
        "blue": "#6ea8fe",
        "magenta": "#e07bd0",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set manga-night")],
            [("yellow", "  ゴゴゴ "), ("fg", "the city sleeps.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls chapters/")],
            [("blue", "  ch13/"), ("dim", "  "), ("magenta", "rooftops.svg"), ("dim", "  "), ("orange", "neon.png")],
            [("blue", "  ch14/"), ("dim", "  "), ("green", "script.md"), ("dim", "  "), ("yellow", "sfx.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "make print --night")],
            [("green", "  ok "), ("dim", "24 pages inked"), ("red", "  0 smudged")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk": {
        "label": "CYBERPUNK",
        "wallpaper": "2-skyline.png",
        "style": "ink",
        # Cyan frame with a magenta hard shadow: the chromatic-split glitch.
        "shadow": "#ff2a6d",
        "accent": "#ff2a6d",
        "pale": "#00f0ff",
        "bg": "#0d0b1a",
        "darkbg": "#090812",
        "fg": "#e0f7ff",
        "dim": "#6b5f8a",
        "red": "#ff3355",
        "orange": "#ff8a00",
        "yellow": "#fcee0a",
        "green": "#39ff88",
        "blue": "#00f0ff",
        "magenta": "#c45cff",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk")],
            [("yellow", "  ドドド "), ("fg", "wake up, the city's burning.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls implants/")],
            [("blue", "  optics/"), ("dim", "  "), ("magenta", "kiroshi.bin"), ("dim", "  "), ("orange", "sandevistan.so")],
            [("blue", "  netrun/"), ("dim", "  "), ("green", "breach.md"), ("dim", "  "), ("yellow", "daemons.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "jack-in --stealth")],
            [("green", "  ok "), ("dim", "ICE bypassed"), ("red", "  0 traces")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-day": {
        "label": "CYBERPUNK DAY",
        "wallpaper": "1-neon-alley.png",
        "style": "ink",
        # Navy frame, magenta hard shadow: the night theme's glitch by daylight.
        "shadow": "#e6195a",
        "accent": "#e6195a",
        "pale": "#1a1d2e",
        "bg": "#eef1f5",
        "darkbg": "#e2e7ee",
        "fg": "#1a1d2e",
        "dim": "#7a8199",
        "red": "#d1123f",
        "orange": "#c25e00",
        "yellow": "#a68f00",
        "green": "#0f8a4a",
        "blue": "#0089a6",
        "magenta": "#8a2fd1",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-day")],
            [("magenta", "  ドドド "), ("fg", "the city never sleeps, it just squints.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls implants/")],
            [("blue", "  optics/"), ("dim", "  "), ("magenta", "kiroshi.bin"), ("dim", "  "), ("orange", "sandevistan.so")],
            [("blue", "  netrun/"), ("dim", "  "), ("green", "breach.md"), ("dim", "  "), ("yellow", "daemons.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "jack-in --daylight")],
            [("green", "  ok "), ("dim", "ICE bypassed"), ("red", "  0 traces")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-matrix": {
        "label": "CYBERPUNK MATRIX",
        "wallpaper": "1-digital-rain.png",
        "style": "ink",
        # Matrix-green frame with a deep-green hard shadow: one phosphor.
        "shadow": "#00802a",
        "accent": "#d4ffe0",
        "pale": "#00ff41",
        "bg": "#050a07",
        "darkbg": "#030604",
        "fg": "#c8ffd4",
        "dim": "#4f7a5c",
        "red": "#ff3355",
        "orange": "#ff8a00",
        "yellow": "#fcee0a",
        "green": "#00ff41",
        "blue": "#2ee6c8",
        "magenta": "#c45cff",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-matrix")],
            [("green", "  コード "), ("fg", "the code is raining tonight.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls streams/")],
            [("blue", "  decoded/"), ("dim", "  "), ("magenta", "glitch.bin"), ("dim", "  "), ("orange", "carrier.so")],
            [("blue", "  raw/"), ("dim", "  "), ("green", "signal.log"), ("dim", "  "), ("yellow", "keys.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "decode --follow")],
            [("green", "  ok "), ("dim", "stream decoded"), ("red", "  0 dropped")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-matrix-day": {
        "label": "CYBERPUNK MATRIX DAY",
        "wallpaper": "3-glitch.png",
        "style": "ink",
        # Deep green frame, soft green hard shadow: the green code by daylight.
        "shadow": "#7cc495",
        "accent": "#00a832",
        "pale": "#0d5c2a",
        "bg": "#eef5ef",
        "darkbg": "#e1ebe3",
        "fg": "#0d2416",
        "dim": "#6f8a77",
        "red": "#d1123f",
        "orange": "#c25e00",
        "yellow": "#a68f00",
        "green": "#008f2a",
        "blue": "#00897a",
        "magenta": "#8a2fd1",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-matrix-day")],
            [("green", "  コード "), ("fg", "even at noon, the code keeps falling.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls streams/")],
            [("blue", "  decoded/"), ("dim", "  "), ("magenta", "glitch.bin"), ("dim", "  "), ("orange", "carrier.so")],
            [("blue", "  raw/"), ("dim", "  "), ("green", "signal.log"), ("dim", "  "), ("yellow", "keys.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "decode --daylight")],
            [("green", "  ok "), ("dim", "stream decoded"), ("red", "  0 dropped")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-noir": {
        "label": "CYBERPUNK NOIR",
        "wallpaper": "2-skyline.png",
        "style": "ink",
        # Black-and-white Cyberpunk: ink frame over a hard grey shadow.
        "shadow": "#6e6e6e",
        "accent": "#ffffff",
        "pale": "#ffffff",
        "bg": "#0b0b0b",
        "darkbg": "#070707",
        "fg": "#e6e6e6",
        "dim": "#6e6e6e",
        "red": "#ff2a3d",
        "orange": "#b3b3b3",
        "yellow": "#d9d9d9",
        "green": "#f2f2f2",
        "blue": "#9e9e9e",
        "magenta": "#8a8a8a",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-noir")],
            [("red", "  ノワール "), ("fg", "the neon's gone grey. the rain hasn't.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls implants/")],
            [("blue", "  optics/"), ("dim", "  "), ("magenta", "kiroshi.bin"), ("dim", "  "), ("orange", "sandevistan.so")],
            [("blue", "  netrun/"), ("dim", "  "), ("green", "breach.md"), ("dim", "  "), ("yellow", "daemons.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "jack-in --mono")],
            [("green", "  ok "), ("dim", "ICE bypassed"), ("red", "  0 traces")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-noir-day": {
        "label": "CYBERPUNK NOIR DAY",
        "wallpaper": "1-neon-alley.png",
        "style": "ink",
        # Black-and-white Cyberpunk: ink frame over a hard grey shadow.
        "shadow": "#9a9a9a",
        "accent": "#000000",
        "pale": "#111111",
        "bg": "#f2f2f2",
        "darkbg": "#e6e6e6",
        "fg": "#111111",
        "dim": "#7a7a7a",
        "red": "#c8102e",
        "orange": "#5e5e5e",
        "yellow": "#4d4d4d",
        "green": "#1f1f1f",
        "blue": "#555555",
        "magenta": "#6a6a6a",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-noir-day")],
            [("red", "  ノワール "), ("fg", "same city, printed in the morning paper.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls implants/")],
            [("blue", "  optics/"), ("dim", "  "), ("magenta", "kiroshi.bin"), ("dim", "  "), ("orange", "sandevistan.so")],
            [("blue", "  netrun/"), ("dim", "  "), ("green", "breach.md"), ("dim", "  "), ("yellow", "daemons.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "jack-in --newsprint")],
            [("green", "  ok "), ("dim", "ICE bypassed"), ("red", "  0 traces")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "phosphor": {
        "label": "PHOSPHOR",
        "wallpaper": "1-boot.png",
        # A lit terminal window on the amber tube: glowing edge, no hard shadow.
        "accent": "#ffd480",
        "pale": "#ffb000",
        "bg": "#0c0700",
        "darkbg": "#080500",
        "fg": "#ffb000",
        "dim": "#7a4d00",
        "red": "#ff5533",
        "orange": "#ff9a1f",
        "yellow": "#ffe066",
        "green": "#c2cc4a",
        "blue": "#f2c46b",
        "magenta": "#ff8a66",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set phosphor")],
            [("accent", "  READY. "), ("fg", "64K RAM SYSTEM  38911 BASIC BYTES FREE")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls /tapes")],
            [("blue", "  games/"), ("dim", "  "), ("magenta", "core.dmp"), ("dim", "  "), ("orange", "boot.bas")],
            [("blue", "  bbs/"), ("dim", "  "), ("green", "modem.cfg"), ("dim", "  "), ("yellow", "readme.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "dial 555-0199 --baud 2400")],
            [("green", "  CONNECT "), ("dim", "2400"), ("red", "  NO CARRIER")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-ember": {
        "label": "CYBERPUNK EMBER",
        "wallpaper": "3-monolith.png",
        "style": "ink",
        # Orange frame, cyan hard shadow: Cyberpunk's glitch with the colours swapped.
        "shadow": "#00e5ff",
        "accent": "#ff7a00",
        "pale": "#ff9a3c",
        "bg": "#0f0a08",
        "darkbg": "#0a0605",
        "fg": "#ffe8d6",
        "dim": "#7a6050",
        "red": "#ff3355",
        "orange": "#ff9a3c",
        "yellow": "#fcee0a",
        "green": "#39ff88",
        "blue": "#00e5ff",
        "magenta": "#ff2a6d",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-ember")],
            [("yellow", "  ゴゴゴ "), ("fg", "the city runs hot tonight.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls rigs/")],
            [("blue", "  deck/"), ("dim", "  "), ("magenta", "icebreaker.bin"), ("dim", "  "), ("orange", "overclock.so")],
            [("blue", "  ops/"), ("dim", "  "), ("green", "route.md"), ("dim", "  "), ("yellow", "heat.log")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "burn --all-cores")],
            [("green", "  ok "), ("dim", "throttle disengaged"), ("red", "  0 meltdowns")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "cyberpunk-ember-day": {
        "label": "CYBERPUNK EMBER DAY",
        "wallpaper": "1-cyberdeck.png",
        "style": "ink",
        # Orange frame, deep cyan hard shadow: Ember's glitch by daylight.
        "shadow": "#0089a6",
        "accent": "#e85d00",
        "pale": "#1f1410",
        "bg": "#f5efe9",
        "darkbg": "#ebe3da",
        "fg": "#1f1410",
        "dim": "#8a7a6e",
        "red": "#d1123f",
        "orange": "#b84a00",
        "yellow": "#a68f00",
        "green": "#0f8a4a",
        "blue": "#0089a6",
        "magenta": "#c4134c",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set cyberpunk-ember-day")],
            [("orange", "  ゴゴゴ "), ("fg", "the city runs hot, even at noon.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls rigs/")],
            [("blue", "  deck/"), ("dim", "  "), ("magenta", "icebreaker.bin"), ("dim", "  "), ("orange", "overclock.so")],
            [("blue", "  ops/"), ("dim", "  "), ("green", "route.md"), ("dim", "  "), ("yellow", "heat.log")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "burn --all-cores")],
            [("green", "  ok "), ("dim", "throttle disengaged"), ("red", "  0 meltdowns")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "service-bay": {
        "label": "SERVICE BAY",
        "wallpaper": "2-tread.png",
        "style": "ink",
        # Yellow signage frame over a hard lift-red shadow.
        "shadow": "#ff000a",
        "accent": "#f7e332",
        "pale": "#f7e332",
        "bg": "#0d1322",
        "darkbg": "#0a0f1b",
        "fg": "#e4e6ec",
        "dim": "#6b7592",
        "red": "#ff2e36",
        "orange": "#ff8a1f",
        "yellow": "#fff27a",
        "green": "#5fd27a",
        "blue": "#6e9cff",
        "magenta": "#ff5c8f",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set service-bay")],
            [("accent", "  ▸ "), ("fg", "quick service, no appointment needed.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls bay-03/")],
            [("blue", "  brakes/"), ("dim", "  "), ("magenta", "pads.log"), ("dim", "  "), ("orange", "rotor.chk")],
            [("blue", "  tires/"), ("dim", "  "), ("green", "align.cfg"), ("dim", "  "), ("yellow", "psi.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "inspect --points 30")],
            [("green", "  ok "), ("dim", "29 passed"), ("red", "  1 needs parts")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "updraft": {
        "label": "UPDRAFT",
        "wallpaper": "3-tailwind.png",
        "accent": "#67e8f9",
        "pale": "#a5f3fc",
        "bg": "#0c1420",
        "darkbg": "#09101a",
        "fg": "#e6f4fb",
        "dim": "#6f8aa3",
        "red": "#ff5468",
        "orange": "#ff9f68",
        "yellow": "#ffd479",
        "green": "#5eead4",
        "blue": "#7aa8ff",
        "magenta": "#c4a5ff",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set updraft")],
            [("green", "  ▸ "), ("fg", "light on your feet. cold air ahead.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls --tree wind")],
            [("blue", "  wind/"), ("dim", " ── "), ("green", "updraft.rs"), ("dim", "  "), ("yellow", "gust.rs")],
            [("blue", "       "), ("dim", " ── "), ("magenta", "dash.rs"), ("dim", "  "), ("orange", "drift.rs")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "cargo test --release")],
            [("green", "  ok "), ("dim", "36 passed in 0.4s"), ("red", "  0 failed")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "updraft-day": {
        "label": "UPDRAFT DAY",
        "wallpaper": "1-focus-lines.png",
        # The Manga template in Updraft's colours: a solid navy-ink frame with a
        # hard offset shadow.
        "style": "ink",
        "accent": "#0e8fae",
        "pale": "#0f1d2e",
        "bg": "#eef3f6",
        "darkbg": "#e3ebf0",
        "fg": "#0f1d2e",
        "dim": "#7d8c99",
        "red": "#c8203a",
        "orange": "#bf5410",
        "yellow": "#8a6400",
        "green": "#0f7d68",
        "blue": "#2453b8",
        "magenta": "#7c3aa8",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set updraft-day")],
            [("accent", "  シュッ "), ("fg", "theme applied, light on its feet.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls chapters/")],
            [("blue", "  ch01/"), ("dim", "  "), ("magenta", "updraft.svg"), ("dim", "  "), ("green", "gust.svg")],
            [("blue", "  ch02/"), ("dim", "  "), ("orange", "dash.svg"), ("dim", "  "), ("yellow", "drift.svg")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ink --all-panels")],
            [("green", "  ok "), ("dim", "24 panels inked"), ("red", "  0 smudges")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "service-bay-day": {
        "label": "SERVICE BAY DAY",
        "wallpaper": "2-tread.png",
        "style": "ink",
        # Navy signboard frame over a hard yellow shadow.
        "shadow": "#f7e332",
        "accent": "#d4000a",
        "pale": "#141b2e",
        "bg": "#f4f4f1",
        "darkbg": "#e8e8e4",
        "fg": "#141b2e",
        "dim": "#6b7180",
        "red": "#d4000a",
        "orange": "#c25400",
        "yellow": "#a68c00",
        "green": "#18823a",
        "blue": "#2450b8",
        "magenta": "#b8245e",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set service-bay-day")],
            [("accent", "  ▸ "), ("fg", "open early. walk-ins welcome.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls bay-03/")],
            [("blue", "  brakes/"), ("dim", "  "), ("magenta", "pads.log"), ("dim", "  "), ("orange", "rotor.chk")],
            [("blue", "  tires/"), ("dim", "  "), ("green", "align.cfg"), ("dim", "  "), ("yellow", "psi.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "inspect --points 30")],
            [("green", "  ok "), ("dim", "30 passed"), ("red", "  0 needs parts")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
    "notebook": {
        "label": "NOTEBOOK",
        "wallpaper": "1-ruled.png",
        "style": "ink",
        # A sheet on the desk: pencil outline, a pale paper-shade offset
        # instead of a hard ink shadow.
        "shadow": "#d9d4c0",
        "accent": "#2453b8",
        "pale": "#33363b",
        "bg": "#fbf9f1",
        "darkbg": "#f1eee2",
        "fg": "#33363b",
        "dim": "#8d929a",
        "red": "#c0392b",
        "orange": "#c25d17",
        "yellow": "#9a7400",
        "green": "#3d7a3a",
        "blue": "#3a5f9e",
        "magenta": "#a23b84",
        "rows": [
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "omarchy theme set notebook")],
            [("accent", "  ✎ "), ("fg", "new page.")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "ls notes/")],
            [("blue", "  ideas/"), ("dim", "  "), ("magenta", "doodles.svg"), ("dim", "  "), ("orange", "draft.md")],
            [("blue", "  todo/"), ("dim", "  "), ("green", "done.txt"), ("dim", "  "), ("yellow", "someday.txt")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("fg", "grep -c TODO notes/*")],
            [("green", "  ok "), ("dim", "3 crossed off"), ("red", "  2 to go")],
            [],
            [("dim", "~/"), ("accent", " ❯ "), ("pale", "█")],
        ],
    },
}

THEMES["heisei-retro-titleless"] = {**THEMES["heisei-retro"], "label": "", "no_titlebar": True}

# Mock window geometry inside the card.
WX, WY, WW, WH, RAD = 250, 150, 1300, 712, 12


def overlay_svg(t):
    def glow_rect(x, y, w, h, rad, color):
        """Border stroked several times outward to fake a bloom."""
        out = []
        for grow, sw, op in ((10, 14, 0.05), (5, 7, 0.10), (2, 3, 0.22), (0, 2, 1.0)):
            out.append(
                f'<rect x="{x - grow}" y="{y - grow}" width="{w + 2 * grow}" '
                f'height="{h + 2 * grow}" rx="{rad + grow}" fill="none" '
                f'stroke="{color}" stroke-width="{sw}" stroke-opacity="{op}"/>')
        return "".join(out)

    s = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{PW}" height="{PH}" '
         f'viewBox="0 0 {PW} {PH}">']
    s.append(f'<defs><linearGradient id="win" x1="0" y1="0" x2="0" y2="1">'
             f'<stop offset="0%" stop-color="{t["bg"]}" stop-opacity="0.97"/>'
             f'<stop offset="100%" stop-color="{t["darkbg"]}" stop-opacity="0.97"/>'
             f'</linearGradient></defs>')

    if t.get("style") == "ink":
        s.append(f'<rect x="{WX + 14}" y="{WY + 14}" width="{WW}" height="{WH}" '
                 f'fill="{t.get("shadow", t["pale"])}"/>')
        s.append(f'<rect x="{WX}" y="{WY}" width="{WW}" height="{WH}" fill="{t["bg"]}" '
                 f'stroke="{t["pale"]}" stroke-width="6"/>')
    elif t.get("style") == "dotmatrix":
        # Top-left and bottom-right cut, as hypr/shaders/window-shape draws them.
        c, x2, y2 = 50, WX + WW, WY + WH
        s.append(f'<path d="M{WX + c} {WY}H{x2}V{y2 - c}L{x2 - c} {y2}H{WX}V{WY + c}Z" '
                 f'fill="{t["bg"]}" fill-opacity="0.86" stroke="{t["edge"]}" stroke-width="2" stroke-linejoin="miter"/>')
        # The window's title as an LED dot panel, and a red recording dot.
        from dotmatrix import text as dot_text
        s.append(dot_text("OMARCHY", WX + 40, WY + 34, 6, 2.2, t["fg"], off=t["fg"], off_op=0.12))
        s.append(f'<circle cx="{WX + WW - 46}" cy="{WY + 52}" r="9" fill="{t["accent"]}"/>')
    elif t.get("style") == "heisei":
        s.append(f'<rect x="{WX + 5}" y="{WY + 7}" width="{WW}" height="{WH}" rx="3" fill="#213346"/>')
        s.append(f'<rect x="{WX}" y="{WY}" width="{WW}" height="{WH}" rx="3" fill="{t["bg"]}" stroke="#526d85"/>')
        if not t.get("no_titlebar"):
            s.append(f'<rect x="{WX}" y="{WY}" width="{WW}" height="75" rx="3" fill="#526d85"/>')
            s.append(f'<path d="M{WX} {WY + 75}h{WW}" stroke="#8295a3"/>')
            for i, symbol in enumerate(("×", "□", "−")):
                x = WX + WW - 50 - i * 39
                s.append(f'<rect x="{x}" y="{WY + 22}" width="28" height="28" rx="2" fill="#40596e" stroke="#647d91"/>')
                s.append(f'<text x="{x + 14}" y="{WY + 42}" text-anchor="middle" font-size="18" fill="{t["fg"]}">{symbol}</text>')
        s.append(f'<rect x="{WX}" y="{WY}" width="4" height="{WH}" fill="{t["accent"]}"/>')
        for x, w, label in ((34, 200, "◇  01  02  03"), (760, 280, "▣  Terminal"), (1500, 266, "NET   82%   16:42")):
            s.append(f'<rect x="{x}" y="20" width="{w}" height="38" rx="4" fill="#293e53"/>')
            s.append(f'<text x="{x + 16}" y="45" font-family="{MONO}" font-size="17" fill="{t["fg"]}">{label}</text>')
        s.append(f'<rect x="760" y="22" width="3" height="34" rx="1" fill="{t["accent"]}"/>')
    elif t.get("style") == "focus-tab":
        bezel = t.get("bezel")
        outline = bezel or t["accent"]
        weight = 0 if bezel else 1
        radius = 0 if bezel else 6
        s.append(f'<rect x="{WX}" y="{WY}" width="{WW}" height="{WH}" rx="{radius}" fill="url(#win)" stroke="{outline}" stroke-width="{weight}"/>')
        if bezel:
            for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                x = WX + (-3.5 if dx > 0 else WW + 3.5)
                y = WY + (-3.5 if dy > 0 else WH + 3.5)
                s.append(f'<path d="M{x + 24 * dx} {y}H{x}V{y + 24 * dy}" '
                         f'fill="none" stroke="{t["accent"]}" stroke-width="3"/>')
        else:
            s.append(f'<rect x="{WX + 20}" y="{WY - 2}" width="96" height="4" rx="2" fill="{t["accent"]}"/>')
        for x, w, label, color in ((30, 174, "◇  01  02  03", t["fg"]),
                                    (760, 280, "❯_  Terminal", t["fg"]),
                                    (1540, 230, "● REC     14:32", t["red"])):
            title_island = x == 760
            island_radius = 0 if bezel and title_island else 6
            s.append(f'<rect x="{x}" y="20" width="{w}" height="36" rx="{island_radius}" fill="{t["bg"]}" stroke="{t["dim"]}" stroke-width="{0 if bezel else 1}"/>')
            s.append(f'<text x="{x + 16}" y="44" font-family="{MONO}" font-size="17" fill="{color}">{label}</text>')
            if bezel and title_island:
                for dx, dy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
                    cx = x + (0 if dx > 0 else w)
                    cy = 20 if dy > 0 else 56
                    s.append(f'<path d="M{cx + 9 * dx} {cy}H{cx}V{cy + 9 * dy}" '
                             f'fill="none" stroke="{t["accent"]}" stroke-width="2"/>')
        if not bezel:
            s.append(f'<rect x="852" y="52" width="96" height="2" rx="1" fill="{t["accent"]}"/>')
    else:
        s.append(f'<rect x="{WX}" y="{WY}" width="{WW}" height="{WH}" rx="{RAD}" fill="url(#win)"/>')
        s.append(glow_rect(WX, WY, WW, WH, RAD, t["accent"]))

    if t["label"]:
        s.append(f'<text x="{WX + 34}" y="{WY + 52}" font-family="{MONO}" font-size="21" '
                 f'fill="{t["dim"]}" letter-spacing="3">{t["label"]}</text>')
    if not t.get("no_titlebar"):
        s.append(f'<path d="M{WX + 24} {WY + 74} H{WX + WW - 24}" stroke="{t["accent"]}" '
                 f'stroke-width="1" stroke-opacity="0.25"/>')

    y = WY + (58 if t.get("no_titlebar") else 128)
    for row in t["rows"]:
        x = WX + 34
        for role, text in row:
            esc = text.replace("&", "&amp;").replace("<", "&lt;")
            s.append(f'<text x="{x}" y="{y}" font-family="{MONO}" font-size="26" '
                     f'fill="{t[role]}" xml:space="preserve">{esc}</text>')
            # East Asian wide glyphs take two terminal cells.
            x += sum(2 if unicodedata.east_asian_width(c) in "WF" else 1 for c in text) * 15.6
        y += 44

    # Palette strip along the bottom of the window.
    sw_y = WY + WH - 62
    for i, role in enumerate(["red", "orange", "yellow", "green", "accent", "blue", "magenta", "fg"]):
        cx = WX + 40 + i * 52
        if t.get("style") == "ink":
            s.append(f'<circle cx="{cx}" cy="{sw_y}" r="15" fill="{t[role]}" stroke="{t["pale"]}" stroke-width="3"/>')
        else:
            s.append(f'<circle cx="{cx}" cy="{sw_y}" r="26" fill="{t[role]}" opacity="0.10"/>')
            s.append(f'<circle cx="{cx}" cy="{sw_y}" r="13" fill="{t[role]}"/>')

    s.append("</svg>")
    return "".join(s)


def build(slug, repo_root):
    t = THEMES[slug]
    theme_dir = os.path.join(repo_root, "omarchy", "themes", slug)
    wall = os.path.join(theme_dir, "backgrounds", t["wallpaper"])
    if not os.path.exists(wall):
        print(f"  SKIP {slug}: missing {t['wallpaper']} -- run the wallpaper generator first")
        return
    out = os.path.join(theme_dir, "preview.png")

    with tempfile.TemporaryDirectory() as tmp:
        svg = os.path.join(tmp, "overlay.svg")
        png = os.path.join(tmp, "overlay.png")
        base = os.path.join(tmp, "base.png")
        with open(svg, "w") as f:
            f.write(overlay_svg(t))
        subprocess.run(["rsvg-convert", "-w", str(PW), "-h", str(PH), "-o", png, svg], check=True)
        subprocess.run(["magick", wall, "-resize", f"{PW}x{PH}^",
                        "-gravity", "center", "-extent", f"{PW}x{PH}", base], check=True)
        subprocess.run(["magick", base, png, "-composite", out], check=True)
    print(f"  {slug}/preview.png  ({os.path.getsize(out) // 1024} KB)")


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    repo_root = os.path.abspath(os.path.join(here, ".."))
    which = sys.argv[1] if len(sys.argv) > 1 else "all"
    slugs = list(THEMES) if which == "all" else [which]
    print("Preview cards ->")
    for slug in slugs:
        if slug not in THEMES:
            print(f"  unknown theme: {slug}")
            continue
        build(slug, repo_root)


if __name__ == "__main__":
    main()
