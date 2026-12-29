# Black Route 1 preview

For the game that continues past Route 1, use the [Unova package](black.md).
Only full Black loads [API 3 mods](mod-api-ds.md). **Play preview** uses
its own save and skips the mod loader even when mods are enabled for Black.

This LÖVE 11.5 build covers English Pokémon Black from the opening movie through Route 1. It starts with two stacked screens. Black has its own layout setting and save. Switching screens or importing an updated cache leaves the save in place.

## Start a game

Choose **Games → Black**, import the untrimmed USA/Europe Black cartridge dump (IRBO, 256 MiB), then choose **Play preview**. Use the raw `.nds` file. The launcher checks its SHA-1 against [the Black manifest](../tools/rom_manifest_black.json). ROM data stays on your machine.

The battle update reimports Black once to add the rival portraits, Poké Ball animation cells and lighting tables. The launcher can read the original ROM from the launch argument. If it has moved, select the same ROM again. Continue uses the existing Black preview save.

To open the launcher with Black selected, set `BLACK_ROM` to your file path and run this from the checkout. The launcher imports the ROM if needed and waits for you to choose **Play preview**.

```sh
love . --launcher --game=black --rom="$BLACK_ROM"
```

Omit `--launcher` to boot straight into Black. The ROM argument is only needed for a missing or incomplete cache. Select **Save** from the field menu and use **Continue** at the title screen to resume. Saving a new adventure replaces the previous Black preview save. Original DS saves and White are unsupported.

## Controls

| Action | Mouse or touch | Keyboard |
|---|---|---|
| Walk | Tap a destination on the upper screen. Tap again to redirect. | Arrows or WASD |
| Talk, inspect or enter | Tap a person, sign, gift, door or stairs. A gold frame marks the target. | Face it and press Z or Enter, or walk into an exit |
| Continue or confirm | Tap a message or the choice on the screen where it appears | Z or Enter |
| Pick a partner | Tap a Ball on the lower screen, then **Pick this one!**. Confirm after the camera moves in. | Use the arrows to preview each starter, then Z to choose and Z to confirm. |
| Go back | Tap the return control where shown | X or Backspace |
| Open the field menu | Tap the lower screen, or the top right in single-screen mode | Esc or Start |
| Open Gen1Recomp settings | Tap **RECOMP** at the bottom of the field menu | Tab or Select inside the menu or Options |
| Switch screen layouts | Use the touch key bar where available | F6 |
| Zoom the map | Scroll or tap Zoom on the key bar | − / = or + to step, 4 to cycle |
| Change game speed | Tap Speed on the key bar | 0 slower, 1 faster, or L2 / R2 |
| Save or load while standing still | Tap Save or Load on the key bar | F1 to save, F2 to load |

The player walks around obstacles and stops near unreachable destinations. A manual movement, conversation or battle cancels the route. During a battle, tap **Fight** followed by a move, or use the controls along the bottom. **Bag** opens a second selection before spending a Ball or Potion.

## Gen1Recomp settings

Open **Esc → RECOMP** in the field. Use the arrows and Z, or tap the row and its left or right arrow. **More** shows the next rows. X returns to the previous page. The cartridge's **Options** still controls dialogue text speed, battle animations and stereo or mono playback.

- **Speed** adjusts the overworld, battle messages and animations, and menus independently. The 0 and 1 keys set all three to the same level. The opening begins at normal speed to keep the film synced with its score. Fast-forward leaves the audio pitch and tempo unchanged.
- **Zoom** changes the field camera and tap coordinates together. Battle and menu sizes stay fixed. **Screens** saves Black's layout separately from HeartGold.
- **Audio** controls Black's music and effects from 0 to 7. These sliders are also in the launcher gear under **Game Options** when Black is selected. If both shared levels are muted, Black starts at 4/7 on each channel. An explicit Black level of 0 stays muted. Use **Both** or **Game Only** to hear music. The logo cards and the pause between Reshiram's cry and New Game are silent.
- **Controls** supports keyboard and controller bindings. **Video**, **Graphics** and **Performance** use the shared Gen1Recomp display settings. Speed, zoom and bindings also carry across games.
- **F1** writes the same save as the field menu, and **F2** immediately restores it, losing unsaved progress. These shortcuts are disabled during movement, dialogue, menus and battles.

Black plays the cartridge's sound sequences and cries. The friends' theme resumes between the bedroom battles. On Route 1, two percussion tracks fade in while walking. Battles include move effects, Poké Ball sounds, the low-HP theme and victory music.

## Animation and transitions

The title alternates between the idle pose and a camera tour. During the tour, the first press returns to the idle pose. Leaving the title alone eventually restarts the opening. The introduction includes Juniper's throw and recall, trainer selection and the portraits of the three friends.

The game plays the starter portraits' two jumps, the zoom back out on **No**, and the final close-up on **Yes**. Outside battle, look for the doors, running poses, moving grass, character reactions and the smoke after Bianca's battle.

Bianca and Cheren enter with the animated VS portraits. Grass encounters use the field image on the cartridge's animated mesh. The outdoor battle stage follows the season and time of day. A, B and taps can advance announcements while throws, attacks and HP changes finish playing. Use Start to skip the current battle sequence, or change Battle Speed in RECOMP.

## Playthrough

1. Watch the movie or skip to the title. Press Start and choose **New Game**. Mystery Gift, network settings and the microphone test are unavailable in this preview. Meet Professor Juniper, pick a trainer and enter a name. Start on an empty keyboard uses the default trainer name.
2. Open the present in the bedroom, read the card and choose Snivy, Tepig or Oshawott. Battle Bianca and Cheren.
3. Go downstairs to Mom. Leave the house and visit Bianca's house to the southwest. Go north to the lab and talk to Cheren at the door. The group walks inside to meet Juniper. You can nickname your partner and receive the Pokédex.
4. Collect the Town Map outside and head northeast with your friends. Watch the catching tutorial and receive five Poké Balls. Walk through tall grass to battle and catch Patrat or Lillipup. Return home to heal.

The northern exit toward Accumula Town ends this preview. Battles cover the opening encounters. AI, move effects, animations and sound timing are approximate. There is no PC storage beyond the six party slots. The Bag and Pokédex show the items and species for this section. The Trainer Card shows its front only. Battle Style and infrared preferences have no effect in this section. Launcher integration, save warnings and the preview boundary use host-specific controls and text.

## Implementation and checks

This is a native Lua adaptation using [Project Holon's Aletheia at 0510451b3](https://github.com/Project-Holon/aletheia/tree/0510451b3b6a069def511a4fb5710451ec5150c0/src/game) as a reference. The port reads the cartridge's movie frames, models, textures, animation tracks, map geometry, movement commands, messages, fonts, interface graphics, trainer tables and SDAT sound archive. The event order and progression logic live in [Story.lua](../src/core/game5/Story.lua). Each cartridge archive used by the preview is listed in [Cart.lua](../src/import/gen5/Cart.lua).

| Feature | Aletheia code used to interpret the game |
|---|---|
| Movie, title and introduction | ov179, ov088/startmenu, ov204/intro_cmd and intro_msg |
| Windows, fonts and text | arm9/bmp_menuwork, gf_font, msgdata and wordset |
| Gift and keyboard | ov223/psel and ov194 |
| Field and menus | ov021, ov068/option_menu and ov070/itemmenu |
| Doorways, grass and speech balloons | ov020/event_mapchange, ov021/field_door_anime, field_effect and talkmsgwin |
| Rival portraits and wild transitions | ov073/enceff_name_cutin, ov074/fld3d_ci_name, ov021/fld3d_ci, ov076/enceff_model_scene and arm9/screentex |
| Battle camera, lighting and move timing | ov094/btlv_camera, btlv_field, btlv_stage, btlv_effvm and arm9/vm |
| Tutorial and battle controls | ov010/event_battle, ov093/btl_server_flow and ov094/btlv_input |

Run `luajit tests/run_gen5.lua` with `BLACK_ROM` set for all three starter playthroughs, cache data decoding, sound rendering and field checks. Without the variable it runs the cartridge-free checks. The graphical driver in [tests/drivers/black_route.lua](../tests/drivers/black_route.lua) requires an isolated test identity beginning with `black-test-`. It exercises the upper-screen gift and stairs, lower-screen controls, a catch, a save and, with `BLACK_CONTINUE=1` on a second launch, Continue and F6. Add `BLACK_SETTINGS=1` on this second launch to exercise RECOMP, F1 and F2.

## Comparing against melonDS

The [movie checker](../scripts/heartgold-orb/black_movie_compare.lua) reads unscaled 256×384 PNGs with both LCDs stacked. Set `BLACK_ROM` to the verified Black cartridge path. With LuaJIT and ffmpeg installed, run the following command using your capture directory and inclusive picture numbers.

```sh
luajit scripts/heartgold-orb/black_movie_compare.lua . "$CAPTURES" 12 84
```

In the reference run, files `s012.png` through `s084.png` cover the opening movies. The checker compares each picture against the decoded frames, including letterboxing and the lower LCD. A repeated or black image can have several matches. The reported first match identifies content only. Playback cadence, 3D rendering, dialogue and music require separate checks.

For the [isolated graphical driver](heartgold-orbstack.md), `BLACK_CHOICE=2` selects Hilda and Tepig and `BLACK_REFERENCE=1` uses June to match the guest DS season. `BLACK_FRAMES` sets the output directory. Each checkpoint produces an upper PNG and a corresponding `-lower.png`. Keep the captures private alongside the test output. Regular play follows the computer's calendar.
