# RFC 0022: Manifest-aware mod enable defaults

## Status

Proposed.

## Motivation

A mod can already declare the games it supports with the manifest `games`
key, but a newly installed mod's launcher checkboxes defaulted to enabled for
every game. A Gen 2-only mod therefore appeared enabled on Red, Blue, Yellow,
and the Gen 3 games even though the target gate would never run it there, and
players had to clean up ten irrelevant checkboxes by hand.

## The decision it extends

This amends the `games` targeting contract documented in
`CONTRIBUTING-mods.md` §4 and enforced by `Loader:_gateGeneration` through
`ModTargets.supports`. It does not change what a mod may declare or where it
may run; it changes only how the launcher interprets *no saved enablement
answer*.

## Exact behavior delta

`ModTargets.defaultEnabled(manifestOrMod, version, forced)` is the single
resolver for an unanswered mod enablement checkbox:

- experimental mods default off;
- with a real `version`, the default is whether the mod will run there:
  targeted by its manifest, or forced onto that game by the player's
  TRY HERE ANYWAY override;
- with no version, the historical gameless default remains enabled for a
  non-experimental mod.

An explicit boolean from `options.mods` or `options.modsByVersion` still wins
in both directions. The loader's enablement and target-gate behavior is
unchanged: an unanswered mod is still enabled in the loader and then skipped
where its manifest does not target the booted game, so the new checkbox is
honest about the run the player will get.

The visible consequence is deliberate: legacy Gen 1-only mods now default off
on Gen 2 and Gen 3 checkboxes. They never ran there; the display now says so.
Turning such a checkbox on remains a valid saved preference, and TRY HERE
ANYWAY remains the separate target-gate override.

## Migration

Nothing — existing saved enablement is unchanged. The one-time per-game
migration materialized old answers, and every user toggle is already boolean.
Only never-configured mods read the new default.

## Backward compatibility

The manifest v1/v2 surface is unchanged: `games`, `gen2compat`, experimental
mods, dependency resolution, and the player's target override keep their
existing meanings. Saved enablement is not rewritten. A player can still
enable any mod on any game checkbox; doing so does not bypass the target gate,
exactly as before.

## Verification

- `tests/engine/launcher_mods_tests.lua` covers Gen 2-only defaults, legacy
  Gen 1 defaults across every game, explicit per-game answers in both
  directions, experimental mods, non-targeted user enablement, and the
  TRY HERE ANYWAY interaction.
- `tests/engine/mod_targets_tests.lua` covers the shared resolver directly.
