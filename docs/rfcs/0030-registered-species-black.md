# RFC 0030: species a mod adds in Black and White

## Status

Proposed. Extends RFC 0023 to Black and White.

## Motivation

`mod.content.pokemon:register` adds a species on Gen 1 to 3, and with RFC 0023 in HeartGold and
SoulSilver. Black and White still refuse every new ID, and their saves allow only species 1 to 649.

## The decision it extends

D4, content registries. It adds no registry, event or hook.

## Exact API delta

`pokemon:register(id, record)` in Black and White takes the record of RFC 0023:

- `base` is a species of the cartridge that lends whatever the record leaves out, and its picture,
  cry and icon.
- `index` is the number in saves, 712 to 2047. The numbers from 650 are forms and the Egg, and
  the encounter tables have 11 bits for a species.
- `dex` is the National number. Species with the same one share a page and count once. The Unova
  Pokédex lists none of them.
- `abilities` (up to 3), `friendship` and `eggGroups` can be read and written on every species.
- `dexEntry` takes `kind` and `text` too, on every species. A changed `height` or `weight` now
  shows on the Pokédex page, which kept the old words.
- An index that is taken or out of range, or a base that isn't there, is an error, and leaves
  nothing behind.

An added species is an ordinary record in the party, the Boxes, the Battle Box and the Day Care. On
CONTINUE without its mod it goes to `save.orphaned.mons`, and from there to the Boxes once the mod is back.

In all four games an Egg of an added species has the first stage of its evolutions. HeartGold gave the
parent's own species.

## Migration

Nothing.

## Backward compatibility

- `register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
  manifest and `pokemon.before_give` are untouched. Nothing is removed or renamed.
- Without an added species, each lookup returns the number it was given.

## Verification

`tests/gen5/test_black_mod_species.lua`: without a mod the archives read the same; through the public
API, register, read, evolve, breed, battle, Pokédex, save, CONTINUE with and without the mod, and
refused records.

## Not in this change

Moves, items and types of a mod's own in Black and White, and species with files of their own.
