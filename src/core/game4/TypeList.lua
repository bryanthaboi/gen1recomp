-- The types of this session: the cartridge's 0 to 17, and those that mods
-- added with type_chart:register.
local TypeList = {FIRST=18,MAX=31}
-- By number, as mods spell them.
TypeList.names = {}
local cartridge = require("src.mods.UnifiedBattle").TYPES

function TypeList.reset()
  for number in pairs(TypeList.names) do TypeList.names[number]=nil end
  for number,name in pairs(cartridge) do TypeList.names[number]=name end
end
TypeList.reset()
function TypeList.add(number,name) TypeList.names[number]=name end
function TypeList.added(number) return number>=TypeList.FIRST and TypeList.names[number]~=nil end

function TypeList.list()
  local out={}
  for number=TypeList.FIRST,TypeList.MAX do if TypeList.names[number] then out[#out+1]=number end end
  return out
end

return TypeList
