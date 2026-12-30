# Pokémon White | Unova

## Start White

Open **Games → White** and import your own untrimmed English USA/Europe
White cartridge. The launcher checks the 256 MiB file, game code `IRAO`
and SHA-1 `bc696a0dfb448c7b3a8a206f0f8214411a039208`. The desktop
[package](johto-unova.md) includes `Play White.command`. It accepts a
`WHITE_ROM` path on first use. To launch from the source directory, run

```sh
love . --game=white --rom="/absolute/path/to/White.nds"
```

Once the import completes, use `love . --game=white` or the White shortcut.
If the launcher reports an incomplete cache, re-import White. It checks all
151 required archives under `white/` independently of any Black import.

## Play and save

Use the arrow keys to walk, **Z** to confirm, **X** to cancel and **Esc**
to open the field menu. **F6** switches between one screen and two. In
dual-screen mode, tap the upper screen to walk or the lower one to open
the menu.

Save from the field menu or press **F1** while standing still. **F2**
reloads the active slot. Choose **Options → Launcher** to leave and
**Continue** on White's title screen to resume. White stores adventures
under `saves/white/`. Black has separate slots. Both games use the same
Gen 5 audio and screen layout preferences.

Cartridge `.sav` import and export, **Edit save** and BOX work as they do
for [Black](black.md#saves-and-upgrades). White takes only White's `.sav`
files, and White Forest's residents, items and expected species travel with
them. A Pokémon moved between Black and White through BOX or a trade keeps
the game it came from. An exported save loads in the original White, and
the file that game writes imports without a byte changed. PKHeX opens
exported saves with good checksums.

The [Trainer Card and Badges](black.md#trainer-card-and-badges) have White's
colors and leaders, and the Pokédex shows where Pokémon live in White.

White uses its own encounter tables and story choices. Opelucid City is
the old stone town instead of Black's modern one, indoors and out, and
Mistralton City and Driftveil City's market use White's own maps. Iris leads the
Opelucid Gym, Thundurus roams Unova and Zekrom appears in the castle.
Route 14 and Route 15 lead to White Forest. Its residents determine the
wild Pokémon, daily items and research request. A catch records its date
and location for the researcher. Visiting the forest unlocks it for Fly.

## What the checks cover

- All three starters went through the rival battles and a Route 1 catch,
  save and Continue. The longer Snivy route uses a fixed winter date,
  menu inputs and an isolated in-memory save. The campaign driver boosts
  HP and restores PP in battle to test progression independently of luck.
- That route earned eight badges, beat the Elite Four, caught Zekrom,
  defeated N and Ghetsis and reloaded the automatic save after the first
  ending. The extended route checks the National Pokédex, Route 11,
  the League rematches, the Champion, second credits and Hall of Fame.
- Separate field checks cover both White Forest gates and buildings, Fly,
  Surf, a wild catch, the researcher, daily resets and roaming Thundurus.
- The paired cartridge comparison checks 427 zones, 886 warp references,
  112 encounter tables, 498 trainer teams and 2,064 local script entries.
  The encounter archives differ in 29 areas. The tests also check the
  edition-specific Town Map landing, four daily outbreak differences and
  26 species with different Pokédex habitat maps.
- Both editions pass strict validation with zero outstanding diagnostics.
  The scan follows branches and common events, checks dynamic trainers
  against their rosters and checks four Musical scripts. The Battle Subway
  handles 14 entries directly. The comparison fails on any diagnostic in
  either game.

Separate playtests exercise the ferries, Unity Tower, the Battle Subway,
Musicals, Passerby Analytics HQ, the Entralink and event Pokémon.
[Local cards](black-entralink.md) supply offline contacts. The
[Union Room](union-room.md) offers trades and battles over the relay.
The Global Terminal uses the port's own service, and so does the weekend
[Battle Competition](black.md#battle-competition) on the main menu. Wireless missions,
live Nintendo WFC and DS Download Play remain unavailable. A clean static
scan cannot establish every optional event, timing or hardware behavior.

## Reproduce the checks

Set `WHITE_ROM` to the cartridge path. Set `BLACK_ROM` too for the paired
comparison. These commands run from the source directory.

```sh
luajit tests/engine/white_launcher_test.lua
luajit tests/gen5/test_white_import.lua
luajit tests/gen5/test_white_persistence.lua
luajit tests/gen5/test_white_cartridge_files.lua
luajit tests/gen5/test_white_box.lua
luajit tests/gen5/test_white_save_editor.lua
luajit tests/gen5/test_white_story.lua
luajit tests/gen5/test_white_route.lua
luajit tests/gen5/test_white_rewards.lua
luajit tests/gen5/test_white_final_battle.lua
UNOVA_POSTGAME=1 luajit tests/gen5/test_white_progress.lua
luajit tests/gen5/test_white_coverage.lua
luajit tests/gen5/test_bw_link_scripts.lua
luajit tests/gen5/test_bw_city_activities.lua
luajit tests/gen5/test_bw_connections.lua
luajit tools/black/validate.lua --all --strict
luajit tools/black/validate.lua --white --all --strict
```

For a real LÖVE session with a disposable profile, use

```sh
POKEPORT_BACKGROUND=1 POKEPORT_VERSION=white \
POKEPORT_IDENTITY="white-test-$(date +%s)" \
POKEPORT_DRIVER="$PWD/tests/drivers/black_smoke.lua" \
love . --game=white --rom="$WHITE_ROM" --no-sync
```

The smoke test checks drawing, streamed audio with muted output, touch,
saving, launcher return and Continue. The shared driver gets the edition
from `POKEPORT_VERSION`. See [development notes](johto-unova-development.md)
for the import and session entry points.
