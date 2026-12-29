-- Overlay 10, 0x02170fec, stride 20. Blackout uses the recovery zone
-- (+4) and packed tile (+6), facing down. The exterior zone at +8 is
-- saved separately and never supplies a replacement landing.
local Opening=require("src.core.game5.script.Opening")
local ReturnPoints={}

-- Only rows with mode bit 0 set can register an indoor return point.
-- Rows 14 and 17 are exterior-only. Their packed tiles resolve to a
-- different map and a wall respectively. Keep the original row numbers.
local interiors={
  390,398,8,20,41,65,99,109,115,122,407,146,413,false,1,425,false,
}

function ReturnPoints.forZone(zone)
  for point,id in ipairs(interiors) do
    if id and id==zone then return point end
  end
end

-- Teleport leaves the player outside the registered Center (or home).
-- Only destinations with an actual return point have a usable exit.
function ReturnPoints.outside(field,p)
  local point=p.returnPoint
  local id=interiors[point==nil and 1 or point]
  if not id then return nil end
  local map=field:mapName(id)
  local zone=map and field:zone(map)
  local exit=zone and zone.warps and zone.warps[0]
  return exit and exit.zone
end

function ReturnPoints.blackout(field,p)
  local point=p.returnPoint
  local zone,x,y,dir
  if point==nil then
    -- Older profiles used the home conversation, facing up.
    zone,x,y,dir=390,6,6,"up"
  else
    zone=interiors[point]
    if not zone then return nil,"No indoor recovery point." end
    x,y,dir=7,12,"down"
    if point==1 then x,y=6,8 end
  end
  local map=field:mapName(zone)
  if not map then return nil,"Missing Black recovery map." end
  -- Keep actor and story state for collision checks, without inheriting
  -- the rail, upper plane or lift height of the departure map.
  local probe={map=map,x=x,y=y,dir=dir,stage=p.stage,postgame=p.postgame,
    flags=p.flags,vars=p.vars,services=p.services,season=p.season}
  probe=Opening.recovery(probe)
  local tile,err=field:tile(probe,x,y)
  if tile~="floor" then return nil,err or "Blocked Black recovery point." end
  return {map=map,x=x,y=y,dir=dir}
end

return ReturnPoints
