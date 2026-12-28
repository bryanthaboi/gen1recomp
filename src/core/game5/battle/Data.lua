-- Read Black's personal, growth, learnset, move, trainer and encounter tables.
-- Only changing party data is saved. The rest always comes from the cartridge.
local Binary = require("src.import.gen5.Binary")
local Text = require("src.core.game5.Text")
local Data = {}
Data.__index = Data

function Data.new(cart)
  return setmetatable({cart=cart, text=Text.new(cart), species={}, moves={}}, Data)
end

function Data:personal(id)
  if not self.species[id] then
    local r = Binary.reader(self.cart:member("a/0/1/6",id))
    local growth = Binary.reader(self.cart:member("a/0/1/7",r.u8(21)))
    local learn = Binary.reader(self.cart:member("a/0/1/8",id))
    local species = {name=self.text:get(70,id), base={}, kind=r.u8(6), catch=r.u8(8),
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
      flinch=r.u8(15),target=r.u8(20),stat=r.u8(21),change=r.u8(24)}
  end
  return self.moves[id]
end

function Data:stat(mon,index)
  local base = self:personal(mon.id).base[index]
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

function Data:mon(id,level,iv)
  local species = self:personal(id)
  local mon={id=id,level=level,exp=species.exp[level],iv=iv,moves={}}
  if not iv then
    -- POKE_TOOL_SetupPartyParam rolls in HP, Atk, Def, SpA, SpD, Spe
    -- order. Keep the old scalar HP IV for existing profile readers.
    mon.gender=math.random(0,255)<(species.genderRatio or 0) and 1 or 0
    mon.ivs={}
    for _,i in ipairs({1,2,3,5,6,4}) do mon.ivs[i]=math.random(0,31) end
    mon.iv,mon.nature=mon.ivs[1],math.random(0,24)
  end
  mon.hp=self:stat(mon,1)
  mon.maxHp=mon.hp
  for _,entry in ipairs(species.learn) do
    if entry.level>level then break end
    if #mon.moves==4 then table.remove(mon.moves,1) end
    table.insert(mon.moves,{id=entry.id,pp=self:move(entry.id).pp})
  end
  return mon
end

-- TR_TOOL_FinalizePartyMember uses (personality >> 8) % 25. These six
-- parties have fixed personalities seeded by DV + level + species + ID.
local rivalNature = {[53]=8,[54]=17,[55]=12,[59]=9,[60]=5,[61]=4}
function Data:rival(kind,starter)
  -- Three one-mon parties per rival, in the order of the gift box.
  local first = kind=="bianca" and 59 or 53
  local index = first + (starter-495)/3
  local slot = Binary.reader(self.cart:member("a/0/9/3",index))
  local mon=self:mon(slot.u16(4),slot.u16(2),math.floor(slot.u8(0)*31/255))
  mon.nature,mon.gender=rivalNature[index],0
  return mon,index
end

function Data:wild(roll)
  -- Route 1, ordinary grass. The first eight bytes are encounter rates.
  local r = Binary.reader(self.cart:member("a/1/2/6",77))
  local at = 8
  for _,weight in ipairs({20,20,10,10,10,10,5,5,4,4,1,1}) do
    if roll<=weight then break end
    roll,at=roll-weight,at+4
  end
  return self:mon(r.u16(at)%1024, math.random(r.u8(at+2),r.u8(at+3)))
end

local function integer(x,l,h)
  return type(x)=="number" and x%1==0 and x>=l and x<=h
end

function Data:valid(mon)
  if type(mon)~="table" or not (mon.id==495 or mon.id==498 or mon.id==501 or mon.id==504 or mon.id==506)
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
  local available = {}
  for _,move in ipairs(species.learn) do
    if move.level<=mon.level then available[move.id]=true end
  end
  for i=1,#mon.moves do
    local move = mon.moves[i]
    if type(move)~="table" or not available[move.id] or not integer(move.pp,0,self:move(move.id).pp) then return false end
    available[move.id]=nil
  end
  return true
end

return Data
