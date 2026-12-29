local State = {}

local STATUS = { deposit = true, exchange = true }

local function hex(value, length)
  return type(value) == "string" and #value == length and not value:find("[^0-9a-f]")
end

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function State.wanted(want)
  return type(want) == "table" and whole(want.species, 1, 649) and whole(want.gender, 0, 3)
    and whole(want.min, 1, 100) and whole(want.max, want.min, 100)
end

local function held(gts, member)
  return type(gts) == "table" and hex(gts.op, 32) and STATUS[gts.kind] == true and member(gts.mon) == true
    and (gts.kind == "exchange" or State.wanted(gts.wanted)) and (gts.listed == nil or gts.listed == true)
end

function State.valid(value, member)
  if type(value) ~= "table" then return false end
  if (value.player ~= nil or value.token ~= nil) and not (hex(value.player, 16) and hex(value.token, 32)) then
    return false
  end
  if value.gts ~= nil and not held(value.gts, member) then return false end
  if value.owed ~= nil then
    if type(value.owed) ~= "table" then return false end
    for key, op in pairs(value.owed) do
      if not whole(key, 1, #value.owed) or not hex(op, 32) then return false end
    end
  end
  return true
end

function State.of(save)
  save.globalTerminal = save.globalTerminal or {}
  return save.globalTerminal
end

return State
