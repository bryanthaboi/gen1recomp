-- The Rocket hideout: battles of its floor traps, what the traps and the alarm
-- look like, and its three generators: 249 and 708 to 710.
-- Reference: pokeheartgold's script_field_effects.c and shop_menu.c.
local Art = require("src.core.game4.UiArt")
local Movement = require("src.core.game4.field.Movement")
local StaticBattle = require("src.core.game4.field.StaticBattle")
local pause = coroutine.yield
local archive = "a/1/7/4"

-- sTrapEffects: the model, the clips it plays side by side, how many pictures
-- they have, and the sound.
local traps = {
  [0]={model=10, clips={11}, frames=30, sound=2174}, -- electricity
  [1]={model=3, clips={4,5}, frames=61, sound=2175}, -- poison gas
  [2]={model=6, clips={7,8,9}, frames=41, sound=2177}, -- rocks
}

-- Task_ShowTrapEffect: one update loads the model with the sound, then the
-- first picture shown is number 1, and the last one stays for two updates.
-- world.effect is what the Scene draws, at a place in model units.
local Trap = {}
Trap.__index = Trap

function Trap:update(dt)
  local game, trap = self.game, self.trap
  self.time = self.time+dt*Movement.rate
  local n = math.floor(self.time+1e-6)-1
  if n < 0 then return false end
  if not self.heard then
    self.heard = true
    game:effect(trap.sound)
  end
  if n > trap.frames then
    game.world.effect = nil
    return true
  end
  if n > 0 then
    local p = game.player
    game.world.effect = {model=trap.model, clips=trap.clips, tick=math.min(n,trap.frames-1),
      x=p.x*16+8, y=game.world:height(p.map,p.x,p.z,p.y), z=p.z*16+8}
  end
  return false
end

-- Task_ShowHideoutAlarm: red light grows to 12 sixteenths and fades again, one
-- step an update, twice. Each time takes one update more at either end. Then
-- the script waits for the siren. game.alarm is how strong the light is.
local siren, flash, steps = 2173, 27, 25
local Alarm = {}
Alarm.__index = Alarm

function Alarm:update(dt)
  local game, audio = self.game, self.game.audio
  self.time = self.time+dt*Movement.rate
  local n = math.floor(self.time+1e-6)-1
  if n < 0 then return false end
  if not self.heard then
    self.heard = true
    game:effect(siren)
  end
  if n > 2*flash then
    game.alarm = nil
    return not (audio and audio.effectPlaying and audio:effectPlaying(siren))
  end
  local at = (n-1)%flash-1
  game.alarm = n > 0 and at >= 0 and at < steps and math.min(at,steps-1-at)/16 or nil
  return false
end

-- The generators hum with clip 1 of their prop, and stand still with clip 2
-- once their Electrode is gone. world.clips is what the Scene plays, over and
-- over, on one map.
local generators = {149,152,153}

local Hideout = {traps=traps, ops={
  [249]={"RocketTrapBattle","hh",run=function(s,species,level)
    StaticBattle.command(s,249,species,level)
  end},
  [708]={"PlayTrapEffect","h",run=function(s,kind)
    s:flush()
    pause("task",setmetatable({game=s.game,trap=assert(traps[s:get(kind)],"Unknown trap"),time=0},Trap))
  end},
  [709]={"PlayHideoutAlarm","",run=function(s)
    s:flush()
    pause("task",setmetatable({game=s.game,time=0},Alarm))
  end},
  [710]={"UpdateMapPropAnimsFromFlag96B","",run=function(s)
    local clips = {map=s.p.map}
    for i,id in ipairs(generators) do clips[id] = s.p.flags[tostring(0x96A+i)] and 2 or 1 end
    s.game.world.clips = clips
  end},
}}

-- Hud:draw calls this under its windows. The light is added to the picture,
-- which keeps its own colours.
function Hideout.draw(hud,game)
  if not game.alarm or game.alarm<=0 then return end
  local g = love.graphics
  hud.alarm = hud.alarm or Art.screen(hud.cart,archive,13,14,12)
  g.setBlendMode("add")
  g.setColor(1,1,1,game.alarm)
  g.draw(hud.alarm,0,0)
  g.setBlendMode("alpha")
  g.setColor(1,1,1)
end

return Hideout
