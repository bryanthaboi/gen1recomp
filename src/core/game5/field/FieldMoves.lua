-- Explicit field commands run inside the current menu event. In particular,
-- starting another Game5:event here would discard the suspended bag or party.
local Services=require("src.core.game5.Services")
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
  if id==230 then
    local options=require("src.core.game5.field.Wild").lure(g)
    if not options then
      g:say("There appears to be nothing here...")
      return false
    end
    g.steps=0
    require("src.core.game5.Story").wild(g,options)
    return true
  end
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
