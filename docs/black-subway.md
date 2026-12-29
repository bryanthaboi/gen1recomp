# Battle Subway

At Gear Station you can play Single and Double Train challenges offline.
To unlock **Super Single** or **Super Double**, enter the Hall of Fame
and beat the boss of the matching ordinary train on the same save.
Each format unlocks independently.

## Choosing a team

Choose three Pokémon for Singles or four for Doubles. Each must be a
different species, and no two can hold the same item. Both ordinary
and Super trains refuse Eggs, restricted species in any form and
Pokémon holding Soul Dew. You can still resume or retire an ordinary
challenge saved before these entry checks were added.

Each battle uses healed level-50 copies. Changes to HP, PP, status or
items during the fight leave your original party untouched.

## Streaks and Battle Points

* **Ordinary trains** award 3 BP at seven wins, 3 BP at 14 and 10 BP
  for beating the boss at 21. The challenge ends there.
* **Super trains** award 5 BP for the first seven wins. Each subsequent
  set of seven pays one more BP up to 10. Beating the boss at win 49
  pays 30 BP. The challenge continues, with 10 BP per set after that.

Choose **Rest** between battles and return to the same platform to
resume, even after reloading. Choose **Retire** to end the run and keep
your best streak and BP. You can hold up to 9,999 BP and exchange 1 BP
for Protein at the platform attendant.

## Cartridge data

Black reads opponent sets and trainer rosters from `a/2/1/4` and
`a/2/1/5` on your verified English cartridge. Super trains use a local
random draw and save its seed so you face the same opponent on resume.
The order can differ from cartridge play.

An older import without those optional archives still boots. If the
boarding desk reports missing data, re-import Black.

## Current limits

* Desk checks used prepared profiles and scripted battle outcomes.
* Multi Train with an AI or wireless partner, Battle Video recording
  and playback, Battle Institute tests, and Anville Town train travel
  and rewards are not yet implemented.

See the [Black guide](black.md) for controls and saves, and
[playtest notes](black-testing.md) for verified checks.
