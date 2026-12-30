-- Isolated Dragonspiral Tower projection & tap support (zones 208, 209, 211; #3955).
-- Pairs with host #3702 (zone:208 p.upper=true on y=9 x=6..24 and (20,17)) and
-- RailData 2ce9e5a5 (zones 209, 211) so Scene.lua and Route.lua need only minimal hooks.
-- All heights are verified from IRBO a/0/0/8[407] collision planes and skinned BMD0 geometry
-- (16 field units per tile).
local floor=math.floor

local TowerView={
  map="zone:208",
  zoneId=208,
  blockId=407,
  railZones={["zone:209"]=true,["zone:211"]=true},
}

-- Verified IRBO block 407 BMD0 surface heights (field units, 16u = 1 tile).
-- Flat kind=0: 0->0u (ground), 463->48u (column decks & west ledge), 101->86u (bridge apexes).
local flatHeight={[0]=0,[463]=48,[101]=86}

-- Verified IRBO block 407 slope tile-center surface heights.
local slopeN={[6]={[21]=15,[20]=27,[19]=43},[96]={[14]=8,[13]=23,[12]=42}}
local slopeE={[119]={[6]=52,[7]=65,[8]=80},[73]={[16]=49,[17]=58,[18]=73}}
local slopeW={[2]={[12]=81,[13]=66,[14]=56},[54]={[22]=75,[23]=62,[24]=50},[115]={[6]=40,[7]=24,[8]=8}}

-- Descending unique elevation planes for multi-level tap unprojection on block 407.
local pickLevels={86,81,80,75,73,66,65,62,58,56,52,50,49,48,43,42,40,27,24,23,21,15,8,0}

function TowerView.uses(p)
  return p~=nil and p.map==TowerView.map
end

function TowerView.usesRail(p)
  return p~=nil and TowerView.railZones[p.map]==true
end

-- Enable roof cutaway in Scene.lua on zone:208 so the player stays visible when
-- walking on the 0u ground underpasses beneath the y=9 fallen column arches.
function TowerView.cutaway(p)
  return TowerView.uses(p)
end

-- Exact region where host #3702 marks p.upper=true on block 407.
function TowerView.isUpper(x,y)
  return (y==9 and x>=6 and x<=24) or (x==20 and y==17)
end

local function block407(field,p)
  local id=field:cell(p,0,0)
  local b=id and field:block(id)
  if b and b.index==TowerView.blockId and b.grid and b.upper then return b end
end

local function cellRaw(b,x,y,upper)
  if x<0 or y<0 or x>=32 or y>=32 then return end
  local base=upper and b.upper or b.grid
  local at=base+(x+y*32)*8
  return b.r.u16(at),b.r.u16(at+2),b.r.u16(at+4),b.r.u16(at+6)
end

local function heightFor(kind,record,x,y,upper)
  if kind==0 then
    if record==463 and upper and x==20 and y==17 then return 21 end
    return flatHeight[record] or 0
  elseif kind==8 then
    local row=slopeN[record]
    return row and row[y] or 0
  elseif kind==4 then
    local row=slopeE[record]
    return row and row[x] or 0
  elseif kind==24 then
    local row=slopeW[record]
    return row and row[x] or 0
  end
  return 0
end

-- Surface height in field units (16u = 1 tile) for tile (x,y) on zone:208.
-- When upper is nil, reads the ground plane (appropriate for ground actors,
-- 48u west-spur item actor[2] at (7,19), and ramps).
function TowerView.height(field,p,x,y,upper)
  if not TowerView.uses(p) then return 0 end
  local tx,ty=floor((x or p.x)+0.5),floor((y or p.y)+0.5)
  local b=block407(field,p)
  if not b then return 0 end
  local up=upper==true
  local kind,record=cellRaw(b,tx,ty,up)
  if not kind then return 0 end
  return heightFor(kind,record,tx,ty,up)
end

-- Smoothly interpolated camera/hero elevation matching Forest.cameraHeight.
function TowerView.cameraHeight(field,p,motion)
  if not TowerView.uses(p) then return 0 end
  local h=TowerView.height(field,p,p.x,p.y,p.upper)
  local from=motion and motion.from
  if not from then return h end
  local a=TowerView.height(field,p,from.x,from.y,from.upper)
  local t=motion.duration and motion.duration>0 and math.min(1,math.max(0,motion.elapsed/motion.duration)) or 1
  return a+(h-a)*t
end

-- Screen-to-tile unprojection for Route.unproject on zone:208.
-- Tests verified surface levels from highest to lowest and returns (gx, gy, upper)
-- where upper is true only for elevated host p.upper=true cells (y=9 x=6..24, (20,17))
-- and false for lower/ground/deck cells, preventing wrong-floor taps.
function TowerView.pick(field,p,focus,at)
  if not TowerView.uses(p) then return end
  local b=block407(field,p)
  if not b then return at(0) end
  for _,h in ipairs(pickLevels) do
    local gx,gy=at(h-focus)
    local tx,ty=floor(gx+0.5),floor(gy+0.5)
    if tx>=0 and ty>=0 and tx<32 and ty<32 then
      if TowerView.isUpper(tx,ty) and h>0 then
        local kind,rec,attr,fl=cellRaw(b,tx,ty,true)
        if fl and fl%2==0 and not (attr>=61 and attr<=68) and heightFor(kind,rec,tx,ty,true)==h then
          return gx,gy,true
        end
      end
      local kind,rec,attr,fl=cellRaw(b,tx,ty,false)
      if fl and fl%2==0 and not (attr>=61 and attr<=68) and heightFor(kind,rec,tx,ty,false)==h then
        -- Non-overlapping elevated bridge tiles (x=6..10, 15..17, 24 on y=9) belong
        -- to host's upper plane even though their grid record carries the same height.
        return gx,gy,TowerView.isUpper(tx,ty) and h>0 or false
      end
    end
  end
  local gx,gy=at(-focus)
  return gx,gy,false
end

-- Plane check helper for Route.plan: when a tap specifies target.upper (boolean),
-- a path node only satisfies the goal if its plane matches.
function TowerView.matchesPlane(target,node)
  if not target or target.upper==nil then return true end
  return (node and node.upper==true)==(target.upper==true)
end

-- Verify a single-block rail tower zone (209 or 211) has valid RailData,
-- finite RailCamera frames and consistent projection at its landing & sample cells.
function TowerView.verifyRailZone(field,zoneId)
  local map="zone:"..zoneId
  if not TowerView.railZones[map] then return nil,"unsupported tower rail zone" end
  local RailCamera=require("src.core.game5.field.RailCamera")
  local data,err=field:railData(map)
  if not data then return nil,err or "missing rail data" end
  local z=field:zone(map)
  if not z or z.warpCount<2 then return nil,"missing tower warps" end
  local probe={map=map,flags={},vars={},services={objects={}}}
  local land,lerr=field:warp(probe,zoneId,0)
  if not land or land.rail==nil then return nil,lerr or "invalid landing" end
  local checked=0
  for r=0,data.count-1 do
    local ln=data.lines[r]
    local half=floor(ln.width/2)
    for d=0,ln.length-1 do
      for l=-half,half do
        local _,fl=require("src.core.game5.field.RailData").tile(data,r,d,l)
        if fl and fl%2==0 then
          local p={map=map,rail=r,x=d,y=l,dir="up",flags={},vars={},services={objects={}}}
          local cam=RailCamera.frame(field,p)
          if not cam then return nil,"nil camera on "..map.." r"..r end
          local sx,sy,k=RailCamera.project(cam,r,d,l,2)
          if not sx or sx~=sx or sy~=sy or not k or k<=0 then
            return nil,"bad projection on "..map.." r"..r
          end
          checked=checked+1
        end
      end
    end
  end
  return {zone=zoneId,lines=data.count,landing=land,projectedCells=checked}
end

return TowerView
