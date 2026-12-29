# What Gen 4 and Gen 5 add

HeartGold and Black reuse the hook, event and registry names of Gen 1 to 3. This
page lists the calls and data a mod sees there for the first time. For
what each game serves, read the [capability matrix](mod-api-ds.md#capability-matrix).

## Manifest

| Token | Covers |
| --- | --- |
| `heartgold`, `gen4` | HeartGold |
| `black`, `gen5` | Black |

Both need `"api": 3`. `all` covers Gen 1 to 3 only, so list the DS games by name.
`mod.generation` is `4` or `5`.

## World calls

`mod.world` has six calls that only these games have: `describe`, `bag`,
`useItem`, `picture`, `townMap` and `isBusy`. They are described under
[World and party](mod-api-ds.md#world-and-party).

## Fields and values

| Where | HeartGold | Black |
| --- | --- | --- |
| `mod.world:current()` | `elevation`, 16 to a tile | `zone`, `partyCount`, `badges`, `money`, `slot`, `player` |
| `current().block.kind` | `tile`, 16 px | `tile`, 16 px |
| Map IDs | names from `src/mods/gen4/MapNames.lua` | `ZONE_<number>` |
| `battle.started` | nothing new | `format`: `single`, `double`, `triple`, `rotation` or `multi` |
| `battle.turn_started` | nothing new | `weather`: `rain`, `sun`, `sand`, `hail` or absent |
| `battle.ended` | nothing new | `turn` |
| `mod.battle:snapshot()` | `stages` on each battler | `stages` and `format` |
| `mod.world:party()` | `gender`, `nature`, `ability`, `form`, `friendship`, `ivs`, `evs`, `experience` | Same |
| `mapOverview().markers` | `kind = "trainer"` | Same |
| `flag.changed` | `id` for the cartridge's flags | Same |
| Battler IDs | 0 to 3 | 0 to 5 in triple and rotation battles |
| `map.entered` | nothing new | `map = {id, zone}`, `via = "zone"` |

A `multi` battle raises events, but its snapshot returns
`nil, "battle snapshot unavailable"`.

## Same name, different behavior

- `battle.ended` reports `catch` on both games. Gen 1 reports `caught`.
- `save.loaded` follows `map.entered` on HeartGold and comes before the map
  events on Black.
- `world.stepped` has no `tile` on Black.
- The catching tutorial raises no battle events, and `submit` refuses it.
- The cartridge's flags are numbers: 1 to 2911 on HeartGold, 0 to 4095 on Black.
- `mod.game.save` is a method on HeartGold. Use `mod.save`.
- Engine modules of another generation are refused by `require`.
- The launcher is the only mod manager. Option rows from `mod.options:define`
  reach it through `mod_option_schemas_heartgold.json` and
  `mod_option_schemas_black.json`.
