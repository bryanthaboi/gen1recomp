-- Messages that name more than the Pokémon they are about, in the form
-- {id=,names=,of=} that Effects.lua describes. cart may be nil.
local Words = {}

-- Data itself needs the abilities, which name moves with this.
local function text(cart,bank,id)
  return cart and require("src.core.game4.battle.Data").message(cart,bank,id) or ""
end
function Words.moveName(cart,id) return text(cart,750,id) end
function Words.abilityName(cart,id) return text(cart,720,id) end

-- "{mon}'s {ability} ...", and whatever else follows.
function Words.ability(cart,id,mon,...)
  return {id=id,names={mon.name,text(cart,720,mon.ability),...},of=mon}
end
-- "{mon} ... {move}". move is its number.
function Words.move(cart,id,mon,move) return {id=id,names={mon.name,text(cart,750,move)},of=mon} end
-- "{by} ... {on}"
function Words.pair(id,by,on) return {id=id,names={by.name,on.name},of={by,on}} end
-- What a condition is called in the middle of a message.
local called={sleep=0,poison=1,toxic=1,burn=2,paralyze=3,freeze=4,confusion=5,love=6}
function Words.condition(cart,kind) return text(cart,44,called[kind]) end

-- One message after the other. Each is what a single one would be: words,
-- id, who it is about and a value. The first decides about the picture.
function Words.several(lines)
  local first,words=lines[1],{}
  if #lines==1 then return first[1],first[2],first[3],first[4] end
  for _,line in ipairs(lines) do words[#words+1]=line[1] end
  local id=first[2]
  return table.concat(words," "),{id=type(id)=="table" and id.id or id,lines=lines},first[3],first[4]
end

return Words
