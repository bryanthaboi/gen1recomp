-- Chargestone Cave. IRBO overlay 51 +0x6f4 indexes (x, level, y)
-- triples for the three map-local object lists. Their order is significant
-- on Continue. They are separate from the numbered zone event actors.
local Stones={}
local starts={
  ["zone:195"]={
    {15,0,39},{24,0,46},{9,0,26},{20,1,27},{21,1,26},{24,1,16},
    {24,1,17},{34,0,26},{40,1,12},{60,0,42},{61,0,52},{61,0,53},
  },
  ["zone:196"]={{43,1,49},{47,1,45},{45,0,14},{43,0,12},{36,0,18}},
  ["zone:197"]={{9,0,23},{21,0,9},{24,0,3}},
}
local dirs={left={-1,0},right={1,0},up={0,-1},down={0,1}}

function Stones.append(p,list)
  local saved=p.services and p.services.stones
  for i,origin in ipairs(starts[p.map]) do
    local index=i-1
    local pos=saved and saved.map==p.map and saved[index]
    list[#list+1]={id="stone:"..index,model=253,kind="stone",stone=index,
      x=pos and pos.x or origin[1],y=pos and pos.y or origin[3],level=origin[2],
      still=not not pos,dir="down",script=0,trainer=0}
  end
end

-- Overlay 51 +0x504 tests up to 32 cells. Only a collision with
-- attribute 50 attracts the stone. Stop on the last free square.
-- Reconstructing a saved path checks the permanent terrain only, since
-- actors and other stones can move after a successful push.
local function distance(field,p,x,y,dx,dy,terrainOnly)
  for step=1,32 do
    local tx,ty=x+step*dx,y+step*dy
    local attr=field:attribute(p,tx,ty)
    if attr==50 then return step-1 end
    if attr~=10 and attr~=48 then return end
    if not terrainOnly and field:tile(p,tx,ty)~="floor" then return end
  end
end

function Stones.valid(p,field)
  local saved=p.services and p.services.stones
  if saved==nil then return true end
  local entries=starts[p.map]
  if not entries or not field or type(saved)~="table" or saved.map~=p.map then return false end
  local occupied={}
  for index,pos in pairs(saved) do
    if index~="map" then
      local origin=type(index)=="number" and entries[index+1]
      if not origin or type(pos)~="table" then return false end
      local found=false
      for _,d in pairs(dirs) do
        local dx,dy=d[1],d[2]
        local n=distance(field,p,origin[1],origin[3],dx,dy,true)
        if n and n>0 and pos.x==origin[1]+n*dx and pos.y==origin[3]+n*dy then
          local behind=field:attribute(p,origin[1]-dx,origin[3]-dy)
          found=behind==10 or behind==48
          break
        end
      end
      if not found then return false end
    end
  end
  for i,origin in ipairs(entries) do
    local pos=saved[i-1]
    local x,y=pos and pos.x or origin[1],pos and pos.y or origin[3]
    local key=y*65536+x
    if occupied[key] or x==p.x and y==p.y then return false end
    occupied[key]=true
  end
  return true
end

-- Remaining distance chooses movement actions 8, 12, 16 respectively.
local function frames(remaining)
  return remaining>4 and 16 or remaining>2 and 8 or 4
end

function Stones.position(field,a,time)
  local m=field.stoneMotion
  if not m or m.index~=a.stone or m.failed then return a.x,a.y,a.level end
  local elapsed=math.max(0,(time-m.started)*30)
  local travel=0
  for left=m.count,1,-1 do
    local ticks=frames(left)
    travel=travel+math.min(1,elapsed/ticks)
    if elapsed<=ticks then break end
    elapsed=elapsed-ticks
  end
  return m.x+m.dx*travel,m.y+m.dy*travel,a.level
end

-- The player stays on the approach square. Publish the new position only
-- after the movement finishes, never while a save can observe a half-step.
function Stones.push(g,dir)
  local field,p,d=g.field,g.player,dirs[dir]
  if not starts[p.map] or not d or p.dir~=dir or field.stoneMotion then return false end
  local dx,dy=d[1],d[2]
  local a=field:objectAt(p,p.x+dx,p.y+dy)
  if not a or a.kind~="stone" or a.still then return false end
  local n=distance(field,p,a.x,a.y,dx,dy) or 0
  -- The failed attempt waits for all 45 frames of the 30 Hz shake.
  local ticks=n==0 and 45 or 0
  for left=n,1,-1 do ticks=ticks+frames(left) end
  local motion={map=p.map,index=a.stone,started=g.time,duration=ticks/30,
    failed=n==0,x=a.x,y=a.y,dx=dx,dy=dy,count=n}
  field.stoneMotion=motion
  g.audio:effect(n==0 and 0x55a or 0x6ce)
  require("src.core.game5.Scenes").timed(g,"stone",motion.duration)
  field.stoneMotion=nil
  if n==0 or g.player~=p or p.map~=motion.map then return false end
  if not p.services then require("src.core.game5.Services").visit(g) end
  local saved=p.services.stones or {map=p.map}
  saved[a.stone]={x=a.x+n*dx,y=a.y+n*dy}
  p.services.stones=saved
  require("src.mods.DSWorld").boulder(g,a.id,a.x+n*dx,a.y+n*dy)
  g.audio:effect(0x6a3)
  return true
end

return Stones
