-- Hand-ported from pret/pokeyellow scripts/OaksLab.asm.
-- Yellow: one Eevee ball on the table.  Rival snatches it; Oak then
-- gives the player the wild Pikachu he caught earlier (STARTER_PIKACHU).
-- Object indices differ from Red (no Charmander/Squirtle/Bulbasaur balls):
--   1 RIVAL (4,3), 2 EEVEE_POKE_BALL (7,3), 3 OAK1 (5,2),
--   4-5 POKEDEX (2,1)/(3,1), 6 OAK2 (door), 7 GIRL, 8-9 SCIENTIST.
--
-- wRivalStarter rides in save.rivalStarter (RIVAL_STARTER_* 1 JOLTEON /
-- 2 FLAREON / 3 VAPOREON): JOLTEON baseline at the snatch
-- (OaksLabRivalTakesPokeballScript), FLAREON on a lab win / VAPOREON on
-- a lab loss (OaksLabRivalEndBattleScript), and Route 22's first battle
-- upgrades FLAREON back to JOLTEON (Route22Rival1AfterBattleScript).

local Sound = require("src.core.Sound")

local OAK1 = 3
local RIVAL = 1
-- pokeyellow engine/overworld/movement.asm:871
local FAST = { stepFrames = 16 }

-- engine/overworld/pathfinding.asm:36-70 (FindPathToPlayer): step whichever
local function findPathRows(rows, objIndex, sx, sy, tx, ty)
  local rx, ry = math.abs(tx - sx), math.abs(ty - sy)
  local xdir = tx < sx and "left" or "right"
  local ydir = ty < sy and "up" or "down"
  local last, count = nil, 0
  local function flush()
    if count > 0 then
      rows[#rows + 1] = { "move_npc", objIndex, last, count }
    end
    last, count = nil, 0
  end
  while rx > 0 or ry > 0 do
    local dir
    if rx >= ry then dir, rx = xdir, rx - 1 else dir, ry = ydir, ry - 1 end
    if dir ~= last then flush() end
    last, count = dir, count + 1
  end
  flush()
end

return {
  talk = {
    TEXT_OAKSLAB_OAK1 = {
      { "face_player" },
      -- Yellow's OaksLabOak1Text leads with the dex-rating branch: once
      -- EVENT_PALLET_AFTER_GETTING_POKEBALLS is set (converted saves) or
      -- 2+ species are owned, Oak asks how the Pokédex is coming and
      -- rates it (predef DisplayDexRating)
      { "check_flag", "EVENT_PALLET_AFTER_GETTING_POKEBALLS" },
      { "jump_if_true", "dex_rating" },
      { "check_dex_owned", 2 },
      { "jump_if_true", "dex_rating" },
      { "check_item", "POKE_BALL" },
      { "jump_if_true", "come_see" },
      { "check_flag", "EVENT_BEAT_ROUTE22_RIVAL_1ST_BATTLE" },
      { "jump_if_true", "give_balls" },
      { "check_flag", "EVENT_GOT_POKEDEX" },
      { "jump_if_true", "around_world" },
      { "check_flag", "EVENT_BATTLED_RIVAL_IN_OAKS_LAB" },
      { "jump_if_false", "pre_lab_battle" },
      { "check_item", "OAKS_PARCEL" },
      { "jump_if_false", "raise_young" },
      -- .DeliverParcelText: parcel handover, then the Pokédex scene
      -- (OaksLabRivalArrivesAtOaksRequestScript -> OakGivesPokedexScript)
      { "text_sound", "Get_Key_Item" },
      { "show_text", "_OaksLabOak1DeliverParcelText" },
      { "show_text", "_OaksLabOak1ParcelThanksText" },
      { "take_item", "OAKS_PARCEL", 1 },
      { "stop_music" },
      { "play_music", "Music_MeetRival", { start = "rival" } }, -- pokeyellow scripts/OaksLab.asm:502
      { "show_text", "_OaksLabRivalGrampsText" },
      -- callfar OaksLabPikachuMovementScript, before ShowObject (#1021)
      { "pikachu_make_way" },
      { "show_object", "OAKS_LAB", "OAKSLAB_RIVAL" },
      { "place_npc", RIVAL, 4, 7, "up" },
      { "move_npc_to", RIVAL, 4, 3 },
      { "play_music", "Music_OaksLab" },
      { "face_object", RIVAL, "up" },
      { "face_object", OAK1, "down" },
      -- Yellow opens with the rival bragging, not Red's "what did you
      -- call me for" (OaksLabOakGivesPokedexScript text order)
      { "show_text", "_OaksLabRivalMyPokemonHasGrownStrongerText" },
      { "face_object", RIVAL, "up" },
      { "face_object", OAK1, "down" },
      { "show_text", "_OaksLabOakIHaveARequestText" },
      { "face_object", RIVAL, "up" },
      { "face_object", OAK1, "down" },
      { "show_text", "_OaksLabOakMyInventionPokedexText" },
      { "text_sound", "Get_Key_Item" },
      { "show_text", "_OaksLabOakGotPokedexText" },
      { "hide_object", "OAKS_LAB", "OAKSLAB_POKEDEX1" },
      { "hide_object", "OAKS_LAB", "OAKSLAB_POKEDEX2" },
      { "face_object", RIVAL, "up" },
      { "face_object", OAK1, "down" },
      { "show_text", "_OaksLabOakThatWasMyDreamText" },
      { "face_object", RIVAL, "right" },
      { "show_text", "_OaksLabRivalLeaveItAllToMeText" },
      { "set_flag", "EVENT_GOT_POKEDEX" },
      { "set_flag", "EVENT_OAK_GOT_PARCEL" },
      -- OaksLabOakGivesPokedexScript: HideObject TOGGLE_LYING_OLD_MAN /
      -- ShowObject TOGGLE_OLD_MAN_2 -- Yellow's tutorial old man stands
      -- on the sleeper's cell (18,9); the Red/Blue walker OLD_MAN at
      -- (17,5) never appears in Yellow (#617)
      { "hide_object", "VIRIDIAN_CITY", "VIRIDIANCITY_OLD_MAN_SLEEPY" },
      { "show_object", "VIRIDIAN_CITY", "VIRIDIANCITY_OLD_MAN2" },
      { "stop_music" },
      { "play_music", "Music_MeetRival", { start = "rival" } }, -- pokeyellow scripts/OaksLab.asm:605
      { "move_npc_to", RIVAL, 4, 7 },
      { "hide_object", "OAKS_LAB", "OAKSLAB_RIVAL" },
      { "play_music", "Music_OaksLab" },
      { "set_flag", "EVENT_1ST_ROUTE22_RIVAL_BATTLE" },
      { "clear_flag", "EVENT_2ND_ROUTE22_RIVAL_BATTLE" },
      { "set_flag", "EVENT_ROUTE22_RIVAL_WANTS_BATTLE" },
      { "show_object", "ROUTE_22", "ROUTE22_RIVAL1" },
      { "jump", "end" },

      { "label", "raise_young" },
      -- Yellow: talk-to-it (starter Pikachu) instead of Red raise-young line.
      { "show_text", "_OaksLabOak1YouShouldTalkToIt" },
      { "jump", "end" },

      { "label", "pre_lab_battle" },
      { "check_flag", "EVENT_GOT_STARTER" },
      { "jump_if_true", "can_fight" },
      { "show_text", "_OaksLabOak1GoAheadItsYours" },
      { "jump", "end" },
      { "label", "can_fight" },
      { "show_text", "_OaksLabOak1YourPokemonCanFightText" },
      { "jump", "end" },

      { "label", "around_world" },
      { "show_text", "_OaksLabOak1PokemonAroundTheWorldText" },
      { "jump", "end" },

      { "label", "give_balls" },
      { "check_flag", "EVENT_GOT_POKEBALLS_FROM_OAK" },
      { "jump_if_true", "come_see" },
      { "set_flag", "EVENT_GOT_POKEBALLS_FROM_OAK" },
      { "give_item", "POKE_BALL", 5, false, false },
      { "text_sound", "Get_Key_Item" },
      { "show_text", "_OaksLabOak1ReceivedPokeballsText" },
      { "show_text", "_OaksLabGivePokeballsExplanationText" },
      { "jump", "end" },

      { "label", "come_see" },
      { "show_text", "_OaksLabOak1ComeSeeMeSometimesText" },
      { "jump", "end" },

      { "label", "dex_rating" },
      { "show_text", "_OaksLabOak1HowIsYourPokedexComingText" },
      { "dex_rating" },
    },

    -- OaksLabEeveePokeBallText / OaksLabRivalExclamationScript ->
    -- OaksLabChoseStarterScript..OaksLabPlayerReceivesPikachuScript:
    -- before Oak's choose speech the ball is just flavor; after it, the
    -- rival "!"s, shoves the player off the table, snatches the ball,
    -- then the player is walked over to Oak and handed Pikachu.
    TEXT_OAKSLAB_EEVEE_POKE_BALL = function(game, ow, npc, done)
      local flags = game.save.flags
      if flags.EVENT_GOT_STARTER then
        done()
        return
      end
      if not flags.EVENT_OAK_ASKED_TO_CHOOSE_MON then
        ow.runner:run({
          { "show_text", "_OaksLabThatsAPokeball" },
        }, { onDone = done })
        return
      end
      local px, py = ow.player.cellX, ow.player.cellY
      local rows = {
        -- OaksLabRivalExclamationScript: "!" over the rival
        { "emote", RIVAL, "shock" },
      }
      -- pokeyellow scripts/OaksLab.asm:211-216
      rows[#rows + 1] = { "walk_npc", RIVAL, { "down" } }
      if py == 4 then
        rows[#rows + 1] = { "walk_npc", RIVAL, { "right", "right" }, FAST }
        -- pokeyellow scripts/OaksLab.asm:245-259
        rows[#rows + 1] = { "walk_npc", RIVAL, { "right" },
          { wait = false, stepFrames = FAST.stepFrames } }
        rows[#rows + 1] = { "face_player_dir", "left" }
        rows[#rows + 1] = { "move_player", "right", 2 }
        rows[#rows + 1] = { "wait", 20 }
      else
        rows[#rows + 1] = { "walk_npc", RIVAL, { "right", "right", "right" }, FAST }
      end
      rows[#rows + 1] = { "face_object", RIVAL, "up" }
      rows[#rows + 1] = { "hide_object", "OAKS_LAB", "OAKSLAB_EEVEE_POKE_BALL" }
      -- rival starter baseline (RIVAL_STARTER_JOLTEON) at snatch time
      rows[#rows + 1] = { "set_field", "rivalStarter", 1 }
      rows[#rows + 1] = { "show_text", "_OaksLabRivalTakesText1" }
      rows[#rows + 1] = { "text_sound", "Get_Key_Item" }
      rows[#rows + 1] = { "show_text", "_OaksLabRivalTakesText2" }
      rows[#rows + 1] = { "show_text", "_OaksLabRivalTakesText3" }
      rows[#rows + 1] = { "show_text", "_OaksLabRivalTakesText4" }
      rows[#rows + 1] = { "show_text", "_OaksLabRivalTakesText5" }
      -- OaksLabRLE_PlayerWalksToOak: the simulated-joypad buffer plays
      -- its RLE list BACKWARDS (StartSimulatingJoypadStates consumes
      -- from wSimulatedJoypadStatesEnd), so the real order is LEFT 1,
      -- DOWN 1, LEFT 3, UP 2 -- from the shove spot (9,4) the player
      -- rounds the BOTTOM of the table to (5,3), directly below Oak
      if py == 4 then
        rows[#rows + 1] = { "walk_npc", "player",
          { "left", "down", "left", "left", "left", "up", "up" } }
      else
        rows[#rows + 1] = { "walk_npc", "player", { "left" } }
      end
      rows[#rows + 1] = { "face_player_dir", "up" }
      rows[#rows + 1] = { "face_object", OAK1, "down" }
      -- OaksLabPlayerReceivedMonText clears wMonDataLocation, so AskName runs (#1013)
      rows[#rows + 1] = { "show_text", "_OaksLabOakGivesText" }
      rows[#rows + 1] = { "text_sound", "Get_Key_Item" }
      local partner = require("src.world.Partner").species(game.save, game)
      rows[#rows + 1] = { "show_text", "_OaksLabReceivedText", { RAM = partner } }
      rows[#rows + 1] = { "give_pokemon", partner, 5 }
      rows[#rows + 1] = { "set_catch_rate", 1, 0xA3 }
      -- DisablePikachuOverworldSpriteDrawing keeps it in the ball (#1009)
      rows[#rows + 1] = { "set_field", "pikachuInBall", true }
      rows[#rows + 1] = { "set_flag", "EVENT_GOT_STARTER" }
      rows[#rows + 1] = { "set_flag", "EVENT_CHOSE_PIKACHU" }
      ow.runner:run(rows, { npc = npc, onDone = done,
        checkpointOnDone = "release_npc" })
    end,

    -- pokeyellow scripts/OaksLab.asm:750-767
    TEXT_OAKSLAB_RIVAL = {
      { "face_player" },
      { "check_flag", "EVENT_FOLLOWED_OAK_INTO_LAB_2" },
      { "jump_if_false", "gramps_gone" },
      { "check_flag", "EVENT_GOT_STARTER" },
      { "jump_if_true", "after_choose" },
      { "show_text", "_OaksLabRivalIllGetABetterPokemonThanYou" },
      { "jump", "end" },

      { "label", "after_choose" },
      { "show_text", "_OaksLabRivalMyPokemonLooksStrongerText" },
      { "jump", "end" },

      { "label", "gramps_gone" },
      { "show_text", "_OaksLabRivalGrampsIsntAroundText" },
    },
  },

  onEnter = function(game, ow)
    local flags = game.save.flags or {}
    if flags.EVENT_GOT_STARTER and not flags.EVENT_BATTLED_RIVAL_IN_OAKS_LAB then
      local rival = ow:npcByIndex(RIVAL)
      if rival then
        rival.cellX, rival.cellY = 7, 4
        rival.px, rival.py = 7 * 16, 4 * 16
      end
    end
    local Commands = require("src.script.Commands")
    local ctx = { save = game.save, game = game, overworld = ow }
    local function setVisible(name, visible)
      local t = game.save.objectToggles and game.save.objectToggles.OAKS_LAB
      if t and t[name] == visible then return end
      if visible then
        Commands.show_object(ctx, "OAKS_LAB", name)
      else
        Commands.hide_object(ctx, "OAKS_LAB", name)
      end
    end
    if flags.EVENT_FOLLOWED_OAK_INTO_LAB then
      -- pokeyellow scripts/OaksLab.asm:77
      setVisible("OAKSLAB_OAK2", false)
      -- pokeyellow scripts/OaksLab.asm:80
      setVisible("OAKSLAB_OAK1", true)
    end
    if flags.EVENT_GOT_STARTER then
      -- pokeyellow scripts/OaksLab.asm:224
      setVisible("OAKSLAB_EEVEE_POKE_BALL", false)
    end
    local scripted = ow and ow.runner and ow.runner:isRunning()
    if (flags.EVENT_BATTLED_RIVAL_IN_OAKS_LAB or flags.EVENT_GOT_POKEDEX)
       and not scripted then
      -- pokeyellow scripts/OaksLab.asm:446, :622
      setVisible("OAKSLAB_RIVAL", false)
    end
    if flags.EVENT_GOT_POKEDEX then
      -- pokeyellow scripts/OaksLab.asm:570-573
      setVisible("OAKSLAB_POKEDEX1", false)
      setVisible("OAKSLAB_POKEDEX2", false)
    end
  end,

  onStep = function(game, ow, x, y)
    local flags = game.save.flags
    -- OaksLabPlayerDontGoAwayScript: y==6 without the starter walks the
    -- player back up a tile
    if flags.EVENT_FOLLOWED_OAK_INTO_LAB and not flags.EVENT_GOT_STARTER
       and y >= 6 then
      ow.runner:run({
        { "face_object", OAK1, "down" },
        { "face_object", RIVAL, "down" },
        { "show_text", "_OaksLabOakDontGoAwayYetText" },
        { "move_player", "up", 1 },
      }, {})
      return true
    end
    -- OaksLabRivalChallengesPlayerScript..OaksLabPikachuDislikesPokeballsScript:
    -- heading for the door with Pikachu starts the rival battle, his
    -- exit walk, then Pikachu pops out of its ball.
    if flags.EVENT_GOT_STARTER and not flags.EVENT_BATTLED_RIVAL_IN_OAKS_LAB
       and y >= 6 then
      local rival = ow:npcByIndex(RIVAL)
      if not rival then return false end
      local rows = {
        { "face_object", RIVAL, "down" },  -- pokeyellow scripts/OaksLab.asm:311-315
        { "face_player_dir", "up" },
        { "stop_music" },
        { "play_music", "Music_MeetRival" },
        { "show_text", "_OaksLabRivalIllTakeYouOnText" },
      }
      -- FindPathToPlayer with the Y distance decremented: the rival
      -- stops one tile above the player
      local target
      for _, c in ipairs({ { x, y - 1 }, { x - 1, y }, { x + 1, y },
                           { x, y + 1 } }) do
        if ow.map:inBounds(c[1], c[2]) and ow.map:isWalkableCell(c[1], c[2]) then
          target = c
          break
        end
      end
      if target then
        if type(rival.cellX) == "number" and type(rival.cellY) == "number" then
          findPathRows(rows, RIVAL, rival.cellX, rival.cellY,
                       target[1], target[2])
        else
          table.insert(rows, { "move_npc_to", RIVAL, target[1], target[2] })
        end
      end
      table.insert(rows, { "face_object", RIVAL,
                           target and target[2] < y and "down"
                           or target and target[2] > y and "up"
                           or target and target[1] < x and "right" or "left" })
      -- pokeyellow scripts/OaksLab.asm:352-354
      table.insert(rows, { "save_end_battle_text", "_OaksLabRivalIPickedTheWrongPokemonText" })
      table.insert(rows, { "start_battle", "trainer", "OPP_RIVAL1", 1 })
      table.insert(rows, { "heal_party" })
      table.insert(rows, { "set_flag", "EVENT_BATTLED_RIVAL_IN_OAKS_LAB" })
      -- OaksLabRivalEndBattleScript: his Eevee's future evolution is
      -- decided here -- FLAREON if the player won, VAPOREON otherwise
      table.insert(rows, { "check_battle_result", "win" })
      table.insert(rows, { "jump_if_false", "lost_lab" })
      table.insert(rows, { "set_field", "rivalStarter", 2 })
      table.insert(rows, { "jump", "exit" })
      table.insert(rows, { "label", "lost_lab" })
      table.insert(rows, { "set_field", "rivalStarter", 3 })
      table.insert(rows, { "label", "exit" })
      -- OaksLabRivalStartsExitScript: parting shot, rival exit fanfare, then
      -- walk out past the player (#683).
      table.insert(rows, { "wait", 20 })
      table.insert(rows, { "show_text", "_OaksLabRivalSmellYouLaterText" })
      table.insert(rows, { "stop_music" })
      table.insert(rows, { "play_music", "Music_MeetRival", { start = "rival" } })
      -- pokeyellow scripts/OaksLab.asm:411-436 sidestep out of the player's
      local side = x == 4 and "right" or "left"
      table.insert(rows, { "move_npc", RIVAL, side, 1 })
      table.insert(rows, { "move_npc", RIVAL, "down", 1 })
      table.insert(rows, { "face_player_dir", side })
      -- pokeyellow scripts/OaksLab.asm:431
      table.insert(rows, { "walk_npc", RIVAL, { "down" }, FAST })
      table.insert(rows, { "face_player_dir", "down" })
      table.insert(rows, { "walk_npc", RIVAL, { "down", "down", "down", "down" }, FAST })
      table.insert(rows, { "hide_object", "OAKS_LAB", "OAKSLAB_RIVAL" })
      table.insert(rows, { "play_music", "Music_OaksLab" })
      -- OaksLabPikachuEscapesPokeballScript: the follower reaches the map (#1009)
      table.insert(rows, { "face_player_dir", "up" })
      table.insert(rows, { "set_field", "pikachuInBall", false })
      -- pokeyellow scripts/OaksLab.asm:1094
      table.insert(rows, { "show_text", "_OaksLabPikachuDislikesPokeballsText1", false,
        { preSound = function() return Sound.playPikaCry(game.data, 2) end } })
      -- pokeyellow scripts/OaksLab.asm:478
      table.insert(rows, { "spawn_pikachu_follower" })
      table.insert(rows, { "show_text", "_OaksLabPikachuDislikesPokeballsText2" })
      ow.runner:run(rows, { npc = rival })
      return true
    end
    return false
  end,
}
