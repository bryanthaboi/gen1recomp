# G1R Deluxe aka Gen1Recomp

A native LÖVE2D recreation of Poke Red, Blue, Yellow, Gold, Silver, Crystal, FireRed, LeafGreen, Ruby, Sapphire, Emerald, HeartGold, SoulSilver, Black, and White.
The engine and map behavior are hand-written Lua; game data and graphics are 
decoded from a ROM supplied by the player.

The launcher includes four DS games. Each has its own save slots.
Press **F6** to switch between one screen and two stacked screens.

- [HeartGold](docs/heartgold.md) runs from New Bark Town through the
  Pokémon League, Kanto and Red on Mt. Silver.
- [SoulSilver](docs/soulsilver.md) follows the same route through Red with
  its own encounters, the Tidal Bell and Lugia in the Whirl Islands.
- [Black](docs/black.md) is still in development. [Playtests](docs/black-testing.md) covered all three starters
  through the first catch, save and Continue. A winter run with Snivy
  earned all eight badges and reached the first credits. A separate
  run from the automatic save earned the National Pokédex, won the
  League rematches and verified the Hall of Fame record after the
  second credits sequence.
- [White](docs/white.md) uses the same Gen 5 engine as Black. Import your
  English White cartridge to play with White Forest, Thundurus and Zekrom.
  All three starters passed the first catch, save and Continue checks.
  A winter run with Snivy earned all eight badges, caught Zekrom and
  reached both endings. Continue restored the Hall of Fame record.
  Each edition keeps its own cartridge data and saves. Both Unova games
  are in development.

The DS games have an online [Union Room](docs/union-room.md) for battles and trades,
and a Wi-Fi Club for players who have each other's Friend Code.
The launcher's **ONLINE** tab does not support them.

All four DS games support [API 3 mods](docs/mod-api-ds.md)
that explicitly target them. Select a game in the launcher and open **Mods**
to manage it. Try the [DS Step Journal](mods/examples/example_ds_journal/).

Supply your own cartridge for each game. See the [combined build guide](docs/johto-unova.md)
for packaging. For code ownership, save formats and test commands see
[Developing the DS games](docs/johto-unova-development.md).

The launcher uses [Nintendo DS Cartridge by Pcwer](https://sketchfab.com/3d-models/nintendo-ds-cartridge-364e487e31fd4135b6c6941a0ffaba82)
under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
The [adapted mesh](assets/models/nds.txt) uses the project's own labels and shell colors.

<a href="https://recomplauncher.com/game/gen1recomp"><picture><source media="(prefers-color-scheme: dark)" srcset="https://recomplauncher.com/assets/press/launcher/badge-light.svg"><img alt="Get it on RecompLauncher" src="https://recomplauncher.com/assets/press/launcher/badge-dark.svg" height="48"></picture></a>

And before you say, "that's not a recomp", you're wrong. Recomp is an acronym. ***Reverse Engineering Causes Obsessive Mental Problems***

[Click Here for the AI Use Disclosure!](AIDisclosure.md)

> [!CAUTION]
> **We are NOT affiliated with the website `gen1recomp[.]com`** That website is not run by this project, was not authorized by us, and we have no idea who operates it. It is impersonating this project; do not download anything from it, and treat anything it hosts or claims as untrustworthy. Even if the site currently links back to this repository, the people behind it can change its content at any time, so nothing on it should ever be trusted. This GitHub repository, the Discord, and https://gen1re.com are the only official sources for this project. Also, as I assumed would eventually happen, the idiot that made that website now pumped it full of adware. Please stay away from that website.

<p align="center"><img src="https://raw.githubusercontent.com/bryanthaboi/gen1recomp/refs/heads/dev/assets/logo/logo.png"></p>

# [SUPPORT / ANNOUNCEMENTS / MODS ALL FOUND ON THE DISCORD](https://bois.icu)

<p align="center">

<a href="https://www.youtube.com/@bryanthaboi">
  <img src="https://img.shields.io/badge/YouTube-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="YouTube">
</a>
<a href="https://www.tiktok.com/@bryanthaboi">
  <img src="https://img.shields.io/badge/TikTok-000000?style=for-the-badge&logo=tiktok&logoColor=white" alt="TikTok">
</a>
<a href="https://x.com/bryanthaboi">
  <img src="https://img.shields.io/badge/X-000000?style=for-the-badge&logo=x&logoColor=white" alt="X">
</a>
<a href="https://bsky.app/profile/bryanthaboi.live">
  <img src="https://img.shields.io/badge/Bluesky-0285FF?style=for-the-badge&logo=bluesky&logoColor=white" alt="Bluesky">
</a>
<a href="https://www.instagram.com/bryanthaboi">
  <img src="https://img.shields.io/badge/Instagram-E4405F?style=for-the-badge&logo=instagram&logoColor=white" alt="Instagram">
</a>

</p>


<p align="center"> <a href="https://www.polygon.com/pokemon-red-blue-3d-voxel-mod-battle-pixels-gameplay-footage-remake/"> <img src="https://img.shields.io/badge/AS%20SEEN%20ON-POLYGON-ea2e49?style=for-the-badge" alt="As seen on Polygon"> </a> 
<a href="https://kotaku.com/pokemon-red-blue-recompilation-project-voxel-3d-mod-2000720281"> <img src="https://img.shields.io/badge/AS%20SEEN%20ON-KOTAKU-ea2e49?style=for-the-badge" alt="As seen on KOTAKU"> </a> 

  <a href="https://www.digitalfoundry.net/news/2026/07/pokemon-yellow-voxel-mod-turns-the-original-gameboy-code-into-a-stunning-world">
    <img src="https://img.shields.io/badge/AS%20SEEN%20ON-DIGITAL%20FOUNDRY-ea2e49?style=for-the-badge" alt="As seen on Digital Foundry">
  </a>
  <a href="https://www.androidauthority.com/unofficial-android-port-pokemon-red-blue-yellow-3692724/">
  <img src="https://img.shields.io/badge/AS%20SEEN%20ON-ANDROID%20AUTHORITY-ea2e49?style=for-the-badge" alt="As seen on Android Authority">
</a>

<a href="https://www.xda-developers.com/this-amazing-pokemon-red-and-blue-voxel-mod-adds-a-3d-perspective-without-an-emulator/">
  <img src="https://img.shields.io/badge/AS%20SEEN%20ON-XDA%20DEVELOPERS-ea2e49?style=for-the-badge" alt="As seen on XDA Developers">
</a>
</p>

### Watch the latest update video

<a href="https://youtu.be/Q87iK8u_52o">
  <img src="https://img.youtube.com/vi/Q87iK8u_52o/maxresdefault.jpg" width="320" alt="Watch the latest update video">
</a>


## What this is

G1R Deluxe aka Gen1Recomp is a native LÖVE2D recreation of Pokemon Red, Blue, Yellow, Gold,
Silver, Crystal, FireRed, LeafGreen, Ruby, Sapphire, Emerald, HeartGold, SoulSilver, Black, and White. The engine and
map behavior are hand-written Lua, ported from the [pret](https://github.com/pret)
disassemblies & C. Game data, graphics, and audio programs are decoded on first
launch from a ROM you supply.

The project does not include a ROM, emulate the Game Boy, transpile assembly,
or download a disassembly. Your ROM is verified, used during import, and
released from memory. It is never copied into the cache, and later launches
load the private generated cache without asking for it again. Music, sound
effects, and cries are synthesized while the game runs. The games can be
imported side by side. Gen 2 support is still under construction.

## Quick Start

1. Download the build for your platform from the
   [latest release](https://github.com/bryanthaboi/gen1recomp/releases/latest).
2. Launch it. The packaged app contains no ROM and no game data, so the
   launcher will ask for one.
3. Choose your legally obtained `.gb` / `.gbc` / `.gba` file, a `.zip` /
   `.7z` that holds one (offered only where your platform's build supports
   archives), or drop it onto the window. Import takes a few seconds and the
   game starts automatically.
4. Repeat for any other game you own. Each one gets its own tab in the launcher.

For the DS games, open **Games**, choose **HeartGold**, **SoulSilver**, **Black** or **White**
and select the matching untrimmed `.nds` file. Press the cartridge to play
once the import finishes. Re-import older incomplete Black caches once.
Read [Black saves and upgrades](docs/black.md#saves-and-upgrades) before changing builds.

Only the English revisions listed below are accepted. The importer checks the
SHA-1 before creating any game data. FireRed, LeafGreen, Ruby, Sapphire, and Emerald support is in beta.
HeartGold has to be the US version. SoulSilver can be the US or the European
English one, but importing a US copy has not been tested yet.
Black and White each require their own English USA/Europe release.

| Game | Revision | ROM size | SHA-1 |
| --- | --- | --- | --- |
| Red | - | 1 MiB | `ea9bcae617fdf159b045185467ae58b2e4a48b9a` |
| Blue | - | 1 MiB | `d7037c83e1ae5b39bde3c30787637ba1d4c48ce2` |
| Yellow | - | 1 MiB | `cc7d03262ebfaf2f06772c1a480c7d9d5f4a38e1` |
| Gold | - | 2 MiB | `d8b8a3600a465308c9953dfa04f0081c05bdcb94` |
| Silver | - | 2 MiB | `49b163f7e57702bc939d642a18f591de55d92dae` |
| Crystal | 1.0 | 2 MiB | `f4cd194bdee0d04ca4eac29e09b8e4e9d818c133` |
| Crystal | 1.1 | 2 MiB | `f2f52230b536214ef7c9924f483392993e226cfb` |
| FireRed | 1.0 | 16 MiB | `41cb23d8dccc8ebd7c649cd8fbb58eeace6e2fdc` |
| FireRed | 1.1 | 16 MiB | `dd5945db9b930750cb39d00c84da8571feebf417` |
| LeafGreen | 1.0 | 16 MiB | `574fa542ffebb14be69902d1d36f1ec0a4afd71e` |
| LeafGreen | 1.1 | 16 MiB | `7862c67bdecbe21d1d69ce082ce34327e1c6ed5e` |
| Emerald | 1.0 | 16 MiB | `f3ae088181bf583e55daf962a92bb46f4f1d07b7` |
| Ruby | 1.0 | 16 MiB | `f28b6ffc97847e94a6c21a63cacf633ee5c8df1e` |
| Ruby | 1.1 | 16 MiB | `610b96a9c9a7d03d2bafb655e7560ccff1a6d894` |
| Ruby | 1.2 | 16 MiB | `5b64eacf892920518db4ec664e62a086dd5f5bc8` |
| Sapphire | 1.0 | 16 MiB | `3ccbbd45f8553c36463f13b938e833f652b793e4` |
| Sapphire | 1.1 | 16 MiB | `4722efb8cd45772ca32555b98fd3b9719f8e60a9` |
| Sapphire | 1.2 | 16 MiB | `89b45fb172e6b55d51fc0e61989775187f6fe63c` |
| HeartGold | US (IPKE) | 128 MiB | `4fcded0e2713dc03929845de631d0932ea2b5a37` |
| SoulSilver | US (IPGE) | 128 MiB | `f8dc38ea20c17541a43b58c5e6d18c1732c7e582` |
| SoulSilver | European English, Rev 10 (IPGE) | 128 MiB | `27a25c23aa1c0ecabe48a30a004b96c9dbc97730` |
| Black | English USA/Europe (IRBO) | 256 MiB | `26ad0b9967aa279c4a266ee69f52b9b2332399a5` |
| White | English USA/Europe (IRAO) | 256 MiB | `bc696a0dfb448c7b3a8a206f0f8214411a039208` |

**Platform notes:** [Linux](docs/platforms/linux.md),
[iOS](docs/platforms/ios.md), [Xbox Dev Mode](docs/platforms/xbox.md),
[handhelds](docs/platforms/handhelds.md),
[Nintendo Switch](docs/platforms/switch.md), and
[PlayStation 4](docs/platforms/ps4.md) each have their own install steps.

**Windows Defender:** it sometimes flags the Windows build with a generic
detection such as `Trojan:Win32/Wacatac!ml` (#621). This is a known false
positive: the exe is the official LÖVE runtime with the game archive appended,
and Defender distrusts unsigned executables with appended data. Every release
publishes `sha256sums.txt` so you can verify your download, and you can check
a flagged file on [VirusTotal](https://www.virustotal.com).

## Controls

In Generations 1–3, tap or left-click the map to walk. Tap a person or
sign to approach and interact, a doorway or exit mat to go through, or
your character to press **A**. A white frame marks the destination and a
gold frame marks an interaction or exit. Tap again to change direction.
Tap beyond a one-way ledge to jump down and keep walking. If the destination
is unreachable, your character stays on the near side of the ledge.
A button press, dialogue, menu or battle ends the walk.

**Options → Tap to Move** controls both touch and mouse movement across
Generations 1–3. It defaults to **On**. Turning it off leaves the on-screen
pad available. You can also change it in the launcher's **Game Options**.

| Action | Keyboard          | Controller         |
| ------ | ----------------- | ------------------ |
| Move   | Arrow keys / WASD | D-pad / left stick |
| A      | Z / Enter / Space | A                  |
| B      | X / Backspace     | B                  |
| Start  | Escape            | Start              |
| Select | Tab / Shift       | Back / Select      |
| L / R  | Q / E or left / right Ctrl | L1 / R1   |
| X      | C                 | X                  |
| Y      | Y                 | Y                  |

L and R work in Gen 3, HeartGold and SoulSilver. X and Y are for the DS games.
X opens the field menu. Y uses registered item 1 in HeartGold and SoulSilver,
where `U` or R + Y uses item 2. In Black and White, Y opens the Ready list.

Rebind any of these in-game under **OPTIONS > CONTROLS**.

| Key       | What it does                                           |
| --------- | ------------------------------------------------------ |
| `-` / `=` | Zoom out / in (overworld; also mouse wheel)            |
| `1` / `0` | GAME SPEED up / down (controller: R2 faster, L2 slower) |
| `2`       | Cycle COLORS in Gen 1–3                                |
| `3`       | Cycle TILT (free-roam overworld; controller: Select + B) |
| `4`       | Cycle ZOOM through every level (free-roam overworld)   |
| `F1` / `F2` | Save / load in Gen 1–3, Black and White. In HeartGold and SoulSilver, save from the field menu and choose Continue at the title. |
| `F3` | Toggle the frame profiler. In Black and White, export the last save as a cartridge `.sav` to `exports/black/` or `exports/white/`. |
| `F6` | Toggle one or two screens in the DS games |
| `F10`     | Toggle the mod manager in Gen 1–3. In Black and White, use Options to return to the launcher. |

COLORS, TILT, ZOOM, SHADER FX, GAME SPEED, and VOID FILL are also in the
Options menu and persist in `options.lua`.

**Low-end devices:** **OPTIONS > PERFORMANCE** scales the optional extras for
weaker hardware (HIGH, BALANCED, LOW, or AUTO, the default). It only changes
presentation; game logic is identical on every tier. Details in
[docs/new-features.md](docs/new-features.md).

## Documentation

Everything else lives in the [docs folder](docs/README.md) or on the
[project wiki](https://github.com/bryanthaboi/gen1recomp/wiki), which has the
modding book, link play, save editor, and developer setup guides:

- [Rulesets](docs/guides/rulesets.md): faithful Gen 1 quirks or modern cleanups
- [Online play](docs/guides/online-play.md): lobby, battles, tournaments, trading
- [Launch options](docs/guides/launch-options.md): one-click shortcuts and URLs
- [Portable mode](docs/guides/portable-mode.md): run from a USB drive
- [Running from source](docs/guides/running-from-source.md)
- [Modding](docs/modding-overview.md): mod platform, example mods, Tiled map editing
- [Architecture](docs/architecture.md)

## Bugs

Found a bug? A warp dropping you somewhere it shouldn't, a battle doing math
that looks wrong, text in the wrong box, anything that does not match the
original game.
[Open a bug report](https://github.com/bryanthaboi/gen1recomp/issues/new?template=bug_report.yml).
Attach a screenshot if you can. It saves a lot of back and forth, and if you
can't get one, the form asks you to describe what you saw instead.

## License

See [LICENSE.MD](LICENSE.MD).

## Special Thanks

This project would not be possible without [pret](https://github.com/pret) >
the pret band of decompiling maniacs > and their
[pokered](https://github.com/pret/pokered) disassembly.

<p align="center"><a href="https://boisclub.games"><img src="https://raw.githubusercontent.com/bryanthaboi/gen1recomp/refs/heads/dev/assets/logo/bcg.png"></a></p>
