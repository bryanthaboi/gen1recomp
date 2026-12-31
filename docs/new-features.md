# New Features

Features intentionally added to the games themselves, beyond what the original cartridges shipped with:

* **Gen 2 mod script indices**, automatic species, move and item numbering through 65535
* **Gen 2 mod shop stock**, regular shelves and bargain prices
* **Gen 2 mod phone contacts**, caller scripts and rematch events
* **Gen 2 mod Fly destinations**, new or moved fly points and Pokemon Center spawns
* **Gen 3 PNG overrides**, named tilesets, trainer portraits, Pokemon and field sprites
* **Gen 3 mod map layouts**, repaint metatiles on vanilla maps and give new maps their own grid
* **Survey zoom** with connected-map rendering and configurable void fill
* **Void fill fade** blends map borders over 20 ticks in every game, HeartGold, SoulSilver, Black and White included
* **UI LAYOUT DYNAMIC** on Gen 1 and Gen 2, docking the START menu and save panel to the window's right edge while the text box stays centered
* **Perspective tilt mode** for an HD-2D-style overworld in every game, HeartGold, SoulSilver, Black and White included
* **Full screen field** in HeartGold, SoulSilver, Black and White, more of the map instead of bars around one DS screen
* **Phone layouts for both screens** in HeartGold, SoulSilver, Black and White, side by side when held sideways, with the field filling all the space around the touch screen
* **Second display support** in HeartGold, SoulSilver, Black and White: with SCREENS on DUAL, Android handhelds with two displays show the touch screen on the second one
* **High Res Models** in HeartGold, SoulSilver, Black and White, 3D at the resolution of your display, on by default
* **Tilt silhouettes** in HeartGold, SoulSilver, Black and White, see-through black shapes for you, NPCs, items and boulders behind buildings
* **Multiple color modes**, including original, SGB, advanced GBC, monochrome, and classic green, with the palettes in the Gen 3 and DS games too
* **Optional GBC screen effects**, including pixel grids, shadows, glare, and transparency
* **Performance presets** and configurable FPS limits
* **V-SYNC row and a DISPLAY frame cap**, for panels whose refresh is not a multiple of 60Hz
* **LOGIC CLOCK option** (60HZ or the cart's 59.73HZ vblank rate) on every game's options screen
* **Peer-to-peer LAN link play** for trades and battles between Red, Blue, and Yellow
* **FireRed/LeafGreen online** over the relay (Union Room, Direct Corner, wireless minigames, PIN-locked private matches, in-game invites)
* **FireRed/LeafGreen Mystery Gift** on the main menu after the first save: WONDER NEWS right away, WONDER CARDS once the questionnaire passphrase is in
* **Optional widescreen battle layout**
* **Pokédex diploma and printer image exports**
* **Fast-forward locks to 1X in link play**, every link or online battle, link session and the FireRed/LeafGreen Union Room on every game
* **Forfeit confirm on link RUN** in every Gen 3 link and online battle, a YES/NO before the match ends
* **40-player Union Room** on FireRed and LeafGreen online, a larger square room where every trainer keeps a fixed spot and anyone can be talked to
* **Name badges over trainers** in Gen 3 link rooms (Union Room, Trade Center, Colosseum, Record Corner, Berry Blender), your own included
* **Chat, trade and battle icons** on those badges, so a busy trainer is visible at a glance
* **Idle Union Room trainers wander**, a few steps around their spot and back
* **Cross-generation Union Room** online for every game: Gen 1 to 5 players share one 40-player room, each shown with their own game's sprite and a circled generation badge
* **Union Room in Red, Blue, Yellow, Gold, Silver and Crystal** upstairs in every Pokémon Center, on by default; Launcher Options -> Union Room OFF restores the original Centers
* **Union Room in Ruby and Sapphire**, a door added to every Pokémon Center 2F
* **Cross-generation battles** under one Gen 3 ruleset limited to the older game's Pokémon and moves, with substitutes, move fixes and type-covering rentals that never touch the save
* **Cross-generation trades** with both players shown every permanent change before confirming, journaled so an interrupted trade finishes exactly once
* **Online play again for HeartGold, SoulSilver, Black and White** on this project's own server, now that Nintendo's is closed: the GTS, the Wi-Fi Club, Battle Videos, HeartGold and SoulSilver's Wi-Fi Plaza, and Black and White's Random Matchup and Game Sync
* **Mystery Gift from the server** in HeartGold, SoulSilver, Black and White: pick from a list of the event gifts that are switched on and that the save has not had yet
* **Battle Competition every weekend** in Black and White, from Friday to Monday at 12:00 UTC
* **Passersby online** in Black and White: share a card from the C-Gear and meet other players without being near them, off until you turn it on
* **Translation mods stay online** on Gen 3: mods that only change text, fonts, names or visuals can still link, trade and battle
* **Button remapping** on every game: OPTION -> CONTROLS (keys, pads, L/R on FireRed/LeafGreen/Emerald, fast-forward buttons)
* **Full controller support**: both thumbsticks move and navigate menus, and stick directions, triggers, stick clicks and extra SDL buttons can be bound in CONTROLS
* **Duplicate a save slot** from the launcher, a one-tap independent copy for backups or trimming a save before export
* **Android Storage Folder** in Launcher Options: keep saves, options, mods and the ROM cache in a folder of your own (Internal/G1R, Documents/G1R, Download/G1R or a custom one) instead of the hidden app storage, with Move Files carrying everything over and back
* **Animated launcher theme**: a sunset scene drawn live behind every screen, with its own skippable intro; Theme Video BG, Splash Video and Reduce Motion still apply
* **One line mod boxes** in the launcher: a checkbox switches the whole mod and remembers its games, and tapping the box unfolds its games, load order, updates, requirements and delete
* **Q / E switch games in the launcher**, a one-press keyboard twin of the controller shoulders, in the GAMES dropdown's order
* **Bank-style Box migration** from Gen 1 and 2 to Gen 3: nature from EXP, IVs from DVs (Special fills both Sp. Atk and Sp. Def), EVs reset, second ability when there is one
* **EXP-to-nature helper** in Box migration, showing how much EXP each nature needs before a Gen 1 or 2 Pokémon moves to Gen 3
* **HeartGold, SoulSilver, Black and White in Box**: store, sort and move Pokémon to and from the older games, and share items between the four
* **Custom carts and ID Sync for HeartGold, SoulSilver, Black and White**, with the same launcher buttons as the older games
* **HeartGold, SoulSilver, Black and White save editor**: party, Boxes, Bag, Events, Map, Pokédex and Trainer (name and IDs too), held to each game's own limits, with Undo/Redo
* **Box item stash**: store bag items in Box, send them to another game's bag, give or take held items and change a Gen 3 Pokémon's ball
* **Unown form picker** in the save editor on Gen 2 and Gen 3, keeping HP DV, nature and shininess where the cart allows
* **One-click box sort** in the Gen 1, 2 and 3 save editor: Living Dex order, species then level, level, or remove gaps, eggs last, with Undo/Redo
* **Mirage Island control** in the Ruby, Sapphire and Emerald save editor: Trainer shows whether the island is up and makes it appear from the first party Pokémon's PID
* **Pokéblock Case editor** in the Ruby, Sapphire and Emerald save editor: Items / Pokéblocks lists all 40 slots and adds, recolors, retunes or deletes blocks, with Undo/Redo

## Gen 2 Specifics

* **Buena points editing** in Crystal's save editor: Trainer and Items / Wallet edit the Blue Card balance from 0 to 30, with numeric validation and Undo/Redo
* **Battle screen options** on Gold, Silver and Crystal: BATTLE SIZE (fixed or window-filling) and BATTLE BG (white, black or the dimmed map as the surround)
* **Widescreen battle layout** on Gold, Silver and Crystal: BATTLE LAYOUT -> WIDE spreads the HUDs and bottom windows across a 304-wide screen
* **Extended battle HUD** on Gold, Silver and Crystal: BATTLE HUD -> EXTENDED docks the WIDE layout's foe panel to the top of the window and the text area and player panel to the bottom
* **Event tickets** on Emerald: OPTION -> EXTRAS -> EVENT TICKETS lets the Lilycove Mystery Gift man hand out whichever of the Eon, Aurora and Mystic tickets and the Old Sea Map the relay is currently distributing
* **Relay Mystery Events** on Ruby/Sapphire: MYSTERY EVENTS loads signed e-Reader events (Eon Ticket, gift ribbon) from the relay instead of a link partner
* **Wonder News on Ruby/Sapphire**: relay Wonder News is listed and saved under MYSTERY EVENTS, so every Gen 3 game reads the same news
