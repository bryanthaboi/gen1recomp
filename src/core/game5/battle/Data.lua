-- Read Black's personal, growth, learnset, move, trainer and encounter tables.
-- Only changing party data is saved. The rest always comes from the cartridge.
local Binary = require("src.import.gen5.Binary")
local Text = require("src.core.game5.Text")
local Data = {}
Data.__index = Data

local function integer(x,l,h)
  return type(x)=="number" and x%1==0 and x>=l and x<=h
end

function Data.new(cart)
  return setmetatable({cart=cart, text=Text.new(cart), species={}, moves={}, areas={}, items={}}, Data)
end

function Data:personal(id)
  if not self.species[id] then
    local r = Binary.reader(self.cart:member("a/0/1/6",id))
    local growth = Binary.reader(self.cart:member("a/0/1/7",r.u8(21)))
    local learn = Binary.reader(self.cart:member("a/0/1/8",id))
    local species = {name=self.text:get(70,id), base={}, kind=r.u8(6), secondary=r.u8(7),
      abilities={r.u8(24),r.u8(25),r.u8(26)}, catch=r.u8(8),
      yield=r.u16(34), genderRatio=r.u8(18), exp={}, learn={}}
    for i=1,6 do species.base[i]=r.u8(i-1) end
    for level=1,100 do species.exp[level]=growth.u32(level*4) end
    for at=0,learn.size-4,4 do
      if learn.u16(at)==65535 then break end
      table.insert(species.learn, {id=learn.u16(at), level=learn.u16(at+2)})
    end
    self.species[id]=species
  end
  return self.species[id]
end

function Data:move(id)
  if not self.moves[id] then
    local r = Binary.reader(self.cart:member("a/0/2/1",id))
    local priority = r.u8(6)
    self.moves[id]={id=id,name=self.text:get(203,id),kind=r.u8(0),typeName=self.text:get(199,r.u8(0)),category=r.u8(2),
      power=r.u8(3),accuracy=r.u8(4),pp=r.u8(5),priority=priority>=128 and priority-256 or priority,
      flinch=r.u8(15),target=r.u8(20),stat=r.u8(21),change=r.u8(24),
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

function Data:item(id)
  if not id or id==0 then return end
  if not self.items[id] then
    local row=Binary.reader(self.cart:member("a/0/2/4",id))
    self.items[id]={id=id,effect=row.u8(2),amount=row.u8(3)}
  end
  return self.items[id]
end

function Data:stat(mon,index)
  local base = self:personal(mon.id).base[index]
  if index==1 and base==1 then return 1 end
  local iv = mon.ivs and mon.ivs[index] or mon.iv
  local value = math.floor((base*2+iv)*mon.level/100)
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

function Data:mon(id,level,iv)
  assert(integer(id,1,649) and integer(level,1,100),"Invalid battle species or level")
  local species = self:personal(id)
  local mon={id=id,level=level,exp=species.exp[level],iv=iv,moves={}}
  if not iv then
    -- POKE_TOOL_SetupPartyParam rolls in HP, Atk, Def, SpA, SpD, Spe
    -- order. Keep the old scalar HP IV for existing profile readers.
    local roll=math.random(0,255)
    local ratio=species.genderRatio or 0
    if ratio~=255 then mon.gender=(ratio==254 or roll<ratio) and 1 or 0 end
    mon.ivs={}
    for _,i in ipairs({1,2,3,5,6,4}) do mon.ivs[i]=math.random(0,31) end
    mon.iv,mon.nature=mon.ivs[1],math.random(0,24)
  end
  mon.hp=self:stat(mon,1)
  mon.maxHp=mon.hp
  for _,entry in ipairs(species.learn) do
    if entry.level>level then break end
    addMove(self,mon,entry.id)
  end
  return mon
end

-- TR_TOOL_FinalizePartyMember uses (personality >> 8) % 25. These six
-- parties have fixed personalities seeded by DV + level + species + ID.
local rivalNature = {[53]=8,[54]=17,[55]=12,[59]=9,[60]=5,[61]=4}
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
    local mon=self:mon(rows.u16(at+4),rows.u16(at+2),math.floor(rows.u8(at)*31/255))
    local params=rows.u8(at+1)
    mon.form=rows.u16(at+6)
    mon.abilitySlot=math.floor(params/16)
    local ratio=self:personal(mon.id).genderRatio
    if ratio~=255 then
      mon.gender=(ratio==254 or params%16==2) and 1 or 0
    end
    mon.nature=rivalNature[index]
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

function Data:wild(roll,area,method,season)
  assert(integer(roll,1,100),"Invalid encounter roll")
  method=method or 1
  local r,base=encounter(self,area or 77,method,season or 1)
  if not r or r.u8(base+method-1)==0 then return end
  local at = base+offsets[method]
  for _,weight in ipairs(method<=3 and land or water) do
    if roll<=weight then break end
    roll,at=roll-weight,at+4
  end
  local slot=r.u16(at)
  local mon=self:mon(slot%1024, math.random(r.u8(at+2),r.u8(at+3)))
  mon.form=math.floor(slot/1024)
  return mon
end

function Data:valid(mon)
  if type(mon)~="table" or not integer(mon.id,1,649)
    or mon.form~=nil and not integer(mon.form,0,63)
    or mon.item~=nil and not integer(mon.item,0,626)
    or mon.ability~=nil and not integer(mon.ability,0,164)
    or mon.abilitySlot~=nil and not integer(mon.abilitySlot,0,3)
    or mon.status~=nil and not integer(mon.status,1,6)
    or mon.sleepTurns~=nil and (mon.status~=2 or not integer(mon.sleepTurns,0,3))
    or not integer(mon.iv,0,31) or not integer(mon.level,1,100)
    or mon.nature~=nil and not integer(mon.nature,0,24)
    or mon.gender~=nil and not integer(mon.gender,0,1)
    or type(mon.moves)~="table" or #mon.moves<1 or #mon.moves>4 then return false end
  if mon.ivs~=nil then
    if type(mon.ivs)~="table" or #mon.ivs~=6 or mon.ivs[1]~=mon.iv then return false end
    for i=1,6 do if not integer(mon.ivs[i],0,31) then return false end end
  end
  if mon.maxHp~=self:stat(mon,1) or not integer(mon.hp,0,mon.maxHp) then return false end
  local species = self:personal(mon.id)
  local max = species.exp[mon.level+1] and species.exp[mon.level+1]-1 or species.exp[100]
  if not integer(mon.exp,species.exp[mon.level],max) then return false end
  -- Learned moves can come from an earlier evolution, a gift or a TM.
  local known = {}
  for i=1,#mon.moves do
    local move = mon.moves[i]
    if type(move)~="table" or not integer(move.id,1,559) or known[move.id]
      or not integer(move.pp,0,self:move(move.id).pp) then return false end
    known[move.id]=true
  end
  return true
end

return Data
