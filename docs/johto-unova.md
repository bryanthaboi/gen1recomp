# HeartGold, SoulSilver, Black and White

[HeartGold](heartgold.md), [SoulSilver](soulsilver.md), [Black](black.md) and [White](white.md) share
the launcher and controls. Each has its own save slots and imported
cartridge data. Black and White share the Gen 5 screen layout and audio
settings. Both are in development. See the [Black playtest notes](black-testing.md)
and [White guide](white.md) for the checks specific to each edition.

In **Mods**, select a game to choose which [API 3 mods](mod-api-ds.md)
run in it. The [DS Step Journal](../mods/examples/example_ds_journal/)
works in all four games.

## Portable desktop builds

Run either command from the repository root with Python 3 and Git. Both
packages contain the portable game archive, launcher commands and ROM
manifests, with no ROM, save or platform-specific game binary included.

```sh
python3 scripts/build_black.py
python3 scripts/build_johto_unova.py
```

* `build_black.py [--output DIR] [--zip]` writes
  `dist/Black-Unova/Black-Unova.love` and shortcuts for Black and White.
* `build_johto_unova.py [--output DIR]` writes
  `dist/Johto-Unova/Johto-Unova.love` and shortcuts for all four DS games.
* For a standalone `.love` archive with a listing file, run
  `bash scripts/pack_love.sh --output FILE --listing FILE`.

Install LÖVE 11.5, then open `Open Launcher.command` or open
`dist/Johto-Unova/Johto-Unova.love` / `dist/Black-Unova/Black-Unova.love`
with LÖVE 11.5. In **Games**, choose the matching game and import your
untrimmed `.nds` file. HeartGold uses the 128 MiB US release. SoulSilver
uses the 128 MiB US or European English release. Black and White each
require their own 256 MiB English USA/Europe release. See the
[accepted cartridge list](../README.md#quick-start) for the SHA-1 values.

On macOS, `Play White.command` starts White directly after import. For the
first launch you can set `WHITE_ROM` to your file's absolute path. The Black
shortcut accepts `BLACK_ROM`. Keep the archive closed when rebuilding, or
pass `--output` with a fresh directory. Back up your saves before changing
builds. Both packages use the usual desktop profile.

## Android package

Build the combined desktop archive first with
`python3 scripts/build_johto_unova.py`. With JDK 17, `ANDROID_HOME`,
Android SDK platform 36, Build Tools 36.0.0 and NDK `28.2.13676358`,
run:

```sh
ANDROID_HOME=/path/to/android-sdk python3 scripts/build_johto_unova_android.py
```

The signed debug APK defaults to
`dist/android/johto-unova/Gen1Recomp-Johto-Unova-arm64.apk`. Pass
`--build DIR` to choose a different combined build directory or
`--output FILE` to write to another APK path. Use `--stage-only` to
prepare the Android project without assembling an APK. The combined app
uses the application ID `com.theboisclub.pokemonred.johtounova` and
keeps its own private storage. Back up its data before replacing builds.

Pinned Gradle dependencies resolve normally during assembly. Static
package verification checks the APK signature, 16K alignment, ABI,
application ID, embedded `game.love` bytes and library exclusions.
Installation, touch layout, audio and gameplay on a physical Android
device remain unverified.

## Checking a combined build

Use an isolated [muted OrbStack guest](heartgold-orbstack.md) with
read-only `HEARTGOLD_ROM` and `BLACK_ROM` and disposable copies of one
HeartGold save (`slot*.lua`) and one Black save (`slot*.lua`):

```sh
HEARTGOLD_ROM="/absolute/path/to/HeartGold.nds" \
BLACK_ROM="/absolute/path/to/Black.nds" \
bash scripts/heartgold-orb/johto-unova-test.sh \
  dist/Johto-Unova /path/to/hg-slot1.lua /path/to/black-slot1.lua
```

This guest check covers HeartGold and Black. It imports both cartridges
into a throwaway profile, boots HeartGold, switches to Black and returns
to HeartGold while checking save isolation. For White, follow the
[developer guide](johto-unova-development.md#choose-a-focused-check) to
check the launcher, import and game with a separate White cartridge.
