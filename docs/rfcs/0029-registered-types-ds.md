# RFC 0029: types a mod adds in HeartGold and SoulSilver

## Status

Proposed. Builds on RFC 0023.

## Motivation

`mod.content.type_chart:register` adds a type on Gen 1 to 3. In HeartGold and SoulSilver the
registry only changes the matchups of the 17 types of the cartridge, so Fairy can't exist.

## The decision it extends

D4, content registries. It adds no registry, event or hook.

## Exact API delta

`type_chart:register(id, record)` in HeartGold and SoulSilver takes a bare type ID, with
optional `name` and `index` (18 to 31) as on Gen 3 and, new here, `icon`. `category` is allowed as in the other games
and does nothing, because moves have their own. `ATTACKER>DEFENDER` rows, `pokemon.types` and
`moves.type` then take the type.

A trainer's AI now uses the matchups that mods change. It had the cartridge's before, also for
matchups that mods could already change.

## Migration

Nothing.

## Backward compatibility

`register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
manifest and `pokemon.before_give` are untouched. Without a mod every matchup and icon is as before.
Black has no change.

## Verification

`tests/gen4/mod_types_test.lua`: all matchups without a mod, for battles and for the AI; through the
public API, a type, its matchups, Pokémon and moves that have it, damage, AI, and refused records.
