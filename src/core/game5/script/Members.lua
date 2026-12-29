-- Bag and party queries, gifts, trades and move services.
-- Overlay 10 command table 0x0217062c.
local Binary=require("src.import.gen5.Binary")
local DSHooks=require("src.mods.DSHooks")
local Inventory=require("src.core.game5.Inventory")
local Menu=require("src.core.game5.menu.Services")
local Party=require("src.core.game5.Party")
local Progression=require("src.core.game5.Progression")
local Scenes=require("src.core.game5.Scenes")
local bit=require("bit")
local Members={}

local function party(s) return s.g.player.party end

local function knows(mon,id)
  if mon.egg then return false end
  for _,move in ipairs(mon.moves) do if move.id==id then return true end end
  return false
end

local function own(p,mon) return mon.otId==nil or mon.otId==p.trainerId end

-- Field numbers of ARM9 0x02017e1c allowed by overlay 10 +0x17a02.
local fields={
  [0x75]=function(mon) return mon.nickname and 1 or 0 end,
  [0x77]=function() return 21 end,
  [0x99]=function(mon) return assert(mon.metLevel,"missing met level") end,
  [0x9e]=function(mon) return mon.level end,
}

-- Overlay 21 +0x3da4. The bits are in the personal record at 0x38.
local tutors={
  [0]={{6,434}},
  {{3,338},{4,307},{5,308}},
  {{0,520},{1,519},{2,518}},
}
local function taught(s,kind,mon)
  if mon.egg then return end
  local bits=s.g.battle.data.cart:member("a/0/1/6",mon.id):byte(57)
  for _,row in ipairs(assert(tutors[kind],"unknown move tutor")) do
    if bit.band(bits,2^row[1])~=0 then return row[2] end
  end
end

local function friendship(s,mon)
  return mon.friendship or s.g.battle.data:personal(mon.id,mon.form).friendship
end

-- Overlay 21 +0x3ec8.
local function candidates(s,kind,strict)
  local any,ready=false,false
  for _,mon in ipairs(party(s)) do
    if taught(s,kind,mon) then
      any=true
      if not strict or friendship(s,mon)>=255 then ready=true end
    end
  end
  return not any and 1 or not ready and 2 or 0
end

local function pick(s,title)
  local rows={}
  for i,mon in ipairs(party(s)) do rows[i]=s.g.battle:label(mon).."  Lv. "..mon.level end
  return Menu.choose(s.g,title,rows)
end

local function forget(s,mon)
  local index
  repeat
    index=Menu.move(s.g,mon,{machine=true})
    local hidden=index and Progression.hidden(s.g.battle.data,mon.moves[index].id)
    if hidden then s.g:say("HM moves can't be forgotten now.") end
  until not hidden
  return index
end

-- Overlay 10 +0x1b1c8.
local function forgotten(s,mon)
  local out,listed={},{}
  for _,row in ipairs(s.g.battle.data:personal(mon.id,mon.form).learn) do
    if row.level<=mon.level and not knows(mon,row.id) and not listed[row.id] then
      listed[row.id]=true
      out[#out+1]=row.id
    end
  end
  return out
end

local function remember(s,mon)
  local data=s.g.battle.data
  local ids,rows=forgotten(s,mon),{}
  for i,id in ipairs(ids) do rows[i]=data:move(id).name end
  while true do
    local index=Menu.choose(s.g,"Remember which?",rows)
    if not index then return false end
    local slot=#mon.moves<4 and #mon.moves+1 or forget(s,mon)
    if slot then
      assert(Progression.learn(data,mon,ids[index],slot))
      return true
    end
  end
end

-- ARM9 0x02017a20 with the table at 0x0209e298 in the order of common member 880.
local appliances={315,56,59,403,437}
local thunderShock=84

local function appliance(data,mon,form,slot)
  local function put(at,id) mon.moves[at]={id=id,pp=data:move(id).pp} end
  local new=appliances[form]
  local i=1
  while i<=#mon.moves do
    local old=false
    for _,id in ipairs(appliances) do old=old or mon.moves[i].id==id end
    if old and new then
      put(i,new)
      new=nil
    elseif old then
      table.remove(mon.moves,i)
      i=i-1
    end
    i=i+1
  end
  if new then put(#mon.moves<4 and #mon.moves+1 or slot+1,new) end
  if #mon.moves==0 then put(1,thunderShock) end
end

-- a/1/6/5 records, overlay 21 +0x19f18.
local function offer(s,id)
  local r=Binary.reader(s.g.battle.data.cart:member("a/1/6/5",id))
  return function(at) return r.u32(at) end
end

local function traded(s,id)
  local data=s.g.battle.data
  local at=offer(s,id)
  local mon=data:mon(at(0x04),at(0x0c),at(0x10),at(0x08))
  mon.form=at(0x08)~=0 and at(0x08) or nil
  mon.ivs={}
  for i=1,6 do mon.ivs[i]=at(0x0c+i*4) end
  mon.abilitySlot,mon.nature=at(0x28)+1,at(0x2c)
  mon.gender=at(0x30)<2 and at(0x30) or nil
  mon.item=at(0x4c)
  mon.maxHp=data:stat(mon,1)
  mon.hp=mon.maxHp
  mon.otId=at(0x34)
  mon.nickname,mon.otName=s.g.text:get(35,at(0x64)),s.g.text:get(35,at(0x68))
  return mon
end

local function exchange(s,index,id)
  local p,mon=s.g.player,traded(s,id)
  Scenes.cover(s.g,"field",16)
  p.party[index+1]=mon
  Party.register(p,mon)
  Scenes.reveal(s.g,16)
  Scenes.timed(s.g,"wipe",16/60)
end

function Members.offers(g,id)
  return (pcall(function() return offer({g=g},id)(0x5c) end))
end

function Members.exchange(g,id)
  local s={g=g}
  local at,index=offer(s,id),pick(s,"Pokémon")
  local mon=index and g.player.party[index]
  local gender=at(0x60)
  if not mon or mon.egg or mon.id~=at(0x5c) or gender~=2 and (mon.gender or 2)~=gender then return false end
  exchange(s,index-1,id)
  return true
end

local function setIv(s,index,field,value)
  local mon=party(s)[index+1]
  if not mon or field<0x46 or field>0x4b or value>31 then return end
  assert(mon.ivs,"missing individual values")[field-0x45]=value
  mon.iv=mon.ivs[1]
  local before=mon.maxHp
  mon.maxHp=s.g.battle.data:stat(mon,1)
  mon.hp=mon.hp==0 and 0 or math.max(1,mon.hp+mon.maxHp-before)
end

function Members.install(C)
  C[0x51]=function(s)
    local key,id=s:byte(),s:value()
    s.slots[key]=s.g.text:get(203,id)
  end
  C[0x5b]=function(s)
    local key,id=s:byte(),s:value()
    s.slots[key]=s.g.text:get(231,id)
  end
  C[0x67]=function(s)
    local id,x,y=s:value(),s:word(),s:word()
    local p=s.g.player
    if id==255 then
      s:write(x,p.x)
      return s:write(y,p.y)
    end
    for _,actor in ipairs(s.g.field:actors(p)) do
      if actor.id==id then
        s:write(x,actor.x)
        return s:write(y,actor.y)
      end
    end
    error("missing actor "..id)
  end
  C[0xb8]=function(s)
    local id,n,dest=s:value(),s:value(),s:word()
    s:write(dest,Inventory.count(s.g.player,id)>=n and 1 or 0)
  end
  C[0xb9]=function(s)
    local id,dest=s:value(),s:word()
    s:write(dest,Inventory.count(s.g.player,id))
  end
  C[0xfd]=function(s)
    local mon,n,mode=party(s)[s:value()+1],s:value(),s:word()
    if not mon or mon.egg then return end
    local now=friendship(s,mon)
    local before=now
    if mode==1 then now=now+n elseif mode==2 then now=now-n else now=n end
    assert(mode<=2,"unsupported friendship change")
    mon.friendship=math.max(0,math.min(255,now))
    DSHooks.befriended(s.g,mon,"script",before,mon.friendship)
  end
  C[0xff]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    s:write(dest,mon and mon.form or 0)
  end
  C[0x102]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    s:write(dest,mon and mon.egg and 1 or 0)
  end
  C[0x105]=function(s)
    local dest,index=s:word(),s:value()
    s:value()
    local mon=assert(party(s)[index+1],"missing party member")
    local name=require("src.core.game5.Story").nickname(s.g,mon)
    local before=s.g.battle:label(mon)
    if name then mon.nickname=name end
    s:write(dest,s.g.battle:label(mon)~=before and 1 or 0)
  end
  C[0x108]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    s:write(dest,mon and #mon.moves or 0)
  end
  C[0x109]=function(s)
    local accepted,dest,index,id=s:word(),s:word(),s:value(),s:value()
    local mon=assert(party(s)[index+1],"missing party member")
    local slot
    if id==0 then slot=Menu.move(s.g,mon,{machine=true}) else slot=forget(s,mon) end
    if slot then s:write(dest,slot-1) end
    s:write(accepted,slot and 1 or 0)
  end
  C[0x10a]=function(s)
    local dest,mon,slot=s:word(),party(s)[s:value()+1],s:value()
    local move=mon and mon.moves[slot+1]
    s:write(dest,move and move.id or 0)
  end
  C[0x10b]=function(s)
    local mon,slot,id=party(s)[s:value()+1],s:value(),s:value()
    if not mon then return end
    if id==0 then
      assert(#mon.moves>1 and mon.moves[slot+1],"missing move")
      table.remove(mon.moves,slot+1)
      return
    end
    local data=s.g.battle.data
    if slot>=4 then
      table.remove(mon.moves,1)
      slot=#mon.moves
    end
    mon.moves[math.min(slot,#mon.moves)+1]={id=id,pp=data:move(id).pp}
    DSHooks.learned(data.game,mon,id)
  end
  C[0x10c]=function(s)
    local dest,id,form,level=s:word(),s:value(),s:value(),s:value()
    if #party(s)>=6 then return s:write(dest,0) end
    local given=DSHooks.gift(s.g,{species=id,level=level})
    if given.species~=id then form=0 end
    local mon=s.g.battle.data:mon(given.species,given.level,nil,form~=0 and form or nil)
    mon.nickname=given.nickname
    local ok=require("src.core.game5.Storage").receive(s.g.player,mon)
    s:write(dest,ok and 1 or 0)
  end
  C[0x110]=function(s)
    local dest,mon,field=s:word(),party(s)[s:value()+1],s:value()
    local read=assert(fields[field],"unsupported party field")
    s:write(dest,mon and read(mon) or 0)
  end
  C[0x111]=function(s) setIv(s,s:value(),s:value(),s:value()) end
  C[0x112]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    local sum=0
    for i=1,6 do sum=sum+(mon and mon.evs and mon.evs[i] or 0) end
    s:write(dest,sum)
  end
  C[0x113]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    s:write(dest,mon and own(s.g.player,mon) and 1 or 0)
  end
  C[0x114]=function(s)
    local id,dest,count=s:value(),s:word(),0
    for _,mon in ipairs(party(s)) do
      if mon.id==id and not mon.egg then count=count+1 end
    end
    s:write(dest,count)
  end
  C[0x115]=function(s)
    local dest,id,mon=s:word(),s:value(),party(s)[s:value()+1]
    s:write(dest,mon and knows(mon,id) and 1 or 0)
  end
  C[0x116]=function(s)
    local dest,id=s:word(),s:value()
    for i,mon in ipairs(party(s)) do
      if knows(mon,id) then return s:write(dest,i-1) end
    end
    s:write(dest,6)
  end
  C[0x118]=function(s)
    local id,found,dest=s:value(),s:word(),s:word()
    for i,mon in ipairs(party(s)) do
      if mon.id==id and not mon.egg then
        s:write(found,1)
        return s:write(dest,i-1)
      end
    end
    s:write(found,0)
  end
  C[0x11b]=function(s)
    local first,second,mon=s:word(),s:word(),party(s)[s:value()+1]
    local species=mon and s.g.battle.data:personal(mon.id,mon.form)
    s:write(first,species and species.kind or 0)
    s:write(second,species and species.secondary or 0)
  end
  C[0x236]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    local data=s.g.battle.data
    if not mon or not Inventory.learns(data.cart,mon.id,337) then return s:write(dest,0xffff) end
    local n=0
    for i=1,6 do n=n+(mon.ivs and mon.ivs[i] or mon.iv)%2*2^(i-1) end
    s:write(dest,math.floor(n*15/63)+1)
  end
  C[0x237]=function(s)
    local mon,mode,dest=party(s)[s:value()+1],s:value(),s:word()
    if not mon then return s:write(dest,0) end
    local iv={}
    for i=1,6 do iv[i]=mon.ivs and mon.ivs[i] or mon.iv end
    if mode==0 then s:write(dest,iv[1]+iv[2]+iv[3]+iv[4]+iv[5]+iv[6])
    elseif mode==1 then s:write(dest,math.max(iv[1],iv[2],iv[3],iv[4],iv[5],iv[6]))
    elseif iv[mode-1] then s:write(dest,iv[mode-1]) end
  end

  C[0x1e4]=function(s)
    local kind=s:value()
    s:write(s:word(),candidates(s,kind,true))
  end
  C[0x1e5]=function(s)
    local kind,mon,dest=s:value(),party(s)[s:value()+1],s:word()
    local id=mon and taught(s,kind,mon)
    s:write(dest,not id and 1 or knows(mon,id) and 3 or friendship(s,mon)<255 and 2 or 0)
  end
  C[0x1e6]=function(s)
    local kind,mon,dest=s:value(),party(s)[s:value()+1],s:word()
    s:write(dest,mon and assert(taught(s,kind,mon),"incompatible tutor move") or 0)
  end
  C[0x1e7]=function(s)
    local kind,accepted,dest=s:value(),s:word(),s:word()
    local status=candidates(s,kind)
    if status~=0 then return s:write(accepted,status) end
    local index=pick(s,"Pokémon")
    if index then s:write(dest,index-1) end
    s:write(accepted,index and 1 or 0)
  end
  C[0x1e8]=function(s)
    local dest,mon=s:word(),party(s)[s:value()+1]
    s:write(dest,mon and #forgotten(s,mon)>0 and 1 or 0)
  end
  C[0x1e9]=function(s)
    local dest,index=s:word(),s:value()
    local mon=assert(party(s)[index+1],"missing party member")
    s:write(dest,remember(s,mon) and 0 or 1)
  end

  C[0x120]=function(s)
    local index,slot=s:value(),s:value()
    local p=s.g.player
    p.services=p.services or {visited={},claimed={},care={},objects={}}
    p.services.trades=p.services.trades or {}
    local mon=assert(p.party[index+1],"missing party member")
    p.services.trades[slot]={name=s.g.battle:label(mon),level=mon.level,nature=mon.nature,
      gender=mon.gender,abilitySlot=mon.abilitySlot}
  end
  C[0x242]=function(s)
    local slot,key=s:value(),s:value()
    local trades=s.g.player.services and s.g.player.services.trades
    local record=assert(trades and trades[slot],"missing traded Pokémon")
    s.slots[key]=type(record)=="table" and record.name or record
  end
  C[0x1bf]=function(s)
    local dest,id,index=s:word(),s:value(),s:value()
    local mon=assert(party(s)[index+1],"missing party member")
    local at=offer(s,id)
    local gender=at(0x60)
    s:write(dest,mon.egg and 1 or mon.id~=at(0x5c) and 2
      or gender~=2 and (mon.gender or 2)~=gender and 3 or 0)
  end
  C[0x1be]=function(s)
    local id,index=s:value(),s:value()
    assert(s.g.player.party[index+1],"missing party member")
    exchange(s,index,id)
  end

  -- The records of ARM9 0x0202f498 all name a distribution event as the
  -- met location.
  C[0x220]=function(s)
    s:value()
    s:value()
    s:word()
    s:write(s:word(),0)
  end
  -- Overlay 10 +0x1d85c compares a ticket that only a distribution writes.
  C[0x229]=function(s)
    s:value()
    s:write(s:word(),0)
  end
  C[0x117]=function(s)
    local index,form=s:value(),s:value()
    local p=s.g.player
    Progression.reform(s.g.battle.data,p,assert(p.party[index+1],"missing party member"),form)
  end
  C[0x11c]=function(s)
    local index,slot,form=s:value(),s:value(),s:value()
    local p,data=s.g.player,s.g.battle.data
    local mon=assert(p.party[index+1],"missing party member")
    if mon.id~=479 then return end
    assert(form<=#appliances,"unknown appliance")
    appliance(data,mon,form,slot)
    Progression.reform(data,p,mon,form)
  end
  C[0x1db]=function(s)
    local p,n=s.g.player,s:value()
    if n>=5 then return end
    p.services=p.services or {visited={},claimed={},care={},objects={}}
    p.services.personality=n
  end
  C[0x238]=function(s)
    local p,cart=s.g.player,s.g.battle.data.cart
    local machines={}
    for _,id in ipairs(Inventory.list(cart,p)) do
      local info=Inventory.info(cart,id)
      if info.pocket==2 then machines[#machines+1]=info.machine end
    end
    s:write(s:word(),#machines>0 and machines[math.random(#machines)] or 0)
  end
end

return Members
