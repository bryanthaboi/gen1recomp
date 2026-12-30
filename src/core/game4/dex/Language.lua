-- The languages of the Pokédex, in its own order (pokedex_language.c), and
-- the message banks with the names, categories and descriptions in each. A
-- Pokémon of the player's own keeps no language: it is English.
local Language = {}
local codes = {[0]=1,2,3,5,4,7} -- Japanese, English, French, German, Italian, Spanish
local banks = {[0]={822,828,810},{237,816,803},{818,824,806},{819,825,807},{820,826,808},{821,827,809}}
Language.english = 1

function Language.flag(code)
  for flag=0,5 do if codes[flag]==(code or 2) then return flag end end
end
function Language.name(flag) return banks[flag][1] end
function Language.category(flag) return banks[flag][2] end
-- Overlay 18 selects the native description bank by edition. The foreign
-- descriptions, species names and categories are common to both.
function Language.words(flag,cart)
  if flag==Language.english and cart and cart.version=="soulsilver" then return 804 end
  return banks[flag][3]
end

function Language.foreign(mon) return mon.language~=nil and mon.language~=2 end

-- What has been caught of a species in another language is noted by its flag.
function Language.note(p,species,code)
  local flag=Language.flag(code)
  if not flag or flag==Language.english then return end
  local id=tostring(species)
  p.dexLanguages=p.dexLanguages or {}
  local list=p.dexLanguages[id] or {}
  for _,known in ipairs(list) do if known==flag then return end end
  list[#list+1]=flag
  p.dexLanguages[id]=list
end

-- From the first one on, the Pokédex shows languages everywhere.
function Language.any(p) return p.dexLanguages~=nil and next(p.dexLanguages)~=nil end

function Language.has(p,species,flag)
  if flag==Language.english then return true end
  for _,known in ipairs((p.dexLanguages or {})[tostring(species)] or {}) do
    if known==flag then return true end
  end
  return false
end

-- The next one that was caught of a species, by 1 or -1.
function Language.turn(p,species,flag,by)
  repeat flag=(flag+by)%6 until Language.has(p,species,flag)
  return flag
end

return Language
