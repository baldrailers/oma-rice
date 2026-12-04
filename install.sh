#!/usr/bin/env bash
# Install oma-rice into your Omarchy setup.
#
#   ./install.sh              everything below
#   ./install.sh --themes     themes only (~/.config/omarchy/themes)
#   ./install.sh --plugins    shell plugins, hooks and palette/notification settings
#   ./install.sh --hypr       the Hyprland look files (~/.config/hypr)
#   ./install.sh --scripts    bin/ scripts (~/.local/bin) and user systemd units
#   ./install.sh --terminals  Alacritty, foot, Ghostty, fontconfig, fastfetch, starship
#   ./install.sh --no-fonts   skip the Google Fonts download
#   ./install.sh --keep-shell don't replace ~/.config/omarchy/shell.json (the bar layout)
#
# Several part flags combine. Whatever is replaced is backed up first: files
# next to themselves as <file>.bak.<time>, plugin and theme folders under
# ~/.local/state/oma-rice/backups/ (the shell would load a backup left in
# its plugins folder). Nothing outside your home directory is touched.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
BACKUP_DIR="$STATE/oma-rice/backups"
FONTDIR="$HOME/.local/share/fonts"
STAMP=$(date +%s)

DO_THEMES=0 DO_PLUGINS=0 DO_HYPR=0 DO_SCRIPTS=0 DO_TERMINALS=0
DO_FONTS=1 KEEP_SHELL=0 ANY=0
for arg in "$@"; do
  case $arg in
    --themes) DO_THEMES=1 ANY=1 ;;
    --plugins) DO_PLUGINS=1 ANY=1 ;;
    --hypr) DO_HYPR=1 ANY=1 ;;
    --scripts) DO_SCRIPTS=1 ANY=1 ;;
    --terminals) DO_TERMINALS=1 ANY=1 ;;
    --no-fonts) DO_FONTS=0 ;;
    --keep-shell) KEEP_SHELL=1 ;;
    -h | --help) sed -n '2,17p' "$0" | sed 's/^# \?//'; exit 0 ;;
    *) echo "unknown option: $arg (see --help)" >&2; exit 2 ;;
  esac
done
if ((ANY == 0)); then
  DO_THEMES=1 DO_PLUGINS=1 DO_HYPR=1 DO_SCRIPTS=1 DO_TERMINALS=1
fi

info() { printf '  %s\n' "$*"; }

if ! command -v omarchy >/dev/null 2>&1 && [[ ! -d /usr/share/omarchy ]]; then
  echo "This is a rice for Omarchy (https://omarchy.org/); Omarchy doesn't seem to be installed." >&2
  exit 1
fi
# Built against Omarchy 4.6: older releases lack some of the built-in bar
# widgets the layout uses (they just don't appear), and the window-shape
# shaders are patched for 4.6's Hyprland 0.57.2 (other versions keep the stock
# shaders: four cut corners, solid borders), so say so up front.
omarchy_version=$(omarchy version 2>/dev/null | grep -oE '^[0-9]+(\.[0-9]+)*' | head -1)
if [[ -n $omarchy_version ]] && [[ $(printf '%s\n' "$omarchy_version" 4.6 | sort -V | head -1) != 4.6 ]]; then
  echo "Note: Omarchy $omarchy_version is older than 4.6, which oma-rice is built on; some built-in bar"
  echo "      widgets and the window shapes may be missing until you update (omarchy update)."
fi

# place <src> <dest>: copy, backing up whatever is there unless it's identical.
place() {
  local src="$1" dest="$2"
  mkdir -p "$(dirname "$dest")"
  if [[ -e $dest || -L $dest ]]; then
    if [[ -f $src && -f $dest ]] && cmp -s "$src" "$dest"; then
      info "ok       ${dest#$HOME/}  (unchanged)"
      return
    fi
    local bak="$dest.bak.$STAMP" kind
    # Hooks run every file in their folder except *.sample.
    [[ $dest == "$CONFIG/omarchy/hooks/"* ]] && bak="$bak.sample"
    for kind in plugins themes; do
      if [[ $dest == "$CONFIG/omarchy/$kind/"* ]]; then
        bak="$BACKUP_DIR/$kind/$(basename "$dest").bak.$STAMP"
        mkdir -p "$(dirname "$bak")"
      fi
    done
    if [[ -f $src && -f $dest && ! -L $dest ]]; then
      cp -p "$dest" "$bak"
      cp "$src" "$dest.new.$$" && mv -f "$dest.new.$$" "$dest"
      info "replaced ${dest#$HOME/}  (backup: ${bak#$HOME/})"
      return
    fi
    mv "$dest" "$bak"
    info "moved    ${dest#$HOME/} aside  (${bak#$HOME/})"
  fi
  cp -r "$src" "$dest"
  info "copied   ${dest#$HOME/}"
}

# place_once <src> <dest>: only when there's nothing there yet.
place_once() {
  if [[ -e $2 ]]; then info "kept     ${2#$HOME/}  (yours)"; else place "$1" "$2"; fi
}

if ((DO_THEMES)); then
  echo "==> Themes"
  for t in "$REPO"/omarchy/themes/*/; do
    place "${t%/}" "$CONFIG/omarchy/themes/$(basename "$t")"
  done
fi

if ((DO_PLUGINS)); then
  echo "==> Shell plugins"
  for p in "$REPO"/omarchy/plugins/*/; do
    place "${p%/}" "$CONFIG/omarchy/plugins/$(basename "$p")"
  done
  echo "==> Hooks"
  for h in "$REPO"/omarchy/hooks/*/*; do
    [[ -f $h ]] || continue
    dir=$(basename "$(dirname "$h")")
    place "$h" "$CONFIG/omarchy/hooks/$dir/$(basename "$h")"
    chmod +x "$CONFIG/omarchy/hooks/$dir/$(basename "$h")" 2>/dev/null || true
  done
  echo "==> Shell settings"
  # The palette's and notifications' settings are yours to keep once made.
  for f in "$REPO"/omarchy/extensions/*; do
    place_once "$f" "$CONFIG/omarchy/extensions/$(basename "$f")"
  done
  place_once "$REPO/omarchy/rice.json" "$CONFIG/omarchy/rice.json"
  if ((KEEP_SHELL)); then
    info "kept     .config/omarchy/shell.json  (--keep-shell)"
  else
    place "$REPO/omarchy/shell.json" "$CONFIG/omarchy/shell.json"
  fi
  place "$REPO/omarchy/shell.toml" "$CONFIG/omarchy/shell.toml"
fi

if ((DO_HYPR)); then
  echo "==> Hyprland"
  for f in "$REPO"/hypr/*.lua; do
    case $(basename "$f") in
      monitors.lua | hyprland-gui.lua) place_once "$f" "$CONFIG/hypr/$(basename "$f")" ;;
      *) place "$f" "$CONFIG/hypr/$(basename "$f")" ;;
    esac
  done
  [[ -d $REPO/hypr/shaders ]] && place "$REPO/hypr/shaders" "$CONFIG/hypr/shaders"
fi

if ((DO_SCRIPTS)); then
  echo "==> Scripts"
  for f in "$REPO"/bin/*; do
    place "$f" "$HOME/.local/bin/$(basename "$f")"
    chmod +x "$HOME/.local/bin/$(basename "$f")"
  done
  if [[ -d $REPO/systemd/user ]]; then
    for f in "$REPO"/systemd/user/*; do
      place "$f" "$CONFIG/systemd/user/$(basename "$f")"
    done
    systemctl --user daemon-reload 2>/dev/null || true
    info "systemd units copied, not enabled (see the README)"
  fi
fi

if ((DO_TERMINALS)); then
  echo "==> Terminals and prompt"
  for f in alacritty/alacritty.toml foot/foot.ini ghostty/config fontconfig/fonts.conf fastfetch/config.jsonc; do
    [[ -f $REPO/$f ]] && place "$REPO/$f" "$CONFIG/$f"
  done
  [[ -f $REPO/starship.toml ]] && place "$REPO/starship.toml" "$CONFIG/starship.toml"
  [[ -f $REPO/xdg-terminals.list ]] && place "$REPO/xdg-terminals.list" "$CONFIG/xdg-terminals.list"
  # foot.ini includes a per-monitor size file that must exist.
  mkdir -p "$STATE/jaf/monitor" && touch "$STATE/jaf/monitor/foot.ini"
fi

if ((DO_FONTS)); then
  echo "==> UI fonts (Google Fonts, OFL)"
  # The Omarchy shell and GTK apps use these; the terminal keeps its own
  # monospace font, set separately via `omarchy font set`.
  gf="https://github.com/google/fonts/raw/main/ofl"
  fetch() { # fetch <dir> <url> <outfile>
    mkdir -p "$FONTDIR/$1"
    if [[ -s "$FONTDIR/$1/$3" ]]; then info "have     $1/$3"; return; fi
    if curl -sfL --max-time 60 -o "$FONTDIR/$1/$3" "$2"; then
      info "fetched  $1/$3"
    else
      info "SKIPPED  $1/$3 (download failed)"
      rm -f "$FONTDIR/$1/$3"
    fi
  }
  for w in Light Regular Medium SemiBold Bold LightItalic Italic MediumItalic SemiBoldItalic BoldItalic; do
    fetch ChakraPetch "$gf/chakrapetch/ChakraPetch-$w.ttf" "ChakraPetch-$w.ttf"
  done
  fetch Orbitron "$gf/orbitron/Orbitron%5Bwght%5D.ttf" "Orbitron[wght].ttf"
  # Cyberpunk theme's shell + GTK font.
  fetch Oxanium "$gf/oxanium/Oxanium%5Bwght%5D.ttf" "Oxanium[wght].ttf"
  # Manga theme's shell + GTK font.
  for w in Light Regular Bold LightItalic Italic BoldItalic; do
    fetch ComicNeue "$gf/comicneue/ComicNeue-$w.ttf" "ComicNeue-$w.ttf"
  done
  # Phosphor theme's shell + GTK font (DEC VT320 terminal lettering).
  fetch VT323 "$gf/vt323/VT323-Regular.ttf" "VT323-Regular.ttf"
  # Service Bay theme's shell + GTK font (heavy italic signage lettering).
  fetch Saira "$gf/saira/Saira%5Bwdth,wght%5D.ttf" "Saira[wdth,wght].ttf"
  fetch Saira "$gf/saira/Saira-Italic%5Bwdth,wght%5D.ttf" "Saira-Italic[wdth,wght].ttf"
  # Updraft theme's shell + GTK font (sleek, sporty lettering).
  for w in Medium SemiBold Bold; do
    fetch Rajdhani "$gf/rajdhani/Rajdhani-$w.ttf" "Rajdhani-$w.ttf"
  done
  # Dotmatrix theme's shell + GTK font (clean grotesk with a technical edge).
  fetch SpaceGrotesk "$gf/spacegrotesk/SpaceGrotesk%5Bwght%5D.ttf" "SpaceGrotesk[wght].ttf"
  # Notebook theme's shell + GTK font.
  fetch PatrickHand "$gf/patrickhand/PatrickHand-Regular.ttf" "PatrickHand-Regular.ttf"
  for w in Regular Medium SemiBold Bold ExtraBold Black; do
    fetch Orbitron "$gf/orbitron/static/Orbitron-$w.ttf" "Orbitron-$w.ttf"
  done
  fc-cache -f "$FONTDIR" >/dev/null 2>&1 || true
  info "fontconfig cache rebuilt"
fi

if ((DO_PLUGINS || DO_HYPR)); then
  echo "==> Reload"
  hyprctl reload >/dev/null 2>&1 && info "Hyprland reloaded" || info "Hyprland not running here; it picks this up next session"
  omarchy restart shell >/dev/null 2>&1 && info "shell restarted" || true
fi

echo
echo "Done. Pick a theme with: omarchy theme set <name>   (ls ~/.config/omarchy/themes)"

# The settings window (SUPER + ALT + R, "Rice settings" in the palette) is
# its own repo and needs Rust to build.
if ! command -v jaf-rice >/dev/null 2>&1; then
  echo
  echo "Rice settings (SUPER + ALT + R) is a separate app: https://github.com/baldrailers/jaf-rice"
  echo "  git clone https://github.com/baldrailers/jaf-rice && cd jaf-rice && ./install.sh"
fi

# Plugins Omarchy won't load because shell.json doesn't name them: installed
# but off. The README's "Optional plugins" table says how to turn each on.
if ((DO_PLUGINS)) && [[ -f $CONFIG/omarchy/shell.json ]]; then
  off=()
  for dir in "$REPO"/omarchy/plugins/*/; do
    id=$(basename "$dir")
    grep -q "\"$id\"" "$CONFIG/omarchy/shell.json" || off+=("$id")
  done
  if ((${#off[@]})); then
    echo
    echo "Installed but off (not named in shell.json): ${off[*]}"
    echo "  Turn them on as the README's \"Optional plugins\" table shows, then: omarchy restart shell"
  fi
fi
