# Black playtest notes

These checks use a player-supplied English IRBO cartridge in isolated
profiles. No cartridges, saves or extracted assets are shipped with the
project.

## Verified on 29 December 2026

These checks exercised both the launcher and the `--game=black`
shortcut directly from source and packaged builds.

* **Fresh LÖVE 11.5 session in a muted Linux guest.** Starting from an
  empty profile, Black imported all 67 required cache archives. The
  smoke driver chose Snivy, fought both rivals, reached Route 1, caught
  a Lillipup, changed options and saved to `saves/black/slot1.lua`. It
  returned to the launcher via Options, launched Black again and
  continued with the identical party and settings. Both screen layouts
  and touch input were exercised, six canvas probes confirmed nonblank
  rendering, and the title music produced nonzero samples alongside a
  loaded title cry. These headless Linux checks do not establish exact
  frame parity or physical device audio/touch behavior.
* **Early campaign progression (LuaJIT with simulated LÖVE services).**
  Keyboard runs with all three starters passed the opening, Route 1
  catch, save and Continue. A fresh Snivy run continued through
  Accumula Town, recovered from a blackout, won the rematch and received
  the Running Shoes on Route 2. It fought trainers, solved the Striaton
  Gym switches and earned the first badge. After teaching Cut from HM01,
  the player left the lab, cleared the Dreamyard battles and returned
  for the C-Gear. Quick saves and reloads preserved the badge and story
  progress, and a separate Continue check confirmed the downstairs exit
  stayed open after loading the lab save.
* **Route 3 through Pinwheel Forest.** The Snivy run completed the
  Wellspring Cave battles, solved the Nacrene Gym library puzzle across
  two visits and earned the second badge. The player saved and reloaded
  on a raised log, finished the forest pursuit, jumped a one-way ledge
  and reached the entrance to Skyarrow Bridge.
* **Skyarrow Bridge and Castelia City.** The same run crossed the bridge
  in both directions, entered Castelia City, visited the pier, beat the
  guard and collected the building reward. Quick saves and reloads
  preserved the route. Separate save fixtures checked recovery when
  bridge data was missing or damaged and preserved existing backup files.
* **Castelia Gym.** After a loss to the Gym Leader, the player trained
  on Route 3, returned through Pinwheel Forest and Skyarrow Bridge,
  solved the switch puzzle again and won the rematch. Continue restored
  the player outside the Gym with the third badge and one copy of the
  reward (item 403).
* **Castelia plaza.** From that save, the player walked from the curved
  path onto the plaza, stepped back onto the path and crossed again.
  Quick saves and reloads preserved the player's position on both
  surfaces and at the north exit. Separate tests with prepared saves
  checked that missing path data left the save and backup intact.
* **North street and Route 4.** Starting from the third-badge save,
  the player entered the street, returned to the plaza and reloaded
  the street save. The crowd returned. The player then won both
  battles on the way to Nimbasa City. Separate checks used prepared
  positions to test pedestrian movement, dialogue and speech bubbles.
  Crowd timing and bubble placement are approximate.
* **Nimbasa City.** The player rescued the Day Care worker, received
  the Bicycle, completed the Musical lesson and obtained the Prop Case.
  After the Ferris wheel battle, a quick save and reload preserved the
  win. The ride uses the park's wheel model, rider sprites and dialogue.
  The camera and staging are approximate.
* **Nimbasa Gym.** From a save earned at the entrance, the player
  boarded with Up, beat both platform trainers and both car trainers,
  and activated all four switches. After a trip to the Pokémon Center,
  the switches stayed set and the express route led to the Gym Leader.
  A quick save and reload preserved the fourth badge and reward
  (item 399). The player then rode back and exited into Nimbasa City.
  Separate scene checks showed the car at rest and in motion, the
  trainer jumping out and the switch changing position. Controls and
  saving stayed locked until both parts of the switch finished moving.
  A prepared older import also loaded the Gym without the coaster models.
* **Route 5 and Driftveil Drawbridge.** From the fourth-badge save,
  the player healed in Nimbasa City, took the west gate and won the
  partner battle on Route 5. The drawbridge lowered before the player
  crossed it. A quick save and reload at the Driftveil City entrance
  preserved the fourth badge and the open bridge.
* **Cold Storage.** Starting from that save, the player entered the
  city, crossed the ice, beat the four trainers in the container and
  returned to the city. Pressing F1 during a slide left the previous
  save intact. Separate tap tests checked the stopping point when a
  path was clear or blocked.
* **Driftveil Gym.** The player used the lifts, beat the Gym Leader,
  earned the fifth badge and returned to Driftveil City. Quick saves
  and reloads preserved the platform height at each stop. Prepared
  saves also checked two floors at the same coordinates and recovery
  after a missing lift archive. Exact lift animation timing remains
  unverified.
* **Chargestone Cave.** From the fifth-badge save, the player crossed
  Route 6, opened the cave entrance and pushed stones on two floors.
  The player beat the doctor on the lower floor, healed, won the final
  cave battle and saved and reloaded at the Mistralton City entrance.
  Separate checks covered touch input, blocked pushes, stone shadows
  and raised terrain.
* **Mistralton City.** The player healed at the Pokémon Center, received
  the Pokédex upgrade and saved and reloaded. Separate checks covered
  search, recorded forms, touch controls in both screen layouts and
  seasonal sprites.
* **Celestial Tower.** The player took Route 7, saved and reloaded on
  the first staircase, fought the tower trainers, rang the rooftop bell
  and descended all four staircases. A quick save and reload in
  Mistralton City preserved the bell event. Prepared views checked the
  spiral stairs, raised platform and bell animation.
* **Mistralton Gym.** The player rode the cannons, left to heal and
  came back to beat the Gym Leader. A quick save and reload after
  the exit scene preserved the sixth badge and story progress.
  Prepared checks covered flight timing, a single landing while
  holding a direction and save protection if cannon data is unavailable.
* **Twist Mountain in winter.** From the sixth Gym exit, the player
  won the rival battle, crossed the snowy courtyard and reached
  Icirrus City. A quick save and reload after healing restored the
  player outside the Pokémon Center. Separate December 31 to January 1
  checks verified Continue on the mountain, a walkable return path
  and the change to spring when entering the Center.
* **Icirrus Gym.** Starting from an earned winter save outside the
  Pokémon Center, the player entered the Gym, used all three switches,
  beat six trainers and earned the seventh badge. Quick saves and
  reloads preserved the switches and the story state after the exit
  slide. Separate checks covered winter ice outside the Gym, ramp
  views and save recovery when switch data is missing.
* **Dragonspiral Tower.** The player climbed from the winter entrance
  through the columns and stepping stones, won the tower battles and
  returned from the summit. Quick save and reload, a menu save and
  Continue restored the player outside with seven badges and the
  summit event complete. Separate checks covered touch movement on
  both levels of the arch, one-way jumps and summit playback in a
  muted guest. Sound output and exact hardware timing remain unverified.
* **Cave encounters and Fly.** After returning from the summit, the
  player walked inside Twist Mountain, caught a wild Woobat with an
  Ultra Ball and taught it Fly with HM02. A quick save and reload
  preserved the move. The player then flew from Icirrus to Nimbasa
  and saved and reloaded there. Separate checks covered cave battle
  backgrounds, encounter timing and scripted steps.
* **Relic Castle.** From Nimbasa, the player crossed Route 4 and
  entered the castle from Desert Resort. The route used the west
  stairs and four sand pits. After a loss, the player reloaded
  before the last pit, healed with Oran Berries and won both
  ambush battles. Quick save, reload and a fresh Continue restored
  the player at Desert Resort (61, 32) with the return event complete.
  Prepared checks covered walking and running on pit rims, taps,
  ledges, blocked landings, save recovery and an interrupted exit.
* **Nacrene to Tubeline Bridge.** The player returned to Nacrene
  Museum and unlocked the Route 8 crossing. After flying to Icirrus,
  the player crossed the ice in winter, beat the rival, completed
  the bridge meeting and saved and reloaded just beyond the east
  gate. Prepared checks covered slide stops, both bridge entrances
  and restoring bridge crowds without resetting trainer wins.
* **Route 9 and Opelucid City.** The player defeated trainer 181,
  attended the city gathering and followed the escort into the
  house. The meeting unlocked Gym access. After healing the party,
  the player saved and reloaded outside the Pokémon Center. Separate
  checks covered a trainer spotting the player, direct interaction,
  a loss and prevention of a repeat battle after a win.
* **Opelucid Gym.** The player used all six switch types, saved on
  the upper level and resumed there with Continue. After a loss to
  trainer 275, the player returned and won the rematch. The player
  used the return warp to heal, retraced the puzzle, beat the leader
  and earned the eighth badge. Quick save, reload and a fresh Continue
  restored the player outside the Gym at (430, 139). Prepared checks
  covered trainer movement, saved actor positions and missing Gym data.
* **Route 10 and Victory Road.** The player beat the rival, passed all
  eight badge gates and followed the slide demonstration through the
  mountain. After the arrival scene, quick save, reload and a fresh
  Continue restored the player at the League entrance (32, 57) with
  all eight badges and gate flags intact. The integrated run resumed
  from saves after losses at Relic Castle and on Route 10. It used
  two Fresh Waters before the final castle ambush and an additional
  step toward trainer 275 in Opelucid Gym. The automated route now
  includes those inputs and allows two retries against the rival.
  Battle outcomes can vary.
* **Pokémon League.** From the League entrance save, the player
  caught Boldore and Durant and trained Durant to level 55 before
  accepting the challenge. The statue stayed closed until the player
  won all four battles. Each room's pad returned the player to the
  courtyard. Continue preserved all four wins at (31, 48). After the
  statue opened, the player saved, reloaded and used Continue at the
  stairs (30, 83). A separate loss check returned the player to the
  League Pokémon Center.
* **First clear.** The LuaJIT check resumed at the stairs, crossed
  the castle, caught Reshiram with the Master Ball and defeated N.
  A loss to Ghetsis returned the player to the League Pokémon Center.
  After Continue, the player took the shortcut back, switched the
  lead Pokémon and won the rematch. The credits and demo ran before
  the automatic save. Dismissing The End left that save unchanged.
  Continue restored the bedroom at (5, 6), a healed party, the catch
  and one clear. Separate muted LÖVE checks covered the castle scenes
  and credits. The campaign check followed inputs and game state.
* **Fresh campaign with manual recovery.** A separate LuaJIT run
  lost three times to the Route 10 rival. In the same session, the
  tester returned from the Pokémon Center, trained to level 67, won
  the rematch and healed. The League and ending checks then passed
  through the first bedroom Continue. The driver now includes this
  recovery. The revised driver has not run unattended from the start.
* **Postgame from the first clear.** A separate LuaJIT run started
  from the first automatic save. It verified the one-time Super Rod
  gift, National Pokédex upgrade, lab visits, a Route 11 trainer and
  pickup, and a fresh League challenge after Fly. The player trained
  in the cave, defeated all four Elite Four members again and beat
  the Champion. The game saved before the second credits sequence
  and skipped the first ending's demo. Continue restored the healed
  party and its Hall of Fame record with matching species and levels.
* **Prepared postgame checks.** Separate fixtures verified League
  arrival and failed-entry recovery, Marshal's position on a fresh
  visit and after reload, repeat clear saves, Pokédex evaluations,
  daily resets, stadium schedules and rewards, and Royal Unova fares,
  passenger selection, timing and controls. A muted LÖVE check covered
  cruise visuals. These checks used prepared states.
* **Battle presentation and formations.** Targeted
  LuaJIT and muted LÖVE checks verified form, gender and shiny Pokémon
  sprites (`60` distinct form blocks in `a/0/0/4`), front trainer
  portraits (`0..94` plus paired trainers in `a/0/7/2`), verified
  battle backgrounds and stages (`a/0/1/1`), multi-combatant framing,
  shifts, reactions, the 5th Shift command, ally targeting and
  multi-ball Bag/Capture display across single, double, triple and
  rotation formats. Separate LuaJIT checks
  (`tests/gen5/test_black_presentation.lua`, `585/585` combined
  without a new LÖVE render pass) verified Arceus's `16` alternate
  normal/shiny palette reads (`a/0/0/4` `14253..14284` over base block
  `493`, `111/111` checks including base-color fallback on invalid,
  missing or malformed records) and front trainer class `0..104`
  mapping to portrait blocks `0..94` in `a/0/7/2` (including classes
  `95..102`, `348/348` asset/mapping checks with invalid class ID and
  short-archive guards plus `40` trainer-only headless
  entrance/speaking pose samples).
* **Offline activities.** Prepared profiles at Gear Station exercised
  ordinary and Super [Battle Subway](black-subway.md) Singles and
  Doubles, entry restrictions, level-50 teams, Rest and Resume, and BP
  rewards. Battle results were scripted. A separate roster check tried
  every listed first pick across the 190 Super Train opponents and
  both bosses. The ordinary train checks also covered BP exchange.
  In [Black City](black-city.md), a LÖVE run entered from the Center,
  beat three residents, collected the boss's reward, bought from the
  market, saved, reloaded and returned 15 days later.
  Multi Train checks covered both partners, all 21 cars, the boss
  pairs, reloads and a full battle after the player's own team fell.
  Battle Video checks recorded nine full battles across the three
  formats and fought each again to the same result, then watched,
  quit, reloaded and deleted a video. A muted LÖVE run boarded with
  Hilda, won a car, recorded it and played it back on dual screens.
  At Nimbasa Theater, prepared profiles covered [Musical](black-musical.md)
  rehearsal and all four shows. Keyboard and touch checks with Pignite
  covered last-tick Appeals, interrupted bonuses, cancellation, and
  saving and reloading scores alongside existing Subway records. Stage
  checks ran the choreography of all four shows from curtain to curtain
  and placed Prop markers on every species, front and back. Muted
  display checks covered single and dual screens. A prepared profile also dressed
  Pignite with seven Props, finished a show, read the owner's comments,
  hung the photo, saved, reloaded and collected four Props from the
  visitors. All four shows also ran
  unmuted on a Mac, where the choreography stayed within 40 ms of the
  score. Nobody has judged that sound by ear, and these checks do not
  establish an exact match to cartridge randomness.
* **Focused module and persistence checks.** Unit suites verify cache
  validation, damaged and future save refusal, schema-1 migration, short
  write recovery, cartridge `.sav` import and export, offline
  `RECOMP → UNOVA` tools (Mic Test, read-only Donor Check, local C-Gear
  cards, Dream Match practice), API 3 mod lifecycle hooks, field
  geometry, scripts, trainer records and battle rules.
* **Import checks.** Fresh imports include the eighth Gym models and
  first credits resources. Older imports can still launch. Missing or
  damaged resources return a re-import message when requested.
* **Packaging checks.** Standard desktop packaging (`build_black.py`,
  `build_johto_unova.py`, `pack_love.sh`) and Android APK staging and
  assembly (`build_johto_unova_android.py`) passed static verification
  (signature, 16K alignment, ABI, application ID, embedded `game.love`
  bytes and asset exclusions). Physical Android device installation and
  gameplay remain unverified.

## Script validation for Black and White

Set `BLACK_ROM` and `WHITE_ROM` to the verified English cartridges. Run
the two validators independently and compare both editions in memory.

```sh
luajit tools/black/validate.lua --all --strict
luajit tools/black/validate.lua --white --all --strict
luajit tests/gen5/test_white_coverage.lua
UNOVA_POSTGAME=1 luajit tests/run_gen5.lua
```

Each scan reports zero outstanding diagnostics across 150 archives,
427 zones, 2,064 local entries and 100 common entries. The trainer checks
include every possible team from Black City, Royal Unova and the Ferris
wheel. The scan follows four Musical scripts. The Battle Subway handles
14 entries directly. Tests exercise both activities and the strict scan
also rejects unknown trainer variables, broken rosters and unterminated
movement sequences.

## Known limits and remaining gaps

* **Campaign coverage.** The winter campaign and the postgame were
  checked separately. Other seasons on Twist Mountain, live day changes
  and complete postgame exploration remain unverified. The castle
  effect can look dark at its peak. Exact display timing and audio on
  hardware remain unverified.
* **Offline vs linked features.** Second-console local wireless,
  IR Trade, Xtransceiver, Entralink missions, Pass Powers, live
  transfer receiving, wireless Multi Train partners and Nintendo WFC are unavailable. The [Union Room](union-room.md) and
  Global Terminal use the port's own services.
* **Unrendered battle art checks.** Arceus's `16` alternate form
  palettes (`a/0/0/4`) are verified by LuaJIT palette and asset-read
  checks only (falling back to base colors on invalid, missing or
  malformed records), and front trainer classes `95..102` (mapped into
  `a/0/7/2` `0..94`) are verified by LuaJIT asset reads and
  trainer-only headless pose samples (safely omitting invalid class IDs
  and short archives); neither has a dedicated LÖVE GPU visual render
  pass.
* **Device verification.** Automated runs use a muted Linux guest with
  software OpenGL and null audio; macOS GPU/Metal, Windows, Linux
  desktop and physical Android device playtests remain separate checks.

## Run a check

Use an existing [muted OrbStack guest image](heartgold-orbstack.md#setup-and-self-check)
with `BLACK_ROM` set on the host to your untrimmed English IRBO `.nds`
file. Pick the smallest check for your change:

```sh
export BLACK_ROM="/absolute/path/to/Black.nds"

# Full isolated LÖVE smoke (fresh import, play, save, launcher return, Continue)
python3 scripts/heartgold-orb/black_test.py love:smoke

# Optional: run the same smoke against a packaged .love archive
BLACK_ORB_ARCHIVE="/absolute/path/to/Black-Unova.love" \
  python3 scripts/heartgold-orb/black_test.py love:smoke

# Direct LÖVE smoke inside orb.sh
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-smoke -- bash -ec '
  export POKEPORT_IDENTITY=black-test-orb
  POKEPORT_DRIVER=tests/drivers/black_smoke.lua \
  POKEPORT_IMPORT_ROM="$BLACK_ROM" \
  love /project --game=black --no-sync
'

# Focused LuaJIT suites in a muted guest
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-unit -- \
  luajit tests/gen5/test_black_route.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-suite -- \
  luajit tests/run_gen5.lua
```

Substitute `test_black_cache.lua`, `test_black_persistence.lua`,
`test_black_scripts.lua`, `test_black_progress.lua`,
`test_black_presentation.lua`, `test_black_activities.lua`,
`test_black_super_trains.lua`, `test_black_musical_performance.lua`,
`test_black_musical_view.lua`, `test_black_musical_records.lua` or
`test_black_musical_stage.lua` for
targeted module checks.
For focused rendering checks see
[Black display and rendering checks](black-rendering.md).
To check the combined build of the DS games by switching between HeartGold and
Black, run:

```sh
HEARTGOLD_ROM="/absolute/path/to/HeartGold.nds" \
BLACK_ROM="/absolute/path/to/Black.nds" \
bash scripts/heartgold-orb/johto-unova-test.sh \
  dist/Johto-Unova /path/to/hg-slot1.lua /path/to/black-slot1.lua
```

Follow [job cleanup](heartgold-orbstack.md#status-logs-results-and-stopping-jobs)
using `HG_ORB_GAME=black` and `.build/black-orb/` when cleaning finished
runs.
