-- The Hall of Fame: 163, 164, 378, 514, 550 and 706.
-- Reference: pokeheartgold's game_clear.c, field_move_effects.c and
-- save_hall_of_fame.c.
local Heal = require("src.core.game4.field.Heal")
local Movement = require("src.core.game4.field.Movement")

-- The machine that takes the party's Poké Balls. It works like the one of a
-- Pokémon Center, with a longer pause after each ball and no music.
local Machine = setmetatable({machine=38}, {__index=Heal})
Machine.__index = Machine
local first, gap = 1, 17 -- updates before the first ball, and for each

local function machine(game,count)
  local self = setmetatable({game=game,count=math.max(1,math.min(6,count)),balls=0,time=0,tick=-1},Machine)
  game.world.heal = self
  self:advance()
  return self
end

function Machine:advance()
  self.tick = self.tick+1
  local at = self.tick-first
  if at >= gap*self.count then self.flash = at-gap*self.count
  elseif at >= 0 and at%gap == 0 then
    self.balls = self.balls+1
    self.game:effect(1533)
  end
end

local length = 73 -- of clip 7 in a/1/0/6
function Machine:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.tick < math.floor(self.time+1e-6) do self:advance() end
  if (self.flash or 0) <= length then return false end
  self.game.world.heal = nil
  return true
end

-- A full screen that the script waits for.
local function open(s,make)
  local game = s.game
  s:flush()
  game.pc = make(game,function() game.pc = nil end)
  coroutine.yield("wait",0)
end

return {ops={
  -- red is 1 after a win over Red. The script ends with this.
  [163]={"HOFCredits","h",run=function(s,red)
    open(s,function(game) return require("src.core.game4.HallOfFame").new(game,red == 1) end)
  end},
  [164]={"OpenHallOfFameShowcase","",run=function(s) open(s,require("src.core.game4.hall.Showcase").new) end},
  [378]={"ViewRankings","hh",run=function(s,page,index)
    page,index = s:get(page),s:get(index)
    open(s,function(game,done) return require("src.core.game4.hall.Rankings").new(game,page,index,done) end)
  end},
  [514]={"HallOfFameAnim","h",run=function(s,count)
    s:flush()
    coroutine.yield("task",machine(s.game,s:get(count)))
  end},
  [550]={"GetHallOfFameEntryCount","h",run=function(s,to)
    s:set(to,require("src.core.game4.HallOfFame").count(s.p))
  end},
  -- Whether the teams can't be read. They are part of the save here.
  [706]={"CheckHallOfFameSaveInvalid","h",run=function(s,to) s:set(to,0) end},
}}
