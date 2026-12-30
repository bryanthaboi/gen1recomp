-- Item records describe prices, pockets and the field effects of medicine.
-- Preserve the existing battle counters as the only owners of IDs 4 and 17.
local Binary=require("src.import.gen5.Binary")
local Repel=require("src.core.game5.Repel")
local bit=require("bit")
local Inventory={}
local counters={[4]="balls",[17]="potions"}
local function valid(n,max)
  return type(n)=="number" and n%1==0 and n>=1 and n<=max
end

function Inventory.count(p,id)
  local key=counters[id]
  if key then return p[key] end
  if id==442 and p.townMap or id==(p.gender=="boy" and 621 or 626) and p.stage>=2 then return 1 end
  return p.inventory[id] or 0
end

local function set(p,id,n)
  if counters[id] then p[counters[id]]=n
  elseif id==442 then p.townMap=n>0 p.inventory[id]=nil
  else p.inventory[id]=n>0 and n or nil end
end

-- New items go behind the others, 0x02007e50.
local function append(p,id)
  local order,seen={},{[id]=true}
  local function keep(other)
    if not seen[other] and Inventory.count(p,other)>0 then order[#order+1],seen[other]=other,true end
  end
  for _,other in ipairs(p.bagOrder or {}) do keep(other) end
  for other=1,626 do keep(other) end
  order[#order+1]=id
  p.bagOrder=order
end

function Inventory.add(p,id,n)
  if n==nil then n=1 end
  if not valid(id,626) or not valid(n,999) then return false,"Invalid item or amount." end
  local nextCount=Inventory.count(p,id)+n
  local unique=id==447 or id==442 or id==621 or id==626 or id>=328 and id<=425 or id>=618 and id<=620
  if nextCount>(unique and 1 or 999) then return false,"No room in the Bag." end
  if nextCount==n then append(p,id) end
  set(p,id,nextCount)
  return true
end

function Inventory.remove(p,id,n)
  if n==nil then n=1 end
  if not valid(id,626) or not valid(n,999) or Inventory.count(p,id)<n then return false,"Not enough items." end
  if (id==621 or id==626) and p.stage>=2 then return false,"Required item." end
  set(p,id,Inventory.count(p,id)-n)
  return true
end

local function signed(n) return n>127 and n-256 or n end

function Inventory.info(cart,id)
  if not valid(id,626) then return end
  cart.items=cart.items or {}
  if not cart.items[id] then
    local r=Binary.reader(cart:member("a/0/2/4",id))
    local pocket=bit.band(bit.rshift(r.u16(8),7),7)
    local item={price=r.u16(0)*10,pocket=pocket,kind=r.u8(13),battle=bit.rshift(r.u16(8),11),use=r.u8(11),sort=r.u8(15)}
    if r.u8(12)==1 then
      item.cure=bit.band(r.u8(16),127)
      item.mist=r.u8(16)>127
      item.focus=bit.band(r.u8(20),48)>0
      -- Attack, Defense, Sp. Atk, Sp. Def, Speed and accuracy.
      item.boosts={bit.rshift(r.u8(17),4),bit.band(r.u8(18),15),bit.rshift(r.u8(18),4),
        bit.band(r.u8(19),15),bit.rshift(r.u8(19),4),bit.band(r.u8(20),15)}
      item.revive=bit.band(r.u8(17),3)==1
      item.reviveAll=bit.band(r.u8(17),2)>0
      item.candy=bit.band(r.u8(17),4)>0
      item.stone=bit.band(r.u8(17),8)>0
      item.hp=(bit.band(r.u8(17),3)>0 or bit.band(r.u8(21),4)>0) and r.u8(29) or 0
      item.singlePP=bit.band(r.u8(21),1)>0
      item.pp=bit.band(r.u8(21),3)>0 and r.u8(30) or 0
      item.ppUps=bit.band(r.u8(20),64)>0 and 1 or bit.band(r.u8(20),128)>0 and 3 or nil
      item.pastCap=bit.band(r.u8(22),2)>0
      for i=1,6 do
        local flag=i<6 and bit.band(r.u8(21),2^(i+2))>0 or i==6 and bit.band(r.u8(22),1)>0
        local amount=signed(r.u8(22+i))
        if flag and amount~=0 then
          item.effort=item.effort or {}
          item.effort[i]=amount
        end
      end
      item.friendship={}
      for i=1,3 do
        if bit.band(r.u8(22),2^(i+1))>0 then item.friendship[i]=signed(r.u8(30+i)) end
      end
    end
    if pocket==2 then
      local index=id>=618 and id-618+98 or id-328
      item.machine=Binary.reader(cart:member("menu_tables",1)).u16(index*2)
      item.bit=index<92 and index or index<98 and index+3 or index-6
    end
    cart.items[id]=item
  end
  return cart.items[id]
end

-- These act on the field and never on a Pokémon.
local fieldItems={[78]=true,[94]=true,[466]=true,[437]=true,[442]=true,[447]=true,[450]=true,[465]=true,[471]=true}

function Inventory.usable(cart,id)
  local own=require("src.mods.DSMechanics").itemEffect(id)
  if own then return own.field~=false end
  if fieldItems[id] or Repel.isItem(id) then return true end
  local i=Inventory.info(cart,id)
  return i and (i.machine or i.candy or i.stone or i.revive or i.reviveAll or i.ppUps or i.effort
    or i.hp and (i.hp>0 or i.pp>0 or i.cure>0))
end

function Inventory.list(cart,p)
  local ids={}
  for id=1,626 do
    if Inventory.count(p,id)>0 then ids[#ids+1]=id end
  end
  local order,at={[0]=2,1,3,4,5},{}
  for i,id in ipairs(p.bagOrder or {}) do at[id]=i end
  table.sort(ids,function(a,b)
    local one,two=Inventory.info(cart,a),Inventory.info(cart,b)
    local x,y=order[one.pocket],order[two.pocket]
    if x==y and one.pocket==2 then x,y=one.sort,two.sort
    elseif x==y and one.pocket~=3 then x,y=at[a] or 627,at[b] or 627 end
    return x<y or x==y and a<b
  end)
  return ids
end

-- 0x021b7f54, by kind, place in the kind and number.
function Inventory.sort(cart,ids,first,last)
  local part={}
  for i=first,last do part[#part+1]=ids[i] end
  table.sort(part,function(a,b)
    local x,y=Inventory.info(cart,a),Inventory.info(cart,b)
    if x.kind~=y.kind then return x.kind<y.kind end
    return x.sort<y.sort or x.sort==y.sort and a<b
  end)
  for i,id in ipairs(part) do ids[first+i-1]=id end
end

function Inventory.icon(cart,id)
  local r=Binary.reader(cart:member("menu_tables",2))
  local at=id*4
  return r.u16(at),r.u16(at+2)
end

-- A shop may set its own price or charge Battle Points.
function Inventory.buy(cart,p,id,n,price,points)
  local info=Inventory.info(cart,id)
  price=price or info and info.price
  if not valid(n,999) or not info or price==0 or info.pocket==4 then return false,"Not for sale." end
  if info.machine and (n>1 or Inventory.count(p,id)>0) then return false,"You already have that." end
  local wallet,key=p,"money"
  if points then wallet,key=points,"points" end
  local amount=price*n
  if amount>wallet[key] then return false,points and "Not enough BP." or "Not enough money." end
  local ok,reason=Inventory.add(p,id,n)
  if not ok then return false,reason end
  wallet[key]=wallet[key]-amount
  return true,"Purchased."
end

function Inventory.sell(cart,p,id,n)
  local info=Inventory.info(cart,id)
  if not valid(n,999) or not info or info.price==0 or info.pocket==4 or info.machine then
    return false,"Cannot sell that."
  end
  local amount=info.price*n/2
  local ok,reason=Inventory.remove(p,id,n)
  if not ok then return false,reason end
  p.money=math.min(9999999,p.money+amount)
  return true,"Sold."
end

-- A swap may fail if the old item would overflow its stack. Reserve
-- that space before taking anything out of the selected stack.
-- index is a party slot, or the Pokémon itself.
function Inventory.hold(cart,p,index,id)
  local mon=type(index)=="table" and index or p.party[index]
  if not mon or mon.egg then return false,"Invalid slot." end
  local old=mon.item~=0 and mon.item or nil
  if old==id then return false,"No change." end
  if id then
    local info=Inventory.info(cart,id)
    if not info or info.pocket==4 or info.machine or Inventory.count(p,id)==0 then
      return false,"Can't hold that item."
    end
  end
  if old then
    local ok,reason=Inventory.add(p,old)
    if not ok then return false,reason end
  end
  if id then set(p,id,Inventory.count(p,id)-1) end
  mon.item,mon.mail=id,nil
  return true,id and "Item given." or "Returned to the Bag."
end

-- Bank 157 holds the words of the party screen. The slots are in order.
function Inventory.say(data,id,...)
  local slots={...}
  local line=data.text:get(157,id):gsub("{be01:0}\n?","\f"):gsub("{be%x%x:%d+}","")
  return (line:gsub("{%x+:(%d+)}",function(n) return tostring(assert(slots[tonumber(n)+1])) end))
end

local function label(data,mon) return mon.nickname or data:personal(mon.id,mon.form).name end

local function tier(data,mon)
  local now=mon.friendship or data:personal(mon.id,mon.form).friendship
  return now,now<100 and 1 or now<200 and 2 or 3
end

-- Overlay 91 0x021be948. Returns nil if the item can't change this one.
local function effort(evs,i,amount,past)
  local now,others=evs[i],0
  for k=1,6 do if k~=i then others=others+evs[k] end end
  if amount<0 then return now>0 and math.max(0,now+amount) or nil end
  if now==255 or now>=100 and not past or now+others>=510 then return end
  local value=now+amount
  if value>100 and not past then value=100 end
  return math.min(value,510-others)
end

local cures={16,1,8,4,2,2}
local cured={[1]=71,[2]=45,[4]=47,[8]=48,[16]=46}

-- Overlay 91 0x021bdd78 and 0x021be2b4, with the words from 0x021bc350.
local function medicine(data,mon,info,slot)
  local name=label(data,mon)
  local before,changed,words=mon.hp,false,nil
  if mon.status and bit.band(info.cure,cures[mon.status])~=0 then
    mon.status,mon.sleepTurns=nil,nil
    changed,words=true,Inventory.say(data,cured[info.cure] or 51,name)
  end
  if info.hp>0 then
    if (before==0)==(info.revive or info.reviveAll) and mon.hp<mon.maxHp then
      local hp=info.hp
      if mon.maxHp==1 then hp=1
      elseif hp==255 then hp=mon.maxHp
      elseif hp>=253 then hp=math.floor(mon.maxHp/(hp==254 and 2 or 4)) end
      mon.hp=math.min(mon.maxHp,before+hp)
      changed=true
    end
    if changed then
      words=before==0 and Inventory.say(data,50,name) or Inventory.say(data,44,name,mon.hp-before)
    end
  end
  if info.ppUps then
    local move=mon.moves[slot]
    if move and (move.ppUps or 0)<3 and data:move(move.id).pp>=5 then
      local max=data:pp(move)
      move.ppUps=math.min(3,(move.ppUps or 0)+info.ppUps)
      move.pp=move.pp+data:pp(move)-max
      changed,words=true,Inventory.say(data,52,data:move(move.id).name)
    end
  elseif info.pp>0 then
    for i,move in ipairs(mon.moves) do
      if not info.singlePP or i==slot then
        local pp=math.min(move.pp+info.pp,data:pp(move))
        if pp>move.pp then changed,move.pp=true,pp end
      end
    end
    if changed then words=Inventory.say(data,49) end
  end
  local friendship,at=tier(data,mon)
  local gain=info.friendship[at] or 0
  if info.effort and not (mon.id==292 and info.effort[1]) then
    local evs={0,0,0,0,0,0}
    for i=1,6 do evs[i]=mon.evs and mon.evs[i] or 0 end
    for i,amount in pairs(info.effort) do
      local had,value=evs[i],effort(evs,i,amount,info.pastCap)
      local stat=data.text:get(180,i-1)
      if value then
        evs[i],mon.evs,changed=value,evs,true
        words=amount>0 and Inventory.say(data,55,name,stat) or Inventory.say(data,friendship==255 and 84 or 83,name,stat)
      elseif amount<0 and had==0 and friendship<255 and gain>0 then
        changed,words=true,Inventory.say(data,85,name,stat)
      end
    end
    require("src.core.game5.Progression").refresh(data,mon)
  end
  if not changed then return false end
  if gain~=0 then require("src.core.game5.Friendship").change(data.game,mon,"item",gain) end
  return true,words
end

function Inventory.learns(cart,species,id)
  local info=Inventory.info(cart,id)
  local bits=cart:member("a/0/1/6",species):byte(41+math.floor(info.bit/8))
  return bit.band(bits,2^(info.bit%8))~=0
end

-- With later the caller plays the evolution, the third result.
function Inventory.use(data,p,id,index,slot,later)
  local mon=p.party[index]
  if fieldItems[id] or Repel.isItem(id) or not mon or mon.egg or not Inventory.usable(data.cart,id)
      or Inventory.count(p,id)<1 then return false end
  local info=Inventory.info(data.cart,id)
  local Progression=require("src.core.game5.Progression")
  if info.machine then
    local name,move=label(data,mon),data:move(info.machine).name
    for _,known in ipairs(mon.moves) do
      if known.id==info.machine then return false,Inventory.say(data,43,name,move) end
    end
    if not Inventory.learns(data.cart,mon.id,id) then return false,Inventory.say(data,42,name,move) end
    local old=#mon.moves==4 and mon.moves[slot]
    local ok,reason=Progression.learn(data,mon,info.machine,slot)
    if not ok then return ok,reason end
    return true,(old and Inventory.say(data,40,name,data:move(old.id).name).."\f" or "")..Inventory.say(data,41,name,move)
  end
  local ok,reason,found
  if info.reviveAll then
    local lines={}
    for _,other in ipairs(p.party) do
      if not other.egg and other.hp==0 then
        local done,line=medicine(data,other,info)
        if done then lines[#lines+1]=line end
      end
    end
    if #lines==0 then return false end
    Inventory.remove(p,id)
    return true,table.concat(lines,"\f")
  end
  if info.stone and later then
    found=Progression.target(data,p,mon,{item=id})
    ok=found~=nil
  elseif info.stone then
    ok,reason=Progression.evolve(data,p,mon,{item=id})
    if ok then reason="Evolved into "..data:personal(mon.id).name.."!" end
  elseif info.candy then
    local _,at=tier(data,mon)
    ok,reason=Progression.level(data,p,mon,later)
    if ok and info.friendship[at] then
      require("src.core.game5.Friendship").change(data.game,mon,"item",info.friendship[at])
    end
  else ok,reason=medicine(data,mon,info,slot) end
  if ok then Inventory.remove(p,id) end
  return ok,reason,found
end

return Inventory
