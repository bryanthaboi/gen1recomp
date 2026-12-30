# HeartGold

For the other Johto edition, see [SoulSilver](soulsilver.md).

This is a native Lua version of the US HeartGold. The whole story can be
played: Johto with its eight Badges, the Pokémon League, all of Kanto with its
eight Badges, and Red on Mt. Silver. The side features are there too, among
them the Pokéathlon, the Safari Zone, the Bug-Catching Contest, Voltorb Flip,
the Ruins of Alph and the legendary Pokémon. 496 maps are open.

To use [API 3 mods](mod-api-ds.md), select **HeartGold** in the launcher's
**Mods** tab. Only mods that explicitly target HeartGold can run here.

An automated run without pictures plays the story from New Game to Red.
Most screens and sounds were not compared side by side with a DS.

For players: [start and update](#start-and-update) · [saves](#saves) ·
[one or two screens](#choose-one-or-two-screens) · [touch](#touch) ·
[keys](#keys-and-buttons) · [settings](#settings) · [the story](#the-story) ·
[side features](#side-features) · [differences](#how-this-port-differs)

For developers: [architecture](#architecture) ·
[adding and changing](#add-or-change-something) · [verification](#verification)

## Start and update

Run the checkout with LÖVE 11.x. Under **Games → HeartGold**, choose or
drop the raw 128 MiB US `.nds` file and press the HeartGold cartridge. From the
project directory you can also run

```sh
love . --game=heartgold --rom="/path/to/HeartGold.nds"
```

Later launches only need `love . --game=heartgold`. Replace the dot with
the path of a packaged `.love` build to use that build instead.

The importer checks game code `IPKE` and SHA-1
`4fcded0e2713dc03929845de631d0932ea2b5a37`. The expanded private cache
uses about 98 MiB under `heartgold/data/generated/nds` in the active LÖVE
profile (`rom-cache-v6-heartgold`, 277 files). The port plays from this cache.
It needs no emulator.

### Update to a newer build

Start the newer build and choose **Continue**. Saves and settings live outside
the cache, so an update never touches them.

- **From a build with an older cache** (`rom-cache-v5-heartgold` or before):
  import your US ROM once more. If the launcher remembers the path of your ROM
  it offers to do so by itself.
- **If a file of the cache is missing or damaged**, the launcher blocks Play
  and asks you to import again. The card may say **No ROM imported** then. Your
  saves are still there.
- **Don't go back to an older build** with a save from a newer one. The older
  build treats newer maps as closed and refuses the save.

When building during play, give each preview its own filename. LÖVE
uses the open archive's file positions until you quit. Replacing it
mid-session can cause a “module not found” error when opening a menu.

```sh
bash scripts/pack_love.sh --output "$PWD/dist/HeartGold-Preview-$(date +%Y%m%d-%H%M%S).love"
```

## Saves

Save from the field menu (**Esc / Start → Save**) and choose **Continue** on
the next launch. Closing the window does not save. **Options → LAUNCHER** and
**Tab / Select** in the field ask to save first. As in the original, you can't
save during the Bug-Catching Contest or in the Safari Zone.

**Old saves continue.** What an older preview did not record yet starts at its
first value, or is worked out from the rest of the save. Pokémon from older
saves get a personality and a gender once, without a change to their stats.
Saves from before event flags were recorded only have their early story
guessed. Start a new game if you want to see the whole opening.

HeartGold keeps its own slots under `saves/heartgold/slot*.lua`, apart from the
launcher's cards for the other games. Each slot includes the data mods
save with your adventure. Back up `mod_storage/heartgold/` too if your mods
use [independent storage](mod-api-ds.md#persistence).

- **Several slots:** the title menu has **Continue**, **New Game** and
  **Launcher**. When more than one slot has files it adds **Change Save Slot**,
  which goes to the next one and remembers it in `options.lua`. **New Game**
  over a save that can be continued asks first.
- **Backups:** if the main file of a slot is missing, empty or can't be parsed,
  and a good `.tmp` or `.bak` file exists, the game restores that and says
  *Recovered backup save*. It first keeps the broken file as
  `slotN.lua.damaged`. If that copy fails, nothing is changed.
- **Refused saves:** a save from a newer format, from a place that isn't open or
  one that can't be read shows **SAVED GAME NOT OPENED** with the reason. The
  slot and its backup stay as they are. **New Game** from there uses a new
  slot.
- **The old single file** `save_heartgold.lua` moves to a free slot the first
  time. No other slot is overwritten. If that fails, the old file stays and the
  next launch tries again.

- **Cartridge saves:** **Import** on the launcher's save card takes a 512 KB `.sav` from a
  cartridge or an emulator and puts it in a new slot. **Export** on a slot writes one that the
  original can continue. If the newest copy in a `.sav` is damaged, the one before it is used, and
  the launcher says so.
- An export is refused while you are surfing, in a lift, a gym puzzle, the Safari Zone, the
  Bug-Catching Contest or a Frontier challenge. Walk outside, save again and then export.
- Not in an exported file: presents still waiting with the deliveryman, a saved Battle Video and
  the Battle Hall's records for each species. If the slot came from a `.sav`, what the port does
  not use, such as friend lists, stays as it was in that file.
- **Save editor:** **Edit save** on a slot opens your party, Boxes, Bag, Events, Map, Pokédex and
  Trainer. Limits follow the game's own rules, and **Save** waits until the game would accept the
  file. Events nobody has named show their number. Map draws the walking grid, not the 3D scenery.
  Your mods are loaded, so their Pokémon can be edited too.
  If you change your name, Trainer ID or Secret ID, the Pokémon you already own keep the old ones,
  so they look the same.
- The editor does not make a Pokémon look caught. In the originals a wild Pokémon's IVs, nature and
  shininess come from one number, so changing any of them is something legality checkers notice.

### Save Sync

Skip this section if you do not use Save Sync.

Early HeartGold previews (up to the Route 33 one) did not update the saved
timestamp after a save's first upload. Newer progress could stay invisible
while the status still showed **Ready**. Going online with the launcher or with
`--game=heartgold` syncs by itself, and HeartGold has no switch of its own. If
one of your devices still has such a build:

1. **Back up every linked device before opening the app.** With the app closed,
   copy `saves/heartgold/`, any `save_heartgold.lua` with its `.bak` and `.tmp`,
   and `options.lua` with its `.bak` from the save root below. Use a private
   local folder, because `options.lua` can hold Save Sync credentials. You don't
   need the ROM cache.
2. **Update every linked device before it goes online.** An old build that syncs
   can still overwrite progress. Do not unlink all devices: that can lose access
   to the account. `--no-sync` ([launch options](guides/launch-options.md))
   skips only the sync of a direct launch, not the launcher's.
3. **The first sync compares contents.** Each updated device ignores its old
   HeartGold timestamps once. Identical copies finish without a question. When
   two devices went apart, **SAVE SYNC** shows both saves with trainer, badges,
   playtime and Pokédex.
4. **Choose Keep both when unsure**, then look at both slots with **Change Save
   Slot**. Don't play on another device meanwhile. A save that was deleted on
   another device before the update can come back once. **New Game** over a
   synced slot replaces it on the other devices as well, as in Red.

| Platform | Save root (default identity `pokemon-love2d`) |
| --- | --- |
| macOS | `~/Library/Application Support/LOVE/pokemon-love2d/` |
| Linux | `~/.local/share/love/pokemon-love2d/` (Flatpak uses `~/.var/app/com.theboisclub.gen1recomp/data/love/pokemon-love2d/`) |
| Windows | `%APPDATA%\LOVE\pokemon-love2d\` |
| Portable mode | The folder holding `portable.txt` ([portable mode](guides/portable-mode.md), ignored on Flatpak) |

This protection was checked with offline automated tests only, not against a
live server or with several real devices.

## Choose one or two screens

HeartGold starts in single-screen mode, or in dual mode on an Android handheld
with two built-in displays. Press **F6** at the title, in
the field or during a battle to toggle the layout. You can also open
**Options → Video → Screens** in the field menu and choose **Dual** or **Single**.
HeartGold and SoulSilver share this setting. It saves immediately.

Dual mode stacks two 4:3 screens. Both scale together as you resize the
window. The **Faithful** resolution limit still applies if enabled.
Click or tap the lower screen to use the menu, answer questions or
enter a name. Tap the upper screen to walk. If the main field menu is
open, the same tap closes it and starts the walk. In battle the
field stays visible above the controls. Tap **Fight** once to see your
moves.

With one screen, the field and menus share the same area. Tap the
top-right corner for the menu. Press **Z** at the battle prompt to
show the commands. Screens that fill both displays of a DS, such as the Pokédex
and the summary, show one of them. **Select** or a tap on a free spot turns to
the other.

## Touch

### Tap to walk

Tap or click a place in the field and the player walks there, around
walls, people and railings. A frame marks the tile. Tap a person, an
item, a sign or furniture to walk up and use it, or a door, stairs or
exit mat to go through. You can also tap the ramp or the empty space
just beyond a room's exit. On a mat with an arrow, tap where it points.
Gold frames mark things to use. A tap on the
player is the **A** button. If there is no way, the player goes as near
as possible, but not down a ledge that can't be climbed again. Walks go
round tiles that set off a scene and never cross the holes in Ecruteak
Gym, unless you tap one. Tap a tree or the water again from beside it to
use a move there. Any button, message or battle ends the walk. So does a
tap on the lower screen's menu, once the current step is finished.

### On-screen buttons

Phones and tablets show the same buttons as the other games, plus **X** and
**Y**. **L** and
**R** appear where they do something: in the PC, when entering a name, and
with **L=A**. The **•••** key opens **ITEM 1**, **ITEM 2**, **SPEED**,
**TILT**, **ZOOM** and **SCREENS**. In
dual mode, buttons that would cover the lower screen are hidden. Held
upright that is all of them, so use taps there. With one screen the same
goes for battles, menus and the PC, and an answer or a list row always
comes before a button that lies over it. **Options → LAUNCHER** saves and
quits. **Options** also turns the buttons off and sets the
vibration and the key bar. The launcher's layout editor moves and resizes
them for both Johto games.

## Keys and buttons

| Default input | Action |
| --- | --- |
| Arrows or WASD | Walk or move the cursor |
| Z, Return or Space | Talk, confirm, finish the current page or advance |
| X or Backspace | Go back, speed up text or hold to run after getting the shoes |
| Esc, keypad Enter or Start | Open or close the field menu, jump to OK on the keyboard |
| Q and E or left and right Ctrl | L and R |
| Y and U (controller: Y, and R with Y) | Use the first and the second registered key item |
| C (controller: X) | The X button of the DS: open or close the field menu, and in the screens that use it, such as the Pokédex |
| Tab or Select in a screen | Other DS screen, or what the screen's own text says: memo in Voltorb Flip, large map on the Map Card |
| Tab or Select in the field | Ask to save and return to the launcher |
| 1 and 0 or the right and left triggers | Raise and lower game speed, including during the opening and intro |
| 3 (controller: Select + B) | Tilt the field camera: off, 15, 35 or 50 |
| 4, − and + | Cycle field zoom, zoom out or zoom in |
| F3 | Toggle the frame profiler |
| F6 | Switch between single and dual screens |
| Select + Down at the title | Microphone test |
| Select + X (controller B) + Up at the title | Open the save deletion prompts |

Either Shift key also works as Select. The number keys and keypad both
work for speed, tilt and zoom. On a controller, Select asks to leave when you
let go of it.

Register a key item from **Bag → Key Items**. Hold a direction to keep walking
through doors, gates and route boundaries. On stairs that would take you
straight back, release the direction before walking back. To talk to a following
Pokémon, briefly tap toward it and press **Z**. **X** returns from the Continue
menu to the title. In a double battle **Start**, or a tap on your HP boxes, shows
your HP as numbers.

Where the DS needs the stylus, a mouse, a finger or the keys work. For the keys
the port adds a cursor or a hand: arrows move it and **Z** holds. This is so in the
Pokéathlon, the stone panels of the Ruins of Alph, Ball Capsules, dress-up and
the signature.

## Settings

Press **Esc** or **Start** in the field and choose **Options**, which is
there from the start. **Exit** below it returns to the title screen without saving. It has the
groups of the other games, with HeartGold's own settings among them. A change
applies at once.

- **Speed** has the text speed and sets overworld, battle and menu speeds independently. **0**
  and **1** lower or raise all three together. Music, ambience, reward
  jingles, sound effects and Pokémon cries always play at 1×.
- **Extras** has **Tilt**, **Zoom** and **Void Fill**. Tilt leans the field camera by 15, 35
  or 50 degrees, and **3** cycles it. You, other people and items show as
  see-through black shapes behind buildings. Void Fill picks what lies past the edge of the
  outdoor map: **Fade** (the closest filler), **Water**, **Trees** or **Black**. Zoom changes the
  map camera while the menus and battle screen stay at their native size. Use **−** and **=** or the mouse wheel to zoom
  out and in. Press **4** to cycle zoom levels in the field.
- **Battle Options** has the battle scene and style, **Audio** the sound
  mode, **Graphics** the frame type and **Video** the screens. **Button
  Mode** is below the groups.
- **Graphics → Colors** recolors both screens with the palettes of the older
  games. The picture is turned gray and split into four shades first. **GEN 4**
  is off. The choice is shared with SoulSilver only.
- **Graphics → Shader FX** and **Shader FX 2** run at 256×192 per screen, with
  High Res Models on or off.
- **Graphics → High Res Models** adapts 3D rendering to the physical pixels
  occupied by each screen as you resize the window or go fullscreen. A single
  screen on a 4K display renders at 2880×2160. Smaller views keep at least
  1024×768 per screen. This uses more GPU memory and processing time.
  The setting is shared across DS games and is on by default. With it off,
  3D is drawn at 512×384, and at the full resolution when you zoom out.
- With one screen, the field fills the whole window or phone screen. Menus and
  battles keep the shape of the DS screen. With two screens on a phone, the
  touch screen lies along the bottom edge, or in the bottom right corner when
  the phone is held sideways, and the field fills the rest. An Android handheld
  with a second display shows the touch screen there in **Dual**, with its own
  touches, and the field fills the main display.
- **Controls** and **Performance** are as in the other games. Tilt, speed and bindings are shared across
  games. Zoom is shared with SoulSilver only.

For sound, open the gear beside **HeartGold** in the launcher and choose **Game
Options**. **Music Vol** controls the score and reward jingles. **SFX Vol**
controls effects, ambience and Pokémon cries. Each starts at the shared
setting until you adjust it here. HeartGold then remembers its own level
from 0 to 7. Set **Audio Mode** to **Both** or **Game Only** to hear the score.

**Options → Battle Options → Battle Scene → Off** skips move effects. The way into a battle still
plays. At higher speeds, a sound can finish after its animation.

## The story

This is a list of where to go and what is easy to miss. The story, the people
and their words come from the cartridge.

### Johto

1. **New Bark Town.** Skip the opening with **Z**, **Start** or a tap. In the
   bedroom, step on the red mat and press **Left** for the stairs. In Elm's lab
   face the machine: **Left** is Cyndaquil, **Right** Totodile and **Z**
   Chikorita. Get the Pokégear at home, visit Mr. Pokémon on Route 30 and
   return to Elm.
2. **Violet City.** Climb Sprout Tower, then beat Falkner. Answer Elm's call and
   get the Togepi Egg in the Poké Mart. The guard on Route 32 lets nobody pass
   without the Badge and the Egg. The man in the Route 32 Pokémon Center gives
   you the Old Rod: press **Z** when the **!** appears.
3. **Azalea Town.** Kurt opens the Slowpoke Well. After it you may do the Gym
   first or Ilex Forest first. The tree in the forest needs both HM01 Cut from
   the Farfetch'd scene and the Hive Badge. The way to Bugsy has a double
   battle if you have two healthy Pokémon.
4. **Goldenrod City.** The Bike Shop gives you a **Bicycle**. The Radio Tower's
   quiz (**Yes, Yes, No, Yes, No**) gives you the **Radio Card** and sends
   Whitney to her Gym. She cries after the battle: walk toward the exit until
   the Lass stops you, then talk to her again for the Plain Badge.
5. **Routes 35 to 37.** The Flower Shop has the SquirtBottle after the Plain
   Badge. It wakes the strange tree on Route 36. The man east of there gives you
   HM06 Rock Smash.
6. **Ecruteak City.** Go to the Burned Tower before the Gym. Its west side opens
   when you pick up the item near the middle of the floor. Raikou and Entei
   roam from then on. The Dance Theater gives you HM03 Surf. In Morty's Gym a
   step off the hidden path takes you back to the door.
7. **Olivine and Cianwood.** Go up the Lighthouse to Jasmine: jump through the gap
   on 4F to find the way. Surf over Routes 40 and 41 to Cianwood City for the
   SecretPotion and Chuck. Stop the waterfall in his Gym with the winch. His wife
   gives you HM02 Fly. Bring the medicine to Jasmine, then beat her.
8. **Mahogany Town.** A hiker on Route 42 gives you HM04 Strength. Meet the red
   Gyarados and Lance at the Lake of Rage, then clear the hideout below the
   souvenir shop. Lance fights beside you there and gives you HM05 Whirlpool.
   The Gym's floor is ice. Leave a room to start its puzzle again.
9. **The Radio Tower.** Elm calls after the seventh Badge. Get a costume in the
   Goldenrod Tunnel, beat the false Director for the Basement Key, set the three
   switches in the tunnel and bring the Card Key back to the tower.
10. **Ice Path and Blackthorn City.** Go east from Mahogany. Four boulders in the
    cave go down their holes with Strength. HM07 Waterfall lies on the way. In
    the Gym, moving platforms cross the magma. Clair keeps the Badge back: go to
    the **Dragon's Den** (Surf and Whirlpool) and answer the Master's questions.
    With a free place in the party you also get a Dratini. It knows Extreme Speed
    only if every answer was right.
11. **Ho-Oh.** Elm gives you the Master Ball. In Ecruteak's Dance Theater the five
    Kimono Girls fight one after the other, without healing between. Then climb
    the Bell Tower. Nobody can walk with you on the roof. If you lose, you can
    try again at once. If you beat Ho-Oh or flee, the story goes on and Ho-Oh is
    back after your next entry in the Hall of Fame.
12. **The Pokémon League.** Go east from New Bark Town by Surf, climb the Tohjo
    Falls with Waterfall and cross Victory Road with Strength. Will, Koga, Bruno,
    Karen and Lance follow one after the other. The Hall of Fame saves the game,
    the credits roll, and **Continue** starts in your bedroom. The credits can be
    skipped from the second time on.

### Kanto

1. **S.S. Aqua.** Elm gives you the S.S. Ticket. At Olivine's harbor Oak gives you
   the National Pokédex. The first trip leaves on any day. Later the ship leaves
   Olivine on Monday and Friday, and Vermilion on Sunday and Wednesday.
2. **Vermilion, Saffron, Celadon and Fuchsia** are open at once, in any order. Lt.
   Surge's switches move each time you enter his Gym. Sabrina's Gym has warp
   panels. Janine's has walls you can't see.
3. **The Power Plant.** Follow the stolen part from the plant on Route 10 to the
   Cerulean Gym and Route 24. Its Rocket gives the hiding place away: search
   the water of the Gym. Misty is on the cape of Route 25. With power back, the
   Magnet Train runs if you have the Pass. The Copycat in Saffron gives it to
   you for her lost doll, which is in Vermilion's Fan Club.
4. **Snorlax** sleeps on Route 11. The Radio Tower in Lavender gives you the EXPN
   Card once the power is back. The Poké Flute station is at the very top of the
   dial. No button jumps there: turn the dial by hand and leave it on.
5. **Pewter City** is behind Snorlax and Diglett's Cave. Beat Brock and your rival
   in Mt. Moon. The museum revives fossils.
6. **Blaine** is in the Seafoam Islands. Surf south from Pallet Town to Cinnabar
   Island and on to Route 20. From Cinnabar's side his Gym needs no other move.
7. **Blue** stands on Cinnabar Island. With seven Kanto Badges he goes back to his
   Gym in Viridian City, where arrows on the floor carry you.
8. **Red.** Oak calls and gives you HM08 Rock Climb in Pallet Town. The gate below
   Victory Road now lets you through to Route 28 and Mt. Silver. You need Surf,
   Waterfall and Rock Climb. If you lose, you wake in the Center at the foot of the
   mountain. If you win, the credits roll again and the game saves.

Traded Pokémon obey up to level 10 without a Badge, 20 with one, 30 with two, 50
with the Fog Badge, 70 with the Mineral Badge, and at any level with eight.

## Side features

### Every day in Johto and Kanto

- **Field moves** work by facing the tree, rock or water and pressing **Z**, or
  from the party menu, which also has Fly, Dig, Teleport, Sweet Scent, Softboiled
  and Milk Drink. Flash lights dark caves. To descend a waterfall, surf south
  over its edge with a party member that knows Waterfall. Only the climb requires
  the Rising Badge.
- **Phone.** Everyone who gives you a number can be called and calls back at the
  hours and odds of the original: rematches, gifts, outbreaks of rare Pokémon,
  Mom's savings and Oak's opinion of your Pokédex. A call rings for up to 30
  seconds. Open the Pokégear to answer.
- **Radio.** On the Radio Card, **Z** starts tuning and jumps from station to
  station, the arrows turn the dial and **X** leaves it. A tuned station keeps
  playing until a map or a battle changes the music. Pokémon March and Lullaby
  change how often wild Pokémon appear. Kanto is silent until the Power Plant
  works. With the National Pokédex, Hoenn Sound (Wednesday) and Sinnoh Sound
  (Thursday) bring other Pokémon out.
- **Map Card.** It shows where roaming Pokémon are, and keeps your own marks and words. Backgrounds are chosen on the Pokégear's settings card.
- **Day Care, Eggs and growing up.** Breeding, natures, effort values, Pokérus and
  shiny odds follow the original. Pokémon evolve by level, stone, friendship, time
  of day, move, beauty and the other ways of HeartGold, but never by trade (see
  [differences](#how-this-port-differs)).
- **Kurt, Apricorns and Aprijuice.** Shake the trees once a day. Kurt makes Balls out
  of Apricorns by the next day. The blender mixes them into juice that changes a
  Pokémon's Pokéathlon performance.
- **Berry Pots** come after Sudowoodo and grow by the clock of your device.
- **Mail** can be written, held, read and put in the mailbox of the PC.
- **Move services.** The Move Deleter and the move relearner are in Blackthorn City.
  Headbutt is taught in Ilex Forest, and other moves in the Battle Frontier.
- **Looks.** Seals on Ball Capsules show when a Ball opens. Dress-up photos come with
  the Fashion Case (Goldenrod Tunnel, after Team Rocket has left). Cameron takes up
  to 36 photos, kept in the album on the PC. The Trainer Card can be signed.
- **Chatter** records a cry with the microphone. Without one, or without leave to use it,
  Chatot keeps its own cry.
- **Key items.** The Dowsing Machine, the GB Sounds and the rest work from the Bag.
  Two of them can have a key. TRASH and MOVE in the Bag work.
- **PC Boxes.** Boxes have wallpapers and names, a list to jump to any of them, and
  release. Pokémon and their items can be moved with the stylus or the keys.
  DEPOSIT asks which Box to use.

### Places

- **Bug-Catching Contest**: National Park on Tuesday, Thursday and Saturday. One
  Pokémon, 20 Sport Balls, 20 minutes. You can't save during it.
- **Game Corner** in Goldenrod and Celadon: Voltorb Flip. **Select** opens the memo.
- **Ruins of Alph**: four stone panels, by stylus or keys. Solved panels bring out
  Unown and the Unown Report. The hidden rooms open with an Escape Rope, Flash, a
  Water Stone and Ho-Oh in the party.
- **Safari Zone**: Baoba calls after Jasmine's Badge. Go west from Cianwood through
  the Cliff Edge Gate and over Routes 47 and 48. 30 Safari Balls, no limit of steps.
  The machine at the gate changes the six areas, and objects placed in them bring
  other Pokémon after some days. You can't save inside.
- **Pokéathlon Dome**, north of National Park: five courses of three events. Speed is
  Hurdle Dash, Pennant Capture and Relay Run. Power is Block Smash, Circle Push and
  Goal Roll. Skill is Snow Throw, Goal Roll and Pennant Capture. Stamina is Ring Drop,
  Relay Run and Block Smash. Jump is Lamp Jump, Disc Catch and Hurdle Dash. You play
  alone against the computer. Shops, medals and records work.
- **Battle Frontier**, through the gate on Route 40 after the credits. The Battle Tower
  has single and double battles, and pairs with a computer partner. The Factory, Hall,
  Castle and Arcade have single and double battles. Save and rest between the rounds.
  Shops, move tutors and scratch cards take Battle Points.
- **Vs. Recorder**: the rival gives it to you in the gate of Route 31. After a battle in the
  Tower, the Factory or the Hall, choose RECORD at the desk. That saves the game too. Watch
  the battle from the Bag. It holds one Battle Video, and your Frontier record.
- **Trainer House** in Viridian City: one opponent, once a day, up to level 50. It gives
  no money and no EXP.
- **Fighting Dojo** in Saffron City: rematches with the Gym Leaders after 16 Badges, each
  at certain days and hours. Get their numbers first.
- **Rotom's room** in Silph Co. works, but HeartGold alone has no Rotom to bring.

### Legendary Pokémon

One that you beat, or that you flee from, returns after your next entry in the Hall of
Fame.

| Pokémon | Where |
| --- | --- |
| Raikou, Entei | Roam Johto after the Burned Tower |
| Suicune | Cianwood, Route 42, Vermilion, Route 14, then Route 25 |
| Ho-Oh | Bell Tower, part of the story |
| Lugia | Whirl Islands, north-east cave, with Whirlpool. The old man in Pewter City gives you the Silver Wing |
| Latias | Roams Kanto after Steven's scene in Vermilion City |
| Snorlax | Route 11, with the Poké Flute station |
| Zapdos | Route 10, after the Earth Badge |
| Articuno | Seafoam Islands, lowest floor, with Strength and Surf |
| Moltres | Mt. Silver |
| Mewtwo | Cerulean Cave, after the last Kanto Badge |
| Kyogre | Embedded Tower on Route 47, with the Blue Orb from Mr. Pokémon. It comes after Red and Oak's Kanto starter |
| Groudon, Rayquaza | Trade for Groudon caught in SoulSilver’s Embedded Tower. Show Oak both it and HeartGold’s Kyogre for the Jade Orb, then return to the tower for Rayquaza |

After Red, Oak gives you one of the three Kanto starters. Then Steven in Silph Co. gives
you one of the three from Hoenn.

### Event Pokémon

Nintendo gave some Pokémon away at events and over Wi-Fi. That is over. This port
asks our own server instead: choose **MYSTERY GIFT** on the title menu and search. The search
ends in a list of the gifts that are switched on there and that this save has not had yet. With
none on, or without a connection, it finds nothing. The delivery man in a Poké Mart hands them
over. The server knows 21 that were given out in America. GET VIA NINTENDO WFC finds every gift
that is on. GET FROM A FRIEND has the ones that came from the Pokémon Ranger games, and GET VIA
WIRELESS those from shops.

| Gift | What it starts |
| --- | --- |
| Arceus | Ruins of Alph, then the Sinjoh Ruins: Dialga, Palkia or Giratina at level 1 |
| Pikachu-colored Pichu | Ilex Forest shrine: the Spiky-eared Pichu |
| Celebi | Ilex Forest shrine: a trip in time to Giovanni behind the Tohjo Falls |
| Enigma Stone | The museum in Pewter City: Latios. The Soul Dew comes from Steven |
| Ash's Pikachu, Eevee, Crobat, Raikou, Entei, Suicune, Pikachu, Electivire and Magmortar of Poketopia, Darkrai, Riolu, Deoxys, Heatran, Shaymin, Jirachi, Mew, a Manaphy Egg | Nothing more |

The list is not on the cartridge. It was written for this server, and compared with what Serebii and
Project Pokémon say of the original cards. The words on the cards and some titles are our own.

## How this port differs

### Pokémon that evolve by trading

Pokémon that evolve only when traded evolve in a [Union Room](union-room.md) or
GTS trade. It concerns Kadabra, Machoke, Graveler and Haunter, and
those that need a held item for the trade, such as Onix and Scyther. A few evolutions of the
Sinnoh games need places that HeartGold doesn't have. As on the cartridge, they never happen
either.

### Without a second DS

The **Union Room** is online: see [union-room.md](union-room.md).

So is the **Wi-Fi Club** in the basement of the Pokémon Centers. Your Friend Code is in the
**Pal Pad**, and two players who have each other's code meet there to trade or to fight one of
its six kinds of battle. Mods that change battles keep you out of them. There is no voice chat,
and the minigames aren't offered.

The **Wi-Fi Plaza** is a room of up to 20 players that lights up, sets off fireworks, holds a parade and closes
after 20 minutes. You can talk with the others with the game's own questions and answers, share Tap Toys, read the Plaza
News and ride a float. Nobody sees where you live. The Plaza Games, the survey, the globe and the footprint boards say
that they are busy.

What needs another DS, Wi-Fi, a Pokéwalker or a Game Boy Advance cartridge answers as a DS does
with no connection:

- The **Colosseum** searches and finds nobody.
- **Pal Park** turns you away, because nothing can be migrated.
- Outside the Union Room, the Wi-Fi Club, the Wi-Fi Plaza and the GTS there is no trade, no link battle, no friend's Safari Zone and no linked Pokéathlon or
  Frontier mode. The menu has no line for the Pokéwalker.

### Known differences

Not available:

- Searching Battle Videos by location. It would publish where players live, so videos carry no
  place and the button is hidden.
- The two courses that only a Pokéwalker can use, Yellow Forest and Winner's Path.

Numbers and rules:

- In saves from before the port kept the hidden half of a Trainer ID, that half counts as zero.
  The odds of a shiny Pokémon stay at 8 in 65,536.
- Pokémon from older saves count as 15 IVs in every stat. Their Eggs do too.
- Random numbers are the port's own, so tricks that rely on the DS's numbers don't work.
- Changing the clock of your device has no penalty, as in this port's Gen 2 and 3 games. After such
  a change, the original stops Aprijuice, new Safari Zone Pokémon, faster Eggs on special days and
  diamond dust for a day. In both, a clock set back only counts on from its new date.
- Oddities of the original are kept. Kurt doesn't stop at 999 Balls, and moves learned in the
  Day Care push out old ones, HMs included.
- Record boards show only your own numbers.
- A blackout always leads to the last Center. There is no way to restore an earlier visit.

Picture and sound:

- Some places on a single screen, and the cursors for the keys, are the port's own. So are
  the notices at closed ways and the messages about saves.
- Light and outlines follow the DS's whole numbers at the field's normal size. The color that
  shines through an outline comes from the pixel beside it, not from what the DS drew below it, and
  the edges of slanted surfaces can be one pixel off. A zoomed view has smoother edges.
- The camera at doors, gates, cave mouths and on slopes follows the DS. Some timings are approximate.
  Dark specks can show round the torches of Blaine's Gym.
- Instruments, cries and the fades between songs follow the DS. Sound effects have channels of their
  own, so they never cut off a note of the music as they can on a DS, and the DS's coarser 10-bit
  output is left out.
- A dress-up photo shared online doesn't carry a Spinda's spots, so others see the same ones on
  all.
- After a photo on the water you still swim.
- Most screens and sounds were not compared side by side with a DS.

## Architecture

The [HeartGold decompilation](https://github.com/ctrl-cheeb-del/pokeheartgold)
is the reference for layout and behavior. Comments in the code name the file of
the original they follow. Text, maps, scripts, pictures and sounds are read from the
player's ROM. The build holds only Lua and an import manifest. Keep ROMs, extracted
archives, saves and screenshots private.

Paths below are under `src/core/game4/` unless they start with `src/`, `tests/`
or `tools/`.

### Import and host

- `src/import/gen4/Cart.lua` lists the archives and tables of the ROM and reads
  them. `src/import/CacheContract.lua` holds the version of the cache. A new entry in
  the list needs a new version, and every player must import again.
- `src/core/Game4.lua` owns input, display, saves and the change between title,
  field, battle and menus. Each screen is 256 × 192. Drawing and touch share one
  calculation of the viewport.
- `Profile.lua` lists every field of a save. `SaveCheck.lua` decides whether a save can
  be opened. `State.lua` holds the open adventure. `ModHost.lua` starts the
  shared DS loader and `Lifecycle.lua` dispatches [save, field and battle
  events](mod-api-ds.md#events).
- `Recomp.lua` and `Preferences.lua` are the port's own settings.

### Maps and field

- `Maps.lua` joins the region files in `maps/`. A region file holds one row per map
  header and says whether the region is `open`. `maps/Cameras.lua` has the cameras.
- `World.lua` answers where one can stand, step and warp. `field/Terrain.lua` has floors,
  bridges and rails. `Scene.lua`, `Actors.lua` and `Props.lua` draw the 3D field, its
  people and its moving parts.
- `field/Script.lua` runs the cartridge's scripts. `field/Opcodes.lua` names the commands
  and their arguments, `field/Commands.lua` has the common ones and `field/ops/` the rest,
  one file for each part of the game. `field/Events.lua` starts scripts.
- `field/tiles/` holds ground with rules of its own: ice, arrows, boulders, whirlpools,
  waterfalls, Rock Climb, Cycling Road, moving platforms, the Union Room and the Safari
  Zone.
- The Gyms with a puzzle have a file each, such as `AzaleaGym.lua`, `EcruteakGym.lua` or
  `VermilionGym.lua`.
- `field/Show.lua` is a sequence that takes over the field, such as Fly or Dig.
  `field/Travel.lua` has the Bicycle and Surf, `field/Route.lua` the way of a tap.
- Life on the clock: `field/Days.lua` (what a new day changes), `Calls.lua` and
  `field/Phone.lua`, `field/Roamer.lua`, `field/Swarm.lua`, `field/DayCare.lua`,
  `field/Egg.lua`, `BerryPots.lua`, `field/Trees.lua`.
- Lights come from the ROM by the hour. Outlines need two render targets at once.
  Lighting works without them. Scripts and walks run at 30 updates per second.

### Battle

- `battle/Encounter.lua` has the clock, the messages and the opening of every battle, and
  `battle/Modes.lua` what each kind starts with. `battle/Slots.lua` says who stands where,
  `battle/Turn.lua` puts the choices in order, `battle/Upkeep.lua` and `battle/Residual.lua`
  end the turn.
- `battle/Damage.lua`, `battle/Stats.lua`, `battle/Abilities.lua`, `battle/HeldItems.lua`
  and `battle/Rules.lua` have the rules. `battle/effects/` has the move effects by number.
- `battle/AIScript.lua` runs the cartridge's own AI scripts for trainers.
- `battle/Animation.lua` and `battle/anim/` play the move scripts and particles.
  `battle/Pages.lua` keeps messages, HP bars and pictures in the cartridge's order.
- `battle/Wipes.lua` and `battle/Transition.lua` lead into a battle, `battle/Intro.lua` and
  the files named after it open those of trainers.
- `battle/Wild.lua` picks wild Pokémon, `battle/Capture.lua` catches them and
  `battle/Rewards.lua` gives EXP and money.

### Screens

Big screens take over both displays. They run as one flow that waits for frames, at 60
steps a second.

- `Flow.lua` is the base of the Pokédex (`Dex.lua`, `dex/`) and the summary (`Summary.lua`,
  `summary/`). `mail/Screen.lua` is the base of the letters, the mailbox and the Berry Pots.
  `Stylus.lua` knows where the finger or the mouse is.
- `Gear.lua`, `GearMap.lua`, `GearMarks.lua` and `Radio.lua` are the Pokégear.
- `DressUp.lua`, `PhotoAlbum.lua`, `BallCapsuleEditor.lua`, `Signature.lua`,
  `AlphPuzzle.lua`, `VoltorbFlip.lua` and `Aprijuice.lua` are what their names say.
- `HallOfFame.lua`, `Credits.lua` and `hall/` end the story. `ShipVoyage.lua`,
  `TrainRide.lua` and `field/Legend/` are films.
- `field/PC.lua` is the PC, and `boxes/` its Boxes.
- `title/` renders the opening, whose scrolls and windows move 60 times a second, and the title at
  30 steps a second.
- `safari/`, `pokeathlon/` and `frontier/` hold a feature each. An event of the Pokéathlon is
  one file in `pokeathlon/events/`. `frontier/Script.lua` runs the Frontier's own script
  language, and `frontier/Fight.lua` starts its battles.
- `recorder/` is the Vs. Recorder, and `battle/Recording.lua` what a video holds. Raise
  `Recording.version` when battle rules or tables change: a video is the battle fought again.
- `MysteryGift.lua` lists the gifts, `mystery/` has their screens and `EventMons.lua` their Pokémon.

### Sound

`Audio.lua` and `audio/` play the sequences, instruments and samples of the ROM. Map
themes loop, and jingles pause the theme and let it go on at the same point. Cries and
effects start on their frame of the animation and keep their pitch and length at every game
speed. `field/MapMusic.lua` chooses the music of a map.

## Add or change something

Run the Lua commands below inside a [muted OrbStack guest](heartgold-orbstack.md).
Use read-only inputs and disposable copies of saves.

**Open a region.** Set `open=true` in its file in `maps/`. All its maps open at once, from
every side. Players save there, so it must never close again. First run the tests as if it
were open:

```sh
HEARTGOLD_OPEN="frontier" luajit -ltests.gen4.support.regions tests/gen4/open_commands_test.lua
```

`HEARTGOLD_OPEN=all` opens every map. `tools/heartgold_maps.py` writes the rows of a region
from a checkout of the decompilation. It is only needed for a new column.

**Add a script command.** Put it in the file of its part in `field/ops/`:

```lua
return {ops={
  [240]={"SetDynamicWarp","hhhhh",run=function(s,map,warp,x,z,dir) end},
}}
```

The letters are the widths of the arguments. `s:get` turns a variable into its value, and
`coroutine.yield` waits. A new file goes in the list in `field/ops/Index.lua`. That file also
lists commands that rightly do nothing and those that still wait.
`tests/gen4/open_commands_test.lua` fails on a command that an open map uses and the port
doesn't know, and prints those without an effect.

**Add ground with its own rules.** Write a module in `field/tiles/` with any of `step`,
`bump`, `arrive`, `action` and `enter`, and list it in `field/tiles/Index.lua`. The top of that
file explains each. `step` must not change anything, because tap to walk tries out steps with
it.

**Add a saved field.** Add a row to `Profile.fields` in `Profile.lua` and a sample to
`tests/gen4/save_fields_test.lua`. Old saves must open without it. Then continue real saves,
twice each. None of them is changed:

```sh
HEARTGOLD_SAVES=/path/to/saves luajit tests/gen4/save_fields_test.lua
```

**Change battles.** Move effects go in `battle/effects/`. `tests/gen4/battle_same_test.lua`
replays battles and compares them with a table. When a change is meant,
`HEARTGOLD_BATTLES=record` prints the new table.

**Draw a Pokémon** through `battle/Portrait.lua` and `Forms.lua`, so that forms and shiny
colors are right everywhere.

**Read more of the ROM.** Add the archive in `src/import/gen4/Cart.lua` and raise the version in
`src/import/CacheContract.lua`. Avoid it if you can: every player has to import again.

**Add a gift.** A gift is one row with a number that never changes, because saves remember
which ones they had. The rows are in `MysteryGift.lua`.

**Give the route a leg.** See [the story route](#3-the-story-route).

## Verification

Use [muted OrbStack guests](heartgold-orbstack.md) for all tests, including
headless runs. Choose the closest checkpoint and run one focused test for
each fix. Use picture drivers only when a specific visual question remains.

### 1. Headless tests

Set `HEARTGOLD_ROM` on the host. Choose a command to run from the project root.

```sh
export HEARTGOLD_ROM="/path/to/HeartGold.nds"
scripts/heartgold-orb/orb.sh run world -- luajit tests/gen4/world_test.lua
scripts/heartgold-orb/orb.sh run hg-mod -- luajit tests/engine/heartgold_mod_api3_startup_test.lua
scripts/heartgold-orb/orb.sh run hg-suite -- luajit tests/run_gen4.lua
```

The full suite includes these checks.

| Test in `tests/gen4/` | What it guards |
| --- | --- |
| `open_commands_test.lua` | Every script command on open maps is known |
| `map_rows_test.lua` | Every map has one complete row, and all regions can be open at once |
| `warps_test.lua` | Every door, lift, panel and escalator leads somewhere one can stand |
| `save_fields_test.lua` | Every saved field survives a save, and old saves open |
| `battle_same_test.lua` | Battles go as recorded |

### 2. Picture drivers

A driver in `tests/drivers/` runs the real game and saves pictures to look at. A few also check
pixels. The first lines of each file say what it shows and which settings it takes. Give the
output folder in the setting named there:

```sh
scripts/heartgold-orb/orb.sh check
scripts/heartgold-orb/orb.sh run saffron -- bash -lc \
  'HG_OUT=/out hg-driver tests/drivers/heartgold_saffron.lua'
```

All names below start with `heartgold_` and end with `.lua`.

| Subject | Drivers |
| --- | --- |
| Any map, open or not | `maps` (`HG_MAPS=221,225:8:5`) |
| Title, layout, touch, settings | `title`, `title_depth`, `display`, `touch`, `options` |
| Field | `field`, `depth`, `lighting`, `grass`, `wander`, `south`, `places`, `fishing`, `fly`, `flash`, `waterfall`, `heal` |
| Battle | `azalea_battle`, `ball`, `exp`, `growth`, `moves`, `abilities`, `conditions`, `scenes`, `turns`, `pages`, `ai`, `partner`, `intros`, `wipes`, `shiny` |
| Johto | `olivine`, `cianwood`, `lake`, `hideout`, `ice`, `tunnel`, `takeover`, `store`, `boulder`, `blackthorn`, `den`, `kimono`, `hooh`, `league`, `credits` |
| Kanto | `ship`, `vermilion`, `saffron`, `celadon`, `fuchsia`, `pewter`, `cinnabar`, `spin`, `viridian`, `summit` |
| Side features | `alph`, `bugcontest`, `casino`, `safari`, `cliffs`, `legends`, `juice`, `mail`, `photos`, `fashion`, `seals`, `trade`, `offline`, `services`, `events` |
| Pokéathlon | `pokeathlon`, `pokeathlon_run`, `power_events`, `throw_events` |
| Battle Frontier | `frontier`, `factory`, `hall`, `castle`, `arcade`, `recorder` |
| Pokégear, Pokédex, forms | `phone`, `gearmap`, `kanto_radio`, `dex`, `forms` |
| Bag, Boxes, small things | `bag`, `boxes`, `choices`, `battle_menus`, `ground`, `misc` |

`heartgold_music.lua` needs a real audio device, so it can't run in the guest.
`heartgold_after_red.lua` takes no pictures. It carries a test save forward by hand.

### 3. The story route

`tests/drivers/heartgold_route.lua` plays the story by key presses, one phase per process. Each
phase starts from the save of the one before and checks that older saves did not change. The legs
in `tests/drivers/heartgold_route/legs.lua` go from New Game to Red. Lugia, Mewtwo, Routes 47 and 48
with Kyogre, and some checks of field moves are legs aside from the way.

```sh
# Every leg from New Game to Red, without graphics, for three starters at three times of day
scripts/heartgold-orb/orb.sh run hg-matrix -- bash scripts/heartgold-orb/route_matrix.sh /out/matrix

# One run in the guest, with screenshots. Without phases it ends with Elm's Everstone
scripts/heartgold-orb/route.sh --starter cyndaquil

# Carry on from the save an earlier run kept
scripts/heartgold-orb/route.sh --starter cyndaquil --from <run-id> glacier \
  costume undercover impostor
```

- **Settings of the matrix:** `HEARTGOLD_STARTERS`, `HEARTGOLD_CLOCKS`, `HEARTGOLD_JOBS` and
  `HEARTGOLD_SEED` (saves to begin with). Phases after the folder play only those.
- **Drawing:** `HEARTGOLD_DRAW=60` runs the drawing code every 60 frames without a picture. It
  finds screens that end the game. `HEARTGOLD_DUAL=1` plays with two screens.
- **Phases:** each leg file names its own in its first lines. The full list is in
  [docs/heartgold-orbstack.md](heartgold-orbstack.md#phases-of-the-story-route).
- **A new leg** is a file in `tests/drivers/heartgold_route/` with a line in `legs.lua`.
- **Results** stay in `.build/heartgold-orb/<run-id>/out`. Exit code `70`
  indicates that the guest display failed to start before the test.

On 29 December 2026 the ROM-backed Gen 4 suite passed all 268 suites.
Each starter finished all 116 main phases at 08:00, 12:00 and 21:00.
Seven runs finished uninterrupted. The morning and evening Totodile runs
stalled at `platforms` in Blackthorn Gym and finished after resuming from
their own `ice` saves. All nine passed Red, the second credits and Continue
at home.

The stall was in the route driver's search for a way over the platforms
(`tests/drivers/heartgold_route/platforms.lua`), not in the game. On ARM,
LuaJIT 2.1.1703358377 can compile the nested loops of `slides` into a loop
that never ends. LÖVE 11 turns the compiler off on ARM, so the game doesn't
run compiled there. `headless.lua` now does the same. With the compiler on,
15 of 117 test runs of that search hung. With it off, none of 80 did.

A separate headless check used a copy of the noon Cyndaquil adventure
after Red. It passed 78 phases, including Routes 47 and 48, Kyogre, Lugia,
Mewtwo, the five Frontier facilities, Pokéathlon, Safari Zone, the
Bug-Catching Contest, Voltorb Flip and the Ruins of Alph. The check was
stopped during the optional Tower gold streak. It did not complete the
four gold-print phases. Some challenges control battle rolls and advance
the clock to test scheduled events.

The runs use fast input, average rolls and short waits for calls. Shops, training, healing and the
trainers' AI are the real ones, and some legs deliberately train and retry after a loss. A headless run proves the logic and
nothing about pictures or sound.

### 4. Comparison with melonDS

`scripts/heartgold-orb/compare.sh` plays the original in melonDS and the port one after the other and
puts three early scenes side by side: `title`, `bedroom_start` and `bedroom_walk`. It covers nothing
later. See [docs/heartgold-orbstack.md](heartgold-orbstack.md) for the commands.
