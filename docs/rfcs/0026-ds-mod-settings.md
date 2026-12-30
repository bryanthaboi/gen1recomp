# RFC 0026: mod settings in the DS games

## Status

Proposed.

## Motivation

On Gen 1 to 3 OPTIONS has a MODS row, where the player changes a mod's settings while playing.
HeartGold, SoulSilver, Black and White leave that row out, so each change needs the launcher and a restart.

## The decision it extends

`mod.options` and its schema, and the mod manager's rows (`src/mods/ManagerState.lua`), shown on
the OPTIONS screen the DS games already have.

## Exact API delta

- `mod.options_changed` with `{mod, key, value}` fires on the DS games too, and `mod:supports` says so.
- OPTIONS has a MODS row while a running mod has settings. `ui.options.rows` sees it as `mods`,
  the ID it has on the other games.

Mods are still turned on and off in the launcher, and `text` settings are typed there.

## Migration

Nothing. A mod that reads a setting once at startup sees a change on the next start, as before.

## Backward compatibility

`register`, `override`, `patch` and `get`, `events:on`, `hooks:wrap`, `mod.log`, `mod:read`, the v1
manifest and `pokemon.before_give` are untouched. Without a mod that has settings OPTIONS is the same.

## Verification

`tests/gen4/mod_settings_test.lua` and `tests/gen5/test_black_mod_settings.lua`: no row without a
mod, and every kind of setting through the public API.
