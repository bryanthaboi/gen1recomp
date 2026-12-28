-- What the cartridge says about a species and a move.
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Forms = require("src.core.game4.Forms")
local Stats = require("src.core.game4.battle.Stats")
local Data = {}
local floor, max, min = math.floor, math.max, math.min
local messages = setmetatable({}, {__mode="k"})

function Data.message(cart, bank, index, names, breaks)
  if not cart.archive then return nil end
  if not messages[cart] then messages[cart] = Dialogue.new(cart) end
  return messages[cart]:message(bank,index,names,breaks)
end

local speciesNames = {
  [1]="Bulbasaur",[10]="Caterpie",[11]="Metapod",[12]="Butterfree",[13]="Weedle",[14]="Kakuna",
  [15]="Beedrill",[16]="Pidgey",[17]="Pidgeotto",[19]="Rattata",[21]="Spearow",[23]="Ekans",
  [27]="Sandshrew",[41]="Zubat",[42]="Golbat",[43]="Oddish",[46]="Paras",[50]="Diglett",
  [54]="Psyduck",[56]="Mankey",[58]="Growlithe",[60]="Poliwag",[63]="Abra",[66]="Machop",
  [69]="Bellsprout",[74]="Geodude",[79]="Slowpoke",[90]="Shellder",[91]="Cloyster",[92]="Gastly",
  [95]="Onix",[96]="Drowzee",[109]="Koffing",[118]="Goldeen",[119]="Seaking",[120]="Staryu",
  [121]="Starmie",[123]="Scyther",[129]="Magikarp",[132]="Ditto",[152]="Chikorita",
  [153]="Bayleef",[155]="Cyndaquil",[156]="Quilava",[158]="Totodile",[159]="Croconaw",
  [161]="Sentret",[163]="Hoothoot",[165]="Ledyba",[167]="Spinarak",[175]="Togepi",
  [179]="Mareep",[183]="Marill",[187]="Hoppip",[194]="Wooper",[209]="Snubbull",[231]="Phanpy",
}

function Data.name(species)
  return speciesNames[species] or ("No. %03d"):format(species)
end

local statLabels={attack=1,defense=2,speed=3,specialAttack=4,specialDefense=5,accuracy=6,evasion=7}
function Data.statName(cart,stat)
  local id=statLabels[stat]
  return id and Data.message(cart,443,id) or stat
end

-- species is Forms.index of a Pokémon in another form.
function Data.learnset(cart, species, level, after)
  local learn = Binary.reader(cart:member("a/0/3/3", species))
  local ids = {}
  for offset = 0, learn.size - 2, 2 do
    local entry = learn.u16(offset)
    local when = floor(entry / 512)
    if entry == 65535 or when > level then break end
    if when > (after or -1) then Data.learn(ids,entry%512) end
  end
  return ids
end

function Data.learn(ids,id)
  for _,known in ipairs(ids) do if known == id then return false end end
  if #ids >= 4 then table.remove(ids,1) end
  ids[#ids+1] = id
  return true
end

local labels = {[33]="Tackle",[45]="Growl",[75]="Razor Leaf"}
-- The effect number picks the move's rules (see Effects.lua). target says who
-- it can hit. chance is how often its extra effect comes up, or 0.
function Data.move(cart,id,pp,ups)
  local m = Binary.reader(cart:member("a/0/1/1",id))
  local key, priority, limit = tostring(id), m.u8(10), m.u8(6)
  if ups and ups[key] then limit=limit+floor(limit*min(3,ups[key])/5) end
  pp[key] = max(0,min(limit,pp[key] or limit))
  local flags = m.size>11 and m.u8(11) or 0
  return {
    id=id,key=key,name=Data.message(cart,750,id) or labels[id] or ("Move %d"):format(id),
    effect=m.u16(0),category=m.u8(2),power=m.u8(3),type=m.u8(4),accuracy=m.u8(5),maxPP=limit,
    chance=m.u8(7),target=m.size>=10 and m.u16(8) or 0,flags=flags,
    contact=flags%2==1,protectable=floor(flags/2)%2==1,
    priority=priority >= 128 and priority - 256 or priority,
  }
end

-- Pokédex weights are only imported as printed text, in pounds. The
-- original compares tenths of a kilogram.
local function weight(cart,species)
  local text=Data.message(cart,812,species)
  local pounds=text and tonumber(text:match("[%d.]+"))
  return pounds and floor(pounds*4.5359237+0.5) or 0
end

-- iv goes to Stats.values as it is.
function Data.mon(cart, species, level, pp, ids, iv, ups, form)
  local index = Forms.index(species,form)
  local data = Binary.reader(cart:member("a/0/0/2",index))
  -- How hard it is to catch and its EXP are those of the first form.
  local first = index==species and data or Binary.reader(cart:member("a/0/0/2",species))
  local stats = Stats.values(data,level,iv)
  local moves = {}
  pp = pp or {}
  for _,id in ipairs(ids or Data.learnset(cart,index,level)) do
    moves[#moves+1] = Data.move(cart,id,pp,ups)
  end
  local ratio = data.size>16 and data.u8(16) or nil
  local gender = ratio==255 and 2 or ratio==254 and 1 or ratio==0 and 0 or nil
  local mon = {
    name=Data.message(cart,237,species) or Data.name(species),species=species,level=level,
    hp=stats.maxHp,primary=data.u8(6),secondary=data.u8(7),
    catchRate=first.u8(8),yield=first.u8(9),growth=Binary.reader(cart:member("a/0/0/3",data.u8(19))),
    ability=data.size>22 and data.u8(22) or 0,secondAbility=data.size>23 and data.u8(23) or 0,
    gender=gender,female=gender==1,form=form,
    weight=weight(cart,species),pp=pp,moves=moves,stages={},volatile={},
  }
  for stat,value in pairs(stats) do mon[stat]=value end
  return mon
end

return Data
