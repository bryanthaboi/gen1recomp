-- The script a trainer picks its moves with. The original runs it once for
-- each AI flag a trainer has and adds the result to every move's score. It is
-- one table of words in an overlay: commands with their arguments and jumps,
-- all counted in words. The first 32 words say where each flag's part starts.
local Binary = require("src.import.gen5.Binary")
local TrainerAI = {count=10607, flags=32}

-- `entries[flag]` is the first word of a flag's part, `words[i]` a signed
-- word. Both count from 0, as the script does.
function TrainerAI.parse(bytes)
  local r = Binary.reader(bytes)
  assert(r.size == TrainerAI.count*4, "Invalid trainer AI script")
  local ai = {entries={}, words={}}
  for i = 0, TrainerAI.count-1 do
    local n = r.u32(i*4)
    ai.words[i] = n < 0x80000000 and n or n-0x100000000
  end
  for flag = 0, TrainerAI.flags-1 do
    local at = ai.words[flag]
    assert(at >= TrainerAI.flags and at < TrainerAI.count, "Invalid trainer AI entry")
    ai.entries[flag] = at
  end
  return ai
end

return TrainerAI
