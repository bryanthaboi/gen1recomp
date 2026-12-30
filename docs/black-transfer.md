# Local Donor Check (Poké Transfer and Relocator)

From the field menu or Options, press **Tab** (or select **RECOMP**) and
choose **UNOVA → Donor Check** to inspect eligible Gen IV Pokémon
without modifying either save file.

## Supported donor inputs

* A HeartGold `.lua` save slot from Gen1Recomp (boxes only; party, Eggs
  and HM moves are excluded for the Poké Transfer Lab).
* A decoded 136-byte boxed `.pk4` export (for Poké Transfer Lab or
  eligible fateful-encounter event Celebi / shiny Raikou, Entei and
  Suicune checks for the Relocator).

Donor Check reads the supplied file only while the panel is open,
displays eligible Relocator and Transfer Lab candidate totals, and
writes nothing to the donor file or your Black save.

## Poké Transfer Lab

The professor on Route 15 brings boxed Pokémon from a HeartGold or SoulSilver
adventure on this device into Black or White. The older game has to be imported
too.

1. Talk to the professor, agree and save.
2. Choose the adventure and six Pokémon from its Boxes. Eggs, Pokémon that know
   an HM move and a few special forms stay where they are. Held items go to the
   older game's Bag.
3. Catch them with the ball launcher before time runs out. Drag the ball back
   and release it, or hold **Z** and use the directional controls.
4. The game names the ones you caught and asks before anything changes. After
   **YES** they are in your PC Boxes and **no longer in the older adventure**.
   They can't go back.

Both adventures are saved right away. If the older one can't be written, the
newer one is saved again without them. The ones you did not catch never leave.

## Current limits

* The Relocator does not take Pokémon from an older adventure, and raw DS
  `.sav` files have to be imported as an adventure first.
* External Download Play and wireless two-console transfers are
  unavailable.

Return to the [Black guide](black.md) for controls and save locations.
