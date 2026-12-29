# What Gen 4 and Gen 5 add

HeartGold and Black reuse the hook, event, registry and world method names of
Gen 1 to 3. This page lists the data a mod sees there for the first time. For
what each game serves, read the [capability matrix](mod-api-ds.md#capability-matrix).

## Manifest

| Token | Covers |
| --- | --- |
| `heartgold`, `gen4` | HeartGold |
| `black`, `gen5` | Black |

Both need `"api": 3`. `all` covers Gen 1 to 3 only, so list the DS games by name.
`mod.generation` is `4` or `5`.

## Fields and values

| Where | HeartGold | Black |
| --- | --- | --- |
| `mod.world:current()` | `elevation`, 16 to a tile | `zone`, `partyCount`, `badges`, `money`, `slot`, `player` |
| `current().block.kind` | `tile`, 16 px | `tile`, 16 px |
| Map IDs | names from `src/mods/gen4/MapNames.lua` | `ZONE_<number>` |
| `battle.started` | nothing new | `format`: `single`, `double`, `triple`, `rotation` or `multi` |
| `battle.turn_started` | nothing new | `weather`, a number, `0` for none |
| `battle.ended` | nothing new | `turn` |
| `mod.battle:snapshot()` | `stages` on each battler | `format` |
| Battler IDs | 0 to 3 | 0 to 5 in triple and rotation battles |
| `map.entered` | nothing new | `map = {id, zone}`, `via = "zone"` |

A `multi` battle raises events, but its snapshot returns
`nil, "battle snapshot unavailable"`.

## Same name, different behavior

- `battle.ended` reports `catch` on both games. Gen 1 reports `caught`.
- `save.loaded` follows `map.entered` on HeartGold and comes before the map
  events on Black.
- Black battle events carry no live `battle`. Use a snapshot. `battle.started`
  has no `species` or `level`, `battle.turn_started` has no actions and fires
  when the command menu opens, and `world.stepped` has no `tile`.
- HeartGold's native flags are numbers from 1 to 2911. `flag.changed` fires for
  `mod:` flags only.
- `mod.game.save` is a method on HeartGold. Use `mod.save`.
- Engine modules of another generation are refused by `require`.
- The launcher is the only mod manager. Option rows from `mod.options:define`
  reach it through `mod_option_schemas_heartgold.json` and
  `mod_option_schemas_black.json`.

The [project wiki](https://github.com/bryanthaboi/gen1recomp/wiki/Reference-Gen-4-And-5)
has examples and the player features of each game.
