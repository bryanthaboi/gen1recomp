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
| Fix Black gameplay | [Game5.lua](../src/core/Game5.lua) loads `Cart.cached()` and creates `Field`, `Battle`, `Menu` and `Audio`. Follow `src/core/game5/Story.lua` and `script/` for event dispatch, `Field.lua` and `field/Maps.lua` for geometry, and `battle/` for combat. |
| Fix a Black prompt or tap | Start in `Game5:press` and `Game5:pointer`. Check `View.lua`, `Menu.lua`, `Options.lua` and `field/Route.lua` for rendering, hit tests and walking. |
| Add a mod callback | `src/mods/DSHost.lua` manages the loader and shared hooks. Black's `LuaLifecycle.lua` handles adventure adoption, saves, field and battle events. Check the adapters in `src/world/` and `src/battle/`, then update `src/mods/UnifiedCallbacks.lua` and the [DS capability matrix](mod-api-ds.md). |

### Boot selection

`main.lua` checks the mounted cache before calling `Game5.new():load()`.
Black's `rom-cache-v4-black` marker alone is insufficient. Verify each
required header and file size against `src/import/gen5/Cart.lua`.
A reduced older cache needs a fresh import. A failed launch returns to
the Black tab. It never falls back to the compiled runtime.

### Compatibility only

Only `--black-compat` selects `src/core/game5/native/Game.lua` and requires
the worker and client library located by [Client.locate](../src/core/game5/native/Client.lua).

* A packaged Mac build expects `black-runtime/osx-arm64/` beside the `.love`
  file. Android loads both libraries from the app's native library directory.
* A source checkout checks `black-runtime/<platform>/` and recognizes builds
  under `dist/Black-Unova/` and `dist/Johto-Unova/`. A build under `dist/`
  must include a `wire.h` matching [the source header](../src/core/game5/native/wire.h).
* To use an existing compatible build from another worktree, set
  `POKEPORT_BLACK_RUNTIME` to the absolute platform directory containing
  `black-core` and `libblack.dylib` on macOS or `libblack.so` on Linux.

See the [compatibility build](black.md#build-the-compatibility-runtime) for prerequisites.

## Keep profiles independent

Both games use `src/core/SaveData.lua` for Gen1Recomp settings in `options.lua`. Speed,
zoom and video settings are shared. HeartGold reads `dualScreen` and Black
reads `game5.dualScreen`. Lua Black uses the shared input bindings. See `src/core/ds/Volume.lua` for per-game mixer overrides and
`src/core/game4/Preferences.lua` for both games' display and touch layout.
Use the existing session option writers to preserve slot selections.
The combined desktop build uses the usual desktop profile. The combined
Android app has its own application ID and private storage.

| Adventure | Persistence |
| --- | --- |
| HeartGold | `saves/heartgold/slot*.lua`. Trace Continue through `Game4:openSlot`, `Profile.lua`, `SaveCheck.lua` and `State.lua`. |
| Black (Lua) | `saves/black/slot*.lua` or an unregistered `save_black.lua`. `Persistence.lua` validates the main file and recovery copies through `Profile.restore`, verifies writes and keeps `modData` with the adventure. |
| Black (compatibility) | The worker keeps raw 512 KiB saves under `saves/black/full/` and the second console under `saves/black/partner/`. Use the worker's import and export requests. `src/core/game5/ModSave.lua` stores mod data separately. |

Compatibility mode also needs the worker's extraction under `gen5/black/extract/`.
On Android, `Client.stageAndroidRom` preserves the verified first-launch
input until a successful worker reply, independently of **Keep copy**.
Keep cartridges, extracted data and saves out of packages and commits.

## Change the compatibility protocol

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
   dependency checkout. Register new includes there.
3. Rebuild the worker and client together. Reserve `--package-only` for
   Lua changes. Follow the [combined build steps](johto-unova.md#building-and-checking-both-packages)
   to ship the same Lua archive on Apple silicon and Android ARM64.

## Choose a focused check

Use [muted OrbStack guests](heartgold-orbstack.md) with read-only
`HEARTGOLD_ROM` or `BLACK_ROM` and throwaway profiles. Choose from
[HeartGold checks](heartgold.md#verification) and
[Black Lua checks](black-testing.md#run-a-lua-check). Use these commands for API 3 dispatch.

```sh
bash scripts/heartgold-orb/orb.sh run hg-mod -- luajit tests/engine/heartgold_mod_api3_startup_test.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-mod -- luajit tests/modkit/cases/gen5_lua_host.lua
```

The [older batch runner](black-testing.md#running-tests) and
[combined cartridge test](../scripts/heartgold-orb/johto-unova-test.sh)
exercise compatibility mode. Keep their results separate from Lua checks.
