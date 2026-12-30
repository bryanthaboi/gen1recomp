local bit = require("bit")

local Personality = {}

function Personality.find(seed, tid, sid, want, genderOf, letterOf)
  local nature = want.nature or 0
  local start = seed % 65536
  local owner = bit.bxor(tid, sid)
  local function ok(pid)
    if pid % 25 ~= nature then return false end
    if want.gender and genderOf(pid) ~= want.gender then return false end
    if want.letter and letterOf(pid) ~= want.letter then return false end
    return true
  end
  for i = 0, 65535 do
    local high = (start + i) % 65536
    if want.shiny then
      for k = 0, 7 do
        local pid = high * 65536 + bit.band(bit.bxor(bit.bxor(owner, high), k), 0xFFFF)
        if ok(pid) then return pid end
      end
    else
      for low = (nature - high * 65536) % 25, 65535, 25 do
        if bit.bxor(bit.bxor(owner, high), low) >= 8 and ok(high * 65536 + low) then
          return high * 65536 + low
        end
      end
    end
  end
  return nil
end

return Personality
