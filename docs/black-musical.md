# Pokémon Musicals

The Musical Theater is in northern Nimbasa City. On your first visit,
meet the owner with Bianca, receive the Prop Case and try Dress Up.
There are three counters in the lobby.

| Counter | Activity |
| --- | --- |
| Left | Perform with friends |
| Center | Join three in-game Trainers on stage |
| Right | Try Dress Up without performing |

## Put on a show

1. At the center counter, agree to participate and choose a Pokémon
   from the party. The four built-in shows are **Stardom**, **Forest
   Stroll**, **A Sweet Soirée** and **Exciting Nimbasa**.
2. Drag Props from the ring on the lower screen onto your Pokémon. Try a
   hat on the head, a belt at the waist or a cane in a hand. Which Props
   fit depends on the Pokémon. A Prop that doesn't stick can be tried
   elsewhere. The right counter is a good place to practice.
3. Tap **OK** and check the outfit. Confirm with **OK** on the left,
   or go back on the right to adjust it.
4. The performers dance automatically. Each Prop held in a hand gives
   you an **Appeal** heart on the lower screen. Tap a heart to use that
   Prop once during the performance. With Pignite, a cane and a parasol
   give you two separate chances to appeal.
5. To display the Musical Photo, choose **Yes** after the show. Listen
   to the owner's comments and check for fans in front of the counters.
   Some fans offer new Props. Save to keep the result. Inspect the
   picture in the middle of the upstairs wall to see your saved photo.

The game supplies the stage graphics, choreography, music, Props,
audience reactions and photographs. Downloadable shows contain more than
background images, including performance data. The [local background
installer](black-skins.md) accepts C-Gear and Pokédex graphics only.

## Perform together

Use [local play](black.md#two-players-on-one-mac) with two separate
adventures. Both players need the Prop Case and a Pokémon that can
perform. Use **F8** to switch between games.

1. At the left counter, each player chooses a Pokémon, selects
   **DS Wireless Communications** and saves when asked.
2. One player selects **Become leader** and picks a show. The other
   selects **Join group**, then the leader from the list.
3. On the leader's screen, accept the new member, press **A** when
   the group is ready and confirm the group. Two in-game Trainers
   join the pair.
4. Advance the dialogue on both screens. Dress each Pokémon and
   confirm each outfit. Switch between games to use each player's
   Appeal during the same performance.
5. Each player chooses whether to display the Musical Photo. Advance
   the owner's comments in both games until the players return to the
   lobby. Save each game separately. Each player who chose **Yes**
   can see the photo on the upstairs wall.

## Repeat the solo test

Start from an isolated copy of the four-badge Nimbasa Pokémon Center
entrance save, with Pignite leading, the initial Props and the theater
tutorial complete. Set `BLACK_CONTINUE=1` and `BLACK_SHOW` to a number
from 1 through 4 in the order above. Use `tests/black/play.lua` with
a profile name starting with `musical-` and `tests/black/musical.lua`
as its second argument. Start each show from a fresh copy because new
Props can change positions in Dress Up.

The test drags Props on the lower screen, checks the stage music ID
and both Appeal buttons, accepts the photo and checks it after saving
and reloading. Select a checkpoint with `BLACK_CAPTURE` for visual inspection.

## Repeat the paired test

In the muted OrbStack test environment, start from two independent
copies of the same four-badge checkpoint. The paired test also accepts
the save made at the left counter before joining a group. Give both
profiles names beginning with `musical-`. Set `BLACK_CONTINUE=1` and
`BLACK_PARTNER` to the second profile's name. Pass the first profile's
name and `tests/black/musical_pair.lua` to `tests/black/play.lua`.

The test joins **Stardom**, puts a parasol in opposite hands on the
two Pignite and uses both Appeals. It checks all four performers'
reviews on each system and waits for both games to disconnect. It
then saves and reloads each game, opens both photographs and checks
that each viewer shows a picture and closes back to the lobby.
