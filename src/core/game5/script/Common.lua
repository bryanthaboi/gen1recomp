-- Common events have their own members and message banks.
local Common={}
function Common.run(s,id)
  if id==10395 or id==10396 then return s:common(886,id-10394,348) end
  if id==2108 then return s:common(855,9,346) end
  error("unsupported common event "..id)
end
return Common
