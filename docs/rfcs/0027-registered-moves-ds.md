# RFC 0027: moves a mod adds in HeartGold and SoulSilver

## Status

Proposed. Builds on RFC 0023.

## Motivation

`mod.content.moves:register` adds a move on Gen 1 to 3. In HeartGold and SoulSilver it refuses
every new ID, so an added species can only learn the 467 moves of the cartridge.

## The decision it extends

D4, content registries, and `base` with `index` from RFC 0023. It adds no registry, event or hook.

## Exact API delta

`moves:register(id, record)` in HeartGold and SoulSilver, with `base` (a move of the cartridge) and
`index` (468 to 9999) beside `name`, `type`, `power`, `accuracy` and `pp`. The animation and every
field left out come from `base`. An index that is taken or out of range, or a base that isn't there,
is an error and leaves nothing behind.

Level-up lists have 9 bits for a move. A larger number follows an entry for move 0, which no
cartridge list has. `src/core/game4/MoveList.lua` is now the only reader of those lists.

On CONTINUE without the mod a Pokémon loses the move, and has Tackle if it has none left. That is
what the other games do.

## Migration

Nothing.

## Backward compatibility

`register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
manifest and `pokemon.before_give` are untouched. Without an added move every lookup returns the
number it was given and every level-up list reads as before.

## Verification

`tests/gen4/mod_moves_test.lua`: all 493 level-up lists without a mod; through the public API,
register, read, learn, inherit, relearn, save, CONTINUE with and without the mod, and refused records.
