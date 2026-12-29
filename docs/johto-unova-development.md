# Developing HeartGold and Black

Start at `bootGame` in [main.lua](../main.lua). The launcher mounts the
selected game's cache and creates a fresh game instance. On return,
[SessionLifecycle](../src/core/SessionLifecycle.lua) sends `session.ending`
before the game's `reset` releases resources for the next session.

## Find the code that owns a change

| Task | Start here |
| --- | --- |
| Select a game or import a cartridge | `src/import/RomImporter.lua` handles choices and `LauncherView.lua` draws them. Check `src/core/GameVersion.lua` and the matching `tools/rom_manifest_*.json` for supported ROMs. |
| Change extracted data | `src/import/RomExtractorGen4.lua` and `RomExtractorGen5.lua` use the respective `gen4/Cart.lua` and `gen5/Cart.lua` lists. Update `CacheContract.lua` when the required cache changes. |
| Fix HeartGold gameplay | [Game4.lua](../src/core/Game4.lua) runs the game in Lua. Follow `src/core/game4/field/` for movement and scripts, `battle/` for combat and `Scene.lua` for field rendering. See the [HeartGold architecture](heartgold.md#architecture). |
| Fix Black gameplay | [The Lua host](../src/core/game5/native/Game.lua) samples controls and presents frames. Aletheia game code runs in an Eidos worker that owns scripts, battles, original menus and cartridge saves. See [Black](black.md) and [rendering](black-rendering.md). |
| Fix a Black prompt or tap | In `src/core/game5/native/`, follow `Single.lua` and its screen-specific helpers for LCD selection and touch mapping. `Walk.lua` projects field taps using the displayed camera, which can lag simulation during fast-forward. |
| Add a mod callback | `src/mods/DSHost.lua` manages the loader and shared hooks. Each game's `Lifecycle.lua` emits game events. Check the adapters in `src/world/` and `src/battle/`, then update `src/mods/UnifiedCallbacks.lua` and the [DS capability matrix](mod-api-ds.md). |

### How Black finds its runtime

[Client.locate](../src/core/game5/native/Client.lua) looks for the native
worker and client library before Black can start.

* A packaged Mac build expects `black-runtime/osx-arm64/` beside the `.love`
  file. Android loads both libraries from the app's native library directory.
* A source checkout checks `black-runtime/<platform>/` and recognizes builds
  under `dist/Black-Unova/` and `dist/Johto-Unova/`. A build under `dist/`
  must include a `wire.h` matching [the source header](../src/core/game5/native/wire.h).
* To use an existing compatible build from another worktree, set
  `POKEPORT_BLACK_RUNTIME` to the absolute platform directory containing
  `black-core` and `libblack.dylib` on macOS or `libblack.so` on Linux.

If discovery fails, [build the runtime](black.md#build-from-source) and
restart LÖVE. Both launcher and direct starts require the runtime.

## Keep profiles independent

Both games use `src/core/SaveData.lua` for Gen1Recomp settings in `options.lua`. Speed,
zoom and video settings are shared. HeartGold reads `dualScreen` and Black
reads `game5.dualScreen`. Black inherits shared bindings until the player
remaps them. See `src/core/ds/Volume.lua` for per-game mixer overrides and
`src/core/game4/Preferences.lua` for both games' display and touch layout.
Use the existing session option writers to preserve slot selections.
The combined desktop build uses the usual desktop profile. The combined
Android app has its own application ID and private storage.

| Adventure | Persistence |
| --- | --- |
| HeartGold | `saves/heartgold/slot*.lua`. Trace Continue through `Game4:openSlot`, `Profile.lua`, `SaveCheck.lua` and `State.lua`. |
| Black | The worker keeps raw 512 KiB saves under `saves/black/full/` and the second console under `saves/black/partner/`. Use the worker's import and export requests. `src/core/game5/ModSave.lua` stores mod data separately. |

Black also needs the worker's extraction under `gen5/black/extract/`.
On Android, `Client.stageAndroidRom` preserves the verified first-launch
input until a successful worker reply, independently of **Keep copy**.
Keep cartridges, extracted data and saves out of packages and commits.

## Change the native boundary

One `BlackInput` advances one DS frame, even when drawing is skipped.
`Client.lua` uses LuaJIT FFI and `native/black/client.c` to exchange
requests and replies with `server.c` over a private socket pair.
`frame.inc` samples worker state. Consume completed replies in
`Game:received` and copy any values needed later. The next reply reuses
the same `BlackFrame` buffer.

1. Edit [wire.h](../src/core/game5/native/wire.h) for both ends. Use
   fixed-width fields, bound array counts and keep the variable-length
   radio payload last in `BlackInput`. Bump `BLACK_PROTOCOL` for layout
   changes. Gate mod-only observations with `BLACK_MODS`.
2. Keep patches under `native/black/`. [build_black.py](../scripts/build_black.py)
   pins both upstream revisions. [integrate.py](../native/black/integrate.py)
   applies the patches and copies headers and includes into the disposable
   Eidos checkout. Register new includes there.
3. Rebuild the worker and client together. Reserve `--package-only` for
   Lua changes. Follow the [combined build steps](johto-unova.md#building-and-checking-both-packages)
   to ship the same Lua archive on Apple silicon and Android ARM64.

## Choose a focused check

Use [muted OrbStack guests](heartgold-orbstack.md) for all games, workers,
Lua tests, LÖVE and melonDS. Set `HEARTGOLD_ROM` and `BLACK_ROM` to the
original dumps. Start from the closest checkpoint and use isolated writable
copies. With the guest image and Linux worker prepared, run the relevant
command from the repository root.

```sh
bash scripts/heartgold-orb/orb.sh run hg-mod -- luajit tests/engine/heartgold_mod_api3_startup_test.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-mod -- luajit tests/modkit/cases/gen5_host.lua
python3 scripts/heartgold-orb/black_test.py unit:black_controls_test love:black_native
```

The Black host test uses simulated replies. For worker behavior, batch
one to four cases with `black_test.py`. For example, put a disposable copy
of a Move Family save at `.build/black-full/qa/move-family/saves/pokeblack.sav`
and run the [native API checks](mod-api-ds.md#contributor-checks).
For a combined release, use
[johto-unova-test.sh](../scripts/heartgold-orb/johto-unova-test.sh)
with both save copies and include the static Bionic
ARM64 worker check for Android. A Gradle build alone cannot verify boot.
Record observed results and remaining gaps in the [playtest notes](black-testing.md).
