# RFC 0025: mods in the save editor on DS saves

## Status

Proposed.

## Motivation

On Gen 1 to 3 the save editor loads the player's mods, so it shows and edits what they add.
On HeartGold, SoulSilver, Black and White saves it opens the plain cartridge: a mod's species
can't be chosen, changed names and stats are wrong, and a save with a mod's Pokémon is refused.

## The decision it extends

"The same mod set the game loads" in `tools/save-editor/App.lua`, for DS saves too, through
`DSHost` and API 3.

## Exact API delta

None for mods. Inside the engine:

- `DSHost.start` takes a game with `editor = true` and then leaves out screens, pipelines and fonts.
- `DS.startMods(version)` and `DS.stopMods()` open and close the cartridge with its mods.

## Migration

Nothing. In the editor `mod.game` has no world or player, as on a title screen.

## Backward compatibility

`register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
manifest and `pokemon.before_give` are untouched. Without a mod the editor opens the plain cartridge as before.

## Verification

`tests/gen4/mod_save_editor_test.lua` and `tests/gen5/test_black_mod_save_editor.lua`: without a mod,
with one through the public API, and with it off again.
