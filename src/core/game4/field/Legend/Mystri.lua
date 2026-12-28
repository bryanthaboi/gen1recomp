-- The Mystri Stage of the Sinjoh Ruins: the three pictures on its floor, the
-- Unown that whirl around Arceus and the Egg that it makes. This is what
-- world.legend is there. The Scene moves it on and draws it, and the scripts
-- only wait for as long as each part takes.
-- Reference: pokeheartgold's gymmick/sinjoh.c and event_cutscene_sinjoh.c.
local Movement = require("src.core.game4.field.Movement")
local Mystri = {}
Mystri.__index = Mystri

local map, scene = 522, tostring(0x40FB)
-- The points of the story at which the pictures glow (script 3 of the map).
local lit = {[7]=true, [8]=true, [9]=true, [12]=true, [13]=true}
-- Dialga, Palkia and Giratina, in the order the choice counts from 1. Each
-- clip has a loop for resting and, after it, one for the picture chosen.
local pictures = {{101,102,200,248}, {104,105,328,248}, {107,108,264,136}}
local floorHeight, loop = 16, 30

-- Fades to white and back that only the upper screen takes part in. Each needs
-- one tick more than it has steps.
local flash = 2
local fade = flash+1
-- When things happen, in ticks from the start: the light has gone again, the
-- Unown let go of what they made, and the light comes back for good.
local shown = 2*fade
local burst = shown+100
local whole = burst+150
Mystri.circle = whole+fade
-- The Egg is there for as long as its longest clip, the one for its joints.
local hatched = 250
Mystri.egg = shown+hatched+1

local circle = {{79,{80,81}}, {82,{83,84}}, {85,{86,87}}}
-- By the number the script gives. Two more clips of each, such as 89 and 90,
-- have nothing in them. These two are of different lengths and stop at their
-- ends.
local eggs = {[0]={88,{100,91,hold=true}}, {92,{100,95,hold=true}}, {96,{100,99,hold=true}}}
Mystri.pictures, Mystri.eggs, Mystri.unown = pictures, eggs, circle

local function new(game)
  local self = setmetatable({game=game, time=0, n=0, choice=0, frame=0, stage={}}, Mystri)
  game.world.legend = self
  return self
end

-- Every arrival on the map, and Continue. The camera of the map stays.
function Mystri.enter(game)
  local p = game.player
  if p.map ~= map or not lit[p.vars[scene] or 0] then return end
  local self = new(game)
  for i, picture in ipairs(pictures) do
    self.stage[i] = {model=picture[1], clips={picture[2],picture[2]+1}, tick=0,
      x=picture[3], y=floorHeight, z=picture[4]}
  end
end

-- The object of the map. A scene also plays where there are no pictures.
function Mystri.on(game)
  local self = game.world.legend
  if getmetatable(self) ~= Mystri then self = new(game) end
  return self
end

function Mystri:choose(choice)
  self.choice = choice
  return loop-self.frame%loop
end

function Mystri:rest() self.stage = {} end

local function beside(game)
  local p, world = game.player, game.world
  local at = game.follower or p
  return at.x*16+8, world:height(p.map,at.x,at.z,at.y), at.z*16+8
end

-- What the Unown do is over at Mystri.circle, and the screen stays white.
function Mystri:whirl()
  local x, y, z = beside(self.game)
  self.cue = {n=0, x=x, y=y, z=z}
end

function Mystri:lay(which)
  local x, y, z = beside(self.game)
  self.cue = {n=0, x=x, y=y, z=z, egg=eggs[which]}
end

function Mystri:clear() self.cue = nil end

local function step(self)
  local frame = self.frame+1
  if frame%loop == 0 then
    -- Only at the end of a loop does a picture take up another one.
    for i, picture in ipairs(self.stage) do picture.chosen = self.choice == i end
    frame = 0
  end
  self.frame = frame
  for _, picture in ipairs(self.stage) do picture.tick = frame+(picture.chosen and loop or 0) end
  local cue = self.cue
  if cue then
    cue.n = cue.n+1
    if cue.egg and cue.n >= Mystri.egg then self.cue = nil end
  end
end

function Mystri:update(dt)
  self.time = self.time+dt*Movement.rate
  while self.n < math.floor(self.time+1e-6) do
    self.n = self.n+1
    step(self)
  end
end

function Mystri:models()
  local list, cue = {}, self.cue
  for i, picture in ipairs(self.stage) do list[i] = picture end
  if not cue or cue.n < fade then return list end
  local function add(what, tick)
    list[#list+1] = {model=what[1], clips=what[2], tick=math.max(0,tick), x=cue.x, y=cue.y, z=cue.z}
  end
  if cue.egg then
    add(cue.egg, math.min(hatched-1,cue.n-shown))
  elseif cue.n < Mystri.circle then
    add(circle[1], cue.n-shown)
    add(circle[2], cue.n-shown)
    if cue.n >= shown then add(circle[3], cue.n-burst) end
  end
  return list
end

-- How white the upper screen is.
function Mystri:light()
  local cue = self.cue
  if not cue then return 0 end
  if cue.n < fade then return math.min(1,cue.n/flash) end
  if cue.n < shown then return 1-math.min(1,(cue.n-fade)/flash) end
  if cue.egg or cue.n < whole then return 0 end
  return math.min(1,(cue.n-whole)/flash)
end

function Mystri:overlay()
  local light = self:light()
  if light <= 0 then return end
  local g = love.graphics
  g.setColor(1,1,1,light)
  g.rectangle("fill",0,0,256,192)
end

return Mystri
