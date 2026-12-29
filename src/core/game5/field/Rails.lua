local Data=require("src.core.game5.field.RailData")
local Rails={supports=Data.supports,missing="Missing or damaged rail data. Please re-import Black."}
local direction={up=1,right=2,down=3,left=4}
local floor=math.floor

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

local function atWarp(z,rail,x,y)
  for i=0,z.warpCount-1 do
    local w=z.warps[i]
    if w.rail==rail and x>=w.x and x<w.x+w.width and y>=w.y and y<w.y+w.height then
      return w
    end
  end
end

-- Warp rectangles lie on the blocked edge of the rail grid. Walk one
-- directed step inward from their center and validate the actual landing.
function Rails.landing(field,p,map,w)
  local data,err=Rails.data(field,map)
  if not data then return nil,err end
  local x,y=w.x+floor(w.width/2),w.y+floor(w.height/2)
  if not Data.tile(data,w.rail,x,y) then return nil,"Invalid Black warp anchor" end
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
  if not flags then return "wall" end
  local obj=field:objectAt(p,x,y,rail)
  if obj and obj.kind~="sign" then return obj.kind end
  local w=atWarp(field:zone(p.map),rail,x,y)
  if w then
    if p.rail==rail and p.x==x and p.y==y then return "wall" end
    return field:warp(p,w.zone,w.anchor) or "wall"
  end
  if obj and (obj.type==1 or flags%2==1) then return "sign" end
  return flags%2==1 and "wall" or "floor"
end

function Rails.step(field,p,dir)
  local data,err=Rails.data(field,p.map)
  if not data then return "wall",nil,nil,nil,err end
  if Rails.tile(field,p,p.x,p.y,p.rail)~="floor" then return "wall" end
  local rail,x,y=advance(data,p.rail,p.x,p.y,dir)
  if not rail then return "wall" end
  local kind=Rails.tile(field,p,x,y,rail)
  return kind,x,y,rail
end

return Rails
