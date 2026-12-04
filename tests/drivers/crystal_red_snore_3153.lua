local Ai = require("src.battle.gen2.Ai")
local Battle = require("src.battle.gen2.Battle")
local Mon = require("src.battle.gen2.Mon")
local Trainers = require("src.world.gen2.Trainers")

return function(game)
  local ok, err = pcall(function()
    local data = game.data
    local class = assert(data.gen2Trainers.classes.RED)
    local red = assert(Trainers.lookup(data.gen2Trainers, class.index, 1))
    local snorlax
    for _, mon in ipairs(Trainers.party(data, red)) do
      if mon.species == "SNORLAX" then snorlax = mon end
    end
    assert(snorlax, "Red's Snorlax missing")
    local player = assert(Mon.new(data, "PIKACHU", 75))
    player.status, player.statusTurns = "sleep", 2
    local battle = Battle.new({ data = data, party = { player },
      trainer = { party = { snorlax }, attributes = red.attributes },
      random = function() return 0 end })
    local choose, context = Ai.choose
    Ai.choose = function(ctx)
      context = ctx
      return choose(ctx)
    end
    local scored, move = pcall(battle.vanillaEnemyMove, battle)
    Ai.choose = choose
    assert(scored and move, tostring(move))
    assert(move ~= "SNORE", "awake Snorlax picked Snore")
    local snoreSlot
    for i, candidate in ipairs(context.moves) do
      if candidate.id == "SNORE" then snoreSlot = i end
    end
    assert(snoreSlot, "Snore missing from Red's moves")
    context.flags = Ai.FLAGS.BASIC
    local _, awake = choose(context)
    assert(awake[snoreSlot] > Ai.BASE_SCORE, "awake Snorlax's Snore was not discouraged")
    print("PASS 3153 awake Snorlax rejects Snore against a sleeping player")
    snorlax.status, snorlax.statusTurns = "sleep", 3
    context.smart = battle:smartAiState()
    local _, asleep = choose(context)
    assert(asleep[snoreSlot] == Ai.BASE_SCORE, "sleeping Snorlax's Snore was discouraged")
    print("PASS 3153 sleeping Snorlax's Snore is not treated as redundant")
  end)
  if not ok then print("FAIL 3153 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
