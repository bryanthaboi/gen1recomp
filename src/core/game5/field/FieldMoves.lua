-- Explicit field commands run inside the current menu event. In particular,
-- starting another Game5:event here would discard the suspended bag or party.
local Services=require("src.core.game5.Services")
local Inventory=require("src.core.game5.Inventory")
local DSHooks=require("src.mods.DSHooks")
local Moves={}
local commands={[15]=true,[57]=true,[70]=true,[91]=true,[100]=true,
  [127]=true,[148]=true,[230]=true,[291]=true}

-- Fly has its own party-wide destination picker.
function Moves.supports(id) return commands[id]==true end

local function refuse(g)
  g:say("You can't use that here.")
  return false
end

-- Wellspring B1F, Mistralton 1F/2F and Challenger's Cave. Flash lasts
-- until the player leaves this map. It doesn't alter the zone's weather.
local dark={["zone:325"]=true,["zone:333"]=true,["zone:334"]=true,
  ["zone:352"]=true,["zone:353"]=true,["zone:354"]=true}

function Moves.dim(g)
  local map=g.player.map
  return dark[map]==true and g.field.litMap~=map
end

function Moves.shade(g)
  if not Moves.dim(g) then return end
  local lg=love.graphics
  lg.push("all")
  lg.setColor(0,0,0,0.48)
  lg.rectangle("fill",0,0,256,192)
  lg.pop()
end

local function encounter(g,method,cave)
  local p=g.player
  local z=g.field:zone(p.map)
  local season=p.season or g.season or 1
  local area=z and z.encounter
  local rate=area and method and g.battle:rate(area,method,season)
  local rod=method==6
  if not rate or rate<=0 or rod and math.random(100)>rate then
    g:say(rod and "Not even a nibble..." or "There appears to be nothing here...")
    return false
  end
  local terrain=rod and "fishing" or method==4 and "water" or "land"
  local id,level,form=DSHooks.encounter(g,"ZONE_"..z.id,terrain,function()
    return g.battle.data:wildSlot(math.random(100),area,method,season)
  end)
  if not id then return false end
  g.steps=0
  require("src.core.game5.Story").wild(g,{area=area,method=method,season=season,cave=cave,
    species=id,level=level,form=form})
  return true
end

function Moves.fish(g)
  local p,f=g.player,g.field
  if Inventory.count(p,447)==0 or p.rail~=nil or p.upper or p.services and p.services.dive then return refuse(g) end
  local x,y=require("src.core.game5.field.Rails").adjacent(p.x,p.y,p.dir)
  if not x or f:objectAt(p,x,y) then return refuse(g) end
  if f:attribute(p,x,y)==68 then x,y=2*x-p.x,2*y-p.y end
  local attr=f:attribute(p,x,y)
  if (attr~=63 and attr~=67) or f:objectAt(p,x,y) then return refuse(g) end
  return encounter(g,6,false)
end

function Moves.use(g,id)
  local p=g.player
  if not Moves.supports(id) or not Services.canUse(p,id) then return refuse(g) end
  if id==91 then return Services.escape(g,true) end
  if id==100 then
    if Services.teleport(g) then return true end
    return refuse(g)
  end
  if id==148 then
    if not Moves.dim(g) then return refuse(g) end
    g.field.litMap=p.map
    g:say("Flash lit up the area!")
    return true
  end
  if id==230 then return encounter(g,g.field:encounterMethod(p)) end
  if id==291 and p.services and p.services.dive then
    local Dive=require("src.core.game5.field.Dive")
    local zone=g.field:zone(p.map)
    local at=p.services.dive
    local surface=g.field:mapName(240)
    local probe=surface and at and {map=surface,x=at.x,y=at.y,dir="down",stage=p.stage,
      postgame=p.postgame,flags=p.flags,vars=p.vars,season=p.season,
      services=setmetatable({surf=surface,dive=false},{__index=p.services})}
    if not zone or zone.id<241 or zone.id>244 or not Dive.valid(p.services) or not probe
        or g.field:objectAt(probe,at.x,at.y) or g.field:tile(probe,at.x,at.y)~="floor" then
      return refuse(g)
    end
    if not g:ask("Return to the surface?") then return false end
    Dive.surface(g)
    return true
  end
  local ok,why=Services.obstacle(g,id)
  if ok then return true end
  if why=="cancelled" then return false end
  return refuse(g)
end

return Moves
