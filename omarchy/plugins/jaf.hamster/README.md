# Desktop hamster

The bar hamster's cousin, roaming the **desktop floor** — the bottom of each
screen — wherever no window covers it.

It lives in a strip on the Bottom layer: above the wallpaper, below every
window. Its ground is the floor minus every stretch a window on the visible
workspace (or a shown special workspace, or a pinned window) covers. On a
tiled workspace that is usually nothing, so it stays in its burrow; switch to
an empty workspace, or move a floating window aside, and it pops out. Window
changes come from Hyprland's event stream, plus a 2-second poll only while a
floating window is on screen (dragging one raises no event).

Same behaviour as the bar hamster (see `../jaf.bar/hamster/README.md`): click
it to pet it, hover to get its attention, music gets it in its wheel, and it
burrows between free stretches. Input is only taken over the hamster itself,
so the desktop's double-click pickers keep working.

The body, brain and art are imported from `../jaf.bar/hamster`, so this needs
`jaf.bar` installed. Enable/disable with `omarchy plugin enable|disable
jaf.hamster`.
