# Command palette

One search box on SUPER + SPACE for apps, windows, files, commands and more
(the Omarchy menu moves to SUPER + ALT + SPACE). Results from every source are
ranked together, matched letters are highlighted, and a preview pane on the
right shows the selected row.

## What it finds

- **Apps, open windows and keybindings**, plus **every Omarchy menu action**
  (read from `omarchy-menu.jsonc` with the stock parser and `when:` guards;
  submenus open in the menu).
- **Recently opened files**, a **calculator** and **web search**.
- **Projects**: git repos under `$HOME` (hidden folders skipped) plus every
  folder in `~/Work`: terminal here / editor / file manager / copy path.
- **herdr sessions**: every workspace on each saved herdr machine (e.g. the
  NUC, read over herdr's API), plus local herdr and tmux sessions. Enter
  focuses that workspace on the server and focuses or opens a terminal
  attached with `herdr --remote`. Workspaces show their agent's status and task
  title, and the empty palette opens with an **Agents** section of workspaces
  whose agent is done or waiting (`agents` lists every one).
- **Project folders on each herdr machine** (`/srv/work/*/*` and friends on the
  NUC, over SSH): Enter opens the herdr workspace already working there, or
  creates one in that folder.
- **Reminders in plain words**: `remind 15 pickup Jack`,
  `remind me to call mom at 3pm`, `timer 25m`, `in 20m check the oven` →
  `omarchy reminder`. Set reminders show up and can be cleared.
- **Quick toggles** with their live state: Wi-Fi, Bluetooth, night light, do
  not disturb, stay awake, sound, microphone, touchpad/TrackPoint, CRT effect
  on Phosphor, translucent unfocused windows, bar auto-hide. `toggles` lists
  them all; Enter flips one and closes the palette.
- **Themes**: `themes` lists them; Enter applies one.
- **Processes**: `kill <name>` lists your processes (CPU, memory; named by what
  was invoked, with matches only in another process's arguments ranked last).
  Enter asks, then ends one with SIGTERM; Ctrl+Enter force-kills; a last row
  ends every match.
- **Conversions** as the top result (Enter copies): units (`5 km in mi`,
  `3 cups in ml`, `1 gib in mb`, `60 mph to km/h`), temperatures (`72f to c`),
  currencies (`100 usd to php`, `$20 in eur`; rates from open.er-api.com,
  cached a day in `~/.cache/jaf/palette/rates.json`) and time zones
  (`3pm new york`, `time in tokyo`; places from tzdata, big countries mapped
  to their main city).
- **Window commands** for the window you were in (named in each row):
  `move to 3`, `move silently to 9`, float/tile, fullscreen, full width, pop
  out, center, close, split, group, scratchpad, swap. They run the matching
  Omarchy keybindings (center dispatches directly).
- **Wallpapers**: `wallpaper` (or `bg`) lists the current theme's wallpapers
  with previews; Enter sets one. Global wallpaper folders
  (`providers.wallpapers.folders` in `jaf-palette.json`, `~/Walls` and
  `~/Pictures/Wallpapers`, searched 4 deep) are listed after the theme's for
  every theme. Wallhaven results (`wh`) get a "Save to `<folder>` and set it"
  action for each; aspect ratios typed anywhere in a `wh` search (`21x9`,
  `21:9`, `uw`/`ultrawide`, `wide`, `tall`, combinable) replace the default
  `ratios`.

## Prefixes

| Prefix | Narrows to |
| --- | --- |
| `@` | windows |
| `#` | keybindings |
| `/` | files: live `fd` over `$HOME`, skipping hidden and git-ignored files |
| `"` | clipboard: Omarchy's history, pasted through its scripts |
| `:` | emoji |
| `=` | calculator (plain arithmetic also works unprefixed) |
| `>` | shell command |
| `?` | web search |

## Actions

→ lists everything a row can do (← goes back). Enter runs the first action,
Ctrl+Enter the second.

- **Windows:** switch / bring to this workspace / close / copy title.
- **Files:** open / open folder / copy path / terminal here.
- **Clipboard:** paste / copy / remove from history. In `"` mode Delete removes
  the selected entry, Ctrl+Space marks entries, Ctrl+A marks everything the
  search shows, and Delete then removes the marked ones after a confirmation.
- **Emoji:** type / copy. **Calculator:** copy / paste. **Shell:** run in a
  terminal / in the background.
- **Images** anywhere in the palette get "Set as wallpaper", "Add to `<theme>`
  wallpapers" and "Add to a theme's wallpapers…" (copied into
  `~/.config/omarchy/backgrounds/<theme>/`, never overwriting), added through
  the `extraActions` hook any provider can use.

## Files and folders

- **Folder browsing:** `/` followed by a path (`/~/Downloads/`, `//etc/`) lists
  that folder, folders first, and the rest of the path filters it. Tab steps
  into the selected folder (also from `/name` search results) or completes a
  file's path, ← goes up a level, `..` heads the list. Hidden entries appear
  once the filter starts with a dot.
- **File operations** in → on files and folders: rename, move to / copy to
  (destination typed in the header, with folder suggestions and Tab
  completion), move to trash (`gio trash`, confirmed), and new folder / new
  file in the folder shown. Existing targets are never overwritten.

## Preview

The preview pane shows a theme's picture and colours, images, the start of
text files, a folder's contents, full clipboard text, or a process's command
line. It stays open in files, clipboard and process searches so the card keeps
its width; elsewhere it opens while the selected row has a preview.

Code is syntax-highlighted by `bat` (`--theme=ansi`) with its 16 colours mapped
to the current theme's `colors.toml`, for files and for clipboard entries that
look like code (language guessed). It uses foot's font family at
`previewFontSize` points (10 by default).

## History

Picks are remembered in `~/.local/state/jaf/palette/history.json`: frequent
picks rise, and the row you chose for a query comes first next time you type
it.

## Providers

The core (`Palette.qml`, `Search.js`) is the search box, ranking, history,
preview, action lists and prompts. Everything it finds comes from a provider in
`providers/<id>/`: `provider.json` + `Provider.qml`, or a `provider.json`
naming a shell command.

- Providers of your own go in `~/.config/omarchy/extensions/palette/<id>/`,
  override built-ins with the same id, and reload when the palette next opens.
- `providers` in `jaf-palette.json` turns any off or passes them settings.
- Typing `providers` lists every provider (built-in and yours, on or off):
  Enter turns one on or off (a comment-preserving edit of `jaf-palette.json`),
  → opens its code or folder, and "New command provider…" / "New QML
  provider…" create a starter in your providers folder.
- `PROVIDERS.md` is the guide; `examples/` has an SSH-hosts command provider
  and a quick-notes QML provider.

## Settings

Settings live in `omarchy/extensions/jaf-palette.json` (web search, visible
rows, local and per-machine project globs, aliases, your own commands) and
apply on save.

`"windowBorder": true` edges the card like the focused window: the live
`general:col.active_border` (colours and gradient angle) and
`general:border_size` from Hyprland, read on every open and after a theme
switch. On cut-corner themes the cut card's edge takes the same gradient.

## Keybindings and scripting

Omarchy bindings are Lua closures that `hyprctl binds` can't run, so
`hypr/palette.lua` wraps `hl.bind` before the defaults load and keeps each
described dispatcher (`jaf_palette_binds()` / `jaf_palette_run(n)` over
`hyprctl repl`/`eval`).

- `omarchy-shell shell call jaf.palette run '<query>'` runs the top result
  without opening the palette.
- `omarchy-shell shell call jaf.palette peek '<query>'` prints the top results
  without running anything.

The plugin is `keepLoaded`, so code changes need `omarchy restart shell`.
