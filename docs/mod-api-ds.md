# Gen1Recomp mod API 3 for HeartGold, SoulSilver, Black and White

[HeartGold](heartgold.md), [SoulSilver](soulsilver.md), [Black](black.md) and [White](white.md)
support API 3 mods in the [combined launcher](johto-unova.md).
The HeartGold capability tables also apply to SoulSilver. The Black
tables also apply to White. Each edition has its own saves, mod storage
and option schemas.

## Try a mod

Copy [DS Step Journal](../mods/examples/example_ds_journal/) directly to
`mods/example_ds_journal/` in the game folder, or import its ZIP from the
launcher. Discovery looks one level below `mods/` for `manifest.json`.
In **Mods**, select the imported game, enable **DS Step Journal** and
launch it. Walk a few tiles in the field. The counter follows the primary
screen and resets when the game restarts.

For a smaller example, put these two files in `mods/map_log/`. This mod
logs each map entry without changing a save or requesting permissions.

**manifest.json**

```json
{
  "id": "map_log",
  "name": "Map Log",
  "version": "1.0.0",
  "api": 3,
  "games": ["gen4", "gen5"],
  "entry": "main.lua"
}
```

**main.lua**

```lua
return function(mod)
  mod.events:on("map.entered", function(event)
    mod.log:info("Gen %d entered %s", mod.generation, event.mapId)
  end)
end
```

### Targeting and startup

- Use `heartgold` or `soulsilver` for a single edition, or `gen4` for both.
  Use `black` or `white` for a single Unova game, or `gen5` for both.
  The same tokens work in [dependency scopes](modding.md#declaring-dependencies--scoping).
  To include earlier games too, use `["all", "gen4", "gen5"]`.
  `all` alone covers Gen 1–3. Omitting `games`, setting `gen2compat` or
  forcing compatibility cannot enable a DS target. API 1 and 2 cannot run here.
- The launcher stores enablement per game. Eligible mods default to enabled
  unless marked `experimental` or disabled by the player. Safe Mode disables
  all mods. A custom cart built on a DS game loads its own pinned mods.
- At boot the [loader](../src/mods/Loader.lua) checks targets, imports,
  dependencies and conflicts. Dependencies run first. The sandbox passes
  `mod` to the entry chunk and any function it returns. A failed entry loses
  its registrations and can block dependents. Independent mods can still run.
  With no successful entries the host continues without a loader.
- Register content during entry. The loader freezes registries, processes
  asset transforms and emits `mods.loaded`. Use `mod.exports` to publish a
  table and `mod:find(id)` to get `{id, version, exports}` or `nil`.
  `mod.version` is your mod's version. `mod.generation` identifies the host.
- `game.ready` can fire at the title or during startup. Wait for
  field or save events before using adventure data. `mod.game` resolves the
  live host for shared calls. Its internals differ by game. On HeartGold
  `game.save` is a method. Use the public services below.
- On `session.ending`, release resources you own. The [DS host](../src/mods/DSHost.lua)
  detaches listeners, hooks, held inputs and outstanding jobs and requests
  when the game resets. A new boot loads a fresh set of mods.

### Options in launcher settings

Add `"options_schema": "options.lua"` to the manifest. In the **mod folder**,
create `options.lua` with a data-only return value.

```lua
return {
  { key = "logMaps", type = "toggle", label = "Log map entries", default = true }
}
```

For the example above, insert these lines at the start of the entry function.

```lua
local schema = assert(load(mod:read("options.lua"), "@options.lua"))
mod.options:define(schema())
if not mod.options:get("logMaps") then return end
```

Open the [launcher settings](../src/import/LauncherSettings.lua) gear
with the game selected. Look for an enabled mod by name outside Safe Mode.
The launcher reads `options_schema` before first boot, without running
`main.lua`. That file takes precedence. If you only use `mod.options:define`,
launch the game once with the mod enabled. After a successful load, the
launcher reads the matching mod ID and version from
`mod_option_schemas_heartgold.json`, `mod_option_schemas_soulsilver.json`,
`mod_option_schemas_black.json` or `mod_option_schemas_white.json`.
These files describe rows. The [shared schema export](mod-option-schema.md)
remains separate.

`:define()` also supplies defaults for `:get()`. Supported rows are
`toggle`, `choice` with `{label, value}` pairs, `number` with `min/max/step`,
and `text` with `maxLen`. Values in the profile's `modOptions[mod.id]` are
shared across games and slots.

In the game they are under **OPTIONS > MODS**, except that `text` is typed in the
launcher. A change there takes effect at once: `:get()` returns the new value and
`mod.options_changed` fires with `{mod, key, value}`. A change in the launcher
applies when the game starts.

## Capability matrix

Use `local ok, reason = mod:supports(surface, name)` before relying on an
optional feature. The five surfaces are `content`, `world`, `battle`,
`events` and `hooks`. Support means the host implements the operation.
A supported read can still return `nil, reason` at the title, during
reload or while its data is unavailable. This listener logs the party
on map entry and skips the report if the host has no party data yet.

```lua
if mod:supports("world", "party") then
  mod.events:on("map.entered", function()
    local party = mod.world:party()
    if not party then return end
    for slot, member in ipairs(party) do
      mod.log:info("Slot %d holds %s", slot, member.species)
    end
  end)
end
```

| Surface or feature | HeartGold · Gen 4 | Black and White · Gen 5 |
| --- | --- | --- |
| [`content`](#species-moves-and-items) | `strings`, `screens`, `pokemon`, `moves`, `items`, `trainers`, `encounters`, `type_chart`, `growth_rates`, `text`, `map_songs`, `music`, `sfx`, `cries`, `icons`, `commands`, `tokens`, `balls`, `item_effects`, `evolution_methods`, `move_effects`, `statuses`, `ai_classes`, [`sprites`, `palettes`, `font`](#sprites-colors-and-letters), [`map_scripts`](#map-scripts), [`maps`, `landmarks`](#maps-and-landmarks), [`battle_anims`](#battle-animations), [`render_pipelines`](#render-pipelines) | Same |
| [`mod.ui`](#mod-screens) | Every widget, `push` and the list helpers | Same |
| [`world`](#world-calls) | Every call except `replaceBlock` and `activeBlockAt` | Same |
| `battle` | `snapshot`, `submit` | Same |
| `mod.save` | Embedded in the save slot | Embedded in the save slot |
| `mod.storage` | Active adventure and title selection | Active adventure only |
| [Engine events](#events) | 54 | 54 |
| [Hooks](#hooks) | 73 | 71 |

`mod.content.strings:override("BACK", "EXIT")` changes controls that use that
string. Cartridge dialogue goes through `text`.
The Gen 1 checkpoint API does not capture DS games.

### Species, moves and items

`mod.content.pokemon`, `moves` and `items` read the records of the player's own
cartridge under the same IDs and field names as in Gen 1 to 3. `patch` and
`override` change them for every part of the game that reads them. The cached
cartridge data on disk stays as it was.

```lua
mod.content.moves:patch("TACKLE", { power = 60, type = "FIRE" })
mod.content.pokemon:patch("CYNDAQUIL", {
  baseStats = { speed = 90 },
  learnset = { __append = { { level = 7, move = "SURF" } } },
})
mod.content.items:patch("POTION", { price = 100 })
```

- A new name changes what the player reads. The ID stays the same.
- The cartridge has a fixed number of records, so `register` for a new ID and
  `remove` return `nil` and a reason, except for [new species](#new-species)
  and, in HeartGold, new moves, items and types. So does a value the cartridge has no place for, such as a move
  effect it doesn't know.
- `effect` takes the IDs of Gen 1 to 3. Effects that are new since then read as
  `native:4:<number>` or `native:5:<number>` and can be given to other moves.
- `tmhm` lists moves that a machine teaches. The machines themselves are fixed.
- `dexEntry` has `kind`, `text`, `height` and `weight`. HeartGold can change only
  `kind` and `text`.
- Black counts prices in tens. HeartGold also has `tossable` for items.
- Changes to a species apply to its first form.
- A save keeps working when such a mod is added or removed. HP, PP and
  experience are brought into the range of the species and moves as they are now.

### New types in HeartGold

```lua
mod.content.type_chart:register("FAIRY", { name = "FAIRY", index = 18, icon = "mods/my_mod/fairy.png" })
mod.content.type_chart:register("FAIRY>DRAGON", { multiplier = 20 })
mod.content.pokemon:patch("CLEFAIRY", { types = { "FAIRY" } })
```

- `name` is the ID and `index` the next free number of 18 to 31 if left out.
  Saves have neither. Register the type before its matchups and before a
  Pokémon or a move has it. A matchup nobody registers is neutral.
- `icon` is a picture of 32 x 16. Without one the type has the icon of `???`,
  and none in the Pokédex.
- `category` is allowed, as on Gen 3, and does nothing. Moves have their own.

### New moves in HeartGold

```lua
mod.content.moves:register("MOD_KICK", {
  base = "TACKLE", index = 901, name = "Mod Kick", type = "FIGHTING",
  power = 70, accuracy = 95, pp = 15,
})
```

- `base` is a move of the cartridge. It gives the animation and every field the record
  leaves out, such as the `effect`. `battle_anims` can give the move its own animation.
- `index` is the number in saves, 468 to 9999. Pick it once and never change it.
- Species learn it through `learnset`, `level1Moves` and `eggMoves`.
- Without the mod a Pokémon loses the move on CONTINUE, as on Gen 1 to 3.

### New species

All four games can take new species.

```lua
mod.content.pokemon:register("SPROUT", {
  base = "CHIKORITA", index = 901, dex = 701, name = "Sprout",
  types = { "GRASS" }, catchRate = 45, baseExp = 62, growthRate = "MEDIUM_SLOW",
  baseStats = { hp = 45, attack = 45, defense = 55, speed = 63,
    specialAttack = 45, specialDefense = 55 },
  level1Moves = { "TACKLE" }, learnset = { { level = 7, move = "VINE_WHIP" } },
})
```

- `base` is a species of the cartridge. It gives the picture, cry, icon and
  follower, and every field the record leaves out.
- `index` is the number in saves, 552 to 9999 in HeartGold and 712 to 2047 in Black.
  Pick it once and never change it.
  `dex` is the number in the Pokédex. A regional form with its base's `dex` shares
  that page and counts once.
- To evolve into another new species, register both, then `patch` `evolutions`.
- `abilities`, `friendship` and `eggGroups` take the cartridge's numbers, on its own
  species too. Black has a third, hidden ability.
- An Egg has the first stage of its parent's evolutions.
- The save has them like any other Pokémon. Without the mod they wait in
  `save.orphaned` and go to the Boxes when it is back.

The save editor loads mods as well. There `mod.game` has no world and no player.

### New items in HeartGold

```lua
mod.content.items:register("MOD_STONE", {
  base = "SUN_STONE", index = 900, name = "Mod Stone",
  description = "A stone with a faint glow.", price = 3000,
})
```

- `base` is an item of the cartridge. It gives the pocket, the picture and what
  the item does. It can't be a machine or Mail. The `effect` of an
  [item effect](#balls-item-effects-and-evolution-methods) replaces its use.
- `index` is the number in saves, 537 to 9999. Pick it once and never change it.
- Evolutions with `item` and `balls` take one. It doesn't evolve what its base evolves.
- Without the mod the items wait in the save's `orphaned.items`, as on Gen 1 to
  3, and return to the Bag with the mod. A Pokémon caught in one of its Balls
  is in the base Ball.

### Trainers and wild encounters

`mod.content.trainers` and `encounters` work the same way.

```lua
mod.content.trainers:patch("20", {
  name = "Kite",
  parties = { { { species = "PIDGEOTTO", level = 14, item = "ORAN_BERRY" } } },
})
mod.content.encounters:patch("BELL_TOWER_2F", { grass = { rate = 30 } })
```

- A trainer's ID is its number as text, as in Gen 3, with one party of 1 to 6
  Pokemon. `name`, `partyNames`, `baseMoney`, `parties`,
  [`aiClass` and `aiMods`](#trainer-ai) can change. `native`
  has the class, items and whether it is a double battle.
- A Pokemon without `moves` knows the last four its level gives it. One that
  keeps its place and species also keeps its form, ability and gender.
- Encounters go by map ID, such as `ZONE_170` in Black. Maps that share a table
  on the cartridge change together. `native.bank` tells which do.
- The number of slots and the chance of each are fixed.
- HeartGold has `grass`, `water`, `rocks` and `fishing`. `grass.times` has
  `MORN`, `DAY` and `NITE`, which share one rate and one level per slot. `fishing`
  has five slots for each of the three rods in a row. Its rate reads as the Old
  Rod's, and a new one counts for all three.
- Black has `grass`, `darkGrass`, `rustlingGrass`, `water`, `ripplingWater`,
  `fishing` and `ripplingFishing`. Each reads as in spring, and a change counts for
  the whole year.
- A table with a rate above 0 needs a species and a level in every slot.
- Swarms, the Safari Zone and the Bug-Catching Contest keep their own tables.

### Text, sound and rules

| Registry | IDs and values |
| --- | --- |
| `text` | A message of the cartridge by bank and number, such as `"750:10"`. Black's story text is `"story:44:0"`. HeartGold writes names and numbers as `{0}`, `{1}` and so on, Black as `{0100:0}`. Read a message first and keep the marks you need |
| `tokens` | A word of your own for text that a mod wrote. `tokens:register("CLOCK", fn)` fills in `{CLOCK}` with `fn(game)` |
| `commands` | A row of your own for `queueScript`. The function gets the script's `ctx` and the values of the row, and may return a label to jump to |
| `type_chart` | `"FIRE>WATER"` with a `multiplier` in tenths, 0 to 80. New types aren't possible |
| `growth_rates` | The six curves of the cartridge under their IDs from Gen 3. `expForLevel(level)` has to grow for levels 1 to 100 |
| `music`, `sfx` | `{file = path}`, under a name of your own or the cartridge's sequence number as text, such as `"1117"`. `music` also takes a `loopFile` to play after the first time through |
| `cries` | By species: `{file = path}`, or `{base = "RATTATA"}` for the cry of another one |
| `map_songs` | By map ID: a sequence number or the name of a song from `music`. Black plays it in every season. A song the story puts on comes first in HeartGold |
| `icons` | By species: a picture, or a table with `image`. Two frames stand one above the other |

Names from `music` and `sfx` work in script rows and in the `music.select` hook,
and events use them too. Game Boy `chip` and `program` songs don't play on these
two games.

### Balls, item effects and evolution methods

```lua
mod.content.balls:register("GREAT_BALL", { multiplier = 25 })
mod.content.item_effects:register("TONIC", {
  needsTarget = true,
  use = function(ctx)
    ctx.target.friendship = 255
    return "consumed", { "It looks happy!" }
  end,
})
mod.content.items:patch("NUGGET", { effect = "TONIC" })
mod.content.evolution_methods:register("FULL_MOON", {
  check = function(game, mon, evo, trigger) return trigger.kind == "levelup" end,
})
mod.content.pokemon:patch("RATTATA", {
  evolutions = { { method = "FULL_MOON", species = "RATICATE", level = 20 } },
})
```

- `balls` takes the ID of one of the cartridge's Balls. `multiplier` is in
  tenths, 0 to 255, and replaces the Ball's own bonus. `autoCatch` never fails.
- Register an item effect or an evolution method before a record names it.
- `use(ctx)` gets `data, save, game, itemId, item, target, partySlot, battle`
  and, for a move the player picked, `moveIndex`. It returns
  `"consumed"`, `"kept"` or anything else for no effect, then a list of messages.
  No effect takes neither the item nor the turn.
- `target` is the Pokemon's record from the party. `needsTarget` opens the party
  first. `battle = false` or `field = false` keeps an item out of one of them.
- In a Black battle, items with a target are in the HP/PP pocket, others with
  the battle items.
- An evolution row of a mod's method takes one of `level`, `item` or `param`.
  `trigger.kind` is `levelup`, `item` or `trade`, and `trigger.item` names the
  item used. A row for one kind has to check for it.
- `evolution_methods:override("EVO_LEVEL", ...)` replaces a method of the
  cartridge. `get("EVO_LEVEL").check` calls the original.
- An Everstone also holds back a mod's method.

### Move effects

```lua
mod.content.move_effects:register("CHILL", {
  kind = "secondary",
  run = function(ctx)
    if ctx.rng(0, 255) < 85 then ctx.changeStage(ctx.target, "speed", -1) end
    return { "A chill lingers." }
  end,
})
mod.content.moves:patch("TACKLE", { effect = "CHILL" })
```

- Register the effect before a move names it. The move then has no effect of the
  cartridge's.
- A `primary` effect is the whole of a status move. Any other `kind` runs after a
  hit that did damage, if the target still stands. A `primary` effect on a move
  that does damage never runs.
- `run(ctx)` returns a list of messages. Nothing, or a table with
  `failed = true`, means that the move failed.
- A status move with such an effect never misses unless `accuracyChecked` is set.
  `missText` picks what a miss says: `butItFailed`, `didntAffect` or
  `evadedAttack`.
- `ctx` has `battle`, `data`, `rng`, `user`, `target`, `move`, `moveInst`,
  `isCalled`, `field`, `record`, `displayName`, `side`, `say`, `sayNext`, `anim`,
  `damage`, `inflict`, `cure`, `changeStage`, `computeDamage`, `accuracyRoll` and
  `callMove`, as in Gen 3. `drain` does nothing.
- `ctx.rng(low, high)` takes its numbers from the battle's own generator.
- `ctx.user` and `ctx.target` have `mon`, `name` and `side`. Their other fields
  are those of the game's own battle.
- `anim(id)` shows the pictures of another move. The number of pictures a move
  has is fixed.

### Statuses

```lua
mod.content.statuses:register("CURSE", {
  label = "CRS",
  residual = function(battler, rng, battle)
    battler.mon.hp = math.max(0, battler.mon.hp - 10)
    return { battler.name .. " is hurt by its curse!" }
  end,
  cureOnSwitch = true,
})
```

- `ctx.inflict(who, id, opts)` of a move effect gives one to a Pokemon. The
  cartridge's own go by `SLP`, `PSN`, `BRN`, `FRZ`, `PAR` and `TOX`, and are
  fixed. A Pokemon has only one at a time, from the cartridge or from a mod.
- The fields are those of Gen 3: `canInflict`, `onInflict`, `beforeMove`,
  `beforeMovePriority`, `residual`, `catchBonus`, `statPenalty`, `cureOnSwitch`,
  `label` and `hudLabel`. `shakeBonus` does nothing.
- One without `cureOnSwitch` stays with its Pokemon until the battle ends. None
  is ever written to the save.
- Rest and a trainer's medicine cure them, and in HeartGold also Heal Bell and
  Natural Cure. Medicine from the Bag and Berries don't.
- `hudLabel` or `label` stands beside the HP bar, up to four letters.
- Abilities and moves that ask for a status, such as Guts, only count the
  cartridge's own.

### Trainer AI

```lua
mod.content.ai_classes:register("BULLY", {
  kind = "layer",
  score = function(view, move, score)
    if view.target.mon.hp * 2 < view.target.mon.maxHp and move.power > 0 then
      return score + 5
    end
  end,
})
mod.content.trainers:patch("20", { aiClass = "BULLY" })
```

- A trainer takes one `aiClass`, and a list of layers in `aiMods` that come
  before it. The cartridge's own trainers have neither, and there are no
  records to patch.
- A `"layer"`, the default for one with `score`, changes how good each usable
  move looks against an opponent. In HeartGold the score is what the
  cartridge's script gave it, around 100. Black's best move has 100, the others
  90 to 99, and one that does nothing 80.
- A `"brain"` picks the move: `brain(view)` returns a slot, or a table with
  `slot`. `view.moves` has `slot`, `move` and `usable`. Anything else leaves it
  to the cartridge.
- A `"class"` acts instead of moving, up to `uses` times for each Pokemon:
  `item`, `hpBelow`, `switchBelow`, `onStatus`, `chance`, `switch` and
  `switchChance` as in Gen 3. The trainer needs to have the item. Without `uses`
  it never acts.
- `view` has `battle`, `user`, `target`, `data` and `rng`. In a double battle
  of HeartGold a layer sees each opponent in turn and a brain the one opposite.
  In Black both see the one it was about to attack.
- They only think for the opponent in a trainer battle, not in the Battle
  Frontier, the Battle Subway or a link battle. `choose` does nothing.

### Sprites, colors and letters

```lua
mod.content.sprites:register("SPRITE_HERO", {
  image = mod.assets:path("hero.png"), frames = 6, walker = true,
  frameWidth = 24, frameHeight = 32,
})
mod.world:spawnNpc("GOLDENROD", { x = 352, y = 372, sprite = "SPRITE_HERO", facing = "down" })

mod.content.palettes:register("PIKACHUMON", {
  { 255, 255, 255 }, { 120, 200, 255 }, { 40, 90, 200 }, { 0, 0, 40 },
})
mod.content.font:register("letters", { image = mod.assets:path("letters.png"), base = 0x3F0 })
mod.content.font:register("charmap:heart", { seq = "\226\157\164", code = 0x3F0 })
```

- `sprites` has the Gen 1 fields and frame order: down, up and left standing,
  then the same three with `walker`. Right mirrors left. `frameWidth`,
  `frameHeight`, `frameOffset`, `frameColumns`, `anchorX`, `anchorY` and `cells`
  all work. Colors are used as they are, so `trueColor` and `paletteSource` do
  nothing.
- Give the name to `spawnNpc` or `setAppearance`. A name that is one of the
  cartridge's sprite numbers as text, such as `"2"`, replaces that sprite
  everywhere in the field, the player's included. In Black that is the model
  number, and models that share a picture change together. The cartridge's
  sprites are not records to patch.
- `palettes` takes four colors from light to dark, as in Gen 3.
  `<SPECIES>MON` recolors the pictures and icons of a species,
  `<SPECIES>MON_SHINY` its shiny pictures and `OBJ_EVENT_GFX_<number>` a sprite
  of the field. Art of a mod keeps its own colors. Any other name is logged and
  left out.
- `font` takes pages of 8 by 8 letters, `charmap:` rows and `ttf`, as in Gen 3,
  with codes below 0x400. A page that starts at a code of the cartridge replaces
  its letters: HeartGold has its own table, where `A` is 0x12B, and Black uses
  Unicode. Every font of the game shows them.

### Map scripts

```lua
mod.content.map_scripts:register("GOLDENROD_POKECENTER_1F", {
  talk = {
    ["0"] = { { "text", "Hello {PLAYER}!" }, { "set_flag", "mod:met" } },
    ["4"] = function(game, world, npc, done) done() end,
  },
  onEnter = function(game, world, fromMapId) end,
  onStep = function(game, world, x, y) return false end,
})
```

- The fields, their arguments and the way mods combine are those of Gen 1. The
  map is the ID that `mod.world:current()` gives.
- `talk` takes the ID of a person, alone or as `<MAP>_obj_<id>`, or
  `sign:<x>,<y>` for a sign. The value is a list of
  [script rows](#queued-scripts), a function, or `false` to leave it to the
  cartridge over a mod with a lower priority. A list that is refused and a
  function that fails are logged, and the cartridge's own script runs.
- The person turns to the player before a list of rows runs, not before a
  function.
- `onEnter` runs on every arrival, a reload of the same map in HeartGold too.
  `onVictory` runs in the field after a trainer battle is won.
  `onBoulderMoved` gets the boulder that Strength moved.
- `onStep` and `onInteract` return `true` to stop the cartridge from using that
  step or press. `onInteract` runs when nobody and no sign is ahead.
- The cartridge's scripts are not records to patch. `scripts` and `snorlaxWake`
  are refused, because nothing in a DS game runs them.

### Maps and landmarks

```lua
mod.content.maps:patch("GOLDENROD_POKECENTER_1F", {
  objects = { __append = { { id = 90, x = 8, y = 14, sprite = 5, facing = "down" } } },
  weather = 0,
})
mod.content.landmarks:patch("LANDMARK_GOLDENROD_CITY", { name = "Golden City" })
```

A map has these fields, and `maps:get(id)` gives the cartridge's own:

- `objects`: `id` from 0 to 200, `sprite`, `x`, `y`, `facing`, `movement`,
  `script`, `flag`, `sight` and `trainerType`. All but `x`, `y` and `facing` are
  the cartridge's numbers. A flag hides the person while it is set. A new one
  needs `id`, `sprite`, `x` and `y`, and says something once
  [`map_scripts`](#map-scripts) has its ID.
- `signs`: `x`, `y`, `script` and `kind`, and `facing` in HeartGold, the way the
  player has to look or `"any"`.
- `warps`: `x`, `y`, `destMap` and `destWarp`, and `facing`, `width` and `height`
  in Black. `destWarp` counts from 0. The tile decides if a warp is used, so a
  new one belongs on a door, stairs or an exit.
- `weather`: the number in the map's header.

A list replaces the whole list, and `__append` adds to it. `id` of a sign or a
warp is its place in the list from 0, because other maps lead to that number.
Rows on Black's curved paths have `rail` in place of `x` and `y` and can't be
changed. Music goes through `map_songs`. Maps are 3D models, so there are no
`blocks` and no new maps.

`landmarks` has the `name` of each place and its `index`. The spots on the town
map are part of its picture and can't move.

### Battle animations

```lua
mod.content.battle_anims:register("GROWL", { base = "LEER" })
```

- `base` gives a move the cartridge's animation of another move, sounds
  included. The move itself stays the same. It works in both games.
- HeartGold also takes `seq`, the rows of the cartridge's own animation script,
  as `{ op = 5, args = { 1500 } }`. `op` is the command's number and `args` are
  its words. `battle_anims:get("POUND").seq` shows the rows of a move. Jumps count
  words, so a row in between moves them. A script that fails while it runs is
  skipped and the battle goes on.
- Black refuses `seq`. The port has no player for Black's animation scripts, and
  a move without an animation there shows only the hit.

### Registries these games don't have

`mod:supports("content", name)` is false for each of these. Every registry that
Gen 1, 2 and 3 share is there.

| Registry | Where it works | Why not here |
| --- | --- | --- |
| `tilesets` | Gen 1 and 2 | Maps are 3D models |
| `rom_text` | Gen 2 and 3 | `text` already reaches every message by bank and line |
| `decorations` | Gen 2, Ruby, Sapphire and Emerald | No bedroom to decorate |
| `battle_sprite_scales` | Gen 1 and 2 | The cartridge sets the size of a picture |
| `constants`, `field`, `transitions` | Gen 1 and 2 | Tables of the Game Boy engine. The DS code doesn't read them |
| `text_pointers`, `link_fields`, `rulesets` | Gen 1 | The same |
| `audio` | Gen 1 and 2 | Deprecated. Use `music`, `sfx` and `cries` |
| `held_items` | Gen 2 | Items keep the cartridge's held effect. `statuses` and battle hooks reach the rest |
| `marts`, `phone_contacts`, `radio_channels`, `apricorns`, `spawns`, `fly_points` | Gen 2 | HeartGold has these systems, but the port reads them from the cartridge and its own code, as Gen 3 does with its shops and Fly spots |

`mod.migrations:add` works. The `migrations` registry has nothing that runs it in
any generation.

## Events

`mod.events:on(name, fn, priority)` and `:once(name, fn, priority)` pass
one payload table and return an unsubscribe function. Higher priorities
run first, with 0 as the default. A known callback can be registered on
any game and stays silent where absent. Unknown names raise an error.
Mods may also emit their own `mod.<id>.<name>` events with
`mod.events:emit(name, payload)`.

These tables list the engine callbacks advertised by
[UnifiedCallbacks](../src/mods/UnifiedCallbacks.lua). Fields can be absent
when there is no corresponding object, such as a trainer in a wild battle.

| Event | HeartGold | Black and White |
| --- | --- | --- |
| `assets.transformed` | `modId, count` when a transform runs | Same |
| `mods.loaded` | `loader.exports, data` after merge | Same |
| `mod.options_changed` | `mod, key, value` when the player changes a setting in the game | Same |
| `screen.pushed`, `screen.popped` | `state`, for mod screens only | Same |
| `game.ready`, `session.ending` | `game` | Same |
| `save.created` | `save` on New Game | Same, with a mod data view |
| `save.loading` | `raw` draft before Continue | Same |
| `save.loaded` | `save, meta, modsDiff` after map entry on Continue | Same fields when the profile opens, before map events |
| `save.writing` | `save, meta` before final validation | Same fields before writing the save slot |
| `map.exited` | `mapId, toMapId` | Same on zone change |
| `map.entered` | `mapId, map, fromMapId, via` with a copied header | Same keys with `map = {id, zone}` and `via` of `boot` or `zone` |
| `map.reloaded` | `mapId, reason` on a same-map restart, or with a `reason` of `invalidate` after `invalidateMap` | Same |
| `world.object_toggled` | `mapId, objName, visible` after `toggleObject` | Same |
| `player.warped` | `fromMap, toMap, x, y, warp` with source coordinates when known and `warp.destMap` | Same |
| `world.stepped` | `mapId, x, y, facing, tile` on a committed step | `mapId, x, y, facing` on a completed step |
| `world.interacted` | `mapId, x, y, kind, target` for an NPC, follower, sign, hidden item or script | Same keys for an NPC, sign or object |
| `flag.changed` | `name, id, value` on a change of a mod or cartridge flag | Same for cartridge flags |
| `music.started` | `song, previous, chip, reason` with sequence numbers and a `reason` of `map`, `battle` or `direct` | Same |
| `music.stopped` | `song` | Same |
| `sound.played` | `kind, name, species` with `kind` of `sfx` (sequence number) or `cry` (species ID) | Same |
| `world.npc_spawned` | `mapId, npcId, runtime` for each person once a map is entered | Same on zone change |
| `world.trainer_engaged` | `npc, trainerClass, partyIndex, trainerId, mapId, sight` when spotted or spoken to. `sight` is `{distance, facing}` | Same |
| `world.boulder_moved` | `mapId, npcId, x, y` after the push ends | Same, for cave stones too |
| `world.blacked_out` | `save, healTarget` with `{map, x, y}`, before the party is healed | Same |
| `script.started` | `ctx, key` with `ctx` of `{game, save, mapId, scriptId, npcId, npc, overworld}` | Same |
| `script.ended` | `ctx, completed, key`. `completed` is `false` when a mod calls the script's battle off | Same, and after a script error |
| `intro.oak_speech.started` | `speech, steps` when the professor starts. `steps` is empty and can't be changed | Same |
| `intro.oak_speech.step` | `speech, step, index` with `step` of `{id, text}` | Same |
| `intro.oak_speech.answered` | `speech, step, index, label, value, saveKey` with a `label` of `gender` or `name` | Same |
| `intro.oak_speech.finished` | `speech, answers`. Set `answers.name` (up to 7 characters) or `answers.gender` (0 or 1) to change the player | Same |
| `happiness.changed` | `mon, event, reason, delta, from, to` with a `reason` of `step` or `event` | Same |
| `breeding.egg_created` | `egg, mother, father, compatibility, stepsToEgg`. An Egg that is a gift has no parents | Same |
| `egg.hatched` | `mon, egg, slot, species, nickname` | Same |
| `pokerus.infected` | `party, slot, mon, strain, days, source` with a `source` of `contracted` or `spread` | Same |
| `roamer.moved` | `index, slot, species, from, to, reason` with a `reason` of `connection` or `jump` | Same. `reason` is always `jump`, and `from` or `to` is absent while it is away from every route |
| `roamer.encountered` | `index, slot, species, level, mapId` | Same |

HeartGold emits a door warp before exit and entry. Walking across a map
connection emits exit, entry and then the step. Black and White report
zone changes in `Lifecycle.enter` and completed steps in `Lifecycle.stepped`.
A battle can hide the field without changing the zone.

| Battle event | HeartGold | Black and White |
| --- | --- | --- |
| `battle.started` | `kind, double, trainerId, trainerClass, level, species, speciesId` | Same plus `format` |
| `battle.turn_started` | `turn, playerAction, enemyAction` and `actions` in doubles | Same plus `weather` (`rain`, `sun`, `sand`, `hail` or absent) |
| `battle.move_used` | `turn, user, userId, side, target, targetId, move, moveId, moveNum, isCalled` | Same |
| `battle.fainted` | `turn, battler, battlerId, side, sideName, species, speciesId, partyIndex` | Same |
| `battle.battler_switched` | Same as fainted plus `previous, reason` | Same |
| `battle.turn_ended` | `turn` | Same |
| `battle.damage_dealt` | `user, target, move, damage, crit, typeMult` with 10 as neutral | Same |
| `battle.status_inflicted` | `target, status, source` | Same |
| `battle.ball_thrown` | `ball, mon, species, caught, shakes` | Same |
| `battle.exp_gained` | `mon, gained, levels` | Same |
| `pokemon.caught` | `mon, species, isNew, ball, destination, box, slot, game` | Same |
| `pokemon.before_give` | `ctx, species, level, isEgg`. Set `species`, `level` or `nickname` to change the gift. An Egg keeps its level and name. `cancel` works for `queueScript` gifts only | Same |
| `pokemon.level_up` | `mon, level, prevLevel, learnable` | Same |
| `pokemon.move_learned` | `mon, moveId` | Same |
| `pokemon.evolved` | `mon, fromSpecies, toSpecies, via` | Same |
| `battle.ended` | `result` | `result, turn` |

All four games pass a live `battle` reference. Prefer a snapshot for data
you keep. Double-battle `actions` use zero-based battler IDs as keys.
Each action has a `kind` and `battler` with command-specific fields such as
`slot`, `move`, `target`, `item` or `index`. Results are `win`, `lose`, `run`
or `catch`.

## Hooks

Use `mod.hooks:wrap(name, function(next, ...) ... end, priority)`. Higher
priorities wrap lower ones. Return `next(...)` to preserve the rest of the
chain. Registration returns a function that removes the wrapper.

| Hook | Arguments after `next` | HeartGold | Black and White |
| --- | --- | --- | --- |
| `core.update` | `game, dt` | Wrap the frame update | Same |
| `core.quit_to_launcher` | None | Return the launcher decision from `next()` | Same |
| `core.logic_speed` | `game` | Return a multiplier, rounded to a supported speed | Same |
| `input.step` | `game, dt` | Before input sampling | Before a DS input sample |
| `input.key` | `game, {phase, key}` | Skip `next` to keep the key from the game | Same |
| `input.gamepad` | `game, {phase, joystick, button, axis, value}` | Same as for keys | Same |
| `input.wheel` | `game, dy` | Skip `next` to stop the zoom step | Same |
| `input.pointer` | `game, {phase, source, id, x, y, gameX, gameY, insideGame, dx, dy, pressure, button}` | Skip `next` on `pressed` to keep the stylus from the game | Same |
| `render.hud` | `game, view` | Draw over the primary LCD | Same |
| `render.viewport` | `{width, height, pixelWidth, pixelHeight, dpiX, dpiY, generation}` | Return the window rectangle for the game | Same |
| `render.window` | `game, {canvas, x, y, width, height, windowWidth, windowHeight}` | Draw around the game while a viewport is active | Same |
| `render.letterbox` | `ctx` | Draw behind the screens | Same |
| `render.compose` | `renderer, ctx` | Return `true` to own the whole window | Same |
| `render.output_enabled` | None | Return `true` while `render.output` is needed | Same |
| `render.output` | `{canvas, width, height, gameX, gameY, gameWidth, gameHeight, scale}` | Return `true` to present the finished frame yourself | Same |
| `render.zones` | `game, zones` | Return palette zones for the primary LCD | Same |
| `zoom.range` | `lo, hi, scale` | Return the zoom limits | Same |
| `music.select` | `song, {reason, mapId, mapSong, onBike, surfing, kind, battleKind}` | Return the sequence number to play | Same |
| `music.volume` | `volume, {song, mapId, x, y, onBike, surfing, fading, optionScale}` | Return the volume, asked again every frame | Same |
| `save.new_game` | `draft` | Return the player draft for validation | Same |
| `save.write` | `game` | Return `false` to cancel before `save.writing` | Same |
| `battle.accuracy` | `{battle, user, target, move, rng}` | Return whether the move hits | Same |
| `battle.crit` | `{battle, attacker, moveId, highCrit, rng}` | Return whether the hit is critical | Same |
| `battle.damage` | `{battle, user, target, move, opts, rng}` | Return `damage, {crit, typeMult}` | Same |
| `battle.turn_order` | `player, playerMove, enemy, enemyMove, {battle, rng}` | Return `true` when the player moves first | Same |
| `battle.enemy_action` | `battle` | Return `{kind="move", slot=n}` to change its move | Same |
| `battle.run` | `{battle, pSpd, eSpd, attempts, rng}` | Return whether a wild battle is left | Same |
| `battle.enemy_switch_or_item` | `battle` | Return `{kind="switch", index=n}`, `{kind="item", item=id}` or `false` for a trainer's turn. A Pokémon that can't come in or an item the trainer lacks is ignored | Same. Its trainers never switch on their own |
| `battle.charge_required` | `{battle, user, target, move, charge, isCalled}` | Return `false` to use the move without its first turn | Same |
| `battle.field_residual` | `{field={weather, tokens}, battlers={player, enemy}, turn}`. In doubles `battlers` also has each battler ID | Return rows of `{side, amount, message, battlerId}`, taken as HP loss at the end of the turn | Same |
| `battle.style` | `battle` | Return `set` or `shift` | The port never offers a switch after a knockout yet |
| `battle.exp_award` | `{battle, participants, alive, recipients, holders, halved, loser, applyShare}` | Call `applyShare(mon, split, announce)` instead of `next` to share the experience yourself | Same |
| `battle.catch_exp` | `{battle}` | Return `true` to give experience for a catch | Same |
| `battle.low_health_alarm` | `{on, battle}` | Skip `next` to silence the alarm | Skip `next` to keep the battle music |
| `battle.menu_auxiliary` | `game, {kind}` with `wild` or `trainer` | Return `true` to take START while a command is chosen | Same |
| `battle.move_grid_navigation` | `battle` | Return `false` to step through the moves as a list with up and down | Same |
| `battle.bottom_ui_visible` | `battle` | Return `false` to hide the message and the command menus | Same |
| `battle.status_hud_visible` | `battle` | Return `false` to hide the HP panels | Same |
| `battle.caught_marker_visible` | `battle` | Return anything but `true` to hide the Ball beside a caught kind | Same |
| `battle.overlay` | `battle` | Draw over the battle, on the top screen in dual-screen mode | Same |
| `catch.rate` | `ball, mon, species, {battle, rateOverride, rng}` | Return `caught, shakes` | Same |
| `exp.gain` | `{battle, mon, defeatedDef, level, isTrainer, participants}` | Return the experience | Same |
| `evolution.check` | `game, mon, evo, trigger` | Return whether the row applies | Same |
| `trainer.party` | `class, id, party` | Return the list to fight | Same |
| `screen.render_visible` | `state` | Return `false` to leave a mod screen out of the picture while it keeps its input | Same |
| `ui.start_menu.items` | `game, items` | Return the menu's rows, asked each time it opens. See [mod screens](#mod-screens) | Same |
| `ui.options.rows` | `game, rows` | Return the rows of the Options screen | Same |
| `ui.party.submenu` | `game, items, mon, {overworld}` | Return the rows of the party menu outside battle. See [mod screens](#mod-screens) | Same |
| `ui.party.grid_navigation` | `partyMenu` | Return `false` to step through the battle party as a list with up and down | Same |
| `ui.list_menu` | `opts, {game, title, kind, itemCount}` | Options of a `mod.ui.ListMenu` | Same. The port's own lists have the kind `services` and use `wrap` and `pageJump` |
| `ui.naming.grid` | `grid, {lower, title, maxLen, page, game}` | Return rows of the same shape with other letters of the cartridge's font. Asked once per page. `page` is absent for a `mod.ui.NamingScreen` | Same |
| `item.use` | `game, battle, itemId, target` | Skip `next` to claim the use and spend nothing, or pass it another item. `target` is absent where the player has yet to pick one | Same |
| `pokemon.sprite` | `path, {species, side, kind, mon, shiny, trueColor, data}` | Return the path of a PNG. Up to 80 × 80 pixels, or two frames side by side | Same, with one frame of any size |
| `pokemon.icon` | `path, {species, mon, name, data, kind}` | Return the path of a PNG, square or with two frames one above the other. It is drawn at 32 × 32 pixels. `false` draws none | Same |
| `pokemon.level_visible` | `mon, {where, game}` with `battle.enemy`, `battle.player`, `party` or `summary` | Return `false` to hide the level | Same |
| `encounter.roll` | `encDef, {mapId, terrain, rng, kind, table}` | Return `{species, level}` or `nil`. `kind` is `wild`, `contest`, `safari` or `sweet_scent` | Same. `kind` is `wild`, `sweet_scent` or `fishing`, and `table` is `grass`, `darkGrass`, `rustlingGrass`, `water`, `ripplingWater`, `fishing` or `ripplingFishing` |
| `encounter.species` | `enc, {mapId, terrain, rng, kind, table}` | Return `{species, level}` | Same |
| `encounter.table` | `dist, {mapId, terrain, preview, opts}` | Return the `species = percent` table that `effectiveEncounters` reports | Same |
| `encounter.fishing` | `rod, mapId, candidates` | Return `{species, level}` or `nil` | Same. The rod is always `SUPER_ROD` |
| `trainer.before_battle` | `game, {trainerClass, partyIndex, trainerId, mapId, npcId}, continue` | Return `true` to hold the battle, then call `continue()` or `continue({cancel=true})` once | Same |
| `catch.nickname` | `mon, {battle, name, game, species}` | Return a name of up to 10 characters, `false` to keep the species name or `true` for the usual question | A name is used. There is no question to skip after a catch |
| `catch.party_full` | `{battle, mon, name, game, species}` | Return `true` to take the catch instead of the box | Same |
| `fieldmove.eligibility` | `moveId, {save, data, party}` | Return the member that uses the move, or `nil` | Same |
| `movement.collision` | `allowed, {map, mover, dir, fromX, fromY, toX, toY, reason}` | Return whether the player may step there | Same |
| `movement.speed` | `frames, {onBike, surfing, running, dir, player, input, save}` | Return the length of the step in frames at 60 Hz | Same |
| `warp.destination` | `mapId, x, y, {warp, lastMap, data}` | Return the three values. A blocked tile or unknown map keeps the door's own | Same |
| `world.talk` | `game, target` | Skip `next` to claim the press | Same |
| `script.command` | `ctx, name, args` | Pass another name or arguments to `next`, or skip it. `args.op` is the number | Rows of [queued scripts](#queued-scripts) only. The cartridge's commands read their own operands, so there is nothing to pass |
| `held_item.trigger` | `{battle, mon, item, effect, parameter, def, trigger}`, asked only for a Pokémon that holds something | Return `effect, parameter`. Return `nil` to keep the item from acting | Same |
| `gender.roll` | `{species, level, ratio, personality, def}` | Return `male`, `female` or `genderless`. A gender the game sets itself stays | Same |
| `shiny.roll` | `{species, level, def, personality, ivs, otId, otSecretId}` | Return whether the Pokémon is shiny. One the game makes shiny itself stays | Asked once, when a wild, given or bred Pokémon is made, and again when an Egg hatches. A Mystery Gift is asked about only when its card leaves it open |
| `breeding.compatibility` | `{data, mon1, mon2, dayCare}` | Return 0 to 255. The cartridge knows 4 rates, so the nearest one counts | Same |
| `world.follower.spawn` | `game, {player, map}` | Return `false` to hide the partner, asked once per tile | No partner on the field |

`mod.input:tap(game, button)` queues a press. Hold with
`local token = mod.input:press(game, button)` and release with
`mod.input:release(token)`. Accepted names are `up`, `down`, `left`,
`right`, `a`, `b`, `start`, `select`, and in the DS games also `x`, `y`, `l` and
`r`. The GBA games take `l` and `r`. A button the game doesn't have raises an error.

For the HUD, `view.width` and `view.height` describe the window. Use `gameX`, `gameY`,
`gameWidth` and `gameHeight` on `view` for the primary 256 × 192 display
in window coordinates. `scale` converts LCD pixels to window units.
`dpiX` and `dpiY` describe pixel density. The rectangle already accounts
for dual screens, letterboxing and the Gen 5 Android viewport.

The render context carries both displays: `sceneCanvas` is the primary LCD
and `bottomCanvas` the lower one in dual-screen mode. Both canvases are
512 × 384 and `Sx` and `Sy` map them to the window. `ox` and `oy` give
the top left corner of the primary LCD.

## Render pipelines

`mod.content.render_pipelines` takes the same records as in
[Gen 1 to 3](modding.md#rendering-pipelines), so a mod can draw the field
itself or grade the picture. Every pipeline starts OFF. The player switches
it with its row in the options list or its `hotkey`, and the level is saved
with the game's options. With none switched on, the game draws as it always
does.

`drawWorld` stays inert until the record sets `gen4 = true` for HeartGold
or `gen5 = true` for Black. `worldPresent` runs on the canvas `drawWorld`
returned, and `present` on the whole window. They need no flag.

```lua
mod.content.render_pipelines:register("voxel", {
  label = "VOXEL", levels = { "OFF", "ON" }, hotkey = "f8",
  gen4 = true, gen5 = true,
  drawWorld = function(ctx)
    local canvas = drawMyWorld(ctx.cam, ctx.project)
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.draw(ctx.renderer.uprightCanvas)
    love.graphics.draw(ctx.worldCanvas)
    love.graphics.pop()
    return canvas
  end,
})
```

| `ctx` field | Meaning |
| --- | --- |
| `generation`, `claimed`, `level`, `actorMode`, `transition`, `game`, `scene` | Which frame this is. `transition` is true while a battle is starting |
| `width`, `height` | 512 × 384, the size of the primary LCD's canvas. A returned canvas of another size is stretched to it |
| `cam` | `x`, `y`, `z`: the point the camera looks at. `sin`, `cos`: its pitch. `rx`, `rz`: its turn. `inv`: one over its distance. `near`, `scale`, `ground`, and `dark` in an unlit place |
| `project(x, y, z)` | Canvas position and pixels per unit of a point under the game's camera, or `nil` behind it |
| `worldCanvas` | Transparent, with the weather and the effects that lie over the whole field |
| `renderer.uprightCanvas` | With `actors = "engine"` (default): people, their shadows and emotes, hidden where the map covers them |
| `actors` | Everyone in view: `actor`, `image`, `width`, `height`, `foot` (pixels below the feet), `x`, `y`, `z`, `jump`, `scale`, `alpha`, `dir`, `emote` and, on Black, `mirror` |
| `drawActors()` | Draws and returns `uprightCanvas` when `actors` is `"mod"` |
| `drawFx(project, scale)` | Draws the emotes under your own projection, which may return its scale as a third value |

World units are the same in both games: 16 to a tile, `x` east, `y` up and
`z` south. The center of tile (3, 5) is `x` 56, `z` 88.

`available`, `gate`, `update`, `invalidate`, `priority`, `defaultLevel`,
`required`, `actors`, `keepTilt` and `ownsField` work as they do on Gen 3. Returning
`nil` hands the frame back to the game, and an error retires the pipeline.
`render.compose` finds the claimed picture in `ctx.worldOverride`.

Some parts of the Gen 1 to 3 contract have no counterpart here:

- `paletteFor` and `spriteColors`: DS textures and sprites have their colors already.
- `deferNativeTiles`: the DS field is made of models, not tiles.
- `drawFx` covers emotes only. Other effects are models of the map, or are in `worldCanvas`.
- The field is never larger than 512 × 384. Everything the game draws over it shares that canvas.
- Photos in HeartGold's album keep the game's own picture.
- Black's weather also tints the map. A mod's own world has to add that itself.

## Mod screens

Register a screen with `mod.content.screens:register("QuestLog", {new=function(game) ... end})`
and open it with `mod.ui.push(game, "QuestLog", ...)`, or push any state
table onto `game.stack`. The game waits while a screen is open. `game.stack`
has `push`, `pop`, `top` and `clear`. The DS games have no built-in screens to
open or replace by name.

A state may have `enter`, `exit`, `update(dt)` and `draw`. It draws on the
upper display, or the only one, in a 160 × 144 area at its center. Set
`gbaCanvas` for a 240 × 160 area or `dsCanvas` for all 256 × 192 pixels.
`isOpaque` blacks out the game around it. The widgets, `Font` and `TextBox`
use the cartridge's own font and windows. `TextBox` refuses the `choice` and
`stay` options.

Rows for `ui.start_menu.items` are `{id, label, onSelect}`. The buttons are
fixed in all four games, so a removed row loses its button, a new `label` or
`onSelect` is used in place, and the order is kept. Added rows come first on
the Options page, which keeps its button while there are any. The IDs are `dex`, `party`, `bag`, `gear` on HeartGold,
`trainerCard`, `save`, `options` and `exit`.

Rows for `ui.party.submenu` are `{label, action}`. HeartGold has `SUMMARY`,
`SWITCH`, `ITEM` or `MAIL`, and `CANCEL`. Black and White have `SUMMARY`,
`SWITCH`, and `ITEM` or `MAIL`, with QUIT always last. A field move has its ID in `action` and `move`. Rows can be moved,
renamed or removed. Add `{label, onSelect=function(mon, game) ... end}`, or
`{label, move="FLASH"}` to use a field move the Pokémon doesn't know. The
game still checks the badge and the place.
HeartGold shows up to 16 rows beside `CANCEL`.

`path` is a name such as `heartgold/pokemon/front/PIKACHU`,
`black/icons/PIKACHU` or `white/icons/PIKACHU`. The picture comes from the cartridge. There
is no file at that path, so return it unchanged to keep the picture.
`mod.ui.PokemonIcon.draw(game, summary, x, y, opts)` draws a cartridge icon.

```lua
mod.hooks:wrap("ui.start_menu.items", function(nextLink, game, items)
  items = nextLink(game, items)
  items[#items + 1] = { label = "QUESTS", onSelect = function()
    mod.ui.push(game, "QuestLog")
  end }
  return items
end)
```

## World and party

`mod.world:current()` returns a copy with `mapId, x, y, facing`
and `block = {kind="tile", tileSize=16, cellSize=16, coordinateBase=0}`.
HeartGold also supplies `elevation` and exposes its `z` as `y`. Facing is `up`, `down`, `left` or `right`.

- HeartGold uses [map names](../src/mods/gen4/MapNames.lua) such as
  `ROUTE_33`. Outdoors share a grid. Interiors start at zero. A position
  can remain available under a menu or battle.
- Black and White require a visible field state. They use IDs such as
  `ZONE_391` and add `zone, partyCount, badges, money, slot, player`.

`mod.world:party()` returns a detached, one-based list. An empty table
means no party members. A failed read returns `nil, reason`. Each member
has `species, name, level, hp, maxHp, isEgg, stats, moves` and optional
`item`. Species, moves and items use IDs derived from the English names,
such as `FARFETCHD`, `TACKLE` and `MASTER_BALL`. Move slots contain
`{id, pp}`. Stats include `hp` (maximum), `attack`, `defense`, `speed`,
`specialAttack`, `specialDefense` and `special` (Special Attack).

HeartGold adds `shiny`, optional `nickname` and `status`, a copied `native`
record and `maxPp, ppUps` per move. Use `mod.world:canReorderParty()` before
`mod.world:reorderParty(from, to)`, which swaps two occupied one-based
slots while the player is idle in the field.

Both games also fill in these fields, except for an Egg:

| Field | Value |
| --- | --- |
| `gender` | `male`, `female` or `genderless` |
| `nature`, `ability` | IDs such as `ADAMANT` and `BLAZE` |
| `form` | 0 for the first form |
| `friendship` | 0 to 255 |
| `ivs`, `evs` | `hp`, `attack`, `defense`, `speed`, `specialAttack`, `specialDefense` |
| `experience` | `now`, `level` (where this level starts), `next` (where the next one starts, absent at level 100) and `progress` from 0 to 1 |

`mod.world:describe("nature", id)` returns `id, name, raises, lowers`. The last
two are stat names, and absent for a nature that changes nothing.
`mod.world:describe("ability", id)` returns `id, name, description`. Without an
ID, either one returns the whole list. Check `mod:supports("world", "describe")`
in a mod that also runs on older games, which don't have the call.

### Bag

`mod.world:bag()` lists the pockets in the game's own order, each with
`id, name, items`. An item has `id, name, count, usable`. `usable` says
whether it does anything in the field.

- HeartGold: `ITEMS`, `MEDICINE`, `BALLS`, `TMS_HMS`, `BERRIES`, `MAIL`,
  `BATTLE_ITEMS`, `KEY_ITEMS`.
- Black: `ITEMS` (Poké Balls too), `MEDICINE`, `TMS_HMS`, `BERRIES`, `KEY_ITEMS`.

`mod.world:useItem(id, {slot = n})` uses one the way the Bag does, with its
messages, evolutions and the `item.use` hook. `slot` is the party member it
is for. Leave it out and the player picks. The player also picks a move to
forget or to restore. It returns `true` once the use has started. An unknown
item, one the player doesn't have, one without a use in the field, an Egg and a
busy world return `nil, reason`. The field comes back on its own afterwards.

### Pictures

`mod.world:picture(kind, id, options)` returns `image, quad, width, height`,
ready for `love.graphics.draw(art.image, art.quad, x, y)`. Pictures are the
cartridge's own, with the colors and replacements of other mods. Don't release
them.

| Kind | ID | Options |
| --- | --- | --- |
| `pokemon` | Species | `side` (`front` or `back`), `form`, `shiny`, `gender` (`male` or `female`) |
| `icon` | Species | `form` (HeartGold draws it, Black has one icon for each species here), `egg = true` |
| `item` | Item | None |
| `person` | Sprite number, or the name of a [sprite of a mod](#sprites-colors-and-letters). Without one, the player | `facing` |

`pokemon` and `icon` also take `slot = n` in place of an ID, for a party member
as it is. An Egg only has an icon. A person can come with `mirror = true`. Draw
that one flipped from left to right. HeartGold's Pokémon are 80 x 80, Black's
are as large as the picture is.

### Town map

`mod.world:townMap()` returns the map from the Town Map screen:

- `draw(x, y, scale)` draws it. `width` and `height` are its size at scale 1.
- `x` and `y` are where the player is, absent where Black's map has no place for them.
- `places` has a row for each place the player may know of: `mapId`, `name`,
  `region`, `x`, `y`, `width`, `height`, `visited`, `fly` and `current`. `x` and
  `y` are the middle of a box of that size, which covers a long route from end
  to end in HeartGold. In Black each box is 16 × 8, the size its Town Map
  reacts to. The first row whose box has a point is the one there. Pass `mapId` to `flyTo`
  when `fly` is true. HeartGold only keeps track of visits to towns, so
  `visited` is absent for its routes and caves.

HeartGold's map ends where the player's does: Johto, then Indigo Plateau, then
Kanto. `region` is `JOHTO`, `KANTO` or `INDIGO`, and `UNOVA` in Black. A Black
import that lacks the Town Map returns `nil, reason`. Fly doesn't cross between
Johto and Kanto, for `flyTo` either.

### Pokégear

HeartGold and SoulSilver only. Black refuses these calls.

`mod.world:gear()` returns what the Pokégear knows, or `nil` before the player has it:

- `cards` lists the cards by name: `settings`, `radio`, `map` and `phone`.
- `contacts` has a row for each number, in the player's own order: `id`, `name`,
  `trainerClass`, `mapId`, `canCall`, `wantsRematch` and `hasGift`. `canCall` is
  false for all of them where the phone has no signal.
- `ringing` is the `id` of whoever is calling right now.
- `stations` has a row for each station received here: `id`, `name`, `show` and
  `playing`. The name is that of the show, which some stations change by the
  hour. The `id` stays the same. Without the Radio Card the list is empty.
- `radioOn` tells whether the radio plays. It keeps playing where its station
  can't be tuned in, and then no row is `playing`.

`mod.world:openGear(card, contactId)` opens the game's own Pokégear on a card,
or `phone` without one. With a contact it calls them right away. While the phone
is ringing it answers that call instead. Closing the Pokégear leads back to the field.
It can't be opened where the Start menu lacks it, such as in the Bug-Catching
Contest.

`mod.world:tuneRadio(id)` plays a station from `stations`, as if the player had
tuned it in and closed the Pokégear. Without an `id` it turns the radio off.

### Clock and weekly events

`mod.world:clock()` returns the game's own time: `weekday` counted from Sunday,
0, then `hour`, `minute` and `period`, which is `MORNING`, `DAY`, `EVENING`, `NIGHT` or
`LATE_NIGHT`. Black also has `season`: `SPRING`, `SUMMER`, `AUTUMN` or `WINTER`.
There the hours of each period change with the season.

`mod.world:weeklyEvents()` returns a row for each thing that only happens at
times:

- `id` and `kind` name it. `mapId` and `place` tell where.
- `days` lists the weekdays, counted from 0 like `weekday`.
- `hours` has `from` and `to` where the time of day matters. When `to` isn't
  after `from`, it goes on past midnight.
- `seasons` lists the seasons where they matter.
- `item` or `species` is what waits there, if it is one thing.
- `state` is `open`, `later`, `done` for today or for good, or `locked` while the
  story isn't that far.

| Game | `id` |
| --- | --- |
| HeartGold and SoulSilver | `MONICA`, `TUSCANY`, `WESLEY`, `ARTHUR`, `FRIEDA`, `SANTOS`, `SUNNY`, `BUG_CONTEST_1` and `BUG_CONTEST_2` for its two gates, `HAIRCUT_OLDER`, `HAIRCUT_YOUNGER`, `HERB_SHOP`, `BARGAIN_SHOP`, `RETURN_FRUSTRATION`, `LAPRAS`, `CLEFAIRY_DANCE`, `OUTBREAK` |
| Black | `CAFE_WAREHOUSE`, `CASTELIACONE`, `ROYAL_UNOVA`, `MUSHARNA`, `BLACK_EMPIRE`, `ANVILLE_TRADERS`, `OUTBREAK` |

`OUTBREAK` is there once the outbreaks have started, with today's place and
species. The week siblings give their item once. After all seven, each gives a Ribbon on
their day, and `item` is absent.

### Steps

`mod.world:canStep(x, y, dir)` tells where one step from any tile of the
player's map leads. It counts ledges, height, railings, people and the way the
player travels now. It changes nothing, and doesn't ask the `movement.collision`
hook. It returns `nil` and a reason, `blocked`, `person` or `boundary` for a map that isn't
open, or a row:

- `mapId`, `x`, `y` and `facing` after the step
- `jump` over a ledge, which lands two tiles away
- `warp` through a door or stairs
- `elevation` in HeartGold, and `rail` on a curved path in Black, like that of
  `current()`

To go on from there, pass the row as the fourth argument:
`mod.world:canStep(to.x, to.y, "up", to)`. That keeps the floor of a bridge, the path
where two cross, and the map. Without it the player's own tile counts
as where they stand, and any other tile as its ground or its first path.

On a curved path a direction follows the path as the buttons do. Two steps can end on
the same tile there, since a path has more places than the map has tiles.

### Day Care and Eggs

`mod.world:dayCare()` returns what the Day Care holds. Reading it doesn't ask
the `breeding.compatibility` hook, so the numbers are the cartridge's own:

- `boarders` has up to two rows with `species`, `form`, `nickname`, `gender`,
  `shiny`, `item`, `level` on arrival, `levelNow`, the `fee` and `moves`. In
  HeartGold a Pokémon learns its new moves when you pick it up.
- `compatibility` is 0, 20, 50 or 70.
- `eggWaiting` tells that an Egg is there to collect.
- `stepsToCheck` is how many steps until the game next rolls for an Egg. It is
  absent with fewer than two boarders or an Egg waiting.
- `chance` is how likely that roll is to give one, from 0 to 1.

In `mod.world:party()` an Egg has `eggCycles`, the cycles left, and `eggSteps`, the
steps left. Both count with what the party's abilities do now.

### Busy

`mod.world:isBusy()` returns `false`, or `true` and why: `battle`, `dialog`,
`menu`, `moving` or `script`. Calls that change the world refuse until it is
`false`.

### Playing with others

The DS games follow the older games' rule for online play. A mod with a
hook, an event, a permission, an input or content other than pictures, sound,
text and names stops battles and trades in the Union Room, and so does one
whose manifest leaves `affects_link` on. Both players need a game without such mods.
Black doesn't call battle hooks or a mod's move effects against another player.

### World calls

Every call returns `nil, reason` when it can't run. Calls that change the
world need the player to be idle in the field.

| Call | HeartGold | Black and White |
| --- | --- | --- |
| `warpTo(map, x, y, facing, opts)` | `opts` takes `arrive`, `keepMusic`, `fade` and `onDone`. A blocked tile is refused | Same, but `arrive` looks like any other warp |
| `canFly()`, `flyTo(map)` | Visited towns only, with a party member that can use Fly | Same |
| `startWildBattle(species, level, onDone)` | A loss blacks out | Same |
| `toggleObject(map, ref, visible)` | Sets the object's own flag, so the change is saved | Same. Actors on a curved path can't be hidden |
| `spawnNpc(map, def)`, `removeNpc(id)` | `def.sprite` is the cartridge's sprite number, or the name of a [sprite of a mod](#sprites-colors-and-letters) | Same, with the Gen 5 model number |
| `npc(map, ref)` | `scriptMove`, `marchInPlace`, `stepNow`, `face`, `placeAt`, `setPassable`, `setAppearance`, `position`, `isMoving`, `canStep` | Same |
| `effectiveEncounters(map, terrain, opts)` | `opts.daytime` picks the time of day | `opts.season` is `SPRING`, `SUMMER`, `AUTUMN` or `WINTER` |
| `availableFieldActions()`, `useFieldAction(id, opts)` | `bicycle`, `fish` and every field move of the party that works here, except Fly | Same |
| `mapOverview(mapId, opts)` | Rows of tiles plus `x0` and `y0`, where the map starts on the shared outdoor grid. `markers` also has `trainer`, with `defeated`, `trainerId`, `name`, `facing`, `sprite` for `picture("person", …)` and an `id` that `npc` takes and that stays the same | Same. A few people in the stadiums have no picture and no `sprite` |
| `liveMaps()`, `invalidateMap(map)` | The current map and its neighbours | Same |

`rows[1]` of `mapOverview()` is the row `y = originY`, and its first letter is
`x = originX`. Both are 0 but for a few maps of Black whose paths go below 0,
such as Victory Road.

Some of Black's maps, such as Victory Road and Skyarrow Bridge, have curved
paths and no grid. `x` and `y` are the tile of the map there too: in `current()`,
`position()`, `world.stepped`, `world.interacted`, `player.warped` and the
`markers`. `mapOverview()` shows every tile a path covers, and paths that cross
over each other share tiles. `current().rail` has the place on the path as
`line`, `distance` and `lane`, and is absent anywhere else. `warpTo` can't land on a path.

`mapOverview(mapId)` works for every map, also one the player isn't on.
Without an ID it is the player's own. The older games refuse any other map.
Markers of the kinds `item` and `hidden` have a lasting `id`, the `item`, its
`count` and `taken`. Those already picked up are left out, as in the older
games, unless you ask with `mapOverview(mapId, {taken = true})`. Use `nil` for
the map to ask for the player's own.

`mapOverview(mapId, {detail = true})` adds `detailRows`. It has the size and the
letters of `rows`, and these besides:

| Letter | Tile |
| --- | --- |
| `g`, `G` | Tall grass, and the very tall grass of HeartGold |
| `>`, `<`, `^`, `v` | A ledge, and the way you jump over it |
| `C` | A counter you talk across |
| `D`, `S` | A door, and stairs, ladders or escalators, in HeartGold. In Black they are `+` like any other warp |

`replaceBlock` and `activeBlockAt` don't apply. DS maps are 3D models with
no set of blocks to pick from. Spawned people last until the adventure is
closed and are not saved.

### Queued scripts

`mod.world:queueScript(rows, {onDone = fn})` runs the same row lists as in
the other games. The whole list is checked first, so a refused list changes
nothing. `onDone(ok, reason)` always runs, and may queue the next script.
Species and items go by name or by number. Music and sounds go by the
cartridge's sequence number.

| Rows | HeartGold | Black and White |
| --- | --- | --- |
| `label`, `jump`, `jump_if_true`, `jump_if_false`, `end`, `wait`, `wait_flag`, `wait_sound` | Same as in other games | Same |
| `text`, `ask`, `choice`, `text_opts` | `{PLAYER}` and your own names in braces are filled in | Same |
| `check_flag`, `set_flag`, `clear_flag` | Native or `mod:` flags, trainers too | Native or `mod:` flags |
| `set_field`, `set_option` | `mod:` fields, or an existing number, string or switch of the save or the options | Same |
| `check_*`, `give_*`, `take_*`, `heal_party`, `mark_seen` | Same as in other games | No `take_coins`, and no received text for `give_pokemon` |
| `move_*`, `walk_npc`, `place_npc`, `face*`, `show_object`, `hide_object` | People go by ID or `<map>_obj_<n>` | Same. Actors on a curved path can't be moved |
| `emote` | `shock`, `question`, `happy` | `shock`, `question` |
| `fade`, `warp`, `remember_outdoor` | Any walkable tile for the Escape Rope | `remember_outdoor` needs a tile with a warp |
| `start_battle`, `static_battle`, `check_battle_result` | A loss blacks out and ends the script | Same |
| `open_mart` | 0 for the ordinary stock, or a counter's number | 0 only |
| `trade` | The number of an in-game trade. The player picks the Pokémon | Same |
| `play_*`, `stop_music`, `fade_music`, `text_sound`, `engage_music` | Same as in other games | Same |

`replace_block`, `push_screen`, `pan_camera` and `march_in_place` are refused.

### Black and White flags

Native flags take integer IDs from 0 through 4095. Mod flags use the same
`mod:` names as on HeartGold.

### HeartGold flags

Use `mod.world:getFlag("mod:visited")` and
`mod.world:setFlag("mod:visited", true)`. The full name
`mod.<your-id>.visited` appears in `flag.changed`. Other mods' prefixes
are refused. Unset flags read as `false`. Reserve `worldFlags` in your
`mod.save` data for this API.

Native flags take integer IDs from 1 through 2911. IDs 1360 through 2097
track defeated trainers. Native writes require a boolean and can fail
while the world is busy or if the resulting player fails validation.
Check for `nil, reason` and
use a disposable save when changing progression flags.

## Battle snapshots and commands

`mod.battle:snapshot()` returns a copy or `nil, reason`. A battle start
event can arrive before Gen 5 has valid battlers. Read again on a later
update. Treat `revision` as a context identifier. It can stay unchanged
across many frames.

- All four games return `kind, double, prompt, revision, battlers`. Look for
  `player, enemy, active, moves` when choosing. `active` is a battler ID.
  Iterate the `battlers` list and read each row's `id`. Even IDs belong
  to the player, odd IDs to the enemy. Empty positions can be skipped.
  Rows include `side, species, name, level, hp, maxHp, active`. Command
  moves include `slot, id, name, pp, maxPp`.
- Both add `turn, catchable, party, items, targets` and optional
  `message` lines. Items have `id, name, count, ball, needsTarget, needsMove`,
  and balls a `catchChance` as a percentage unless a mod wraps `catch.rate`. Battlers include `stages, status,
  absent`, and HeartGold a `partyIndex` where known. Moves add `type, power,
  accuracy, disabled`. A catching tutorial has `kind = "oldman"` and rejects
  commands.
- `canSwitch` and `canUseItem` tell whether `switch` and `item` are possible
  now. Each party row has its own `canSwitch`, and a `switchReason` when false.
- Black and White add `format` (`single`, `double`, `triple` or `rotation`) and
  numeric `speciesId` on battlers. Only player battlers expose moves.
  Triple battles use the IDs 0 to 5. All four games report `menu`, `moves`,
  `target`, `party` or `locked` prompts. A rotation battle also
  asks `target` for the Pokémon that turns to the front. Black's questions
  about sending in another Pokémon are `party` too: answer `switch`, or `back`
  to run or keep battling. HeartGold can also report `advance`.

All four games accept a plain table in `mod.battle:submit(intent)`. Include a
positive integer `id` that increases with every accepted command and the
latest snapshot's `revision`. Send one command, then read a fresh snapshot.

| Prompt | Additional intent fields |
| --- | --- |
| `menu` | `kind="menu"`, `choice="fight"`, `"item"`, `"party"` or `"run"` |
| `moves` | `kind="move"`, `slot=1` through `4` |
| `target` | `kind="target"`, `target` set to an ID from `targets` |
| `moves` or `target` | `kind="back"` |
| `menu`, `party`, or an open Bag | `kind="switch"`, `slot` set to a party slot |
| `menu`, or an open Bag or Party | `kind="item"`, `item` set to an ID from `items`, `slot` when it has `needsTarget`, `move` (1 to 4) when it has `needsMove` |

Success returns `true`. Stale revisions, replayed IDs, covered menus and
invalid choices return `nil, reason`. `switch` and `item` make the whole
choice and leave no Bag or Party screen open. `menu` with `item` or `party`
only opens the screen for the player.

`switch` also replaces a fainted Pokémon. When HeartGold first asks whether to
use the next one, or to switch before a trainer's next one, `canSwitch` is true
and `switch` answers yes. An item with `needsTarget` can go to any party
member it has an effect on.

## Persistence

Use `mod.save:get(key, default)` and `mod.save:set(key, value)` for small,
serializable values that follow normal saves. Entry-time values seed a
missing mod bucket. Read through the API again after Continue or a console
switch. A cached table can still point to the previous adventure.

- **HeartGold and SoulSilver** embed `modData[mod.id]` in
  `saves/heartgold/slot*.lua` and `saves/soulsilver/slot*.lua` respectively.
  New Game gets a fresh playthrough identity. Continue applies
  `save.loading` and migrations to a draft before opening it. Invalid edits
  are discarded. Keep metadata, options and the mod data container intact.
  `save.created` runs before map entry and `save.loaded` runs after it.
- **Black** and **White** keep `modData[mod.id]` in their own slots under
  `saves/black/slot*.lua` and `saves/white/slot*.lua` respectively. The
  [lifecycle](../src/core/game5/Lifecycle.lua) adopts the adventure before
  map events. Save callbacks receive `version, modData, meta`. A reload
  replaces the active player and invalidates earlier references.

`save.writing` signals an attempt. The DS games expose no save-complete
event. On Continue, `modsDiff` lists `added` and `removed` IDs and
`changed` entries with `id, from, to`. Register upgrades with
`mod.migrations:add("2.0.0", function(bucket, save) ... end)`.
For an existing bucket, steps run in version order when the stored version
is below the step and the active version reaches it. Edit your bucket only.
The DS games discard a failed migration draft and preserve the previous
version records so a later Continue can retry the upgrade.

For independent writes use `mod.storage:context(mod.game)` to check the
active scope. It returns `engineVersion, gameVersion, playthroughId`.
Pass `mod.game` first to `:write`, `:read`, `:writeBytes`, `:readBytes`,
`:list` and `:delete`. Keys like `history/visits` resolve under
`mod_storage/<gameVersion>/<playthroughId>/<modId>/`. Use data-only tables
or byte strings with separate keys. Writes take effect independently of
the next game save. Check the returned error code and message on failure.
At the HeartGold title, `mod.storage:selected(mod.game)` can bind to an
existing identified slot. Its reads and writes take only the key and
any value. Changing slots or entering the adventure invalidates access.

## Contributor checks

The ROM-free example loads the same mod on all four DS games. The settings
fixture checks that Black and White use separate schema files.

```sh
luajit mods/examples/example_ds_journal/tests/example_ds_journal_test.lua
luajit tests/modkit/cases/ds_launcher_options.lua
```

Use [muted OrbStack guests](heartgold-orbstack.md) with read-only inputs
and private writable saves. Follow the [build and test guide](johto-unova-development.md)
for prerequisites. From the repository root, choose the relevant check.

```sh
bash scripts/heartgold-orb/orb.sh run hg-mod -- luajit tests/engine/heartgold_mod_api3_startup_test.lua
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-mod -- luajit tests/modkit/cases/gen5_host.lua
```

The host fixtures exercise engine dispatch.
For persistence changes, see the [HeartGold migration fixture](../tests/engine/heartgold_mod_migrations_test.lua)
and [Black persistence fixture](../tests/gen5/test_black_persistence.lua).
Check a cold Continue, a different slot and a boot with the mod disabled.

Keep ROMs, saves and extracted data out of mod packages.
