local U = require("tests.drivers.util")
local DIR = os.getenv("POKEPORT_SHOT_DIR") or "/tmp/game3_substitute_secondary_3169"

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

  local Runtime = require("src.core.game3.runtime")
  local Party = require("src.core.game3.party")
  local Bridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Ui = require("src.core.game3.battle.ui")
  local Anim = require("src.core.game3.battle.anim")
  local Message = require("src.ui.game3.message")
  local session = Runtime.getSession()
  if not check(session ~= nil, "new_game_ready") then return end
  session.party = {}
  Party.giveMon(session, 74, 20)
  session.party[1].moves, session.party[1].pp = { 150, 317 }, { 40, 10 }
  if not check(Bridge.startWild(Runtime._mod, game, { species = 19, level = 20 }, { fade = false }),
      "controlled_wild_battle_started") then return end

  local function command()
    return Battle._phase == "command" and Ui._mode == "menu"
  end

  local function pump(predicate)
    for i = 1, 4500 do
      if predicate() then return true end
      if i % 16 == 1 and Ui.dialogPending() and not Anim.busy() then U.tap(game, "a") else U.wait(1) end
    end
    return false
  end

  local function move(id, slot)
    Ui._pendingCommand = { kind = "move", move = id, slot = slot, user = "player" }
    Ui._mode = "none"
  end

  if not check(pump(command), "initial_command_menu") then return end
  local st = Battle.getState()
  st.rng = function(lo, hi)
    if lo == 0 and hi == 15 then return 1 end
    return hi <= 100 and lo or hi
  end
  st.enemy.mon.moves, st.enemy.mon.pp = { 164 }, { 10 }
  move(150, 1)
  if not check(pump(command) and (st.enemy.substituteHP or 0) > 0 and Anim.present("enemy").substitute,
      "opponent_substitute_visible") then return end

  st.enemy.mon.moves, st.enemy.mon.pp = { 150 }, { 40 }
  local hp = st.enemy.mon.hp
  move(317, 2)
  if not check(pump(function()
    local page = Message.currentPage()
    return type(page) == "string" and Message.isWaiting() and page:lower():find("faded", 1, true) ~= nil
  end), "rock_tomb_shows_substitute_fade_message") then return end
  if not check(st.enemy.substituteHP == 0 and st.enemy.mon.hp == hp and not Anim.present("enemy").substitute,
      "rock_tomb_breaks_only_the_doll") then return end
  if not check(st.enemy.stages.speed == 0, "rock_tomb_break_preserves_speed") then return end
  if not check(U.still(game, DIR .. "/3169_rock_tomb_substitute_faded.png"), "substitute_fade_shot") then return end

  if not check(pump(command), "command_after_doll_break") then return end
  move(317, 2)
  if not check(pump(command) and st.enemy.mon.hp < hp and st.enemy.stages.speed == -1,
      "next_rock_tomb_hits_body_and_lowers_speed") then return end
  love.event.quit(0)
end
