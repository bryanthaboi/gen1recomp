# DS Step Journal

This API 3 example adds a session step counter to the upper right of the
primary screen in HeartGold, SoulSilver, Black and White. Walk a few tiles to see the count
increase. Entering a different map keeps the count. Restarting the game
resets it. The mod uses no permissions, assets, save fields or settings.

## Try it

Copy this folder to `mods/example_ds_journal/` in the game folder, or
import the package from the launcher. Select HeartGold, SoulSilver, Black or White, open
**Mods** and enable **DS Step Journal** for the game you want. Launch the
game and enter the field. The title screen has no counter.

## How it works

- `game.ready` marks the host ready. A field may open later.
- `map.entered` counts map entries, including repeat visits.
  `world.stepped` counts the steps reported by the host.
- `mod:supports` checks for the location reader and HUD hook.
  `mod.world:current()` can return no position while outside the field.
- `render.hud` receives the primary LCD rectangle in window coordinates.
  The counter follows the rectangle through resizing and dual-screen mode.
  Each call forwards the game and viewport to the next handler.

Other mods can read `generation`, `ready`, `entries`, `steps`, `mapId`
and `draws` from `mod:find("example_ds_journal").exports` when installed
and loaded. The map ID is the last observed location. The counter records
host events, so it may differ from the cartridge's own pedometer.

## Check and package

Run these commands from the repository root in the muted test container.

```sh
luajit mods/examples/example_ds_journal/tests/example_ds_journal_test.lua
python3 tools/modkit.py validate mods/examples/example_ds_journal --base fixture --strict
python3 tools/modkit.py pack mods/examples/example_ds_journal --base fixture -o /out/example_ds_journal.zip
```
