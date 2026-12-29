# Modding overview

Manage mods per game in the launcher's **Mods** tab. Gen 1–3 also have an
in-game manager (F10).

HeartGold, SoulSilver, Black and White use API 3. See the [DS capability
matrix](mod-api-ds.md) for supported features, the [DS Step Journal](../mods/examples/example_ds_journal/)
for a working example and the [combined build guide](johto-unova.md) for
Apple silicon and Android ARM64.

The full modding
book (getting started, a thirteen-step tutorial ladder (00 to 12), a cookbook, and the
generated reference) lives on the
[project wiki](https://github.com/bryanthaboi/gen1recomp/wiki).

- Shipped example mods, one per kind of author: [mods/](../mods/)
- In-repo SDK docs: [modding.md](modding.md), [CONTRIBUTING-mods.md](../CONTRIBUTING-mods.md)
- Map editing: maps can be edited in our own build of
  [Tiled](https://www.mapeditor.org),
  [bryanthaboi/tiled_gen1recomp](https://github.com/bryanthaboi/tiled_gen1recomp/releases),
  and exported back out as a mod; see [tiled-map-editing.md](tiled-map-editing.md).
- Other tools: [Save editor](https://github.com/bryanthaboi/gen1recomp/wiki/Guide-Save-Editor)
  edits party, boxes, items, events, and Pokedex flags outside the game.
