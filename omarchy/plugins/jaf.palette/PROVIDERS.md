# Writing palette providers

Everything the palette finds comes from a **provider**: apps, windows, files,
the calculator and the rest are all providers, in `providers/` next to this
file. Yours go in:

```
~/.config/omarchy/extensions/palette/<id>/
  provider.json
  Provider.qml        (not needed for a command provider)
```

Type `providers` in the palette to see every provider, turn any on or off,
open one's code, or start a new one ("New command provider…" / "New QML
provider…" create a commented starter here and open it in your editor).

They load the next time you open the palette (Super+Space), and reload the
same way after you edit them; there's no shell restart. A provider of yours
with the same `id` as a built-in replaces it. `examples/` has two to copy:
`ssh-hosts` (a command provider) and `notes` (a QML provider).

```bash
cp -r ~/.config/omarchy/plugins/jaf.palette/examples/ssh-hosts ~/.config/omarchy/extensions/palette/
```

## provider.json

```json
{ "id": "notes", "name": "Quick notes", "words": ["note", "notes"], "bias": 5, "order": 15 }
```

| Field | Meaning |
| --- | --- |
| `id` | Unique name. Required. |
| `name` | Shown in listings. |
| `prefix` | Text that switches to this provider alone, like `@` or `/`. |
| `hint` | With `prefix`, the word shown for it in the footer (`@ windows`). |
| `words` | Trigger words: `kill foot` routes `foot` to the provider whose `words` has `kill`. |
| `bias` | Added to every row's score in plain searches. Built-ins range from 150 (windows) to −40 (files). |
| `order` | Order of pinned rows (lower first) and of prefixes in the footer. |
| `preview` | `"always"` keeps the preview pane open in this provider's own mode. |
| `multiSelect` | `true` turns on Ctrl+Space / Ctrl+A marking and Delete in its own mode. |
| `searchAll` | `false` keeps its `rows` out of plain searches. |
| `recent` | `false` keeps its rows out of "Recent" on the empty palette. |
| `entry` | QML file to load (default `Provider.qml`). |
| `command` | Makes it a command provider (below); no QML needed. |

## Command providers

Set `command` to a shell command that prints one result per line, fields
separated by tabs:

```
label <TAB> detail <TAB> command to run <TAB> icon
```

Only the label is required; a row without a command copies its label. The
command runs in the provider's folder when the palette opens, and its lines
are searched like any other rows. Extra manifest fields:

- `"dynamic": true`: run the command again as you type in the provider's own
  mode (prefix or trigger word), with the query as `$1`.
- `"terminal": true`: Enter runs a row's command in a terminal.
- `"icon"`, `"tag"`: defaults for every row.

## QML providers

`Provider.qml` is an `Item`. The palette sets four properties when it loads
it; everything else is optional.

```qml
import Quickshell
import Quickshell.Io
import QtQuick

Item {
  id: provider
  property var palette          // the API below
  property var manifest         // provider.json
  property var settings: ({})   // its section of jaf-palette.json "providers"
  property string dir: ""       // its folder

  property var rows: []         // rows searched in plain searches

  function query(q, ctx) { return null }
  function actions(row) { return [] }
}
```

| Member | Called | Return |
| --- | --- | --- |
| `rows` | read on every search | Rows to rank in plain searches (and in its own mode when there's no `query`). Assign a new array to change them, then call `palette.update()`. |
| `query(q, ctx)` | every search; `ctx.mode` is `"prefix"` in its own mode, `"all"` in a plain search; `ctx.raw` is the text before trimming | An array of rows, `null` for nothing special, or `{ rows, exclusive, preview }`. In a plain search, rows with `pinned: true` go above the ranked list, `fallback: true` below it; `exclusive: true` shows only these rows. |
| `actions(row)` | Enter, Ctrl+Enter, → | `[{ label, icon, run, keep }]`. Enter runs the first, Ctrl+Enter the second. `keep: true` leaves the palette open. |
| `extraActions(row)` | → on another provider's row | Actions to add to it (the wallpapers provider adds "Set as wallpaper" to image files). They follow the row's own actions, or come right after its first when marked `early: true`. Return `[]` for rows you don't handle. |
| `home()` | the empty palette | `[{ section, order, rows }]`. "Recent" is order 50. |
| `opened()` / `closed()` | the palette opens / closes | Refresh live data here. |
| `entered()` | the text switches into its own mode | |
| `emptyText(q, raw)`, `hint(q, raw)` | its own mode | The no-results message, the footer line. |
| `complete(row)` | Tab on one of its rows | A new query string, or `null` (Tab moves down). |
| `back(raw)` | ← in its own mode | A new query string, or `null`. |
| `remove(rows)`, `removeQuestion(n)`, `markedActions(rows)`, `markable()` | `multiSelect` providers | Delete, its question for several, the → list while rows are marked, all rows marks may cover. |

### Rows

Plain objects. The palette indexes the text for matching, tags the row with
its provider, and keeps any fields of your own for `actions()`.

| Field | Meaning |
| --- | --- |
| `label` | Main text; matched first. |
| `detail` | Second line. |
| `keywords` | More text to match (words only). |
| `icon` / `iconFont` | A glyph (Nerd Font) and its font. |
| `appIcon` | An icon name or image path, drawn as an image. |
| `tag` | Right-hand label. |
| `key` | Picks are remembered by key (frequency, and the row chosen for a query). `""` skips that. |
| `boost` | Added to this row's score. |
| `pinned`, `fallback` | See `query`. |
| `supersedes` | Keys of rows this one stands in for; they leave the list (a window command hides the keybinding it runs). |
| `skipSelect` | Not selected by default when first (a folder's `..`). |
| `markKey` | Identity for marking (`multiSelect`). |
| `previewKind` | `"image"` (with `preview`: a path), `"theme"` (`preview` + `swatches`: colour strings), `"text"` (`previewText`; `language` or `highlight: true` colours code), `"file"` (`path`: a folder's contents or the start of a file, highlighted), `"article"` (`previewTitle`, `previewMeta`, `previewBody`, and `preview`: an optional picture; the news provider's layout). |
| `section` | Section heading, for `home()` rows. |

### The palette API

| Call | Does |
| --- | --- |
| `update()` | Redraw results (after async data lands). |
| `setQuery(text)`, `dismiss()` | Change the search; close the palette. |
| `provider(id)` | Another provider's object (`provider("apps").forClass(name)`, `provider("windows").focused()`). |
| `rank(rows, q)`, `filter(rows, q)` | Rows ranked for a query as plain searches do; rows that match, in their own order. |
| `run(command)`, `runArgv(argv)` | Run detached (shell string / argument list). |
| `terminal(command, dir)`, `terminalFor(appId, argv)` | Run in a terminal; focus the terminal with that app id or open one. |
| `hypr(dispatch)`, `runBind(description, delayMs)` | A Hyprland dispatch (`hl.dsp…`); an Omarchy keybinding by its description. |
| `copy(text, note)`, `paste(text)`, `notify(title, body)` | Clipboard, typing into the focused app, a notification. |
| `open(path)`, `edit(path)` | Open with the right app (text in the editor); open in the editor. |
| `confirm(text, run)` | Ask yes/no in the header. |
| `input(prompt, initial, { path, choices, hint }, submit)` | Ask for a line of text; `path: true` suggests folders with Tab completion; `choices: [{ label, value, detail, icon }]` (or strings) offers a list to pick from as you type, and Enter submits the chosen `value`. |
| `folder(dir)`, `listFolder(dir, callback, force)` | A folder's `{ entries: [{ name, isDir }], error }`: cached at once (refreshed in the background), or via callback. |
| `tildePath`, `expandPath(text, base)`, `joinPath`, `parentOf`, `shellQuote`, `fileUrl`, `iconPath(name)` | Path and string helpers. |

Properties: `home`, `omarchyPath`, `pluginDir`, `stateDir`, `cacheDir`,
`config` (the whole settings file), `themeColors` (the current theme's
`colors.toml`), `appLibrary`, `opened`, `text`, `routeId`, `routeRaw`.

## Settings

In `~/.config/omarchy/extensions/jaf-palette.json`:

```jsonc
"providers": {
  "emoji": { "enabled": false },        // turn a provider off
  "notes": { "file": "~/notes.md" }     // anything else reaches it as `settings`
}
```

## Debugging

```bash
omarchy-shell shell call jaf.palette listProviders stamps   # what loaded, and when
omarchy-shell shell call jaf.palette peek 'note milk'        # top results
omarchy-shell shell call jaf.palette peekScores 'note milk'  # with provider and score
omarchy-shell shell call jaf.palette peekActions 'note milk' # → actions of the top one
journalctl --user -f | grep -i palette                       # load errors, console.warn
```
