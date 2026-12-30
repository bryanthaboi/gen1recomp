-- Lifts and the warp a script chooses: 240, 241, 242, 488 and 852.
-- Reference: pokeheartgold's script_menu.c and map_prop_anims.c.
local Movement = require("src.core.game4.field.Movement")
local pause = coroutine.yield
local dirs = {[0]="up","down","left","right"}

-- MapNumToFloorNo: what a lift's script calls the floor behind its door.
local floors = {
  [189]=0,[190]=1, -- Radio Tower 5F and observation deck
  [115]=0,[225]=1, -- Lighthouse 1F and light room
  [402]=0,[403]=1, -- Silph Co. and the room behind it
  [200]=0,[191]=1,[192]=2,[193]=3,[194]=4,[195]=5,[196]=6, -- Goldenrod Department Store
  [370]=0,[371]=1,[372]=2,[373]=3,[374]=4,[375]=5, -- Celadon Department Store
  [376]=0,[377]=1,[378]=2,[379]=3, -- Celadon Condominiums
}

-- ElevatorAnimRun: the panel's lights run up (clip 1) or down (clip 2), length
-- times, until the bell. world.playing is what the Scene shows of a prop.
local panel, frames = 208, 30
local motor, bell = 1553, 1521
local Ride = {}
Ride.__index = Ride

function Ride:update(dt)
  local game, audio = self.game, self.game.audio
  local function playing(id) return audio and audio.effectPlaying and audio:effectPlaying(id) end
  self.time = self.time + dt*Movement.rate
  local n = math.floor(self.time+1e-6)-1
  if n < 0 then return false end
  if not self.rung then
    if n < self.length*frames then
      game.world.playing = {id=panel, clip=self.clip, tick=n}
      -- The hum has no end of its own, but the port keeps a few seconds of it.
      if not self.hum or audio and audio.effectPlaying and not playing(motor) then game:effect(motor) end
      self.hum = true
      return false
    end
    game.world.playing = nil
    if audio and audio.stopEffect then audio:stopEffect(motor) end
    game:effect(bell)
    self.rung = true
    return false
  end
  if playing(bell) then return false end
  -- One more update passes before the script goes on.
  self.last = (self.last or 0)+1
  return self.last > 1
end

-- PrintCurFloorInNewWindow: stays until the script puts 0xFFFF in the variable.
local function floorBox(s,x,y,var,floor)
  local text = s.game.dialogue
  local indent, id = 32, 17
  floor = s:get(floor)
  if s.p.map==441 and floor==0 then id = 122
  elseif (s.p.map==443 or s.p.map==444) and floor==3 then indent, id = 16, 125 end
  s.game.floorBox = {x=x*8, y=y*8, var=var, map=s.p.map, indent=indent,
    title=text:message(191,16), name=text:message(191,id,s.buffers)}
end

local Lift = {floors=floors, ops={
  [240]={"SetDynamicWarp","hhhhh",run=function(s,map,warp,x,z,dir)
    s.p.dynamicWarp = {map=s:get(map), warp=s:get(warp), x=s:get(x), z=s:get(z), dir=dirs[s:get(dir)]}
  end},
  [241]={"GetDynamicWarpFloorNo","h",run=function(s,var)
    local warp = s.p.dynamicWarp
    s:set(var,warp and floors[warp.map] or 0)
  end},
  [242]={"ElevatorCurFloorBox","bbhh",run=floorBox},
  [488]={"ElevatorAnim","hh",run=function(s,dir,length)
    s:flush()
    pause("task",setmetatable({game=s.game,clip=s:get(dir)+1,length=s:get(length),time=0},Ride))
  end},
  [852]={"BufferDeptStoreFloorNo","bb",run=function(s,slot,floor)
    s.buffers[slot+1] = s.game.dialogue:message(191,floor==0 and 122 or 115+floor)
  end},
}}

-- Hud:draw calls this for the floor window: 11 by 4 tiles, two lines.
function Lift.draw(hud,game)
  local box = game.floorBox
  if not box then return end
  if box.map~=game.player.map or game.player.vars[tostring(box.var)]==0xffff then
    game.floorBox = nil
    return
  end
  -- With one screen the list of floors stands on the right, below it.
  local x = game.dualScreen and box.x or 8
  hud:window(x,box.y,88,32)
  hud.regular:draw(box.title,x,box.y)
  hud.regular:draw(box.name,x+box.indent,box.y+16)
end

return Lift
