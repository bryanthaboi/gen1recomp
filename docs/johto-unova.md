# HeartGold and Black

[HeartGold](heartgold.md) and [Black](black.md) share the launcher,
display settings and controls. Each has its own slots, screen layout and
imported archives. The Lua version of Black is incomplete. See the
[verified route](black-testing.md#lua-verification-on-29-december-2026)
before starting an adventure.

In **Mods**, select **HeartGold** or **Black** to set which mods run
in each game. Both support [API 3](mod-api-ds.md) with different battle
and save features. The [DS Step Journal](../mods/examples/example_ds_journal/)
works with both games.

## Portable Lua builds

Run either command from the checkout with Python 3 and Git. Choose the
combined name for the two-game package. Both archives include the Lua
sources and ROM manifests, with no Black game binary, ROM or save.

```sh
python3 scripts/build_johto_unova.py --lua-only
python3 scripts/build_black.py --lua-only
```

Open `dist/Johto-Unova-Lua/Johto-Unova.love` or
`dist/Black-Unova-Lua/Black-Unova.love` in LÖVE 11.5.
Choose each game and import your cartridge as described in its guide.
Keep the archive closed when rebuilding it or specify a fresh directory
with `--output`. The Lua archives omit the compatibility backend.

## Android Lua package

Build the combined Lua archive first. With JDK 17, `ANDROID_HOME`, SDK 36,
Build Tools 36.0.0, NDK 28.2.13676358 and the cached build dependencies,
run `python3 scripts/build_johto_unova_android.py --lua-only`.
Use `--stage-only` to prepare the Android project without assembling an APK.
The default output directory is `dist/android/johto-unova-lua/`.
This build uses the same Android application ID as the combined package.
Back up its private data before changing versions.

The debug APK built with Android Gradle plugin 8.9.2 using the Lua files
from `0988e603`. Static checks passed for the signature, alignment, ABI,
application ID, embedded archive and library contents. Installation and
gameplay on an Android device remain unverified.

## Earlier combined compatibility builds

The following instructions concern packages that include the separate
compiled runtime. For current desktop builds choose `--black-compat`
explicitly to use cartridge saves. See [save compatibility](black.md#saves-and-upgrades)
before changing modes.

### Playing on Android

Use **Gen1Recomp HG + Black** on an ARM64 phone with Android 9 or later.
The test APK installs separately from the HeartGold app. The combined app's ID is
`com.theboisclub.pokemonred.johtounova`. Updates signed with the same
test key can be installed over the combined app to retain its data.

1. Select **Games → HeartGold** and choose the US 128 MiB HeartGold
   `.nds` file from Downloads. Tap the HeartGold cartridge once the import
   finishes. In the field, tap Start and save before leaving.
2. Select **Games → Black** and choose the 256 MiB English USA/Europe
   Black `.nds`. Tap the Black cartridge. Leave it open during first-time
   preparation. A temporary copy survives a restart and is removed after
   the game starts. **Keep copy** stores an extra copy for later imports.
3. Use **Settings** above the Black title menu or the Android Back button
   for RECOMP. Tap **Import .sav** to add a raw 512 KiB cartridge save as
   a new slot. **Export** copies the last completed save. Save in the
   field before leaving the game.

To check the Move Reminder and Move Deleter, import a copy of a save
from the Move Family house in Mistralton City. Bring a Heart Scale and
a Pokémon missing a move it can relearn. See the [playtest notes](black-testing.md)
for the expected results.

### Playing on Apple silicon

Install LÖVE 11.5 in Applications. Unzip
`dist/Johto-Unova-osx-arm64.zip` and keep the whole
folder together. Use **Open Launcher.command** to choose a game. Import
the two cartridges as prompted. An older HeartGold cache needs one
re-import for the new map and event tables. This build uses the usual
desktop profile. Make a backup before using an older release.

### Building and checking both packages

Start from this checkout on an Apple silicon Mac. Follow the
[Black build prerequisites](black.md#build-the-compatibility-runtime), then run these
commands in the repository root.

```sh
python3 scripts/build_black.py
python3 scripts/build_johto_unova.py
```

The first command builds the native Black runtime and packages the Lua
sources for both games. The second copies this archive into
`dist/Johto-Unova/` and creates the portable Mac ZIP. When only Lua has
changed, use `python3 scripts/build_black.py --package-only` for the
first step.

For Android, set `JAVA_HOME` to a JDK 17 installation and `ANDROID_HOME`
to the Android SDK. Install platform 36, Build Tools 36.0.0, NDK
28.2.13676358, Ninja and CMake 3.22 or later. Run the following once to
download the SDL source and Gradle dependencies.

```sh
python3 scripts/build_johto_unova_android.py --fetch
```

Omit `--fetch` for subsequent offline builds. The signed test APK defaults to
`dist/android/johto-unova/Gen1Recomp-HeartGold-Black-arm64.apk`.
Use `--output dist/testing/johto-unova.apk` to keep an earlier APK.
For shader preset conversion, provide the existing Android shader bridge
or set `SHADERFX_BRIDGE_ANDROID_DIR` to a directory containing
`arm64-v8a/liblibrashader_bridge.so`. Set `SHADERFX_BRIDGE_REQUIRED=1`
to require it.

The builder checks the package signature, alignment, worker dependencies,
ABI and exact embedded game archive. To test the worker with Android's
C library, use a static link of the same ARM64 objects inside a muted
OrbStack guest. The Linux client library talks to that process through
the same socket protocol. The guest simulates the file picker.

Build the [OrbStack test image](heartgold-orbstack.md) first.
Set `HEARTGOLD_ROM` and `BLACK_ROM` to the original cartridge files,
`HG_SLOT` to a copy of the HeartGold Fog Badge save facing Morty and
`BW_SLOT` to a copy of a raw 512 KiB Black save inside the Move Family house.
Both checkpoints need a free tile to the south for the step counter check.

```sh
bash scripts/heartgold-orb/black-build.sh
build=.build/ds-game/android
cmake --build "$build/core" --target guest_worker
mkdir -p "$build/check"
cp "$build/core/black-core" .build/black-full/orb-host/runtime/libblack.so "$build/check/"
JOHTO_TEST_MODS=1 JOHTO_TEST_PICKER=1 bash scripts/heartgold-orb/johto-unova-test.sh \
  dist/Johto-Unova "$build/check" "$HG_SLOT" "$BW_SLOT"
```

The full round trip imports both games into an empty guest profile,
declines keeping Black's ROM, loads HeartGold, switches display layout,
saves, boots Black, enters the Move Family house and reloads HeartGold.
The test compares the saved HeartGold bytes across the switch.
`JOHTO_TEST_MODS=1` installs DS Step Journal in the guest profile and
checks its HUD, map entries and one step south in each game. Omit that
flag to check the same round trip without mods. `JOHTO_TEST_PICKER=1`
exercises the simulated Android file picker.
See the [playtest notes](black-testing.md) for individual scenarios.
