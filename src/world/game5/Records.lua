local Ids=require("src.mods.UnifiedIds")
local Records={}
local banks={species=70,item=54,move=203}

-- Resolve only the IDs actually seen by this console, using the same
-- English message banks as the cartridge's species, bag and move menus.
local names=setmetatable({},{__mode="k"})
function Records.lookup(game,kind,number)
  if not number or number==0 then return end
  local text=game.text
  local cache=names[text]
  if not cache then
    cache={species={},item={},move={}}
    names[text]=cache
  end
  local row=cache[kind][number]
  if not row then
    local name=text:get(banks[kind],number)
    row={name=name,id=Ids.spell(name)}
    cache[kind][number]=row
  end
  return row.id,row.name
end

local function member(game,m)
  local species,name=Records.lookup(game,"species",m.species)
  local moves={}
  for i=0,3 do
    if m.moves[i]~=0 then
      moves[i+1]={id=Records.lookup(game,"move",m.moves[i]),pp=m.pp[i]}
    end
  end
  return {species=species,name=name,item=Records.lookup(game,"item",m.item),level=m.level,
    hp=m.hp,maxHp=m.max_hp,isEgg=m.is_egg~=0,moves=moves,
    stats={hp=m.max_hp,attack=m.attack,defense=m.defense,speed=m.speed,
      special=m.special_attack,specialAttack=m.special_attack,specialDefense=m.special_defense}}
end

function Records.party(game)
  local f=require("src.core.game5.Lifecycle").adventure(game)
  if not f then return nil,"no adventure is open" end
  local n=f.mod_party_count
  if n<0 or n>6 or n~=f.party then return nil,"party unavailable" end
  local result={}
  for i=1,n do
    local m=f.mod_party[i-1]
    if m.species==0 then return nil,"party unavailable" end
    local ok,row=pcall(member,game,m)
    if not ok then return nil,"cannot read party names" end
    result[i]=row
  end
  return result
end

return Records
