-- Poison hurts the party while the player walks, but never makes a Pokémon
-- faint: at 1 HP it gets over it, and likes the player less.
-- Reference: pokeheartgold's FieldSystem_UpdatePoison, ApplyPoisonStep and
-- field_poison_effect.c.
local Movement = require("src.core.game4.field.Movement")
local ScreenCanvas = require("src.core.ds.ScreenCanvas")
local Roster = require("src.core.game4.battle.Roster")
local Poison = {}

local every = 4 -- steps from one time to the next, counted in p.poisonSteps
local survived = 2003 -- std_survive_poisoning
local sound = 1551
-- How far the picture is torn on each field update, in DS pixels.
local shake, band = {[0]=0,1,2,3,2,1,0}, 10

local function poisoned(mon) return mon.status == "poison" or mon.status == "toxic" end

-- Returns the script to begin if a Pokémon has come down to its last HP.
function Poison.step(game)
  local p = game.player
  local steps = type(p.poisonSteps) == "number" and p.poisonSteps or 0
  p.poisonSteps = math.floor(steps+1)%every
  if p.poisonSteps ~= 0 then return end
  local hurt, low
  for _,mon in ipairs(p.party) do
    if not mon.egg and (mon.hp or 0) > 0 and poisoned(mon) then
      mon.hp = math.max(1,mon.hp-1)
      hurt = true
      if mon.hp == 1 then
        low = true
        Roster.befriend(game.cart,p,mon,"poison")
      end
    end
  end
  if not hurt then return end
  Roster.sync(p)
  game:effect(sound)
  game.poisonAt = game.time
  return low and survived or nil
end

-- SurvivePoisoning: whether this member of the party has just got over it.
Poison.command={"SurvivePoisoning","hh",run=function(s,var,slot)
  local mon = s.p.party[s:get(slot)+1]
  local over = mon ~= nil and poisoned(mon) and mon.hp == 1
  if over then
    mon.status, mon.sleep = nil, nil
    Roster.sync(s.p)
  end
  s:set(var,over)
end}

-- The field is torn into bands of ten lines that slide apart and back again.
-- What comes in at the sides is black. Text and buttons keep still.
function Poison.draw(game)
  if not game.poisonAt then return end
  local tick = math.floor((game.time-game.poisonAt)*Movement.rate+1e-6)
  local far = shake[tick]
  if not far then game.poisonAt = nil;return end
  if far == 0 then return end
  local layer = game.layer
  local g, from = love.graphics, (layer or game).canvas
  local wide, high = from:getDimensions()
  local size = 2
  Poison.copy = ScreenCanvas.ensure(Poison.copy,(layer or game).modelDpi,wide,high)
  g.push("all")
  g.origin()
  g.setShader()
  g.setColor(1,1,1)
  g.setBlendMode("replace","premultiplied")
  g.setCanvas(Poison.copy)
  g.draw(from,0,0)
  g.pop()
  -- Only now, as the canvas can't be read while it is drawn to.
  g.push("all")
  g.origin()
  g.setShader()
  g.setDepthMode()
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,wide,high)
  g.setColor(1,1,1)
  g.setBlendMode("replace","premultiplied")
  for i = 0,math.ceil(high/size/band)-1 do
    local quad = g.newQuad(0,i*band*size,wide,band*size,wide,high)
    g.draw(Poison.copy,quad,(i%2 == 0 and far or -far)*size,i*band*size)
  end
  g.pop()
end

return Poison
