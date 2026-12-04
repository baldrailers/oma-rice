# Window shape

Patched copies of three of Hyprland's own shaders (v0.57.2, from
`src/render/shaders/glsl/`), used as templates by `bin/jaf-window-shape`:

- `rounding.glsl` -- window contents and group tabs: cut two diagonal corners
  (top-left and bottom-right) and leave the other two square
  (`jafSquareCorner`). Hyprland itself has one shape for all four corners.
- `border.glsl` -- the border follows the same outline, and can be drawn as
  dots, dashes or corner brackets (`jafBorderMask`).
- `shadow.glsl` -- the shadow and the hole it leaves under the window follow
  the outline, and the shadow can be drawn as halftone dots.

Shaders can't read settings, so `jaf-window-shape` writes them in as
`#define`s at the `// @JAF_SETTINGS@` marker (the `#ifndef` blocks under it are
the fallbacks), saves the result in `~/.local/state/jaf/window-shape/shaders`
and loads it with `hyprctl reloadshaders <that folder>`. Sizes are baked in
physical pixels, from the largest monitor scale.

| define | meaning |
| --- | --- |
| `JAF_CUT_TWO` | 1: at `rounding_power` 1, cut only top-left and bottom-right |
| `JAF_BORDER` | 0 solid, 1 dots, 2 dashes, 3 brackets |
| `JAF_PITCH` | dot or dash pitch, px |
| `JAF_BRACKET` | bracket arm past the corner, px |
| `JAF_HALFTONE_ON`, `JAF_HALFTONE` | halftone shadow, and its dot pitch, px |
| `JAF_HT_GAIN` | halftone dot alpha over the shadow colour's |

The cut is switched on by `rounding_power` 1 (set by `hypr/looknfeel.lua` for
`cut2` and `cut4`); any other power renders as stock, so the shaders can stay
loaded under every theme. Border patterns measure the ring along its centre
line a quarter at a time, fitting a whole number of dots or dashes per quarter,
so a dot always sits on every corner and in the middle of every edge.

They live in this subfolder on purpose: Hyprland reads overrides from
`~/.config/hypr/shaders/<name>` at startup, and a stale override there could
break rendering after a Hyprland update. `jaf-window-shape` only loads them
when the running Hyprland matches `HYPRLAND_VERSION`; on a mismatch it keeps the
stock shaders (four cut corners on cut themes, solid borders) and says so.

After a Hyprland update: re-copy the three files from the new tag, re-apply
the `jaf` hunks (search for `jaf`), bump `HYPRLAND_VERSION`, and run
`jaf-window-shape`.

The quickest way is a three-way merge of upstream's change into ours, from the
raw files of the old tag (`a/`) and the new one (`b/`):

    base=https://raw.githubusercontent.com/hyprwm/Hyprland
    for f in rounding border shadow; do
      curl -fsSL $base/v<old>/src/render/shaders/glsl/$f.glsl -o a/$f.glsl
      curl -fsSL $base/v<new>/src/render/shaders/glsl/$f.glsl -o b/$f.glsl
      git merge-file $f.glsl a/$f.glsl b/$f.glsl
    done

0.56.2 to 0.57.2 changed one line (`doColorManagement` in `border.glsl` gained
an argument) and merged cleanly. Also check that the files they `#include`
(`cm_helpers.glsl`, `gradient.glsl`, `defines.h`) didn't change signatures we
call. `jaf-window-shape off` puts the stock shaders back.
