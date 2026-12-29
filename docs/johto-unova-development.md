# Developing HeartGold, SoulSilver and Black

Start at `bootGame` in [main.lua](../main.lua). The launcher mounts the
selected game's cache and creates a fresh game instance. On return,
[SessionLifecycle](../src/core/SessionLifecycle.lua) sends `session.ending`
before the game's `reset` releases resources for the next session.

## Find the code that owns a change

| Task | Start here |
| --- | --- |
| Select a game or import a cartridge | `src/import/RomImporter.lua` handles choices and `LauncherView.lua` draws them. Check `src/core/GameVersion.lua` and the matching `tools/rom_manifest_*.json` for supported ROMs. |
| Change extracted data | `src/import/RomExtractorGen4.lua` and `RomExtractorGen5.lua` use the respective `gen4/Cart.lua` and `gen5/Cart.lua` lists. Update `CacheContract.lua` when the required cache changes. |
| Fix HeartGold or SoulSilver gameplay | [Game4.lua](../src/core/Game4.lua) runs the game. Follow `src/core/game4/field/` for movement and scripts, `battle/` for combat and `Scene.lua` for field rendering. See the [HeartGold architecture](heartgold.md#architecture). |
| Fix Black gameplay | [Game5.lua](../src/core/Game5.lua) loads `Cart.cached()` and creates `Field`, `Battle`, `Menu` and `Audio`. Follow `src/core/game5/Story.lua` and `script/` for event dispatch, `Field.lua` and `field/Maps.lua` for geometry, and `battle/` for combat and presentation. |
| Fix a Black prompt or tap | Start in `Game5:press` and `Game5:pointer`. Check `View.lua`, `Menu.lua`, `Options.lua`, `Apps.lua` and `field/Route.lua` for rendering, hit tests and walking. |
| Add a mod callback | `src/mods/DSHost.lua` manages the loader and shared hooks. Each game's `Lifecycle.lua` handles adventure adoption, saves, field and battle events. Check the adapters in `src/world/` and `src/battle/`, then update `src/mods/UnifiedCallbacks.lua` and the [DS capability matrix](mod-api-ds.md). |

### Cache verification on boot

`main.lua` validates the mounted cache before calling `Game4.new():load()`
or `Game5.new():load()`. For Black, the `rom-cache-v4-black` marker
alone is not enough: `CacheContract.lua` verifies every required archive
header and byte length against `src/import/gen5/Cart.lua`. An older
incomplete cache triggers a re-import prompt on the Black tab, and a
failed load cleans up session state and returns to the launcher.

## Keep profiles independent

All three games use `src/core/SaveData.lua` for Gen1Recomp settings in
`options.lua`. Speed, zoom, video settings and default input bindings
are shared. HeartGold and SoulSilver read `dualScreen` and Black reads
`game5.dualScreen`. See `src/core/ds/Volume.lua` for per-game mixer
overrides and `src/core/game4/Preferences.lua` for display
and touch layout. Use the existing session option writers to preserve
slot selections. Desktop packages use the usual desktop profile, and the
combined Android app has its own application ID and private storage.

| Adventure | Persistence |
| --- | --- |
| HeartGold | `saves/heartgold/slot*.lua`. Trace Continue through `Game4:openSlot`, `Profile.lua`, `SaveCheck.lua` and `State.lua`. |
| SoulSilver | `saves/soulsilver/slot*.lua`. The same Gen 4 code checks the active edition before restoring a slot. |
| Black | `saves/black/slot*.lua` (or an unregistered `save_black.lua`). `Persistence.lua` validates the main file and `.tmp`/`.bak` recovery copies through `Profile.restore`, verifies writes and keeps `modData` with the adventure. Raw 512 KiB `.sav` files are refused non-destructively so existing files under `saves/black/full/` remain untouched. |

Keep cartridges, extracted data and saves out of packages and commits.
See the [packaging guide](johto-unova.md) for desktop and Android build
commands.

## Choose a focused check

For Gen 4 comparisons, run the [SoulSilver checks](soulsilver.md#verification) with your local ROMs.

Use [muted OrbStack guests](heartgold-orbstack.md) with read-only
`HEARTGOLD_ROM` or `BLACK_ROM` and throwaway profiles. Choose from
[HeartGold checks](heartgold.md#verification) and
[Black checks](black-testing.md#run-a-check).

```sh
# API 3 mod startup & host checks
bash scripts/heartgold-orb/orb.sh run hg-mod -- luajit tests/engine/heartgold_mod_api3_startup_test.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-mod -- luajit tests/modkit/cases/gen5_host.lua

# Black end-to-end fresh import, play, save, Continue & launcher return
BLACK_ROM="$BLACK_ROM" python3 scripts/heartgold-orb/black_test.py love:smoke

# Combined DS package, switching between HeartGold and Black
HEARTGOLD_ROM="$HEARTGOLD_ROM" BLACK_ROM="$BLACK_ROM" \
  bash scripts/heartgold-orb/johto-unova-test.sh dist/Johto-Unova "$HG_SLOT" "$BW_SLOT"
```

Record observed results and remaining gaps in the
[playtest notes](black-testing.md).
