local U = require("tests.drivers.util")
local Runtime = require("src.core.game3.runtime")
local Trainers = require("src.core.game3.scripting.trainers")
local Bridge = require("src.core.game3.battle_bridge")
local Battle = require("src.core.game3.battle")
local Engine = require("src.core.game3.battle.engine")
local Party = require("src.core.game3.party")

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  game:_handleBootAction({ action = "new_game", name = "RED" })
  U.wait(220)
  local ok, err = pcall(function()
    local session = assert(Runtime.getSession())
    Party.giveMon(session, 150, 70)
    for _, row in ipairs({ { 439, 5, 0x303788 }, { 366, 2, 0x12B188 }, { 367, 3, 0x1A7488 } }) do
      local id, slot, pid = unpack(row)
      local foe = assert(Trainers.foeFromId(id))
      assert(foe.party[slot].personality == pid, "wrong PID for trainer " .. id)
      assert(Bridge.start(nil, game, foe, { trainerId = id, headless = true, autoFight = false, fade = false }))
      local st, ad = Battle.getState(), Battle._adapter
      local before = st.player.stages.attack
      local enemy = assert(Engine.performSwitch(st, ad, "enemy", slot))
      Engine.switchInEffects(st, ad, enemy)
      assert(ad:abilityOf(enemy) == "INTIMIDATE" and st.player.stages.attack == before - 1,
        "wrong switch-in ability for trainer " .. id)
      Bridge.finishPending("win")
      print("PASS 3158 trainer " .. id .. " uses Intimidate and drops player Attack")
    end
  end)
  if not ok then print("FAIL 3158 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
