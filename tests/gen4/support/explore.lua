-- Goes anywhere on foot, over water and with field moves, for tests of caves
-- and islands. It looks for the way by the game's own steps and takes it with
-- the keys a player presses. A Run of field_run.lua does the playing.
local Explore={}
Explore.__index=Explore

local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local ways={"up","down","left","right"}
local rocks={[10000]="cut",[10001]="smash"}
local pool,climbs=17,{up=75,down=75,left=76,right=76}

-- within(map) says which maps may be used. can names the field moves: surf,
-- smash, pool, climb. All of them if it is left out.
function Explore.new(r,within,can)
  return setmetatable({r=r,within=within,can=can or {surf=true,smash=true,pool=true,climb=true,cut=true}},Explore)
end

-- The world without what a field move clears away.
function Explore:cleared()
  local w,can=self.r.w,self.can
  if not (can.smash or can.cut) then return w end
  return setmetatable({allObjects=function(_,map)
    local left={}
    for _,o in ipairs(w:allObjects(map)) do
      if not can[rocks[o.script] or 0] then left[#left+1]=o end
    end
    return left
  end},{__index=w})
end

local function kind(w,map,x,z) return (w:tile(map,x,z) or 0)%256 end

-- One key from a place. It returns where that leads and what to do first:
-- "talk" to use a field move, and "ride" if the move does the walking too.
function Explore:step(open,c,dir)
  local w,can,d=self.r.w,self.can,delta[dir]
  local x,z=c.x+d[1],c.z+d[2]
  local here={y=c.y,travel=c.surf and "surf" or nil}
  local to=w:step(c.map,c.x,c.z,dir,true,nil,here)
  if to then return to,c.surf and not to.land and not to.warp end
  if not c.surf and can.surf then
    to=w:canSurf(c.map,c.x,c.z,dir,c.y)
    if to then return to,true,"ride" end
  end
  local tile=kind(w,c.map,x,z)
  if c.surf and can.pool and tile==pool or not c.surf and can.climb and tile==climbs[dir] then
    local over=tile
    while kind(w,c.map,x,z)==over do x,z=x+d[1],z+d[2] end
    if w:canStand(c.map,x,z,nil,here) then return {map=c.map,x=x,z=z,y=w:height(c.map,x,z)},c.surf,"ride" end
    return
  end
  if c.surf or open==w then return end
  to=open:step(c.map,c.x,c.z,dir,true,nil,here)
  if to then return to,false,"talk" end
end

-- The way to a place as a list of keys. Without a place: every place there is,
-- by "map:x,z". Anyone or anything next to one can be spoken to.
function Explore:way(map,x,z)
  local p,open=self.r.p,self:cleared()
  local list,seen,at={{map=p.map,x=p.x,z=p.z,y=p.y,surf=p.travel=="surf"}},{},1
  seen[p.map..":"..p.x..","..p.z]=true
  while list[at] do
    local c=list[at]
    at=at+1
    if c.map==map and c.x==x and c.z==z then
      local path={}
      while c.from do table.insert(path,1,c);c=c.from end
      return path
    end
    for _,dir in ipairs(ways) do
      local to,surf,how=self:step(open,c,dir)
      if to and self.within(to.map) then
        local y=to.y or self.r.w:height(to.map,to.x,to.z)
        local key=to.map..":"..to.x..","..to.z
        -- Bridges have two floors, and a shore can be reached both ways.
        local exact=key.."/"..tostring(surf or false).."/"..math.floor(y/16)
        if not seen[exact] then
          seen[exact],seen[key]=true,true
          list[#list+1]={map=to.map,x=to.x,z=to.z,y=y,surf=surf,from=c,dir=dir,how=how}
        end
      end
    end
  end
  return not map and seen
end

-- Whether some way leads next to a place, or onto it.
function Explore.beside(seen,map,x,z)
  if seen[map..":"..x..","..z] then return true end
  for _,d in pairs(delta) do if seen[map..":"..x+d[1]..","..z+d[2]] then return true end end
  return false
end

-- Goes there and turns to face, if given, with the A button. A trainer or a
-- scene on the way only means another look at the map.
function Explore:go(map,x,z,face)
  local r=self.r
  for _=1,24 do
    if r:at(map,x,z) then
      if face then r:talk(face) end
      return true
    end
    local path=self:way(map,x,z)
    if not path then return false end
    for _,s in ipairs(path) do
      if s.how then r:talk(s.dir) end
      if s.how~="ride" then r:press(s.dir) end
      if not r:at(s.map,s.x,s.z) then break end
    end
  end
  return false
end

-- Goes to the nearest place next to something, as Explore:go does, and uses
-- the A button on it.
function Explore:reach(map,x,z)
  local best,face
  for _,dir in ipairs(ways) do
    local d=delta[dir]
    local path=self:way(map,x-d[1],z-d[2])
    if path and (not best or #path<best) then best,face=#path,dir end
  end
  if not best then return false end
  local d=delta[face]
  return self:go(map,x-d[1],z-d[2],face)
end

return Explore
