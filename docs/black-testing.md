# Black playtest notes

## Lua verification on 29 December 2026

These checks used the supplied English IRBO cartridge. They exercised
both the launcher and the `--game=black` shortcut.

* **LÖVE 11.5 in a muted Linux guest.** The tested build imported
  67 required cache files. Later imports add optional activity archives.
  The driver chose Snivy, fought both rivals, reached Route 1, caught a
  Lillipup, changed options and saved. It returned to the launcher,
  opened Black again with the
  controller Start callback and continued with the same party. Both
  screen layouts and touch input were exercised. Six canvas probes checked
  for nonblank output. The title music produced nonzero samples and the
  title cry loaded. These checks do not establish image accuracy or
  audible playback on a device.
* **LuaJIT with simulated LÖVE services.** Keyboard runs with all three
  starters passed the opening, Route 1 catch, save and Continue. A fresh
  Snivy run continued through Accumula, recovered from a blackout,
  won the rematch and received the Running Shoes on Route 2. It fought
  trainers, solved the Striaton Gym switches and earned the first badge.
  After teaching Cut from HM01, the player left the lab, cleared the
  Dreamyard battles and returned for the C-Gear. Quick saves and reloads
  preserved the badge and story progress. A separate Continue check
  confirmed that the downstairs exit stayed open after loading the lab save.
* **Known limit.** The next route check stopped on entry to Route 3 at
  script 642, entry 21, command `0x00E0`. Later badges, credits and
  postgame progression remain unverified.
* **Focused fixtures.** Tests cover damaged and future save slots, legacy
  conversion, short writes and refusal of raw cartridge import and export.
  Field geometry, individual scripts, trainer records, menu screens and
  battle rules can also be exercised separately. A reachable tile or
  decodable event alone cannot establish story progression.

## Run a Lua check

Use an existing [muted OrbStack guest image](heartgold-orbstack.md#setup-and-self-check).
Set `BLACK_ROM` on the host. Pick one check for the change. The LÖVE driver
uses a new profile in the guest and must start without a save.

```sh
export BLACK_ROM="/absolute/path/to/Black.nds"
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run opening -- \
  luajit tests/gen5/test_black_route.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run lua-boot -- bash -ec '
  export POKEPORT_IDENTITY=black-test-lua
  POKEPORT_IMPORT_ONLY=1 POKEPORT_IMPORT_ROM="$BLACK_ROM" love . --game=black
  POKEPORT_DRIVER=tests/drivers/black_lua_smoke.lua love . --game=black --no-sync
'
```

Check the exit status and the final `PASS Black Lua smoke` line. For
isolated import, event or persistence checks substitute `test_black_cache.lua`,
`test_black_scripts.lua` or `test_black_persistence.lua` in the first
command. To check the first badge through the C-Gear, substitute
`test_black_progress.lua`. It starts a fresh game when
`BLACK_LUA_CHECKPOINT` is unset and keeps saves in memory.
Follow [job cleanup](heartgold-orbstack.md#status-logs-results-and-stopping-jobs)
using `HG_ORB_GAME=black` and the Black output directory.

## Historical compatibility runs

**Everything below, including both credits sequences, describes older
compiled builds.** Those sessions used separate cartridge saves. Use
[the current Lua guide](black.md) for normal launch and saves.

### What has been played

* The story run started a new game, named the trainer, chose Tepig and
  battled both rivals. It went through the Route 1 catching lesson,
  Striaton, the Dreamyard, Wellspring Cave, Nacrene, Pinwheel Forest,
  Skyarrow Bridge and Castelia. It tested a loss and recovery at a
  Pokémon Center, party healing, a partner fight, evolution and new moves.
* The run solved Burgh's honey walls and Elesa's roller coasters, entered
  the Musical, fought N after the Ferris wheel, crossed Driftveil
  Drawbridge, caught Ducklett, cleared Cold Storage and rode the lifts
  to Clay. It reached Mistralton via the stones, Plasma battles and N
  encounter in Chargestone Cave, then entered Celestial Tower. It continued
  through Skyla, Brycen, Dragonspiral Tower, Relic Castle and Drayden,
  passed all eight Badge Gates, crossed Victory Road and reached the
  Pokémon League. The same save cleared Grimsley, Caitlin, Shauntal and
  Marshal, used the statue and saw the castle rise. The party rested
  with Anthea, entered N's room and caught Reshiram in an Ultra Ball.
  Reshiram led the winning battle against N. The same party defeated
  Ghetsis and saw N's farewell, the staff roll and the post-credits
  sequence. The automatic save completed and the title menu returned.
  Continue restored the trainer at home with all eight badges and six
  Pokémon. Looker gave the Super Rod and the Pokédex was upgraded.
* That save continued over Marvelous Bridge, through Route 15 and
  Black City to Route 14 and Undella Town. A separate copy finished
  Looker's search for all six sages, including the Waterfall approach to
  Giallo. After reloading, the final sage was gone and all six TM rewards
  were in the Bag. Another copy went from Opelucid over Village Bridge
  and through Lacunosa to Giant Chasm. It caught Kyurem at level 75,
  kept it after reloading and returned to the thawed forest.
* In Undella Bay the main party used Dive to reach the Abyssal Ruins.
  It triggered the torrent, returned for another dive, used Flash and
  Strength to move the two walls and reached all four floors. The
  collector at the villa paid 300,000 for the Relic Crown. The foreground
  wall hiding part of the player beside the third-floor inscription was
  also present at the same position in melonDS.
* The main run traded Sandile for the Kyurem caught on a separate copy,
  collected Brick Break in Icirrus, cleared the four six-Pokémon League
  rematches and defeated Alder. The game inducted the winning party
  into the Hall of Fame, saved and played a second staff roll. Continue
  restored the five winning Pokémon at home. The party then defeated
  Morimoto in Castelia and Cynthia in Undella Town. A separate team
  defeated Cheren on Victory Road after his Route 5 appearance. Bianca
  explained swarms on one Saturday and accepted a battle on the next.
  Both rematch limits held after restarting. The Saturday checks used
  separate game clocks in the guests.
* The single-screen castle reveal now includes the lower camera. At the
  start the upper screen had no visible samples and the lower one had
  766 of 768. Both cameras were visible as the castle rose. The test
  checked camera flags for all 18 demos. The dragon sequences were not
  replayed individually. In another live run the registration animation
  used both LCDs. A scrolling staff roll frame contained 885 visible
  upper pixels and 5,223 lower pixels. All 98,304 source pixel positions
  and colors mapped to the correct half. The End filled one screen.
* A separate copy restored the Cover Fossil in Nacrene, received a
  second fossil in Twist Mountain and restored it too. Both Tirtouga
  and Shieldon persisted after reload. The Route 3 Day Care returned
  both parents after payment and their Egg hatched into Pansage.
* After the Route 7 storm, a Route 2 encounter yielded a level 40
  Tornadus. A fresh launch confirmed the capture. Taking that Tornadus
  and the optional Thundurus to the Abundant Shrine triggered Landorus.
  The party caught it and sent it to Box 1. After restarting, withdrawing
  it confirmed level 70 and full HP. In Nimbasa, the
  Battle Institute issued a Novice Rank certificate after all five
  Single battles. The certificate on file matched the one awarded.
* In separate muted OrbStack guests the single-screen package went from
  the opening through naming and the starter choice to Bianca. A second
  profile exercised Continue, the C-Gear questions, both ways to enter
  RECOMP, party, summary, Bag, Details, Pokédex and Save. The Lenora
  checkpoint covered battle command, cursor, party, Bag, move selection,
  Back and an attack. A two-slot test verified Continue and F1/F2 after
  importing a cartridge save and changing slots.
* Single-screen tests selected a registered Y shortcut, a non-default
  shop item, a scrolled row, the No option on a purchase and the nurse's
  prompt, and Log Off at the PC. A tap outside the list kept it open.
  Survey Radar's Close button and chart footer retained their entire
  touch areas. A paired IR Trade test swiped from the party to the PC,
  inspected both offers and canceled the exchange. A packaged run opened
  the Vs. Recorder, played a saved Subway battle, stopped it and returned
  to the Bag. Starting the same profile with the dual-screen shortcut
  preserved its saved single-screen setting. Both PC Records pages showed
  the original teams. Selecting a Pokémon, changing members and returning
  to the field left the save byte-identical. The test save had just one
  Hall of Fame entry.
* In the Castelia Pokémon Center, a single-screen test paged through the
  130 Geonet locations, chose an area and declined the final registration
  prompt. It opened the globe, rotated it by dragging, switched to the full
  location screen and used Quit and Cancel. The save stayed byte-identical.
* The Gear Station map and Battle Institute certificate both closed with
  a touch. The Wi-Fi Train history check used the game's touch tables for
  the ten trainer cells, both page arrows and Back. The profile had no
  live Wi-Fi history.
* The [Battle Subway](black-subway.md) runs covered 21 consecutive Single Train
  wins, BP exchange, both attacks and target choices on the Double Train,
  and the round trip to Anville Town. On the Multi Train, Suicune and
  Hilda's Conkeldurr won the first battle. Rest, restart and Continue
  brought the same team into the next car with full HP. Two local players
  also boarded the Multi Train using Infrared and DS Wireless, won a
  five-turn battle, saved both Battle Videos and retired. Both trainers
  returned to the platform with no dropped packets. In Single Train the
  game resumed from Rest at win 20 and the party defeated Subway Boss
  Ingo in the next car. The Super Single platform checked story completion
  before checking Single Train victory. A four-badge winner and a Hall of
  Fame party without a streak each saw the corresponding refusal.
  A separate Hall of Fame run won all 21 battles and received 10 BP
  and access to Super Singles after beating Ingo. After a restart at the
  platform, the game allowed the team to board. Raikou used Spark on
  Ursaring, took damage from Counter and returned to the command menu.
* The same Hall of Fame run defeated Emmet in battle 21 on the Double
  Train. A second 21-win streak with Hilda on the Multi Train ended in
  victory over Ingo and Emmet. Each boss win gave 10 BP. The game
  retained the unlocks after saving and restarting.
  The [Super Train check](../tests/black/subway_super.lua) boarded both
  upgraded lines and took a turn with single-screen targeting. The Super
  Double party won the first car and used Rest. The Super Multi party
  lost and returned to the platform.
* In Mistralton, declining the Move Deleter kept Strength. Accepting
  removed the HM and set its PP to zero after reload. The Move Reminder
  refused the party without a Heart Scale. The trainer picked up one
  hidden in Driftveil Market and one outside Cold Storage, then flew back.
  The live [move test](../tests/black/move_family.lua) checked both
  left edges of Teach and Quit, including a tap on Quit that used to
  open Teach. Hammer Arm filled the empty slot with 10 PP and Tackle
  replaced it with 35 PP. Each reload confirmed the move, PP and one
  fewer Heart Scale. The Deleter left Tackle intact on No and removed
  it on Yes. Another copy tested the reverse order, then learned Fire
  Pledge from the tutor in Driftveil and retained it after reloading.
* On Route 13 the tutor taught Emboar Blast Burn with 5 PP. Returning
  all three Grams to Wingull awarded TM89. The recipient acknowledged
  the delivery after reload. In Opelucid, Iris declined a low-friendship
  Dragon. After Kyurem held the Soothe Bell for 28 vitamins and 5,350
  cycling steps, Iris taught it Draco Meteor in place of Imprison. After
  saving and reloading, the level 76 Kyurem had Draco Meteor in slot
  three with 5 PP. Both Battle House trainers lost a Rotation Battle,
  each paying 2,340. The second trainer's post-battle response persisted.
* In Driftveil a [trade test](../tests/black/npc_deal.lua) declined the
  offer, then traded a level 20 Minccino for a level 25 Basculin holding
  a Sitrus Berry. The one-screen handoff now shows the trade movie and
  outgoing names from both LCDs. A paired IR regression retained the
  interactive party, PC, offer and cancellation controls. On Marvelous
  Bridge the seller charged 500 for a level 5 Magikarp with Splash.
  Both one-time offers stayed completed after reloading.
* A Desert Resort copy declined a statue, offered the Royal Unova
  RageCandyBar and captured level 35 Zen Mode Darmanitan. The depleted
  items and four remaining statues persisted. Another copy of that
  adventure reached the bottom of Relic Castle and caught Volcarona at
  level 70. After reload it had 213 HP and the encounter was gone.
* Village Bridge awarded a Lum Berry for a perfect sandwich order.
  The Super Rod hooked a level 45 Carvanha. After it evolved, the fishing
  club awarded five Dive Balls for Sharpedo. The Patrat Show allowed a
  second try after a wrong guess and awarded a Big Mushroom on success.
  All three rewards survived a reload.
* In Nimbasa, the Small Court tennis match paid 6,700. Big Stadium
  closed during the scheduled game, then opened for the baseball and
  soccer trainers on successive dates. The winter Ferris Wheel trainer
  battle led to a ride and a return to the park. The Battle Institute
  Double Test ran all five matches, handled a simultaneous knockout and
  restored the original party. The Beginner certificate closed by touch.
* Black City's boss paid 10,000 after ten wins. A next-day rematch
  advanced the next goal to 11 of 20. The market sold a Heart Scale.
  The Riches villa reached six trainers and retained its completion
  dialogue the following day. The Dreamyard basement encounter yielded
  a level 50 Musharna on Friday. It was absent on Saturday and returned
  the next Friday. These date changes affected only guest clocks.
* A single-screen run bought Greet Mail in Accumula, filled out the three
  sentences and signature, switched between ABC and Group input and gave
  the Mail to Pansage. The PC manual opened the selected illustration and
  returned to the text. An existing Thundurus card that previously halted
  the album now opens with its icon and receipt. Card paging, animation,
  Back, Info and Quit left the save byte-identical.
* In the packaged title screen, F7 switched from LCD 2 to LCD 1 and
  restored the automatic layout on a second press. Mic Test reacted
  to a generated WAV, settled back to silence, and reacted again to M.
  Touch and B both exited to the title. Chatot recorded a new saying.
  In a field save with a test card, M held across the overwrite prompt
  supplied 59 ticks of sound. Saving and reloading returned to the field.
  No physical microphone was used.
* The source launcher recognized a compatible local build.
  The launcher tests covered import, boot, both screens, mouse, touch,
  gamepad, button remapping, zoom, quick save and reload, a return to
  the launcher and launching Black again. Save tests included a rejected
  invalid file, slot changes, byte-for-byte export, and preventing two
  processes from writing to the same profile.
* Two local profiles exchanged Trainer Cards, traded in the Union Room,
  completed a Single Battle and reloaded both saves. A second pair
  traded Sandile for Ducklett from the C-Gear and reloaded both saves.
  A delayed IR test observed the late wireless setup callback during
  scanning and both games still reached the trade room with zero drops.
  A Triple Battle exercised move targets, Shift on both sides, the next
  turn, forfeit and saving both players. Rotation Battle switched in
  Pansage, showed the Wonder Launcher points and returned to the field.
  The two-player [Musical](black-musical.md) finished with both Appeals
  and all four reviews. Both players saved, restarted and opened their
  photographs at the theater.
* In Union Room Draw, both games received the shared strokes. Spin Trade
  exchanged two Eggs. Both activities returned both players to the room
  with no packet drops or communication error during disconnect.
* Both games registered each other through **IR → Friend Code**, then
  made a local Xtransceiver call. Single-screen mode showed both names.
  A and the talk pad each activated silent sampling. Both games returned
  to the field after hang-up. Speech quality and video were not tested.
* Castelia's Passerby Analytics HQ accepted both a head-count survey and a
  two-hour request. Both paid a Great Ball. The timed result persisted
  when the game was closed and resumed on the same virtual console.
  Moving just the save to a different profile reset the timer.
  A Saturday evening cruise on the Royal Unova finished all six cabin
  battles and awarded the RageCandyBar. The dock closed for the day.
* At the title menu, Battle Competition and Game Sync settings opened
  on the visible LCD and B returned from each prompt without a save change.
  In offline sessions B returned to the field from the Game Sync login,
  GTS, Random Matchup format selection and Wi-Fi Club invitation. No
  server login or external multiplayer was used.
* A [Relocator](black-transfer.md) test unlocked the title entry with
  the two phrases in Castelia. An isolated synthetic event export tested
  file drop, duplicate rejection, cancellation, F4, F5 and explicit
  submission. The receiver tests verified acceptance, a decline without
  save changes, and rejection of the same Pokémon after a restart.
  In the Poké Transfer Lab, a disposable HeartGold save supplied six
  Pokémon. The single-screen test canceled and resumed, caught all six
  with touch input, then verified six fewer empty PC slots after reload.
* Separate copies exercised the optional local cards. These included
  boarding the Liberty Garden boat and catching Victini, receiving Zorua
  in Castelia, catching Zoroark in Lostlorn Forest and teaching Meloetta
  Relic Song at the café. Other copies received the Gracidea in Lacunosa
  and changed Shaymin into Sky Forme outdoors in daylight,
  collected the Burn and Shock Drives at the P2 Laboratory and taught
  Keldeo Secret Sword with the three swordsmen in the party. Larvesta
  hatched from the Route 18 Egg and the nickname prompt worked with
  either answer. The local Dream World tests covered visitor
  and Berry choices, collecting parcels from the boy at the Entralink,
  catching Eevee in a Dream Ball, returning to the field and reloading.

### Linked and mobile checks

* The [Entralink board](black-entralink.md) was completed in a pair of
  isolated games. Correcting three overlay call signatures fixed a
  crash in the Battle Mission. The final Rescue restored Lillipup from
  2 to 38 HP. The visitor's Black Level rose from 5 to 12 with 32 Pass
  Orbs including one pickup. Both games reloaded with the board reset.
* The [combined launcher](johto-unova.md) opened a four-badge HeartGold
  save, changed screen layout, saved in the field, switched to Black
  at the Move Family and returned to HeartGold. The saved HeartGold
  file remained byte-identical across the switch.
* An Android document-picker simulation declined **Keep copy** before
  HeartGold launched. The next launch of Black found its temporary ROM,
  built the game data and removed the temporary file. The Android worker
  now uses POSIX file access without a Java activity. Its ARM64 object
  files were linked with static Bionic for muted OrbStack tests covering
  first boot, Continue, both move services, the Basculin trade, Back,
  importing a Hall of Fame save and exporting it byte for byte. The
  launcher guest uses Linux LÖVE and a simulated picker. A separate
  probe linked both the Android client and worker with static Bionic.
  It rejected a second writer, received both 256×192 screens, closed
  the worker and continued in the Move Family house with the save
  byte-identical. Physical device rendering and document-provider
  behavior require a separate device playtest.

### Gen1Recomp API 3

The [mod API guide](mod-api-ds.md) lists the supported callbacks. These
checks used disposable profiles in muted OrbStack guests.

* `fresh:mod_api` loaded an API 3 mod during New Game. It observed one
  creation, the first Bianca battle, each native turn and the outcome.
  The snapshot included Tepig's moves and omitted the opponent's moves.
* `continue:mod_api:move-family` read the five-member party, including
  Emboar. The mod wrote to `mod.save` and `mod.storage`. The test changed
  the in-memory value without saving again, reloaded and recovered both
  stored values. It observed a single save attempt and one load per boot.
* The [storage fixture](../tests/modkit/cases/gen5_storage.lua) simulated
  two consoles, replacement trainers, a failed native save, recovery from
  a damaged companion and retry after a rejected migration. These cases
  exercise the adapter with simulated replies.
* The combined package ran [DS Step Journal](../mods/examples/example_ds_journal/)
  through HeartGold, Black and a second HeartGold launch. It rendered in
  Ecruteak Gym and at the Move Family house. One tile of movement counted
  once in each game, the counter reset on each launch and the HeartGold
  save stayed byte-identical across the switch. This run used the Android
  picker simulation and the static ARM64 Bionic worker. A second round
  trip with the Linux worker and no installed mods confirmed that both
  games left the mod loader detached.

### Visual checks

The reference captures use the same saves, trainer, party and location.
The capture script in [black_continue.py](../scripts/heartgold-orb/black_continue.py)
selects Continue, plays through the field prompts and captures both LCDs.
The battle option captures the command menu. Use `battle trace` for the
trainer introduction and idle frames, or `battle attack` for a first move
and response.

The [comparison](../tests/black/compare.lua) checks all RGB values on
both screens at once. The closest frame accounts for independent sprite
cycles. A match for one pose says nothing about the rest of the animation,
so compare the sequences as well. See the [display notes](black-rendering.md)
for field lighting and camera motion.

The paired OrbStack check used melonDS 1.1 and the same English Black
cartridge in both guests. For the battle the reference waits for the
Fight panel and command divider to appear together. A fixed delay could
sample the send-out instead. Error is the mean absolute difference per
RGB channel on a 0–255 scale.

| Scene | Upper exact | Lower exact | Upper error | Lower error |
|---|---:|---:|---:|---:|
| Pokédex list | 100% | 100% | 0 | 0 |
| Lenora, Pignite facing Herdier | 86.438% | 99.455% | 1.278 | 0.278 |

Battle backgrounds, field geometry, the clock and live wireless indicators
can still differ. The exact percentages vary with the two animation phases.

### Running tests

Run game and Lua tests **inside a muted OrbStack container**. On the Mac,
set `BLACK_ROM` to the absolute path of the original cartridge dump. The
[batch runner](../scripts/heartgold-orb/black_test.py) sends each case to
its own offline guest. It uses the project’s OrbStack image and the Linux
worker built by `scripts/heartgold-orb/black-build.sh`. With a packaged
build, set `BLACK_ORB_ARCHIVE` to the absolute path of the `.love` file.

The following command runs three cases at once. Each save name refers to
`.build/black-full/qa/NAME/saves/pokeblack.sav`. The two players in the
last case get independent copies of the same starting save.

```sh
python3 scripts/heartgold-orb/black_test.py fresh:single_intro \
  continue:single_hall_of_fame:hall-of-fame pair:single_field_entralink:post4:post4
```

Supply one to four cases. For instance, `love:black_native` uses the real
launcher driver and `unit:black_controls_test` runs the controls checks.
Select one image with `--capture title love:black_native`. The runner
prints the run IDs. Logs and outputs stay in `.build/black-orb/ID/`.

To compare a battle and the Pokédex, run the following from the Mac.
The first profile needs a waiting trainer directly ahead. The second
starts with a first-badge save and an unopened Pokédex. In each guest
the reference runs the cartridge first. The compatibility session
then loads its own copy of the same save. The reference stays in temporary guest memory.
The results show exact RGB matches and mean absolute channel error
for the upper and lower displays, in that order.

```sh
python3 scripts/heartgold-orb/black_test.py compare:command:prebadge2 compare:dex:badge1
```

The commands below are for use **inside the guest** with a private test
tree and a mounted Linux runtime. Use disposable copies of cartridge saves.
Keep the ROM read-only.

```sh
export POKEPORT_BLACK_RUNTIME=/runtime BLACK_ROM=/rom/heartgold.nds
export POKEPORT_BACKGROUND=1 SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
luajit tests/engine/black_launcher_test.lua
luajit tests/engine/black_controls_test.lua
luajit tests/run_gen5.lua
luajit tests/black/play.lua fresh
```

The last command opens the [interactive runner](../tests/black/play.lua)
in a profile under `.build/black-full/qa/fresh`. It accepts Lua commands
such as `F(360)` to advance frames, `P("A")` for a button press, and
`status()` to inspect the game without an image. Request `S()` only for
a visual check. It writes one PNG per distinct picture. Named checkpoints
are available with `S("view")`. Scenarios loaded by `dofile` stay quiet.
Use `python3 tests/black/review.py FILE.png`
to obtain a stable, deduplicated path. Enter `quit` to close it. The field,
battle and party diagnostics read game state. Movement and battle
decisions are sent as button presses and stylus input.

For a repeatable checkpoint test, put a **copy** of an exported save at
`.build/black-full/qa/checkpoint/saves/pokeblack.sav`. For example, with
a quiet field save in front of a trainer who accepts a challenge with A,
run the following command.

```sh
BLACK_CONTINUE=1 BLACK_CHALLENGE=1 luajit tests/black/play.lua checkpoint tests/black/reference.lua
```

Set `BLACK_REFERENCE` to a 256×384 RGBA capture to include the pixel
comparison. Scenarios run without PNGs by default. Choose one checkpoint
with `BLACK_CAPTURE=command`, or use `BLACK_CAPTURE=command-closest`
to keep only the best match. Use `BLACK_TRACE_TRANSITIONS=1` only for
a transition trace.
Other scenarios in [tests/black](../tests/black) list their
required starting conditions. Link scenarios take a second test profile
name in `BLACK_PARTNER`. Both profile copies can be saved over by the
game. Keep the originals separate.
