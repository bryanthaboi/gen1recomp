-- src/ribbon.c:29
local Ribbons = {}

local function cell(number)
  if number == 0 then return 2, 20 end
  if number <= 20 then return 2, number - 1 end
  if number <= 31 then return 2, number end
  if number == 32 then return 1, 0 end
  if number <= 52 then return 3, number - 33 end
  return 1, number - 52
end

function Ribbons.read(words)
  local out
  for number = 0, 79 do
    local word, at = cell(number)
    if math.floor(words[word] / 2 ^ at) % 2 == 1 then
      out = out or {}
      out[tostring(number)] = true
    end
  end
  return out
end

function Ribbons.write(ribbons)
  local words = { 0, 0, 0, 0 }
  for number = 0, 79 do
    if ribbons and ribbons[tostring(number)] == true then
      local word, at = cell(number)
      words[word] = words[word] + 2 ^ at
    end
  end
  return words
end

return Ribbons
