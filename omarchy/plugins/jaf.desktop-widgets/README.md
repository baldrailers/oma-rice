# jaf.desktop-widgets

Widgets on the desktop, the way macOS does them: they sit on the wallpaper,
under every window, and show wherever the desktop is uncovered.

Every widget is a provider, like the palette's sources: a folder with a
`widget.json` and a `Widget.qml`, or just a `widget.json` running a shell
command, whose output can be plain rows or a JSON **layout** (lists, rows,
grids of text, numbers, rings, bars, images and icons, each clickable). Add your own in `~/.config/omarchy/extensions/widgets/<id>/`; they
load without a shell restart. See [PROVIDERS.md](PROVIDERS.md), and
`examples/` for a command widget (`uptime`) and a QML one (`year`).

| Widget | Shows | Data |
| --- | --- | --- |
| Clock | weekday, time, date, and the bar clock's other time zones | system clock, once a minute; the cities from the bar clock's world clock (shell.json) |
| Calendar | this month, today marked | system clock |
| Weather | place, now, today's high/low, next 4 days | Open-Meteo every 30 min, for Omarchy's weather location (`~/.local/state/omarchy/settings/weather.json`, else geo.omarchy.org) |
| System | CPU and GPU load, RAM, CPU and GPU temperature, root disk, battery (laptops), as rings, bars, numbers or five-minute graphs. Settings: style, and whether to show GPU, temperatures, disk and battery | `/proc` and `/sys` every 5 s; NVIDIA through one long-lived `nvidia-smi`, only when it's the GPU Hyprland renders on |
| Now playing | cover, title, artist, progress, prev / play-pause / next | MPRIS |
| Agents | herdr agents, waiting first (urgent colour), then done, working; click one to open it in herdr. Settings: show waiting-or-done / all but idle / every agent, most rows, how often | `herdr machine list` + each machine's workspaces and panes (and the local session), every 20 s |
| Reminders | each `omarchy reminder` with its countdown and due time; × cancels one, + sets one. Settings: most rows, due time | `omarchy reminder show --json`, every 15 s |
| Network | down / up now, a two-minute graph, the interface's totals. Settings: bytes or bits, graph, totals, interface (empty follows the default route) | `/proc/net/dev`, every 2 s |
| Tailscale | the tailnet as a list (online dot, name, OS or last seen) or as numbers. Settings: all / online only / offline only, list or numbers, most rows, this machine | `tailscale status --json`, every 30 s |
| Wallhaven (off until switched on) | the latest, hottest, top or random wallpapers as a grid of thumbnails; click one for its page. A command widget printing a layout: the example for images. Settings: which, how many, columns, sketchy too | wallhaven.cc's API, every 30 min |
| Photos (off until switched on) | a slideshow of a folder (`~/Walls` by default); click to open the picture, › for the next. Settings: folder, interval, fill or whole, shuffle, file name | the folder, two levels deep |

## Settings app

**Widgets** in the launcher (`jaf-widgets`, also **Settings…** in the
edit toolbar, and the ⚙ badge on a widget that has settings) is a small
Rust/libadwaita app in its own repo,
jaf-widgets (a companion app, not published yet), themed
by the theme's gtk.css and following theme switches live. Its tabs:

- **General**: show on desktop, hide on battery, frame style, arrange, reset
  the layout, your widgets folder;
- **Widgets**: every widget in a sidebar; pick one for its switch and its
  settings (the clock: other time zones, 12/24-hour, weekday, date), and for
  your own, open or remove its folder;
- **Layouts**: save the current layout, and load, rename or delete saved ones;
- **Create**: a new command (rows), layout (JSON) or QML widget in your folder,
  on the desktop at once.

It writes the same state file the plugin watches, so changes show as you make
them.

## On and off, and battery

SUPER + ALT + SHIFT + W (`omarchy-shell jaf.widgets toggleShown`) hides or shows
all the widgets. By default they also hide while the machine runs on battery and
come back when it's plugged in (UPower). Hidden means gone: the surfaces close
and every widget's data source stops, so nothing samples or fetches on battery.
Both switches are in the edit toolbar's second row (**Show on desktop**, **Hide
on battery**), which also says why they're hidden; edit mode always shows them.

## Arranging

Widgets you drag stay where you put them. Every other one is placed by
auto-arrange, which works from the screen's size: columns fill from a starting
corner (top right unless set otherwise in the Widgets app, or
`omarchy-shell jaf.widgets arrange <top-right|top-left|bottom-right|bottom-left>`),
each widget going into the first column with a free slot anywhere in it, so
smaller ones fill the gaps further down, and a new column starting only when
none has room. It fits around the widgets you've placed and never overlaps
them. **Auto-arrange** in the edit toolbar (that screen) or in the app (every
screen), or `omarchy-shell jaf.widgets autoArrange`, clears the dragged spots
and packs everything.

## Saved layouts

Save the desktop as it is under a name and switch back to it later: which
widgets are on, where each sits on every screen, the frame and where
auto-arrange starts (widget settings stay as they are). The edit toolbar's
third row has a chip per saved layout (click to switch), **+ Save this layout**
(or **Update “name”** once one is in use) and **+ Save as new**; the Widgets
app's **Layouts** tab saves, loads, renames and deletes them. Over IPC:
`saveLayout <name>`, `loadLayout <name>`, `deleteLayout <name>`, `layouts`.
They live in the state file under `"layouts"`, with `"currentLayout"` naming
the one in use.

## Frames

The edit toolbar's **Frame** picks how every widget is drawn:

- **Theme** (default): like the theme's windows: Hyprland's corner rounding,
  the active-border colours and width, and the theme's shadow (the hard offset
  one on most themes). Read from Hyprland, so it follows a theme switch.
- **Card**: the softer popup look, with a hairline border.
- **None**: no background, border or shadow, just the content on the wallpaper.

Also `omarchy-shell jaf.widgets frame <theme|card|none>`.

## Managing them

SUPER + ALT + W (`omarchy-shell jaf.widgets edit`) brings every widget forward
over a scrim on each screen:

- drag a widget to move it (snaps to an 8 px grid);
- the toolbar chips switch widgets on and off on that screen (the − badge on a
  widget too); a ◌ chip is on elsewhere but not here;
- **Auto-arrange** forgets where you dragged that screen's widgets and packs
  them to fit it (see Arranging);
- **Your widgets…** opens `~/.config/omarchy/extensions/widgets`;
- **Done** or Esc leaves.

Opening edit mode rescans the provider folders, so a widget you just added or
changed shows up there.

Also over IPC (`omarchy-shell jaf.widgets <call>`): `toggle <id>`, `done`,
`rescan`, `list` (every widget, on or off, and its folder), `screens` (the key
each monitor's layout is saved under, and the widgets it shows), `showOn`,
`hideOn` and `toggleOn <id> <screen>` (screen by connector or key), `show`, `hide`, `toggleShown`,
`toggleHideOnBattery`, `frame <theme|card|none>` and `status`.

## State

`~/.local/state/jaf/desktop-widgets.json`, per machine (not in the repo):

```json
{
  "enabled": { "media": false },
  "hidden": { "DELL P2418D": ["weather"] },
  "positions": { "DELL P2418D": { "clock": { "x": 400, "y": 200 } } },
  "settings": { "uptime": {} },
  "shown": true,
  "hideOnBattery": true,
  "frame": "theme"
}
```

Widgets are on unless set to `false` (or their widget.json says `"default": false`). Positions are per monitor, keyed by its
model and serial, so a monitor keeps its layout on any port; a widget with no
saved spot joins the default layout: columns from the right edge, a new one to
the left whenever a column would run off the bottom. The file is watched, so hand
edits apply live.

An enabled widget shows on every screen except those listing it under
`hidden` (same screen keys). Hiding one on its last screen switches it off;
switching on, on one screen, a widget that's off everywhere brings it up on
that screen alone. Saved layouts keep `hidden` too.

A widget that's switched off stops its data source as well (no weather fetches,
no sampling). Providers reload on rescan; the plugin itself (`Service.qml`,
`WidgetHost.qml`, `kit/`) is a keepLoaded service, so changes there need
`omarchy restart shell`.
