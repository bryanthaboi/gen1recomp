local Videos = require("src.online.global.Videos")

-- The nightly dream of Black and White, which other players share.
local Dreams = setmetatable({}, { __index = Videos })
Dreams.__index = Dreams

Dreams.AREAS = 7
Dreams.FIRST, Dreams.LAST = 149, 212
local PALS = 5

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Dreams.berry(id) return whole(id, Dreams.FIRST, Dreams.LAST) end

function Dreams.new(terminal, game)
  return setmetatable(Videos.new(terminal, 5, game), Dreams)
end

local function plain(value) if type(value) == "number" then return value end end

function Dreams:sleep(species, berry)
  local data, why = self:ask("dreams/sleep", { species = species, berry = berry })
  if not data then return nil, why end
  local took, found = plain(data.took), plain(data.found)
  if not whole(data.day, 1, 1e6) or not whole(data.area, 1, Dreams.AREAS) or took and not Dreams.berry(took)
      or found and not Dreams.berry(found) or type(data.pals) ~= "table" or #data.pals > PALS then
    return nil, "offline"
  end
  local pals = {}
  for _, one in ipairs(data.pals) do
    if type(one) == "table" and Videos.named(one.name) and whole(one.species, 1, 649)
        and (one.version == "black" or one.version == "white") then
      pals[#pals + 1] = { name = one.name, species = one.species, version = one.version }
    end
  end
  return { day = data.day, area = data.area, took = took, found = found, pals = pals }
end

return Dreams
