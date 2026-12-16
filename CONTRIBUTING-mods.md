# Contributing to the mod platform

Two routes

| You are... | Lane | Review bar |
|---|---|---|
| adding a mod to the gallery, or listing one in the showcase | [Lane A](#route-a--contributing-a-mod) | template + polish checklist + green `modkit validate` |
| changing the loader, a registry schema, an event/hook name, or a manifest field | [Lane B](#route-b--contributing-an-engine--mod-api-change) | RFC + backward-compat statement + parity test + generated docs |

If you are not sure which lane you are in, ask this: **could my change make
somebody else's existing mod behave differently?** If yes, it is Lane B.

---

## Route A -- contributing a mod

### 1. Scaffold

```sh
python3 tools/modkit.py scaffold my_mod --profile content
```

`--profile` is one of `content`, `overhaul`, `total_conversion`; `--api`
(1, 2 or 3, default 2) is written into the manifest as given. The
scaffold refuses to overwrite an existing directory, and prints the next
commands.

Or copy the gallery entry closest to your intent -- that is what the gallery
is for:

| You want to... | Copy |
|---|---|
| change numbers | `mods/examples/example_balance_tweaks` |
| change art | `mods/examples/example_shiny_palette` |
| add music or cries | `mods/examples/example_jukebox` |
| add a quest, NPC or dialogue | `mods/examples/example_lost_parcel` |
| change how battles work | `mods/examples/example_weather` |
| add a screen or a tool | `mods/examples/example_dexnav` |
| build a whole new game | `mods/examples/example_mini_conversion` |

### 2. What the PR must contain

1. **A green `modkit validate`.** CI runs it; so should you.

   ```sh
   python3 tools/modkit.py validate mods/examples/<id> --base imported
   python3 tools/modkit.py lint mods/examples/<id>
   ```

   `validate` drives the *real* loader headlessly, so a mod that passes
   here does not surface load errors in game. `--base imported` folds
   against the full vanilla id space; without it, rules that can only be
   decided against real Red content (`MK103`, the patch-target check) are
   reported as skipped rather than guessed at.

2. **A `tests/` directory** with at least one suite that loads the mod
   through the headless loader and asserts its *stated effect* -- not just
   that it loaded.

   ```lua
   package.path = "./?.lua;./?/init.lua;" .. package.path
   local T = require("tests.modkit")
   local Data = require("src.core.Data"); Data:load()
   local run = T.sdk.loadMod("mods/examples/my_mod", { data = Data })
   T.eq(#run.errors, 0, "loads clean")
   T.eq(Data.pokemon.PIKACHU.baseStats.speed, 120, "the patch landed")
   run.release()
   T.finish("my_mod")
   ```

   Add a `.modkitignore` listing the suite so it stays out of the
   distributed package -- a test requiring engine modules is a
   private-require finding against the shipped archive, and `pack` treats
   warnings as fatal.

3. **A `README.md`** that opens with one sentence saying what the mod does,
   names its persona, and gives the three commands to try it. No
   prerequisites the scaffold did not already create.

4. **A `mod.card`** meeting the [§3.2 schema](#modcard):

   ```lua
   return {
     summary   = "One sentence, <=100 chars.",
     author    = "Your handle",           -- never blank; no author is anonymous by omission
     tags      = { "balance", "beginner" },
     differences = { changed = {…}, added = {…}, known = {…} },
     credits   = { { who = "…", for_ = "original chiptune arrangement" } },
     compat    = { engine = ">=1.0.0 <2.0.0", modApi = 2 },
   }
   ```

5. **A `CHANGELOG.md`** in keep-a-changelog format, with a heading matching
   `manifest.version`. `validate` warns when the version advanced without
   one.

6. **Disabled by default.** Gallery entries live in `mods/examples/`, which
   the loader's one-level discovery does not walk, so a fresh install
   discovers none of them and the vanilla game is unchanged.

7. **No ROM-derived bytes.** Art and audio ship as originals or as a
   `transforms.lua` operating on the player's own cache. `modkit lint`
   is the hard floor; see
   [the legal posture](#legal-posture-non-negotiable).

CI checks 1, 2, 6 and 7 mechanically. A reviewer checks 3, 4, 5 and the
polish checklist.

### 3. Category

`manifest.category` is a closed vocabulary. An unknown value is a warning,
not a hard error, so the list can grow without breaking old mods.

| category | Meaning | Typical profile |
|---|---|---|
| `TWEAK` | Small data edits: stats, prices, learnsets, encounter tables | content |
| `BALANCE` | Systematic rebalance across many records or a ruleset | content / overhaul |
| `CONTENT` | New species / moves / items / maps / trainers | content |
| `QUEST` | New story, NPCs, dialogue, cutscenes | content |
| `MECHANIC` | New or changed battle/field mechanics via hooks/effects | overhaul |
| `GRAPHICS` | Sprite / tileset / palette / font changes | content |
| `LANGUAGE` | A translation: `text`, `strings` and the glyphs it needs | content |
| `AUDIO` | Music, sfx, cries | content |
| `UI` | New or modified screens, menus, overlays | content / overhaul |
| `TOOL` | Dev/QoL utilities, overlays, inter-mod libraries | content |
| `TOTAL_CONVERSION` | Full re-theme; owns its own tri-ledger | total_conversion |
| `OTHER` | Fallback | any |

`GAMEPLAY` is accepted as an alias for `TWEAK`, so `example_mew_starter`
keeps validating with the value it has shipped since before the taxonomy
existed.

A translation may also set `"language": true` in the manifest. That is the
one claim online play acts on. Online rooms, spectating and tournaments live
in the launcher's ONLINE tab, and a match is played in an **arena boot**: the
game starts with the mod loader in `disableAll` (nothing runs) or `cartOnly`
(one sealed cart and nothing else), never in the enable state the player has
saved. A verified translation is the single exception `disableAll` carves
out, so an install running nothing but translations still enters rooms and
tournaments. The claim is checked, not taken -- the mod
qualifies only if every record it writes lands in `text`, `strings` or
`font`, it wraps no hook, subscribes to no event and requests no
permission. Anything else and it is an ordinary content mod that happens to
ship text, and it simply does not load in an arena.

A mod is not shut out of link play by any of that: it just cannot ride the
launcher's rooms. `LinkState.newFromSession(game, transport, mode, isHost,
opts)` still adopts an already-paired transport of the mod's own and runs a
LAN-style battle or trade on it, hello and fingerprint check intact (see
`docs/modding.md`).

### 4. `games` (and the legacy `gen2compat`)

Pokemon Gold, Silver and Crystal are Gen 2, and they run their own battle
engine, overworld, script VM and save format. The mod API is shared across both
generations (same hook names, same event names, same registry names) but Gen 2
cannot serve all of it yet, so it is opt-in. Say which games the mod is for:

```json
"games": ["gen1", "gen2"]
```

Each entry is a version id (`"red"`, `"blue"`, `"yellow"`, `"gold"`,
`"silver"`, `"crystal"`), a generation (`"gen1"`, `"gen2"`) or `"all"`;
`src/mods/ModTargets.lua` resolves them off `GameVersion.ORDER` so nothing
restates the game list, which is why `"gen2"` covers Crystal as well as Gold
and Silver. `python3 tools/modkit.py scaffold my_mod --games gen1,gen2` writes
the key for you. The mod still installs to one directory, `mods/<id>/`, shared
by every game -- targeting is declared, never filed.

Absent means Gen 1 only, which is what every mod written before the key existed
was tested as. `"gen2compat": true` is the legacy spelling, still accepted and
purely additive (it *adds* the Gen 2 games), so no manifest can lose a game it
already ran on. On a Gen 2 boot a mod claiming no Gen 2 game is not loaded at
all: the manager lists it as `ENABLED (NOT THIS GAME)` and says why, because a
mod that half-applies reads as a broken mod. Claim Gen 2 once you have actually
run your mod on Gold, Silver or Crystal.

Every token is enforced, per game: the loader gates on the same
`ModTargets.supports` answer both mod surfaces draw, so `"games": ["blue"]`
really does not load on Red and the skip line is the launcher's line, `For
Blue, not Red`, and `"games": ["gold"]` alone does not load on Red either. A
manifest with neither key still covers every Gen 1 game, so nothing written
before the key existed changes behavior; list both generations or say `"all"`
when you mean everywhere. For a newly installed mod with no saved per-game
choice, the launcher's checkboxes default to enabled only for the games this
list covers (plus any game the player has forced with TRY HERE ANYWAY);
existing explicit enable/disable choices are unchanged.

Gen 3 is FireRed, LeafGreen, Ruby, Sapphire and Emerald, and `"gen3"` covers
all five. That includes Ruby, Sapphire and Emerald on purpose: a manifest that
said `"gen3"` before they were added now loads there too, the same way `"gen2"` picked up Crystal. If your mod
names Kanto maps, Kanto flags or FireRed-only items, narrow it with a family
token: `"frlg"` is FireRed and LeafGreen, `"rse"` is the Hoenn games (Emerald,
Ruby and Sapphire). Both families share one `src/battle/game3` and `src/world/game3` API,
so a mod written against `mod.game` and `mod.world` usually runs on either.
The Gen 1 adapter layer for Gen 3 (`src/mods/Gen3Compat.lua`, which answers a
Gen 1 `require` on a Gen 3 boot) runs on FireRed and LeafGreen only, because
its map bridge turns Gen 1 map ids into Kanto `FR_` ids that the Hoenn games do not
have; on Ruby, Sapphire and Emerald those requires are reported like any other name with no
adapter. `python3 tools/modkit.py gen3check` reads `"frlg"` and `"rse"` as a
Gen 3 claim.

`pokemon.sprite` carries `ctx.shiny` on Gen 1 and Gen 2, and a mod on API 3 reads
`ctx.mon.shiny` and `ctx.mon.dvs` the same way an API 1 mod reads them off the raw mon
(both are read-only; the raw mon is still at `ctx.mon.native`).

On every Gen 3 game, `pokemon.sprite` and `pokemon.icon` fire for mon pics
and for menu icons (party, summary, PC, trade, naming). The sprite hook's
`ctx.kind` names the screen with the Gen 1 and Gen 2 values: `battle`,
`summary`, `dex` (Pokedex and the caught-mon registration), `evolution`,
`hatch`, `hof` (Hall of Fame and its PC), `trade`, `box`, `credits`,
`overworld` (the script pic window and the starter bag) and `online`. The icon hook gets the
Gen 1 `ctx` (`species`, `mon`, `kind = "icon"`, `data`) plus `gen3Species`,
and the vanilla path is the cache `.rgba`. Return a PNG path to swap the icon:
a 32x64 sheet gives both animation frames, a 32x32 image is one frame shown on
both. Returning `nil` or `false` draws a blank icon. `ctx.mon` is `nil` where a
screen asks by species alone (Pokedex, trainer card, a remote online party).
For an Unown both hooks give `species = "UNOWN"`, `gen3Species` as the letter's
own index (413 and up past A) and `letter` as 1 (A) to 28 (`?`), with the path
pointing at that letter's art.

`docs/mod-api-gen2-compat.md` is the compatibility matrix: what works on Gold,
Silver and Crystal today (44 of the 47 registries, 43 event and 60 hook names
shared with Gen 1, and 25 Gen 2-only ones), which registries have no Gen 2 home
and drop their writes with a report, and which hooks and events are still to
come. `docs/mod-api-gen3-compat.md` is the same matrix for FireRed, LeafGreen,
Ruby, Sapphire and Emerald.
`docs/preparing-your-mod-for-gen2.md` is the step-by-step migration guide for a
Gen 1 mod, and it is the one to start from.

**Scripts on Gold.** `map_scripts` works on Gen 2 the way it does on Gen 3: one
record per script key, holding the row list `src/script/gen2/Vm.lua` runs (the
same `{ op = ..., ... }` rows as the game's own decoded scripts, keyed like
`"55:4e2e"`). It merges into `data.gen2Scripts`, so an object, sign, step
trigger or trainer `scriptKey` can name a mod's key. A movement is an id with a
`movement:` prefix whose value is the movement byte list, and `applymovement`
names it without the prefix. Text a script prints is registered through `text`.
Registering a key the game already has collides; replace one with `override`.

```lua
mod.content.text:register("MYMOD_HELLO", "Hello there!")
mod.content.map_scripts:register("MYMOD_TALK", {
  { op = "opentext" },
  { op = "writetext", text = "MYMOD_HELLO" },
  { op = "closetext" },
  { op = "applymovement", object = 2, movement = "MYMOD_WALK" },
  { op = "end" },
})
mod.content.map_scripts:register("movement:MYMOD_WALK", { 0x0d, 0x0d, 0x47 })
mod.content.map_scripts:override("55:4e2e", { { op = "jumptext", text = "MYMOD_HELLO" } })
```

A row in the Gen 1 shape, `{ "mymod:shake", 4, 2 }`, runs a verb registered
through `commands` on Gold too.

**New species in the Gold Pokedex.** A species registered through `pokemon`
with a `dex` number the game does not have gets its own #DEX entry from its
`dexEntry` (`kind`, `text`, `text2`, `height`, `weight`, or `heightM` and
`weightKg`). It is listed after the game's own in NEW order, by name in A-Z
order and by number in OLD order, gets the new-data page when caught, and its
weight reaches the Heavy Ball.

Two consequences worth knowing before you claim Gen 2.

**Dependencies are contagious.** A mod whose hard dependency does not run here
is left out too, with the dependency's own wording (`depends on X, which does
not run here (For Blue, not Red)`). It is reported as a skip, not as a failure,
and neither mod lands on the boot error list, but the mod does not run, so
every hard dependency has to cover the same games.

**The player can override you.** The claim is yours, and a mod written before
the key existed can never carry one, so the manager's detail pane offers
`TRY HERE ANYWAY` for any mod that does not claim the game being played. It
persists per game in `options.modsGen2[id][version]` and takes effect on the
next boot; forcing a mod onto Red does not force it onto Gold. A forced mod
loads normally and keeps a note saying its author never verified it here.

**Prefer the API on Gold, but the Gen 1 names still work.** Gen 2 is a
parallel module tree behind `src/core/Game2.lua`. In new code take the live
game from `mod.game` (or the `game.ready` payload, or any `ui.*` hook's first
argument) and the world from `mod.world`; both resolve per generation, and
neither needs `engine_internals`.

For the mods written before Gold existed, a require made from a mod's own file
is answered on a Gold boot by an adapter presenting the Gen 1 API over Gen 2
internals. Fifteen names are served -- `src.core.Game`,
`src.world.OverworldController`, `src.world.Map`, `src.world.NPC`,
`src.world.Collision`, `src.world.WorldAPI`, `src.world.PikachuFollower`,
`src.world.FieldDefaults`, `src.pokemon.Boxes`, `src.script.ScriptRunner`,
`src.ui.PartyMenu`, `src.ui.StartMenu`, `src.ui.OptionsMenu`, `src.ui.BoxMenu`
and `src.battle.BattleState`. `src/mods/Gen2Compat.lua` is the full table and
publishes what it covers through `Gen2Compat.coverage(name)`, whose members are
`backed`, `warned` or `absent`. A name with no adapter (`src.script.Commands`,
`src.ui.OptionRows`) is reported against the mod that required it, and a member
an adapter cannot back is absent or logs once rather than answering wrongly.

Things no adapter can fix, all mod-side: a hardcoded version allow-list
(`GameVersion.get() == "red" or ...`) excludes you from Gold by construction;
Gold's builtin screen ids carry a `Gen2` prefix, so a string match on
`"BoxMenu"` matches nothing there; a write to a field on a live Gen 2 menu
instance is inert; and `map.warpAt` is a table on Gen 1 and a method on Gold,
so indexing it raises. Each has a route that works on both generations, in
`docs/preparing-your-mod-for-gen2.md`.

Check it statically, then load it headless:

```sh
python3 tools/modkit.py gen2check mods/my_mod
```

```lua
local run = T.sdk.loadMod("mods/my_mod", { generation = 2 })
T.eq(run.mod and run.mod.state, "loaded",
  "runs on gen 2: " .. tostring(run.mod and run.mod.skipReason))
T.eq(#run.errors, 0, "and loads with no boot errors")
```

Assert the state, not only the error count: a gate skip is deliberately not an
error, so `#run.errors == 0` passes for a mod that never ran a line.

`gen2check` answers `will load`, `will load but degrade` or `will not work`,
with a `MK4xx` finding per site and an `unresolved:` note, with a file and a
line, for every reach a static scan could not follow. Neither substitutes for a
real Gold boot.

### 4b. Imported asset packs (`required_assets`)

`required_imports` is a file *you* ask the player for and parse yourself. An
**asset pack** is the other direction: the launcher's IMPORTERS tab runs an
engine-owned importer over a dump the player supplies, and that importer
exports a named pack of finished assets that any mod may consume. One dump,
imported once, shared by every mod that declares it.

The importers and the packs they export are the registry in
`src/import/Importers.lua`. A pack has a `kind`, and the kind fixes what the
files in it may be:

| Kind | Files | Typical contents |
| --- | --- | --- |
| `sprite` | `.png` | sprite sheets |
| `tileset` | `.png` | tile sheets |
| `palette` | `.png`, `.lua` | palettes |
| `font` | `.png` | glyph sheets |
| `sfx` | `.wav`, `.ogg` | one file per effect |
| `music` | `.ogg`, `.wav` | one file per track |
| `sample` | `.wav`, `.ogg` | instrument samples |

Packs are installation-wide, not per playthrough. They live at
`asset_packs/<importer>/<pack>/`, next to a `pack.lua` the importer writes:

```lua
return {
  format = 1,
  importer = "lttp",
  pack = "sprites",
  kind = "sprite",
  version = "1.2.0",
  source = { name = "A Link to the Past (USA)", md5 = "...", size = 1048576 },
  entries = {
    ["link/walk_down"] = { file = "link/walk_down.png", size = 2048,
      width = 16, height = 24, frames = 4 },
  },
}
```

`version` is the *export* version: bump it when the importer changes what it
writes, so a mod can pin what it was built against. `source` records the dump
the pack came from, which is how a pack built from a different regional dump
is told apart from yours.

Declare what you need in the manifest:

```json
"required_assets": [
  { "importer": "lttp", "pack": "sprites", "version": ">=1.2.0" }
],
"optional_assets": [
  { "importer": "lttp", "pack": "music" }
]
```

A `required_assets` entry that is not installed, or that is installed at a
version outside your range, fails the mod at load with a reason that points
the player at the IMPORTERS tab. Your entry file never runs half-configured.
An `optional_assets` entry is yours to feature-detect.

Read them through `mod.packs`, which can only address packs you declared:

```lua
local info = mod.packs:info("lttp", "sprites")        -- kind, version, count
for _, entry in ipairs(mod.packs:entries("lttp", "sprites")) do
  print(entry.id, entry.width, entry.height, entry.frames)
end
local png = mod.packs:read("lttp", "sprites", "link/walk_down")
```

`:read` returns bytes, capped at 8 MiB per entry, and refuses an entry whose
size does not match what the pack manifest recorded. `mod.packs:list()` answers
for every pack you declared, installed or not, so a settings screen can say
what is missing. No host path crosses out, and an undeclared importer or pack
is refused the same way an undeclared import id is.

Legal posture is unchanged and non-negotiable: no pack, and nothing derived
from one, is ever redistributed. An importer reads a dump the player already
owns, on their machine, into their own save directory.

### 4c. Authored maps (`mod.content.maps:register`)

Pick an `index` of 1000 or above for a new Gen 1 map, so it never collides
with a vanilla map number. The cart treats every map from `FIRST_INDOOR_MAP`
(37) up as indoor for wild encounters: unless the tileset is `FOREST`, every
step rolls, not just steps in grass. A mod map is held to that rule unless
it says otherwise:

| Map record | Wild encounters off grass and water |
| --- | --- |
| `outdoor = true` | never, like a vanilla route |
| tileset `OVERWORLD`, no `outdoor` field | never |
| `outdoor = false`, or any other tileset with no `outdoor` field | on every step (caves, towers) |
| tileset `FOREST` | never |

The same `outdoor` field also lets Fly and Teleport be used on the map, so
an outdoor route on a custom tileset sets `outdoor = true` once.

```lua
mod.content.maps:register("MY_ROUTE", {
  index = 1000, tileset = "MY_TILES", outdoor = true, ...
})
```

**Gen 3 art.** Mirror paths from `<version>/data/generated/gba/` under
`overrides/gba/` in your mod and restart. For example, FireRed uses
`overrides/gba/map_tree/tilesets/gTileset_PalletTown/tiles.png` (128x40)
and `overrides/gba/trainers/front/professor_oak.png` (64x64).
Use the primary and secondary names in `map_tree/maps/<name>/header.json`.
Keep tilesets 128 pixels wide at the original height, non-interlaced,
8-bit indexed, with indices 0 to 15 in the original order. The ROM selects
palettes per tile. Index 0 is transparent on top. Sprite PNGs use their own
colors and alpha. Match the original vertical sheet exactly, including all
64x64 trainer and Pokemon frames, 32x32 icon frames or variable-size
`ow/` frames. See [Gen 3 PNG overrides](docs/modding.md#gen-3-png-overrides)
for forms, animation and packed file formats.

**Gen 3 maps.** FireRed, LeafGreen, Ruby, Sapphire and Emerald maps take
metatile grids instead of a tileset:

- `blocks` is the whole grid, row-major, `width * height` entries. Each
  entry is a pret `map.bin` word (`metatile | collision << 10 | elevation
  << 12`, what porymap saves) or `{ metatile, collision?, elevation? }`.
  A register or override with `blocks` also needs `width`, `height` and
  `pair`. A `blocks` patch on an existing map keeps that map's width,
  height, pair and border unless the patch gives them.
- A map registered without `blocks` gets no grid from the mod. It draws
  only when the cache already holds a layout for that id, and the loader
  checks neither a grid nor the id prefix for it.
- `pair` is the tileset pair the metatile ids index into. Copy it from a
  map that already uses the tiles you want:
  `pair = mod.content.maps:get("FR_VIRIDIAN_FOREST").pair`.
- `cells` repaints single cells of an existing map:
  `{ x, y, metatile, collision?, elevation? }`, map coordinates as
  `setmetatile` takes them. An omitted `collision` is passable and an
  omitted `elevation` keeps the cell's own, so always emit `collision = 1`
  for a cell the player must not walk onto. Patches from several mods stack;
  a later write to the same cell wins. `cells`, `blocks` and `border` must
  be plain lists; anything else is a load error.
- `border` lists metatile ids: 1x1 by default on FireRed and LeafGreen
  (`borderWidth`/`borderHeight` change it), always 2x2 on Ruby, Sapphire
  and Emerald. Border cells are always impassable.
- A patch changes one map id. Pokemon Centers and Marts share one cartridge
  layout across many maps; repaint each id you want changed.
- A new map id registered with `blocks` must keep the game's prefix (`FR_`
  or `SEVII_` on FireRed and LeafGreen, `EM_` on Emerald, the
  Ruby/Sapphire prefix there).
- Patching an id no map has is a load error naming the mod and the id.
- Every metatile must be one the pair defines. The loader names the mod,
  map and entry of anything off the grid or undefined, and drops that mod's
  `blocks`, `cells` and `border` writes to that map. Other mods' edits to
  the same map still land.
- `mod:supports("content", "maps.cells")` tells an editor whether the
  running engine takes cell patches; `"maps.blocks"` whether it takes grids.

```lua
mod.content.maps:patch("FR_ROUTE_1", { cells = {
  { x = 10, y = 5, metatile = 0x00D, collision = 1 },
} })
```

### 5. What a mod's code can reach

Your code runs in a sandbox (`src/mods/Sandbox.lua`), not against the
engine's globals. Every chunk you author gets it: `main.lua`, your
`options_schema`, and anything you `load()` yourself.

The globals the sandbox took away are still *reachable*, as compat
stand-ins (`src/mods/LegacyCompat.lua`) that answer with the new API
underneath. A mod written before the sandbox keeps working; it logs one
warning per call it should migrate, and the mod manager lists them. What
each stand-in actually does:

| Pre-sandbox call | What it does now | Migrate to |
| --- | --- | --- |
| `io.open`, `io.lines`, `love.filesystem.read`/`lines`/`newFile` | reads your own shipped files, then your overlay, then `mod.storage` | `mod:read`, `mod.storage` |
| `love.filesystem.write`/`append`, `io.open(…, "w")`, `os.remove`, `os.rename` | writes to a private per-mod overlay under `mod_compat/<your id>/` | `mod.storage` |
| `love.filesystem.getDirectoryItems`/`getInfo` | your own directory plus your overlay | `mod:list`, `mod:info` |
| `love.filesystem.getSaveDirectory` and friends | a virtual root; anything joined to it lands in your overlay | `mod.storage` |
| `os.getenv` | `nil`, except home-like names, which answer with that same virtual root | nothing |
| `love.filesystem.load`, `dofile`, `loadfile` | compiles the chunk into your sandbox | `require`, `mod:read` plus `load` |
| `love.system` | `getOS`/`getPowerInfo`/`getProcessorCount` read through; clipboard and `openURL` do nothing | `mod.device:powerInfo()`, `mod.steps` |
| `love.event` | passes through, except `quit`, which does nothing | `mod.events`, `mod.hooks` |
| `love.mousemoved = fn` and the other callbacks | installs on the real `love` table, the way it always did | `mod.hooks`, `mod.events` |
| `package` | an inert stub, so `package.path = …` does not crash | `require` |

What has no stand-in, because there is nothing honest to reroute it to:

| Still refused | Why |
| --- | --- |
| `love.thread` | a LÖVE thread is a fresh Lua state with the full standard library, which no environment-based sandbox in this state can reach. Use `mod.fetch` for background HTTP (`network`) or `mod.job` for background compute (`background`) -- both run your code inside the sandbox instead of outside it |
| `require("ffi")` | arbitrary C |
| `debug`, `getfenv`, `setfenv` | each one undoes the sandbox from inside |
| `io.popen`, `os.execute` | spawning a process |
| `love.run`, `love.errorhandler` | the engine's own loop and its crash path |
| replacing a `love` module table (`love.filesystem = {}`) | the engine reads those tables too |

The rest of `love` passes through unchanged, so graphics, audio, timers and
input work as they always have.

Three consequences worth knowing before you write against it:

- **Your globals are yours.** `_G` inside a mod is that mod's own table. Two
  mods no longer share a namespace, and neither can reach the engine's. To
  publish something to another mod, put it on `mod.exports` and let them
  `mod.find("your_id").exports` -- the channel that was always the intended
  one. The same goes for the standard library: `string`, `table` and `math`
  are per-mod copies, so patching one is a local decision.
- **Paths cannot climb.** `mod:read`, `mod:list`, `mod:info`, `mod.assets:path`
  and `mod.assets:image` join to your own directory, and `..`, absolute paths
  and drive letters are refused. So are `entry` and `options_schema` in your
  manifest. `mod:list("assets")` is the sandboxed `getDirectoryItems` for a
  folder you shipped; `mod:info` tells file from directory so a walk can
  recurse.
- **Ship source, not bytecode.** A precompiled entry file is refused.

`permissions` in the manifest is still a disclosure the manager shows the
player. `network` gates `require("socket")` and friends plus `mod.fetch`
(non-blocking HTTP), and `background` gates `mod.job` (compute on a worker
thread). Those two are the sanctioned ways to work off the main thread now
that `love.thread` is refused. There is no
permission that grants raw filesystem access, because no mod needs one:
everything a mod legitimately writes is already scoped by
`mod.storage` or the asset-transform derived root.

`mod.fetch:request(url, opts)` sends a POST when you need one, for example
to sign in to a service with the credentials in the body instead of the
URL:

```lua
local job, err = mod.fetch:request("https://example.com/login", {
  method = "POST",
  body = "u=" .. user .. "&p=" .. password,
  contentType = "application/x-www-form-urlencoded",
  accept = "application/json",
})
-- later: local r = mod.fetch:poll(job); r.status, r.code, r.body
```

- `method` is `"GET"` (the default) or `"POST"`; anything else is refused.
  `mod.fetch:get(url, opts)` takes the same options.
- A POST must go to an `https://` URL. A GET may not carry a `body`.
- `body` is a string of at most 512 KiB. The engine never logs it.
- `contentType` is `application/x-www-form-urlencoded` (the default),
  `application/json` or `text/plain`, with an optional `; charset=...`.
  `accept` may not hold control characters.
- `poll` adds `code`, the HTTP status. A POST answered with a 4xx or 5xx
  still polls `"ok"` with the server's reply in `body`, so check `code`.
- POSTs share the four-in-flight ceiling, the 30 second clamp on
  `maxSeconds`, the `network` permission and release-on-unload with GET.

Every `mod.fetch` and `mod.postLog` request is sent with a User-Agent the
engine builds from your manifest, which a mod cannot override:
`<id>/<version> (Gen1Recomp <engine version>; <OS>)`, for example
`recomp_achievements_online/2.10.0 (Gen1Recomp 0.4.10; Android)`. Characters
outside letters, digits and `. + _ -` are dropped from the version.

If your mod used one of the rerouted globals, the fix is almost always
`mod.storage`. The overlay is a compatibility floor, not a second storage
system: it is not scoped per playthrough, it does not migrate, and it is
the first thing that will be dropped once the mods on the index have
moved off it. Open an issue if you have a case `mod.storage` does not
cover.

### 6. `mod.card`

The manifest is the *engine's* contract: identity, load order, dependencies,
permissions, profile (see [Manifest specification](docs/modding.md#manifest-specification-manifestjson)).
The card is the *human-facing* one: who made this,
what it changes, what it does not do yet. It is never read by the loader's
merge -- only by tooling and the manager's detail pane -- so an absent or
malformed card can never break a load.

Two fields deserve their own note:

- **`differences`** is a self-declared tri-ledger, mirroring the discipline
  the engine holds itself to. `changed` and `added` let a player see the
  blast radius before installing; `known` is where you are honest about
  what is rough. A card with an empty `known` on a complex mod reads as
  carelessness, not polish.
- **`screenshots[].transform`** describes a screenshot by the *driver
  script* that regenerates it from the player's build, rather than shipping
  the pixels. That is the legal posture extended to your marketing: a
  distributed mod never carries ROM-derived bytes, not even in its preview
  images.

### 7. Tags

Lowercase kebab strings, open vocabulary. The showcase generator
lowercases and de-dupes. A recommended starting set: `beginner`,
`data-only`, `quality-of-life`, `hardcore`, `cosmetic`, `story`, `ruleset`,
`audio`, `ui`, `total-conversion`.

---

## Route B -- contributing an engine / mod-API change

Changing the loader, a registry schema, an event or hook name, or a manifest
field touches the **compatibility surface** the project promises to hold
stable. Those PRs carry five obligations.

### 1. An RFC

`docs/rfcs/NNNN-<slug>.md`, covering:

- **Motivation** -- the mod that cannot be written today.
- **The decision it extends or amends** -- name the D-number and the plan
  file, so the change is traceable to the design it modifies.
- **The exact API delta** -- new registry names, new schema fields, new
  event/hook names and their payload shapes and call sites.
- **A migration note for existing mods** -- what an author has to do, if
  anything. "Nothing" is a valid and preferred answer.

### 2. A backward-compatibility statement

Show that the v1 surface still works: `content.X:register/override/get`,
`events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the manifest v1 fields,
and `pokemon.before_give`.

**A change that would break a v1 mod is rejected unless it is
additive-with-alias.** `mods/example_mew_starter` is the live proof: it is
api 1, uses `category = "GAMEPLAY"`, copies a whole species record because
`patch` did not exist yet, and it must keep loading unchanged.

### 3. A parity-guarantee test

Two tests, not one:

- **The no-mod test** -- vanilla behavior is unchanged with nothing
  installed. A new hook with no subscriber must return the vanilla value;
  a new registry must be a provable no-op when empty; a new event must not
  allocate its payload when nothing wants it (`Runtime.wants(name)` /
  `Runtime.wantsHook(name)` guard the hot paths).
- **The mod-API test** -- the new seam, exercised through the *public* mod
  API rather than by reaching into internals. If the test has to require a
  private module to drive your seam, the seam is not finished.

### 4. Docs with the change

The reference pages are generated from `src/mods/Schemas.lua`, so a new
registry or a new schema field lands with its catalog entry in the same PR
and the generator runs clean:

```sh
luajit tools/gen_registry_docs.lua                 # docs/modding/reference/registries.md
luajit tools/gen_registry_docs.lua ../project.wiki # Reference-Registries.md in a wiki checkout
```

With no argument it writes inside the repo, which is the copy `python3
tools/modkit.py docs` regenerates and `--out` copies from. Pass a directory
(or set `POKEPORT_DOCS_DIR`) to write the wiki's flat page name into a wiki
checkout instead. The prose reference lives in the GitHub wiki; both copies
come off `src/mods/Schemas.lua`, so neither can drift from the engine.

### 5. Deprecation etiquette

**Nothing is removed.** A superseded seam is marked deprecated in the
generated reference with its replacement named, keeps firing and working,
and is listed in the deprecations page.

`pokemon.before_give` is the worked precedent: the `pokemon.give` hook
supersedes it, and it is grandfathered forever anyway.

### Review

PRs touching `src/mods/`, `src/mods/Schemas.lua`, or the event/hook catalog
need the RFC label and a green parity gate before merge.

---

## The polish checklist

Every gallery example and every community mod the guide recommends meets
this bar. `[auto]` items are checked by `modkit validate`; `[review]` items
by a human.

### Error messages

- `[auto]` No bare `error()` or `assert()` in mod callbacks. Every failure
  path uses `mod.log:warn` / `mod.log:error` -- the loader already prefixes
  `[modid]` -- **and names a remediation**:

  ```lua
  -- no
  local mew = assert(mod.content.pokemon:get("MEW"), "Mew is missing")

  -- yes
  if not mod.content.pokemon:get("MEW") then
    mod.log:warn("MEW missing from the merged view -- is a species mod "
      .. "loaded before this one? speed patch skipped")
    return
  end
  ```

- `[review]` Every registration is validated against its schema, so a typo
  is a load-time message naming the field, not a nil-index crash three
  screens later.

### Empty states

- `[review]` Every screen a mod adds renders a sentence when its data set
  is empty -- "No songs registered", "Nothing seen yet" -- never a blank box.
  `ListMenu` gives you this for free.

### First-run experience

- `[review]` The README opens with one sentence of what the mod does, then
  the commands to try it.
- `[auto]` The mod loads clean on a fresh install -- zero `Loader.errors`  -- 
  with only its declared dependencies.
- `[review]` Options have sane defaults, so the mod does something useful
  before the player opens its options pane.

### Credits and honoring authors

- `[review]` `mod.card.credits` names every upstream contribution -- art,
  music arrangement, borrowed code -- and what it was for. A mod that ports
  another community work credits it and links it.
- `[auto]` `mod.card.author` (or `authors`) is present and non-empty. The
  showcase and the manager both surface it, so no author is anonymous by
  omission.
- `[review]` Asset provenance is honest: originals declared original,
  cache-derived output produced by a declared transform, third-party assets
  credited and license-compatible.

### Legal posture (non-negotiable)

- `[auto]` **No ROM-derived bytes in the packaged mod.** `modkit pack`
  refuses otherwise, and `pack` runs `validate --strict`, so even warnings
  block the archive.
- `[review]` A total conversion carries the TC legal callout: the Red
  import still runs and supplies fallback infrastructure, the conversion
  overrides on top, and it distributes recipes rather than extracted
  content.

---

## Versioning etiquette

Three version numbers coexist.

**Engine version** -- `src/core/Version.lua`. Major = a breaking change to
the mod-facing schemas or API; minor = new backward-compatible seams;
patch = bugfix.

**Mod API version** -- the integer `modApi`, currently `3`. Bumped only on a
breaking change to the `mod` object surface. A manifest's `api` field pins
the surface the mod was written against, so api 1 and api 2 mods keep
working unchanged. Api 3 is the portable cross-generation surface: one entry
file, Gen 1 names and shapes as the contract, and a capability query
(`mod:supports`); `tools/modkit.py scaffold --api 3` writes an api 3 manifest. It is documented in
[Portable API 3](docs/modding.md#portable-api-3), with
`mods/examples/portable_api` as the runnable example.

**Your mod's version** -- the manifest `version`, semver:

| bump | when |
|---|---|
| patch | data fixes; no save-shape change, no new content ids |
| minor | new content ids, new options with defaults, new optional deps |
| major | removed or renamed content ids, a changed `mod.save` shape (needs a `mod.migrations:add(sinceVersion, fn)` entry), or a raised `game_version` floor |

Declare the engine range you target in `game_version` (a semver range, e.g.
`">=1.0.0 <2.0.0"`). The loader checks it on load; a mismatch is a clear,
mod-attributed manager error, never a silent partial load.

Every version change gets a `CHANGELOG.md` heading. `modkit validate` warns
when `manifest.version` advanced without one.
