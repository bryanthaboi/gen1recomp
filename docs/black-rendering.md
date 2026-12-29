# Black display and rendering checks

Black renders its opening, 3D field scenes, menus and battles directly
in LÖVE 11.5 using geometry, textures, multicell sprites, particle banks
and time-of-day lighting decoded from your verified English IRBO
cartridge.

## Rendering architecture

* **Field scenes** (`src/core/game5/Field.lua`, `src/core/game5/field/Scene.lua`):
  reads zone headers, map matrices, tile blocks, area texture banks and
  building props (`a/0/0/8`, `a/0/0/9`, `a/0/1/2`, `a/0/1/4`, `a/2/2/9`,
  `a/2/3/0`) with seasonal texture selection and shared upright/full
  billboard model support.
* **Battle scenes** (`src/core/game5/battle/{Art,View,Camera,Motion,Effects,Lighting,Controls}.lua`):
  renders multicell Pokémon sprites (`a/0/0/4`), trainer portraits
  (`a/0/7/2`, `a/0/7/3`), animated battle backgrounds and stages
  (`a/0/1/1`), time-of-day lighting (`a/0/6/1`) and particle effects
  (`a/0/0/6`).
* **Screen layout**: press **F6** to switch between stacked dual screens
  and single-screen play. Display and touch preferences are shared with
  HeartGold while keeping Black's screen mode independent (`game5.dualScreen`).

## Known display limitations

* Alternate species forms currently render with their base sprite, some
  special trainer classes have no portrait in `a/0/7/2`, and battle
  backgrounds and multi-combatant camera framing remain limited.
* Automated display checks run under headless software OpenGL in a muted
  Linux guest; GPU driver, HiDPI scaling and physical mobile screen
  checks require testing on target devices.

## Focused rendering checks

Run targeted rendering checks inside a [muted OrbStack guest](heartgold-orbstack.md)
with read-only `BLACK_ROM` set on the host:

```sh
export BLACK_ROM="/absolute/path/to/Black.nds"
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-opening -- \
  love /project/tests/gen5/black_opening
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-field -- \
  love /project/tests/gen5/black_field
HG_ORB_GAME=black bash scripts/heartgold-orb/orb.sh run bw-battle -- \
  love /project/tests/gen5/black_battle
```

See [Black playtest notes](black-testing.md) for unit fixtures and full
session checks.
