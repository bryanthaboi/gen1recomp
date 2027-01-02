-- Durable overworld state belongs to this trainer. A loaded game may have
-- crossed a midnight or month boundary while the application was closed.
local Species = require("src.core.game5.Species")
local DSHooks = require("src.mods.DSHooks")
local DSWorld = require("src.mods.DSWorld")
local BlackCity = require("src.core.game5.field.BlackCity")
local TownMap = require("src.core.game5.menu.TownMap")
local Services = {}
local function state(p)
  if not p.services then
    p.services={visited={},claimed={},care={},objects={}}
  end
  return p.services
end

Services.care=state

-- Snow changes the routes through the mountain and the city. Keep their
-- connecting rooms together so a detour cannot close the return path.
local snowRoute={
  ["zone:199"]=true,["zone:200"]=true,["zone:201"]=true,["zone:202"]=true,
  ["zone:203"]=true,["zone:204"]=true,["zone:113"]=true,
}

local function noon(date) return os.time{year=date.year,month=date.month,day=date.day,hour=12} end

local function daysBetween(last,date)
  return math.max(1,math.floor((noon(date)-noon(os.date("*t",last)))/86400+0.5))
end

local function clock(p,now)
  local s=state(p)
  local c=p.clock
  if not c then c={offset=0,last=0} p.clock=c end
  local timestamp=math.max(c.last,math.min(4294967295,(now or os.time())+c.offset))
  local date=os.date("*t",timestamp)
  local day=date.year*1000+date.yday
  local month=date.year*12+date.month
  if s.day~=day then
    if s.day~=nil then require("src.core.game5.script.Postgame").resetDaily(p) end
    if s.day~=nil then
      require("src.core.game5.field.Outbreak").daily(s)
      require("src.core.game5.Pokerus").passed(p.party,daysBetween(c.last,date))
    end
    s.day,s.claimed=day,{}
  end
  if not p.season or s.month and s.month~=month then
    local season=(date.month-1)%4+1
    if p.season and p.season~=season and (p.season==4 or season==4) and snowRoute[p.map] then
      -- Leave the season change pending until exit, including across saves.
      -- The calendar and the daily reward reset above keep advancing.
      month=s.month
    else p.season=season end
  end
  c.last,s.month=timestamp,month
  return s
end

function Services.daily(g,id,now)
  local s=clock(g.player,now)
  if s.claimed[id] then return false end
  s.claimed[id]=true
  return true
end

-- Travel uses the outdoor zone's own start coordinate. A map becomes a
-- destination on arrival if it has a Center exit or is the home town.
-- Unity Tower and Victory Road are the two arrivals without a town,
-- overlay 10 0x02170fec.
local lone={[147]=true,[214]=true}
local function destination(field,z)
  if z and lone[z.id] then return true end
  if not z or z.indoor then return false end
  if field:mapName(z.id)=="town" then return true end
  for i=0,z.warpCount-1 do
    local nextZone=field:zone(field:mapName(z.warps[i].zone))
    if nextZone and nextZone.area==211 then return true end
  end
  return false
end

function Services.visit(g,now)
  local p=g.player
  local s=clock(p,now)
  g.season=p.season
  if s.surf and (s.surf~=p.map or p.rail~=nil or g.field.water and p.x and p.y
      and not g.field:water(p,p.x,p.y)) then s.surf=nil end
  if s.strength~=p.map then s.strength=nil end
  local z=g.field.zone and g.field:zone(p.map)
  if s.dive and g.field.zone and (not z or z.id<241 or z.id>248) then s.dive=nil end
  if not z or not z.warps then return end
  -- Overlay 10 +0x9204 runs on every change of zone.
  if g.roamZone and g.roamZone~=z.id then require("src.core.game5.field.Roamers").moveAll(g) end
  g.roamZone=z.id
  if g.weather and g.weather.map~=p.map then g.weather=nil end
  BlackCity.visit(g,z.id,os.date("*t",p.clock.last))
  require("src.core.game5.field.Dark").arrive(g)
  if destination(g.field,z) then s.visited[z.id]=true end
  if z.matrix.owners or not (z.encounter or z.escape) then
    s.escape=nil
  elseif not s.escape then
    for i=0,z.warpCount-1 do
      local w=z.warps[i]
      local outside=g.field:zone(g.field:mapName(w.zone))
      if outside and outside.matrix.owners then
        s.escape={zone=w.zone,anchor=w.anchor}
        break
      end
    end
  end
end

function Services.user(p,moveId)
  return DSWorld.moveUser(DSHooks.owner(p),moveId,function()
    for _,mon in ipairs(p.party) do
      if not mon.egg then
        for _,move in ipairs(mon.moves) do
          if move.id==moveId then return mon end
        end
      end
    end
  end)
end

function Services.canUse(p,moveId) return Services.user(p,moveId)~=nil end

function Services.destinations(g)
  local list={}
  state(g.player)
  local ok,places=pcall(TownMap.places,g.cart)
  for _,place in ipairs(ok and places or {}) do
    if TownMap.landing(g.player,place) then
      list[#list+1]={zone=place.zone,name=TownMap.name(g,place)}
    end
  end
  table.sort(list,function(a,b) return a.zone<b.zone end)
  return list
end

-- These transfers bypass Script.enter. Clear map-local state only after
-- checking the destination and getting any required confirmation.
local function travel(g,target)
  local p=g.player
  if p.services then p.services.surf=nil end
  if target.map~=p.map then require("src.core.game5.script.Script").resetLocal(p) end
  g:place(target)
  return true
end

local function land(g,id)
  local p=g.player
  local map=id and g.field:mapName(id)
  local z=map and g.field:zone(map)
  if not z then return false end
  -- Header +0x24 is a rail in Castelia City and Victory Road.
  local rail=g.field.isRailMap and g.field:isRailMap(map)
  local services=p.services and setmetatable({surf=false,dive=false},{__index=p.services}) or nil
  local landing={map=map,rail=rail and z.x or nil,x=rail and z.startHeight or z.x,y=z.y,dir="down",stage=p.stage,flags=p.flags,vars=p.vars,
    townMap=p.townMap,services=services,season=p.season,postgame=p.postgame}
  local tile=g.field:tile(landing,landing.x,landing.y)
  if tile~="floor" and tile~="grass" then return false end
  if z.id==136 and map~=p.map then
    -- The League's fresh arrival runs member 272 e4 before e7. It
    -- owns the challenge reset and guard setup, including after a loss.
    local season,steps=g.season,g.steps
    local ok,err=require("src.core.game5.script.Script").enter(g,z,true,landing)
    g.scriptError=err
    if not ok then
      g.season,g.steps=season,steps
      return false,err
    end
    return true
  end
  return travel(g,landing)
end

function Services.fly(g,id)
  local p=g.player
  if not Services.canUse(p,19) then return false end
  local open=false
  for _,place in ipairs(Services.destinations(g)) do open=open or place.zone==id end
  if not open then return false end
  local from=g.field:zone(p.map)
  -- Overlay 10 0x0215e908.
  if not from or not from.fly then return false end
  return land(g,id)
end

-- Teleport arrives outside the last place that healed the party.
function Services.recovery(g)
  local id=require("src.core.game5.field.ReturnPoints").exterior(g.player)
  local map=id and g.field:mapName(id)
  if not (map and g.field:zone(map)) then return end
  return function() return land(g,id) end
end

-- Keep the entrance through deeper floors. Resolve the return anchor again
-- at use time, since a script may have changed the landing tile.
function Services.exit(g)
  local exit=state(g.player).escape
  -- Zone header +0x1e, bit 12.
  local zone=g.field:zone(g.player.map)
  if not zone or not zone.escape then return end
  if state(g.player).dive then return function() return require("src.core.game5.field.Dive").surface(g) end end
  local target=exit and g.field:warp(g.player,exit.zone,exit.anchor)
  return target and function() return travel(g,target) end
end

function Services.escape(g)
  local p=g.player
  local inventory=require("src.core.game5.Inventory")
  local leave=Services.exit(g)
  if inventory.count(p,78)==0 then return false end
  if not leave then
    g:say(g.battle:msg(3,56,p.name))
    return false
  end
  local message=g.battle:msg(3,63,p.name,g.text:get(54,78))
  if not inventory.remove(p,78) then return false end
  g:say(message)
  return leave()
end

function Services.heal(g)
  local p=g.player
  g.battle:heal(p)
  for _,mon in ipairs(p.party) do mon.status,mon.sleepTurns=nil,nil end
  if p.map=="zone:398" and p.vars[0x407b]==1 then p.vars[0x407b]=2 end
end

-- Day Care uses a stored copy of the original level for the withdrawal
-- price. Experience and replacement moves follow the species tables.
function Services.deposit(g,slot)
  local p=g.player
  local care=state(p).care
  local mon=p.party[slot]
  if not mon or #care>=2 or mon.egg then return false end
  for i,other in ipairs(p.party) do
    if i~=slot and not other.egg and other.hp>0 then
      care[#care+1]={mon=table.remove(p.party,slot),level=mon.level}
      require("src.core.game5.Progression").land(g.battle.data,mon)
      return true
    end
  end
  return false
end

function Services.withdraw(g,slot)
  local p=g.player
  local care=state(p).care
  if not care[slot] or #p.party>=6 then return false end
  p.party[#p.party+1]=table.remove(care,slot).mon
  return true
end

local function learn(data,mon,id)
  for _,move in ipairs(mon.moves) do if move.id==id then return end end
  if #mon.moves==4 then table.remove(mon.moves,1) end
  mon.moves[#mon.moves+1]={id=id,pp=data:move(id).pp}
end

function Services.step(g,now)
  local p=g.player
  local s=clock(p,now)
  g.season=p.season
  for _,entry in ipairs(s.care) do
    local mon,data=entry.mon,g.battle.data
    if mon.level<100 then
      local species=data:personal(mon.id)
      mon.exp=mon.exp+1
      if mon.exp>=species.exp[mon.level+1] then
        mon.level=mon.level+1
        local hp=data:stat(mon,1)
        if mon.hp>0 then mon.hp=mon.hp+hp-mon.maxHp end
        mon.maxHp=hp
        for _,move in ipairs(species.learn) do
          if move.level==mon.level then learn(data,mon,move.id) end
        end
      end
    end
  end
  if require("src.core.game5.Clock").period(g)>=3 then
    for _,mon in ipairs(p.party) do require("src.core.game5.Progression").land(g.battle.data,mon) end
  end
  require("src.core.game5.Breeding").step(g,s)
  require("src.core.game5.Friendship").step(g,s)
end

local function object(g,obj)
  local s=state(g.player)
  local map=g.player.map
  s.objects[map]=s.objects[map] or {}
  local record=s.objects[map]
  record[obj.id]=record[obj.id] or {}
  return record[obj.id]
end

-- A move from the party screen has its user and asks nothing.
local function move(g,id)
  local Moves=require("src.core.game5.field.Moves")
  local mon=g.fieldMove or Services.user(g.player,id)
  if not mon then
    Moves.refuse(g,id)
    return false
  end
  if not g.fieldMove and not Moves.ask(g,id) then return false end
  Moves.show(g,id,mon)
  return true
end

local function push(g,obj,dx,dy)
  local p=g.player
  local x,y=obj.x+dx,obj.y+dy
  local s=state(p)
  if s.strength~=p.map then
    if not move(g,70) then return end
    s.strength=p.map
    g:say(require("src.core.game5.field.Moves").line(g,11,g.fieldMove or Services.user(p,70)))
    return
  end
  local size=g.field.solids[obj.model]
  local sinks=true
  for cy=y-size.depth+1,y do
    for cx=x,x+size.width-1 do
      local tile=not g.field:covers(obj,cx,cy) and g.field:tile(p,cx,cy)
      local hole=g.field:attribute(p,cx,cy)==29 and not g.field:filled(p,cx,cy)
      if tile and tile~="floor" and not (hole and not g.field:objectAt(p,cx,cy)) then return end
      sinks=sinks and hole
    end
  end
  local change=object(g,obj)
  change.x,change.y,change.sunk=x,y,sinks
  DSWorld.boulder(g,obj.id,x,y)
end

local function probeTile(field,p,x,y,surf)
  local services=setmetatable({surf=surf or false,dive=false},{__index=state(p)})
  local probe=setmetatable({x=x,y=y,services=services},{__index=p})
  return field:tile(probe,x,y)
end

local desks={["zone:67"]=true,["zone:68"]=true,["zone:69"]=true,["zone:70"]=true,
  ["zone:71"]=true,["zone:72"]=true,["zone:73"]=true,["zone:77"]=true}

-- The move that works on what the player faces.
function Services.faces(g)
  local p,field=g.player,g.field
  if p.rail~=nil or p.upper then return end
  local d=({up={0,-1},down={0,1},left={-1,0},right={1,0}})[p.dir]
  local x,y=p.x+d[1],p.y+d[2]
  local obj=field:objectAt(p,x,y)
  if obj then
    if obj.script==10004 and obj.model==108 then return 15 end
    if obj.script==10000 and (obj.model==8195 or obj.model==8197) then return 70 end
    return
  end
  local s,attr=state(p),field:attribute(p,x,y)
  if s.dive then return end
  if s.surf~=p.map then
    if attr==65 or attr==68 then x,y=x+d[1],y+d[2] end
    if field:water(p,x,y) and not field:objectAt(p,x,y) and probeTile(field,p,x,y,p.map)=="floor" then
      return 57
    end
    return
  end
  if select(3,require("src.core.game5.field.Moves").fall(g)) then return 127 end
  local z=field:zone(p.map)
  if z and require("src.core.game5.field.Dive").spot(z.id,p.x,p.y) then return 291 end
end

function Services.apply(g,id,mon)
  local p=g.player
  local d=({up={0,-1},down={0,1},left={-1,0},right={1,0}})[p.dir]
  if id==70 then state(p).strength=nil end
  g.fieldMove=mon
  local done=Services.interact(g,nil,p.x+d[1],p.y+d[2])
  g.fieldMove=nil
  return done
end

-- Called inside the same event coroutine as other conversations. A counter
-- separates the player from the nurse, attendants and Day Care owner.
function Services.interact(g,kind,x,y)
  local p,field=g.player,g.field
  if not field.attribute or not x or not y then return false end
  local attr=field:attribute(p,x,y)
  local dx,dy=x-p.x,y-p.y
  if math.abs(dx)+math.abs(dy)~=1 then return false end
  if attr==214 then
    require("src.core.game5.Apps").pc(g)
    return true
  end
  local obj=field:objectAt(p,x,y)
  if not obj and attr==212 then obj=field:objectAt(p,x+dx,y+dy) end
  if obj and desks[p.map] then
    local desk=require("src.core.game5.activities.Desk")
    if desk.interact(g,state(p),field:zone(p.map).id,obj) then return true end
  end
  if obj and obj.script==2101 then
    require("src.core.game5.field.UnionRoom").reception(g)
  elseif obj and obj.script==2100 then
    local function line(id)
      return g.text:get(346,id,true):gsub("{be01:0}\n?","\f"):gsub("\f$","")
    end
    local intro,prompt=line(0):match("^(.*)\f(.-)$")
    g:say(intro)
    if g:ask(prompt) then
      g:say(line(6))
      require("src.core.game5.field.Nurse").heal(g,obj)
      Services.heal(g)
      -- Script member 855 +0x0166
      if not p.flags[0x65] and require("src.core.game5.Pokerus").inParty(p.party) then
        p.flags[0x65]=true
        g:say(line(12))
        return true
      end
      g:say(line(7))
    end
    g:say(line(8))
  elseif obj and obj.model==77 and field:zone(p.map).area==211
    and not require("src.core.game5.script.Shops").available(g.cart) then
    require("src.core.game5.Apps").shop(g)
  elseif obj and obj.script==10004 and obj.model==108 then
    if move(g,15) then object(g,obj).cut=true end
  elseif obj and obj.script==10000 and (obj.model==8195 or obj.model==8197) then
    push(g,obj,dx,dy)
  elseif not obj and not p.upper and attr==64 and select(3,require("src.core.game5.field.Moves").fall(g)) then
    if move(g,127) then require("src.core.game5.field.Moves").cross(g) end
  elseif not obj and not p.upper and state(p).surf==p.map then
    local z=field:zone(p.map)
    if z and require("src.core.game5.field.Dive").spot(z.id,p.x,p.y) then
      if not move(g,291) then return true end
      require("src.core.game5.field.Dive").descend(g)
    elseif attr==68 or attr==65 or field:water(p,x,y) then
      local s=state(p)
      local tx,ty=x,y
      -- Overlay 21 0x021ab2e8: the player crosses a shore in one move.
      if attr==68 or attr==65 then tx,ty=x+dx,y+dy end
      local wet=field:water(p,tx,ty)
      if field:objectAt(p,tx,ty) or wet then return true end
      local tile=probeTile(field,p,tx,ty,false)
      if tile=="floor" or tile=="grass" then
        p.x,p.y,s.surf=tx,ty,nil
        require("src.core.game5.field.Ride").tune(g)
      end
    else return false end
  elseif not obj and not p.upper and (attr==68 or attr==65 or field:water(p,x,y)) then
    local s=state(p)
    if s.dive then return false end
    local tx,ty=x,y
    -- Overlay 21 0x021ab2e8: the player crosses a shore in one move.
    if attr==68 or attr==65 then tx,ty=x+dx,y+dy end
    local wet=field:water(p,tx,ty)
    if field:objectAt(p,tx,ty) then return true end
    if not s.surf and wet and probeTile(field,p,tx,ty,p.map)=="floor" and move(g,57) then
      p.x,p.y,s.surf,p.cycling=tx,ty,p.map,nil
      require("src.core.game5.field.Ride").tune(g)
    end
  else return false end
  return true
end

local function integer(x,lo,hi)
  return type(x)=="number" and x%1==0 and x>=lo and x<=hi
end
local dirs={up=true,down=true,left=true,right=true}

function Services.valid(p,battle,field)
  local s=p.services
  if type(s)~="table" or type(s.care)~="table" or #s.care>2 or type(s.objects)~="table"
    or type(s.visited)~="table" or type(s.claimed)~="table"
    or s.day~=nil and not integer(s.day,0,9999366)
    or s.month~=nil and not integer(s.month,0,120000)
    or s.surf~=nil and s.surf~=p.map
    or s.flash~=nil and s.flash~=true
    or s.strength~=nil and type(s.strength)~="string" then return false end
  if not require("src.core.game5.field.Dive").valid(s) then return false end
  if s.card~=nil and not require("src.core.game5.CardData").valid(s.card) then return false end
  if s.fame~=nil then
    if type(s.fame)~="table" or not integer(s.fame.at,0,4294967295) or type(s.fame.party)~="table"
      or #s.fame.party<1 or #s.fame.party>6 then return false end
    for _,id in ipairs(s.fame.party) do if not Species.stored(id) then return false end end
  end
  if s.coaster~=nil and not require("src.core.game5.field.Coaster").valid(s.coaster) then return false end
  if s.stones~=nil and not require("src.core.game5.field.Stones").valid(p,field) then return false end
  if s.dragons~=nil and not require("src.core.game5.field.Dragons").valid(s.dragons) then return false end
  if s.postgame~=nil and not require("src.core.game5.script.Postgame").valid(s.postgame) then return false end
  if s.activities~=nil and not require("src.core.game5.activities.Desk").valid(s.activities,battle) then
    return false
  end
  if s.tickets~=nil and not require("src.core.game5.script.Giveaways").valid(s.tickets) then return false end
  if s.roamers~=nil and not require("src.core.game5.field.Roamers").valid(s.roamers,battle) then return false end
  if not require("src.core.game5.script.Phrases").valid(s.phrases) then return false end
  local records=require("src.core.game5.script.Records")
  if not records.valid(s.partners,s.exchanges) or not records.answers(s.answers) then return false end
  if s.survey~=nil and not require("src.core.game5.script.CityActivities").valid(s.survey) then return false end
  if s.dream~=nil and not require("src.core.game5.script.DreamForest").valid(s.dream) then return false end
  if s.linkReturn~=nil and not require("src.core.game5.script.Entralink").valid(field,s.linkReturn) then return false end
  if s.tower~=nil then
    local text=require("src.core.game5.Text").new(field.cart)
    if not require("src.core.game5.script.UnityTower").valid(text,s.tower) then return false end
  end
  if s.city~=nil and not BlackCity.valid(s.city,p.version) then return false end
  for _,key in ipairs({"signs","warps"}) do
    if s[key]~=nil and type(s[key])~="table" then return false end
    for map,signs in pairs(s[key] or {}) do
      if type(map)~="string" or type(signs)~="table" then return false end
      for id,pos in pairs(signs) do
        if not integer(id,0,254) or type(pos)~="table" or not integer(pos.x,0,65535)
          or not integer(pos.y,0,65535) or not integer(pos.height,0,65535) then return false end
      end
    end
  end
  if s.shipGone~=nil and s.shipGone~=true then return false end
  if s.removed~=nil then
    if type(s.removed)~="table" or type(s.removed.map)~="string" or type(s.removed.ids)~="table" then return false end
    for id,v in pairs(s.removed.ids) do if not integer(id,0,255) or v~=true then return false end end
  end
  if s.eggWaiting~=nil and s.eggWaiting~=true or s.eggSteps~=nil and not integer(s.eggSteps,0,16)
    or s.hatchSteps~=nil and not integer(s.hatchSteps,0,256)
    or s.friendSteps~=nil and not integer(s.friendSteps,0,127)
    or s.outbreak~=nil and not integer(s.outbreak,0,16) then return false end
  if not require("src.core.game5.field.Phenomena").valid(s,integer) then return false end
  if s.personality~=nil and not integer(s.personality,0,4) then return false end
  if s.trades~=nil then
    if type(s.trades)~="table" then return false end
    for slot,record in pairs(s.trades) do
      if not integer(slot,0,255) or type(record)~="string" and (type(record)~="table"
        or type(record.name)~="string" or not integer(record.level,1,100)
        or record.nature~=nil and not integer(record.nature,0,24)
        or record.gender~=nil and not integer(record.gender,0,1)
        or record.abilitySlot~=nil and not integer(record.abilitySlot,0,3)) then return false end
    end
  end
  if s.escape~=nil and (type(s.escape)~="table" or not integer(s.escape.zone,0,4095)
    or not integer(s.escape.anchor,0,255)) then return false end
  for id,v in pairs(s.visited) do if not integer(id,0,4095) or v~=true then return false end end
  for id,v in pairs(s.claimed) do if not integer(id,0,65535) or v~=true then return false end end
  for i,entry in pairs(s.care) do
    if not integer(i,1,#s.care) or type(entry)~="table" or not battle:valid(entry.mon)
      or not integer(entry.level,1,entry.mon.level) then return false end
  end
  for map,objects in pairs(s.objects) do
    if type(map)~="string" or type(objects)~="table" then return false end
    local railOnly=field and field.isRailMap and field:isRailMap(map)
    local hasRails=railOnly or field and field.supportsRail and field:supportsRail(map)
    local zone=hasRails and field:zone(map)
    for id,obj in pairs(objects) do
      if not integer(id,0,65535) or type(obj)~="table"
        or obj.dir~=nil and not dirs[obj.dir] or obj.cut~=nil and obj.cut~=true
        or obj.sunk~=nil and type(obj.sunk)~="boolean" then return false end
      -- A plaza can have grid actors and rail actors in the same scene.
      local actor=zone and zone.actors[id]
      if railOnly or actor and actor.rail then
        -- A saved pose without an explicit rail inherits the actor's
        -- original line, exactly as it does when the field is rebuilt.
        if not actor or not actor.rail or obj.rail~=nil and obj.rail~=actor.rail
          or obj.cut or obj.sunk or not integer(obj.x,0,65535) or not integer(obj.y,-32768,32767) then
          return false
        end
        local data=field:railData(map)
        if not data then return false,"rail" end
        if not require("src.core.game5.field.RailData").tile(data,actor.rail,obj.x,obj.y) then return false end
      elseif obj.rail~=nil or not obj.cut and not (integer(obj.x,0,65535) and integer(obj.y,0,65535)) then
        return false
      end
    end
  end
  return true
end

return Services
