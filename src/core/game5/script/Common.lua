-- Common events have their own members and message banks.
local Common={}
local Rewards=require("src.core.game5.script.Rewards")

-- Return the member, entry and message bank that own an event. True marks
-- an event which Lua runs without interpreting a cartridge entry.
function Common.resolve(id)
  -- Overlay 10 +0x1b20a. The League plaza includes this event at
  -- the guard's home tile, which is empty during the first challenge.
  if id==2000 then return 854,1,158 end
  if id==2108 then return 855,9,346 end
  if id==0xaf3 then return 862,4,283 end
  if id>3000 and id<=3615 then return 863,id-3000 end
  if id>5000 and id<=5615 then return 863,id-5000 end
  if id>=10380 and id<=10382 then return 884,id-10379,281 end
  if id==10395 or id==10396 then return 886,id-10394,348 end
  -- Overlay 10 +0x1b0de maps the special pedestrians to this bank.
  if id>=10350 and id<=10377 then return 883,id-10349,159 end
  local member,entry,bank=Rewards.resolve(id)
  return member,entry,bank
end

function Common.run(s,id)
  if require("src.core.game5.DexEvaluation").run(s,id) then return end
  if Rewards.run(s,id) then return end
  if id>3000 and id<=3615 or id>5000 and id<=5615 then
    return require("src.core.game5.script.Trainers").run(s,id)
  end
  local member,entry,bank=Common.resolve(id)
  if not member then error("unsupported common event "..id) end
  return s:common(member,entry,bank)
end
return Common
