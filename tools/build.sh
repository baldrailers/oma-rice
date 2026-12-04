#!/usr/bin/env bash
# Regenerate every theme wallpaper and preview card in place.
#
# Requires: python3, rsvg-convert (librsvg), magick (ImageMagick).
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

for bin in python3 rsvg-convert magick; do
  command -v "$bin" >/dev/null || { echo "missing dependency: $bin" >&2; exit 1; }
done

python3 gen_lightgrid.py
python3 gen_lightgrid.py lightgrid-red
python3 gen_hexmesh.py
python3 gen_manga.py
python3 gen_cyberpunk.py
python3 gen_ember.py
python3 gen_notebook.py
python3 gen_phosphor.py
python3 gen_service_bay.py
python3 gen_updraft.py
python3 gen_fieldkit.py
python3 gen_heisei_retro.py
python3 gen_dotmatrix.py
rsvg-convert teal-stage.svg | magick png:- -quality 88 ../omarchy/themes/teal-stage/backgrounds/1-stage.webp
python3 gen_palette_wallpapers.py   # needs chromium
python3 gen_unlock.py
python3 gen_shell_overrides.py
python3 gen_fastfetch.py
python3 gen_preview.py all
echo "Done."
