-- Moves used from the party screen, overlay 10 0x021711fc. Their events
-- are in script member 867 and the words in text bank 280.
local Scenes=require("src.core.game5.Scenes")
local Elevation=require("src.core.game5.field.Elevation")
local Moves={known={[15]=true,[19]=true,[57]=true,[70]=true,[91]=true,[100]=true,[127]=true,[135]=true,
  [148]=true,[208]=true,[230]=true,[291]=true}}
local floor=math.floor
local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}

-- The question, the line once it is used and the one with nobody to use it.
local lines={[15]={0,1,2},[57]={13,14},[70]={6,10,8},[91]={nil,29},[100]={nil,28},
  [127]={23,24,25},[148]={nil,27},[291]={31,32,30}}

function Moves.line(g,id,mon)
  local text=g.text:get(280,id,true):gsub("{be01:0}\n?","\f"):gsub("\f$","")
  return (text:gsub("{0102:0}",function() return g.battle:label(mon) end))
end

function Moves.ask(g,id)
  local intro,prompt=Moves.line(g,lines[id][1]):match("^(.*)\f(.-)$")
  if intro then g:say(intro) end
  return g:ask(prompt or Moves.line(g,lines[id][1]))
end

function Moves.refuse(g,id)
  if lines[id][3] then g:say(Moves.line(g,lines[id][3])) end
end

-- Script command 0x1a0 shows the Pokémon.
function Moves.show(g,id,mon)
  if lines[id] then g:say(Moves.line(g,lines[id][2],mon)) end
  require("src.core.game5.field.Cutin").play(g,3,mon)
end

-- The water beyond a waterfall, and if it is above the player.
function Moves.fall(g,dir)
  local p,field=g.player,g.field
  if p.rail~=nil or not (p.services and p.services.surf==p.map) then return end
  local d=offsets[dir or p.dir]
  if field:attribute(p,p.x+d[1],p.y+d[2])~=64 then return end
  local x,y=p.x+2*d[1],p.y+2*d[2]
  if not field:water(p,x,y) or field:objectAt(p,x,y) then return end
  local from,to=Elevation.height(field,p,p.x,p.y),Elevation.height(field,p,x,y)
  return x,y,to>from,from,to
end

-- Overlay 21 0x021c1318 climbs and 0x021c16ac drops, six units a tick.
function Moves.cross(g)
  local p=g.player
  local x,y,up,from,to=Moves.fall(g)
  if not x then return false end
  local f={x=p.x,y=p.y,toX=x,toY=y,from=from,to=to,up=up,start=g.time}
  f.middle=math.ceil(math.abs(to-from)/6)
  g.field.fall=f
  g.audio:effect(up and 0x6e0 or 0x6e1)
  Scenes.timed(g,"waterfall",(f.middle+32)/30)
  g.field.fall=nil
  p.x,p.y=x,y
  g.audio:effect(0x6e2)
  return true
end

function Moves.position(f,time)
  local tick=floor((time-f.start)*30+1e-6)
  local near=f.up and 0.25 or 0.625
  local a=near*math.min(1,tick/16)
  local climb=math.max(0,math.min(f.middle,tick-16))
  local rise=math.min(math.abs(f.to-f.from),climb*6)
  a=a+(1-near)*math.max(0,math.min(1,(tick-16-f.middle)/16))
  return f.x+(f.toX-f.x)*a,f.y+(f.toY-f.y)*a,f.from+(f.up and rise or -rise)
end

-- Overlay 21 0x021c6078 and 0x021c60b8. Honey uses the same event.
function Moves.scent(g)
  local text=function(id) g:say(g.text:get(263,id,true)) end
  if require("src.core.game5.field.Weather").current(g)~=0 then return text(2) end
  g.audio:effect(0x683)
  g.field.scent=g.time
  Scenes.timed(g,"waterfall",79/30)
  g.field.scent=nil
  local wild=require("src.core.game5.field.Wild").lure(g)
  if not wild then return text(1) end
  require("src.core.game5.Story").wild(g,wild)
end

function Moves.draw(field,time)
  if not field.scent then return end
  local tick=floor((time-field.scent)*30+1e-6)
  local level=math.min(8,floor(tick/3),floor(math.max(0,79-tick)/3))
  love.graphics.setColor(1,1,1,level/16)
  love.graphics.rectangle("fill",require("src.core.ds.FieldLayer").bounds(2))
  love.graphics.setColor(1,1,1,1)
end

-- Overlay 10 0x0215e840 rules out the same places for all three.
local closed={[75]=true,[76]=true,[150]=true,[151]=true,[279]=true,[422]=true}
for id=280,316 do closed[id]=true end

function Moves.open(g) return not closed[g.field:zone(g.player.map).id] end

local function depart(g,place)
  Scenes.cover(g,"field",8)
  place()
  Scenes.reveal(g,8)
end

-- Overlay 91 0x021b8860: a fifth of the user's HP goes to another one.
local function share(g,mon,switchPage)
  local Inventory=require("src.core.game5.Inventory")
  local data,part=g.battle.data,floor(mon.maxHp/5)
  if mon.hp<=part then return g:say(Inventory.say(data,107)) end
  g:say(Inventory.say(data,17))
  g.usingPotion=true
  g.mode,g.cursor="party",1
  local index=coroutine.yield()
  switchPage(g)
  g.usingPotion=nil
  local other=index and g.player.party[index]
  if not other then return end
  local gain=math.min(part,other.maxHp-other.hp)
  if other==mon or other.egg or other.hp<1 or gain<1 then return g:say(Inventory.say(data,81)) end
  mon.hp,other.hp=mon.hp-gain,other.hp+gain
  g.audio:effect(0x56f)
  local slots={[0]=g.battle:label(other),gain}
  g:say(Inventory.say(data,44,slots[0],slots[1]))
end

function Moves.use(g,id,mon,switchPage)
  local Services=require("src.core.game5.Services")
  local Inventory=require("src.core.game5.Inventory")
  local p=g.player
  local zone=g.field:zone(p.map)
  local function no() g:say(Inventory.say(g.battle.data,80)) return false end
  if id==19 then
    if not zone.fly then return no() end
    return require("src.core.game5.menu.Services").fly(g)
  elseif id==135 or id==208 then return share(g,mon,switchPage)
  elseif id==230 then
    if not Moves.open(g) then return no() end
    require("src.core.game5.field.Cutin").play(g,3,mon)
    return Moves.scent(g)
  elseif id==100 then
    local target=zone.fly and Services.recovery(g)
    if not target then return no() end
    Moves.show(g,id,mon)
    return depart(g,target)
  elseif id==91 then
    local target=Services.exit(g)
    if not target then return no() end
    Moves.show(g,id,mon)
    return depart(g,target)
  elseif id==148 then
    local Dark=require("src.core.game5.field.Dark")
    if not Dark.uses(g.field,p) or Dark.lit(p) then return no() end
    Moves.show(g,id,mon)
    return Dark.light(g)
  elseif id==291 and p.services and p.services.dive then
    local Dive=require("src.core.game5.field.Dive")
    local at=p.services.dive
    local surface=g.field:mapName(240)
    local probe=surface and at and {map=surface,x=at.x,y=at.y,dir="down",stage=p.stage,
      postgame=p.postgame,flags=p.flags,vars=p.vars,season=p.season,
      services=setmetatable({surf=surface,dive=false},{__index=p.services})}
    if not zone or zone.id<241 or zone.id>244 or not Dive.valid(p.services) or not probe
        or g.field:objectAt(probe,at.x,at.y) or g.field:tile(probe,at.x,at.y)~="floor" then
      return no()
    end
    Moves.show(g,id,mon)
    Dive.surface(g)
    return true
  elseif id==57 and p.services.surf==p.map then return g:say(Inventory.say(g.battle.data,79)) end
  if Services.faces(g)~=id then return no() end
  Services.apply(g,id,mon)
end

return Moves
