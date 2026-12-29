# HeartGold, SoulSilver and Black

[HeartGold](heartgold.md), [SoulSilver](soulsilver.md) and [Black](black.md)
share the launcher, display settings and controls. Each has its own save
slots and imported cartridge archives. Black's campaign is still in
progress; see the [playtest notes](black-testing.md) for verified
progression before starting an adventure.

In **Mods**, select **HeartGold**, **SoulSilver** or **Black** to choose which mods run
in each game. All three support [API 3](mod-api-ds.md) with different battle
and save capabilities. The [DS Step Journal](../mods/examples/example_ds_journal/)
works in all three games.

## Portable desktop builds

Run either command from the repository root with Python 3 and Git. Both
packages contain the portable game archive, launcher commands and ROM
manifests, with no ROM, save or platform-specific game binary included.

```sh
python3 scripts/build_black.py
python3 scripts/build_johto_unova.py
```

* `build_black.py [--output DIR] [--zip]` writes
  `dist/Black-Unova/Black-Unova.love` and desktop launcher scripts.
* `build_johto_unova.py [--output DIR]` writes
  `dist/Johto-Unova/Johto-Unova.love` and desktop launcher scripts with
  all three DS games ready in the launcher.
* For a standalone `.love` archive with a listing file, run
  `bash scripts/pack_love.sh --output FILE --listing FILE`.

Install LÖVE 11.5, then open `Open Launcher.command` or open
`dist/Johto-Unova/Johto-Unova.love` / `dist/Black-Unova/Black-Unova.love`
with LÖVE 11.5. Choose the game under **Games** and
import each untrimmed `.nds` cartridge as prompted. Keep the archive
closed when rebuilding, or pass `--output` with a fresh directory.
Desktop packages use the usual desktop profile; back up your saves
before changing builds.

## Android package

Build the combined desktop archive first with
`python3 scripts/build_johto_unova.py`. With JDK 17, `ANDROID_HOME`,
Android SDK platform 36, Build Tools 36.0.0 and NDK `28.2.13676358`,
run:

```sh
ANDROID_HOME=/path/to/android-sdk python3 scripts/build_johto_unova_android.py
```

The signed debug APK defaults to
`dist/android/johto-unova/Gen1Recomp-HeartGold-Black-arm64.apk`. Pass
`--build DIR` to choose a different combined build directory or
`--output FILE` to write to another APK path. Use `--stage-only` to
prepare the Android project without assembling an APK. The combined app
uses the application ID `com.theboisclub.pokemonred.johtounova` and
keeps its own private storage; back up its data before replacing builds.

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

The guest imports both cartridges into a throwaway profile, boots
HeartGold, switches to Black, and returns to HeartGold while checking
save isolation. See the [playtest notes](black-testing.md) and
[developer guide](johto-unova-development.md) for focused checks.
