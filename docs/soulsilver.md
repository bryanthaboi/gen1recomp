# SoulSilver

Choose **Games → SoulSilver** in the launcher and select your untrimmed
128 MiB `.nds` file. It can be the US or the European English version (Rev 10).
Importing a US copy has not been tested yet. Press the cartridge when import finishes.
HeartGold is optional. From a checkout with LÖVE 11.5 you can also run

```sh
love . --game=soulsilver --rom="/path/to/SoulSilver.nds"
love . --game=ss
love . --game=ss --slot=2
```

The first command imports the cartridge. The second launches the imported
game. The third selects SoulSilver slot 2 without changing HeartGold's slot.
Two cartridges are accepted, both with game code `IPGE`: the US release
(SHA-1 `f8dc38ea20c17541a43b58c5e6d18c1732c7e582`) and the European English
one (`27a25c23aa1c0ecabe48a30a004b96c9dbc97730`). A successful import writes
277 files under `soulsilver/data/generated/nds` in your LÖVE profile.
If the launcher reports an incomplete cache, import the same cartridge
again. Your save slots live separately under `saves/soulsilver/slot*.lua`.

## Playing

Save from the field menu before quitting. Open **Esc → Options → Controls**
to change button bindings.

| Shortcut | Action |
| --- | --- |
| Arrows or WASD | Walk or move the cursor |
| Z, Return or Space | Talk or confirm |
| X or Backspace | Cancel, speed through text or hold to run with the shoes |
| Esc or keypad Enter | Start, including the field menu |
| Tab or either Shift | Select, which switches views in menus and offers Save & Quit in the field |
| Q / E or left / right Ctrl | DS L / R |
| **1** / **0** or right / left trigger | Raise / lower game speed, including during the opening and intro |
| **3** or controller Select + B | Cycle field tilt |
| **4** | Cycle field zoom |
| **−** / **=** or **+**, or mouse wheel | Zoom out / in |
| **F3** | Toggle the frame profiler |
| **F6** | Switch between one screen and two |
| **Y** / **U** or controller **Y** / **R + Y** | Use the first / second registered item |
| **C** or controller **X** | DS X: the field menu, and screens such as the Pokédex |
| Hold Select + Down on the title | Microphone test |
| Hold Select + X (controller B) + Up on the title | Open the save deletion prompts |

Press **1** once at normal speed for 2×, then **0** to return to 1×.
Further presses of **1** cycle through higher speeds. The current speed
briefly appears on the upper screen. The keypad works too. Scenes timed
to music stay at normal speed. On a Mac, use **fn** with the function
keys if they control system features.

On touch devices, the **•••** bar has **Item 1**, **Item 2**, **Speed**,
**Tilt**, **Zoom** and **Screens**. Those buttons keep working if you rebind the
corresponding keys.

If the app stops responding, holding Esc + Return, left Alt + F4, or
controller Start + Back for five seconds forces it to quit. Unsaved
progress will be lost.

See the [HeartGold controls](heartgold.md#keys-and-buttons) and
[save recovery guide](heartgold.md#saves) for the shared controls and
recovery prompts. For SoulSilver, the old single save is
`save_soulsilver.lua`.

After importing the ROM, choose **Import** on SoulSilver’s save card to
load an English 512 KB SoulSilver `.sav` into a new slot. Choose **Export**
on a slot to write a cartridge save. If the newest copy is damaged, the
launcher tries the previous copy and tells you when it uses it. HeartGold
saves belong on the HeartGold tab. The [same export restrictions and save editor](heartgold.md#saves)
apply to both editions.

The story takes you from New Bark Town through eight Johto badges, the
Pokémon League, eight Kanto badges and Red on Mt. Silver. The two
editions share the field and battle engines and 496 open maps.

| Milestone | SoulSilver | HeartGold |
| --- | --- | --- |
| Goldenrod Radio Tower | Silver Wing | Rainbow Wing |
| Kimono Girls | Tidal Bell | Clear Bell |
| Before the League | Lugia, level 45 at the Whirl Islands | Ho-Oh, level 45 at Bell Tower |
| Pewter City | Rainbow Wing for level 70 Ho-Oh | Silver Wing for level 70 Lugia |
| Kanto roamer | Latios | Latias |
| Enigma Stone event | Latias | Latios |
| Embedded Tower after Red | Red Orb and Groudon | Blue Orb and Kyogre |

For the Jade Orb, bring Oak Groudon from SoulSilver and Kyogre from
HeartGold. The game tracks their origin across trades.

In **Mods**, enable [API 3 mods](mod-api-ds.md) that list `soulsilver`
or `gen4`. Music and sound effect levels, active saves and mod storage
are separate for each edition. The two Johto games share the screen layout.

## Verification

Run the Gen 4 suites with both cartridge paths set. Shared Johto tests use
SoulSilver when `SOULSILVER_ROM` is set and HeartGold otherwise.

```sh
export SOULSILVER_ROM="/path/to/SoulSilver.nds"
export HEARTGOLD_ROM="/path/to/HeartGold.nds"
luajit tests/run_gen4.lua
luajit tests/run_engine.lua
luajit tests/run_modkit.lua
```

Use a new destination directory to play the story from New Game through
Red with all three starters at 08:00, 12:00 and 21:00. The driver uses
game inputs and controlled battle and encounter rolls. It saves and
continues between phases, checking that earlier saves remain unchanged.

```sh
HGSS_GAME=soulsilver bash scripts/heartgold-orb/route_matrix.sh /tmp/soulsilver-route
```

For a single run, set `HEARTGOLD_STARTERS=155 HEARTGOLD_CLOCKS=12:00`.
To test the two postgame towers from that run, use

```sh
HGSS_GAME=soulsilver HEARTGOLD_STARTERS=155 HEARTGOLD_CLOCKS=12:00 \
  HEARTGOLD_SEED=/tmp/soulsilver-route/155-1200/p \
  bash scripts/heartgold-orb/route_matrix.sh /tmp/soulsilver-towers \
  choice orb chuckgate route47 route48 embedded belltower hooh
```

All nine SoulSilver runs completed 116 phases each and returned to New
Bark Town after Red with 16 badges. A HeartGold run with Cyndaquil at
noon reached the same point. The packaged game loaded and saved both
finished adventures in one isolated profile, keeping Lugia and Ho-Oh
with their respective trainers.

The route runs without graphics or sound. Gift tests supply a fixed event
catalog locally. Live distributions depend on the server. Both editions
have the same [port limitations](heartgold.md#how-this-port-differs).
The field audit found the same seven unimplemented script commands on
open maps in both games. Individual visuals, timing and audio can differ
from a DS.
