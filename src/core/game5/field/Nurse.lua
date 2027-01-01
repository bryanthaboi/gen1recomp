-- The healing machine of a Pokémon Center, overlay 21 +0x38918: a Ball every
-- 15 ticks, then the clips of the Balls and the machine with the jingle.
local Scenes=require("src.core.game5.Scenes")
local Nurse={machine=34,ball=98,props={[34]=true,[98]=true}}
local rate,apart,pause,flash=30,15,11,68
local placed,jingle=1384,1300

-- +0x52190, from the middle of the machine.
local spots={{-4,14,-3},{4,14,-3},{9,14,4},{4,14,8},{-4,14,8},{-9,14,4}}

function Nurse.balls(field,p)
  local s,out=field.healing,{}
  if s and s.map==p.map then
    for i=1,s.count do out[i]=spots[i] end
  end
  return out
end

-- The clips stop on their last frame.
function Nurse.frame(field,p,time,frames)
  local s=field.healing
  if not s or s.map~=p.map or not s.started then return 0 end
  return math.max(0,math.min(frames-1,math.floor(rate*(time-s.started)+1e-6)))
end

function Nurse.heal(g,nurse)
  local p,field=g.player,g.field
  local balls=0
  for _,mon in ipairs(p.party) do if not mon.egg then balls=math.min(#spots,balls+1) end end
  local objects=require("src.core.game5.Services").care(p).objects
  objects[p.map]=objects[p.map] or {}
  local here=objects[p.map]
  local before=here[nurse.id]
  here[nurse.id]={x=nurse.x,y=nurse.y,dir="up"}
  local s={map=p.map,count=0}
  field.healing=s
  for i=1,balls do
    if i>1 then Scenes.timed(g,"wipe",apart/rate) end
    s.count=i
    g.audio:effect(placed)
  end
  Scenes.timed(g,"wipe",pause/rate)
  s.started=g.time
  g.audio:fanfare(jingle)
  Scenes.timed(g,"wipe",flash/rate)
  Scenes.waitFanfare(g)
  field.healing=nil
  here[nurse.id]=before
end

return Nurse
