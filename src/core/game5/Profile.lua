-- Only durable player state belongs here. The field and battle readers check
-- map geometry and party data against the cartridge used for this session.
local Species = require("src.core.game5.Species")
local Field = require("src.core.game5.Field")
local RelicCastle = require("src.core.game5.field.RelicCastle")
local Identity = require("src.core.game5.Identity")
local TextClip = require("src.core.TextClip")
local Version = require("src.core.Version")
local Rng = require("src.core.game5.Rng")
local Profile = {schema=2}

local function world(p)
  p.schema = Profile.schema
  p.flags, p.vars, p.badges = {}, {}, {}
  p.inventory, p.boxes, p.caught = {}, {}, {}
  p.clock = {offset=0, last=0}
  p.postgame, p.credits = false, 0
  return p
end

function Profile.new(version)
  local map,x,y,dir = Field.start()
  return world{engine="game5", version=version or "black", map=map, x=x, y=y, dir=dir,
    money=3000, trainerId=math.random(0,65535), secretId=Rng.random(65536), speed=2, mono=false,
    stage=0, gender="boy", name="", party={}, balls=0, potions=0, seen={}, playtime=0}
end

local function integer(x,low,high)
  return type(x)=="number" and x%1==0 and x>=low and x<=high
end

local function boolean(x) return type(x)=="boolean" end
local function word(x) return integer(x,0,65535) end

local function name(s,limit)
  if type(s)~="string" or #s<1 or #s>4*limit or s:find("%c") or TextClip.scrub(s)~=s then return false end
  return select(2,s:gsub("[^\128-\191]",""))<=limit
end

local function indexed(t,first,last,check)
  if type(t)~="table" then return false end
  for k,v in pairs(t) do
    if not integer(k,first,last) or not check(v) then return false end
  end
  return true
end

local function list(t,limit)
  if type(t)~="table" or #t>limit then return false end
  local count=0
  for k in pairs(t) do
    if not integer(k,1,#t) then return false end
    count=count+1
  end
  return count==#t
end

local function dex(t)
  if type(t)~="table" then return false end
  for k,v in pairs(t) do
    local id=type(k)=="string" and tonumber(k)
    if not Species.stored(id) or tostring(id)~=k or not boolean(v) then return false end
  end
  return true
end

local function keyed(t,first,last,check)
  if type(t)~="table" then return false end
  for k,v in pairs(t) do
    local id=type(k)=="string" and tonumber(k)
    if not integer(id,first,last) or tostring(id)~=k or not check(v,id) then return false end
  end
  return true
end

local function member(mon,battle)
  return type(mon)=="table" and Species.known(mon.id)
    and (mon.nickname==nil or name(mon.nickname,10))
    and list(mon.moves,4) and (mon.ivs==nil or list(mon.ivs,6))
    and (mon.mail==nil or require("src.core.game5.Mail").valid(mon.mail))
    and battle:valid(mon)
end

local function storage(p,battle)
  if p.boxNames~=nil and not keyed(p.boxNames,1,24,function(s) return name(s,8) end)
      or p.boxWallpapers~=nil and not keyed(p.boxWallpapers,1,24,function(n) return integer(n,0,23) end)
      or p.activeBox~=nil and not integer(p.activeBox,1,24)
      or p.boxCount~=nil and p.boxCount~=8 and p.boxCount~=16 and p.boxCount~=24
      or p.boxThemes~=nil and not integer(p.boxThemes,0,3) then return false end
  local team=p.battleBox
  if team~=nil then
    if type(team)~="table" or team.locked~=nil and team.locked~=true or not list(team.mons,6) then return false end
    for _,mon in ipairs(team.mons) do if not member(mon,battle) then return false end end
  end
  return true
end

local looks={[1]=true,[2]=true,[4]=true,[8]=true}
local function history(p,battle)
  local function forms(id) return id<=Species.LAST and battle.data:personal(id).forms or 31 end
  local function known(t,check)
    return t==nil or keyed(t,1,Species.MAX,function(v,id) return Species.stored(id) and p.seen[tostring(id)]==true and check(v,id) end)
  end
  return known(p.seenLooks,function(v) return integer(v,1,15) end)
    and known(p.seenShinyForms,function(v,id) return integer(v,1,2^forms(id)-1) end)
    and known(p.dexShown,function(v,id)
      return type(v)=="table" and integer(v.form,0,forms(id)-1) and looks[v.look]==true
    end)
    and known(p.dexLanguages,function(v) return integer(v,1,127) end)
    and (p.dexLast==nil or Species.stored(p.dexLast)) and (p.dexUnova==nil or p.dexUnova==true)
end

local aliases = {bedroom=true,home=true,bianca=true,lab=true,town=true,route=true}
local directions = {up=true,down=true,left=true,right=true}
local switches = {"potionGift","townMap","noScene","setStyle","noIrSave","cgear","cgearActive","relocator",
  "dexUpgrade","nationalDex","cycling"}

local function location(p,field,legacy)
  if not word(p.x) or not directions[p.dir] then return false end
  -- The field validates that this tile actually has a walkable upper plane.
  if p.upper~=nil and (legacy or p.upper~=true) then return false end
  -- The gym has several decks at the same XY. Keep the signed field
  -- height explicit so the tile check below uses the saved deck.
  if p.map=="zone:97" then
    if p.upper or p.rail~=nil or not integer(p.liftHeight,-32768,32767) then return false end
  elseif p.liftHeight~=nil then return false end
  if not aliases[p.map] then
    local id=type(p.map)=="string" and tonumber(p.map:match("^zone:(%d+)$"))
    if not word(id) or p.map~="zone:"..id or field:mapName(id)~=p.map then return false end
  end
  -- On a mixed map nil selects the ordinary grid, while 0 is a real line.
  -- Field validates the selected grid or path against the saved position.
  local required=field.isRailMap and field:isRailMap(p.map)
  if p.rail~=nil then
    if legacy or p.upper or not word(p.rail) or not integer(p.y,-32768,32767) then return false end
    if not required and not (field.supportsRail and field:supportsRail(p.map)) then return false end
  elseif required or not word(p.y) then return false end
  if legacy and (p.x>=800 or p.y>=768 or not aliases[p.map]) then return false end
  if p.map=="zone:97" or p.map=="zone:98" then
    if not require("src.core.game5.field.Lifts").available(field) then return false,"lift" end
  elseif p.map=="zone:108" then
    if not require("src.core.game5.field.CannonView").available(field) then return false,"cannon" end
  elseif p.map=="zone:114" then
    if not require("src.core.game5.field.IceGym").available(field) then return false,"ice" end
  elseif p.map=="zone:121" then
    if not require("src.core.game5.field.Dragons").available(field) then return false,"dragon" end
  elseif p.map=="zone:137" then
    -- Courtyard movement needs the ramp data even while on the grid.
    if not require("src.core.game5.field.League").available(field) then return false,"rail" end
  end
  -- Loading puts everyone who strolls back home.
  local idle=field.idle
  field.idle=false
  local tile,err=field:tile(p,p.x,p.y)
  field.idle=idle
  if p.rail~=nil and (not tile or tile=="wall") and err=="Missing or damaged rail data. Please re-import Black." then
    return false,"rail"
  end
  if tile~="floor" and tile~="grass" and not (type(tile)=="table" and field:onAnchor(p)) then return false end
  -- A walking player can stop on the rim, but the center must resolve
  -- its fall before it can become a Continue position.
  return not RelicCastle.falls(field,p,p.x,p.y,false)
end

local function valid(p,field,battle,legacy)
  local version=field.cart and field.cart.version or "black"
  if type(p)~="table" or p.version~=version or p.engine~="game5"
      or p.schema~=(legacy and 1 or Profile.schema)
      or not integer(p.speed,1,3) or not boolean(p.mono) or not integer(p.money,0,9999999)
      or not word(p.trainerId) or p.secretId~=nil and not word(p.secretId) or not integer(p.stage,0,legacy and 5 or 65535) or not name(p.name,7)
      or (p.gender~="boy" and p.gender~="girl") or not list(p.party,6)
      or not dex(p.seen) or not integer(p.balls,0,legacy and 5 or 999)
      or not integer(p.potions,0,legacy and 1 or 999)
      or type(p.playtime)~="number" or not (p.playtime>=0 and p.playtime<math.huge)
      or p.season~=nil and not integer(p.season,1,4) then return false end
  -- The cruise timer and passenger roster belong to the live event only.
  if p.royal~=nil then return false end
  if p.returnPoint~=nil and not integer(p.returnPoint,1,17) then return false end
  if p.ready~=nil and (legacy or not require("src.core.game5.menu.Ready").valid(p.ready) or #p.ready==0) then
    return false
  end
  if not require("src.core.game5.Mail").validBox(p.mailbox) then return false end
  if not require("src.core.game5.menu.Help").valid(p.help) then return false end
  if p.cgearShape~=nil and (legacy or not integer(p.cgearShape,0,4)) then return false end
  if p.repelSteps~=nil and (legacy or not integer(p.repelSteps,1,250)) then return false end
  for _,key in ipairs(switches) do
    if p[key]~=nil and not boolean(p[key]) then return false end
  end
  if p.meta~=nil then
    if type(p.meta)~="table" or not integer(p.meta.format,1,Version.saveFormat)
        or p.meta.mods~=nil and not list(p.meta.mods,65535) then return false end
    for _,mod in ipairs(p.meta.mods or {}) do
      if type(mod)~="table" or type(mod.id)~="string" or type(mod.version)~="string" then return false end
    end
  end
  if p.stage==0 and (p.starter~=nil or #p.party~=0 or p.map~="bedroom") then return false end
  if p.stage>0 and p.starter~=495 and p.starter~=498 and p.starter~=501 then return false end
  if p.stage<5 and (p.balls>0 or p.map=="route") then return false end
  local partner,alive=false,false
  for _,mon in ipairs(p.party) do
    if not member(mon,battle) then return false end
    if mon.id==p.starter then partner=true end
    if mon.hp>0 then alive=true end
  end
  -- The starter can evolve, leave the party or be another one that a mod gave.
  -- Only the oldest saves are asked for it.
  if p.stage>0 and (not alive or legacy and not partner) then return false end
  if p.globalTerminal~=nil and (legacy or not require("src.online.global.State").valid(p.globalTerminal,
      function(mon) return member(mon,battle)==true end)) then return false end
  if not legacy then
    if p.seenForms~=nil then
      if type(p.seenForms)~="table" then return false end
      for key,mask in pairs(p.seenForms) do
        -- The seen list above already requires canonical species keys.
        if p.seen[key]~=true then return false end
        local id=tonumber(key)
        local count=id<=Species.LAST and battle.data:personal(id).forms or 31
        if not integer(mask,1,2^count-1) then return false end
      end
    end
    if not storage(p,battle) or not history(p,battle) then return false end
    if p.mysteryGift~=nil and not require("src.core.game5.MysteryGift").valid(p.mysteryGift) then return false end
    if p.geonet~=nil then
      local text=require("src.core.game5.Text").new(field.cart)
      if not require("src.core.game5.script.Geonet").valid(text,p.geonet) then return false end
    end
    if p.services~=nil then
      local accepted,reason=require("src.core.game5.Services").valid(p,battle,field)
      if not accepted then return false,reason end
    end
    local function box(t) return indexed(t,1,30,function(mon) return member(mon,battle) end) end
    if not indexed(p.flags,0,65535,boolean) or not indexed(p.vars,0,65535,word)
        or not indexed(p.badges,1,8,boolean) or not dex(p.caught)
        or p.defeatedTrainers~=nil and not indexed(p.defeatedTrainers,1,615,boolean)
        or not indexed(p.inventory,1,626,function(n) return integer(n,1,999) end)
        or p.bagOrder~=nil and not indexed(p.bagOrder,1,626,function(id) return integer(id,1,626) end)
        or not indexed(p.boxes,1,24,box) or not boolean(p.postgame) or not word(p.credits)
        or type(p.clock)~="table" or not integer(p.clock.offset,-2147483648,2147483647)
        or not integer(p.clock.last,0,4294967295) then return false end
  end
  return location(p,field,legacy)
end

function Profile.member(mon,battle) return member(mon,battle)==true end

-- A bad member or out-of-range zone may also be rejected by the cart reader.
function Profile.valid(p,field,battle)
  local ok,result,reason=pcall(valid,p,field,battle,false)
  if not ok then return false end
  return result==true,reason
end

local function refit(value,data,seen)
  if type(value)~="table" or seen[value] then return end
  seen[value]=true
  if Species.known(value.id) and integer(value.level,1,100) and integer(value.maxHp,1,65535)
      and type(value.hp)=="number" and type(value.exp)=="number" and type(value.moves)=="table" then
    local max,exp=data:stat(value,1),data:personal(value.id,value.form).exp
    if max~=value.maxHp then
      if value.hp>0 then value.hp=math.max(1,math.min(max,math.ceil(value.hp*max/value.maxHp))) end
      value.maxHp=max
    end
    value.exp=math.max(exp[value.level],math.min(value.exp,(exp[value.level+1] or exp[100]+1)-1))
    for _,move in ipairs(value.moves) do move.pp=math.min(move.pp,data:pp(move)) end
  end
  for _,child in pairs(value) do refit(child,data,seen) end
end

local function lost(mon) return type(mon)=="table" and Species.lost(mon.id) end
local function gone(team)
  for _,mon in ipairs(type(team)=="table" and team or {}) do if lost(mon) then return true end end
end

-- A challenge of the Battle Subway has copies of its team. It ends when the
-- mod of one is off, and the stop of the train leads back to the platform.
local function ride(p)
  local s=type(p.services)=="table" and p.services.activities
  if type(s)~="table" then return end
  local run,wifi=type(s.run)=="table" and s.run or {},type(s.wifi)=="table" and s.wifi or {}
  local room=type(wifi.room)=="table" and type(wifi.room.trainers)=="table" and wifi.room.trainers or {}
  if type(wifi.result)=="table" and gone(wifi.result.team) then wifi.result=nil end
  local ended=gone(run.team)
  for _,one in ipairs(room) do
    if type(one)=="table" and gone(one.team) then
      wifi.room,ended=nil,ended or run.platform==73
    end
  end
  if not ended then return end
  s.run=nil
  if s.stop==nil then return end
  s.stop=nil
  if type(p.vars)=="table" then p.vars[0x4133]=0 end
  if p.map=="zone:76" then p.map,p.x,p.y,p.dir="zone:"..run.platform,11,15,"right" end
end

-- As on the other games (SaveData.lua), Pokémon whose mod is off wait in
-- orphaned.mons and go to the Boxes once their species is back.
function Profile.reclaim(p)
  if type(p)~="table" or p.engine~="game5" or type(p.party)~="table" or type(p.boxes)~="table" then return end
  local waiting=type(p.orphaned)=="table" and type(p.orphaned.mons)=="table" and p.orphaned.mons or {}
  local out={}
  ride(p)
  local care=type(p.services)=="table" and type(p.services.care)=="table" and p.services.care or {}
  for i=#care,1,-1 do
    if type(care[i])=="table" and lost(care[i].mon) then
      out[#out+1]=table.remove(care,i).mon
      -- Its Egg needs both parents.
      p.services.eggWaiting=nil
      if type(p.vars)=="table" then p.vars[0x4139]=0 end
    end
  end
  for _,group in ipairs({p.party,type(p.battleBox)=="table" and p.battleBox.mons or {}}) do
    for i=#group,1,-1 do if lost(group[i]) then out[#out+1]=table.remove(group,i) end end
  end
  for _,box in pairs(p.boxes) do
    for i,mon in pairs(type(box)=="table" and box or {}) do if lost(mon) then out[#out+1],box[i]=mon,nil end end
  end
  -- Somebody has to be able to battle.
  local ready=#out==0
  for _,mon in ipairs(p.party) do ready=ready or type(mon)=="table" and (mon.hp or 0)>0 end
  local function able(mon) return not ready and type(mon)=="table" and not mon.egg end
  local function board(rested)
    for box=1,ready and 0 or 24 do
      for i=1,30 do
        local mon=p.boxes[box] and p.boxes[box][i]
        if able(mon) and (rested or (mon.hp or 0)>0) and #p.party<6 then
          if rested then mon.hp=mon.maxHp end
          p.party[#p.party+1],p.boxes[box][i],ready=mon,nil,true
        end
      end
    end
  end
  board()
  for _,mon in ipairs(p.party) do if able(mon) then mon.hp,ready=mon.maxHp,true end end
  board(true)
  for _,mon in ipairs(waiting) do
    local free
    for box=1,type(mon)=="table" and Species.known(mon.id) and 24 or 0 do
      for i=1,30 do if not free and not (p.boxes[box] and p.boxes[box][i]) then free={box,i} end end
    end
    if free then
      p.boxes[free[1]]=p.boxes[free[1]] or {}
      p.boxes[free[1]][free[2]]=mon
    else out[#out+1]=mon end
  end
  p.orphaned=#out>0 and {mons=out,items=p.orphaned and p.orphaned.items} or nil
end

-- Operate only on a decoded copy. Never repair an invalid save by filling in
-- missing current fields or writing defaults over its original bytes.
function Profile.restore(p,field,battle)
  if type(p)~="table" then return nil,"damaged" end
  local format=type(p.meta)=="table" and p.meta.format
  if type(p.schema)=="number" and p.schema>Profile.schema
      or type(format)=="number" and format>Version.saveFormat then return nil,"future" end
  p.options=nil
  Profile.reclaim(p)
  if p.schema==1 then
    local ok,result=pcall(valid,p,field,battle,true)
    if not ok or not result then return nil,"damaged" end
    world(p)
    for _,mon in ipairs(p.party) do p.caught[tostring(mon.id)]=true end
    require("src.core.game5.script.Opening").sync(p)
  end
  local cart=battle and battle.data and battle.data.cart
  if p.contentEdited or cart and cart.edits then pcall(refit,p,battle.data,{}) end
  p.contentEdited=nil
  local accepted,reason=Profile.valid(p,field,battle)
  if not accepted then return nil,reason or "damaged" end
  if battle and battle.data then Identity.restore(battle.data,p) end
  return require("src.core.game5.script.Opening").restore(p)
end

return Profile
