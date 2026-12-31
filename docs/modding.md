# Native modding

Use [Portable API 3](#portable-api-3) across generations. For HeartGold,
SoulSilver, Black and White, start with the [DS capability matrix](mod-api-ds.md) and
the [combined build guide](johto-unova.md). The API 1 and 2 reference
below applies to Gen 1–3.

The modding book lives on the
[project wiki](https://github.com/bryanthaboi/gen1recomp/wiki).

- [Getting started](https://github.com/bryanthaboi/gen1recomp/wiki/Getting-Started)
  - install a mod, write a first one, enable and disable it.
- [Tutorials](https://github.com/bryanthaboi/gen1recomp/wiki/Tutorials)
  - twelve dependency-ordered rungs, each a runnable mod.
- [Cookbook](https://github.com/bryanthaboi/gen1recomp/wiki/Cookbook)
  - task-sized recipes.
- [Registry reference](https://github.com/bryanthaboi/gen1recomp/wiki/Reference-Registries)
  - every registry, generated from `src/mods/Schemas.lua`.

Regenerate the reference. With no argument it writes in-repo, to
`docs/modding/reference/registries.md`; name a wiki checkout to write the
wiki's own page name into it instead:

```sh
luajit tools/gen_registry_docs.lua
luajit tools/gen_registry_docs.lua ../gen1recomp.wiki
```

## Manifest specification (`manifest.json`)

Every mod contains a root `manifest.json` defining its metadata, supported games, and dependencies for the engine loader.

```json
{
  "id": "my_mod",
  "name": "My Cool Mod",
  "version": "1.0.0",
  "api": 2,
  "entry": "main.lua",
  "profile": "content",
  "category": "GAMEPLAY",
  "games": ["gen1", "gen2"],
  "game_version": ">=0.0.0-dev <2.0.0",
  "priority": 100,
  "dependencies": [
    "helper_lib@^1.0.0",
    { "id": "pokegear_cards", "games": ["gen2"], "range": "^1.0.0", "github": "1jamie/pokegear_cards" }
  ],
  "optional_dependencies": [
    "gen1_modern_ui"
  ],
  "required_imports": [
    {
      "id": "stadium2",
      "name": "Pokemon Stadium 2 ROM",
      "description": "Pokemon Stadium 2 (USA), any supported N64 byte order",
      "file": "stadium2.z64",
      "format": "n64",
      "size": 67108864,
      "md5": ["00000000000000000000000000000000"]
    }
  ],
  "optional_imports": [
    {
      "id": "bonus_source",
      "name": "Optional bonus source",
      "file": "bonus.bin",
      "md5": "00000000000000000000000000000000"
    }
  ],
  "conflicts": [],
  "permissions": ["engine_internals"],
  "description": "A brief description of the mod.",
  "github": "author/my_mod"
}
```

### Manifest Fields

| Field | Type | Description |
| --- | --- | --- |
| `id` | `string` | Unique identifier (lowercase alphanumeric, underscores, hyphens). |
| `name` | `string` | Human-readable title shown in launcher and manager. |
| `version` | `string` | Semantic version string (e.g. `"1.0.0"`). |
| `api` | `integer` | Mod API level: `3` for canonical multi-generation records/services; `1` and `2` retain legacy contracts. |
| `entry` | `string` | Entry Lua file path relative to mod root (usually `"main.lua"`). |
| `profile` | `string` | Mod profile: `"content"`, `"overhaul"`, or `"total_conversion"`. |
| `category` | `string` | Categorization chip (e.g. `"GAMEPLAY"`, `"CONTENT"`, `"UI"`, `"AUDIO"`). |
| `games` | `array` | Version IDs, generations (`gen1` through `gen5`) or families (`frlg`, `rse`). `all` covers Gen 1–3 only. DS targets require API 3. |
| `game_version`| `string` | Semver range of required engine version (e.g. `">=0.0.0-dev <2.0.0"`). |
| `priority` | `integer` | Load priority order (lower numbers load earlier; dependencies always precede dependents regardless of priority). The player can override it from the launcher MODS tab (Sort -> Load order) or the in-game manager; dependencies and a cart's `load_order` still win. |
| `dependencies` | `array` | Hard required dependencies. A mod will not load if a required dependency is missing or disabled for the active game. |
| `optional_dependencies` | `array` | Soft dependencies. Guarantees that if the target mod is present and active, it loads *before* this mod without blocking load if absent. |
| `required_imports` | `array` | User-supplied files required by this mod. The launcher validates and copies each file into this mod's `baseroms/` directory; the mod does not load while one is missing. |
| `optional_imports` | `array` | User-supplied files that unlock optional mod functionality. They use the same validation and private-copy flow but never block the mod from loading. |
| `conflicts` / `incompatible` | `array` | List of mod IDs that cannot run concurrently with this mod. |
| `permissions` | `array` | Requested privileges (e.g. `["engine_internals"]`, `["network"]`, `["filesystem"]`). |
| `log_url` | `string` | Optional https URL for `mod.postLog` log reporting (api 2; requires the `network` permission). |
| `github` | `string` | GitHub repository (`"owner/repo"`) used for update checks and dependency download links. |

### Declaring Dependencies & Scoping

Use `heartgold` or `soulsilver` for one Johto game and `gen4` for both.
Use `black` or `white` for one Unova game and `gen5` for both.
Use the same names in dependency scopes. Omitting `games` defaults to
Gen 1, with Gen 2 added if `gen2compat` is true. All DS games require
explicit targets and ignore compatibility overrides.

Dependencies in `dependencies` and `optional_dependencies` can be declared in several formats:

1. **Simple string**: `"mod_id"`
2. **Version-pinned string**: `"mod_id@^1.2.0"`
3. **Repository-hinted string**: `"mod_id#owner/repo"` or `"mod_id@^1.2.0#owner/repo"`
4. **Structured object**:
   ```json
   {
     "id": "mod_id",
     "range": "^1.2.0",
     "games": ["gen2"],
     "github": "owner/repo"
   }
   ```

#### Version-Scoped Dependencies
When a mod supports multiple games (`"games": ["gen1", "gen2"]`), a dependency can specify `"games": ["gen2"]` to indicate it is only required when booting Gen 2. When booting Gen 1, the engine will ignore the dependency, preventing unnecessary boot blocks on games that do not need it.

### Required user-supplied files

`required_imports` and `optional_imports` keep copyrighted or otherwise user-owned source material
out of mod archives while giving every platform the same installation flow.
Each object requires a stable `id`, a display `name`, a destination `file`
(a filename, never a path), and one MD5 digest or an array of accepted MD5
digests (optional with `"verify": "mod"`, below). `format` is either `"raw"` (the default) or `"n64"`. An optional
`description` gives players dump or region guidance in the import panel.
`size` declares the exact canonical byte length; `max_size` declares a smaller
per-import ceiling when an exact size is not appropriate. The engine hard limit
is 2 GiB. Imports above 128 MiB receive an explicit free-space confirmation and
use the launcher's streaming large-file path rather than being materialized as
one Lua string.

For `"n64"`, the launcher recognizes `.z64`, `.v64`, and `.n64` byte orders,
strips a recognized 512-byte copier header, converts the bytes to canonical
big-endian `.z64` order, and then checks MD5. The canonical bytes are written
to `mods/<mod-id>/baseroms/<file>`. Each selection is a private grant to that
mod: the launcher never scans or copies another mod's imported files merely
because its manifest names the same digest. Small sources can still be read
with the existing scoped `mod:read` API, for example
`mod:read("baseroms/stadium2.z64")`. For large sources, prefer the bounded
`mod.imports` facade described below; no host path or new general filesystem
permission is exposed. Missing `required_imports` block the mod before its
entry chunk runs; missing `optional_imports` remain visible in the same
launcher panel but do not block loading.

#### Bounded access to validated imports

A loaded mod can address only ids declared by its own `required_imports` or
`optional_imports` arrays:

```lua
local info, err = mod.imports:info("stadium2")
local header, err = mod.imports:read("stadium2", 0, 4096)
```

`read` uses zero-based offsets and is capped at 8 MiB per call. The engine
rechecks the stored import before exposing it, seeks into the engine-owned
copy, and never gives the mod a host path or file handle. This is intended for
large source formats whose table/index can be parsed with small reads before
selectively reading the payloads a transform actually needs.

#### Imports the mod verifies

Some sources come in many valid forms: trimmed and untrimmed card images,
revisions, other containers holding the same files. A whole-file MD5 accepts
only one of them. Set `"verify": "mod"` on an import to make `md5` optional
and hand the content check to the mod:

```json
{
  "id": "card_image",
  "name": "Game card image (decrypted)",
  "file": "card.cci",
  "verify": "mod",
  "extensions": [".cci", ".3ds"],
  "max_size": 2147483648
}
```

The launcher still copies the file into `baseroms/` and enforces `size` /
`max_size` and the 2 GiB limit, but never hashes it, so a multi-GiB import is
just a copy. Any listed `md5` is ignored for such an entry. `mod.imports:info`
reports `verified = "mod"` (otherwise `"md5"`) and no `md5`. The mod must then
check what it reads itself, typically by parsing the container's own index and
comparing the pieces it uses against known hashes, and fall back cleanly when
they differ.

`extensions` (any import) lists the accepted file extensions, each a dot
plus letters or digits. The desktop picker filters by them, and a pick whose
own name has another extension is refused. Mobile pickers that stage a copy
without its name skip that check.

MD5 here identifies a known dump because ROM databases commonly publish it;
it is not a security or authenticity guarantee. Do not paste the SHA-1 used by
Gen1Recomp's own game-ROM importer into an import's `md5` field. Mod archives
must not include anything beneath `baseroms/`. The engine records a validation
receipt keyed by file size and modification time so launcher refreshes and
later boots do not repeatedly hash an unchanged imported ROM.

New mobile code should call `love.system.pickFile("required_import")`. The
older iOS-only `"stadium"` picker kind remains temporarily for compatibility.
Android now returns `false` for unknown picker kinds instead of treating them
as game-ROM picks.

### Platform import flow

The same per-mod validation and private `mods/<mod-id>/baseroms/` destination
applies on every supported platform. Windows, macOS, and Linux use the
launcher file chooser. Android uses the Storage Access Framework, and iOS uses
the Files document picker; both stage the choice as `picked_required_import.bin`
before validation. Xbox/UWP uses its native picker and hands the launcher a
temporary path. Switch/NX has no host picker, so the player copies a file to
`imports/baseroms/` over MTP and chooses the import again. No platform grants
the mod a host filesystem path or bypasses the manifest's size, format, and MD5
checks.

## Mods and Gold (Gen 2)

The mod API is one API across both generations, but Gold runs its own battle
engine, overworld, script VM and save format, so a mod says which games it is
for and Gold serves a declared subset of the surface.

- [`docs/preparing-your-mod-for-gen2.md`](preparing-your-mod-for-gen2.md)
  the migration guide: what breaks, the `games` manifest key, the module
  adapter, the patterns no adapter can fix, and a worked before/after.
- [`docs/mod-api-gen2-compat.md`](mod-api-gen2-compat.md)
  the reference: every registry, hook and event, whether Gold serves it, and
  the record-shape differences where it does.

Start with the checker, which reads your manifest and scans your Lua against
the adapter's own coverage table:

```sh
python3 tools/modkit.py gen2check mods/my_mod
```

## Imported version datasets

A mod can inspect semantic content from another game the player has already
imported without switching the active game or reaching into engine cache
internals:

```lua
local gold, reason = mod.datasets:open("gold")
if not gold then
  -- reason is "unknown_version", "not_imported", or "invalid_cache"
  return
end

local chikorita = gold.content.pokemon:get("CHIKORITA")
local normalVsGhost = gold.content.type_chart:get("NORMAL>GHOST")
local spritePath = gold.assets:path(chikorita.spriteFront)

for id, record in gold.content.pokemon:each() do
  -- ids are returned in deterministic lexical order
end
```

`view.version` and `view.generation` identify the selected dataset.
`view.content` exposes the same registry names, aliases, generation routing,
and data-only record shapes as `mod.content`, but only `get`, `has`, and
`each`. Returned records are detached copies and cannot mutate either dataset.
Every generated base record passes the selected generation's existing public
schema before it is returned; extractor metadata beside record maps stays out
of the registry id space and is reserved against `register`, `override`,
`patch`, and `remove` writes through the active registry. A malformed record
makes `get` return nil, `has`
return false, and `each` return no rows, and invalidates that dataset view.
Records containing functions, userdata, threads, metatables, or cycles are not
exposed. Each open call receives an independent facade, so one mod cannot
replace another mod view method. Canonical boot shaping is included, such as
Gen 1 defaults and Yellow corrections, and Gold's Foresight matchup rows and
derived `held_items`. Gold, Silver and Crystal also expose their overworld
emote sheets as `content.field:get("emotes")`, path strings for
`view.assets:path` / `info` that include the fishing pose `fishing` and
Crystal's `fishingFemale`; the same key is patchable in game.

`open` checks the completion marker, exact version-specific file inventory,
source/cache boundary, and file-size bounds without reading or decoding the
semantic modules. A root is read, bounded-decoded, normalized, and cached only
when a content operation first needs it. Each later view operation rechecks
readiness and the source bytes behind already cached roots; unchanged roots are
not decoded again. Missing, partial, and stale imports return
`nil, "not_imported"`. Malformed syntax, a resource-limit violation, or a
record that fails the public schema is discovered on first root access and
fails that operation closed; a later `open` against the same source returns
`nil, "invalid_cache"`. Generated modules use a bounded literal-only grammar
and are never executed. No raw ROM bytes or generated source are exposed.
`view.assets:path(relative)` and
`view.assets:info(relative)` accept only `assets/generated/...` paths and
keep them under the selected version cache prefix. `modkit lint` accepts a
quoted `assets/generated/...` literal passed straight to a view's
`assets:path` or `assets:info`; any other cache path in a mod file, including
`mod.assets:path("assets/generated/...")`, still fails MK301. The API never changes
`mod.game`, the active `Data` table, `GameVersion`, or cache mount state.

## Gen 3 PNG overrides

FireRed, LeafGreen, Ruby, Sapphire and Emerald use the same mod search order
as Gen 1 and 2. Find the original in `<version>/data/generated/gba/`.
Copy its path starting at `gba/` under your mod's `overrides/` folder.
Enable the mod and restart the game. Leave the imported files alone.

For example, open `map_tree/maps/PalletTown/header.json` in FireRed.
It lists dimensions, events, script references and both tileset names.
`gTileset_General` is shared. Edit `gTileset_PalletTown` for the local art.

```text
overrides/gba/map_tree/tilesets/gTileset_PalletTown/tiles.png
overrides/gba/trainers/front/professor_oak.png
overrides/gba/pokemon/front/bulbasaur.png
overrides/gba/pokemon/back/charizard.png
overrides/gba/ow/red_normal.png
```

- Tilesets are 128 pixels wide, 16 tiles across. Keep the original height
  (40 pixels for Pallet Town) and the 8x8 tile order. Save an 8-bit indexed,
  non-interlaced PNG with indices 0 to 15. Disable palette optimization.
  The PNG shows one ROM palette for preview. Each metatile selects its own
  bank in game. Paint by index, keeping 0 clear on upper layers. Editing
  palette colors alone has no effect. Animated cells still use ROM frames.
- For sprites use an 8-bit PNG with transparency. Keep the exact sheet
  size, frame order and vertical stacking. Trainer and Pokemon frames are
  64x64, icons are 32x32 per frame. Red's walking sheet is 16x640.
  Shiny, alternate forms and Emerald's 64x128 `front_anim` sheets have
  separate paths. Change both the static and animated art when applicable.
  Dynamic effects such as Spinda spots have separate source data.
- `grid.bin` and `border.bin` contain little-endian map words. Use the map
  registry below for layout edits. `metatiles.bin`, `attributes.bin` and
  `palettes.bin` retain tile references, collision/layer flags and BGR555
  banks. The renderer keeps packed `.idx` and `.rgba` files for fast loads.
  These are not PNG override targets. Files such as `audio/songs/mus_pallet.bin`
  contain M4A sequence data. Unnamed song slots use `unused_<id>.bin`.

## Editing maps in Tiled

Maps are data, not assets, so they can be authored in a real map editor and
exported as a mod. `tools/tiled_export.py` builds a
[Tiled](https://www.mapeditor.org) workspace out of the imported ROM cache:

```sh
python3 tools/tiled_export.py          # -> build/tiled/ (gitignored)
```

Open `build/tiled/gen1.tiled-project`, edit any of the 222 maps (or
`kanto.world` for the stitched overworld), and export with the
`gen1-mod-export` extension - one map file, or a whole loadable mod folder.
An edited vanilla map becomes a `mod.content.maps:patch` carrying only the
fields that moved; a new map becomes a `:register`. See
`docs/new-features.md` and the extension's own README.

On Gen 3 the same registry takes metatile grids: `blocks` (a full grid of
pret `map.bin` words; a register or override with it also needs `width`,
`height` and a `pair` copied from an existing map, while a patch keeps the
map's own size, pair and border), and `cells`
(`{ x, y, metatile, collision?, elevation? }`) to repaint single cells of a
vanilla map. A map registered without `blocks` draws only when the cache
already holds a layout for its id. An editor feature-detects both
with `mod:supports("content", "maps.blocks")` and
`mod:supports("content", "maps.cells")`; an engine without them answers
`false`. The rules are in `CONTRIBUTING-mods.md` section 4c.

## Read-only map overviews

`mod.world:mapOverview()` returns collision `rows` at map-cell resolution,
optional visual `tileRows` at 2x resolution, and optional `tileDetailRows` at
4x resolution. Visual rows contain Game Boy shades from `"0"` (lightest) to
`"3"` (darkest); their matching width and height fields describe the grid.
`markers` contains active `{ kind, x, y }` points in map-cell coordinates for
`warp`, visible `item`, and untaken `hidden` locations. All fields are
read-only snapshots; mods choose which layers to render. Red and Gold expose
the same contract while applying their own object and event visibility rules.

### Active Gen 1 block checks

Red, Blue, and Yellow expose
`mod.world:activeBlockAt(mapId, blockX, blockY)`. It returns the numeric block
ID at one zero-based block coordinate only when `mapId` is the active map.
The value is a scalar snapshot: changing it cannot change the map. This lets a
mod compare a small runtime map signature before it applies a lawful authored
replacement, without reading the mutable map or ROM cache through engine
internals.

The method fails closed. Before an overworld exists it returns
`nil, "no overworld"`; for a different active map it returns
`nil, "map is not active"`; non-numeric, non-finite, or fractional coordinates
return `nil, "invalid block coordinates"`; and negative or out-of-range
coordinates return `nil, "block coordinates out of bounds"`. An unavailable
or malformed active block returns `nil, "block unavailable"`. The caller must
require every expected cell to match before changing presentation. This method
is Gen 1-only; Gold callers receive no parity promise for it.

The same unavailable result covers missing or sparse active block storage and
an accessor result that does not match its validated active block slot.

### Conditional map occupancy

`map.occupancy_allowed` is a narrow Gen 1 hook around a map script's vanilla
decision to eject the player from an otherwise valid loaded map. Its first
call site is the post-departure `VERMILION_DOCK` branch. The ship has already
been erased when the hook runs, and the hook does not replace or suppress any
base or peer map handler.

The wrapper receives `(next, game, context)`. The dock context is a copied
`{ mapId = "VERMILION_DOCK", reason = "ss_anne_departed", gameVersion, x, y }`
record. Vanilla returns `false`. Return exactly `true` to allow the player to
remain; every other value denies occupancy and preserves the normal message
and warp. A composable wrapper calls downstream first and only adds its own
permission:

```lua
mod.hooks:wrap("map.occupancy_allowed", function(next, game, ctx)
  local allowed = next(game, ctx)
  local mine = ctx.mapId == "VERMILION_DOCK"
    and ctx.reason == "ss_anne_departed"
    and myPublicEligibilityCheck(game)
  return allowed == true or mine == true
end)
```

With no wrapper, the hook allocates no context and vanilla behavior is
unchanged. A throwing wrapper is isolated by the normal hook bus. A nil,
string, number, table, or other malformed final answer fails closed. Disabling
or uninstalling the permitting mod therefore restores vanilla ejection without
changing the S.S. Anne story flag or restoring the ship.

Normal hook-chain ownership applies: a wrapper that does not call `next`
intentionally owns the final answer and does not run lower-priority wrappers.
Permission wrappers must call `next` as shown above to compose. A noncompliant
wrapper that returns false without calling `next` safely denies occupancy and
can suppress downstream permission by this standard rule. A malformed answer
also fails closed and cannot force occupancy.

## Party ordering

Companion UIs and alternate party screens can call
`mod.world:canReorderParty()` before offering a reorder action, then
`mod.world:reorderParty(fromSlot, toSlot)` with one-based party slots. The
operation is accepted only during idle overworld play; menus, movement,
scripts, battles, and transitions leave the party untouched.

## Contextual field actions

`mod.world:availableFieldActions()` returns the field items and moves that can
start at the player's current position. Both games expose `bicycle`, `fish`,
`cut`, `surf`, `strength`, `flash`, `dig`, and `teleport`; Gold additionally
exposes `headbutt`, `whirlpool`, `waterfall`, `sweet_scent`, and the
contextual `squirtbottle` key item. Red additionally exposes `softboiled` with
eligible `sources`; each source contains its eligible `targets`. Fishing rows
include the owned rods that are valid choices. The list is empty while the
world is busy, and omits an action whenever its item, move, badge, terrain, or
engine state forbids it.
The optional second return is `"world is busy"` during transient input locks
or `"no overworld"` before a playable world exists.

Call `mod.world:useFieldAction(id, opts)` to perform a listed action through
the active game's own field-item path. Fishing accepts `{ rod = "OLD_ROD" }`
and chooses automatically when only one rod is available. Red's `softboiled`
accepts one-based `{ sourceSlot, targetSlot }` values copied from its action
record. Invalid, stale, and busy requests return `nil` plus a reason without
changing game state. Mods do not need generation-specific badge, terrain,
bike, fishing, or field-move
logic. Action lists are extensible; callers should render the records they
understand and ignore unknown ids rather than assuming a fixed list length.

Red exposes FLY separately because it requires a destination picker:
`mod.world:canFly()` reports whether FLY is eligible at the current location,
and `mod.world:flyTo(mapId)` accepts only a visited destination from the native
Fly town list. Gold does not expose these two methods yet.

## Self-driven world actors

`mod.world:spawnNpc()` returns a handle whose `scriptMove` queues onto the
overworld's scripted-movement list. A non-empty list is how the overworld
knows a cutscene is running, so it gates player input for as long as the
actor walks -- right for Oak marching to his lab, wrong for an actor that
moves on its own schedule (a networked player's ghost, an ambient walker).
Five handle methods drive one without that lockout:

On Gold/Crystal, the compatible form is
`mod.world:spawnNpc(mapId, objectDefinition)`. It returns the generated object
ID string (for example, `CHERRYGROVE_CITY_obj_2`), which can be resolved with
`mod.world:npc(mapId, id)`. The later `world.interacted` payload keeps the
cross-generation shape and puts the live object in `ev.target`; read
`ev.target.id` rather than `ev.npcId`.

```lua
local ghost = mod.world:spawnNpc({ map = "ROUTE_1", x = 5, y = 7,
                                   sprite = "SPRITE_RED" })
if ghost:canStep("up") then ghost:stepNow("up") end   -- one tile, now
if not ghost:isMoving() then ghost:placeAt(9, 3, "down") end  -- snap, no walk
ghost:setPassable(true)                               -- walk-through
```

`stepNow(dir)` sets the same per-tile state `scriptMove` does, minus the
queue. It deliberately does **not** check collision: a caller replaying a
move that was already decided elsewhere (validated on a peer's machine, or
authored) would let the two copies disagree about where the actor is if this
re-judged it. Ask `canStep(dir)` first when you do want the map's opinion.
`placeAt(x, y, facing)` snaps with no animation and clears any step in
flight, for a warp arrival or a resync too far gone to walk off.
`isMoving()` lets a driver pace itself instead of stomping a move already
running. `setPassable(flag)` is the flag `Collision.occupied` skips (the
engine's own user is Yellow's companion Pikachu); a passable object still
draws and can still be talked to.

An object spawned this way carries no `TEXT_*` id, so the vanilla talk path
has nothing to say for it. The **`world.talk`** hook is the A press on an
object, raised before the map's text tables get it:

```lua
mod.hooks:wrap("world.talk", function(next, ow, target)
  if mine(target) then
    say(target)        -- the mod answers for an object it owns
    return             -- ...by not calling next()
  end
  return next(ow, target)   -- everything else falls through unchanged
end)
```

With no subscriber the A press reaches `talkTo` exactly as before. An object
mid-step raises no hook, matching the vanilla gate.

`handle:setAppearance(spriteId)` swaps a live NPC to another registered
sprite (its own sheet, frames and anchors) without touching its identity,
cell, step in flight or passability. Every handle method here works the same
on Gen 1 and Gen 2.

### Live map neighborhood

`mod.world:liveMaps()` returns the active map plus every connected map the
engine is currently drawing, as `{ mapId, ox, oy, active }` rows (`ox`/`oy`
are pixel offsets from the active map). Two events bracket each rebuild:

- `world.live_maps_preparing` `{ mapId, maps }`: the neighborhood is known
  but connected-map ghosts are not built yet. `spawnNpc`/`removeNpc` here
  land in this same pass, so a dynamic actor exists before its ghost does.
- `world.live_maps_updated` `{ mapId, maps }`: ghosts are materialized.

`mod.world:npc(mapId, id)` also resolves ghosts on a live neighbor map, and
the same pooled NPC becomes the real one when the player crosses the seam.
Both fire on map load and on survey-zoom resizes (and, in Gen 2, on the
hourly object refresh), so handlers should be idempotent.

## Adopting an already-paired link session

`LinkState.newFromSession(game, transport, mode, isHost, opts)` starts a link
session on a transport that is *already* paired, skipping the address/code
entry UI while keeping the hello and fingerprint compatibility exchange
intact. `transport` is anything `Session` accepts, which is what lets a mode
tunnel a battle through its own connection rather than opening a second one.

When the battle finishes, **`link.battle_ended`** reports the outcome:

```lua
mod.events:on("link.battle_ended", function(ev)
  -- ev = { result, myParty, theirParty, peerName, role }
end)
```

The party copies are the point. Cable rules leave the real party untouched,
so a mode built on link battles -- a tournament ladder, a battle royale --
has no other way to learn what the fight cost, and by the time the state
unwinds the battle object is gone. `role` is `"host"` or `"guest"`.

Two smaller pieces support the same shape of mode. `Game:startNewGame(opts)`
is the title screen's NEW GAME closure made callable, with `opts.intro =
false` to land straight in the world -- a mode that hands out its own starting
state has no use for Oak's speech. `CodeEntry.new` takes an optional
`{ length = , charset = }`, so the slot-scrub widget that enters a link code
can also carry a room code or an address.

## Items on the link cable

A link battle runs under cable rules -- no items -- and keeps them by
default. A mode built on link battles can ask for the bag back:

```lua
local battle = LinkBattle.newHost(game, net, {
  myParty = packed, theirParty = theirPacked, theirName = name, seed = seed,
  items = true,      -- the bag opens; an item is the turn's action
})
```

With `items`, the FIGHT menu's ITEM row opens the vanilla bag against the
lockstep copies (the target picker offers `battle.playerParty`), the effect
lands through `ItemEffects.use` as in any fight, and instead of the AI's
reply the item rides the wire as the turn's action. Both machines -- and a
spectator -- resolve it before switches and moves: the other side applies
the same effect to its own copies of that side (`src/link/LinkItems.lua`),
prints "<name> used <ITEM>!" and the effect's lines, and the per-turn state
hash still agrees. The side that used the item makes no attack that turn.

Set it on **both** machines, as with `turnLimit`: a peer that did not opt in
never sends one, and one that receives an item it cannot decode desyncs on
the next hash. What the bag allows is what a trainer battle allows --
medicines, X items, the flute; balls, the doll, stones, TMs and candy are
refused. `turnLimit`'s clock ticks only at the menu, so it waits while the
bag is open. Gen 1 only; `LinkBattle2` keeps its cable rules. RFC 0021.

## Read-only battle snapshots

`mod.battle:snapshot()` returns `nil` outside a battle and a copied battle
record while one is active. Gen 1 (Red, Blue, and Yellow) and Gold expose the
same core fields:
`revision`, `kind`, `catchable`, `prompt`, `message`, `turn`, `player`,
`enemy`, `party`, `moves`, and `items`. Pokémon, moves, messages, and items in
the result are detached records; changing them cannot change the battle.
`revision` stays stable while the visible battle context is unchanged and
advances when it changes, so a UI can skip rebuilding an identical view.

Pokémon records contain `species`, `name`, `level`, `hp`, `maxHp`, `status`,
and `active` (plus `slot` in `party`). Move records contain `slot`, `id`,
`name`, `pp`, `maxPp`, `type`, `power`, `accuracy`, and `disabled`. Gen 1 also
reports the actual ruleset-aware `displayPower`, `hitChance` percentage, and
`effectiveness` multiplier (`10` neutral, `20` super-effective, `5`
resisted). Item rows contain `id`, `name`, `count`, `ball`, `needsTarget`, and
an optional stock `catchChance` percentage.

`prompt` describes the currently visible choice (`menu`, `moves`, `party`,
`advance`, `safari`, or `mimic`) and is `locked` when another screen or battle
phase owns input. Generation-specific features remain optional: Gen 1 includes
battle medicine, balls, catch previews, Safari balls, and Mimic choices. Gold
exposes balls and their exact stock catch previews; targeted medicine remains
screen-owned and is omitted rather than guessing at its pocketed PACK flow.
Callers should ignore unknown fields and tolerate absent optional ones.

## Battle menu intents

`mod.battle:submit(intent)` applies a validated choice to the snapshot the mod
just read. Every intent needs a mod-owned, strictly increasing positive
integer `id` and the latest snapshot `revision`. Stale, replayed, covered, or
invalid choices return `nil` plus a reason without changing the battle.

The shared Red, Blue, Yellow, and Gold intents are:

- `{ kind = "menu", choice = "fight" }` (`party`, `item`, and `run` are the
  other accepted choices)
- `{ kind = "move", slot = 1..4 }`
- `{ kind = "back" }` while the move menu is active

Red, Blue, and Yellow also expose their generation-specific choices:

- `{ kind = "safari", action = "ball" }` (`bait`, `rock`, and `run` are the
  other accepted actions)
- `{ kind = "mimic", index = 1 }` using an entry's snapshot `index`

Menu choices and moves use the same engine methods as the native controls;
`party` and `item` open the native screens rather than exposing or duplicating
their mutable logic. Tutorial, link, forced, stale, and covered battle states
refuse core intents. Use `mod.input` for ordinary text advance.

## Battle rule hooks

Two decisions the OPTION screen and the cart make for the player, which a game
mode can make instead (RFC 0015). Neither writes the player's saved
preference, so a mode can hold a rule for as long as it is active and hand the
player's own setting back untouched.

`battle.style` wraps the SHIFT/SET read at the moment the foe's Pokémon faints
and the engine would offer a free switch:

```lua
mod.hooks:wrap("battle.style", function(next, battle)
  if myMode.active then return "set" end   -- no "will you change POKéMON?"
  return next(battle)                      -- the OPTION row, as today
end)
```

Return `"set"` or `"shift"`; anything else reads as the vanilla answer.

The hook runs in Gen 1–3. Red, Blue and Yellow ask it on every
trainer replacement; the other games ask at the point the cart reads the option
bit, after its own link, party-size and fainted-mon gates, so a battle that
would never offer the switch never calls it there. `battle` is the generation's battle
state (the Gen 2 battle screen in Gold, Silver and Crystal, the Gen 3 battle
state in FireRed, LeafGreen, Ruby, Sapphire and Emerald), and `next(battle)`
answers in lowercase everywhere even though Gen 2 stores the option as
`"SHIFT"`/`"SET"` and Gen 3 as a number.

`catch.nickname` wraps the `AskName` prompt after a capture (party or box),
the same question `pokemon.before_give`'s `gift.nickname` already answers for
script gifts:

```lua
mod.hooks:wrap("catch.nickname", function(next, mon, ctx)
  -- ctx = { battle = <BattleState>, name = <display name>, game = <Game> }
  if myMode.active then return false end        -- keep the species name
  if myNames then return myNames[mon.species] end -- a string names it, no prompt
  return next(mon, ctx)                         -- true: ask, as today
end)
```

`false` keeps the species name with no prompt. A string is the nickname with
no prompt, clipped to the naming grid's ten characters (an empty string names
nothing). Anything else queues the prompt.

The hook fires on wild captures in Gen 1–3, after the mon is stored
and at the moment the cart would ask. In Gold, Silver and Crystal ctx is the
same `{ battle, name, game }`, `mon` is the native Gen 2 mon, and the hook
runs before `pokemon.caught`. In FireRed, LeafGreen, Ruby, Sapphire and
Emerald it runs after the new-dex page, `mon.species` is the numeric species,
and ctx adds `species` (name) and `speciesId` (number); the party
`pokemon.caught` has already fired, the PC one fires after the hook. Under API
3, this hook receives the portable mon record. A skipped question on a
full party still prints the sent-to-PC line, naming the mon by the nickname
the hook gave it.

## Party-full custody at a catch

When a capture lands on a full party, the cart deposits the mon in storage
without a question. `catch.party_full` (RFC 0018) lets a mode stand in front
of `SendNewMonToBox` and take custody instead:

```lua
mod.hooks:wrap("catch.party_full", function(next, ctx)
  -- ctx = { battle = <BattleState>, mon = <Pokemon>, name = <display name>,
  --         game = <Game> }
  if myMode.active then
    takeCustody(ctx.mon)   -- the mon is the mod's problem now
    return true            -- nothing is deposited
  end
  return next(ctx)         -- false: deposit, as today
end)
```

A truthy return skips the box entirely -- the mon is neither in the party nor
in any box, and `pokemon.caught` reports `destination = "mod"` so the mode can
find its own custody again. Anything falsy deposits into the current box as
always.

The hook runs in Gen 1–3, only when the party is full. A claimed
catch is still marked in the #DEX, but nothing asks for a nickname and no
sent-to-PC line prints. On Red, Blue, Yellow, Gold, Silver and Crystal the
cart refuses to throw a ball when the party and the current box are both full,
before any catch, so the hook never sees that case whatever a mod would
answer. In Gold, Silver and Crystal ctx is the same `{ battle, mon, name, game }`
with `battle` the Gen 2 battle screen. In FireRed, LeafGreen, Ruby,
Sapphire and Emerald `mon.species` is the numeric species and ctx adds
`species` (name) and `speciesId` (number), as `catch.nickname` does. Under API
3, `ctx.mon` is the portable mon record.

## Balls in trainer battles

On the cart a ball thrown in a trainer battle is blocked ("The trainer blocked
the BALL! Don't be a thief!"). In Gold, Silver and Crystal
`battle.trainer_ball` lets a mod lift that block and turn the throw into a
real catch attempt at the trainer's active mon:

```lua
mod.hooks:wrap("battle.trainer_ball", function(next, ctx)
  -- ctx = { battle = <Battle>, screen = <BattleState>, ball = <item id>,
  --         mon = <the trainer's active mon>, trainer = <trainer record>,
  --         game = <Game> }
  if myMode.thiefAllowed then return true end
  return next(ctx)            -- false: the trainer blocks the ball
end)
```

The catch rate, the full-storage refusal and every specialty ball work as in
the wild. A catch gives the mon to the player exactly like a wild one (#DEX,
party or box, nickname, `catch.party_full`), and `pokemon.caught` reports
`stolen = true` and `trainer`. The battle does not end: the mon's roster slot
counts as gone without a faint line or exp (`battle.catch_exp` still decides
that), the trainer sends the next mon, and taking the last one beats the
trainer -- win text, prize money, Pay Day -- with the battle ending as a
`win`. The hook is never asked in a link battle or the Battle Tower. Red,
Blue and Yellow keep the block.

## Yellow's partner species

Yellow picks the player's partner by species plus the player's OT ID and name, as the cart's `IsThisPartyMonStarterPikachu` does. That covers the follower, happiness and mood, the PC refusals, the surfing sprite, the recorded cries and PIKACHU VOL, the evolution-stone refusal, the Oak's Lab gift and the Pallet Town grass battle. `partner.species` names the species:

```lua
mod.hooks:wrap("partner.species", function(next, ctx)
  return "CLEFAIRY"
end)
```

`ctx` is `{ save, game }`. With nothing wrapped the answer is `PIKACHU`. Return a species id; any other value keeps `PIKACHU`. The hook is asked on Yellow only, so Red and Blue always answer `PIKACHU`. The cry paths ask with no save, so `ctx.save` and `ctx.game` can be nil; answer from the mod's own state. The OT check still applies, so a gift or wild mon of the partner species from another mod is an ordinary mon. The title screen, the Oak speech demo and the follower sheet have their own seams.

## Gifts

`pokemon.before_give` fires just before a scripted gift is built, and a
listener may rewrite it:

```lua
mod.events:on("pokemon.before_give", function(gift)
  -- gift = { ctx = <script ctx>, species = <species>, level = <n>,
  --          isEgg = <bool>, nickname = <string or nil> }
  if gift.isEgg then return end
  gift.species, gift.level = "MEW", 5
  gift.nickname = "LUCKY"   -- names it and skips the nickname prompt
end)
```

`species`, `level` and `nickname` are read back; an unknown species or a
non-number level keeps the script's value, and the nickname is clipped to ten
characters. On Gen 1 and Gen 2 any string in `nickname` skips the nickname
prompt. Eggs fire too with
`isEgg = true`; their nickname stays `EGG` and only the species (and on Gen 2
the level) is read back.

- Red, Blue and Yellow: every `give_pokemon` script row. `ctx` is the script
  ctx and `species` the Gen 1 species id. There are no eggs.
- Gold, Silver and Crystal: `givepoke` (starters, Eevee, Tyrogue, Dratini,
  Spearow and the Game Corner prizes), Shuckie, and the eggs (`giveegg`, the
  Odd Egg and the Day-Care egg). `ctx` is `{ game, save, world }` (plus
  `runner` from a special); the Day-Care egg sends `{ game, save }` with no
  `world`. `species` is the Gen 2 species id, and a trainer
  gift (Kenya, Shuckie) arrives with its own `nickname` already set.
- FireRed, LeafGreen, Ruby, Sapphire and Emerald: `givemon`, `giveegg` and the
  Day-Care egg. `species` is the species name, `speciesId` the number, and an
  egg's `level` is always 5.

Under API 3, this hook receives the portable species ID. The script's own
"received X" line prints before the gift is built, so it names the species
the script asked for.

## Effective wild-encounter distribution

`encounter.roll` and `encounter.species` transform one wild-encounter draw;
neither gives a mod a way to ask what the distribution looks like without
rolling it. `encounter.table` and `mod.world:effectiveEncounters` are the read
side of that pair (RFC 0019): a hook that transforms a whole distribution
instead of one draw, and a query that runs it with no RNG and no side effects.

```lua
mod.hooks:wrap("encounter.table", function(next, dist, ctx)
  -- dist = { [speciesName] = weight, ... }; ctx.mapId, ctx.terrain match
  -- encounter.roll/encounter.species; ctx.preview = true; ctx.rng is absent
  if myMode.bias(ctx.mapId) then dist = myMode.reweight(dist) end
  return next(dist, ctx)
end)

local info = mod.world:effectiveEncounters("ROUTE_29", "grass")
-- info = { chance = 0.6, dist = { RATTATA = 51, PIDGEY = 51, ... } }
```

`terrain` is `"grass"`, `"water"`, or (Gen 1 only) `"indoor"`, the same values
`encounter.roll`'s own `ctx.terrain` already uses. On Gen 2, an optional third
argument, `{ daytime = "NITE" }`, previews a specific time of day instead of
the save's actual current one; grass genuinely has three different
distributions per map there. `effectiveEncounters` reflects an active Gen 2
swarm but not a roaming legendary, which overrides a single step at roll time
rather than the table itself.

## Rendering pipelines

Most registries hand the engine *content*. `render_pipelines` hands it
*drawing*: a pipeline is a display mode a mod owns, which may replace the
overworld's world pass with geometry of its own and/or post-process the
finished image. `mods/voxel_world` is the worked example - a 3D diorama
overworld plus a tilt-shift miniature pass, in about 120 lines of glue over
its renderer.

A record declares what the mode *is*; the engine
(`src/render/Pipelines.lua`) supplies everything about *being a display
mode*: the OFF/1/2/3 ladder, an options row next to TILT, a hotkey,
persistence in `save.options.pipelines`, and the rule that a world pipeline
and the engine's own TILT are mutually exclusive.

```lua
mod.content.render_pipelines:register("diorama", {
  label = "DIORAMA",                    -- options row label
  levels = { "OFF", "15", "35", "50" }, -- ladder; defaults to OFF/ON
  hotkey = "6",                         -- checked after the engine's keys
  priority = 20,                        -- highest eligible wins the world
  available = function() return Renderer3D.ok() end,
  update = function(dt, level) Camera.ease(dt, level) end,
  drawWorld = function(ctx) return renderScene(ctx) end,
})
```

Three draw stages, each optional; a record needs at least one:

| stage | signature | runs |
| --- | --- | --- |
| `drawWorld` | `(ctx) -> canvas \| nil` | instead of the flat/tilt world pass |
| `worldPresent` | `(canvas, ctx) -> canvas` | over the world, **before** the UI composites |
| `present` | `(canvas, ctx) -> canvas` | over the whole frame, world and UI alike |

`worldPresent` is the one to reach for when an effect must leave dialog
boxes and menus crisp - a depth-of-field or colour grade on the world only.
`present` is for effects that genuinely own the screen, like a CRT curve.

`ctx` carries the frame: `state`, `cam`, `vw`/`vh` (world-pixel view),
`width`/`height` (window pixels), `scale`, `level`, `paletteFor(map)` and
`spriteColors(map)`. It also carries `ctx.drawFx(project, scale)` - call it
with your own projection and the engine draws every active field effect
(the "!" bubble, the Poké Center heal machine, the Fly bird, the fishing
rod, Rock Tunnel darkness) at its correct anchor under your camera. There
is exactly one copy of each effect, so a new engine effect works in your
pipeline without you touching anything.

Three rules worth knowing:

- **`gate` governs input, never the draw.** It decides whether the player
  may *change* the mode (default: free-roam overworld only). A mode that
  stopped rendering during a warp would flash the flat 2D world every time
  the player walked through a door.
- **`available` is re-read every frame** and is the only thing that decides
  whether the mode can render at all. Answer `false` on a headless run or a
  driver with no depth canvas and the engine silently keeps the vanilla 2D
  path - which is why shipping a pipeline enabled is safe.
- **A callback that throws retires its pipeline**, attributed to your mod in
  the manager's error feed, and the frame falls back to 2D. A broken
  renderer costs the player a display mode, never the game.

Returning `nil` from `drawWorld` is a normal answer meaning "not this
frame"; the engine draws the vanilla world instead.

### Gen 3 field

On Gen 3 a pipeline's `drawWorld` stays inert unless its record says it
understands Gen 3's `ctx`, with `gen3 = true`. With no such pipeline switched
on, the engine draws the Gen 3 field exactly as before. More record fields
matter on Gen 3:

| field | meaning |
| --- | --- |
| `gen3` | `drawWorld` may claim the Gen 3 field |
| `required` | always on: never below level 1, and an optional world pipeline cannot switch on over it. Higher levels stay reachable. A one-label ladder (`levels = { "ON" }`) is fine |
| `defaultLevel` | level before the player has chosen one (default 0, OFF) |
| `keepTilt` | being on leaves the engine's Tilt alone, for a pipeline projecting through it. Without it, a world pipeline and Tilt switch each other off, and a `required` one refuses Tilt from the Gen 1 and Gen 3 options menus and the Gen 3 Tilt hotkey |
| `actors` | `"engine"` (default) or `"mod"`, or `(level) -> string`. See below |
| `ownsField` | while on, the pipeline owns the field outright: every field frame is its own, battle transitions included, and a frame it does not draw is black, never the engine's own map. See below |

The Gen 3 options menu lists a pipeline only when it has `present`, so a
world-only pipeline is switched by its `hotkey`, `defaultLevel` or `required`.

The claim is decided before anything draws, so `available` must answer from
state it already has. On a claimed frame:

- The engine runs `FieldView.prepareFrame` in place of its ground pass: map
  connections, camera, tile animation and caches stay current, but nothing is
  drawn as ground.
- `ctx.worldCanvas` starts transparent and still receives what the engine
  draws over the ground: the screen-space field effects (heal machine, Sweet
  Scent, Itemfinder), world-layer sprites and BG, and screen wipes. Draw it
  over your image to keep them, with `love.graphics.setBlendMode("alpha",
  "premultiplied")` since it starts transparent. Flash's glow still arrives
  as `Renderer.screenVeil`.
- With `actors = "engine"` the engine draws the characters into
  `ctx.renderer.uprightCanvas`, and your pipeline composites it. With `"mod"`
  it does not, and your pipeline draws them, for example with
  `FieldView.draw(ctx.game, ctx.vw, ctx.vh, { actorsOnly = true, billboard = true })`.
- The returned canvas is the whole world: the engine's compositor blits it
  and skips `worldCanvas` and `uprightCanvas`. A canvas of `ctx.width` x
  `ctx.height` is drawn 1:1; any other size is stretched over the view with
  linear filtering, so a reduced-resolution scene can be returned as is. A
  `render.compose` hook can tell a claimed frame from `ctx.worldOverride`,
  which may be that smaller canvas.

On Gen 3, `ctx` carries `claimed = true`, `level`, `actorMode`, `transition`, `game`,
`vw`/`vh` (the field view in GBA pixels), `cam` (`x`, `y`: the field camera)
and `generation = 3`, plus the frame metrics `render.compose` gets: `renderer`,
`rects`, `worldCanvas`, `uiCanvas`, `width`/`height`, `scale`, `Sx`/`Sy`,
`dpiX`/`dpiY` and `viewX`/`viewY`/`viewWidth`/`viewHeight`.

Returning `nil` from `drawWorld` hands that frame back, and the engine draws
the vanilla ground (and the characters, when the pipeline owned them). Battle
transitions, battles, full-screen menus and shop views never reach the claim.

With `ownsField = true` the engine's own map never shows while the pipeline is
on (a `required` one counts as on from the moment it is registered), including
the display's error fallback. Battle transitions are claimed too: `ctx.transition`
is true then, and the engine's transition effect still draws into
`ctx.worldCanvas` (some effects clear it to black first), so skip that canvas
or bring your own transition. A frame the pipeline does not draw, because
`drawWorld` returned `nil`, `available` said no, or it threw and was retired,
is a black field with no characters, and `Display.blankFrames` counts it. A
retired pipeline is tried again the next time options are applied; until then
the field stays black, with its error in the mod manager. Battles, full-screen
menus and the map behind a shop's lists are unchanged.

### Gen 4 and 5 field

HeartGold, SoulSilver, Black and White take the same records. `drawWorld` needs `gen4 = true`
or `gen5 = true` there, and its `ctx` describes a 3D camera. See
[render pipelines](mod-api-ds.md#render-pipelines) in the DS guide.

## Variable-size overworld sprites

The `sprites` registry keeps the vanilla 16x16 grounded walker as its default,
but a mod can describe any frame rectangle and anchor for player characters,
NPCs, followers, mounts, vehicles, bosses, or other field actors:

```lua
mod.content.sprites:register("SPRITE_COMPANION", {
  image = "mods/example/companion.png", -- one frame per row
  frames = 6,
  walker = true,
  frameWidth = 32,
  frameHeight = 32,
  anchorX = 16, -- frame-relative bottom-center anchor
  anchorY = 32,
})
```

`frameWidth` and `frameHeight` are sheet pixels. `anchorX` and `anchorY` are
measured from each frame's top-left; when omitted they default to the frame's
horizontal center and bottom edge, so a larger sprite grows upward while its
feet stay on the same world cell. Omitting all four fields is exactly the
vanilla 16x16 placement. The normal player/NPC/follower draw paths consume
these values automatically, including horizontal flips and the fishing pose.

Custom render pipelines can use the same geometry without reproducing the
pose rules:

```lua
local geometry = sprite:getPoseGeometry(facing, walkPhase, stepFlip)
-- geometry.quad, .x/.y/.width/.height, .anchorX/.anchorY, .mirror
local originX, originY = sprite:getScreenOrigin(px, py, camX, camY)
```

`getFrameGeometry(frame)` is the corresponding accessor for a specific
zero-based sheet frame. Both accessors return fresh tables and share the
renderer’s frame selection and mirror conventions.

## Battle sprite scaling

The enemy's front pic draws at 1x and the player's back pic at 2x, the way
the Game Boy did. A mod can override either, per species or per image.

Per species, on the `pokemon` record:

```lua
-- MEW's back pic renders 1.5x; its front pic is untouched
mod.content.pokemon:patch("MEW", { battleScaleBack = 1.5 })
```

`battleScaleFront` scales the enemy pic, `battleScaleBack` the player pic;
both take a number in `0.25 .. 4.0`. Both work on Gen 1 and Gen 2 under
`api` 2 and `api` 3. Gen 3 has no species pic scale: an `api` 3 write there
returns `nil, reason`.

Per image, on the `battle_sprite_scales` registry, keyed by the asset path
exactly as the data references it:

```lua
mod.content.battle_sprite_scales:register("abra_back", {
  path = "assets/generated/battle/back/abrab.png",
  scale = 1.5,
})
```

An image-level entry beats the species scale for that one pic, and it is
the only way to scale a pic that is not species-keyed - the player's
trainer back sprite, held on screen until "Go!", is a bare image path.

The resolution order at draw time is **image-level → species-level →
default** (1x front, 2x back).

- **The pic stays grounded at every scale.** The player pic keeps its feet
  flush on the text-box top (`y = 96`); the enemy pic keeps its bottom edge
  and horizontal centre pinned in its 7×7 slot. A larger pic grows upward
  and outward from that anchor, never off the shelf.
- **Scaling composes with the send-out grow.** The `AnimateSendingOutMon`
  ball-to-pic grow multiplies your scale through each stage, so a rescaled
  mon still grows into place from the ball, grounded the whole way.

## Installation-scoped generated cache

Generated data derived from a validated user source often belongs to the mod
installation rather than to one Pokémon save. `mod.cache` is that namespace:

```lua
local ok, err = mod.cache:write("extract/v1/arena.bin", encodedArena)
local bytes, err = mod.cache:read("extract/v1/arena.bin")
local info = mod.cache:info("extract/v1/arena.bin")
mod.cache:delete("extract/v1/arena.bin")
```

The physical root is engine-owned (`mod_cache/<mod-id>/`) and never exposed to
the mod. Keys are safe relative paths and a single write is capped at 64 MiB.
The cache does not rewind with checkpoints and is not scoped to game version,
slot, or playthrough. The mod owns its generated format, fingerprints, rebuild
policy, and completion marker; the engine treats the bytes as opaque data.

Use `mod.storage` instead when the data belongs to one playthrough. Use
`mod.cache` when it is a reproducible installation artifact that can be rebuilt
from a declared user source.

## Durable tool storage and runtime checkpoints

`mod.save` remains the right place for state that should travel with the next
normal Pokémon SAVE. Tools that need independently written, larger data-only
records can use `mod.storage`; the engine scopes every logical key by game
version, opaque playthrough identity, and mod id, and routes it through the same
standard or portable persistence backend as saves:

```lua
local context, code, message = mod.storage:context(game)
local ok, code, message = mod.storage:write(game, "history/quick/q0001", {
  format = 1, createdAt = os.time(), payload = { money = 3000 },
})
local value, code, message = mod.storage:read(game, "history/quick/q0001")
local keys, code, message = mod.storage:list(game, "history/quick")
local deleted, code, message = mod.storage:delete(game, "history/quick/q0001")
```

For independently generated binary data, use the opaque byte methods. They
accept and return the exact Lua string of bytes, including NUL bytes and bytes
that are not valid text:

```lua
local ok, code, message = mod.storage:writeBytes(
  game, "cache/maps/pallet/terrain", encodedMesh)
local encodedMesh, code, message = mod.storage:readBytes(
  game, "cache/maps/pallet/terrain")
```

Opaque values are limited to 512 MiB per key. The engine stores them without
decoding, compression, or an engine-defined file format, and never executes
them. A consuming mod owns validation of its format, fingerprint, checksum,
and compression metadata. Byte writes are staged and compared byte-for-byte
before replacement, and reads can recover a valid backup after an interrupted
write. Existing table values and opaque byte values use one shared logical key
space; delete a key before changing its value from one type to the other.

`context` returns `{ engineVersion, gameVersion, playthroughId }`. The engine
version is compatibility metadata; physical launcher-slot and path identity stays
private. A title-selected context may additionally contain `normalSavedAt`, the
validated matching ordinary-save chronology only; it never exposes normal-save
progress or a slot/path handle.

At the title screen only, `mod.storage:selected(game)` returns a bound storage
facade for the launcher-selected existing playthrough, or `nil, code, message`.
Resolving this facade is non-allocating: it never allocates an identity, adopts a
fresh New Game, or exposes a slot id/path. Its `context()`, `read(key)`,
`write(key, value)`, `readBytes(key)`, `writeBytes(key, bytes)`,
`list(prefix)`, and `delete(key)` methods have the same scoped and
transactional contract as `mod.storage`, but remain restricted to the calling
mod's selected existing namespace. It is intended for title tools that need to
browse or manage durable history before the first normal SAVE.

Table values must contain serializable data only. Opaque values must be Lua
strings. Keys are conservative slash-separated segments (letters, digits, `_`,
`-`); paths and filesystem handles are never exposed. Table writes are staged
and decode-verified; opaque writes are staged and byte-verified; reads recover
from a valid staged/backup generation. Methods return structured errors for
normal data, byte validation, and I/O failures. The playthrough identity is
allocated lazily on the first storage/checkpoint call, so an unused API changes
no save bytes.

`mod.checkpoints` captures and reconstructs engine-owned semantic runtime state:

```lua
local capability = mod.checkpoints:inspect(game)
if capability.canCapture then
  local checkpoint, code, message = mod.checkpoints:capture(game)
  -- Store the detached data-only checkpoint through mod.storage.
end

local ok, code, message = mod.checkpoints:restore(game, checkpoint)

-- After the tool has durably committed its first checkpoint, make a
-- never-saved playthrough reachable through ordinary title boot exactly once.
local anchored, anchorCode, anchorMessage =
  mod.checkpoints:ensureNormalSave(game, checkpoint)
```

Checkpoint format 1 supports settled overworld control and proven battle
player-decision safe points. Ordinary single-player wild/trainer encounters are
supported. Scripted story battles are also supported when the engine can detach
their current built-in battle command and data-only row continuation, rebind any
NPC by stable id, and resume the story through a fresh runner. The suspended Lua
coroutine is never serialized. Link, Safari, ghost, demo, opaque callback,
non-data-only script, animation, message, queue, concurrent-script, and
forced-action phases fail closed. New checkpoints preserve gameplay RNG, while legacy overworld records
without RNG remain loadable. Capture excludes global options and runtime
objects. Restore validates format, game/playthrough identity, content,
coordinates, battle relationships, continuation, and RNG before mutation;
preserves current options; suppresses normal map-entry/save-load/intro side
effects; verifies a recapture; and rolls back runtime plus RNG in memory if
reconstruction fails. Callers that need crash recovery should durably capture
their own recovery checkpoint before restore.

Checkpoint ownership follows the persistence model rather than mod identity:

- canonical `game.save` progress, including every mod's `save.modData` /
  `mod.save` bucket and data-only fields added to saved Pokémon, rewinds;
- global and per-mod options remain at their current values;
- independently written `mod.storage` records do not rewind; and
- mod-owned runtime objects, references, and caches are never serialized.

Successful restore emits `checkpoint.restored` only after reconstruction and
differential recapture have committed. Mods that cache rewound progress or hold
references to reconstructed runtime objects can re-read their own public state
and rebuild at that point:

```lua
mod.events:on("checkpoint.restored", function(ev)
  -- ev.kind is "overworld" or "battle"; ev.game is fully reconstructed.
  cachedQuestStage = mod.save:get("quest_stage", 0)
  rebuildRuntimeFor(ev.game, ev.kind)
end)
```

The event is not emitted for validation failure, failed reconstruction, or a
successful rollback. Its payload contains no checkpoint data or other mod's
private state. A mod that deliberately stores progress-coupled truth in
`mod.storage` must version and reconcile that relationship itself; the engine
cannot distinguish it safely from independent history, configuration, or cache
data.

`mod.checkpoints:resume(game, checkpoint)` is the title-session counterpart to
live `restore`. It validates the same data-only checkpoint against the
engine-selected existing playthrough, reconstructs only after all validation
passes, preserves current options, and verifies by recapture. A title session
has no live gameplay rollback state: if reconstruction or verification fails,
the engine rebuilds a usable title session and returns `false, code, message`.
It never rewrites a normal Pokémon save. It is unavailable outside title and does
not broaden capture or arbitrary-frame support.

`mod.checkpoints:ensureNormalSave(game, checkpoint)` is a separate live-runtime
operation for durable checkpoint tools. It creates ordinary progress only when
none exists, only after validating that the supplied checkpoint is the exact
current safe runtime, and through the normal atomic save lifecycle. Once an
ordinary save exists it returns `true, "already_exists"` without writing, so
subsequent checkpoints and the player's later SAVE commands remain independent.
Call it only after the tool's own checkpoint/index commit; treat an anchoring
failure as a failed first checkpoint rather than claiming restart safety.
See RFC 0003, RFC 0004, RFC 0005, and RFC 0006 for exact contracts and error
codes.

At that same settled supported wild/trainer decision boundary, a tool may claim
START through `battle.menu_auxiliary`. It receives `(next, game, context)`, where
`context` is the data-only `{ kind = "wild" }` or `{ kind = "trainer" }`; it
never receives the live battle controller. Return `true` to consume START after
opening source-owned UI, or call `next(game, context)` to allow lower-priority
handlers. With no handler, START remains inert. Ordinary encounters and the
validated built-in scripted battle origins described by RFC 0005 are eligible;
opaque scripts, link/Safari/ghost/demo battles, action queues,
animation/messages, forced choices, and every phase that cannot safely be
checkpointed remain excluded. Exceptions are contained by normal hook isolation
and fall through without advancing a turn.

Trainer encounters in Gen 1–3 also expose `trainer.before_battle` after the
challenge text and immediately before battle construction. This lets a mod
defer the encounter while it collects a player choice through a registered
screen, then resume with a battle-local view of the save party:

```lua
mod.hooks:wrap("trainer.before_battle", function(next, game, context, continue)
  -- context = { trainerClass, partyIndex, mapId, npcId }
  mod.ui.push(game, "party_registration", {
    onConfirm = function(indices)
      continue({ playerPartyIndices = indices })
    end,
    onCancel = function()
      continue({ cancel = true })
    end,
  })
  return true
end)
```

Return `true` only when retaining `continue` for a later callback. Calling
`continue({ cancel = true })` ends the encounter without constructing a battle;
the normal encounter completion callback returns control to the overworld and
no trainer-defeated state is written. A cancelled sight encounter is suppressed
at the current player cell so it cannot immediately reopen; moving one cell or
talking to the trainer permits a new challenge. Calling `continue()` uses the
full save party; passing
`{ playerPartyIndices = { 2, 4, 5 } }` uses those ordered, one-based party
members for initial send, switching and forced replacement, exhaustion,
experience traversal, and battle party displays. The continuation is one-shot.
An empty, duplicate, out-of-range, or otherwise malformed list safely falls
back to the full party. The view references the original Pokemon records and
never reorders or replaces `game.save.party`; trainer battle checkpoints retain
the selected indices. Mods remain responsible for selection policy and should
use only public `mod.ui`, hook, and save APIs. See RFC 0010 for the exact
contract and compatibility guarantees.

Both battle engines expose the guarded `battle.charge_required` hook when a
charge-capable move is selected for its initial turn and the active ruleset
would otherwise charge it. The wrapper receives `(next, ctx)`, where `ctx` is
`{ battle, user, target, move, charge = true, isCalled }`. Return `false` to
skip only that initial charge and continue through the ordinary move pipeline;
call `next(ctx)` to keep it. The hook does not run for the release turn or when
the active ruleset already skips charging (for example, Gold Solarbeam in
sun). PP use, accuracy, damage, animation, and secondary effects remain owned
by the engine. With no subscriber, the vanilla decision runs without building
the hook context.

## Developer console

On a Gen 1 boot, developer mode unlocks the in-game console and hot-reload
hotkeys. Either set `POKEPORT_DEV=1` in the environment or pass `--developer`
on the command line:

```sh
love . --developer
```

The mod loader independently derives a matching boolean for every sandboxed
entry chunk as `mod.developer`. It is available while the entry file is
loading, so a mod can keep diagnostic commands, screens, and verbose tracing
out of player builds:

```lua
if mod.developer then
  mod.commands:register("my_mod:diagnostics", function(ctx)
    -- open or print this mod's diagnostic view
  end)
end
```

`mod.developer` is a plain boolean snapshot for this boot. It grants no
permission and exposes neither the process environment nor the loader. In a
normal player boot it is `false`; `POKEPORT_DEV=1` and `--developer` make it
`true`. On Gen 1 those inputs separately enable the console and hot-reload
hotkeys. The headless loader's `opts.dev` test seam changes only the loader
signal and diagnostics; it does not enable the game's console or hot reload.
Gold exposes the same `mod.developer` boolean but does not implement the Gen 1
console or hotkeys. Use a mod option for player-facing feature toggles rather
than treating developer mode as configuration.

While developer mode is active on Gen 1:

- `` ` `` (backtick) opens the console overlay - a Lua REPL with `game`,
  `data` and `mods` in scope. Press `` ` `` again to close it.
- `F5` hot-reloads mods and asset caches without restarting.

The console understands these verbs (anything else is evaluated as Lua):

- `warp MAP [x y]` - teleport to a map (default cell 5,5).
- `give ID [n|level]` - add an item (count) or a Pokémon (level).
- `flag NAME [on|off]` - read or set an event flag.
- `party` - dump the current party.
- `mods` - list loaded mods and their state.
- `reload` - hot-reload mods (same as `F5`).
- `trace PAT | trace off` - trace events/hooks matching a glob pattern.
- `help` - list the verbs.

## Tool input and title-menu hooks

Tool mods that need to act once per game logic tick can wrap `input.step`.
It runs immediately before queued button edges are promoted, so input added by
the wrapper is visible during that same fixed step. The callback receives
`(next, game, dt)` and must call `next(game, dt)`.

`input.pointer` delivers uncaptured gameplay pointer events -- touches and
real mouse input alike. The callback receives `(next, game, ev)` where `ev`
is `{ phase, source, id, x, y, gameX, gameY, insideGame, dx, dy, pressure,
button }`: `phase` is
`"pressed"`, `"moved"`, `"released"` or `"cancelled"`; `source` is `"touch"`
or `"mouse"`; `id` is the LÖVE touch id or `"mouse"`; and the coordinates
`x` / `y` are LOVE window units, while `gameX` / `gameY` are local to the
active game viewport and `insideGame` says whether the pointer is inside it.
Without a custom viewport both coordinate pairs are identical. The on-screen
touch controls keep first refusal: a
pointer that begins on a virtual control belongs to the pad for its whole
lifecycle and never reaches the hook, while one that begins outside stays
visible even if it later crosses a control. A real mouse reaches the hook
without `POKEPORT_TOUCH` (synthesized `istouch` mouse twins are dropped, so
a mobile touch fires once), and focus or visibility loss and input recovery
deliver a `"cancelled"` for every pointer the hook saw pressed but not yet
released. Return `true` without calling `next` to consume the event.
In Generations 1–3, consuming a press prevents that tap or left click from
starting a walk.

`input.key` (RFC 0020) and `input.gamepad` (RFC 0020) deliver raw keyboard
and gamepad events *before* anything else in the engine sees them --
before the top-of-stack capture a screen like the bindings menu uses,
before every built-in hotkey (save/load, zoom, speed, color/tilt display
cycling), before the button reaches `Input`. The callback receives
`(next, game, ev)`. For `input.key`, `ev` is `{ phase, key }` with `phase`
`"pressed"` or `"released"` and `key` the same string `love.keypressed`/
`love.keyreleased` reports. For `input.gamepad`, `ev` is `{ phase, joystick,
button, axis, value }` with `phase` `"pressed"`, `"released"`, or `"axis"`;
`button` is set on `"pressed"`/`"released"` and nil on `"axis"`; `axis` and
`value` are set on `"axis"` and nil otherwise. Unlike `input.pointer`,
calling `next(game, ev)` here is not optional decoration: `next` runs the
engine's own handling for this event in full (the capture, the hotkeys,
`Input:keypressed`/`Input:gamepadpressed`), and a wrapper that returns
without calling it prevents all of that -- the key or button never
reaches the game this frame. This mirrors the precedence a mod always had
before the sandbox changes, when a mod could assign `love.keypressed`/
`love.gamepadpressed` directly; there is no separate "vanilla ran anyway"
outcome to opt out of, so wrap sparingly and only while you actually need
to own the input (e.g. while your own UI is capturing keyboard/gamepad
navigation), calling `next` immediately otherwise.

`input.wheel` (RFC 0020) delivers the mouse wheel. The callback receives
`(next, game, dy)`, where `dy` is the same vertical delta
`love.wheelmoved`'s second argument carries (the engine does not currently
read the horizontal delta either). In Generations 1–3, call `next(game, dy)`
to pass the event on to later handlers and the built-in zoom.

`mod.input` presses GB buttons source-safely. `mod.input:tap(game, btn)`
queues exactly one `wasPressed` edge for the next fixed step and holds
nothing; `local token = mod.input:press(game, btn)` holds the button until
`mod.input:release(token)`. Buttons are `up`, `down`, `left`, `right`, `a`,
`b`, `start` and `select`. Every press is its own input source inside the
engine's multi-source bookkeeping, so releasing a token never clears a hold
the keyboard, a controller, the touch overlay or another mod still owns;
`release` is idempotent and refuses tokens taken by another mod.
Outstanding tokens are released automatically on entry-chunk rollback, hot
reload and input recovery.

`ui.title_menu.items` receives `(next, game, items)` and follows the same
decorate-after-`next` convention as `ui.start_menu.items`. It is the safe place
for a tool to offer a fresh-session action before gameplay begins.

Ephemeral tools can wrap `save.write(next, game)` and return `false` to veto a
progress write before world state is captured or any bytes reach disk.

`render.hud` receives `(next, game, viewport)` after the finished game frame is
composited and before touch controls draw. The window-space viewport contains
`width`, `height`, `gameX`, `gameY`, `gameWidth`, `gameHeight`, `scale`, `dpiX`,
and `dpiY`, so a tool can use the letterbox margins without drawing over the
playfield or pushing an updating game state.

`render.viewport` lets a layout mod reserve the window-space rectangle in which
the game renders. It receives `(next, ctx)` with the full window's `width`,
`height`, `pixelWidth`, `pixelHeight`, `dpiX`, `dpiY`, and `generation`, and
returns `{ x, y, width, height }`. The engine clamps that rectangle to the
window and makes game layout, safe-area calculations, and rendering use it as
their display. Set `capture = true` to request a composition canvas even when
the rectangle fills the window. With no subscriber, no canvas is allocated and
the normal presentation path is unchanged.

When a viewport is active, `render.window` receives `(next, game, ctx)` after
the game frame has been captured. `ctx` contains its `canvas`, `x`, `y`,
`width`, `height`, the full `windowWidth` / `windowHeight`, `dpiX`, `dpiY`, and
`generation`. Calling `next(game, ctx)` draws the game at the requested origin;
a wrapper may instead compose that canvas with its own UI. Touch controls remain
full-size OS-window chrome and draw after this hook.

`render.compose` wraps the whole-window composite in `Renderer:endFrame`. It
receives `(next, renderer, ctx)`; returning `true` without calling `next` hands
the mod full control of the window, while calling `next` runs the engine's
normal single-window composite so the mod can decorate around it. `ctx` carries
the finished `worldCanvas` and `uiCanvas` with their SGB `zones` / `worldZones`,
`worldActive`, the frame metrics (`ww`, `wh`, `pw`, `ph`, `ox`, `oy`, `vpw`,
`vph`, `scale`, `Sx`, `Sy`, `dpiX`, `dpiY`), `renderer:blitCanvas(...)` for a
palette-correct blit of either canvas into an arbitrary screen rect, and the
`secondScreen` bridge (`available()` / `detected()` / `push(...)` /
`pollTouch()` / `setEnabled`) for driving a second physical display.
`detected()` reports a connected target even while its output is being created;
`available()` means it can accept a frame now. `push(imageData, w, h)` retains
the original contract. Its optional `background` (`0xRRGGBB`) and `preference`
arguments request an extended presentation; a preference ending in `:cover`
fills and crops the target, while other values preserve the whole frame.
Android also accepts `handheld` or `secondary` (with an optional `:cover`
suffix) as routing hints; unsupported or unavailable targets fall back to the
other connected display.
`pollTouch()` returns the oldest queued event as `"action,x,y"` in submitted-frame
coordinates, or `nil`.
This is what lets a mod lay the two passes out as two stacked Game Boy screens,
or push one onto a second screen, without the engine knowing the layout.
On process-capable Windows, Linux and macOS hosts without a native display
bridge, enabling this facade opens a second resizable app window instead. It
uses the same `available`, `detected`, `push`, `pollTouch` and `setEnabled`
contract, so a mod does not need a desktop-specific rendering path.

  Companion sizing can be selected explicitly with a preference of
  `auto:fit`, `handheld:fit`, `secondary:fit`, or the corresponding `:integer`
  form. `fit` preserves the complete frame at one proportional physical-pixel
  scale. `integer` floors enlargements to a whole-number scale; smaller targets
  still fit the complete frame. The image origin is aligned to physical pixels,
  and touch coordinates use the same placement, including desktop DPI scaling.
  Check `secondScreen.scalingAvailable()` before submitting these preferences:
  updating Lua alone cannot add their native bridge to an older Android APK.

  An optional third component selects companion sampling: `:auto`, `:nearest`,
  `:bilinear`, or `:sharp`, for example `secondary:integer:auto`. Auto uses
  nearest sampling at whole-number enlargement, sharp bilinear at fractional
  enlargement, and bilinear when shrinking. Check
  `secondScreen.filteringAvailable()` before requesting a filter. Omitting the
  filter retains nearest sampling. Android creates the on-demand GLES output
  only after an explicit fit/integer submission; legacy preferences and the
  original push entry point retain the original Bitmap output. These policies
  affect the submitted companion frame, independently of game-screen sampling.

  ROM-free checks for the Android placement, filter policy and output routing
  run with `python3 tests/android_companion_scaling_test.py` (JDK 17). The
  corresponding Lua bridge, desktop DPI/touch and legacy compatibility suites
  are included in `luajit tests/run_engine.lua`.

`render.output_enabled` and `render.output` are the later, whole-window seam
for mods that need the engine's normal composite rather than its separate
layers. It runs after registered present pipelines and before ShaderFX,
`render.hud`, and touch controls. A mod wraps both hooks: the first returns
`true` only while output ownership is needed, and the second receives
`(next, ctx)` with `canvas`, `width`, `height`, `gameX`, `gameY`, `gameWidth`,
`gameHeight`, `scale`, `dpiX`,
`dpiY`, and `generation`. Returning `true` from `render.output` takes over the
window; calling `next(ctx)` keeps the normal presentation. Both hooks default
to `false`. Enabling the seam requires a full-window canvas for that frame.
With no `render.output` subscriber, or while `render.output_enabled` is false,
the existing presentation path is unchanged. `render.compose` takes precedence
when it owns the frame.

`screen.render_visible` receives `(next, state)` while the main screen is being
composed. Return `false` to omit that state from drawing, opacity selection and
palette-zone ownership. The state remains on the stack and keeps its normal
update and input ownership, so a mod can mirror a native menu on another
display without reimplementing it. The default is `true`. Treat the wrapper as
a pure predicate: the renderer may ask it more than once per frame.

Scrollable list states expose `state.kind` for use with this hook. Generic
lists fall back to their title; PC lists use stable, localization-independent
identifiers: `pc_box_withdraw`, `pc_box_deposit`, `pc_box_release`,
`pc_box_change`, `pc_item_withdraw`, `pc_item_deposit`, and `pc_item_toss`.

`battle.bottom_ui_visible` and `battle.status_hud_visible` independently
control the battle text/menu layer and the HP/status panels. Both receive
`(next, state)` and default to `true`, so vanilla rendering is unchanged.
Both hooks apply to Gen 1 and Gen 2 battles.
Text boxes and YES/NO prompts pushed above a battle of either generation
inherit a `false` result for that battle, so hiding the bottom layer cannot
leave their white backing behind under another overlay. Text boxes also pass through the hook as their
own state, preserving selective control outside a battle; a wrapper that only
owns battle presentation should return `false` only for its active battle or
text-box state.

`pokemon.level_visible` (RFC 0019) takes a Pokémon's level off the screens
that print it, without moving anything else on them:

```lua
mod.hooks:wrap("pokemon.level_visible", function(next, mon, ctx)
  -- ctx = { where = "battle.enemy" | "battle.player" | "party" | "summary",
  --         game = <Game> }
  if myMode.active and ctx.where ~= "party" then return false end
  return next(mon, ctx)
end)
```

It receives `(next, mon, ctx)` and defaults to `true`, so vanilla rendering
is unchanged. Only an explicit `false` suppresses; `nil` and anything else
print, so a wrapper that forgets a branch cannot blank a screen by accident.
The `<LV>` glyph goes with the digits, and on status page 2 so does the
`<to>` arrow that points at the next level, because an arrow with nothing
after it is half a sentence. A status condition still replaces the level on
a battle healthbox exactly as it does in the cart, so hiding a level never
hides `PSN` or `BRN`.

`ctx.where` names the surface rather than the widget, because the number
means different things on different screens: on a battle HUD an opponent's
level is information about them, on the party and status screens your own
level is information about you. A mode can hide one and keep the other.

The hook is raised on Gen 1, Gen 2 and Gen 3 (the Gen 2 party, summary and
battle screens through `src/ui/LevelDisplay.lua`, the Gen 3 battle healthbox,
party and summary screens through the same module). The Gen 1 PC box list
does not consult it, because the level there is part of a row label rather
than a drawn field.

`core.logic_speed` receives `(next, game)` once per `Game:logicSpeed()` call
(once per frame), but only on frames where the speed is not locked. Link
play (link, online, tournament and spectate battles included) and a
fixed-speed minigame lock the logic clock to 1X, and `Game:speedLocked()`
is checked before anything else: the hook is never called on those frames,
so it cannot fast-forward a link battle. On every other frame vanilla
behavior resolves the per-category GAME SPEED option (`speedOverworld`,
`speedBattle` or `speedMenu`) for whichever category `Game.speedCategoryInStack` says is
active. A mod may call `next(game)` and return its result to pass that
resolution through, or return a different number outright to override it
for that frame (a bot mod forcing 1X for one route segment, say). The
result is clamped to the nearest valid `GameSpeed.LEVELS` entry regardless
of what a subscriber returns, so a bad value (0, negative, `nil`) cannot
destabilize the fixed-step accumulator. The `--speed`/`POKEPORT_SPEED`
run-argument override also wins over the hook, but not over the lock.
Gen 2 and Gen 3 raise the same hook from `Game2:logicSpeed()` and
`Game3:logicSpeed()`, with the same lock rules.

Developer mode also arms the mod loader's dev tripwire, which flags mods
that reach outside their permission set.

## Battle field residual hook

`battle.field_residual` lets a battle-rule mod request end-of-round
damage without mutating live battlers. It is guarded and runs after vanilla
status residuals, before field-token expiry and `battle.turn_ended`. The
wrapper receives `(next, context)`, calls `next(context)` for the existing
descriptor list, and appends data-only rows:

```lua
mod.hooks:wrap("battle.field_residual", function(next, context)
  local rows = next(context)
  rows[#rows + 1] = {
    side = "enemy", amount = 7,
    message = context.battlers.enemy.name .. " is buffeted!",
  }
  return rows
end)
```

`context.field` is a detached, data-only view with the same
`{ weather, tokens }` shape that battle checkpoints capture; it does not expose
`field.sides` or any live battler aliases. The projection recursively retains
raw tables and finite numbers, strings, and booleans under scalar keys. It
strips metatables and omits functions, userdata, threads, unsupported keys, and
cyclic edges. Consequently a wrapper cannot obtain or invoke an engine callback
even if a live field token uses one internally, and changing any nested view
value cannot change live field state. `context.battlers.player` and `.enemy` are
detached `{ side, name, hp, maxHp, types, vanished }` views, and `context.turn`
is the current turn number. A descriptor accepts `side`
(`player` or `enemy`), a positive, finite integer number `amount`, and an
optional string `message`.
Numeric strings and invalid rows are ignored; damage is clamped to current HP.
The engine retains HP-bar, faint, experience, and replacement authority. If
both active battlers take terminal residual damage together and the player has
no healthy reserve, this hook batch queues only the player faint authority and
resolves as a blackout loss without an enemy-faint EXP award or replacement.
That precedence is local to accepted rows from this hook; native faint paths
are unchanged when no hook is active. Hook callbacks remain process-local;
checkpoints serialize only field data. Gold does not yet raise this hook; its
native weather pipeline is documented in `docs/mod-api-gen2-compat.md`.

## Process-lifecycle hooks

These exist so a platform-specific launcher integration (a native shell
that embeds this engine and wraps its window in platform UI) can live
entirely in a mod instead of hand-patching `main.lua`, which every other
engine change also touches.

`core.update` receives `(next, game, dt)` once per frame from
`love.update`. Vanilla behavior is `game:update(dt)`, unconditionally. A
mod may skip calling `next(game, dt)` to pause the simulation for that
frame (e.g. while a native settings sheet is on top), and may run
additional per-frame polling before or after that call regardless of
whether it calls `next` -- useful for one-shot flags that must be observed
every frame even while paused.

`core.quit_to_launcher` receives `(next)` once from `love.quit()`. `next()`
returns the engine's own decision for whether closing the window should
return to the Lua launcher instead of exiting; a mod may return `false`
outright, without ever calling `next`, to veto that and let the process
really quit -- for a platform host that owns its own "return to launcher"
UI and would otherwise get looped straight back into the game it just
quit.

The `session.ending` event fires once with `{ game = game }` when a game
session ends (EXIT GAME or any other return to the launcher), before
the game is reset and while the mod runtime is still installed. A mod that
starts `love.thread` workers must send them their quit and wait for them
here. On iOS and macOS the launcher comes back through an in-process LOVE
restart, and a worker still running keeps `love.filesystem` alive, so the
next boot fails with "Failed to initialize filesystem: already
initialized". On Android the process stays up between sessions, so workers
not stopped here pile up across relaunches.

The engine keeps track of every thread a mod starts through `love.thread`.
After `session.ending` it waits up to a second for them to finish. A thread
still running then is logged with the id of the mod that started it, and the
engine rebuilds the launcher in process instead of restarting LOVE, since a
restart with a live thread cannot boot again. A restart asked for later (from
the launcher or a mod manager) is refused the same way while the thread runs.
On Android the wait and the log line are the same, and the launcher is rebuilt
in process as always. Threads started through `mod.job` are tracked too.

Draw hooks (`render.*` and `battle.overlay`) run fenced: after each link
returns or throws, the engine unwinds the `love.graphics` stack to the
depth the link started at and rebinds the canvas it started with, and
every frame ends on the screen with an empty stack before `present`.
A link that leaves a push or a canvas behind gets one warning in the log.

A manifest may also declare `force_enable_env`, an environment variable
name that re-enables the mod regardless of a saved disable in
`options.mods` when that variable is set to `"1"`. This is for a mod that
cannot function disabled on the one build where its env var is set (a
platform-bridge mod bundled only with that build's launcher, for example).

Neither hook needs a `Runtime.wantsHook` guard before calling it: `Hooks:call`
already falls straight through to the vanilla function when no mod has
wrapped the name, at negligible cost.

## Detached Pokémon icon presentation

`mod.ui.PokemonIcon.draw(game, summary, x, y, opts)` draws the same party icon
the native Party menu would resolve without exposing a live Pokémon record or
the private Party menu. `summary` is the detached data-only shape
`{ species = string, hp = integer, maxHp = integer }`; `opts.selected` and
`opts.counter` optionally request the native selected-icon animation phase.

The engine retains icon ownership. Content registered through
`mod.content.icons`, species `icon` definitions, asset overrides, and the
public `pokemon.icon` hook therefore continue to compose. Invalid summaries
return `false, code, message` and draw nothing. The helper is presentation
only: it does not expose moves, status, checkpoint payloads, or mutable party
state.

## Shared date and time presentation

The global Options menu owns `DATE FORMAT` (`DEVICE`, `DD-MM-YYYY`,
`MM-DD-YYYY`, `YYYY-MM-DD`) and `TIME FORMAT` (`DEVICE`, `24 HOUR`, `12 HOUR`).
These preferences live in `options.lua`, so checkpoint restore never rewinds
them. `DEVICE` uses the process time locale when the platform provides one;
the portable fallback is `DD-MM-YYYY` plus 24-hour time.

Mods format captured timestamps through the read-only public facade:

```lua
local date = mod.datetime:date(game, createdAt)
local time = mod.datetime:time(game, createdAt)
local both = mod.datetime:dateTime(game, createdAt)
```

The live `game` supplies only the current option context. Formatting never
mutates the save, options, or timestamp, and invalid timestamps return
`"----"`.

## Device power information

Sandboxed mods can read the host's battery state without receiving the rest
of `love.system`:

```lua
local state, percent = mod.device:powerInfo()
```

`state` follows LÖVE's values: `"unknown"`, `"battery"`, `"nobattery"`,
`"charging"`, or `"charged"`. `percent` is `0` through `100`, or `nil` when
the platform cannot report it. The facade is read-only and does not expose
URL launching, clipboard access, or other system operations.

## Real-world steps

On iOS and Android the game counts the player's real-world steps natively
(HealthKit / the hardware step counter). A mod reaches that bridge through
the `steps` permission in `manifest.json`, which the player sees in the
mod manager like every other permission:

```lua
if mod.steps:available() then
  mod.steps:sync()                -- async; OS consent sheet on first use
end
-- later, at a quiet moment:
local walk = mod.steps:poll()     -- { steps = n, from = ?, to = ? } or nil
```

`available()` is `false` on builds without the bridge (desktop) and for
mods without the permission, so a probe is always safe. `sync()` asks the
platform to refresh its count and returns whether there was a bridge to
ask. `poll()` returns the next delivery for this mod - the engine consumes
the native side's pending file itself, each permissioned mod receives its
own copy of a delivery, and steps are anchored natively so the same walk
is never delivered twice. Without the permission, `sync` and `poll` raise
an error naming it.

## Background HTTP

`mod.fetch` is how a mod does work off the main thread. It is behind the
`network` permission in `manifest.json`, the same one that gates
`require("socket")`, and the player sees it in the mod manager.

```lua
-- somewhere once
local job = mod.fetch:get("https://example.com/data.json")

-- in a hook or update, every frame -- poll never blocks
if job then
  local r = mod.fetch:poll(job)
  if r.status ~= "pending" then
    if r.status == "ok" then use(r.body) else warn(r.err) end
    mod.fetch:release(job)
    job = nil
  end
end
```

`get(url, opts)` returns an opaque handle, or `nil` plus a reason. `opts`
takes `accept` (a request Accept header) and `maxSeconds` (clamped to 30),
plus `method`, `body` and `contentType` for a POST (see below).
`poll(handle)` returns `{ status, body, err, code, progress }` where `status` is
`"pending"`, `"ok"`, `"error"` or `"cancelled"`; it is a copy, and it never
blocks, so calling it every frame is the intended use. `release(handle)`
frees a finished job - do it, or you will hit the ceiling. `cancel(handle)`
drops a result you no longer want. `available()` is `false` when the build
has no transport and for mods without the permission, so a probe is safe.

The rules worth knowing before you design around it:

- **http and https only.** The underlying transport also speaks `file://`,
  `ftp://` and `scp://`; those are refused, on the initial URL and on any
  redirect. `mod.fetch` is not a way to read a local file.
- **Four requests in flight per mod.** The worker pool is shared with the
  launcher's own downloads, so one mod cannot fill it. Over the ceiling,
  `get` returns `nil` and a reason until you release something.
- **Handles are yours alone.** A handle from another mod, a fabricated
  table, or a guessed number all poll as `"error"`.
- **The engine writes the User-Agent**:
  `<id>/<version> (Gen1Recomp <engine version>; <OS>)`, so a server operator
  can see which mod and version is calling and a mod cannot pose as the
  launcher.
- Jobs are released when your mod unloads.

**POST.** `mod.fetch:request(url, { method = "POST", body = "...",
contentType = "application/x-www-form-urlencoded" })` sends a body and returns
the reply through the same handle, so credentials go in the body rather than
the URL. POST is https only, and a redirect never drops to http. The body is a
string up to 512 KiB, and `contentType` is
`application/x-www-form-urlencoded` (the default), `application/json` or
`text/plain`, optionally with `; charset=...`. `accept` and `maxSeconds` work
as for `get`. A 4xx or 5xx reply still polls `"ok"`, so check `code`. The
engine never logs a request body.

This is deliberately not `love.thread`. A LÖVE thread is a fresh Lua state
with a full standard library that the sandbox cannot reach, so handing one
to a mod would undo every other rule; `mod.fetch`'s workers run engine
code, so a mod gets asynchrony without gaining any new reach.

## Log reporting

`mod.postLog(body, opts)` is the one-way exception to the rule that a mod
decides where it talks. It reports a debug/crash log to the https URL the
manifest declares in `log_url`, and it is the only API that may not be
pointed at a caller-chosen address:

```json
{
  "permissions": ["network"],
  "log_url": "https://logs.example.com/receive"
}
```

The URL is validated at load: it must be `https://`, and declaring it
without the `network` permission is a load violation for api 2 mods. The
destination is reviewed when the mod ships, not chosen per call, so a mod
cannot aim this at arbitrary hosts or read back anything a server replies.

```lua
-- fire and forget; poll() never blocks, same shape as mod.fetch
local job = mod:postLog("session crashed at 0x1f3a\n" .. logText)
```

`postLog(body, opts)` returns the same opaque handle as `mod.fetch:get`,
polled and released through `mod.fetch:poll` / `mod.fetch:release`. `opts`
is a closed list with one switch: `format`, either `"text"` (the default)
or `"json"`. `json` wraps the body in an envelope of `{ ts, mod, format,
body }` so a server can attribute and sort reports; any other key or value
is refused before a job is submitted. The body is capped at 512 KiB, the
transfer is bounded by the same worker ceilings as `mod.fetch`, and the
response body is never returned to the mod.

## Background jobs

`mod.fetch` covers work waiting on a server. `mod.job` covers work waiting on
the CPU - generating a map, crunching a table, anything that would otherwise
stall a frame. It is behind the `background` permission in `manifest.json`.

Ship the job as its own file inside your mod:

```lua
-- mods/your_mod/jobs/crunch.lua
local arg = ...
local total = 0
for i = 1, arg.n do total = total + i end
return { total = total }
```

```lua
-- in your entry file
local job = mod.job:run("jobs/crunch.lua", { n = 1e6 })

-- later, in a hook -- poll never blocks
local r = mod.job:poll(job)
if r.status == "ok" then
  use(r.result.total)
  mod.job:release(job)
end
```

`run(script, arg, opts)` returns an opaque handle, or `nil` plus a reason.
`opts.maxSeconds` sets the job's time budget (default 5, clamped to 30).
`poll(handle)` returns `{ status, result, err }` with `status` one of
`"pending"`, `"ok"`, `"error"` or `"cancelled"`. `release(handle)` frees it.
`available()` is `false` on a host without threads and for mods without the
permission, so a probe is always safe.

**A job is pure compute.** This is the part to design around, not a detail:

- **Plain data in, plain data out.** Numbers, strings, booleans and tables of
  them. A function, userdata, a cycle or a table key that is not a string or
  number is refused at your `run` call with a reason. Nothing is shared -
  your argument is snapshotted, and mutating the original afterwards does not
  reach the job.
- **No engine API, no game state, no storage.** `require` is refused inside a
  job, and there is no `mod` object. A job cannot read the party, write
  `mod.storage`, or touch a registry. Get what it needs into the argument and
  act on the result back on the main thread.
- **Your script is a file in your mod folder.** The path goes through the same
  rules as `mod:read`; `..`, absolute paths and drive letters are refused.
- **Two jobs per mod, four on the machine.** Over the limit, `run` returns
  `nil` and a reason until you release one.
- **The budget bounds how long YOU wait, not how long the work runs.** Past
  `maxSeconds`, `poll` reports an error and the result is dropped if it ever
  arrives - but the thread runs to its own end. There is no way to stop a
  LÖVE thread from outside, and every attempt to stop one from inside was
  worse than the disease (a debug hook does not reliably interrupt LuaJIT,
  and raising from one wedged the whole process). `cancel(handle)` is the
  same deal: it drops the result, it does not stop the work.

  So **write jobs that terminate.** A job with an infinite loop will keep one
  core busy until the game closes. It will not freeze the game - the main
  thread stays responsive and quitting still works - but nothing will reclaim
  that core in the meantime.

Your job script runs in the same sandbox your entry file does, so `io`, `os`,
`debug`, `ffi`, `package` and `love.filesystem` are absent there too. That is
the whole reason this exists rather than `love.thread`: a raw LÖVE thread is a
fresh Lua state with a full standard library that the sandbox cannot reach, so
handing one to a mod would undo every other rule. Here the worker builds your
sandbox first and loads your chunk into it.

## Pre-sandbox globals (compat)

A mod written before the sandbox landed does not have to be updated to
load. `io`, `package`, `dofile`, `loadfile`, `os.getenv`, `love.filesystem`,
`love.system` and `love.event` are all present again as compat stand-ins
(`src/mods/LegacyCompat.lua`), and assigning a LÖVE callback
(`love.mousemoved = fn`) installs on the real table the way it always did.
Every stand-in call logs one warning naming its replacement, and
`loader:legacyReport(modId)` returns the same list with call counts, which
is what a "needs updating" badge should read.

The stand-ins are not the old globals. Paths are classified rather than
passed through:

- A path inside your own mod directory reads the file you shipped.
- Anything else, including an absolute path, resolves into a private
  per-mod overlay at `mod_compat/<your id>/` under the save directory.
  Two mods naming the same path never see each other's bytes, and nothing
  is written outside the game tree.
- A read misses through the overlay to your shipped file, then to
  `mod.storage`, so a half-migrated mod sees both.
- A write over a path you shipped shadows it; the packaged file is never
  modified, and `mod:read` still returns the packaged bytes.
- `love.filesystem.getSaveDirectory()` and `os.getenv("HOME")` answer with
  a virtual root, so a legacy mod that joins its own paths lands back in
  the same overlay.

`love.thread` stays refused. A LÖVE thread runs in a separate Lua state
with the full standard library, which the sandbox in this state cannot
reach, so a stand-in would be a hole rather than a reroute. The same goes
for `ffi`, `debug`, `setfenv`, `os.execute`, `io.popen`, `love.run` and
`love.errorhandler`. A mod that needs real background work needs an
engine-owned facility, not a compat shim -- for HTTP that facility is
[`mod.fetch`](#modfetch), which runs on the engine's own worker pool.


## Portable API 3

A mod opts in with `"api": 3` and lists the games it supports. One entry
file can handle several games. Check `mod:supports` for the capabilities
you need on the active game.

```json
{
  "id": "portable_example",
  "name": "Portable Example",
  "version": "1.0.0",
  "api": 3,
  "games": ["gen1", "gen2", "gen3"],
  "entry": "main.lua"
}
```

`api` 1 and `api` 2 mods behave exactly as before; the sections above describe their contracts. The engine's `modApi` is 3 (`src/core/Version.lua`). API 3 is a per-manifest opt-in, not a rewrite of the `mod` object: `mod.content`, `mod.events`, `mod.hooks`, `mod.world` and `mod.battle` keep their names and are replaced by portable services for `api >= 3` mods only.

The examples below cover Gen 1–3. See [Gen 2 compatibility](mod-api-gen2-compat.md),
[Gen 3 compatibility](mod-api-gen3-compat.md) and the [DS capability matrix](mod-api-ds.md)
for the features each game provides.

To target every DS game, use `"games": ["gen4", "gen5"]` or generate
a starter with the command below. The [DS Step Journal](../mods/examples/example_ds_journal/)
shows how to read a location, count steps and draw on the primary screen.

```sh
python3 tools/modkit.py scaffold my_journal --api 3 --games gen4,gen5
```

### One entry file

The entry chunk may either use `local mod = ...` or return `function(mod) ... end`. Content changes belong there, before the loader freezes the registries. The runnable [example](../mods/examples/portable_api/main.lua) and [manifest](../mods/examples/portable_api/manifest.json) show the pattern.

```lua
return function(mod)
  if mod.content.moves:get("TACKLE") then
    mod.content.moves:patch("TACKLE", { power = 45 })
  end
end
```

### Services behind the facade

API 3 routes the `mod` object through these engine services. Authors never require them.

| Service | Facade | What it does |
| --- | --- | --- |
| `UnifiedContent` | `mod.content`, `mod.datasets` | Canonical records for the core registries; native shapes for the rest. |
| `UnifiedRecords` | records inside `content`, hooks and events | Converts species, move, item, trainer and encounter rows between the Gen 1 shape and the native one. |
| `UnifiedIds` | ids inside records | Gen 1 spellings for species (`FARFETCHD`, `MR_MIME`) and Gen 3 types (`PSYCHIC`, `MYSTERY`). |
| `UnifiedEffects` | `effect` on a move | Maps Gen 1 effect IDs to the native effect; an effect with no verified mapping is refused. |
| `UnifiedCallbacks` | `mod.events`, `mod.hooks`, `mod:supports` | Boundary conversion of record-valued payloads; the capability query. |
| `UnifiedWorld` | `mod.world` | The common world method set. |
| `UnifiedBattle` | `mod.battle` | Snapshots and intents. |
| `UnifiedScripts` | `mod.world:queueScript` | Portable script rows. |

### Shared records

The portable registries are `pokemon`, `moves`, `items`, `trainers` and `encounters`. They keep `register`, `override`, `patch`, `remove`, `get` and `each`, and add `has`. Reads and iteration return detached records; apply changes through a write method.

- Species: `baseStats.hp`, `attack`, `defense`, `speed`, `special`; `level1Moves`, `learnset = { { level = 9, move = "TACKLE" } }`, `evolutions = { { method = "LEVEL", level = 16, species = "CHARMELEON" } }`; string species, move, item, type and growth-rate IDs.
- Gen 2 `levelMoves` and `into`, and Gen 3 numeric tables, are translated to that shape. Writing `special` sets both later Special stats; optional `specialAttack` and `specialDefense` carry the split, and Gen 1 requires them equal.
- Species `battleScaleFront`, `battleScaleBack` and `battleTheme` are top-level fields on Gen 1 and Gen 2. Gen 3 refuses them with `nil, reason`. The other Gen 1 presentation fields (`icon`, `cry`, `palette`) and the Gen 1 move extras (`anim`, `highCrit`, `fixedDamage`, `multiHit`, `chargeText`, `semiInvulnerable`, `counterable`) are Gen 1 only.
- Fields that one generation's records have are written as in that game, and refused elsewhere. Species: `eggGroups` and `cry` in Gen 2; `abilities`, `friendship` and `eggGroups` in Gen 3. Moves: `target` and `flags` in Gen 3. Items: `heldEffect`, `heldParameter`, `fieldMenu`, `battleMenu`, `canSelect`, `teaches`, `tmLabel` and `tmNumber` in Gen 2; `fieldUse`, `holdEffect`, `holdEffectParam`, `importance`, `registrability`, `battleUsage` and `secondaryId` in Gen 3.
- Moves use Gen 1 effect IDs such as `NO_ADDITIONAL_EFFECT`.
- Trainers: `parties = { { { species = "MEW", level = 5 } } }` plus `partyNames`. Encounter slots: `{ species = "MEW", level = 5 }`; a shared encounter write applies to every Gen 2 time of day.
- Text keeps the Gen 1 control characters with symbolic placeholders such as `{PLAYER}`.
- A new registration needs no Gen 3 storage index; the adapter allocates a free slot and checks explicit collisions.

`patch` keeps untouched fields; lists replace or use `__append` / `__prepend`; `mod.DELETE` deletes. An operation the selected game cannot represent returns `nil, reason` before anything is recorded. A malformed record raises a schema error attributed to the mod, and a failed entry chunk rolls back its contributions. The `native` extension on a record is read-only data for diagnostics.

Registries whose Gen 2 or Gen 3 shape differs from Gen 1 and that have no canonical adapter (`move_effects`, `statuses`, `ai_classes`, `battle_anims`, `palettes`, `sprites`, `icons`, `balls` and similar) pass the native shape through unchanged: `api` 3 and `api` 2 mods both write them against the native shape, and `mod:supports` answers true on every game that has a native target. Registries a game has no native target for report `unsupported`. Per-game routing is in the [registry reference](modding/reference/registries.md) (Gold) and [Gen 3 compat](mod-api-gen3-compat.md#registries).

### Capability query

```lua
local ok, reason = mod:supports("content", "pokemon")
local canFly = mod:supports("world", "flyTo")
local canSubmit = mod:supports("battle", "submit")
local hasHook = mod:supports("hooks", "core.logic_speed")
local hasEvent = mod:supports("events", "world.stepped")
```

Surfaces are `content`, `world`, `battle`, `hooks` and `events`. Every content handle also has `supports()` and an `available` boolean. A supported call can still fail when the required game state is unavailable.

For `hooks` and `events`, the answer depends on the active game. Both DS
games raise `world.stepped` and offer `render.hud`. A hook available on
Gen 1–3, such as `battle.style`, can be absent on both DS games.
`partner.species` is Yellow only. Custom `mod.<id>.*` events are always supported.

`hooks:wrap`, `events:on` and `events:once` accept any catalogued name on any game, so one source file loads everywhere; a subscription to a name the game does not raise simply never fires. Unknown names raise. Check `mod:supports` before relying on a callback.

World and battle handles can be captured at entry time and resolve the current game when used. A call with no active world, save or battle returns `nil, reason`.

### World services

The method set: `current`, `party`, `canReorderParty`, `reorderParty`, `availableFieldActions`, `useFieldAction`, `canFly`, `flyTo`, `mapOverview`, `warpTo`, `toggleObject`, `setFlag`, `getFlag`, `effectiveEncounters`, `activeBlockAt`, `replaceBlock`, `spawnNpc`, `liveMaps`, `removeNpc`, `npc`, `queueScript`, `startWildBattle`, `invalidateMap` and `overworld`. Actions validate arguments and native busy state before starting.

```lua
mod.events:once("world.stepped", function()
  local ok, reason = mod.world:setFlag("mod:visited", true)
  if not ok then mod.log:warn("%s", reason) end
end)
```

- Where `setFlag` is supported, `mod:<key>` flags are private booleans in the mod's save bucket. Symbolic native flags need authoritative constants for the version. Crystal has its own mapping.
- `party()` returns detached Pokémon with `nickname`, `stats.special`, string IDs, short statuses (`SLP`, `PSN`, `BRN`, `FRZ`, `PAR`) and moves as `{ id, pp, maxPp }`.
- `activeBlockAt(mapId, x, y)` returns a native block ID plus `tileSize`, `cellSize`, `coordinateBase` and `kind`. Blocks are 32 px on Gen 1 and 2 and 16 px on Gen 3, zero-based. It is never a collision byte.
- `spawnNpc(mapId, objDef)` takes a detached `maps[].objects` shape and returns a session ID `mapId .. "_obj_" .. index`; `npc(mapId, id)` resolves it. Handles expose movement, facing, placement, passability and `setAppearance(spriteId)`. `removeNpc` removes only the calling mod's runtime NPCs. Runtime NPCs survive map reloads in a session but are not saved; respawn on load. A permanent NPC belongs in a map content patch.
- `world.talk` receives the native game (Gen 3), overworld (Gen 1) or World (Gen 2) and the target; call `next(gameOrWorld, target)` for the normal interaction (it runs at most once). A claimed press is consumed and still raises `world.interacted` with kind `npc`. On Gen 2 and Gen 3 `scriptKey` runs the native script VM; Gen 1 talk scripts through this path are refused with an error.
- `item.use` receives `(game, battle, itemId, target, ...)`. Gen 1 fires it once per use from the bag, field and battle, after the party pick (`target` is the mon). Gen 2 fires it once per USE from the field PACK (`battle` nil, `target` nil, the PACK screen fifth), once per battle use with the battle screen second and `target` nil (the party pick runs inside `next`), and once per SELECT use (`battle`, `target` and the pack all nil); the mart SELL and item PC packs and the catch tutorial raise nothing. Gen 3 fires it from the field bag with a party slot number as `target`. Not calling `next` claims the use: the item does nothing and is not spent.

### Portable scripts

`queueScript(rows, { onDone = function(ok, reason) end })` validates the whole list before running anything, waits for native completion between asynchronous rows, reports completion once and cancels with a replaced session. Rows are `{ verb, arg... }`; `text`, `setflag` and `clearflag` are aliases of `show_text`, `set_flag` and `clear_flag`. At most 1024 rows.

The following script rows are available on Gen 1–3.

| Group | Verbs |
| --- | --- |
| Flow | `label`, `jump`, `jump_if_true`, `jump_if_false`, `end`, `wait`, `wait_flag` |
| Checks | `check_flag`, `check_item`, `check_money`, `check_dex_owned`, `check_battle_result` |
| State | `set_flag`, `clear_flag`, `set_field`, `set_option`, `give_money`, `take_money`, `take_coins`, `give_item`, `take_item`, `heal_party`, `mark_seen`, `give_pokemon` |
| Dialogue | `show_text`, `ask`, `choice` |
| World | `warp`, `move_player`, `move_npc`, `move_npc_to`, `face`, `face_object`, `face_npc`, `face_player`, `face_player_dir`, `place_npc`, `show_object`, `hide_object`, `replace_block` |
| Battle and shops | `start_battle`, `static_battle`, `open_mart` |
| Audio | `play_sound`, `play_music`, `stop_music`, `play_cry`, `play_once`, `text_sound`, `wait_sound`, `engage_music`, `fade_music`, `play_default_music`, `remember_outdoor` |

Adapted verbs depend on what the native game can do:

| Verb | Gen 1 | Gen 2 | Gen 3 |
| --- | --- | --- | --- |
| `emote`, `fade`, `walk_npc`, `text_opts`, `push_screen`, `trade` | native command set if it has the verb | adapted | adapted |
| `pan_camera`, `march_in_place` | native command set if it has the verb | native command set if it has the verb | adapted |

Gen 1 also runs any verb its native `Commands` registry resolves, including commands a mod registered. Anything else is refused with `unsupported script command: <verb>` or `native adapter unavailable: <verb>` before the first row runs. `text_opts` on Gen 2 and Gen 3 accepts only `auto`; `push_screen` needs a screen registered in `content.screens`; `give_item` and `static_battle` resolve species and item IDs through the selected game's data, and an unknown ID refuses the list. Native script bytecode stays version-specific.

For single actions use `warpTo(mapId, x, y, facing, options)` or `startWildBattle(species, level, onDone)`; warp options (`arrive`, `onDone`, `keepMusic`) are read only for `api` 3 mods and have generation limits; `api` 1 and 2 mods keep the legacy `warpTo` contract, which ignores `opts`.

### Battle snapshots and intents

```lua
local snapshot = mod.battle:snapshot()
if snapshot and snapshot.prompt == "menu" and mod:supports("battle", "submit") then
  mod.battle:submit({ id = 1, revision = snapshot.revision, kind = "menu", choice = "fight" })
end
```

Use a fresh, increasing intent ID per mod; native prompt, stale-revision and replay checks still apply. Snapshots have `player`, `enemy`, `party`, `moves`, `items`, `revision`, `prompt`, `turn`, `catchable`, plus `double`, `active`, `battlers` and `targets`. Singles use battler IDs 0 and 1; Gen 3 doubles use 0 through 3; `targets` is empty outside target selection. An item's `catchChance` is a 0 to 100 percentage and reading it rolls nothing. Mutating a snapshot does not change the battle.

### Hooks and events

`mod.hooks:wrap(name, function(next, ...) end)` and `mod.events:on/once` keep their forms. API 3 converts record-valued payloads at the boundary (including mutable `pokemon.before_give`). Priorities, unsubscribe closures, owner rollback and the run-vanilla-at-most-once rule are unchanged. Game, battle and context handles stay native. A mod may subscribe to another mod's events but only emit under its own `mod.<id>.*` prefix; engine events cannot be forged. In Gen 1–3 the start-menu hook exposes executable `onSelect` rows. `fieldmove.eligibility` returns nil or a member of `ctx.party` (or the matching `ctx.save.party` entry); any other table is an error and the downstream answer stands. A `trainer.party` row the mod builds needs `species`.

`ui.party.submenu` receives `(game, items, mon, ctx)` and returns the rows to show. On the field list (`ctx.battle` false) a row `{ label = "CUT", move = "CUT" }` runs that field move for the selected Pokémon in Gen 1–3, whether or not the Pokémon knows it; the badge, terrain and map checks still apply. `move` takes the move name with or without the `MOVE_` prefix. `label` defaults to the move's name, and a row that also carries `onSelect` stays an `onSelect` row (the move key is ignored). Gen 3 also accepts `{ label, action = <the game's field-move label> }`, and only takes moves that version's party menu has a field-move slot for (no DIVE or SECRET POWER on FireRed and LeafGreen). Battle and choose lists stay strict: they keep vanilla rows and `onSelect` rows, and on Gen 3 any other row makes the engine keep the vanilla list.

### Screens on Gen 3

`mod.ui.push(game, id, ...)` pushes a screen registered in `content.screens`. The Gen 3 bridge is what an `api` 3 mod gets from `mod.ui` (`ModUI.forApi`); `api` 1 and 2 mods keep the Screens-based `push` and the Gen 1 `TextBox` and `Font`. Gen 3 has no builtin Gen 1 screens, so an unregistered id raises. A screen state table (`enter`, `update`, `draw`, `exit`, optional `isOpaque`) draws into the 160x144 interior of the 240x160 GBA frame, translated to (40, 8); set `gbaCanvas = true` on the state to draw in the full 240x160 space instead. `screen.pushed` and `screen.popped` are raised. The screen's `update` reads `game.input` as it does on Gen 1 and Gen 2, and a press that pops the screen is spent on it, so B (or A on a close row) never also reaches the menu underneath, such as OPTION. On Gen 3 `mod.ui.Font` draws with the game's own font and window frame: `draw`, `width`, `drawBox` (the frame sits inside the box, as on Gen 1), `drawCode` for `Theme.cursor` and `Theme.moreArrow`, and `lineHeight()`. Gen 3 text is about 15 pixels tall, so lay rows out 16 pixels apart. Its other fields (`encode`, `split`, `advanceOf`, `spansFitting` and the rest) are the Gen 1 font's. The other widgets (`Menu`, `ListMenu`, `ChoiceBox`, `QuantityBox`, `NamingScreen`, `PicBox`) and a direct `require("src.render.Font")` draw with the Gen 1 tile font, which a Gen 3 game does not load, so their text does not show there.

`mod.ui.TextBox.new(game, text, onDone, opts)` opens the native message window. `opts.choice` and `opts.stay` raise an error on Gen 3; use the `ask` or `choice` script rows for questions.

### Testing a portable mod

```sh
luajit tests/run_modkit.lua
```

Run the same body against every claimed version and assert the loader result, native data changes, unsupported results, rollback and frozen content. Registering a callback only proves the registration contract; native coverage needs the real call site and its payload. For runtime NPCs also check pool membership, collision, interaction, owner-scoped removal and session cleanup.
