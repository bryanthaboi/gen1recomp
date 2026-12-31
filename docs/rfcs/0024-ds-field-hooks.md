# RFC 0024: field hooks that DS games skip

## Status

Proposed.

## Motivation

Five things a mod can do on earlier games don't reach it in a DS game:

| | Before | DS games today |
| --- | --- | --- |
| Starter | Gen 1 to 3 and Black raise `pokemon.before_give` | HeartGold and SoulSilver don't |
| Sweet Scent | Gold and Black ask `encounter.roll` and `encounter.species` | HeartGold and SoulSilver don't |
| Talking to a `spawnNpc` person | `world.talk` on Gen 1 to 3 | HeartGold and SoulSilver never ask |
| Where a wild Pokemon comes from | `ctx.kind` on Gold | Nothing tells dark or rustling grass from plain grass |
| A changed starter | The game saves | Black refuses to save until the tutorial is over |

## The decision it extends

The DS adapters in `src/mods/DSHooks.lua` and `src/mods/DSWorld.lua`. There is
no D-number to amend.

## Exact API delta

- `pokemon.before_give` is raised for the starter. `species`, `level` and
  `nickname` can change. The ball that was picked still decides the story.
- `encounter.roll` and `encounter.species` are asked for Sweet Scent and Honey.
- Their `ctx` gains `kind`: `wild`, `contest`, `safari`, `sweet_scent` or
  `fishing`. Black's also gains `table`, with the names `content.encounters`
  uses, such as `darkGrass`.
- `world.talk` is asked for a runtime NPC while a mod wraps it.
- Black's save check asks for the original starter in the oldest saves only.

## Backward compatibility

Additions only. With no mod on a hook the game takes the same path as before.
Gen 1 to 3 are untouched, and `mods/example_mew_starter` loads unchanged.

## Migration

Nothing.

## Tests

`tests/gen4/mod_field_hooks_test.lua` and
`tests/gen5/test_black_mod_field_hooks.lua`, through the public mod API. The
first also runs with no mod.
