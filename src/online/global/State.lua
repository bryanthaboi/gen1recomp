local State = {}

local STATUS = { gts = { deposit = true, exchange = true }, talk = { talk = true } }

-- Who may be met again.
State.PARTNERS = 30
State.FRIENDS = 32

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

local function held(slot, gts, member)
  return type(gts) == "table" and hex(gts.op, 32) and STATUS[slot][gts.kind] == true and member(gts.mon) == true
    and (gts.kind ~= "deposit" or State.wanted(gts.wanted)) and (gts.listed == nil or gts.listed == true)
end

local function code(value) return type(value) == "string" and #value == 12 and not value:find("%D") end

local function dated(last)
  return type(last) == "table" and whole(last[1], 2000, 2255) and whole(last[2], 1, 12) and whole(last[3], 1, 31)
end

local function roster(friends)
  if type(friends) ~= "table" or type(friends.list) ~= "table" or #friends.list > State.FRIENDS
      or friends.code ~= nil and not code(friends.code) then
    return false
  end
  for key, one in pairs(friends.list) do
    if not whole(key, 1, #friends.list) or type(one) ~= "table" or not code(one.code)
        or one.pair ~= nil and not hex(one.pair, 32) or one.name ~= nil and (type(one.name) ~= "string" or #one.name > 48)
        or one.look ~= nil and not whole(one.look, 0, 15) or one.last ~= nil and not dated(one.last)
        or not (whole(one.wins, 0, 9999) and whole(one.losses, 0, 9999) and whole(one.trades, 0, 9999)) then
      return false
    end
  end
  return true
end

function State.valid(value, member)
  if type(value) ~= "table" then return false end
  if (value.player ~= nil or value.token ~= nil) and not (hex(value.player, 16) and hex(value.token, 32)) then
    return false
  end
  for slot in pairs(STATUS) do
    if value[slot] ~= nil and not held(slot, value[slot], member) then return false end
  end
  if value.partners ~= nil then
    if type(value.partners) ~= "table" or #value.partners > State.PARTNERS then return false end
    for key, one in pairs(value.partners) do
      if not whole(key, 1, #value.partners) or type(one) ~= "table" or not hex(one.pair, 32)
          or type(one.name) ~= "string" or #one.name > 48 or not whole(one.look, 0, 15)
          or not whole(one.trades, 1, 9999) then
        return false
      end
    end
  end
  if value.passing ~= nil and value.passing ~= true then return false end
  if value.friends ~= nil and not roster(value.friends) then return false end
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
