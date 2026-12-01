local U = require("tests.drivers.util")
local DIR = os.getenv("POKEPORT_SHOT_DIR") or "/tmp/game3_opponent_seen_3173"
local SHIFT = os.getenv("BSA_3173_SHIFT") == "1"

return function(game)
  local function check(ok, label)
    print((ok and "PASS " or "FAIL ") .. label)
    if not ok then love.event.quit(1) end
    return ok
  end

  for _ = 1, 600 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  if not check(game.phase == "boot" and game.boot, "boot_ready") then return end
  game:_handleBootAction({ action = "new_game", name = "RED" })
  U.wait(180)
  if not check(game.modStatus and #game.modStatus.loaded == 0, "no_mods_loaded") then return end

  local Battle = require("src.core.game3.battle")
  local Ui = require("src.core.game3.battle.ui")
  local Anim = require("src.core.game3.battle.anim")
  local Runtime = require("src.core.game3.runtime")
  local Map = require("src.core.game3.map")
  local Space = require("src.core.game3.scripting.space")
  local Flags = require("src.core.game3.scripting.flags")
  local Options = require("src.core.game3.options")
  local Party = require("src.core.game3.party")
  local Dex = require("src.core.game3.dex")
  local PartyMenu = require("src.ui.game3.party_menu")
  local Pokedex = require("src.ui.game3.pokedex")
  local PokedexData = require("src.core.game3.pokedex_data")
  local session = Runtime.getSession()
  if not check(session ~= nil, "new_game_ready") then return end
  session.party = {}
  Party.giveMon(session, 6, 60)
  Party.giveMon(session, 9, 60)
  for _, mon in ipairs(session.party) do mon.moves, mon.pp = { 53 }, { 15 } end
  Options.ensure(session).battleStyle = SHIFT and 0 or 1

  -- pokefirered/data/maps/Route3/map.json:144
  Map.load(nil, game, "FR_ROUTE_3", { x = 17, y = 5, facing = "up" })
  game.session.x, game.session.y, game.session.facing = 17, 5, "up"
  U.wait(60)
  -- pokefirered/include/constants/flags.h:1375
  Flags.setFlag(Space.store, Space.vm and Space.vm.ctx, 0x829, true)
  if not check(not Dex.isSeen(session.dex, 19) and not Dex.isSeen(session.dex, 23), "ben_species_unseen_before_battle") then return end

  local function pump(predicate, limit, fieldText)
    for i = 1, limit do
      if predicate() then return true end
      if i % 16 == 1 and (fieldText or (Ui.dialogPending() and not Anim.busy())) then
        U.tap(game, "a")
      else
        U.wait(1)
      end
    end
    return false
  end

  local function command()
    return Battle._phase == "command" and Ui._mode == "menu"
  end

  local function attack()
    Ui._pendingCommand = { kind = "move", move = 53, slot = 1, user = "player" }
    Ui._mode = "none"
  end

  if not check(pump(Battle.isActive, 1000, true), "route_3_ben_map_script_started_battle") then return end
  if not check(pump(command, 4500), "ben_command_menu") then return end
  local st = Battle.getState()
  if not check(st.trainerId == 89 and st.enemy.species == 19 and st.foeParty[2].species == 23,
      "ben_rom_party_rattata_then_ekans") then return end
  if not check(Dex.isSeen(session.dex, 19) and not Dex.isSeen(session.dex, 23), "only_rattata_seen_at_intro") then return end

  attack()
  if SHIFT then
    if not check(pump(function() return Battle._phase == "shift_prompt" and Ui.choiceActive() end, 4500),
        "shift_prompt_open") then return end
    U.tap(game, "a")
    if not check(pump(PartyMenu.isOpen, 1000), "shift_party_open") then return end
    U.wait(30)
    PartyMenu.cursor = 2
    U.tap(game, "a")
    U.wait(12)
    U.tap(game, "a")
  end
  if not check(pump(function() return command() and st.enemy.partyIndex == 2 end, 4500), "ekans_sent_out") then return end
  if SHIFT and not check(st.player.partyIndex == 2, "shift_sent_out_player_reserve") then return end
  if not check(Dex.isSeen(session.dex, 23) and not Dex.isCaught(session.dex, 23), "ekans_seen_uncaught_on_sendout") then return end

  attack()
  if not check(pump(function() return not Battle.isActive() end, 5000) and st.result == "win", "ben_defeated") then return end
  pump(function() return not (Space.vm and Space.vm:isRunning()) end, 1200, true)
  U.wait(30)
  Pokedex.show(session.dex, { session = session, mode = "kanto" })
  U.wait(24)
  for i, species in ipairs(PokedexData.getOrderList(Pokedex.currentOrder, session.dex)) do
    if species == 23 then
      Pokedex.listCursor, Pokedex.listScroll = i, math.max(0, i - 4)
      break
    end
  end
  U.tap(game, "a")
  if not check(Pokedex.screen == "data" and Pokedex.selectedSpecies == 23, "ekans_dex_row_opens") then return end
  U.wait(24)
  if not check(U.still(game, DIR .. "/3173_ekans_seen_entry.png"), "ekans_seen_entry_shot") then return end
  love.event.quit(0)
end
