-- Read Black's personal, growth, learnset, move, trainer and encounter tables.
-- Only changing party data is saved. The rest always comes from the cartridge.
local Species = require("src.core.game5.Species")
local Pokerus=require("src.core.game5.Pokerus")
local DSHooks=require("src.mods.DSHooks")
local Binary = require("src.import.gen5.Binary")
local Text = require("src.core.game5.Text")
local dice=require("src.core.game5.battle.Random").dice
local Rng=require("src.core.game5.Rng")
local Data = {}
Data.__index = Data

local function integer(x,l,h)
  return type(x)=="number" and x%1==0 and x>=l and x<=h
end

function Data.new(cart)
  return setmetatable({cart=cart, text=Text.new(cart), species={}, moves={}, areas={}, items={}}, Data)
end

-- Older encounter records used bit 10 instead of 11. Keep those
-- out-of-range values readable without rewriting a player's save.
local function formIndex(id,form)
  if id==550 and form==2 or (id==585 or id==586) and (form==4 or form==6) then return form/2 end
  return form or 0
end
Data.formIndex=formIndex

function Data:personal(id,form)
  local index=id
  form=formIndex(id,form)
  if form~=0 then
    local base=self:personal(id)
    if form>=(base.forms or 1) or base.firstForm==0 then return base end
    index=base.firstForm+form-1
  end
  if not self.species[index] then
    local r = Binary.reader(self.cart:member("a/0/1/6",index))
    local growth = Binary.reader(self.cart:member("a/0/1/7",r.u8(21)))
    local learn = Binary.reader(self.cart:member("a/0/1/8",index))
    local species = {name=self.text:get(70,id), base={}, kind=r.u8(6), secondary=r.u8(7),tint=r.size>33 and r.u8(33)%64 or 0,
      effort={},firstForm=r.u16(28),forms=r.u8(32),friendship=r.u8(20),weight=r.u16(38),
      abilities={r.u8(24),r.u8(25),r.u8(26)}, catch=r.u8(8),
      items={r.u16(12),r.u16(14),r.u16(16)},yield=r.u16(34), genderRatio=r.u8(18), hatch=r.u8(19), groups={r.u8(22),r.u8(23)}, exp={}, learn={}}
    local yields=r.u16(10)
    species.grounded=math.floor(yields/4096)%2==1
    species.oneWay=r.size>33 and math.floor(r.u8(33)/64)%2==1 -- 0x0201af32
    for i=1,6 do
      species.base[i]=r.u8(i-1)
      species.effort[i]=math.floor(yields/4^(i-1))%4
    end
    for level=1,100 do species.exp[level]=growth.u32(level*4) end
    for at=0,learn.size-4,4 do
      if learn.u16(at)==65535 then break end
      table.insert(species.learn, {id=learn.u16(at), level=learn.u16(at+2)})
    end
    self.species[index]=species
  end
  return self.species[index]
end

function Data:canEvolve(id)
  local species=self:personal(id)
  if species.canEvolve==nil then
    local row=Binary.reader(self.cart:member("a/0/1/9",id))
    species.canEvolve=row.u16(0)~=0 and row.u16(4)~=0
  end
  return species.canEvolve
end

function Data:move(id)
  if not self.moves[id] then
    local r = Binary.reader(self.cart:member("a/0/2/1",id))
    local priority = r.u8(6)
    local shown=self.cart.words and self.cart.words.moveAnims
    self.moves[id]={id=id,shown=shown and shown[id],name=self.text:get(203,id),kind=r.u8(0),typeName=self.text:get(199,r.u8(0)),category=r.u8(2),
      power=r.u8(3),accuracy=r.u8(4),pp=r.u8(5),priority=priority>=128 and priority-256 or priority,
      crit=r.u8(14),flinch=r.u8(15),flags=r.size>35 and r.u32(32) or 0,target=r.u8(20),stat=r.u8(21),change=r.u8(24),
      effect=r.u16(16),ailment=r.u16(8),chance=r.u8(10),class=r.u8(1),hits=r.u8(7),
      minTurns=r.u8(12),maxTurns=r.u8(13),drain=r.u8(18),heal=r.u8(19),changes={}}
    local move=self.moves[id]
    if move.drain>=128 then move.drain=move.drain-256 end
    for i=0,2 do
      local stat,delta=r.u8(21+i),r.u8(24+i)
      if stat>0 then
        move.changes[#move.changes+1]={stat=stat,delta=delta>=128 and delta-256 or delta,chance=r.u8(27+i)}
      end
    end
  end
  return self.moves[id]
end

-- ARM9 0x0201c158: each PP Up adds a fifth.
function Data:pp(move)
  local base=self:move(move.id).pp
  return base+math.floor(base*(move.ppUps or 0)/5)
end

function Data:item(id)
  if not id or id==0 then return end
  if not self.items[id] then
    local row=Binary.reader(self.cart:member("a/0/2/4",id))
    self.items[id]={id=id,effect=row.u8(2),amount=row.u8(3)}
    if row.size>9 then
      local item,gift=self.items[id],row.u16(8)%32
      item.flung,item.fling=row.u8(5),row.u8(6)
      item.gift,item.giftKind=row.u8(7),gift<17 and gift or nil
    end
  end
  return self.items[id]
end

function Data:stat(mon,index)
  local base = self:personal(mon.id,mon.form).base[index]
  if index==1 and base==1 then return 1 end
  local iv = mon.ivs and mon.ivs[index] or mon.iv
  local effort=mon.evs and math.floor(mon.evs[index]/4) or 0
  local value = math.floor((base*2+iv+effort)*mon.level/100)
  if index==1 then return value+mon.level+10 end
  -- The nature rows raise and lower, respectively, Attack, Defense,
  -- Speed, Sp. Attack and Sp. Defense in personal data order.
  local nature=mon.nature or 0
  local up,down=math.floor(nature/5)+2,nature%5+2
  local mod=(up==index and 1 or 0)-(down==index and 1 or 0)
  return math.floor((value+5)*(10+mod)/10)
end

local function addMove(data,mon,id)
  for _,known in ipairs(mon.moves) do if known.id==id then return end end
  if #mon.moves==4 then table.remove(mon.moves,1) end
  table.insert(mon.moves,{id=id,pp=data:move(id).pp})
end

function Data:mon(id,level,iv,form,pid)
  assert(Species.known(id) and integer(level,1,100),"Invalid battle species or level")
  local species = self:personal(id,form)
  local mon={id=id,form=form,level=level,exp=species.exp[level],iv=iv,moves={},friendship=species.friendship,
    metLevel=level}
  if not iv then
    -- POKE_TOOL_SetupPartyParam rolls in HP, Atk, Def, SpA, SpD, Spe
    -- order. Keep the old scalar HP IV for existing profile readers.
    local roll=pid and pid%256 or dice(0,255)
    pid=pid or math.floor(Rng.random(0)/256)*256+roll
    local ratio=species.genderRatio or 0
    if ratio~=255 then mon.gender=(ratio==254 or roll<ratio) and 1 or 0 end
    local gender=DSHooks.gender(id,level,ratio,roll,mon.gender or 2)
    mon.gender=gender<2 and gender or nil
    mon.pid,mon.abilitySlot=pid,require("src.core.game5.Identity").slot(species,pid)
    mon.ivs={}
    for _,i in ipairs({1,2,3,5,6,4}) do mon.ivs[i]=dice(0,31) end
    mon.iv,mon.nature=mon.ivs[1],dice(0,24)
  end
  mon.hp=self:stat(mon,1)
  mon.maxHp=mon.hp
  for _,entry in ipairs(species.learn) do
    if entry.level>level then break end
    addMove(self,mon,entry.id)
  end
  return mon
end

-- The trainer's class counts advances from DV + level + species + ID.
-- Compute the four 16-bit limbs of the cartridge's 64-bit generator
-- with ordinary Lua numbers. The high word supplies personality >> 8.
local function trainerNature(seed,class)
  local a,b,c,d=seed,0,0,0
  for _=1,class do
    local x=a*0x8965+0x9ec3
    local y=b*0x8965+a*0x6c07+0x26+math.floor(x/65536)
    local z=c*0x8965+b*0x6c07+a*0x8b65+math.floor(y/65536)
    local w=d*0x8965+c*0x6c07+b*0x8b65+a*0x5d58+math.floor(z/65536)
    a,b,c,d=x%65536,y%65536,z%65536,w%65536
  end
  return d%25
end
function Data:trainer(index)
  local r=Binary.reader(self.cart:member("a/0/9/2",index))
  local rows=Binary.reader(self.cart:member("a/0/9/3",index))
  local flags,count=r.u8(0),r.u8(3)
  local moves,items=flags%2==1,flags>=2
  local stride=8+(items and 2 or 0)+(moves and 8 or 0)
  assert(flags<4 and count>0 and count<=6 and rows.size==stride*count,"Invalid trainer team")
  local trainer={id=index,class=r.u8(1),format=r.u8(2),ai=r.u32(12),prize=r.u8(17),party={},quotes={},items={}}
  for i=1,4 do trainer.items[i]=r.u16(2+2*i) end
  for i=1,count do
    local at=(i-1)*stride
    local mon=self:mon(rows.u16(at+4),rows.u16(at+2),math.floor(rows.u8(at)*31/255),rows.u16(at+6))
    local params=rows.u8(at+1)
    mon.abilitySlot=math.floor(params/16)
    local ratio=self:personal(mon.id,mon.form).genderRatio
    if ratio~=255 then
      mon.gender=(ratio==254 or params%16==2) and 1 or 0
    end
    mon.nature=trainerNature(rows.u8(at)+mon.level+mon.id+index,trainer.class)
    at=at+8
    if items then mon.item=rows.u16(at) at=at+2 end
    if moves then
      mon.moves={}
      for j=0,3 do
        local id=rows.u16(at+2*j)
        if id~=0 then addMove(self,mon,id) end
      end
    end
    trainer.party[i]=mon
  end
  -- The offsets are bytes into (trainer, line kind) pairs. The pair
  -- index, not its line kind, selects the text in message bank 189.
  if not self.quoteOffsets then
    self.quoteOffsets=Binary.reader(self.cart:member("a/0/9/1",0))
    self.quotePairs=Binary.reader(self.cart:member("a/0/9/0",0))
  end
  local pairs=self.quotePairs
  for at=self.quoteOffsets.u16(2*index),pairs.size-4,4 do
    if pairs.u16(at)~=index then break end
    trainer.quotes[pairs.u16(at+2)]=at/4
  end
  return trainer
end

-- Overlay 10 +0x19950 with the trade record of ARM9 0x0200e740.
function Data:returned(mon,record)
  local level=record.level<65 and 65 or math.min(100,record.level+5)
  local back=self:mon(mon.id,level)
  back.nickname,back.nature,back.gender=record.name,record.nature,record.gender
  back.abilitySlot=record.abilitySlot
  return back
end

function Data:rival(kind,starter)
  -- Three one-mon parties per rival, in the order of the gift box.
  local first = kind=="bianca" and 59 or 53
  local index = first + (starter-495)/3
  local trainer=self:trainer(index)
  return trainer.party[1],index,trainer
end

-- One or four seasonal blocks. Seven rates plus a flag precede three
-- twelve-slot land tables and four five-slot water tables.
local land={20,20,10,10,10,10,5,5,4,4,1,1}
local water={60,30,5,4,1}
local fishing={40,40,15,4,1}
local function weights(method) return method<=3 and land or method<=5 and water or fishing end
local offsets={8,56,104,152,172,192,212}
local function encounter(data,area,method,season)
  if not integer(area,0,data.cart:archive("a/1/2/6").count-1)
      or not offsets[method] or not integer(season,1,4) then return end
  local r=data.areas[area]
  if not r then
    r=Binary.reader(data.cart:member("a/1/2/6",area))
    assert(r.size==232 or r.size==928,"Invalid wild encounter table")
    data.areas[area]=r
  end
  return r,r.size==232 and 0 or (season-1)*232
end

function Data:rate(area,method,season)
  method=method or 1
  local r,base=encounter(self,area,method,season or 1)
  return r and r.u8(base+method-1) or 0
end

-- The byte after the rates picks how often phenomena appear.
function Data:phenomena(area,season)
  local r,base=encounter(self,area,1,season)
  return r and r.u8(base+7)
end

function Data:wildSpecies(area,method,season)
  local r,base=encounter(self,area,method,season or 1)
  local out={}
  if not r or r.u8(base+method-1)==0 then return 0,out end
  for i,weight in ipairs(weights(method)) do
    local species=r.u16(base+offsets[method]+(i-1)*4)%2048
    if species>0 then out[species]=(out[species] or 0)+weight end
  end
  return r.u8(base+method-1),out
end

function Data:wildSlots(area,method,season)
  local r,base=encounter(self,area,method,season or 1)
  local out={}
  if not r then return out end
  for i,weight in ipairs(weights(method)) do
    local at=base+offsets[method]+(i-1)*4
    out[i]={species=r.u16(at)%2048,minLevel=r.u8(at+2),maxLevel=r.u8(at+3),chance=weight}
  end
  return out
end

-- Choose the slot and level before generating stats. A field effect can
-- reject a candidate without constructing a battler or rolling its IVs.
function Data:wildSlot(roll,area,method,season)
  assert(integer(roll,1,100),"Invalid encounter roll")
  method=method or 1
  local r,base=encounter(self,area or 77,method,season or 1)
  if not r or r.u8(base+method-1)==0 then return end
  local at = base+offsets[method]
  for _,weight in ipairs(weights(method)) do
    if roll<=weight then break end
    roll,at=roll-weight,at+4
  end
  local slot=r.u16(at)
  return slot%2048,dice(r.u8(at+2),r.u8(at+3)),math.floor(slot/2048)
end

function Data:wild(roll,area,method,season)
  local id,level,form=self:wildSlot(roll,area,method,season)
  if id then return self:mon(id,level,nil,form) end
end

function Data:valid(mon)
  if type(mon)~="table" or not Species.known(mon.id)
    or mon.form~=nil and not integer(mon.form,0,63)
    or mon.ball~=nil and not integer(mon.ball,1,25)
    or not Pokerus.valid(mon.pokerus)
    or mon.friendship~=nil and not integer(mon.friendship,0,255)
    or mon.egg~=nil and mon.egg~=true
    or mon.item~=nil and not integer(mon.item,0,626)
    or mon.ability~=nil and not integer(mon.ability,0,164)
    or mon.abilitySlot~=nil and not integer(mon.abilitySlot,0,3)
    or mon.status~=nil and not integer(mon.status,1,6)
    or mon.sleepTurns~=nil and (mon.status~=2 or not integer(mon.sleepTurns,0,3))
    or not integer(mon.iv,0,31) or not integer(mon.level,1,100)
    or mon.nature~=nil and not integer(mon.nature,0,24)
    or mon.gender~=nil and not integer(mon.gender,0,1)
    or mon.metLevel~=nil and not integer(mon.metLevel,1,100)
    or mon.metLocation~=nil and not integer(mon.metLocation,0,65535)
    or mon.origin~=nil and not integer(mon.origin,0,255)
    or mon.metTerrain~=nil and not integer(mon.metTerrain,0,255)
    or mon.fateful~=nil and type(mon.fateful)~="boolean"
    or mon.shiny~=nil and type(mon.shiny)~="boolean"
    or mon.metOn~=nil and (type(mon.metOn)~="table" or #mon.metOn~=3 or not integer(mon.metOn[1],0,99)
      or not integer(mon.metOn[2],1,12) or not integer(mon.metOn[3],1,31))
    or mon.eggOn~=nil and (type(mon.eggOn)~="table" or #mon.eggOn~=3 or not integer(mon.eggOn[1],0,99)
      or not integer(mon.eggOn[2],1,12) or not integer(mon.eggOn[3],1,31))
    or mon.otId~=nil and not integer(mon.otId,0,4294967295)
    or mon.otSecret~=nil and not integer(mon.otSecret,0,65535)
    or mon.pid~=nil and not integer(mon.pid,0,4294967295)
    or mon.eggLocation~=nil and not integer(mon.eggLocation,0,65535)
    or mon.otName~=nil and type(mon.otName)~="string"
    or mon.markings~=nil and not integer(mon.markings,0,63)
    or type(mon.moves)~="table" or #mon.moves<1 or #mon.moves>4 then return false end
  if mon.ivs~=nil then
    if type(mon.ivs)~="table" or #mon.ivs~=6 or mon.ivs[1]~=mon.iv then return false end
    for i=1,6 do if not integer(mon.ivs[i],0,31) then return false end end
  end
  if mon.evs~=nil then
    if type(mon.evs)~="table" then return false end
    local sum=0
    for i in pairs(mon.evs) do if not integer(i,1,6) then return false end end
    for i=1,6 do
      if not integer(mon.evs[i],0,255) then return false end
      sum=sum+mon.evs[i]
    end
    if sum>510 then return false end
  end
  if mon.ribbons~=nil then
    if type(mon.ribbons)~="table" then return false end
    for key,held in pairs(mon.ribbons) do
      local id=type(key)=="string" and tonumber(key)
      if not integer(id,0,79) or tostring(id)~=key or held~=true then return false end
    end
  end
  if formIndex(mon.id,mon.form)>=(self:personal(mon.id).forms or 1) then return false end
  if mon.maxHp~=self:stat(mon,1) or not integer(mon.hp,0,mon.maxHp) then return false end
  local species = self:personal(mon.id,mon.form)
  local max = species.exp[mon.level+1] and species.exp[mon.level+1]-1 or species.exp[100]
  if not integer(mon.exp,species.exp[mon.level],max) then return false end
  -- Learned moves can come from an earlier evolution, a gift or a TM.
  local known = {}
  for i=1,#mon.moves do
    local move = mon.moves[i]
    if type(move)~="table" or not integer(move.id,1,559) or known[move.id]
      or move.ppUps~=nil and not integer(move.ppUps,1,3)
      or not integer(move.pp,0,self:pp(move)) then return false end
    known[move.id]=true
  end
  return true
end

return Data
