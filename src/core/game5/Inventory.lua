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

function Inventory.add(p,id,n)
  if n==nil then n=1 end
  if not valid(id,626) or not valid(n,999) then return false,"Invalid item or amount." end
  local nextCount=Inventory.count(p,id)+n
  local unique=id==447 or id==442 or id==621 or id==626 or id>=328 and id<=425 or id>=618 and id<=620
  if nextCount>(unique and 1 or 999) then return false,"No room in the Bag." end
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

function Inventory.info(cart,id)
  if not valid(id,626) then return end
  cart.items=cart.items or {}
  if not cart.items[id] then
    local r=Binary.reader(cart:member("a/0/2/4",id))
    local pocket=bit.band(bit.rshift(r.u16(8),7),7)
    local item={price=r.u16(0)*10,pocket=pocket}
    if r.u8(12)==1 then
      -- Effort flags start at bit 3 and cross the byte boundary for
      -- Sp. Def. Wings have the additional "past 100" bit.
      local flags=r.u16(21)
      for stat=1,6 do
        local gain=r.u8(22+stat)
        if bit.band(flags,2^(stat+2))~=0 and gain>0 and gain<128 then
          item.stat,item.ev=stat,gain
          item.cap=bit.band(flags,0x200)~=0 and 255 or 100
          item.friendship={r.u8(31),r.u8(32),r.u8(33)}
          break
        end
      end
      item.cure=r.u8(16)
      item.revive=bit.band(r.u8(17),1)>0
      item.candy=bit.band(r.u8(17),4)>0
      item.stone=bit.band(r.u8(17),8)>0
      item.hp=(item.revive or bit.band(r.u8(21),4)>0) and r.u8(29) or 0
      item.singlePP=bit.band(r.u8(21),1)>0
      item.pp=bit.band(r.u8(21),3)>0 and r.u8(30) or 0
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

function Inventory.usable(cart,id)
  local own=require("src.mods.DSMechanics").itemEffect(id)
  if own then return own.field~=false end
  if id==78 or id==447 or id==442 or id==450 or id==465 or Repel.isItem(id) then return true end
  local i=Inventory.info(cart,id)
  return i and (i.machine or i.ev or i.candy or i.stone or i.revive or i.hp and (i.hp>0 or i.pp>0 or i.cure>0))
end

function Inventory.list(cart,p)
  local ids={}
  for id=1,626 do
    if Inventory.count(p,id)>0 then ids[#ids+1]=id end
  end
  local order={[0]=2,1,3,4,5}
  table.sort(ids,function(a,b)
    local x,y=order[Inventory.info(cart,a).pocket],order[Inventory.info(cart,b).pocket]
    return x<y or x==y and a<b
  end)
  return ids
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
  if amount+p.money>9999999 then return false,"Wallet is full." end
  local ok,reason=Inventory.remove(p,id,n)
  if not ok then return false,reason end
  p.money=p.money+amount
  return true,"Sold."
end

-- A swap may fail if the old item would overflow its stack. Reserve
-- that space before taking anything out of the selected stack.
function Inventory.hold(cart,p,index,id)
  local mon=p.party[index]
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
  mon.item=id
  return true,id and "Item given." or "Returned to the Bag."
end

local function medicine(data,mon,info,slot)
  if info.revive then
    if mon.hp~=0 then return false end
    mon.hp=info.hp==255 and mon.maxHp or math.max(1,math.floor(mon.maxHp/2))
    mon.status,mon.sleepTurns=nil,nil
    return true,"Revived!"
  end
  if mon.hp==0 then return false end
  local changed=false
  if info.pp>0 then
    for i,move in ipairs(mon.moves) do
      if not info.singlePP or i==slot then
        local pp=math.min(move.pp+info.pp,data:move(move.id).pp)
        if pp>move.pp then changed=true move.pp=pp end
      end
    end
    return changed,changed and "PP restored." or nil
  end
  local cures={16,1,8,4,2,2}
  if mon.status and bit.band(info.cure,cures[mon.status])~=0 then
    mon.status,mon.sleepTurns=nil,nil
    changed=true
  end
  if info.hp>0 and mon.hp<mon.maxHp then
    local hp=info.hp
    if hp==255 then hp=mon.maxHp
    elseif hp>=253 then hp=math.max(1,math.floor(mon.maxHp/(hp==254 and 2 or 4))) end
    mon.hp=math.min(mon.maxHp,mon.hp+hp)
    return true
  end
  return changed,changed and "Status restored." or nil
end

function Inventory.learns(cart,species,id)
  local info=Inventory.info(cart,id)
  local bits=cart:member("a/0/1/6",species):byte(41+math.floor(info.bit/8))
  return bit.band(bits,2^(info.bit%8))~=0
end

local function train(data,p,mon,info)
  local evs=mon.evs or {0,0,0,0,0,0}
  local total=0
  for i=1,6 do total=total+evs[i] end
  local index=info.stat
  local gain=math.min(info.ev,info.cap-evs[index],510-total)
  if gain<=0 then return false end
  evs[index]=evs[index]+gain
  mon.evs=evs
  if index==1 then
    local max=data:stat(mon,1)
    if mon.hp>0 then mon.hp=mon.hp+max-mon.maxHp end
    mon.maxHp=max
  end
  local g=require("src.mods.DSHooks").owner(p) or {battle={data=data}}
  require("src.core.game5.Friendship").raise(g,mon,"vitamin",info.friendship)
  local reason
  if data.text then
    local name=mon.nickname or data:personal(mon.id).name
    reason=data.text:get(157,55):gsub("{0102:0}",function() return name end):gsub("{010d:1}",data.text:get(180,index-1))
  end
  return true,reason
end

function Inventory.use(data,p,id,index,slot)
  local mon=p.party[index]
  if id==78 or id==447 or id==442 or id==450 or id==465 or Repel.isItem(id) or not mon or mon.egg or not Inventory.usable(data.cart,id)
      or Inventory.count(p,id)<1 then return false end
  local info=Inventory.info(data.cart,id)
  local Progression=require("src.core.game5.Progression")
  if info.machine then
    if not Inventory.learns(data.cart,mon.id,id) then return false,"Can't learn that move." end
    return Progression.learn(data,mon,info.machine,slot)
  end
  local ok,reason
  if info.ev then ok,reason=train(data,p,mon,info)
  elseif info.stone then
    ok,reason=Progression.evolve(data,p,mon,{item=id})
    if ok then reason="Evolved into "..data:personal(mon.id).name.."!" end
  elseif info.candy then ok,reason=Progression.level(data,p,mon)
  else ok,reason=medicine(data,mon,info,slot) end
  if ok then Inventory.remove(p,id) end
  return ok,reason
end

return Inventory
