# Pokémon Black | Unova

Black is incomplete. All three starters have passed automated checks
through both rival battles, the Route 1 catching lesson, a catch, a field
save and Continue. A Snivy run also earned the first Gym badge,
used Cut in the Dreamyard and saved and reloaded after receiving the
C-Gear. An unsupported event blocks progress into Route 3 in this build.
See the [playtest notes](black-testing.md) for what each run covered.
A complete story run, both credits sequences and postgame progression
remain unverified.

## Build from source

Run LÖVE 11.5 in the checkout. Choose **Games → Black**, select your
untrimmed 256 MiB English USA/Europe IRBO `.nds` file and press the
cartridge after import. The [manifest](../tools/rom_manifest_black.json)
identifies the supported revision.

```sh
love . --game=black --rom="/path/to/Black.nds"
# Once imported
love . --game=black
```

Use `love . --launcher --game=black` to open the launcher on Black.
Select **Black** in **Mods** to enable [compatible API 3 mods](mod-api-ds.md).
For package availability see [the build guide](johto-unova.md).
The automated LÖVE checks ran in an isolated Linux guest. Device-specific
touch, audio and graphics still need testing on each target.

## Lua controls

| Action | Default control |
|---|---|
| Walk | Arrows, WASD or tap the field |
| Confirm or interact | Z, Enter or Space |
| Cancel | X or Backspace |
| Open the field menu | Esc |
| Open RECOMP from the menu or Options | Tab |
| Switch between single and stacked screens | F6 |
| Adjust speed | 0 and 1 |
| Adjust field zoom | Scroll, − and +, or 4 to cycle |
| Save or reload while idle in the field | F1 or F2 |

Save before leaving through **Options → Launcher**. At the title, use
Cancel to return to the launcher. Each DS game remembers its own screen layout.

## Saves and upgrades

Back up `saves/black/`, any `save_black.lua` and `options.lua` with their
temporary and backup copies before changing builds. Keep them private.
The default [save root](heartgold.md#save-sync) is shared with HeartGold.
The two games keep separate slots.

* Lua uses the active `saves/black/slotN.lua`. The DS games ignore the
  `--slot` shortcut flag. An older single-file
  `save_black.lua` may still be active before slot registration. A valid
  schema 1 adventure upgrades in memory. New saves use schema 2.
* Save from the field menu or stop moving and press **F1**. **F2**
  discards unsaved changes and reloads the active adventure. Confirming
  New Game over a valid adventure allows the next save to replace it.
* Continue checks the main file, `.tmp` and `.bak` in order. A valid
  fallback can open without overwriting the damaged file. A newer save
  format, an unreadable copy or a slot with no valid copy can prevent
  loading and saving. If the title refuses a slot, press Cancel to go
  back. Keep every copy until you have a verified backup.
* Raw 512 KiB `.sav` files and Lua slots are separate formats. Lua refuses
  cartridge save drops and F3 export. Re-importing the ROM cannot convert a
  save. Preserve any `saves/black/full/` and `saves/black/partner/` directories
  from an earlier package.

## If Black won't start

An older cache can carry the same `rom-cache-v4-black` marker while missing
required archives. Re-import the original ROM from the launcher if the
cache is missing, incomplete or damaged. The launcher checks the files in
`black/data/generated/nds/` under the active profile. A fresh import also
adds two optional Battle Subway archives. Older Lua caches with every
required file can still boot without these. Keep the saves above
when replacing game data. If a runtime error appears, check whether you
started an old package or added `--black-compat` to your shortcut.

## Compatibility mode

Use `love . --game=black --black-compat` only with a matching separately
built runtime and a verified import. This explicitly selects the older
compiled session and its cartridge saves. A missing runtime stops that
session. Neither mode silently switches to the other.

<details>
<summary>Older compatibility packages, controls, transfers and build instructions</summary>

Everything below describes the older runtime. Package shortcuts from
older releases can differ from this checkout. For a current launcher
use `--black-compat` explicitly.

## HeartGold and Black on Android

The [combined build](johto-unova.md) installs as **Gen1Recomp HG + Black**.
Choose **Games → Black**, select the 256 MiB English Black `.nds` in
Downloads and tap the Black cartridge. The first launch prepares the game data.
You can decline **Keep copy**. That option is for future re-imports.

At **New Game** or **Continue**, tap **Import .sav** above the game to
add a 512 KiB cartridge save as a separate slot. Tap **Export** to copy
the current completed save to a folder you choose. To change speed,
zoom, audio or screens, tap **Settings** or press Android **Back**.
Save in the field menu before returning to the launcher.

## Launch on Apple silicon

1. Keep `Black-Unova.love` and the `black-runtime` folder together. Install
   LÖVE 11.5 in Applications or set `LOVE_BIN` to its executable.
2. Open **Open Launcher.command** in the package, then select **Games → Black**.
   Import the original English USA/Europe IRBO dump as an untrimmed 256 MiB
   `.nds` file. The [manifest](../tools/rom_manifest_black.json) identifies the
   supported revision. Keep the ROM available through the first launch.
3. Click the Black cartridge. Preparing the game data on the first run takes
   longer than subsequent launches. **Play Black.command** starts the game
   directly once imported. The title menu offers **New Game** or **Continue**.

**Play Black - Dual Screen.command** starts this session on two screens
even if you usually play on one. Your saved layout is unchanged until
you select a different setting in the game.

## If compatibility mode won't start

The launcher needs both the cartridge data and a compatible runtime.
If the runtime is missing, Black can't start. Importing the cartridge
again won't install the runtime.

* **Mac package** — Extract the complete `Black-Unova` or `Johto-Unova`
  folder. Keep `black-runtime` beside the `.love` file and open
  **Open Launcher.command** in that folder.
* **Source checkout** — [Build the runtime](#build-the-compatibility-runtime) in the
  checkout you're launching, then restart LÖVE. Each worktree has its
  own build directory.
* **Android** — Use the [combined ARM64 package](johto-unova.md#playing-on-android),
  which includes the native libraries.

## Controls

| Action | Default control |
|---|---|
| Walk or face a direction | Arrows, WASD, or tap a destination on the upper screen |
| Talk or examine | Z, Enter or Space, or tap the person or object |
| Cancel or use Running Shoes | X or Backspace |
| Touch the DS screen | Click or drag on the lower display |
| Open the field menu | Esc or C |
| DS X, Y, Start, Select, L and R | C, V, P, Tab, Q and E |
| RECOMP settings | F5, or tap RECOMP in the field menu or Options |
| Switch between stacked and single screens | F6 |
| Show the other screen in single-screen mode | F7 |
| Adjust speed | 0 and 1, or L2 and R2 |
| Change field zoom | Scroll, − and +, or 4 to cycle |
| Save or reload the active file in the field | F1 or F2 |
| Export the last completed save | F3 at the title menu or in the field |
| Connect a local donor when the Lab or Relocator is ready | F4 |
| Start local play or switch between players | F8 |
| Close Player 2 and keep playing as Player 1 | F9 twice |
| Return to the launcher | F10 twice during a game |
| Provide sound during Mic Test or Chatter | Hold M, or drop a short WAV file |

Use the game's **Options** for text speed, battle style and battle animations.
Press **Esc** or **C** and tap **RECOMP** at the bottom left of the lower
display. You can also tap the sixth row of **Options**, press **Tab** (DS
Select) on either menu, or open settings directly with **F5** (**fn + F5**
on keyboards that use the function keys for system controls).
The **Speed** page has separate settings for the overworld, battles and menus.
The same settings and order as HeartGold are available in Black. Tap
**More** for **Audio** and **Performance**. Tap **Unova** or press **Tab**
from the first RECOMP page to open the separate cartridge activities.
Stand still in the field and press **F5** for events and C-Gear activities.
Changes apply immediately and are saved separately from your adventure.
Play at 1× and default zoom for reference timing.
Tap-to-walk uses the live field camera and the game's own movement rules.
Manual input cancels the route. Use directional controls for timing puzzles.
From **Controls** you can also remap the DS buttons. On a controller the
default DS Start is a click on the right stick.

The virtual microphone is silent until you give it input. Hold **M**
while the game is listening to simulate blowing into the microphone.
For a custom sound, drop an uncompressed 16-bit PCM `.wav` file during
**Mic Test** or while standing in the field before using Chatter. Use
mono or stereo, 8–48 kHz, up to 1 MiB. The game receives up to the first
five seconds and may record a shorter sample. This uses no Mac microphone.

## Single-screen play

Press **F6** or choose **Screens** in RECOMP. Black follows the active
part of the game, including the naming keyboard, gift box, field menu,
Pokédex, battles and saving. Press **F7** to inspect the other LCD.
Press it again to return. A new menu or prompt normally restores the
automatic view.

When a cutscene spans both displays, such as N's Castle rising or the
credits rolling, a centered column preserves the complete scene. The
picture returns to full width for scenes that use just one LCD.

* Tap the world to walk or talk. The **X** button opens the field menu.
  Once you have the **C-Gear**, tap its button to show it and **Back** to
  return to the field.
* In the Bag and party summary, tap **Details** or **Info** to read the
  full upper screen. Tap the picture to return to the controls.
* In single battles, **Fight** spans the screen above **Bag**, **Run** and
  **Pokémon**. Tap **Fight** for the move grid, then the blue arrow or the
  battlefield to go back. **Bag** and **Pokémon** open full-screen menus.
  Battles with more Pokémon keep the four commands on one row so you can
  see whose turn it is. Target selection uses the full touch screen.
* At Continue, use the arrows beside the card to change saves. The C-Gear
  questions accept taps directly on the answers.
* Tap a row in the registered shortcut list, shop, PC or conversation to
  move the cursor and confirm. Taps outside the active list are ignored.
* In IR Trade, swipe between your party and the PC. Tap the two-Pokémon
  preview beside the offer to expand it. Tap again to return.
* In the Vs. Recorder, choose **Battle Videos → My Video**. Tap the
  green triangle to play. The controls under the battle let you move
  between turns or stop playback.
* On the PC, choose **Records** to see your first clear and Hall of Fame
  teams. Select a Pokémon, then use the small team view to change members.
  In the PC manual, tap **Image** for the illustration and tap to return.
* At the Pokémon Center globe, choose **See list** to open Geonet. Drag
  the globe to turn it. Tap the instructions to see the full location
  record, then tap to return. **Register** uses **Prev** and **Next**
  to page through locations. The game makes registration permanent
  after confirmation.
* At the Move Reminder, use the arrows to scroll through moves. Tap **i**
  to see your Pokémon's current moves, then tap to return.
* When writing Mail, tap a blank, then use the word groups or alphabet.
  Tap the sentence above the word list for the full instructions.
* From **Mystery Gift**, select **Check the Card Album**. Tap a direction
  toward the card you want, then tap it again or choose **View**. Tap
  the card to play its animation. **Back** returns to the grid.
* In the Union Room, **Draw** uses the full canvas. For **Spin Trade**,
  choose an Egg, then trace circles on the swirling pad at the bottom
  right. Use **F8** to switch between the two players.

## Saves and event cards

Save through the field menu or press **F1** while standing still in the
field. Wait for save completion. **F2** discards your unsaved changes and
continues from the active slot. Older Lua saves remain on disk and cannot
be loaded as cartridge saves.

* To use an existing Black save, drop a raw 512 KiB `.sav` on the **New Game**
  or **Continue** menu. Import copies the file to a new slot. On Continue,
  use Left or Right to switch slots. Emulator save states are unsupported.
* Press **F3** to export the last saved adventure. Within the LÖVE save
  directory, look under `saves/black/full/saves/exports/`. Keep a copy
  before exchanging a save between devices. The raw `.sav` excludes
  [mod data](mod-api-ds.md#persistence), which stays in the local profile.
* To add an event card you own, drop a Gen 5 `.pgf` file (204 bytes) while
  standing still in the field. Read the result and save after a successful
  import. The game handles gift pickup and redemption.
* For an optional offline event, stand still in the field and open
  **F5 → Unova → Local Events**. Select a card, confirm **Yes**, save, then enter
  a Pokémon Center. Speak to the deliveryman. Leave a space in your party
  for a Pokémon. You can receive each card once per save.

The local cards are generated by this port and identified as local in the
album. They give access to in-game events without claiming an original
distribution. They do not set story flags. To keep a save restricted to
the original cartridge and your own cards, skip this menu.

| Card | Where to use it |
|---|---|
| Liberty Pass | Show it at Liberty Pier in Castelia City to board the boat to Liberty Garden. |
| Celebi | Bring Celebi to the boy in the GAME FREAK building on Castelia Street. |
| Raikou, Entei or Suicune | Take one to Lostlorn Forest, north of Route 16. |
| Keldeo | Take Keldeo and the three swordsmen to the Moor of Icirrus. |
| Meloetta | Visit the café on Narrow Street in Castelia City with Meloetta. |
| Genesect | Visit the P2 Laboratory with Genesect. |
| Shaymin | Show Shaymin to the woman in Lacunosa Town. |
| Thundurus | Bring Thundurus and the Tornadus you caught in Black to the Abundant Shrine on Route 14 to encounter Landorus. |

Tap **More** at the bottom of **Local Events** to reach the last
cards. Thundurus is an optional local stand-in for a trade from White.
The shrine still checks your party, and you must battle Landorus yourself.

After obtaining the C-Gear, **F5 → Unova → Dream World** opens an optional local
matching game. Invite visitors to the Entree Forest or send Berries to
the Entralink. See the [Dream World guide](black-dream.md) for pickup
instructions, prerequisites and differences from the former web service.

The [local transfer guide](black-transfer.md) describes the Relocator and
the postgame Poké Transfer Lab. The game receives an explicitly selected
copy from a local file and leaves the source unchanged.

The full profile lives under `saves/black/full/`. It contains the session
log and the game's save files. The extracted cartridge lives separately in
`gen5/black/extract/`. Use one running instance per profile.

## Two players on one Mac

1. Save your game. From the field or the title menu, choose **F5 → Unova → Local
   Play** or press **F8**. A second Black game opens using its own profile.
   Start a new game, continue, or import a different save at its title menu.
2. Press **F8** to switch control, both screens and audio between players.
   Both games keep running while you play. They share the extracted
   cartridge data and communicate directly inside the application.
3. For a trade or battle, take **each** player upstairs at a Pokémon Center.
   Talk to the Union Room receptionist. Approach the other player in the
   room. Switch to the other player to answer prompts. For a battle, step
   on opposing sides of the Colosseum floor.
4. Leave the activity on both games. Save both adventures. Press **F9**
   twice to close Player 2. Returning to the launcher closes both games.

Player 2 saves and exports are under `saves/black/partner/`. A trade commits
both game saves. Keep backups. Quick save and reload are unavailable in link
rooms. This mode does not connect to external servers or nearby consoles.

For a field trade, turn on the C-Gear in each game, choose **IR → Trade**
on each lower screen and follow the prompts. The two profiles act as a
pair of nearby cartridges. Switch with **F8** to show each Pokémon,
offer the trade and confirm it from both sides. Wait until both players
return to the field before closing the session.

For **IR → Feeling Check**, enter on both games. Follow the rhythm prompts
and hold the left contact during the two-thumb step. Add the right mouse
button or hold the mapped A button to simulate the second thumb. Use **F8**
to switch players.

For an **Xtransceiver** call, choose **IR → Friend Code** on both games
first. Return both players to the field with their C-Gears on. Have one
player open **Wireless → Xtransceiver**, select the other trainer and tap
**Call Friend(s)**. Switch players with **F8** and open the Xtransceiver
to answer. The game uses its **Audio Only** screen. Hold **A** or press
the talk pad to take a turn, then release it. Wait until the game hands
the mic back before speaking again. Use the virtual mic key **M** to
send a sound. This mode has no camera or physical microphone input.

## Scope

This package targets the supplied English Black release. Story and side
content use the game's normal prerequisites. Original servers, external
hardware, and official event distributions are outside the package. See
the [playtest notes](black-testing.md) for what has been verified.

## Build the compatibility runtime

Run `python3 scripts/build_black.py` from the repository root with Git,
authenticated GitHub CLI, a C/C++ toolchain, CMake, Ninja, Python 3.11+,
pkg-config and SDL3 development files installed. The first run downloads
the pinned source trees and build tools into `.build`. Supply `--sdl PREFIX`
if SDL3 is outside pkg-config's search path. The default destination is
`dist/Black-Unova/`. A build needs no cartridge. The launcher extracts data
locally at play time.

Run `love . --launcher --game=black --black-compat` from the checkout and click the Black cartridge.
The source launcher recognizes matching runtimes in `dist/Black-Unova/`
and [`dist/Johto-Unova/`](johto-unova.md#building-and-checking-both-packages).
If the interface has changed, rebuild and reopen the launcher. Packaged
`.love` files look for `black-runtime` beside the archive. When building
the desktop app with `bash scripts/build.sh mac`, build Black first so the
app can include the matching Apple silicon runtime.

* `--incremental` rebuilds an already configured core after adapter changes.
* `--package-only` repackages the built core with current Lua code.
* `--zip` includes the Mac launcher, runtime, notices and quick start in a
  portable archive beside the output directory. Supply the cartridge
  separately on first launch.
* `--optimize` configures the higher-memory optimized host build.
* `POKEPORT_BLACK_RUNTIME` can point at an absolute directory containing
  `black-core` and its matching client library for development.

The [build script](../scripts/build_black.py) pins both upstream revisions.
The adapter applies only to the local dependency checkouts. Runtime licenses
and revision information accompany the binaries.

</details>
