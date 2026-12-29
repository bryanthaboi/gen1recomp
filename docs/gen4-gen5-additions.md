# What Gen 4 and Gen 5 add

HeartGold, SoulSilver, Black and White reuse the hook, event and registry names of
Gen 1 to 3. This page lists the calls and data a mod sees there for the first
time. For what each game serves, read the [capability matrix](mod-api-ds.md#capability-matrix).
The HeartGold examples also apply to SoulSilver, and the Black examples
also apply to White.

## Manifest

| Token | Covers |
| --- | --- |
| `heartgold` | HeartGold |
| `soulsilver` | SoulSilver |
| `gen4` | HeartGold and SoulSilver |
| `black` | Black |
| `white` | White |
| `gen5` | Black and White |

All of them need `"api": 3`. `all` covers Gen 1 to 3 only, so name the DS games too.
A mod that lists only `heartgold` does not run on SoulSilver.
`mod.generation` is `4` or `5`. In an open adventure,
`mod.storage:context(mod.game).gameVersion` identifies the edition.

## World calls

`mod.world` has ten calls that only these games have: `describe`, `bag`,
`useItem`, `picture`, `townMap`, `isBusy`, `clock`, `weeklyEvents`, `canStep`
and `dayCare`. HeartGold also has `gear`,
`openGear` and `tuneRadio`; Black has no Pokégear. They are described under
[World and party](mod-api-ds.md#world-and-party).

`mapOverview(mapId)` draws up any map. The older games refuse any map but the
player's own. Its options `taken` and `detail` are new too.

`mod.input` also presses `x`, `y`, `l` and `r`. The GBA games take `l` and `r`.

## Battle commands

`mod.battle:submit` takes two kinds the older games refuse: `switch` and
`item`. Black takes every battle item its Bag offers. See [Battle snapshots and commands](mod-api-ds.md#battle-snapshots-and-commands).

## Fields and values

| Where | HeartGold | Black |
| --- | --- | --- |
| `mod.world:current()` | `elevation`, 16 to a tile | `zone`, `partyCount`, `badges`, `money`, `slot`, `player` |
| `current().block.kind` | `tile`, 16 px | `tile`, 16 px |
| `current().rail` | absent | `line`, `distance` and `lane` on a curved path |
| Map IDs | names from `src/mods/gen4/MapNames.lua` | `ZONE_<number>` |
| `battle.started` | nothing new | `format`: `single`, `double`, `triple`, `rotation` or `multi` |
| `battle.turn_started` | nothing new | `weather`: `rain`, `sun`, `sand`, `hail` or absent |
| `battle.ended` | nothing new | `turn` |
| `mod.battle:snapshot()` | `stages` on each battler | `stages` and `format` |
| `mod.world:party()` | `gender`, `nature`, `ability`, `form`, `friendship`, `ivs`, `evs`, `experience`. An Egg has `eggCycles` and `eggSteps` | Same |
| `mapOverview().markers` | `kind = "trainer"`. `item` and `hidden` have `id`, `item`, `count` and `taken` | Same |
| `flag.changed` | `id` for the cartridge's flags | Same |
| Battler IDs | 0 to 3 | 0 to 5 in triple and rotation battles |
| `map.entered` | nothing new | `map = {id, zone}`, `via = "zone"` |

A `multi` battle raises events, but its snapshot returns
`nil, "battle snapshot unavailable"`.

## Same name, different behavior

- `battle.ended` reports `catch`. Gen 1 reports `caught`.
- `save.loaded` follows `map.entered` on HeartGold and comes before the map
  events on Black.
- `world.stepped` has no `tile` on Black.
- The catching tutorial raises no battle events, and `submit` refuses it.
- The cartridge's flags are numbers: 1 to 2911 on HeartGold, 0 to 4095 on Black.
- `mod.game.save` is a method on HeartGold. Use `mod.save`.
- Engine modules of another generation are refused by `require`.
- Names of cartridge pictures start with the game, such as
  `soulsilver/icons/PIKACHU`.
- The launcher is the only mod manager. Option rows from `mod.options:define`
  reach it through `mod_option_schemas_<game>.json`.
