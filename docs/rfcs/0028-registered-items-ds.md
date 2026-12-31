# RFC 0028: items a mod adds in HeartGold and SoulSilver

## Status

Proposed. Builds on RFC 0023 and RFC 0027.

## Motivation

`mod.content.items:register` adds an item on Gen 1 to 3. In HeartGold and SoulSilver it refuses
every new ID, so an added species can't evolve with an item of its own.

## The decision it extends

D4, content registries, and `base` with `index` from RFC 0023. It adds no registry, event or hook.

## Exact API delta

`items:register(id, record)` in HeartGold and SoulSilver, with `base` (an item of the cartridge,
but no machine or Mail) and `index` (537 to 9999) beside `name`, `description`, `price`, `tossable`
and `effect`. The pocket, the picture and what the item does come from `base`. An index that is
taken or out of range, or a base that isn't there, is an error and leaves nothing behind.

On CONTINUE without the mod its items wait in `orphaned.items`, including those that Pokémon hold,
and return to the Bag with the mod. That is what the other games do with the Bag.

`src/core/game4/ItemList.lua` now has the place of an item in `item_data`, which was written out in
six files.

## Migration

Nothing.

## Backward compatibility

`register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
manifest and `pokemon.before_give` are untouched. Without an added item every lookup returns the
number it was given.

## Verification

`tests/gen4/mod_items_test.lua`: all item records without a mod; through the public API, register,
read, evolve, use, throw, hold, save, CONTINUE with and without the mod, and refused records.
