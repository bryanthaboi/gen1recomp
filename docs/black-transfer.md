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

## Current limits

* Donor Check is read-only. Receiving Pokémon into Black PC boxes, the
  Poké Transfer Lab catching minigame, Relocator claiming and raw DS
  `.sav` donor imports are not yet implemented.
* External Download Play and wireless two-console transfers are
  unavailable.

Return to the [Black guide](black.md) for controls and save locations.
