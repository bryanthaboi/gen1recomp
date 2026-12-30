-- overlay 10 +0x2d3c
local Base64=require("src.core.Base64")
local Binary=require("src.import.gen5.Binary")
local Identity=require("src.core.game5.Identity")
local Inventory=require("src.core.game5.Inventory")
local Ribbons=require("src.core.game5.Ribbons")
local Rng=require("src.core.game5.Rng")
local Text=require("src.core.game5.Text")
local TextClip=require("src.core.TextClip")
local dice=require("src.core.game5.battle.Random").dice
local MysteryGift={slots=12}

local size=0xcc
local liberty,capsule=574,533
-- overlay 10 +0x1af08
local ribbons={[0]=105,106,107,108,51,52,44,47,48,49,50,102,103,104,46}
local read={}

local function integer(x,low,high)
  return type(x)=="number" and x%1==0 and x>=low and x<=high
end

local function string16(r,at,limit)
  local out={}
  for i=0,limit-1 do
    local c=r.u16(at+2*i)
    if c==0xffff then break end
    if c<32 or c>=0xd800 and c<0xe000 then return nil,"text" end
    out[#out+1]=Text.character(c)
  end
  local s=table.concat(out)
  if TextClip.scrub(s)~=s then return nil,"text" end
  return s~="" and s or nil
end

local function parse(bytes)
  if type(bytes)~="string" or #bytes~=size then return end
  local r=Binary.reader(bytes)
  local card={id=r.u16(0xb0),kind=r.u8(0xb3),place=r.u8(0xb2)}
  local title,bad=string16(r,0x60,37)
  if bad or not title or not integer(card.id,1,2047) then return end
  card.title=title
  if card.kind==2 then
    card.item=r.u32(0)%65536
    return card.item>=1 and card.item<=626 and card or nil
  elseif card.kind~=1 then return end
  card.otId,card.origin,card.pid=r.u32(0),r.u8(4),r.u32(8)
  card.ball,card.held,card.species,card.form=r.u16(0x0e),r.u16(0x10),r.u16(0x1a),r.u8(0x1c)
  card.nature,card.gender,card.ability,card.shine=r.u8(0x34),r.u8(0x35),r.u8(0x36),r.u8(0x37)
  card.eggLocation,card.metLocation,card.metLevel=r.u16(0x38),r.u16(0x3a),r.u8(0x3c)
  card.otGender,card.level,card.egg=r.u8(0x5a),r.u8(0x5b),r.u8(0x5c)~=0
  local badName,badOwner
  card.nickname,badName=string16(r,0x1e,11)
  card.otName,badOwner=string16(r,0x4a,8)
  for i=0,14 do
    if math.floor(r.u16(0x0c)/2^i)%2==1 then
      card.ribbons=card.ribbons or {}
      card.ribbons[Ribbons.key(ribbons[i])]=true
    end
  end
  card.moves,card.ivs={},{}
  for i=0,3 do
    local id=r.u16(0x12+2*i)
    if id>559 then return end
    if id>0 then card.moves[#card.moves+1]=id end
  end
  for i=1,6 do
    local iv=r.u8(0x42+i)
    if iv>31 and iv~=255 then return end
    card.ivs[i]=iv
  end
  if badName or badOwner or card.species<1 or card.species>649 or card.level>100 or card.metLevel>100
    or card.held>626 or card.nature>24 and card.nature~=255 or card.gender>2 and card.gender~=255
    or card.ability>4 or card.shine>2 then return end
  card.shiny=card.pid==0 and card.shine==2 or card.pid>0 and card.otId>0 and Identity.sparkles(card.otId,card.pid) or nil
  return card
end

function MysteryGift.card(encoded)
  if type(encoded)~="string" or #encoded~=size/3*4 then return end
  if read[encoded]==nil then read[encoded]=parse((Base64.decode(encoded))) or false end
  return read[encoded] or nil
end

local function learn(data,mon,id)
  for _,move in ipairs(mon.moves) do if move.id==id then return end end
  if #mon.moves==4 then table.remove(mon.moves,1) end
  mon.moves[#mon.moves+1]={id=id,pp=data:move(id).pp}
end

-- overlay 10 +0x2d3c
function MysteryGift.build(data,p,card)
  local form=card.form>0 and card.form or nil
  local species=data:personal(card.species,form)
  local owner=card.otId>0 and card.otId or Identity.owner(p)
  local slot=card.ability==4 and Rng.random(3) or card.ability
  local pid=card.pid
  if pid==0 then
    pid=Identity.roll(owner,species.genderRatio or 0,card.gender<=1 and card.gender or 2,
      slot==3 and 2 or slot==2 and 0 or slot,card.shine==2 and 1 or card.shine==1 and 2 or 0)
  end
  local mon=data:mon(card.species,card.level>0 and card.level or dice(1,100),nil,form,pid)
  for i=1,6 do if card.ivs[i]<=31 then mon.ivs[i]=card.ivs[i] end end
  mon.iv=mon.ivs[1]
  if card.nature<=24 then mon.nature=card.nature
  -- pokeheartgold src/pokemon.c:262
  elseif card.origin>0 and card.origin<20 then mon.nature=pid%25 end
  if slot==2 then mon.abilitySlot=Identity.slot(species,pid,true)
  elseif slot<2 then mon.abilitySlot=slot==1 and species.abilities[2]~=0 and 2 or 1 end
  mon.shiny=Identity.sparkles(owner,pid) or nil
  for _,id in ipairs(card.moves) do learn(data,mon,id) end
  mon.item=card.held>0 and card.held or nil
  mon.ball=card.ball>=1 and card.ball<=25 and card.ball or 4
  mon.nickname=card.nickname
  if card.otId>0 then mon.otId,mon.otSecret=card.otId%65536,math.floor(card.otId/65536) end
  mon.otName=card.otName
  if card.otName and card.otGender<2 then mon.otGender=card.otGender end
  mon.origin=card.origin>0 and card.origin or nil
  for number in pairs(card.ribbons or {}) do
    mon.ribbons=mon.ribbons or {}
    mon.ribbons[number]=true
  end
  mon.fateful,mon.metLocation=true,card.metLocation
  if card.metLevel>0 then mon.metLevel=card.metLevel end
  local date=require("src.core.game5.Clock").date(p)
  mon.metOn={date.year%100,date.month,date.day}
  mon.maxHp=data:stat(mon,1)
  mon.hp=mon.maxHp
  if card.egg then
    mon.egg,mon.hp,mon.friendship=true,0,10
    mon.eggLocation,mon.eggOn=card.eggLocation,{date.year%100,date.month,date.day}
  end
  return mon
end

local function usable(data,p,card)
  if card.kind==2 then return Inventory.info(data.cart,card.item)~=nil end
  local ok,mon=pcall(MysteryGift.build,data,p,card)
  return ok and data:valid(mon)
end

local function state(p)
  p.mysteryGift=p.mysteryGift or {received={},cards={}}
  return p.mysteryGift
end

function MysteryGift.cards(p) return p.mysteryGift and p.mysteryGift.cards or {} end

function MysteryGift.offers(data,p,gifts)
  local out,had={},false
  local received=p.mysteryGift and p.mysteryGift.received or {}
  for _,gift in ipairs(gifts) do
    local card=MysteryGift.card(gift.card)
    if card and received[card.id] then had=true
    elseif card and usable(data,p,card) then out[#out+1]={encoded=gift.card,card=card} end
  end
  return out,had
end

function MysteryGift.receive(p,offer)
  local s=state(p)
  assert(#s.cards<MysteryGift.slots and not s.received[offer.card.id],"card cannot be received")
  local date=require("src.core.game5.Clock").date(p)
  s.received[offer.card.id]=true
  s.cards[#s.cards+1]={card=offer.encoded,on={date.year%100,date.month,date.day}}
  return #s.cards
end

function MysteryGift.trash(p,index)
  local cards=MysteryGift.cards(p)
  if not cards[index] or not cards[index].taken then return false end
  table.remove(cards,index)
  return true
end

function MysteryGift.swap(p,i,j)
  local cards=MysteryGift.cards(p)
  cards[i],cards[j]=cards[j],cards[i]
end

function MysteryGift.waiting(p)
  local n=0
  for _,row in ipairs(MysteryGift.cards(p)) do if not row.taken then n=n+1 end end
  return n
end

function MysteryGift.next(p)
  for _,row in ipairs(MysteryGift.cards(p)) do
    if not row.taken then return MysteryGift.card(row.card),row end
  end
end

function MysteryGift.isPass(card)
  return card.kind==2 and card.id==2046 and card.item==liberty
end

function MysteryGift.room(p,card)
  if card.kind==1 then return #p.party<6 end
  local bag=setmetatable({},{__index=p.inventory})
  return Inventory.add(setmetatable({inventory=bag},{__index=p}),card.item,1)==true
end

function MysteryGift.give(data,p)
  local card,row=MysteryGift.next(p)
  if not card or not MysteryGift.room(p,card) then return false end
  if card.kind==1 then
    local mon=MysteryGift.build(data,p,card)
    assert(data:valid(mon),"invalid gift")
    if card.pid==0 and card.shine==1 then Identity.shine(p,mon,card.otId>0 and card.otId or nil) end
    p.party[#p.party+1]=mon
    require("src.core.game5.Party").register(p,mon)
  else
    assert(Inventory.add(p,card.item,1))
    local Giveaways=require("src.core.game5.script.Giveaways")
    if MysteryGift.isPass(card) then Giveaways.admit(p,"liberty")
    elseif card.item==capsule then Giveaways.admit(p,"capsule") end
  end
  row.taken=true
  return true
end

function MysteryGift.valid(s)
  if type(s)~="table" or type(s.received)~="table" or type(s.cards)~="table"
    or #s.cards>MysteryGift.slots then return false end
  for id,value in pairs(s.received) do
    if not integer(id,1,2047) or value~=true then return false end
  end
  local count=0
  for index,row in pairs(s.cards) do
    if not integer(index,1,#s.cards) or type(row)~="table" or not MysteryGift.card(row.card)
      or row.taken~=nil and row.taken~=true or type(row.on)~="table" or #row.on~=3
      or not integer(row.on[1],0,99) or not integer(row.on[2],1,12) or not integer(row.on[3],1,31) then
      return false
    end
    count=count+1
  end
  return count==#s.cards
end

return MysteryGift
