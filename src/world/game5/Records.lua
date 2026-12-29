local Ids=require("src.mods.UnifiedIds")
local Records={}
local banks={species=70,item=54,move=203}

-- Resolve only the IDs actually seen by the player, using the same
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
  local species,name=Records.lookup(game,"species",m.id)
  local moves={}
  for i,move in ipairs(m.moves) do
    moves[i]={id=Records.lookup(game,"move",move.id),pp=move.pp}
  end
  local data=game.battle.data
  local special=data:stat(m,5)
  return {species=species,name=name,item=Records.lookup(game,"item",m.item),level=m.level,
    hp=m.hp,maxHp=m.maxHp,isEgg=m.isEgg==true or m.egg==true,moves=moves,
    stats={hp=m.maxHp,attack=data:stat(m,2),defense=data:stat(m,3),speed=data:stat(m,4),
      special=special,specialAttack=special,specialDefense=data:stat(m,6)}}
end

function Records.party(game)
  local p=require("src.core.game5.Lifecycle").adventure(game)
  if not p then return nil,"no adventure is open" end
  if type(p.party)~="table" or #p.party>6 then return nil,"party unavailable" end
  local result={}
  for i=1,#p.party do
    local ok,row=pcall(member,game,p.party[i])
    if not ok then return nil,"party unavailable" end
    result[i]=row
  end
  return result
end

return Records
