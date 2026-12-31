-- The species of this session in Black and White: the cartridge's, and those
-- that mods added with pokemon:register. An added one has no files, so what
-- its record leaves out comes from the species it names as its base.
local Binary = require("src.import.gen5.Binary")
-- FIRST is past the picture blocks of forms. The encounter tables have 11 bits.
local Species = {LAST=649,FIRST=712,MAX=2047}
-- added[number] is the base's number.
local added = {}
local cart, pages = nil, nil

function Species.changed() pages=nil end
function Species.reset() for number in pairs(added) do added[number]=nil end cart,pages=nil,nil end
function Species.add(number,base,from) added[number],cart,pages=base,from or cart,nil end
function Species.added(number) return added[number]~=nil end
-- One whose mod is off has the blank entry 0.
function Species.base(number) return added[number] or number>=Species.FIRST and 0 or number end

function Species.known(number)
  return type(number)=="number" and number%1==0 and (number>=1 and number<=Species.LAST or added[number]~=nil)
end
-- One that a save may have, also while its mod is off.
function Species.stored(number)
  return Species.known(number) or type(number)=="number" and number%1==0
    and number>=Species.FIRST and number<=Species.MAX
end
function Species.lost(number) return Species.stored(number) and not Species.known(number) end

-- The number the National Pokédex shows.
function Species.national(number)
  local own=added[number] and cart.words and cart.words.speciesDex
  return own and own[number] or number
end
-- And Unova's, where 999 is none.
function Species.unova(from,number)
  if number>Species.LAST then return 999 end
  return Binary.reader(from:member("a/0/1/6",668)).u16(2*number)
end

-- The species whose Pokédex page this one has. Those that share a number, such
-- as a regional form and its base, share a page: the cartridge's, or the lowest.
function Species.page(number)
  if not added[number] then return number end
  if not pages then
    pages={}
    local first={}
    for own in pairs(added) do
      local dex=Species.national(own)
      pages[own]=dex
      if dex>Species.LAST and own<(first[dex] or math.huge) then first[dex]=own end
    end
    for own,dex in pairs(pages) do pages[own]=first[dex] or dex end
  end
  return pages[number]
end
function Species.key(number) return tostring(Species.page(number)) end

-- The added ones in the order of the National Pokédex.
function Species.list()
  local out={}
  for number in pairs(added) do out[#out+1]=number end
  table.sort(out,function(a,b)
    local x,y=Species.national(a),Species.national(b)
    return x<y or x==y and a<b
  end)
  return out
end

local members={["a/0/1/6"]=true,["a/0/1/8"]=true,["a/0/1/9"]=true,["a/0/2/0"]=true,["a/1/2/3"]=true,["a/1/7/8"]=true}
function Species.member(path,index) return members[path] and Species.base(index) or index end
-- The message banks with a line for each species.
function Species.line(bank,index)
  return (bank==70 or bank>=236 and bank<=277) and Species.base(index) or index
end

return Species
