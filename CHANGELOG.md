# Changelog

## ayoprismatic/pebble 1.0.2

- Enable strict typing and optimization level 2. Use native code generation for two Oklab color calculations.
- Compute theme shades on demand and share them across foreground colors. Loading the theme now converts two colors instead of 412.
- Read line graph data once per update and reuse layout values in rounded frames, widgets, tables and scrollers.
- Stop a column drag safely if its split disappears. Reject nonpositive row heights before the virtual scroller allocates rows.

## ayoprismatic/pebble 1.0.1

- Skip widget border hit tests when the pointer, GUI insets and frame geometry are unchanged.
- Avoid temporary reactive sources when resizing tablesheet columns.
- Reuse row index reads when scrolling. The scroller keeps a numeric buffer sized to its largest row pool.

## ayoprismatic/pebble 1.0.0

Fork of `alicesaidhi/pebble@0.2.0` (ce4ad3b). Same public API, depends on `ayoprismatic/vide`.
Every fix has a test in `test/spec.luau` (`lune run test/spec`, also with `STRICT=1`). Tested on
fake instances, not in Studio.

### Fixed, visible

- **Buttons have their outline and rounded corners again.** They were lost when Pebble moved to
  Vide 0.4, because `show()` now passes arguments to its component.
- **The tablesheet's scroller is opaque again** (`theme.bg[0]`), its override was dropped.
- `widget`, `accordion` and `virtualscroller` dropped every child after the first.
- A widget could be resized by a press well inside its frame. Resizing from the left or top made
  it 6 px larger each time.
- A closed widget kept its dock taken, and a widget that can't float freed the dock it stayed on.
- A `textfield` with a reactive `disabled` was never interactable.
- The resize bar moved the last split within 32 px, not the nearest.
- Portals with `inherit_layout` (the `select` menu) had the size of the screen until the next
  layout change.
- Unused `virtualscroller` rows sat right above the canvas, now they are parked at -1000.

### Fixed

- `theme.bg[n]` and `theme.acc[n]` returned a table inside `derive()` or `effect()`.
- `pages` threw when the selected page was removed, `select` set a nil text for an option out of
  range, and the resize bar threw when `base_splits` had more entries than columns.
- `linegraph` drew NaN points for one value or when `max` equals `min`, `bargraph` gave NaN sizes
  when all values are 0.
- `virtualscroller` removed one row too many when it shrank and made it again on the next scroll.
- The `context` and `store` libraries lost `false`. `delay` wrote its output every frame forever.
- The package waits for `PlayerGui` when it is required very early.

### Faster

Medians of 11 runs on fake instances, which are much cheaper than the engine's, against the original
0.2.0 source with the same Vide (`BASE=<old src> lune run test/benches/review_bench`). The
numbers of each change alone are in its commit.

| Case | 0.2.0 | 1.0.0 | Change |
|---|---|---|---|
| read 41 theme colours x50 | 40.527 ms | 0.886 ms | -97.8% |
| create 3000 animated colours | 52.391 ms | 11.756 ms | -77.6% |
| mount 300 typography | 17.604 ms | 7.002 ms | -60.2% |
| mount 200 buttons | 58.519 ms | 26.032 ms | -55.5% |
| mount 200 panes | 39.730 ms | 28.820 ms | -27.5% |
| mount 100 rounded frames | 35.637 ms | 25.093 ms | -29.6% |
| mount 20 selects | 33.179 ms | 18.889 ms | -43.1% |
| mount 20 widgets | 27.185 ms | 20.932 ms | -23.0% |
| mount 5 tablesheets | 150.389 ms | 76.474 ms | -49.1% |
| 5 idle widgets, 1000 frames | 67.886 ms | 49.256 ms | -27.4% |
| hover 100 buttons, 30 steps | 12.540 ms | 8.118 ms | -35.3% |
| change the theme, 100 labels | 9.040 ms | 1.665 ms | -81.6% |
| bargraph: 60 bars, 20 new value lists | 5.920 ms | 3.827 ms | -35.3% |
| idle tablesheet, 5000 frames | 17.055 ms | 7.751 ms | -54.6% |
| virtualscroller: 100 scroll steps | 3.522 ms | 3.512 ms | -0.3% |
| virtualscroller: smooth scrolling, 400 steps of 5 px | 10.326 ms | 7.428 ms | -28.1% |

- Theme colours are computed once per depth and setting.
- No effects for options that can't change (`button`, `typography`, `rounded_frame`), `anim` reads its
  input once less, buttons without a stroke or corner don't create them.
- Idle widgets and tablesheets do less per frame, scroll steps that don't change the visible rows stop early,
  `bargraph` computes its maximum once per change.

Tried and reverted, no clear gain: evaluating a button's text once, fixed spacing in `list` and `row`,
sharing the border springs, constant outer splits, one colour effect for `rounded_frame`, dropping the
unused `sizes` of the resize bar.

### Not changed

- `textfield`'s `enter` is called on every lost focus, not only for the enter key.
- `bargraph` ignores `min`, `pages` ignores the automatic size of its tabs, `shadow` ignores its
  options, touch dragging of widgets stops at the first move.
- The package can only be required on the client.
- The internal `context` library is keyed by thread, so it has no effect inside effects in strict mode.
