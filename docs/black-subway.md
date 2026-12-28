# Battle Subway and Anville Town

Enter **Gear Station** in Nimbasa City, east of the Pokémon Center.
On your first visit, a woman at the entrance gives you the Vs. Recorder.
The station is circular. Check the signs beside the trains or the map on
each platform to find the service you want.

## Ride a Battle Train

1. Choose the **Single Train** for one-on-one battles or the **Double
   Train** for two-on-two battles. Walk to the Depot Agent beside the
   train doors. Choose **Board**.
2. Select your Pokémon in order with **Enter**, then choose **Confirm**.
   Singles uses three Pokémon, Doubles uses four. Check **Info** at the
   platform for eligibility rules. The game asks to save before boarding.
3. Each trainer occupies a separate car. Your team fights at level 50
   and is restored between battles. No experience is awarded. Use the
   **Continue** option between cars to keep the winning streak going.
4. **Record** saves a Battle Video to the Vs. Recorder. Once recorded,
   the menu for that battle no longer shows Record. Read the choices
   before selecting the next action.

### Ride the Multi Train with an in-game partner

Choose **Board** at the Multi Train, then choose **No** when asked to
connect to a friend. Enter two Pokémon and save. Your partner will ask
what kind of team to bring. Each of you controls one Pokémon at a time.
After picking a move, tap its target. Choose **Rest** between cars to
save your place. Select **Continue** at the title, then accept the Depot
Agent's offer to resume.

### Ride the Multi Train with a friend

Start [local play](black.md#two-players-on-one-mac) with **F8**. Bring both
trainers to the Multi Train platform and talk to the Depot Agent on each
game. Choose **Board**, then **Yes** to connect to a friend. Enter two
Pokémon per player and confirm. Use **Infrared and DS Wireless** on both
games and save when prompted.

Press **F8** to switch between trainers. Each player selects a move and a
target. The turn runs after both have sent their choices. After a win,
each trainer can save a Battle Video. Choose the same next action on both
games. When retiring, wait for both trainers to return to the platform
and finish saving before closing Player 2.

### After seven wins

The conductor offers to save a Battle Video of the final battle. Your
first set of seven Single Train wins earns **3 BP**. Wait for the game
to save the record. At the rest stop you can talk to other passengers,
then speak to the Depot Agent by the train. Choose **Continue Challenge**
or **Return to Nimbasa City**. Returning here preserves your seven wins.

At the Single Train platform's **Exchange Service Corner**, the attendant
on the left sells TMs. The attendant on the right sells items, including
Protein for 1 BP. Talk to the boarding agent to check your current streak.

### Unlock the Super Single Train

Finish the main story and defeat Subway Boss Ingo on the 21st Single
Train battle **on the same save**. Winning at the Subway before the end
of the story leaves the Super Single platform closed for now. A different
save with the story complete still needs its own victory over Ingo.

After winning, speak to the agent on the Super Single platform and
choose **Board**. The tested lineup was Raikou, Suicune and Emboar.
To test the boss again, use **Rest** after 20 wins and keep a copy of
that cartridge save before continuing.

### Unlock Super Double and Super Multi

On the Hall of Fame save, beat Emmet on the 21st Double battle to open
Super Double. The winning order was Emboar, Thundurus, Suicune and Raikou.

Choose **Multi Train** with Hilda and **Attack**. The tested pair was
Emboar and Suicune. Hilda used Bisharp and Cryogonal against the bosses.
Their victory over Ingo and Emmet unlocked Super Multi. The partners'
teams can change on a new challenge. Each boss win awarded 10 BP.

### Take a break

After a win, choose **Rest** and answer **Yes** to save and quit. Wait
for the opening sequence to return. Choose **Continue** on the title
screen and answer **Yes** when the Depot Agent offers to resume the
challenge. This works with the C-Gear off.

**Retire** ends a challenge. Use **Rest** if you intend to resume.
Avoid closing the game during a battle or while saving.

## Visit Anville Town

Take the **Anville Town** train from Gear Station. This service is
available without starting a challenge. Speak to the agent beside the
train to board. At the destination, head north from the platform to the
bridge. Speak to the musician, then cross the bridge to the east. Visit
the southeastern house and talk to the Depot Agent inside to receive a
Rare Candy from lost and found on your first visit.

To leave, return to the train on the southwest side of town and talk
to the Depot Agent. The return trip takes you back to the same platform
in Nimbasa.

See the [Black guide](black.md) for keyboard controls and saves.

## Reproduce the checks

Run the command-line checks in a [muted OrbStack guest](black-testing.md#running-tests).
They read the game screens and send button or stylus input. Use separate
copies of the specified checkpoints. The game saves automatically during
a challenge.

Set `POKEPORT_BLACK_RUNTIME` to the absolute directory containing
`black-core` and the matching client library. Provide `BLACK_ROM` if
this is the first extraction. Put a copy of the test save in
`.build/black-full/qa/subway-anville/saves/pokeblack.sav`. From the
repository root run

```sh
export POKEPORT_BACKGROUND=1 SDL_AUDIODRIVER=dummy ALSOFT_DRIVERS=null
export BLACK_CONTINUE=1
luajit tests/black/play.lua subway-anville tests/black/subway_anville.lua
```

For each other check, change the scenario file and use a new profile
whose name starts with `subway-`. The runner writes its input log
inside that profile. Screenshots require an explicit capture request.

* `subway_anville.lua` uses the four-badge Nimbasa checkpoint before the
  first station visit and before the Rare Candy pickup.
* `subway_rest.lua` starts with the five-badge Mistralton team, Emboar in
  the lead and Ducklett with Fly in slot five. It wins the first battle,
  rests and resumes through the title menu.
* `subway_team.lua` takes a separate copy of the Nimbasa checkpoint with
  four party members and the local Raikou and Suicune cards unclaimed.
  It collects both through the Pokémon Center, then saves in Gear Station.
* `subway_set.lua` uses a copy of that station save. It enters Suicune,
  Raikou and Pignite, plays seven Singles, saves the Battle Video, earns
  3 BP, returns to Nimbasa and exchanges 1 BP for Protein. It checks the
  streak after reloading the save.
* `subway_double.lua` uses another copy of that station save. It adds
  Pansage to the lineup and checks both first-turn attacks and targets.

Opponent lineups and battle outcomes vary. A lost battle ends a streak.
Use a fresh checkpoint for a new attempt.
