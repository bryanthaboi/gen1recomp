-- battle.trainer_ball: a mod can open a Gen 2 TRAINER battle to balls, and a
-- catch takes the mon away from the trainer instead of ending the battle.
--
--   luajit tests/gen2_trainer_ball_steal_test.lua
--
-- Vanilla never gets past UseBallInTrainerBattle (item_effects.asm:2579), so
-- the default must stay the block.  With the hook on, the catch tail
-- (pushCaught) keeps the #DEX / party / box / nickname steps of a wild catch
-- but queues `steal-resume`, and Battle:stealEnemy plays the trainer's side:
-- the slot becomes a 0 HP husk and the next mon comes in, or the trainer is
-- beaten -- the same thing an enemy faint leads to.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local S = require("tests.harness").suite("gen2 trainer ball steal")
local check, eq = S.check, S.eq
local Battle = require("src.battle.gen2.Battle")
local UI = require("src.ui.gen2.BattleState")
local Runtime = require("src.mods.Runtime")
local Hooks = require("src.mods.Hooks")
local Events = require("src.mods.Events")

-- ---- Battle:stealEnemy -----------------------------------------------------
local function battleStub(enemyParty)
  local st = setmetatable({
    events = {},
    data = { text = require("tests.fixture_data.gen2_rom_text_s7_a").text() },
    player = { species = "TOTODILE", hp = 30, level = 20 },
    party = {},
    enemyParty = enemyParty,
    enemy = enemyParty[1],
    enemyIndex = 1,
    playerIndex = 1,
    participants = {},
    trainer = { name = "FALKNER" },
    save = { player = { name = "GOLD", money = 0 } },
    replaced = {},
    winLoss = {},
    prizes = 0,
  }, { __index = Battle })
  st.party[1] = st.player
  st.forcedReplacement = function(self, side, index)
    self.replaced[#self.replaced + 1] = { side = side, index = index }
    self.enemy = self.enemyParty[index]
    self.enemyIndex = index
    return true
  end
  st.printWinLossText = function(self, r) self.winLoss[#self.winLoss + 1] = r end
  st.awardPrizeMoney = function(self) self.prizes = self.prizes + 1 end
  st.pinIdentity = function() end
  st.untransform = function() end
  st.monName = function(_, m) return m.species end
  return st
end

local function kinds(events)
  local out = {}
  for _, e in ipairs(events) do out[#out + 1] = e.kind end
  return table.concat(out, ",")
end

do
  local pidgey = { species = "PIDGEY", hp = 30, maxHp = 30, level = 9 }
  local pidgeotto = { species = "PIDGEOTTO", hp = 40, maxHp = 40, level = 13 }
  local b = battleStub({ pidgey, pidgeotto })
  local events = b:stealEnemy(pidgey)
  local husk = b.enemyParty[1]
  check(husk ~= pidgey, "the roster slot no longer holds the caught mon")
  eq(husk.hp, 0, "the slot is a husk at 0 HP")
  eq(husk.level, 9, "the husk keeps the level the prize reads")
  eq(husk.stolen, true, "the husk is marked stolen")
  eq(pidgey.hp, 30, "the player's new mon keeps its HP")
  eq(#b.replaced, 1, "the trainer sends the next mon")
  eq(b.replaced[1] and b.replaced[1].index, 2, "the next HEALTHY mon")
  eq(b.enemy, pidgeotto, "the next mon is the active enemy")
  check(not b.over, "the battle goes on")
  check(not kinds(events):find("faint"), "no faint line for a caught mon")
  -- resolveFaints must not announce the husk later either
  b.enemy = husk
  b.replaced = {}
  check(b.enemyFaintAnnounced == husk, "the husk counts as already announced")
end

do
  local onix = { species = "ONIX", hp = 50, maxHp = 50, level = 14 }
  local b = battleStub({ { species = "GEODUDE", hp = 0, level = 12 }, onix })
  b.enemy, b.enemyIndex = onix, 2
  local events = b:stealEnemy(onix)
  eq(b.over, true, "the last mon taken: the battle is over")
  eq(b.outcome, "win", "and it is a WIN (the trainer is beaten)")
  eq(b.winLoss[1], "win", "the trainer's win text is printed")
  eq(b.prizes, 1, "prize money is paid")
  check(kinds(events):find("message"), "EnemyWasDefeated is shown")
  eq(#b.replaced, 0, "nobody is sent out")
end

do
  -- Battle:caught is keyed on the mon: a second steal in the same battle
  -- still runs the reload / catch_exp step.
  local b = battleStub({ { species = "A", hp = 1 }, { species = "B", hp = 1 } })
  local reloads = 0
  b.untransform = function() reloads = reloads + 1 end
  b:caught(b.enemyParty[1])
  b:caught(b.enemyParty[1])
  b:caught(b.enemyParty[2])
  eq(reloads, 2, "caught runs once per mon, not once per battle")
end

-- ---- the screen: battle.trainer_ball -------------------------------------
local function screen(battle)
  return setmetatable({
    battle = battle, queue = {}, picHidden = { player = false, enemy = false },
    game = { data = { text = require("tests.gen2_capture_text_fixture")(),
      items = { POKE_BALL = { pocket = "BALL", name = "POKE BALL" } } } },
  }, { __index = UI })
end

do
  local s = screen({ wild = false, trainer = { name = "FALKNER" }, enemy = {} })
  eq(s:trainerBallAllowed("POKE_BALL"), false, "no subscriber: the vanilla block")
  local blocked = 0
  s.throwBallAtTrainer = function() blocked = blocked + 1 end
  s:useItemBody("POKE_BALL")
  eq(blocked, 1, "no subscriber: the ball goes to UseBallInTrainerBattle")
end

do
  local savedEvents, savedHooks = Runtime.events, Runtime.hooks
  local hooks = Hooks.new()
  Runtime.install(Events.new(), hooks)
  local seen
  local unsub = hooks:wrap("battle.trainer_ball", function(_next, ctx)
    seen = ctx
    return true
  end)
  local trainer = { name = "FALKNER" }
  local mon = { species = "PIDGEY" }
  local s = screen({ wild = false, trainer = trainer, enemy = mon })
  eq(s:trainerBallAllowed("ULTRA_BALL"), true, "a subscriber can allow the ball")
  eq(seen and seen.ball, "ULTRA_BALL", "ctx.ball")
  eq(seen and seen.mon, mon, "ctx.mon is the trainer's active mon")
  eq(seen and seen.trainer, trainer, "ctx.trainer")
  local link = screen({ wild = false, trainer = trainer, enemy = mon, linkBattle = true })
  eq(link:trainerBallAllowed("POKE_BALL"), false, "never in a link battle")
  local tower = screen({ wild = false, trainer = trainer, enemy = mon,
    inBattleTowerBattle = true })
  eq(tower:trainerBallAllowed("POKE_BALL"), false, "never in the Battle Tower")

  -- pushCaught's stolen arm: the mon is the player's, the battle is not over
  local caughtEv
  local events = Events.new()
  Runtime.install(events, hooks)
  events:on("pokemon.caught", function(ev) caughtEv = ev end)
  local save = { player = { name = "GOLD", id = 1 }, party = {},
    pokedex = { seen = {}, caught = {} } }
  local b = { wild = false, trainer = trainer, enemy = mon }
  local s2 = screen(b)
  s2.save = save
  s2.hasPokedex = function() return false end
  s2.stampCaughtData = function() end
  s2:pushCaught(mon, "POKE_BALL", true)
  check(not b.over, "a steal does not end the battle")
  check(b.outcome ~= "caught", "and does not mark it caught")
  eq(save.party[1], mon, "the mon joins the party")
  eq(save.pokedex.caught.PIDGEY, true, "and the #DEX")
  local last = s2.queue[#s2.queue]
  eq(last and last.kind, "steal-resume", "the queue ends in steal-resume")
  local clears = 0
  for _, e in ipairs(s2.queue) do
    if e.kind == "capture-clear" then clears = clears + 1 end
  end
  eq(clears, 0, "no capture-clear (that closes the battle screen)")
  eq(caughtEv and caughtEv.stolen, true, "pokemon.caught says stolen")
  eq(caughtEv and caughtEv.trainer, trainer, "pokemon.caught carries the trainer")

  -- steal-resume hands the trainer's side to Battle:stealEnemy
  local stolen
  b.stealEnemy = function(_, m) stolen = m; return { { kind = "message", text = "x" } } end
  local s3 = screen(b)
  s3.captureScreen = "dexpic"
  s3.enemyHudLatch = { mon = mon }
  s3.queue = { { kind = "steal-resume", mon = mon } }
  local real, calls = UI.advanceQueue, 0
  s3.advanceQueue = function(self)
    calls = calls + 1
    if calls == 1 then return real(self) end
  end
  s3:advanceQueue()
  eq(stolen, mon, "steal-resume calls Battle:stealEnemy with the caught mon")
  eq(s3.captureScreen, nil, "the battle screen comes back")
  eq(s3.enemyHudLatch, nil, "the caught mon's HUD latch is dropped")
  eq(s3.picHidden.enemy, true, "the caught mon's pic stays down")
  eq(s3.queue[1] and s3.queue[1].text, "x", "the trainer's events are queued next")

  unsub()
  Runtime.install(savedEvents, savedHooks)
end

S.finish()
