# Black display checks

The field, battles and story sequences all use the game’s display lists.
[The integration step](../native/black/rendering.py) adjusts the pinned
software renderer before compilation. It keeps six-bit GX channels through
texture modulation, transparency, fog, edge smoothing and LCD compositing.
The field menu rounds brightness changes while the final LCD fade truncates
them. The difference is visible near black.

The W-buffered camera sequence on Dragonspiral Tower uses a nine-bit
perspective fraction on the edges and eight bits across each span. The
Z-buffered field and battle path retains finer precision. Clipped vertices
regain the low three fractional color bits. Depth indexing for Z-buffered
fog approximates the GX origin at lookup to preserve depth ordering.
The [row compositor](../native/black/render_rows.inc) also reads the
game’s per-line windows, scroll positions and blending for moving wipes.

## Reproduce an in-game check

Follow [Black playtest setup](black-testing.md) to set the runtime and ROM.
Use separate copies of the game saves under
`.build/black-full/qa/NAME/saves/pokeblack.sav`. The command-line player
never opens an audio device.

| Profile | Position before saving | Check |
| --- | --- | --- |
| striaton | First badge, in front of the Gym Leaders | Compare field and menu brightness at every observed channel level |
| gym | Icirrus Gym, inside the door at (18, 63) | Walk outside, verify fade and return of control |
| icirrus | Icirrus City at (171, 169) before the tower | Walk to Twist Mountain or follow the seamless trail toward the tower |
| summit | Dragonspiral summit at (16, 22) before approaching N | Hold Up for 36 ticks and follow the camera, mist, eyes, fade and return to dialogue |

```sh
export BLACK_CONTINUE=1
luajit tests/black/play.lua striaton tests/black/raster.lua
luajit tests/black/play.lua gym tests/black/raster_field.lua
luajit tests/black/play.lua icirrus tests/black/raster_field.lua
BLACK_RASTER_ROUTE=trail luajit tests/black/play.lua icirrus tests/black/raster_field.lua
luajit tests/black/play.lua summit tests/black/raster_tower.lua
```

Seasonal checks use copies of a December save. At noon, December exits
straight to snow. January, February and March cycle through the intervening
season cards before control returns. The test allows a slower fade on these
cards. To set the clock for a single test inside a muted OrbStack guest,
wrap only the guest test executable. The client filters its environment.
This keeps the Mac clock and the player's session unchanged.

```sh
clockdir=$(mktemp -d /tmp/black-clock.XXXXXX)
ln -s "$POKEPORT_BLACK_RUNTIME/libblack.so" "$clockdir/libblack.so"
printf '#!/bin/sh\nexport EIDOS_RTC="2026-03-28 12:00:00"\nexec "%s/black-core" "$@"\n' \
  "$POKEPORT_BLACK_RUNTIME" > "$clockdir/black-core"
chmod +x "$clockdir/black-core"
POKEPORT_BLACK_RUNTIME="$clockdir" luajit tests/black/play.lua gym tests/black/raster_field.lua
```

## Compare a recorded sequence

Set `BLACK_RASTER_DUMP=1` on a field or tower test to save the upper LCD as
`top.rgba` in its profile. The field dump needs about 72 MiB and the tower
dump about 356 MiB. Use the same save and time of day as the corresponding
[cartridge captures](../scripts/heartgold-orb/black_continue.py). Point
`REFERENCE` at the output directory containing the numbered PNGs and
`ambient.txt` or `tower.txt`. The optional analysis uses NumPy and Pillow.

```sh
BLACK_RASTER_DUMP=1 luajit tests/black/play.lua summit tests/black/raster_tower.lua
python3 tests/black/raster_compare.py .build/black-full/qa/summit "$REFERENCE" tower
```

Use `ambient` for an idle field. The comparison takes the temporal median
of the last 60 game frames and last 25 reference images to reduce the
effect of randomly placed snowflakes. For the tower, it ranks candidate
frames by RGB error, then fits game ticks to capture times. Its sample
windows correspond to this summit checkpoint. Check the images before
reusing those windows on a different run.

## Measured results

These are upper-screen comparisons against the English IRBO cartridge
running separately in melonDS. Each RGB channel ranges from 0 to 255.
The first pair of columns records the baseline before fog, LCD fade and
W-buffered interpolation changes. The final pair uses the same captures.

| Scene | Earlier MAE | Earlier exact pixels | Revised MAE | Revised exact pixels |
| --- | ---: | ---: | ---: | ---: |
| Snowy Icirrus, idle median | 2.603 | 35.19% | 1.936 | 64.72% |
| Icirrus Gym, idle median | 4.767 | 47.19% | 3.814 | 67.32% |
| Dragonspiral opening fade, samples 42–57 | 4.724 | 4.90% | 1.855 | 80.47% |
| Dragonspiral camera, samples 48–179 | 3.572 | 55.64% | 2.570 | 67.63% |

The visible summit sequence lasted 1,087 game ticks. Across 132 camera
samples, the fitted rate was 59.991 ticks per second of reference time,
with a root mean square residual of 0.838 ticks. The two fully black
loading intervals were shorter in the port (18 and 49 ticks) than in the
sampled reference (roughly 49 and 97 ticks). No delay was added to force
the loading times to agree. Snowflake positions, texture boundaries,
polygon silhouettes and some mist gradients still differ. The measurements
exclude the lower screen, where the clock and C-Gear state can differ.
