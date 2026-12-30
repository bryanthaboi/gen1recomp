-- Isolated playback and asset checks. No map routing, rendering or save files.
local path = os.getenv("BLACK_ROM")
if not path or path == "" then return end
local T = require("tests.harness").suite("Black cannon trajectories")
local Flight = require("src.core.game5.field.CannonFlight")
local Cannons = require("src.core.game5.field.Cannons")
local Scenes = require("src.core.game5.Scenes")
local file = assert(io.open(path,"rb"))
local cart = require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field = {cart=cart}
local curves = assert(Flight.load(field))
local function host(shot,world)
  local g = {field=world, time=10-8/30, player={map=Cannons.map, dir=shot.dir, x=shot.entryX, y=shot.entryY}}
  function world:tile(_,x,y) return x == shot.cx and y == shot.cy and "wall" or "floor" end
  function g:notice(text) self.hint=text end
  function g:resume()
    local ok,done = coroutine.resume(self.script)
    assert(ok,done)
    if done then self.arrivals=(self.arrivals or 0)+1 end
  end
  g.script=coroutine.create(function() return Cannons.travel(g,shot.dir) end)
  return g
end

local bca = {1,3,5,7,1,7,1,3,1,1,1,1,1,1}
local lengths = {80,80,83,95,80,80,80,80,80,88,92,120,80,102}
local contact = {67,68,68,70,69,66,66,67,68,77,76,70,67,85}
for i,shot in ipairs(Cannons.launches) do
  local id = shot.id
  local curve = curves[id]
  local fire = bca[i] >= 5 and 65 or 50
  local hold = fire-35
  local stop = fire+lengths[i]
  T.check(curve.bca==bca[i] and curve.bma==bca[i]+1 and curve.turns==curves.turns[shot.cannon],"clip pair "..id)
  local g = host(shot,field)
  local cues = {}
  g.audio={effect=function(_,sound)
    cues[#cues+1]={math.floor((g.time-10)*30+0.5),sound}
  end}
  g:resume()
  local state = assert(g.cannonFlight)
  local ok = true
  for tick=-8,stop-1 do
    g.time=10+tick/30
    Scenes.update(g,1/30)
    local x,y,h,lift,frame=Flight.frame(field,state,g.time)
    local sample=curve[tick-fire]
    local clip=math.min(bca[i]>=5 and 143 or 113,tick<=hold and math.max(0,tick) or math.max(hold,tick-20))
    ok = ok and g.cannonFlight==state and not g.arrivals and frame==clip and lift==0
      and g.player.x==shot.entryX and g.player.y==shot.entryY
    if tick<fire then
      ok = ok and state.phase=="load" and x==shot.entryX and y==shot.entryY
    else
      ok = ok and state.phase~="load" and math.abs(x-sample[1])<1e-6
        and math.abs(y-sample[2])<1e-6 and math.abs(h-sample[3])<1e-6
    end
  end
  T.check(ok and state.phase=="land","every tick and last sample "..id)
  local x,y,h=Flight.frame(field,state,10+(fire+40)/30)
  local d = id==21 and 49 or 56
  T.check(math.abs(math.abs(x-shot.cx)+math.abs(y-shot.cy)-d/16)<1e-6
    and math.abs(h-shot.ch*16-(id==21 and 68 or 64))<1e-6,"sample 40 "..id)
  local _,_,half=Flight.frame(field,state,10+(fire+40.5)/30)
  T.check(math.abs(half-(curve[40][3]+curve[41][3])/2)<1e-6,"interpolation "..id)
  g.time=10+stop/30
  Scenes.update(g,1/30)
  x,y,h=Flight.frame(field,state,g.time)
  T.same(cues,{{fire==50 and 1 or 15,1688},{fire-15,1689},{fire,1696},
    {fire+39,1686},{fire+contact[i],id==20 and 1697 or 1687}},"exact cue ticks and order "..id)
  T.check(x==shot.landX and y==shot.landY and h==shot.landH*16 and
    g.player.x==x and g.player.y==y and not field.cannonFlight and not g.cannonFlight
    and g.arrivals==1 and coroutine.status(g.script)=="dead","single landing "..id)
end
T.eq(curves[21][79][3],164,"raised final sample before snap")
T.check(curves[20][70][1]~=26 and curves[20][119][1]==26,"wall rebound")
local archive=cart:archive("a/1/2/1")
local function broken(transform)
  return {cart={archive=function()
    return {count=23,member=function(index)
      local data=archive.member(index)
      if index==9 then return transform(data) end
      return data
    end}
  end}}
end
local message="Missing or damaged cannon data. Please re-import Black."
for _,change in ipairs({
  function(s) return s:sub(1,-2) end,
  function(s) return "\0"..s:sub(2) end,
  function(s) return s:sub(1,4).."\1"..s:sub(6) end,
  function(s) return s:sub(1,20).."\0\0\192\127"..s:sub(25) end,
  function(s) return s:sub(1,-5).."\0\0\0\0" end,
}) do
  local result,err=Flight.load(broken(change))
  T.check(not result and err==message,"reject malformed trajectory")
end
local unavailable=host(Cannons.launches[1],{cart={archive=function() error("unavailable") end}})
unavailable:resume()
T.check(unavailable.hint==message and not unavailable.cannonFlight and not unavailable.arrivals
  and unavailable.player.y==30,"missing archive blocks travel at entry")
T.finish()
