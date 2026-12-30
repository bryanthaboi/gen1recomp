# RFC 0023: species a mod adds in HeartGold and SoulSilver, and the fields API 3 left out

## Status

Proposed.

## Motivation

A Pokédex expansion can add species on Gen 1 to 3. Two things keep it from doing
the same through API 3 everywhere:

- In HeartGold and SoulSilver `mod.content.pokemon:register` refuses every new ID.
  A mod can only imitate a species, and has to hide its Pokémon from the save,
  which allows species 1 to 493.
- On Gen 2 and 3 the portable records refuse fields that the game reads and that
  an `api` 2 mod can write, such as a species' `abilities` or an item's `holdEffect`.
  The schemas of `move_effects`, `rulesets`, `item_effects`, `balls` and Gen 2 `sprites` also
  lack fields the engine reads, so a correct record is reported as a typo.

## The decision it extends

D4, content registries with `register`, `override`, `patch` and `remove`, and the
portable records of API 3 (`docs/modding.md`, "Portable API 3";
`docs/mod-api-ds.md`, "Species, moves and items"). It adds no registry, event or hook.

## Exact API delta

### `pokemon:register` in HeartGold and SoulSilver

```lua
mod.content.pokemon:register("SPROUT", {
  base = "CHIKORITA", index = 901, dex = 701, name = "Sprout",
  types = { "GRASS" }, baseStats = { ... }, catchRate = 45, baseExp = 62,
  growthRate = "MEDIUM_SLOW", level1Moves = { "TACKLE" }, learnset = { ... },
})
```

- `base` is a species of the cartridge. Whatever the record leaves out, and its
  picture, cry, icon and follower, come from it.
- `index` is the species' number in saves, 552 to 9999. The mod picks it and never
  changes it. Numbers to 551 are icons of forms.
- `dex` is the number the Pokédex shows. It defaults to `index`. Species with the same
  `dex`, such as a regional form and its base, share a page and count once.
- `abilities`, `friendship` and `eggGroups` can be written, as numbers, on every species there.
- An index that is taken or out of range, or a base that isn't there, is an error, and
  leaves nothing behind.

### Saves

An added species is an ordinary record in the party, the Boxes and the Day Care.
On CONTINUE without its mod it goes to `save.orphaned.mons`, as in the other games, and
from there to the Boxes once the mod is back.

### Fields

| Registry | Added |
| --- | --- |
| `pokemon`, API 3 | Gen 2: `eggGroups`, `cry`. Gen 3: `abilities`, `friendship`, `eggGroups` |
| `moves`, API 3 | Gen 3: `target`, `flags` |
| `items`, API 3 | Gen 2: `heldEffect`, `heldParameter`, `fieldMenu`, `battleMenu`, `canSelect`, `teaches`, `tmLabel`, `tmNumber`. Gen 3: `fieldUse`, `holdEffect`, `holdEffectParam`, `importance`, `registrability`, `battleUsage`, `secondaryId` |
| `move_effects` | `gate`, `chooseDamage`, `hitCount`, `afterDamage`, `onMiss`, `neverMiss`, `charge` |
| `rulesets` | `hidden`, `randMin`, `randMax` and the switches of the vanilla sets |
| `item_effects`, `balls` | Gen 2: `action`; `specialty` |
| `sprites` | Gen 2: `frameWidth`, `frameHeight`, `anchorX`, `anchorY` |

`mod:supports("content", registry, operation, field)` answers for the API 3 fields per game.

## Migration

Nothing. `native` still has the same values and is still read-only.

## Backward compatibility

- `register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
  manifest and `pokemon.before_give` are untouched. Nothing is removed or renamed.
- The new schema fields are optional.
- Without an added species, each lookup returns the number it was given, and
  every save is checked against 1 to 493 as before.

## Verification

- `tests/gen4/mod_species_test.lua`: without a mod the cartridge reads the same and 493
  species are listed; through the public API, register, read, battle, evolve, save, CONTINUE
  with and without the mod, and refused records.
- `tests/modkit/cases/unified_content.lua`: the API 3 fields on all eleven games.

## Not in this change

Moves, items, forms and species with files of their own in the DS games, and any of it in Black and White.
