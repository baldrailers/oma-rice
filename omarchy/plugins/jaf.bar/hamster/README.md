# Bar hamster

A pixel-art hamster that lives in the **empty stretches of the bar** — the
gaps between island pills — and never sets foot on a widget. A hamster take on
[Navbar Cat](https://github.com/tallsam/omarchy-navbar-cat) (MIT), whose
priority-ladder brain this one is modelled on.

The cat runs in its own overlay window and can only guess where the clock is.
The hamster is part of `jaf.bar` instead, so the bar hands it the exact free
spans (`freeSpans()` in `Bar.qml`): it walks inside one gap, and to reach
another it **burrows** — digs in, travels as a heap of bedding, and pops up
on the other side. If a widget grows into its spot, it resurfaces in the
nearest free gap.

| When | The hamster |
|---|---|
| You click it | squeezes its eyes shut, happy |
| The pointer is in its gap | runs over and stands up to look |
| The pointer lingers in another gap | tunnels over to it |
| The pointer is on a widget | stands up and looks that way |
| You switch workspace | startles |
| Something is playing (MPRIS) | gets in its wheel and runs, if the gap fits one; otherwise nibbles |
| Nothing in particular | potters about: sits, washes, eats a seed, wanders, sometimes burrows to another gap |
| A while of that | curls up and naps |

Hamsters are nocturnal: by night it is up for longer and naps briefly, by day
it naps more. A napping hamster stops its timers entirely.

Turn it off with `"hamster": false` in the `bar` block of `shell.json`. It only
appears in island mode (horizontal bar, not transparent); the flat bar has no
gaps to live in.

| File | Role |
|---|---|
| `Hamster.qml` | Body: ticks the brain, draws the sprite and wheel, takes clicks |
| `Brain.js` | All behaviour, as a pure function of a world snapshot |
| `Frames.js` | Generated frame index |
| `assets/hamster{16,32}.png` | Generated spritesheets |
| `tools/build-sprites.py` | The pixel art (as text) → sheets + `Frames.js` |

Bar changes need `omarchy restart shell`; the bar does not hot-reload.
