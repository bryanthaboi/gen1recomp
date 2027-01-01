Nds, Narc, Lz, Graphics, Cells, Animation and Composer adapt AnimaEngine v1.0.0
container, decoding and rasterization algorithms, copyright (c) 2026 AnimaEngine
contributors, under MIT. Preserve the complete notice in ANIMAENGINE_LICENSE.

Reference: https://github.com/KillDaWill/AnimaEngine/tree/v1.0.0 (70547df).
Sources: nanr.c, nmcr.c, nmar.c, sprite_composer.c, ncgr.c, nclr.c, ncer.c, nanr.h.

The Lua port adds strict resource bounds, sparse indexed buffers, loop-prefix
timing and explicit capped cycles. Coordinates use symmetric nearest-neighbor
rounding. Source indices remain zero-based; Lua arrays are one-based. No ROM
data, extracted assets or native decoder binaries are included.

## Extending the Black and White cartridge caches

The Lua inventory starts with the paths from revision `27352331`. It also
includes the map matrices, zone headers and actor model table read by
`game5/field/Maps.lua` and the trainer quote tables read by
`game5/battle/Data.lua`, plus the evolution and item records for the party
and inventory screens. `Cart.menuTables` is the derived NARC built by
`MenuTables.extract` with icon palettes, machine moves and item art indices.
All files come from the player's verified IRBO (Black) or IRAO (White) dump.
`BwOffsets.lua` lists the table locations for each cartridge. The menu,
phrase, shop, terrain and credits readers select them by game code and
check the program or overlay base before copying any records.

For a new NARC, confirm its path and member indices against that dump. Add
the path once to `Cart.paths` beside its consumers' other archives and give
it a descriptive comment. Use `cart:member(path, index)` with a zero-based
index in the consumer. Add a check of the actual member layout to the
consumer's tests. The extractor and cache contract both use the same list.
An additional file type needs its own naming and validation rules before
it can join this list.

Black uses the v4 marker and `black/data/generated/nds/`. White uses the
v1 marker and `white/data/generated/nds/`. The shared file names resolve
under the cartridge's own prefix, even if the launcher changes the active
game. If a file's encoding or meaning changes in place, bump the format
for each affected game in `CacheContract.lua`. Leave saves alone.

`Cart.importPaths` combines `Cart.paths` and `Cart.optional` for fresh
imports. White requires both lists for startup. Only older Black caches
can lack the activity archives listed in `Cart.optional`.
The Battle Subway needs `a/2/1/4` and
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

The four built-in Musical shows use `a/1/1/1` through `a/1/1/4` in order.
Member 0 contains the style weights, zero-based show ID and six candidate
outfits. Member 2 supplies the synchronized event streams for Appeals.
Fresh imports and first archive access check the show ID, record lengths
and Adler-32 checksums of those two members against the verified IRBO data.
Older caches can still launch. If the selected show is missing or damaged,
stop before starting it and ask the player to re-import Black.

The moving stage reads `a/0/4/7`. Byte 0 of a show's member 0 picks its
set from members 30-34, with texture, pattern and joint animations at
36, 41 and 46. Solo commands start at member 55 and group commands at member 75.
Members 9, 10 and 15 draw the curtain and spotlights. Performers use the
marked sprites of `a/0/5/2` and the Prop textures of `a/0/4/5`.

The first Gym uses `a/1/2/2` for three floor switches (members 0–8) and
three curtains (9–14). White checks every other archive at boot, but not
this one, so an older import still launches and draws a plain curtain.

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

The derived `terrain_tables` archive stores the collision normals from
offset 0x53aa0 and the plane distances from 0x54258 in IRBO overlay 21.
Tiles in `a/0/0/8` name entries in both. Older caches can launch and draw
raised ground at sea level until the player re-imports Black.

`a/0/1/0` lists the map blocks and matrices that depend on the edition or
the season. Each 16-byte row holds a matrix, a scope, a selector and up
to five numbers. The selector is the
season, the edition, both, or one of ten story switches. Every row is
applied in order, so the maps need no list of their own.

Black City and White Forest come from `a/1/5/4` and `a/1/5/6`. The first holds a 48-byte
record for each of 30 residents, the layouts of both editions, the
buildings each door needs and the places where residents stand. White uses
member 35 for placement and member 36 for encounter rates by resident count.
The second archive holds 46 buildings with their collision tiles and models. The derived
`shop_tables` archive stores the item lists from offset 0x562a8, their
badge table from 0x5156c and the Battle Points lists from 0x56264 in IRBO
overlay 21. Older caches can launch with an empty city and ordinary goods
at every Poké Mart counter until the player re-imports Black.

The derived `outbreak_tables` archive stores the 17 daily outbreaks from
overlay 21 at offset 0x50ee8 in Black (IRBO) or 0x50ee0 in White (IRAO).
Older caches can launch without outbreaks until the player re-imports the game.

The derived `forest_tables` archive stores where visitors stand in the Entree
Forest, from overlay 18 at offsets 0x8858, 0x87d8 and 0x8830 in both games.
`a/1/4/2` holds the catching game that Poké Transfer sends to the second console.
`a/2/1/1` gives each species its field figure and `a/2/2/7` the level at which it
visits. Older caches can launch without Game Sync until the player re-imports the
game.

Word entry uses the art in `a/0/4/3`. The derived `phrase_tables` archive
stores the word lists of the 12 groups and 27 letters from overlay 110
(0x88e4 and 0x86e8), the quiz answers from overlay 21 and the
words that count as the same from the program. Older caches
still launch and ask for a re-import when a word is needed.

The first credits use `a/2/2/0`. Overlay 181 reads the timeline from
member 1, the animated model from 6–8 (Black) or 9–11 (White) and the text
palette from 12. The derived `credits_tables` archive stores seven camera
poses and two text colors from that overlay. Messages come from bank 177
of `a/0/0/2`. The interlude uses scene 7 (Black) or 8 (White) in `a/1/6/0`
and the final screen uses members 2, 3 and 5 of `a/2/2/0`. Older caches
can launch. Check all three parts before playback and ask the player to
re-import Black if these resources are missing or damaged.

Big Stadium and Small Court use member 0 of `a/2/0/9`. Its 107 eight-byte
records contain the slot, tier, model and trainer IDs. Older caches still
launch. Check this table when entering the activity and request a re-import
of Black if it is missing or damaged.

Royal Unova uses `a/0/8/5` for the deck map. Overlay 203 loads members
9, 18 and 3 for the background and 10, 13, 4 and 20 for its marker.
Check the map and both scenes in `a/1/6/0` before charging the fare.
An older cache can still launch. Re-import Black to restore missing data.

Script 556 uses `a/2/1/9` for two castle effects. In entry 3 at `+0x5df`,
command `0x23f` plays the stone awakening using members 0–5.
Member 0 holds the model, 1 animates the joints, 2 controls material
colors and opacity, and 3 scrolls the texture coordinates. Black uses
the texture pattern in member 4 and White uses member 5. The Poké Ball toss and release burst
(`0x255`–`0x258`) use members 6–9 for the model, joint animation,
material colors and opacity, and texture pattern. Older caches can still
launch. Check both effects before playback and ask the player to re-import
Black if the data is missing or damaged.

The League statue uses `a/1/5/7`. Members 0–7 are models, 8–22 animate
textures and 23 animates material colors. Members 24 and 25 contain 61
and 181 motion samples respectively. The importer checks both table headers
and lengths. Older caches still launch and can add the statue by re-importing
Black without changing saves.

In-game trades use the 13 records of 108 bytes in `a/1/6/5`. Older caches
still launch. A trade asks the player to re-import Black before it takes
a Pokémon.

Day Care eggs use `a/0/2/0`, the species that hatches for each parent, and
`a/1/2/3`, the egg moves of each species. Both have one member for every
personal data row. Older caches still launch and need a re-import before an
egg can be found.

The gate bulletin boards use four archives. `a/1/7/4` has 24 board records
of 31 words, `a/1/6/6` has nine news records, `a/1/3/0` has the prop, its
textures and its picture clips, and `a/0/9/7` has the weather of each day.
Overlay 48 reads the first three. Older caches still launch
without the boards.

`a/2/0/6` is the subway map on the platform walls. Overlay 224 reads it.
Older caches still launch without it.

`a/0/8/6` holds the 61 places of the Town Map, 27 half words each. Overlay 72
reads it with the pictures in `a/0/8/5`. `a/1/2/8` is the list that the Y
button opens. Overlay 21 reads it. Older caches still launch without them.

`a/1/9/5` is the Dowsing Machine on the lower screen. Overlay 33 reads it.
`a/1/4/9` lists the dark caves and `a/0/7/4` is the shape of the light in
them. Overlay 21 reads both. Older caches still launch without them.

`a/1/5/5` is Mail: the paper of 12 kinds, the frames of the letter being
written and the Mailbox. Overlay 136 reads it. Older caches still launch
without it.

`a/0/7/8` is the Summary: its pages, tabs, move and ribbon panels and the
pictures of the Ribbons. Overlay 131 reads it. Older caches still launch
without it.

`a/1/1/6` is the PC Boxes: the frames, wallpapers, trays, marks and pointers
of both screens. Overlay 170 reads it. Older caches still launch without it.

`a/1/8/9` is the scene of a hatching Egg. Overlay 215 reads it.
`a/1/0/3` and `a/1/0/4` are the scenes of a trade. Overlay 119 reads them.
`a/2/1/3` is the screen of the Hall of Fame teams. Overlay 171 reads it.
`a/1/3/1` and `a/1/7/2` are the pictures and the device of a call on the Xtransceiver. Overlay 174 reads them.
`a/0/4/6` holds the backgrounds, buttons and sparkles of the Dress Up screen. Overlay 133 reads it.
`a/2/2/3` and `a/2/3/1` are the lists and the pictures of the Help System. Overlay 225 reads them.

`a/1/2/4` is the list of moves that a Pokémon can remember. Older caches still
launch without it.

`a/2/0/2` has the two Pokédex diplomas. Overlays 221 and 222 read it.
Older caches still launch without it.

`a/0/4/0` holds the Trainer Card and the Badge case. Overlay 111 reads it.
Members 49 to 52 are the ring of Gym Leaders, first White's and then Black's.

`a/2/0/1` is the Battle Institute result screen. Overlay 220 reads it.
Older caches still launch without it.

`a/0/5/6` holds the sprites and layers of the field weather. `a/0/6/2` holds
its light and fog colors. Overlay 21 reads both. Older caches still launch
without them.

`a/0/9/6` holds the screens of the Global Terminal's GTS, and `a/1/4/4` those
of its Negotiations. `a/0/8/9` holds those of the Wi-Fi Club, and `a/0/6/3`
those of the Pal Pad. Older caches still launch without them.

`a/1/4/7` lists the tracks that street musicians add to three songs.
`a/1/9/0` has the water around the player in the Abyssal Ruins.
`a/2/0/8` has what the item collectors pay, and `a/2/0/3` has the paths
that the storm Pokémon fly. Older
caches still launch. The events that need them ask for a re-import.

Run `luajit tests/gen5/test_black_cache.lua` and
`luajit tests/gen5/test_white_import.lua` for the synthetic cache checks.
Set `BLACK_ROM` or `WHITE_ROM` to the corresponding verified player dump to
also run the extraction worker with in-memory channels and compare every
output to its source. Both modes write only to an in-memory filesystem.
