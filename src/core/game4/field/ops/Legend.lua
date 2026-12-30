-- The Ho-Oh and Lugia scenes: 726, 755 to 769, 773, 774 and 805.
-- Bell Tower Roof (HeartGold) and Whirl Islands B3F (SoulSilver) share them.
-- Reference: pokeheartgold's legend_cutscene_camera.c and OV2 in IPKE/IPGE.
local Movement = require("src.core.game4.field.Movement")
local Sound = require("src.core.game4.field.Sound")
local Arrival = require("src.core.game4.field.Legend.Arrival")
local Dance = require("src.core.game4.field.Legend.Dance")
local Film = require("src.core.game4.field.Legend.Film")
local Wing = require("src.core.game4.field.Legend.Wing")
local pause = coroutine.yield

local function ticks(n)
  if n > 0 then pause("wait", n/Movement.rate) end
end

local function waitCamera(camera)
  if not camera then return end
  ticks(camera:left())
  camera:tick(camera:left())
end

-- The scene can't have lost its bell unless the map was entered again.
local function dance(s)
  return assert(s.game.world.legend, "The bell isn't here")
end

-- Task_LugiaEyeGlimmer: two eyes light up in the dark, high above the falls.
local eyes = {model=28, clips={29,30,31}, pictures=61, sound=2317, y=100, z=-350}
local Glimmer = {}
Glimmer.__index = Glimmer
function Glimmer:update(dt)
  local game = self.game
  self.time = self.time+dt*Movement.rate
  local n = math.floor(self.time+1e-6)
  if n >= 2 and not self.heard then
    self.heard = true
    game:effect(eyes.sound)
  end
  if n > eyes.pictures then
    game.world.effect = nil
    return true
  end
  local p = game.player
  game.world.effect = {model=eyes.model, clips=eyes.clips, tick=math.min(n,eyes.pictures-1), x=p.x*16+8,
    y=game.world:height(p.map,p.x,p.z,p.y)+eyes.y, z=p.z*16+8+eyes.z}
  return false
end

-- LegendCutscene_BeginLugiaArrivesEffect and the two after it run in
-- SoulSilver only (OV2 0x2251CF0..0x2251E72); in HeartGold they stop at once.
local function nothing() end
local function isSoulSilver(s) return s.cart and s.cart.version == "soulsilver" end

return {ops={
  [726]={"ProcessSoundplate","",run=function(s) Sound.ambient(s.game) end},
  [755]={"LegendCutsceneClearBellAnimBegin","",run=function(s)
    s:flush()
    Dance.begin(s.game)
  end},
  -- The camera is free again, but stays where it is until the film.
  [756]={"LegendCutsceneClearBellAnimEnd","",run=nothing},
  [757]={"LegendCutsceneClearBellRiseFromBag","",run=function(s) dance(s).bell:rise() end},
  [758]={"LegendCutsceneClearBellShimmer","h",run=function(s,alone)
    local bell = dance(s).bell
    local left = bell:left()
    -- A bell that still moves rings afterwards, with the others as before.
    if left > 0 then
      ticks(left)
      alone = nil
    end
    bell:ring(alone and alone ~= 0)
    ticks(1)
  end},
  [759]={"LegendCutsceneLugiaEyeGlimmerEffect","",run=function(s)
    s:flush()
    pause("task",setmetatable({game=s.game,time=0},Glimmer))
  end},
  [760]={"UnusedHoOhAnim","",run=nothing}, -- no script has it
  [761]={"LegendCutsceneMoveCameraTo","h",run=function(s,point) dance(s).camera:move(point) end},
  [762]={"LegendCutscenePanCameraTo","h",run=function(s,point) dance(s).camera:glide(point) end},
  [763]={"LegendCutsceneWaitCameraPan","",run=function(s) waitCamera(dance(s).camera) end},
  [764]={"LegendCutsceneBirdFinalApproach","",run=function(s)
    s:flush()
    pause("task",Arrival.new(s))
  end},
  [765]={"LegendCutsceneWavesOrLeavesEffectBegin","",run=function(s) dance(s):blow(true) end},
  [766]={"LegendCutsceneWavesOrLeavesEffectEnd","",run=function(s) dance(s):blow(false) end},
  [767]={"LegendCutsceneLugiaArrivesEffectBegin","",run=function(s)
    if isSoulSilver(s) then Dance.arrive(s.game) end
  end},
  [768]={"LegendCutsceneLugiaArrivesEffectEnd","",run=function(s)
    if isSoulSilver(s) then Dance.stop(s.game) end
  end},
  [769]={"LegendCutsceneLugiaArrivesEffectCameraPan","",run=function(s)
    if isSoulSilver(s) then waitCamera(Dance.panBack(s.game)) end
  end},
  [773]={"Cinematic","h",run=function(s,scene)
    s:flush()
    -- game.pc holds the script until the film is over.
    if Film.start(s.game,scene) then pause("wait",0) end
  end},
  [774]={"ShowLegendaryWing","h",run=function(s,kind)
    s:flush()
    local wing = Wing.show(s.game,kind)
    ticks(1+Wing.pictures)
    wing:glitter()
    -- Script 3 of the map: what the monk says to it.
    s:execute(3,1)
    s:flush()
    ticks(wing:leave())
    s.game.world.legend = nil
  end},
  -- The sounds of the scene need no loading here.
  [805]={"LoadEventSoundEffects","",run=nothing},
}}
