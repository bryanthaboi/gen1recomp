-- The items of this session: the cartridge's, and those that mods added with
-- items:register. An added one has no files. Its pocket, picture and what it
-- does come from the item it names as its base.
local ItemList = {LAST=536,FIRST=537,MAX=9999}
-- added[number] is the base's number.
local added = {}

function ItemList.reset() for number in pairs(added) do added[number]=nil end end
function ItemList.add(number,base) added[number]=base end
function ItemList.added(number) return added[number]~=nil end
function ItemList.base(number) return added[number] or number end

-- One that a save may have, also while its mod is off.
function ItemList.stored(number)
  return type(number)=="number" and number%1==0 and number>=1 and number<=ItemList.MAX
end
-- One that is only in a save because its mod is off.
function ItemList.lost(number)
  return ItemList.stored(number) and number>=ItemList.FIRST and not added[number]
end

function ItemList.list()
  local out={}
  for number in pairs(added) do out[#out+1]=number end
  table.sort(out)
  return out
end

-- item_data omits the unused item IDs and the gap between HMs and key items.
local function offset(id) return id-(id>428 and 23 or id>134 and 22 or 0) end
-- An item's place in it. An added one has a place of its own for changes, and
-- until something is there it reads its base's.
function ItemList.place(id) return added[id] and id or offset(id) end
function ItemList.data(cart,id) return cart:member("a/0/1/7",ItemList.place(id)) end
function ItemList.member(path,index) return path=="a/0/1/7" and added[index] and offset(added[index]) or index end
function ItemList.line(bank,index) return bank>=221 and bank<=224 and added[index] or index end

return ItemList
