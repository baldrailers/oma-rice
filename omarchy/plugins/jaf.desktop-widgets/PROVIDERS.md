# Writing desktop widgets

This is the playground: everything on the desktop is a widget you can copy,
change or write from scratch, and the built-ins are written exactly the way
yours would be. There are three ways to make one, from no code to all of it:

1. **A command with plain lines.** A `widget.json` and a shell command; each
   `label<TAB>value` line it prints becomes a row. (Below: Command widgets.)
2. **A command that prints a layout.** The same, but the command prints JSON:
   a list, row, grid or stack of text, big numbers, rings, bars, **images**,
   icons and dividers, each optionally opening a link. No QML, still. The
   built-in **Wallhaven** widget is one, ten lines of shell. (Layouts.)
3. **QML.** A `Widget.qml` (and a `Source.qml` for its data) with the whole of
   Qt Quick and the kit: Card, Label, Ring, Bar, Graph and Picture. The other built-ins,
   and **Photos**, a folder slideshow. (QML widgets.)

Every kind can have settings, edited in the **Widgets** app. Every widget is a
**provider**, the way the palette's sources are: the built-ins (clock,
calendar, weather, system, now playing, agents, reminders, network, Tailscale,
Wallhaven, photos) are folders in `providers/` next to this file. Yours go in:

```
~/.config/omarchy/extensions/widgets/<id>/
  widget.json
  Widget.qml       (not needed for a command widget)
  Source.qml       (optional: the widget's data, made once)
  i18n/en.json     (optional: its strings)
```

Open SUPER + ALT + W and they show up in the toolbar: opening edit mode rescans
the folders, and so does `omarchy-shell jaf.widgets rescan`. Edits reload the
same way, with no shell restart. **Your widgets…** in the toolbar opens the
folder. A widget of yours with a built-in's `id` replaces the built-in.

`examples/` has two to copy: `uptime` (a command widget) and `year` (a QML
widget); `providers/wallhaven` is the layout example and `providers/photos` the
QML one with images. The **Create** tab of the Widgets app starts any of the
three kinds for you.

```bash
cp -r ~/.config/omarchy/plugins/jaf.desktop-widgets/examples/year ~/.config/omarchy/extensions/widgets/
```

## widget.json

```json
{ "id": "year", "name": "Year", "size": [300, 124], "order": 70 }
```

| Field | Meaning |
| --- | --- |
| `id` | Unique name (letters, digits, `.`, `_`, `-`). Required. |
| `name` | Its label in the edit toolbar. |
| `description` | What it shows (for you; not displayed). |
| `size` | `[width, height]` in pixels at the shell's normal text size; scaled with it. Default `[300, 140]`. |
| `order` | Place in the toolbar and in the default column (lower first). Built-ins use 10–50. |
| `default` | `false` keeps it off until switched on in edit mode. |
| `entry` | QML file to load (default `Widget.qml`). |
| `source` | QML file for its data (e.g. `"Source.qml"`), made once while the widget is on. |
| `command` | Makes it a command widget (below); no QML needed. |
| `settings` | Its options, shown in the Widgets app (below). |

## Settings

List a widget's options under `settings` and they show up in the **Widgets** app
Widgets** app (`jaf-widgets`, the Widgets tab), each with the right control.
The widget and its source get them as `settings`, defaults filled in, and see
changes live.

```json
"settings": [
  { "key": "showZones", "type": "bool", "label": "Other time zones", "description": "From the bar clock", "default": true },
  { "key": "hourFormat", "type": "choice", "label": "Hours", "default": "locale",
    "options": [ { "value": "locale", "label": "As the system" }, { "value": "24", "label": "24-hour" } ] },
  { "key": "count", "type": "number", "label": "Rows", "min": 1, "max": 12, "step": 1, "default": 5 },
  { "key": "title", "type": "text", "label": "Title", "default": "" }
]
```

| Type | Control | Value |
| --- | --- | --- |
| `bool` | switch | `true` / `false` |
| `choice` | drop-down of `options` (`{ value, label }` or plain strings) | the option's value |
| `number` | spin button, `min` / `max` / `step` | a number |
| `text` | text entry (saved on Enter or ✓) | a string |

Saved values live in the state file under `"settings": { "<id>": { ... } }`,
so a hand edit works too.

## Command widgets

Set `command` to a shell command. It runs with `sh` in the widget's folder every
`interval` seconds (default 60, at least 5), and each line it prints becomes a
row: `label<TAB>value` shows the label on the left and the value on the right;
a line without a tab is shown whole. The first 12 lines are kept.

```json
{
  "id": "uptime", "name": "Uptime", "title": "This machine", "size": [300, 132], "interval": 60,
  "command": "printf 'Up\\t%s\\n' \"$(uptime -p)\"; printf 'Load\\t%s\\n' \"$(cut -d' ' -f1-3 /proc/loadavg)\""
}
```

`title` is the heading (default `name`). A command can also be a script in the
folder: `"command": "./status.sh"`. The widget grows to fit what it prints.

A command widget's **settings** (see Settings) reach the command as
environment variables: `W_` and the key upper-cased, anything not a letter or
digit as `_`. `"key": "sorting"` is `$W_SORTING`; booleans are `true` /
`false`. Changing a setting in the Widgets app runs the command again at once.

## Layouts

A command widget whose output starts with `{` is read as a **layout**: JSON
saying what to show and how to arrange it. (Plain lines are a `list` of `kv`
items, so both kinds draw the same way.)

```json
{
  "title": "Homelab",
  "layout": "grid",
  "columns": 2,
  "gap": 8,
  "items": [
    { "type": "stat", "value": "42", "label": "pods running", "tone": "accent" },
    { "type": "ring", "value": 63, "label": "Disk" },
    { "type": "image", "src": "https://example.org/graph.png", "ratio": 2, "open": "https://grafana.example.org" },
    { "type": "text", "value": "All healthy", "tone": "dim" }
  ]
}
```

| Field | Meaning |
| --- | --- |
| `title` | Heading. Defaults to widget.json's `title` or `name`; `""` hides it. |
| `layout` | `list` (one per line, the default), `row` (side by side, equal widths), `grid` (`columns` per row), `stack` (the first item large, the rest under it). |
| `columns` | For `grid`: 1–8 (default 2). |
| `gap` | Space between items, px (default 8). |
| `items` | Up to 40 items, below. A bare string is a `text` item. |

**Items.** Every item has a `type`; any of them can add `open`, an `https://`
URL or a file path (`~/…` or `/…`), to open on click (with `xdg-open`).
`tone` is `accent`, `urgent`, `dim` or left out for the text colour.

| `type` | Fields |
| --- | --- |
| `text` | `value`; `size` (px, default 14), `bold`, `tone`, `align` (`left` / `center` / `right`), `wrap` (up to 4 lines) |
| `stat` | a big number: `value`, `label` under it, `size` (default 28), `tone` |
| `ring` | a gauge: `value` 0–100, `label` under it, `centre` (default the value with %), `warnAt` (urgent colour from there, default 85), `size` (diameter, default 52) |
| `bar` | a progress bar: `value` 0–100, `label` on the left, `text` on the right (default the value with %), `tone` (default accent), `warnAt` (urgent colour from there; default never) |
| `graph` | a line graph: `values` (numbers, oldest first, up to 240), `label` on the left, `text` on the right (default the newest value), `min` (default 0), `max` (default the highest value shown; set `100` for percentages), `warnAt` (line turns urgent when the newest value reaches it), `points` (how many fit across; default all of them), `height` (px, default 32), `tone` (default accent), `fill` (`false` drops the shaded area) |
| `image` | `src` (an `https://` URL or a file path), `ratio` (width ÷ height, default 1.5) or `height` (px), `fit` (`cover` crops to fill, the default; `contain` shows it whole), `radius` (default 8), `caption` |
| `icon` | a Nerd Font glyph: `glyph` as the character or its code (`"f0493"`, `"U+F0493"`), `size` (default 22), `tone` (default accent), `align` |
| `divider` | a hairline |
| `kv` | a row: `label` left, `value` right (what plain lines become); `tone` |

A command runs fresh each time, so a `graph`'s history is the command's to
keep: append the new reading to a file and print the last few. For example,
the last 30 load averages, one per run:

```sh
f=${XDG_RUNTIME_DIR:-/tmp}/my-widget-load
cut -d' ' -f1 /proc/loadavg >> "$f"
tail -n 30 "$f" > "$f.new" && mv "$f.new" "$f"
jq -nc --rawfile h "$f" '{ items: [ { type: "graph", label: "Load", values: ($h | split("\n") | map(select(. != "") | tonumber)) } ] }'
```

Images load asynchronously and are cached; only `https://` URLs and local
paths are loaded (no `http://`, `data:` or the like). In a `stack`, the first
item is drawn larger (a hero stat, image or text).

**The Wallhaven widget, whole** (`providers/wallhaven`). widget.json:

```json
{
  "id": "wallhaven", "name": "Wallhaven", "size": [300, 260], "interval": 1800,
  "command": "./wallhaven.sh",
  "settings": [
    { "key": "sorting", "type": "choice", "label": "Show", "default": "hot",
      "options": [ { "value": "hot", "label": "Hottest" }, { "value": "latest", "label": "Latest" } ] },
    { "key": "count", "type": "number", "label": "How many", "min": 1, "max": 24, "default": 6 }
  ]
}
```

and `wallhaven.sh`, which turns the API's answer into a grid of thumbnails,
each opening its page:

```sh
case ${W_SORTING:-hot} in latest) q="sorting=date_added";; *) q="sorting=hot";; esac
curl -fsS --max-time 12 "https://wallhaven.cc/api/v1/search?$q&purity=100" |
jq -c --argjson n "${W_COUNT:-6}" '{ title: "Wallhaven", layout: "grid", columns: 3,
  items: [ .data[:$n][] | { type: "image", src: .thumbs.small, open: .url, ratio: 1.5 } ] }'
```

A few more shapes to start from:

```sh
# A big number and a bar
printf '{"layout":"stack","items":[{"type":"stat","value":"%s","label":"open PRs"},{"type":"bar","value":%s,"label":"CI"}]}' "$prs" "$pct"

# Three rings in a row
printf '{"layout":"row","items":[{"type":"ring","value":%s,"label":"CPU"},{"type":"ring","value":%s,"label":"GPU"},{"type":"ring","value":%s,"label":"Fan"}]}' "$c" "$g" "$f"

# A picture of the day, captioned, opening the source
printf '{"title":"","layout":"list","items":[{"type":"image","src":"%s","ratio":1.6,"caption":"%s","open":"%s"}]}' "$img" "$title" "$link"
```

Use `jq` (as above) rather than `printf` whenever a value comes from outside,
so quotes and backslashes in it can't break the JSON.

## QML widgets

`Widget.qml` is the widget itself, usually a `Card`. The host sets four
properties on it:

```qml
import QtQuick
import qs.Commons
import "../../kit"     // Card, Label, Ring, Bar, Graph, Picture

Card {
  id: w
  property var host           // the API below
  property var source         // its Source.qml instance, or null
  property var manifest       // widget.json
  property var settings: ({}) // its options (see Settings), defaults filled in, live
  s: host ? host.s : 1

  Label { s: w.s; px: 30; strong: true; text: w.now.getHours() }
  readonly property date now: host ? host.now : new Date()
}
```

Size everything in pixels times `s` (the shell's text scale), so a widget grows
with the rest of the shell. A widget whose height depends on its content (the
clock with its time zones) sets `preferredHeight`, and the host sizes it to that
instead of widget.json's `size`. Colours and fonts come from `qs.Commons` (`Color`,
`Style`), so it follows the theme.

### host

| Member | What it is |
| --- | --- |
| `s` | Scale factor: the shell's text size over the default. |
| `now` | A `date` that ticks once a minute. |
| `editing` | `true` while edit mode is open (the copy there is a preview; e.g. the media buttons ignore clicks). |
| `settingsFor(id)` | A widget's settings, defaults included. |

### kit

`kit/` is copied next to every provider, so `import "../../kit"` works for
built-ins and yours alike.

- **Card**: the frame, drawn in the style picked in the toolbar (`theme`,
  `card` or `none`; the host sets `frame` and `decor` on a widget whose root is
  a Card). Children go inside the padding; lay out in `contentWidth` /
  `contentHeight`, which leave room for the theme's shadow. Set `s`.
- **Label**: plain-text `Text` in the shell font: `s`, `px` (size before
  scaling), `strong`, `dim`. Always plain text, so outside strings are never
  read as markup.
- **Ring**: a gauge: `value` (0–100), `centre` and `caption` text, `warnAt`
  (turns the theme's urgent colour from there; default 85), `d` (diameter).
- **Bar**: a horizontal meter: `value` (0–100), `warnAt` (urgent from there;
  default never), `tone` (default accent), `s`. Its height is the thickness
  (default 6 px times `s`); give it a width.
- **Graph**: a line graph of recent values: `values` (oldest first; the newest
  sits at the right edge), `points` (how many fit across, default 60; older
  ones scroll off), `min` (default 0), `max` (a number, or leave it unset to
  scale to the highest value shown), `warnAt` (the line turns urgent when the
  newest value reaches it), `tone`, `fill` (shaded area under the line,
  default on), `s`. Keep the history in the widget's `Source.qml` so it
  survives the widget being redrawn.
- **Picture**: an image: `src` (an `https://` URL, or a file path, `~/` allowed),
  `fit` (`cover` or `contain`), `radius`, `s`; `ready` once it has loaded. A
  placeholder shows while it loads or if it can't. Size it like any Item.

```qml
Picture { width: parent.width; height: width / 1.5; s: w.s; src: "~/Walls/sunset.jpg"; radius: 8 * w.s }
```

```qml
Bar   { width: parent.width; s: w.s; value: 72; warnAt: 90 }
Graph { width: parent.width; height: 28 * w.s; s: w.s; values: w.source.history; max: 100 }
```

### Source.qml

For anything that fetches or samples, keep it in a `Source.qml` (named by
`"source"` in widget.json): the host makes one while the widget is on and
destroys it when it's switched off, so a widget shown on two screens still
fetches once, and an off widget costs nothing. It gets `host`, `manifest`,
`settings` and `dir` (its folder); the widget sees it as `source`.

```qml
import QtQuick
import Quickshell.Io

Item {
  property var host
  property var manifest
  property var settings: ({})
  property string dir: ""

  property string value: ""
  Process {
    running: true
    command: ["sh", "-c", "while :; do date +%S; sleep 1; done"]
    stdout: SplitParser { onRead: function (line) { value = line } }
  }
}
```

### Strings

Put a widget's text in `i18n/en.json` (and other languages beside it) and read
it with `Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }`
and `strings.t("key")`, as the built-ins do.

## Styles: rings, bars, numbers, graphs

A widget that shows a few readings (load, temperature, fill levels) can let
people choose how they're drawn, the way the built-in System widget does. Use
the same setting so every widget offers it the same way in the Widgets app:

```json
"settings": [
  { "key": "style", "type": "choice", "label": "Style", "default": "rings",
    "options": [
      { "value": "rings", "label": "Rings" },
      { "value": "bars", "label": "Bars" },
      { "value": "numbers", "label": "Numbers" },
      { "value": "graphs", "label": "Graphs" }
    ] }
]
```

| Style | QML (kit) | Layout items |
| --- | --- | --- |
| `rings` | a `Ring` per reading, side by side | `ring` items in a `row` |
| `bars` | a `Label`, a `Bar` and the value per line | `bar` items in a `list` |
| `numbers` | a big `Label` with a small dim one under it | `stat` items in a `grid` or `row` |
| `graphs` | a `Graph` per reading, history kept in `Source.qml` | `graph` items in a `grid` |

Offer only the styles that make sense (a graph needs history; numbers suit
values that aren't percentages) and fall back to your default for any value
you don't know, since a hand edit can put anything in the state file. Rings
fit widget.json's height; for the others set `preferredHeight` so the card
grows to fit (see the System widget, `providers/system`, for all four in QML).

A layout script reads the choice as `$W_STYLE`:

```sh
cpu=$(top -bn1 | awk '/^%Cpu/ { print int(100 - $8) }')
mem=$(awk '/MemTotal/ { t = $2 } /MemAvailable/ { a = $2 } END { printf "%d", 100 * (t - a) / t }' /proc/meminfo)
jq -nc --arg style "${W_STYLE:-rings}" --argjson cpu "$cpu" --argjson mem "$mem" '
  [ { label: "CPU", value: $cpu }, { label: "RAM", value: $mem } ] as $r |
  if $style == "bars" then { layout: "list", items: [ $r[] | { type: "bar", label, value, warnAt: 85 } ] }
  elif $style == "numbers" then { layout: "row", items: [ $r[] | { type: "stat", value: "\(.value)%", label } ] }
  else { layout: "row", items: [ $r[] | { type: "ring", label, value } ] } end'
```

## Safety

Widgets run inside the shell, unsandboxed. Show outside text (track titles,
command output, anything fetched) through `Label`, which is plain text; cap the
size of anything downloaded and validate it before use; never paste fetched
values into a shell command. Layouts are drawn as plain text too, images only
from `https://` or local paths, and `open` only opens links and files; a
command widget's own command is the only thing it runs.
