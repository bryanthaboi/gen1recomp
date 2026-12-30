# HeartGold OrbStack Background Test & Comparison Environment

This environment runs both standalone **melonDS 1.1** (with your supplied US
HeartGold ROM) and **Gen1Recomp's native LÖVE/Lua HeartGold** inside an
isolated Linux container on **OrbStack**, completely in the background. Nothing
opens on macOS, no host windows or input are touched, and no private game data
leaves local ignored storage.

## SoulSilver

Set `SOULSILVER_ROM` to your US or European English SoulSilver dump. Rebuild the guest
image once to update `hg-driver`. Use `HG_ORB_GAME=soulsilver` for direct
guest jobs and `HGSS_GAME=soulsilver` for the story scripts.

```sh
export SOULSILVER_ROM="/path/to/SoulSilver.nds"
scripts/heartgold-orb/orb.sh build
HG_ORB_GAME=soulsilver scripts/heartgold-orb/orb.sh run ss-title -- hg-driver tests/drivers/heartgold_title.lua
HGSS_GAME=soulsilver scripts/heartgold-orb/route.sh --starter cyndaquil gym south
```

The guest mount stays at `/rom/heartgold.nds`. The host stores these runs
under `.build/soulsilver-orb/`. For a local run without a guest, see
[the SoulSilver route matrix](soulsilver.md#verification).

## Isolation and Privacy Guarantees

- **No macOS GUI, audio, or focus disruption**: Both engines render inside a
  private guest `Xvfb` display (`DISPLAY=:99`, `1280x960`) with Mesa software
  OpenGL (`LIBGL_ALWAYS_SOFTWARE=1`), null audio (`SDL_AUDIODRIVER=dummy`,
  `ALSOFT_DRIVERS=null`), and guest-only input (`xdotool` / `POKEPORT_DRIVER`).
- **Explicit OrbStack targeting**: `scripts/heartgold-orb/orb.sh` invokes
  `docker --context orbstack` directly (unsetting `DOCKER_HOST` and
  `DOCKER_CONTEXT`) without modifying your global Docker context.
- **Sandboxed guest & a few jobs side by side**: Containers run as
  non-root `ubuntu` (UID 1000) with `--network none`, `--read-only` root
  filesystem, `--cap-drop ALL`, `--security-opt no-new-privileges`,
  `--pids-limit 512`, no host Docker socket, throwaway `tmpfs` `/home/ubuntu`
  and `/tmp`, and capped resources (defaults: `HG_ORB_CPUS=2`,
  `HG_ORB_MEMORY=3g` with matching `--memory-swap`, `HG_ORB_LIMIT=7200`
  seconds or `300` seconds for `check`). Key exit codes:
  - **`75`** (`busy: <run-id>`): up to `HG_ORB_JOBS` jobs (4, or 1 to 6)
    run side by side, held by `lockf` plus a running-container check.
    `check`, `run` and `start` exit `75` and start nothing while there is no
    room, `build` and `clean` (all) while any job is active.
  - **`70`** (guest display/WM startup failure): inside the guest,
    `hg-entry` waits for `Xvfb` (`xdpyinfo`) and `openbox`
    (`_NET_SUPPORTING_WM_CHECK`) before launching the job; if either fails
    to come up within 10 s, it prints its log to stderr and exits `70`
    without running the job (simply re-run the command).
  - **`124` or `137`**: job hit its time limit (`HG_ORB_LIMIT`).
  - **`64`**: bad command-line arguments (including `route.sh` rejecting
    clocks outside `00:00`–`23:59`, unknown phase names, options placed
    after phases, or invalid/missing `--from` run IDs/phases before
    starting a job) or missing ROM/source input.
- **Read-only ROM, source mounts, and provenance**:
  - `/rom/heartgold.nds` is mounted read-only from
    `"$HOME/Downloads/Pokemon - HeartGold Version (USA).nds"` (or
    `$HEARTGOLD_ROM`). Nothing is ever written beside the ROM.
  - `/project` is a read-only snapshot of tracked and untracked non-ignored
    project files created by `source_copy.py` (no `.git`, `.build`, `dist`,
    or private data).
  - `/out` maps to private gitignored `.build/heartgold-orb/<run-id>/out/`.
  - `.build/heartgold-orb/<run-id>/job.txt` records `run_id`, `started`,
    `source_sha256`, `image` (ID), `rom_sha1`, `limits`, and `command`;
    foreground `run` appends `exit=` on completion, while background `start`
    jobs record `exit=` when `orb.sh clean <run-id>` (or `clean`) runs.
- **Public software only**: The image (`heartgold-orb:1`) pins the
  `ubuntu:24.04` base image by digest and the official `melonDS 1.1` ARM64
  release archive by SHA-256 (using melonDS's built-in open BIOS/direct boot).
  Additional runtime packages (`love` 11.x, `luajit`, `xvfb`, `openbox`,
  `xdotool`, `imagemagick`, `python3-pil`, `python3-numpy`,
  `fonts-dejavu-core`) are installed from Ubuntu 24.04's apt repositories
  (not individually version-pinned, so cite the recorded `image` ID in
  `job.txt` for reproducibility). Verified guest versions: Ubuntu 24.04,
  LÖVE 11.5, LuaJIT 2.1.1703358377, melonDS 1.1 aarch64, Mesa 25.2.8
  (`llvmpipe`). No ROMs, proprietary firmware, saves, or captures are baked
  into the image or shipped in `.love` game builds.

## Setup and Self-Check

Requires macOS with `lockf`, `python3`, `shasum`, OrbStack running with the
`orbstack` Docker endpoint, and your legally obtained 128 MiB US HeartGold
`.nds` dump (`SHA-1 4fcded0e2713dc03929845de631d0932ea2b5a37`).

```sh
# 0. Optional: test orb.sh locking/scoping and route.sh argument checks without Docker (~10s)
scripts/heartgold-orb/selftest.sh

# 1. Build (or update) the reusable guest image
scripts/heartgold-orb/orb.sh build

# 2. Verify isolation, software GL, ROM import, LÖVE, and melonDS
scripts/heartgold-orb/orb.sh check
```

## Run Side-by-Side Comparison (Background)

To run melonDS, native LÖVE (fresh throwaway import + dual-screen capture), and
the side-by-side comparison generator in a single background OrbStack job:

```sh
# Starts in the background and prints <run-id> immediately
scripts/heartgold-orb/compare.sh

# Or run in the foreground and wait for exit status
scripts/heartgold-orb/compare.sh --fg
```

To run only the native LÖVE comparison capture (fresh throwaway import, dual
screens, fixed 12:00 clock, real inputs through title, Your Room spawn, and
bedroom walking):

```sh
scripts/heartgold-orb/love.sh          # foreground
scripts/heartgold-orb/love.sh --bg     # background (prints <run-id>)
```

Options supported by both `compare.sh` and `love.sh`:

- `--trainer ethan|lyra` (default `ethan`)
- `--name <NAME>` (1–7 uppercase `A–Z`/`0–9`, default `ETHAN` or `LYRA`, or matched from `melonds/milestones.json`)
- `--walk "<dirs>"` (space-separated bedroom directions, one tile per word; default `"left left down"`, moving from `(6,6)` to `(4,7)` facing `down` in Your Room)
- `--clock HH:MM` (default `12:00`; zero-padded values like `08:09` are parsed in base 10)

Additional option supported by `love.sh` only (`compare.sh` rejects `--extra`
before launching because melonDS does not capture extra scenes):

- `--extra menu` (optional extra LÖVE capture with the field menu open)

## Run LÖVE Fixture Drivers and Native Route Playthroughs

Keep the three OrbStack test modes distinct:

1. **Three-scene melonDS vs. LÖVE comparison (`compare.sh` / `love.sh`)**:
   compares only `title`, `bedroom_start` and `bedroom_walk` side-by-side.
2. **Focused LÖVE fixture drivers (`orb.sh run/start -- hg-driver ...`)**:
   run one part of the game (a town, a screen, a kind of battle) and save
   pictures of it. Some also check pixels. [heartgold.md](heartgold.md#2-picture-drivers)
   lists them by subject, and the first lines of each driver name its settings.
   `hg-driver` always uses `POKEPORT_IDENTITY=heartgold-test-orb` and imports
   the ROM once per invocation, sharing that throwaway profile across all
   drivers passed to that call. Call it once per job: a second import in the
   same job is very slow or fails. Host environment variables are not forwarded
   into the guest automatically; pass them via `env VAR=VAL ...` in the
   command.
3. **Full native story route playthrough (`route.sh`)**: drives
   `tests/drivers/heartgold_route.lua` checkpoint by checkpoint inside an
   isolated guest profile, preserving each checkpoint's saves and verifying
   every earlier slot's SHA-256 hash stays unchanged (optionally continuing
   from an earlier run via `--from RUN-ID PHASE` / `HG_ORB_FROM`).

```sh
# 1. Several drivers in one throwaway guest profile
scripts/heartgold-orb/orb.sh run hg-smoke -- bash -lc '
  mkdir -p /out/battle-ui
  HEARTGOLD_BATTLE_FRAMES=/out/battle-ui hg-driver \
    tests/drivers/heartgold_south.lua \
    tests/drivers/heartgold_field.lua \
    tests/drivers/heartgold_depth.lua \
    tests/drivers/heartgold_grass.lua \
    tests/drivers/heartgold_lighting.lua \
    tests/drivers/heartgold_azalea_battle.lua
'

# 2. One driver, in the foreground or in the background
scripts/heartgold-orb/orb.sh run saffron -- bash -lc \
  'HG_OUT=/out hg-driver tests/drivers/heartgold_saffron.lua'
scripts/heartgold-orb/orb.sh start hg-field -- hg-driver tests/drivers/heartgold_field.lua

# 3. Any map, at noon. A map can name a tile and a direction
scripts/heartgold-orb/orb.sh run maps -- bash -lc \
  'HG_MAPS_OUT=/out/maps HG_MAPS=221,225:8:5:up HG_HOUR=12 hg-driver tests/drivers/heartgold_maps.lua'

# 4. The story route. Without phases it goes from New Game to Elm's Everstone
scripts/heartgold-orb/route.sh --starter cyndaquil                               # Gym first, foreground
scripts/heartgold-orb/route.sh --starter chikorita --forest-first                # Ilex Forest before Gym
scripts/heartgold-orb/route.sh --starter totodile --lyra --dual --clock 21:00 --kurt-none --bg
scripts/heartgold-orb/route.sh --starter cyndaquil --from <run-id> south         # the rest of that route
scripts/heartgold-orb/route.sh --starter cyndaquil --from <run-id> goldenrod \
  radio whitney plain bottle                                                     # later phases have to be named

# 5. Every leg from New Game to Red with three starters at three times of day
scripts/heartgold-orb/orb.sh run hg-matrix -- bash scripts/heartgold-orb/route_matrix.sh /out/matrix
```

`route.sh` options: `--starter chikorita|cyndaquil|totodile`, `--lyra`,
`--dual`, `--forest-first`, `--clock HH:MM`, `--kurt-cancel`,
`--kurt-none`, `--from RUN-ID PHASE` and `--bg`, followed by the
phases to play, if any. Avoid `--headless` on the host because it bypasses
the guest. Use the matrix command above for headless runs.
`route_matrix.sh` takes phases after the folder. Its
settings are `HEARTGOLD_STARTERS="152 155 158"`,
`HEARTGOLD_CLOCKS="08:00 12:00 21:00"`, `HEARTGOLD_JOBS=3` (runs at a time) and
`HEARTGOLD_SEED` (a folder with saves to begin with). It leaves out the legs
aside from the way.

### Phases of the story route

The list comes from `tests/drivers/heartgold_route/legs.lua` and the first lines
of the leg files beside it, so a new leg needs no change to `route.sh`. A leg
starts from the save of the one before, unless the table says otherwise. Legs
marked *aside* are not on the way to Red.

| Leg | Phases | Covers |
| --- | --- | --- |
| `start` | `gym south return` | Violet City, Falkner, Route 33 and back |
| `azalea` | `azalea kurt well rescue webs hive rival bird cut tree forest daycare goldenrod back egg` | Slowpoke Well, Bugsy, Ilex Forest, Goldenrod, back to Elm (can add `refused`) |
| `goldenrod` | `radio whitney plain bottle park sudowoodo junction ecruteak burned beasts theater candles fog homeward` | Radio Card, Whitney, Sudowoodo, Burned Tower, Morty (from `goldenrod`, can add `violet`) |
| `field` | `ride dismount tune smash wooper surf ashore coast` | Bicycle, radio, Rock Smash, Surf (from `homeward`, *aside*) |
| `olivine` | `west tower ill` | Lighthouse (from `homeward`) |
| `cianwood` | `crossing pharmacy swimmers suicune winch chuck fly` | Sea routes, Suicune, Chuck, Fly |
| `medicine` | `medicine` | SecretPotion |
| `jasmine` | `mineral` | Mineral Badge |
| `mahogany` | `hiker beast town` | Strength, Suicune, Mahogany Town |
| `lake` | `toll gyarados lance` | Toll gate, red Gyarados, Lance |
| `hideout` | `traps petrel ariana electrodes` | Rocket hideout |
| `pryce` | `iceblocks glacier` | Glacier Badge |
| `takeover` | `costume undercover impostor` | Costume, false Director |
| `warehouse` | `basementdoor switches cardkey` | Tunnel switches, Card Key |
| `director` | `shutters archer` | Archer |
| `icepath` | `anglers strength ice` | Route 44, Ice Path |
| `clair` | `platforms clair` | Blackthorn Gym |
| `den` | `whirlpool quiz dratini` | Dragon's Den, Rising Badge |
| `kimono` | `masterball sisters belltower` | Master Ball, Kimono Girls, Bell Tower |
| `hooh` | `dance hooh eastward` | Ho-Oh |
| `tohjo` | `border falls gate` | Routes 27 and 26 |
| `victory` | `boulders plateau` | Victory Road |
| `league` | `elite champion` | Elite Four and Lance |
| `credits` | `credits` | Hall of Fame and credits |
| `ship` | `ticket aboard vermilion` | S.S. Aqua (can add `sailback`) |
| `surge` | `club surge` | Lt. Surge (can add `doll`) |
| `sabrina` | `saffron sabrina` | Sabrina (can add `train`) |
| `erika` | `celadon slope erika` | Erika |
| `janine` | `silence soul` | Janine |
| `power` | `lavender plant part misty power` | Power Plant, Misty |
| `snorlax` | `snorlax` | Poké Flute, Snorlax |
| `pewter` | `pewter boulder mtmoon` | Brock, Mt. Moon |
| `blaine` | `cinnabar volcano ruins` | Cinnabar, Blaine (can add `passage articuno`) |
| `blue` | `arrows blue` | Blue |
| `oak` | `call rockclimb` | Rock Climb |
| `lugia` | `islands lugia` | Whirl Islands, Lugia (*aside*) |
| `silver` | `foot caves` | Mt. Silver |
| `red` | `summit red` | Red |
| `cliffs` | `choice orb chuckgate route47 route48 embedded` | Kanto starter, Routes 47 and 48, Kyogre (*aside*) |
| `mewtwo` | `cave mewtwo` | Cerulean Cave (*aside*) |

`route.sh` keeps saves, SHA-256 manifests and screenshots under private
`.build/heartgold-orb/<run-id>/out/`.

## Status, Logs, Results, and Stopping Jobs

HeartGold jobs carry the label `com.gen4recomp.heartgold-orb=1`.
`orb.sh` validates the
label and exact name, then acts strictly by full container ID so it can never
touch unrelated containers.

```sh
scripts/heartgold-orb/orb.sh status             # report idle/busy and list jobs
scripts/heartgold-orb/orb.sh status <run-id>    # inspect one job's state & exit code
scripts/heartgold-orb/orb.sh logs <run-id>      # print job logs
scripts/heartgold-orb/orb.sh stop <run-id>      # stop only that owned job
scripts/heartgold-orb/orb.sh clean <run-id>     # clean one finished job's container & source copy
```

For [Black checks](black-testing.md#run-a-check), prefix these commands
with `HG_ORB_GAME=black`. Black jobs have their own label and use
`.build/black-orb/<run-id>/`. A foreground `run` removes the guest and
source copy automatically. For a background job, use `clean <run-id>`
after it finishes. Check `job.txt` for your run ID and completion status,
record the result and keep any checkpoint needed by a dependent test
until that test finishes. Then remove only that run's directory from
the appropriate `.build` tree. Leave shared lock files, unrelated jobs,
ROMs, real profiles and saves alone.

The HeartGold run directory `.build/heartgold-orb/<run-id>/` keeps the following files.

- `job.txt` & `log.txt` — recorded `source_sha256`, `image` ID, `rom_sha1`,
  resource limits, command, full guest log, and `exit=` (written on completion
  for `run`, or by `clean <run-id>` / `clean` for background `start` jobs)
- `out/melonds/` — melonDS 256×384 dual-screen captures (`<moment>.png`,
  cropped to the two DS screens inside the melonDS window, top above bottom),
  uncropped melonDS window captures (`raw/<moment>.png`, 256×403 with the menu
  bar on top), and `milestones.json`
- `out/love/` — native LÖVE captures (`<moment>.png` at 256×384 1×, uncropped
  `raw/<moment>.png` at 512×768 plus `raw/<moment>_top.png` and
  `raw/<moment>_bottom.png`), and `milestones.json` (including `start_tile`,
  `end_tile`, and `walk_steps`)
- `out/compare/` — labeled side-by-side images (`compare_<moment>.png` showing
  both engines normalized via nearest-neighbor to 2× native DS dual screens,
  512×384 top + 512×384 bottom), `overview.png`, `summary.json`, and `report.md`

## Matched Moments, Verification Criteria, and Limitations

Matched scenes captured with real keyboard/button input (no teleports or
downloaded saves):

1. `title` — Dual-screen title screen (logo/credits above Ho-Oh flight and
   **Touch to Start** prompt).
2. `bedroom_start` — First playable frame inside **Your Room** (New Bark Town,
   map 64) after completing New Game, Professor Oak's intro, trainer choice,
   and name entry.
3. `bedroom_walk` — Inside **Your Room** after executing matched directional
   walking inputs.

`scripts/heartgold-orb/compare_images.py` intentionally does **not** assert
exact pixel equality across two distinct renderers. It checks early preconditions
first—stopping **before** writing comparison images or reports if there are no
matching scenes / absent captures (exit `2`) or if `trainer`, `name`, `clock`,
or `walk_seq` differ between both `milestones.json` files (exit `3`). Once
matching scenes are present, it always writes the comparison images,
`summary.json`, and `report.md`, and exits `4` if:

- any required scene (`title`, `bedroom_start`, `bedroom_walk`) is missing on
  either side, any scene appears on only one side, any screen (top or bottom)
  is blank (unless explicitly named via `--allow-blank <engine>:<scene>:<top|bottom>`),
  or either engine's top screen fails to move between `bedroom_start` and
  `bedroom_walk`.

Cross-engine RGB MAE, coarse 16×12 block correlation, luminance delta, and
fraction of changed pixels are reported strictly as informational diagnostics
alongside the visual side-by-side images.

Note on clocks: both engines accept `--clock HH:MM` (default `12:00`), but the
title screen and indoor bedroom scenes do not visually display or depend on the
outdoor time-of-day lighting cycle, so matched time-of-day lighting should not
be claimed from these three scenes alone.

**Limitations**:
- Guest rendering uses software OpenGL (`llvmpipe`) and null audio. It verifies
  game logic, input, layout, shaders/lighting structure, and dual-screen
  composition, but does not by itself verify macOS GPU/Metal drivers, HiDPI
  backing scales, or live audio hardware timing (so `heartgold_music.lua`
  requires a real audio device).
- The containers share the Mac's cores and memory. `HG_ORB_JOBS` limits how
  many run at once, and `HG_ORB_CPUS` what each may use.
- `scripts/heartgold-orb/tests.sh [containers]` splits the HeartGold tests over
  containers and prints only what failed.
