local Data=require("src.core.game5.field.RailData")
local Rails={supports=Data.supports,mixed="zone:30",missing="Missing or damaged rail data. Please re-import Black."}
local direction={up=1,right=2,down=3,left=4}
local floor=math.floor
local delta={{0,-1},{1,0},{0,1},{-1,0}}

-- A tower floor starts on its grid and ends on the spiral staircase.
-- The roof is entirely on the grid.
local mixed={["zone:30"]=true,["zone:255"]=true,["zone:137"]=true,["zone:338"]=true,["zone:339"]=true,
  ["zone:340"]=true,["zone:341"]=true}
function Rails.isMixed(map)
  return mixed[map]==true
end

function Rails.adjacent(x,y,dir)
  local d=delta[direction[dir]]
  if d then return x+d[1],y+d[2] end
end

function Rails.data(field,map)
  local z=field:zone(map)
  if not z then return end
  if not z.rails then
    local data,err=Data.load(field.cart,z.id)
    if not data then return nil,err end
    z.rails=data
  end
  return z.rails
end

function Rails.world(field,p,x,y,rail)
  local data=Rails.data(field,p.map)
  if data then return Data.point(data,rail or p.rail,x,y) end
end

function Rails.attribute(field,p,x,y)
  local data=Rails.data(field,p.map)
  if data then return (Data.tile(data,p.rail,x,y)) end
end

-- A line's forward direction increases distance. Its clockwise neighbor
-- increases the signed lane. At a junction the first matching outgoing
-- link wins, even if a later link leads to a wider section.
local function advance(data,rail,x,y,dir)
  local line=data.lines[rail]
  local travel=direction[dir]
  if not line or not travel then return end
  local turn=(travel-line.dir)%4
  if turn==1 then return rail,x,y+1 end
  if turn==3 then return rail,x,y-1 end
  local forward=turn==0
  local nextX=x+(forward and 1 or -1)
  if nextX>=0 and nextX<line.length then return rail,nextX,y end
  local node=data.nodes[forward and line.finish or line.start]
  for _,link in ipairs(node.links) do
    if link.dir==travel then
      if math.abs(y)>link.width then return end
      local nextLine=data.lines[link.rail]
      return link.rail,forward and 0 or nextLine.length-1,y
    end
  end
end

-- Turn the proposed step about a shared node into the linked line's
-- distance and lane. Nodes are at 0 and length, not length-1. Several
-- links may face the same direction, so retain the record order.
local function connected(data,line,node,heading,x,y)
  local a=x-(line.finish==node and line.length or 0)
  for _,link in ipairs(data.nodes[node].links) do
    if link.dir==heading then
      local nextLine=data.lines[link.rail]
      local turn=(nextLine.dir-line.dir)%4
      local d,lane=a,y
      if turn==1 then d,lane=y,-a
      elseif turn==2 then d,lane=-a,-y
      elseif turn==3 then d,lane=-y,a end
      if math.abs(lane)>link.width then return end
      if nextLine.finish==node then d=d+nextLine.length end
      if Data.tile(data,link.rail,d,lane) then return link.rail,d,lane end
    end
  end
end

local function towerAdvance(data,rail,x,y,dir)
  local line=data.lines[rail]
  local travel=direction[dir]
  if not line or not travel then return end
  local turn=(travel-line.dir)%4
  if turn==1 or turn==3 then
    y=y+(turn==1 and 1 or -1)
    if y==0 or (y>0)~=(turn==1) then return rail,x,y end
    local r,d,lane=connected(data,line,line.start,travel,x,y)
    if not r then r,d,lane=connected(data,line,line.finish,travel,x,y) end
    if r then return r,d,lane end
    return rail,x,y
  end
  x=x+(turn==0 and 1 or -1)
  if x>=0 and x<line.length then return rail,x,y end
  local node=turn==0 and line.finish or line.start
  local r,d,lane=connected(data,line,node,travel,x,y)
  if r then return r,d,lane end
  if turn==0 then
    if y<=0 then r,d,lane=connected(data,line,node,(travel+2)%4+1,x,y) end
    if r then return r,d,lane end
    if y>=0 then return connected(data,line,node,travel%4+1,x,y) end
  end
end

local function atWarp(z,rail,x,y)
  for i=0,z.warpCount-1 do
    local w=z.warps[i]
    if w.rail==rail and x>=w.x and x<w.x+w.width and y>=w.y and y<w.y+w.height then
      return w
    end
  end
end

-- Door 12 sits one lane beyond the edge of path 30. Only the matching
-- door rectangle may be approached there, never an ordinary move or save.
local function outsideDoor(z,w)
  return z.id==214 and w==z.warps[12] and w.rail==30 and w.y==-6 and w.dir=="down"
end

-- Warp rectangles lie on the blocked edge of the rail grid. Walk one
-- directed step inward from their center and validate the actual landing.
function Rails.landing(field,p,map,w)
  local data,err=Rails.data(field,map)
  if not data then return nil,err end
  local x,y=w.x+floor(w.width/2),w.y+floor(w.height/2)
  if not Data.tile(data,w.rail,x,y) and not outsideDoor(field:zone(map),w) then
    return nil,"Invalid Black warp anchor"
  end
  local rail
  rail,x,y=advance(data,w.rail,x,y,w.dir)
  local _,flags=Data.tile(data,rail,x,y)
  if not flags or flags%2==1 or atWarp(field:zone(map),rail,x,y) then
    return nil,"Blocked Black warp landing"
  end
  local target={map=map,rail=rail,x=x,y=y,dir=w.dir}
  local obj=field:objectAt(setmetatable({map=map,rail=rail,x=x,y=y},{__index=p}),x,y)
  if obj and (obj.kind~="sign" or obj.type==1) then return nil,"Occupied Black warp landing" end
  return target
end

function Rails.tile(field,p,x,y,rail)
  if p.upper or type(rail)~="number" or type(x)~="number" or type(y)~="number" then return "wall" end
  local data,err=Rails.data(field,p.map)
  if not data then return nil,err end
  local _,flags=Data.tile(data,rail,x,y)
  local z=field:zone(p.map)
  local w=atWarp(z,rail,x,y)
  if not flags then
    if w and outsideDoor(z,w) and rail==p.rail and x==p.x and y==p.y-1 then
      return field:warp(p,w.zone,w.anchor) or "wall"
    end
    return "wall"
  end
  local obj=field:objectAt(p,x,y,rail)
  if obj and obj.kind~="sign" then return obj.kind end
  -- The summit exit has no warp target. Enter the clear trigger square
  -- normally so the movement script runs after landing.
  if w and z.id==214 and w==z.warps[10] and w.zone==65535 and w.anchor==65535 then
    local trigger=field:triggerAt(p,x,y)
    if trigger and trigger.script==1 and trigger.rail==rail then w=nil end
  end
  if w then
    if p.rail==rail and p.x==x and p.y==y then return "wall" end
    return field:warp(p,w.zone,w.anchor) or "wall"
  end
  if obj and (obj.type==1 or flags%2==1) then return "sign" end
  return flags%2==1 and "wall" or "floor"
end

-- The plaza and tower grids meet their rails on attribute 163 tiles.
-- Stay in the current coordinate system on that row. Only a blocked
-- step off it can switch systems. Match the center of the current tile
-- before advancing, so every move consumes exactly one step.
local function joints(data)
  if data.joints then return data.joints end
  local index={}
  for rail=0,data.count-1 do
    local line=data.lines[rail]
    local half=floor(line.width/2)
    for x=0,line.length-1 do
      for y=-half,half do
        local attr,flags=Data.tile(data,rail,x,y)
        if attr==163 and flags%2==0 then
          local wx,_,wz=Data.point(data,rail,x,y)
          local key=floor(wz)*65536+floor(wx)
          index[key]={rail=rail,x=x,y=y}
        end
      end
    end
  end
  data.joints=index
  return index
end

function Rails.fromGrid(field,p,dir)
  local data,err=Rails.data(field,p.map)
  if not data then return "wall",nil,nil,nil,err end
  local joint=joints(data)[p.y*65536+p.x]
  if not joint then return "wall" end
  local rail,x,y=advance(data,joint.rail,joint.x,joint.y,dir)
  if not rail then return "wall" end
  local kind=Rails.tile(field,p,x,y,rail)
  return kind,x,y,rail
end

local function toGrid(field,p,data,dir)
  local wx,_,wz=Data.point(data,p.rail,p.x,p.y)
  local grid={map=p.map,x=floor(wx),y=floor(wz),stage=p.stage,
    flags=p.flags,vars=p.vars,services=p.services}
  local x,y=Rails.adjacent(grid.x,grid.y,dir)
  local kind=field:tile(grid,x,y)
  return kind,x,y,nil
end

local ledge={right=114,left=115,up=116,down=117}

local function towerStep(field,p,data,dir)
  local r,x,y=towerAdvance(data,p.rail,p.x,p.y,dir)
  if not r then return "wall" end
  local kind=Rails.tile(field,p,x,y,r)
  if kind=="wall" and Data.tile(data,r,x,y)==ledge[dir] and not field:objectAt(p,x,y,r) then
    local dest,tx,ty=towerAdvance(data,r,x,y,dir)
    if dest and Rails.tile(field,p,tx,ty,dest)=="floor" and not field:objectAt(p,tx,ty,dest) then
      return "floor",tx,ty,dest,nil,nil,true
    end
  end
  return kind,x,y,r
end

function Rails.step(field,p,dir)
  local data,err=Rails.data(field,p.map)
  if not data then return "wall",nil,nil,nil,err end
  if Rails.tile(field,p,p.x,p.y,p.rail)~="floor" then return "wall" end
  if p.map=="zone:209" or p.map=="zone:211" then return towerStep(field,p,data,dir) end
  local rail,x,y=advance(data,p.rail,p.x,p.y,dir)
  if not rail then return "wall" end
  local kind=Rails.tile(field,p,x,y,rail)
  if Rails.isMixed(p.map) and kind=="wall" and Data.tile(data,p.rail,p.x,p.y)==163 then
    local _,flags=Data.tile(data,rail,x,y)
    if flags and flags%2==1 then return toGrid(field,p,data,dir) end
  end
  return kind,x,y,rail
end

local function point(field,p,x,y,rail)
  if p.map=="zone:121" then return require("src.core.game5.field.Dragons").world(field,p,x,y,rail) end
  if p.map=="zone:137" then return require("src.core.game5.field.League").world(field,p,x,y,rail) end
  return Rails.world(field,p,x,y,rail)
end

function Rails.spot(field,p,x,y,rail)
  if not rail then return x,y end
  local wx,_,wz=point(field,p,x,y,rail)
  if wx then return floor(wx),floor(wz) end
end

function Rails.plan(field,p)
  local data=field:railData(p.map)
  if not data then return end
  if data.plan then return data.plan end
  local gym=p.map=="zone:121"
  local plan={cells={},spots={},left=math.huge,top=math.huge,right=-math.huge,bottom=-math.huge}
  for rail,line in pairs(data.lines) do
    local width=gym and 1 or line.width
    local half=floor(width/2)
    for d=0,line.length-1 do
      for lane=-half,half do
        if data.cells.u16(line.offset+4*(d*width+lane+half)+2)%2==0 then
          for a=-1,1 do
            for b=-1,1 do
              local x,y=Rails.spot(field,p,d+0.4*a,lane+0.4*b,rail)
              if x then
                local key=x..":"..y
                plan.cells[key]=true
                local center=a==0 and b==0
                if not plan.spots[key] or center and not plan.spots[key].center then
                  plan.spots[key]={rail=rail,x=d,y=lane,center=center}
                end
                plan.left,plan.right=math.min(plan.left,x),math.max(plan.right,x+1)
                plan.top,plan.bottom=math.min(plan.top,y),math.max(plan.bottom,y+1)
              end
            end
          end
        end
      end
    end
  end
  data.plan=plan
  return plan
end

return Rails
