-- The sand rectangles are step events. Their scripts own both the
-- destination and any follow-up event on the floor below.
local Scenes=require("src.core.game5.Scenes")
local RelicCastle={}
local maps={["zone:160"]=true,["zone:161"]=true,["zone:162"]=true,
  ["zone:163"]=true,["zone:164"]=true}

function RelicCastle.uses(p)
  return maps[p.map]==true
end

local function pit(t)
  return t.width==5 and t.height==5 and t.var==0x4000 and t.value==0 and t.rail==nil
end

local function radius(t,x,y)
  return math.max(math.abs(x-t.x-2),math.abs(y-t.y-2))
end

-- Overlay 21, 0218a8e8. Walking across the rim still permits other
-- triggers and trainer sight. Running and cycling commit on contact.
function RelicCastle.active(p,t,x,y,running)
  return not maps[p.map] or not pit(t) or running==true or p.cycling==true or radius(t,x,y)==0
end

function RelicCastle.pitAt(field,p,x,y)
  if not maps[p.map] or p.rail~=nil or field:attribute(p,x,y)~=124 then return end
  for _,t in ipairs(field:zone(p.map).triggers) do
    if pit(t) and radius(t,x,y)<=2 then return t end
  end
end

function RelicCastle.falls(field,p,x,y,running)
  local t=RelicCastle.pitAt(field,p,x,y)
  return t~=nil and (p.vars and p.vars[t.var] or 0)==t.value and RelicCastle.active(p,t,x,y,running)
end

-- The four WB slopes meet on a flat central tile one tile below the rim.
local function slope(d)
  return math.max(-16,math.min(0,(d-2.5)*8))
end

function RelicCastle.height(field,p,x,y)
  local t=RelicCastle.pitAt(field,p,math.floor(x+0.5),math.floor(y+0.5))
  return t and slope(radius(t,x,y)) or 0
end

function RelicCastle.position(field)
  local a=field.sand
  if a then return a.x,a.y,a.h end
end

-- A button may resume a generic wipe. Only advance a sand frame after
-- its field tick, keeping the whole transfer under the script lock.
local function tick(g)
  local untilTime=g.time+1/30
  repeat Scenes.timed(g,"wipe",untilTime-g.time) until g.time+1e-8>=untilTime
end

-- Overlay 21, 021bfe2c. Drift one tile in 60 ticks, sink at the center,
-- then fall from above the arrival tile. No intermediate save position.
local function descend(g,t,target)
  local p=g.player
  local a={x=p.x,y=p.y,h=slope(radius(t,p.x,p.y))}
  g.field.sand=a
  local frames=radius(t,p.x,p.y)*60
  if frames>0 then
    g.audio:effect(0x680)
    for i=1,frames do
      tick(g)
      a.x=p.x+(t.x+2-p.x)*i/frames
      a.y=p.y+(t.y+2-p.y)*i/frames
      a.h=slope(radius(t,a.x,a.y))
    end
    g.audio:stopEffect(0x680)
  end
  g.audio:effect(0x7a0)
  for i=1,31 do
    tick(g)
    a.h=-16-30*i/34
  end
  g.cover={view="field",fade=3/60}
  g.mode,g.since,g.duration="fade",g.time,3/60
  repeat coroutine.yield() until g.time+1e-8>=g.since+g.duration
  g.duration=nil
  g:place(target)
  a.x,a.y,a.h=target.x,target.y,250
  g.cover=nil
  Scenes.reveal(g,4)
  g.audio:effect(0x681)
  for i=1,40 do
    tick(g)
    a.h=250*(1-(i/40)^2)
  end
  g.audio:effect(0x682)
end

local function fall(s)
  local g=s.g
  local field,p=g.field,g.player
  local t=RelicCastle.pitAt(field,p,p.x,p.y)
  assert(t and t==s.object and s.entry==t.script and s.member==s.zone.script,
    "Invalid sand trigger")
  local id,x,y=s:word(),s:word(),s:word()
  assert(id==s.zone.id+1,"Invalid sand destination")
  local target={map=field:mapName(id),x=x,y=y,dir="down"}
  local zone=assert(field:zone(target.map),"Missing sand destination")
  local probe=setmetatable({map=target.map,x=x,y=y,dir=target.dir},{__index=p})
  assert(field:tile(probe,x,y)=="floor","Blocked sand landing")
  local ok,err=pcall(descend,g,t,target)
  field.sand,g.cover=nil,nil
  if not ok then error(err,0) end
  s.target=zone
end

function RelicCastle.install(C)
  C[0xc1]=fall
end

return RelicCastle
