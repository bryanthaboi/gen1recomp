Nds, Narc, Lz, Graphics, Cells, Animation and Composer adapt AnimaEngine v1.0.0
container, decoding and rasterization algorithms, copyright (c) 2026 AnimaEngine
contributors, under MIT. Preserve the complete notice in ANIMAENGINE_LICENSE.

Reference: https://github.com/KillDaWill/AnimaEngine/tree/v1.0.0 (70547df).
Sources: nanr.c, nmcr.c, nmar.c, sprite_composer.c, ncgr.c, nclr.c, ncer.c, nanr.h.

The Lua port adds strict resource bounds, sparse indexed buffers, loop-prefix
timing and explicit capped cycles. Coordinates use symmetric nearest-neighbor
rounding. Source indices remain zero-based; Lua arrays are one-based. No ROM
data, extracted assets or native decoder binaries are included.

## Extending the Black cartridge cache

The Lua inventory starts with the paths from revision `27352331`. It also
includes the map matrices, zone headers and actor model table read by
`game5/field/Maps.lua` and the trainer quote tables read by
`game5/battle/Data.lua`, plus the evolution and item records for the party
and inventory screens. `Cart.menuTables` is the derived NARC built by
`MenuTables.extract` with icon palettes, machine moves and item art indices.
All files come from the player's verified IRBO dump.

For a new NARC, confirm its path and member indices against that dump. Add
the path once to `Cart.paths` beside its consumers' other archives and give
it a descriptive comment. Use `cart:member(path, index)` with a zero-based
index in the consumer. Add a check of the actual member layout to the
consumer's tests. The extractor and cache contract both use the same list.
An additional file type needs its own naming and validation rules before
it can join this list.

The v4 marker identifies the archive cache. Missing files, including those
absent from an older v4 import, require re-import. If a file's encoding or
meaning changes in place, bump only the Black format in `CacheContract.lua`.
Keep generated data under `black/data/generated/nds/` and leave saves alone.

`Cart.optional` lists archives that every fresh import must extract but an
older cache can lack at startup. The Battle Subway needs `a/2/1/4` and
`a/2/1/5`. Curved maps need `a/0/7/9` (IRBO archive 0x4f). Its path members
0–16 pair with collision members 17–33. The importer and first archive
lookup verify the section boundaries and matching line lengths. Consumers
must stop before entering an affected area when its data is unavailable
and ask the player to re-import Black. Re-importing updates the cache
without changing save slots or settings.

Musical Dress Up reads its prop records from member 101 of `a/0/4/5`.
The front sprite's joint markers come from member `species * 20 + 8` of
`a/0/5/2` for base species. Both archives follow the same optional-at-boot
rule. Check the selected performer’s joint record before starting Dress Up.

The fifth Gym uses `a/1/3/8` for three models, four material animations and
one joint animation. Check availability before entering the lift rooms.
Street crowds use `a/1/8/6` for five tables, the zone list and the model
records. Both archives are included on every fresh import. An older cache
can still launch without them. On a missing or damaged archive, prompt
the player to re-import Black from the same supported cartridge.

The seventh Gym uses `a/1/5/3` for switch and ramp resources. Its nine
members are three models, four joint animations and two material animations,
in that order. Zone 114 also uses the existing rail pair 2 and 19 in
`a/0/7/9`. Check the resources before using the switches on an older cache.

The sixth Gym's cannon archive `a/1/2/1` contains a model and four pairs
of animations in members 0–8, followed by trajectories 9–22. The fourth
Gym's coaster archive `a/1/0/7` contains car, switch and track resources
in members 0–30 and trajectories in 31–38. Fresh imports and first access
check each Nitro signature and declared size, plus the byte length of
each raw trajectory. Older caches can launch without either archive.

The eighth Gym reads its dragon puzzle from `a/1/6/2`. Members 0–3 and
16 are models, 4–15 are joint animations, 17 is a texture pattern and
18 is a texture animation. Check availability before starting the puzzle.
Older caches can still launch and players can re-import Black once to
add the archive without changing their saves.

The first credits use `a/2/2/0`. IRBO overlay 181 reads the timeline from
member 1, the animated model from 6–8 and the text palette from 12.
The derived `credits_tables` archive stores only seven camera poses from
offset 0x1744 and two text colors from 0x15a0 in that overlay. Messages
come from bank 177 of `a/0/0/2`. The interlude uses scene 7 in `a/1/6/0`
and the final screen uses members 2, 3 and 5 of `a/2/2/0`. Older caches
can launch. Check all three parts before playback and ask the player to
re-import Black if these resources are missing or damaged.

Run `luajit tests/gen5/test_black_cache.lua` for the synthetic cache checks.
Set `BLACK_ROM` to a verified player dump to also run the extraction worker
entry point with in-memory channels and compare every output to its source.
Both modes write only to an in-memory filesystem.
