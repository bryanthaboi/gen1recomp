-- What scenes do to the camera and to people beyond walking them about:
-- a moving camera target, actors that shake or vanish, the beasts let loose
-- in the Burned Tower, the lights of Ecruteak Gym and of the Lighthouse.
local Gym = require("src.core.game4.EcruteakGym")
local Movement = require("src.core.game4.field.Movement")
local Roamer = require("src.core.game4.field.Roamer")
local Dance = require("src.core.game4.field.Legend.Dance")
local Stage = {}
local pause = coroutine.yield

-- Task_SpinMapObject. Both offsets follow the same sine, so with one radius
-- the actor only shakes from side to side.
local function shake(actor,turns,step,rx,rz)
  local time,x,z=0,actor.x,actor.z
  local ticks=turns*math.ceil(360/step)
  return {update=function(_,dt)
    time=time+dt*Movement.rate
    local n=math.floor(time+1e-6)
    local sine=n<ticks and math.sin(math.rad(n%math.ceil(360/step)*step)) or 0
    actor.x,actor.z=x+rx*sine/16,z+rz*sine/16
    return n>=ticks
  end}
end

-- The top of the Lighthouse has a second light for when Ampharos is well.
function Stage.light(game,lit)
  local lighting=game.scene and game.scene.lighting
  if lighting then lighting.lit=lit end
end

-- A camera target belongs to the scene that set it, and so do the rays of the
-- Lighthouse, a prop that a script plays and the Clear Bell.
function Stage.enter(game)
  local world=game.world
  world.focus,world.beam,world.playing,world.effect=nil,nil,nil,nil
  Dance.stop(game)
  Stage.light(game,game.player.flags["2410"]==true)
end

function Stage.command(s,op,a,b,c,d,e)
  local p,game=s.p,s.game
  if op==102 then game.world.focus={x=s:get(a),z=s:get(b),dir="down"}
  elseif op==103 then game.world.focus=nil
  elseif op==374 or op==375 then
    local actor=s:actor(s:get(a))
    -- A person who is only invisible still stands in the way: this closes the
    -- door of the Light Room. The player and their Pokémon use the other field.
    if actor and s:get(a)<241 then
      actor.unseen=op==375 or nil
      -- Saves made before that difference have the person hidden.
      if op==374 and actor.hidden then actor.hidden=false end
    elseif actor then actor.hidden=op==375 or nil end
  elseif op==523 then
    local actor=s:actor(s:get(a))
    if actor then pause("task",shake(actor,s:get(b),s:get(c),s:get(d),s:get(e))) end
  elseif op==464 then Roamer.create(game,a)
  elseif op==314 then Gym.reset(p)
  elseif op==317 and p.map==Gym.map then
    -- 0 is the trainer who saw the player, otherwise the one spoken to.
    local eyes=game.events.eyes
    local actor=a~=0 and s.object or a==0 and eyes and eyes[1].actor
    if actor and Gym.light(game.world,actor.id) then
      s:flush()
      pause("task",Gym.snuff(game,actor.id))
    end
  end
end

return Stage
