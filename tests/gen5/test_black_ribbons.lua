local T = require("tests.harness").suite("Black ribbon keys")
local Ribbons = require("src.core.game5.Ribbons")
local used,total={},0
for field=0,200 do
  local key=Ribbons.key(field)
  if key then
    T.check(not used[key] and tonumber(key)<Ribbons.count,"field "..field.." has its own slot")
    used[key],total=true,total+1
  end
end
T.eq(total,Ribbons.count,"every ribbon has a field")
for field,key in pairs({[97]="0",[77]="1",[96]="20",[98]="21",[101]="24",[25]="32",[120]="33",[139]="52",[26]="53",[45]="72"}) do
  T.eq(Ribbons.key(field),key,"field "..field)
end
local gift={}
for i,field in ipairs({105,106,107,108,51,52,44,47,48,49,50,102,103,104,46}) do gift[i]=Ribbons.key(field) end
T.eq(table.concat(gift," "),"28 29 30 31 78 79 71 74 75 76 77 25 26 27 73","overlay 10 0x02170068 gift ribbons")
T.finish()
