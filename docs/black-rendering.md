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
  renders form, gender and shiny multicell Pokémon sprites (`a/0/0/4`
  with `a/0/1/6` form tables covering 60 distinct form blocks
  `650..709`), front trainer portraits `0..94` (`a/0/7/2`, including
  paired trainers) and back trainers `0..5` (`a/0/7/3`), verified
  animated battle backgrounds and stages (`a/0/1/1`), time-of-day
  lighting (`a/0/6/1`) and particle effects (`a/0/0/6`) across single,
  double, triple and rotation formats with active 3D slot framing,
  shift/rotation animation, reaction effects, Shift command and ally
  target selection.
* **Screen layout**: press **F6** to switch between stacked dual screens
  and single-screen play. Display and touch preferences are shared with
  HeartGold while keeping Black's screen mode independent (`game5.dualScreen`).

## Known display limitations

* Species whose alternate forms swap external palettes rather than
  dedicated sprite blocks (such as Arceus) render with their base
  sprite.
* Special trainer classes `95..102` (beyond the 95 front portraits in
  `a/0/7/2`) are safely omitted rather than substituted.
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
