# C-Gear and Pokédex backgrounds

The C-Gear already has several panel shapes. Turn it on and tap the
**C-Gear** logo at the top of the lower screen to cycle through them.
Save normally to remember your choice. Tap the paint icon to rearrange
the panels. This works independently of the background.

## Use a local background

1. Get the C-Gear in the story, make a save, then stand still in the
   field with the menus closed.
2. Drop a compatible C-Gear or Pokédex file onto the game window.
   The preview shows the background by itself and the current save slot.
3. Check the preview and choose **Yes**. The default **No** leaves the
   previous background alone.
4. Reopen the Pokédex to see its background during the opening animation.
   For the C-Gear, save your progress and reload to reopen the field.
   Its controls and shading appear over the new image.

Open **F5 → Unova → Skins** in the field to see both choices. Select a row
marked **Restore** and confirm **Yes** to remove that override. Reopen
the corresponding screen as above. Restoring one leaves the other
alone. **Original** means the game will use the background it would
normally show for this adventure.

An override belongs to the current profile and slot. The game stores
it beside the save as a separate `.sav.cgb` or `.sav.pds` file.
Copying just the `.sav` to another slot leaves these preferences behind.
The preview and installer leave the save, online settings and IDs
untouched. No service or account is required.

## Accepted files

| Screen | Extensions | Raw layout |
| --- | --- | --- |
| C-Gear | `.cgb`, `.cgbw`, `.cgb2` | 0x2600 bytes containing 255 tiles, a 16-color palette and a 32 × 24 tilemap |
| Pokédex | `.pds`, `.psk` | 0x6200 bytes containing 768 tiles and a 256-color palette |

Both use 8 × 8 tiles, four bits per pixel and little-endian RGB555
palette entries. The C-Gear accepts Black's native tilemap in palette
10 and compact maps using tile numbers 0–254. Horizontal and vertical
flip bits are preserved. A two-byte trailing cartridge CRC16 is
optional and checked when present. A Pokédex file may instead have
the four-byte little-endian valid flag set to 1.

The installer rejects unexpected lengths, bad checksums, empty palettes
and out-of-range map entries. It does not convert PNGs or fetch designs.
Only fixed-size graphics are supported. See [Musicals](black-musical.md)
for the shows included on the cartridge and [Dream World](black-dream.md)
for local forest visits and Berry deliveries.

## Regression checks

Use an isolated copy of a field save with the C-Gear powered on and no
overrides. Run `tests/black/play.lua` with `BLACK_CONTINUE=1`, a test
name starting with `entralink-skins` and `tests/black/skins.lua` as its
second argument. The test renders both screens using generated stripes,
rejects corrupt copies, restores the originals and compares the save
byte for byte. `tests/black/skins_gui.lua` checks the drop and restore
dialogs in a separate muted `black-test-skins-*` profile.
The fixtures exercise the file layouts and both display paths. No
archived downloadable designs are included or required by these tests.
