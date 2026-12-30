-- The species of this session: the cartridge's, and those that mods added with
-- pokemon:register. An added one has no files, so what its record leaves out
-- comes from the species it names as its base.
local Species = {LAST=493,FIRST=552,MAX=999}
-- added[number] is the base's number. FIRST is past the icons of forms, and
-- a picture is asked for as species + 1000 times the form.
local added = {}

function Species.reset() for number in pairs(added) do added[number]=nil end end
function Species.add(number,base) added[number]=base end
function Species.added(number) return added[number]~=nil end
function Species.base(number) return added[number] or number end

function Species.known(number)
  return type(number)=="number" and number%1==0 and (number>=1 and number<=Species.LAST or added[number]~=nil)
end

-- One that a save may have, also while its mod is off.
function Species.stored(number)
  return Species.known(number) or type(number)=="number" and number%1==0
    and number>=Species.FIRST and number<=Species.MAX
end

-- The number the Pokédex shows.
function Species.national(cart,number)
  local own=cart.words and cart.words.speciesDex
  return own and own[number] or number
end

-- The added ones in the order of the National Pokédex.
function Species.list(cart)
  local out={}
  for number in pairs(added) do out[#out+1]=number end
  table.sort(out,function(a,b)
    local x,y=Species.national(cart,a),Species.national(cart,b)
    return x<y or x==y and a<b
  end)
  return out
end

-- The archives with members for each species: how many, and where they start.
local members={["a/0/0/2"]={1,0},["a/0/3/3"]={1,0},["a/0/3/4"]={1,0},["a/0/0/4"]={6,0},["a/0/0/5"]={4,0},
  ["a/0/2/0"]={1,7},["a/0/6/9"]={1,3}}
function Species.member(path,index)
  local row=members[path]
  if not row or next(added)==nil then return index end
  local number=math.floor((index-row[2])/row[1])
  return index+(Species.base(number)-number)*row[1]
end

-- The message banks with a line for each species.
function Species.line(bank,index)
  return (bank==237 or bank>=803 and bank<=828) and Species.base(index) or index
end

return Species
