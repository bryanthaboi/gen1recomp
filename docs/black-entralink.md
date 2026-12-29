# Entralink and Pass Powers

After obtaining the C-Gear, turn it on in the field. On the lower screen
choose **Wireless → Entralink**. The first visit includes a short tutorial.
Walk north for [Entree Forest and Dream World deliveries](black-dream.md).
Walk south to the return pad to get back to the place you left.

You can visit your own Entralink and use a registered Pass Power by
yourself. To start the first mission you need another adventure nearby.
Use [local play](black.md#two-players-on-one-mac) for that part.

## Complete the first mission

1. Save both adventures. With **F8**, switch between the two games and
   turn on both C-Gears. Leave one player outside the Pokémon Center in
   Nimbasa City. This player is the adventurer.
2. On the other game, choose **Wireless → Entralink**. Walk east onto
   the stone bridge and wait for the lower screen to show the connection.
   If the barrier says no world is connected yet, dismiss the message and
   wait on the bridge.
3. Cross into the adventurer's world. The scenery turns gray. Check the
   tree in the middle of the island, choose **Accept a Mission**, and
   follow the tutorial to start the **Support Mission**.
4. Wait for the countdown and the mission description to finish. Tap
   Nimbasa City at the bottom of the map to warp there. Approach the
   adventurer, face them and talk. You have 180 seconds for this mission.
5. Press **F8** to advance the adventurer's dialogue. Switch back to
   answer as the visitor. Follow the prompts on both sides until the
   visitor sees the mission result.

The first mission gives the adventurer **Bargain Power S**. The visitor
receives **four Pass Orbs** and gains one Black Level when visiting
Black. Return to your own tree and speak to the guide. **Check Status**
shows the number of completed missions, Black and White Levels, and the
number of available Pass Powers.

## The six missions

Visit the same adventurer's tree again and choose **Accept a Mission**.
Tap a hexagon, read the objective, then choose **Begin a Mission**.
On one screen, **Details** shows the objective, time limit and reward.
Tap the description to return to the six hexagons. **F8** changes
players. Both clocks run while you control either player. Once the
mission starts, use the map in the upper right to warp. The bottom
strip shows the objective and timer.

These are the offers on the four-badge Nimbasa test pair. Objectives and
prices can vary. The person who starts a conversation matters.

| Hexagon | Visitor's task | Adventurer's task | Pass Orbs |
|---|---|---|---:|
| Upper left | Talk to the adventurer and give Bargain Power S | Advance the conversation | 4 |
| Upper right | Stand in front of the adventurer and wait | Talk to the visitor to receive Capture Power S | 5 |
| Right | Find the adventurer during a battle and give HP Restoring Power | Keep the battle open and finish the turn to receive help | 5 |
| Lower right | Offer a Revive for $1,980 | Read the price and choose Yes to buy it | 5 |
| Lower left | Walk between the two benches in Nimbasa to hide a Heal Ball | Search that spot with A to find the ball and the sender's note | 5 |
| Left | Challenge the adventurer to a Flat Battle | Accept the challenge and play it through | 7 |

For the battle, both players use the first two Pokémon in their parties
at level 30. The original levels, HP and moves return after the match.
The item sale spends the buyer's money. The visitor receives Pass Orbs.
The adventurer can pick up the hidden Heal Ball after the visitor has
gone home, even after saving and reloading.

For **Rescue**, have the adventurer leave Nimbasa through the east gate
and walk into the grass on Route 16. Once both players are connected,
the adventurer can wait at a wild battle's Fight menu. The visitor can
then start the mission, warp to Nimbasa and take the east road to the
same patch of grass. Stand beside the adventurer and talk. We saw
Lillipup recover from 2 HP to 38 during the battle. The battle continues
after the visitor returns home.

The adventurer's tree remembers which slots are complete. Visit the
same tree to finish the set. In a pair of Black games we completed the
first five missions for one Black Level each. The sixth gave **seven
Black Levels** in one go, bringing the visitor to Black Lv. 12. The
six missions awarded **31 Pass Orbs** in total. You may find more on
the ground. After saving and reloading both games, the visitor still
had six clears and the adventurer's tree had a fresh board.

## Use a Pass Power

Check your tree and choose **Receive Pass Power**. Select **Exp. Point
Power ↑**, then **Receive Power → Yes** to register it on the C-Gear.
The first level also offers **HP Restoring Power ↑**. You can register
one power at a time.

Leave by the southern pad. Save in the normal field before closing the
second game. To activate the power, turn on the C-Gear and tap the narrow
Tag Log bar near the bottom of the lower screen. Tap the triangle at the
bottom of the Tag Log. Check the cost and choose **Yes**. Exp. Point
Power ↑ costs two Pass Orbs per use and increases experience from battles
for three minutes. Tap the triangle again to check the time remaining.

The registration and remaining orbs survive a save and reload. An active
timer ends on reload. With fewer than two orbs the game still lets you
check this power, but you cannot spend it again.

## Castelia's Passerby Analytics HQ

On Castelia City's waterfront, enter **Passerby Analytics HQ** and talk
to the scientist by the central desk. After the introduction, choose
**Accept a request**. The first question asks which version is more
popular. You can start this before visiting the Entralink.

* A **Head-count survey** needs five responses for this first question.
  The game records a response when another active C-Gear appears in your
  Tag Log. The other player can be in a different city. A saved tally
  survives a reload, and the same player can be recorded again when the
  games reconnect in a fresh session.
* A **Timed survey** for this question runs for two real hours and needs
  at least one response. Reporting early shows the time remaining. Choose
  **No** when asked to cancel if you want to keep collecting responses.
  Return to the same player profile to report. Importing only the
  cartridge save into a different profile changes the console identity,
  which can restart the game's clock for this request.

Tap the pie chart in the bottom-left corner of the C-Gear for **Survey
Radar**. Choose **Check Survey Results**, then tap the button below the
chart to analyze the data. Once the request is complete, speak to the
scientist and choose **Report the result**. The first request awarded a
Great Ball and counted toward B rank with both survey methods.

## Visit Black City through the Entralink

After finishing the introductory mission, cross the bridge again. Tap
the southeastern hexagon on the map in the other player's world.
This takes you to the Entralink version of Black City. You can visit it
before finishing the story. Tap the center hexagon to return to the
island, then cross back over the bridge to your own side.

All eight destinations around the island are accessible on this visit,
including Undella Town and Lacunosa Town. Visiting these locations
through the Entralink leaves story access in your own game unchanged.

### Version limits

Both local players run Pokémon Black. Missions on another Black game
award Black Levels. White Levels and recruiting residents from White
Forest require a White partner. Black City starts with its own residents.
Their number changes as days pass. The game checks for a different city
type, an empty slot and a new resident before offering an invitation.

## Reproduce the checks

Use the muted OrbStack test runner with `BLACK_ROM` set to the English
Black cartridge and `BLACK_ORB_RUNTIME` pointing to the matching Linux
runtime. Checkpoint names below refer to private test saves under
`.build/black-full/qa/`. The runner makes an independent copy for each
player, including when a checkpoint is named twice.

The four-badge `post4` checkpoint starts outside Nimbasa's Pokémon Center
with the C-Gear off and the Entralink tutorial unfinished. The first
scenario completes the tutorial and registers Exp. Point Power.

```sh
python3 scripts/heartgold-orb/black_test.py pair:entralink:post4:post4
```

The next scenarios start from the resulting visitor and adventurer
saves, archived as `entralink-check18c` and `entralink-check18c-b`
respectively. Both C-Gears are on. The visitor has four Pass Orbs.

```sh
python3 scripts/heartgold-orb/black_test.py \
  pair:entralink_board:entralink-check18c:entralink-check18c-b \
  continue:entralink_power:entralink-check18c \
  pair:entralink_visit:entralink-check18c:entralink-check18c-b
```

The board scenario checks the five remaining missions, single-screen
touch controls, both players' saved results and the final board bonus.
For a single mission, replace `entralink_board` with `entralink_stash`,
`entralink_capture`, `entralink_item`, `entralink_battle` or
`entralink_rescue`. The power scenario spends the four orbs in two uses
across reloads and checks that the third offer only shows the status.
The visit scenario checks all eight city warps, a Black City conversation
and returning home.

For the head-count survey, use the two-badge Castelia arrival and a
four-badge Nimbasa partner with the C-Gear off.

```sh
python3 scripts/heartgold-orb/black_test.py pair:entralink_survey:castelia:post4
```

This checks the first head-count survey, one and five responses, the
leader's result, the Great Ball and the cleared request after a reload.
The alternate timed-survey branch requires `BLACK_TIMED_SURVEY=1` inside
the guest. It stops after confirming a response and the early report
prompt.
