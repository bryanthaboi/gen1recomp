# Developing HeartGold, SoulSilver, Black and White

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
| Fix Black or White gameplay | [Game5.lua](../src/core/Game5.lua) loads `Cart.cached(self.version)` and creates `Field`, `Battle`, `Menu` and `Audio`. Follow `src/core/game5/Story.lua` and `script/` for event dispatch, `Field.lua` and `field/Maps.lua` for geometry, and `battle/` for combat and presentation. |
| Check edition differences | [BwOffsets.lua](../src/import/gen5/BwOffsets.lua) maps IRBO and IRAO program tables. In `src/core/game5/`, see `field/BlackCity.lua` and `script/City.lua` for Black City and White Forest, `field/Roamers.lua` for the storms, and `battle/Final.lua` for the castle encounter. |
| Fix a Black or White prompt or tap | Start in `Game5:press` and `Game5:pointer`. Check `View.lua`, `Menu.lua`, `Options.lua`, `Apps.lua` and `field/Route.lua` for rendering, hit tests and walking. |
| Add a mod callback | `src/mods/DSHost.lua` manages the loader and shared hooks. Each game's `Lifecycle.lua` handles adventure adoption, saves, field and battle events. Check the adapters in `src/world/` and `src/battle/`, then update `src/mods/UnifiedCallbacks.lua` and the [DS capability matrix](mod-api-ds.md). |

### Cache verification on boot

The SHA-1 selects the edition. The Gen 5 extractor checks the manifest,
cartridge code and cache prefix before writing. Black uses `black/` and
`rom-cache-v4-black`. White uses `white/` and `rom-cache-v1-white`.

Before calling `Game5.new(version):load()`, `main.lua` rechecks the cache.
`CacheContract.lua` checks the marker and each required archive's header
and byte length through [Cart.lua](../src/import/gen5/Cart.lua).
White requires the full import list. Older Black v4 imports can still
launch without some activity archives. A damaged required archive triggers
a re-import prompt on that game's tab. If a launch fails, the interactive
launcher releases the session and returns to the selected game.

## Keep profiles independent

All four games use `src/core/SaveData.lua` for Gen1Recomp settings in
`options.lua`. Speed, zoom, video settings and default input bindings
are shared. HeartGold and SoulSilver read `dualScreen`. Black and White share
`game5.dualScreen` and the Gen 5 mixer keys `blackMusicVol` and
`blackSfxVol`. See `src/core/ds/Volume.lua` for the fallback levels and
`src/core/game4/Preferences.lua` for display and touch layout.
Use the existing session option writers to preserve
slot selections. Desktop packages use the usual desktop profile, and the
combined Android app has its own application ID and private storage.

| Adventure | Persistence |
| --- | --- |
| HeartGold | `saves/heartgold/slot*.lua`. Trace Continue through `Game4:openSlot`, `Profile.lua`, `SaveCheck.lua` and `State.lua`. |
| SoulSilver | `saves/soulsilver/slot*.lua`. The same Gen 4 code checks the active edition before restoring a slot. |
| Black | `saves/black/slot*.lua` or an unregistered legacy `save_black.lua`. |
| White | `saves/white/slot*.lua`. White never uses the legacy Black save. |

For Black and White, [Persistence.lua](../src/core/game5/Persistence.lua)
checks the session and cartridge editions. It validates the main file and
`.tmp`/`.bak` recovery copies through `Profile.restore`, verifies writes and
keeps `modData` with the adventure. Black supports 512 KiB cartridge `.sav` import
in the launcher and export with **F3**. White uses Lua saves only.

Keep cartridges, extracted data and saves out of packages and commits.
See the [packaging guide](johto-unova.md) for desktop and Android build
commands.

## Choose a focused check

For Gen 4 comparisons, run the [SoulSilver checks](soulsilver.md#verification) with your local ROMs.

Run the following checks from the repository root without a ROM.

```sh
luajit tests/engine/white_launcher_test.lua
luajit tests/gen5/test_white_import.lua
luajit tests/gen5/test_white_story.lua
luajit mods/examples/example_ds_journal/tests/example_ds_journal_test.lua
```

Set `WHITE_ROM` to your own verified IRAO cartridge to exercise extraction,
White Forest, the starter routes, save and Continue, the castle battle and
the longer campaign route. The route and battle drivers skip their work
when `WHITE_ROM` is unset. The validator reports script coverage separately
from gameplay checks.

```sh
export WHITE_ROM="/absolute/path/to/White.nds"
luajit tests/gen5/test_white_import.lua
luajit tests/gen5/test_white_story.lua
luajit tests/gen5/test_white_route.lua
luajit tests/gen5/test_white_final_battle.lua
luajit tests/gen5/test_white_progress.lua
luajit tools/black/validate.lua --white
```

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

Record observed results and remaining gaps for the relevant edition in
the [Black playtest notes](black-testing.md) or [White guide](white.md).
