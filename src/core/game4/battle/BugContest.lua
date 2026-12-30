-- A battle in the Bug-Catching Contest. It is an ordinary wild battle with a
-- Sport Ball in place of the Bag, and what is caught is held up against what
-- the player has so far. battle.contest is what View.lua asks for.
local Species = require("src.core.game4.Species")
local Records = require("src.core.game4.Records")
local Animation = require("src.core.game4.battle.Animation")
local Art = require("src.core.game4.UiArt")
local Battle = require("src.core.game4.battle.Battle")
local BugContest = require("src.core.game4.field.BugContest")
local Capture = require("src.core.game4.battle.Capture")
local Lifecycle = require("src.core.game4.Lifecycle")
local Maps = require("src.core.game4.Maps")
local Phone = require("src.core.game4.field.Phone")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Show = require("src.core.game4.field.Show")
local Sound = require("src.core.game4.field.Sound")
local Swap = require("src.core.game4.BugContestSwap")
local Theme = require("src.core.game4.battle.Theme")
local Contest = {}
local obj = "a/0/0/8"

-- ------- the lower screen

-- BattleInput_CreateMainMenuObjects and _CreateBugContestGraphics: how many
-- Balls are left and, beside the net, what was caught. Only with the four
-- commands. These texts start at their place, they aren't centred on it.
function Contest.draw(battle, ui)
  local contest, art = battle.player.contest, battle.contest.art
  if not art then
    art = {ball=Art.cell(battle.cart, obj, 343, 344, 0, 72), net=Art.cell(battle.cart, obj, 343, 344, 1, 72)}
    battle.contest.art = art
  end
  local function text(id, x, first, values, shadow)
    ui.normal:draw(ui.text:message(197, id, values), x, 8,
      {color=ui.buttons[48+first], shadow=ui.buttons[48+shadow]})
  end
  love.graphics.setColor(1, 1, 1)
  art.ball(208, 16)
  art.net(88, 8)
  text(1271, 224, 9, {tostring(contest.balls)}, 8)
  local mon = contest.caught
  if not mon then return end
  if mon.gender == 0 then text(1272, 136, 12, nil, 13)
  elseif mon.gender == 1 then text(1273, 136, 14, nil, 15) end
  -- Pushed to the right edge of its window, which is whole tiles wide.
  local level = {"", tostring(mon.level)}
  text(1274, 144 + -ui.normal:width(ui.text:message(197, 1274, level)) % 8, 9, level, 8)
  ui:icon({species=mon.species}, 104, -8, battle.time)
end

-- ------- the throw

-- The record of the foe as Roster.catch makes it, but in nobody's party.
local function record(battle)
  local p = battle.player
  local mon = Roster.catch(setmetatable({party={}, box={}}, {__index=p}), battle.foe, BugContest.ball)
  Records.add(p, 10) -- src/battle/battle_command.c:6989
  mon.metLocation, mon.metLevel = Maps[p.map] and Maps[p.map].section, mon.level
  mon.metTerrain = battle.terrain
  return mon
end

-- Subscript 11. The last Ball ends the battle before the foe has its turn.
local function gameOver(battle, name)
  if battle.audio then battle.audio:effect(1521, nil, nil, {{at=0, side=-117}}) end -- SEQ_SE_DP_PINPON
  battle:_messages(battle:_pages(1269, {name}, "You're out of "..name.."s!\fGame over!"), function()
    -- It counts as running away, but without the sound of it.
    local animated = battle.animated
    battle.animated = false
    battle:_finish("fled", battle.message, true)
    battle.animated = animated
  end)
end

local function throw(battle)
  local contest, id = battle.player.contest, BugContest.ball
  if contest.balls < 1 then return end
  contest.balls = contest.balls - 1
  if battle.animated and battle.audio then battle.audio:effect(1500) end
  local name = Rules.message(battle.cart, 222, id) or "Sport Ball"
  local shakes = Capture.roll(battle, id)
  battle.ball = {id=id, shakes=shakes, start=battle.time}
  battle:_display(battle:_text(857, {battle.player.name or "Trainer", name}, "Threw a "..name.."!"), function()
    battle.ball = nil
    if shakes == 4 then
      battle.caughtBall = id
      if battle.audio and battle.audio.play then battle.audio:play(1129, true) end
      local spoils = battle:_catchSpoils()
      battle.captured = record(battle)
      return battle:_gotcha(battle:_text(867, battle.foe.name, "Caught "..battle.foe.name.."!"), spoils)
    end
    local after
    if contest.balls > 0 then
      battle:_enemyTurn()
      Lifecycle.turnStarted(battle, "item", id)
    else after = function() gameOver(battle, name) end end
    battle:_display(battle:_text(863 + shakes, nil, "The Pokémon escaped."), after)
  end, 0.8 + math.min(3, shakes) * 0.45)
  Animation.throw(battle, id, shakes)
end

-- ------- before and after it

-- Task_BugContestEncounter. The field comes back out of black.
local function field(game, after)
  game.battle, game.menu, game.fieldPanel = nil, nil, nil
  game.audio:play(game.player.map)
  Sound.ambient(game)
  Show.start(game, function(show)
    show:fadeIn()
    repeat show:wait(1) until show:faded()
  end)
  game.motion.after = after
end

-- To the gate of the Park, where the judging begins by itself. A loss heals
-- the Pokémon, stops the music slowly and comes back out of white. No money
-- is lost and nothing is said.
local function toJudging(game, lost)
  local p = game.player
  if lost then Roster.heal(game.cart, p) end
  game.battle, game.menu, game.fieldPanel = nil, nil, nil
  Show.start(game, function(show)
    show.shade = {white=lost, out=true, time=1, length=1}
    game.shade = show.shade
    if lost then
      if game.audio.fadeMusic then game.audio:fadeMusic(0, 20) end
      show:wait(20)
      if game.audio.stopMusic then game.audio:stopMusic() end
    end
    if not show:warp(BugContest.judging) then return end
    show:fadeIn(lost)
    if lost then show.shade.length = 8 / 30 end
    repeat show:wait(1) until show:faded()
  end)
end

local function swap(game, mon)
  local contest = game.player.contest
  Phone.checkBoxes(game)
  Phone.checkDex(game)
  game.battle, game.fieldPanel = nil, true
  game.menu = Swap.new(game, mon, contest.caught, function(new)
    if new then contest.caught = mon end
    field(game, contest.balls == 0 and function() game.events:begin(10401) end or nil)
  end)
end

local function finished(game, first, result, mon)
  local p, battle = game.player, game.battle
  if result == "lost" then return toJudging(game, true) end
  if result == "won" then p.wins = p.wins + 1 end
  if result ~= "caught" then
    if p.contest.balls == 0 then return toJudging(game) end
    game.battle, game.fade = nil, 0.22
    game.audio:play(p.map)
    return Sound.ambient(game)
  end
  if not p.dex or not first then return swap(game, mon) end
  battle:register(function()
    game.battle, game.fieldPanel = nil, true
    game.menu = require("src.core.game4.Dex").entry(game.cart, p, mon.species,
      function() swap(game, mon) end, mon)
    game.menu.audio = game.audio
    Sound.cry(game, mon.species)
  end)
end

function Contest.new(cart, player, species, level, onEnd)
  local battle = Battle.new(cart, player, species, level, onEnd,
    {id=BugContest.identity(cart, species, nil, player)})
  battle.contest = {draw=Contest.draw}
  function battle:_select()
    if self.menu == "command" and self.cursor == 2 then return throw(self) end
    return Battle._select(self)
  end
  return battle
end

-- What Game4:startBattle does for the rest.
function Contest.start(game, species, level)
  local p = game.player
  Records.add(p, 8) -- src/encounter.c:487
  if game.audio.ambient then game.audio:ambient(nil) end
  Phone.stop(game)
  local first = not p.caught[Species.key(species)]
  game.battle = Contest.new(game.cart, p, species, level, function(result, mon)
    finished(game, first, result, mon)
  end)
  Theme.start(game.audio, Theme.wild(p, species))
  game.battle:start(game)
end

return Contest
