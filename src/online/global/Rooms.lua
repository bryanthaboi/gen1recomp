local Videos = require("src.online.global.Videos")

-- The rooms where players meet each other's teams. check(entry) answers the
-- parts of a sent Pokémon that the game can use, or nil. says(line), if given,
-- answers whether the game knows a sentence.
local Rooms = setmetatable({}, { __index = Videos })
Rooms.__index = Rooms

local TEAM, TRAINERS, LEADERS, MOST, LOOKS, LINES = 3, 7, 30, 200, 16, 3

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Rooms.new(terminal, gen, game, check, says)
  local self = setmetatable(Videos.new(terminal, gen, game), Rooms)
  self.check, self.says = check, says
  return self
end

local function line(self, raw)
  if type(raw) ~= "table" or type(raw.words) ~= "table" or not whole(raw.bank, 0, self.gen == 5 and 6 or 4)
      or not whole(raw.number, 0, self.gen == 5 and 20 or 19) then
    return nil
  end
  local out = { bank = raw.bank, number = raw.number, words = {} }
  for i = 1, 2 do
    local word = raw.words[i]
    if word == nil then break end
    if not whole(word, 0, 65535) then return nil end
    out.words[i] = word
  end
  if self.says then return self.says(out) and out or nil end
  return (not self.kind.greeting or self.kind.greeting(self.game, out)) and out or nil
end

local function person(raw)
  if type(raw) ~= "table" or not Videos.named(raw.name) or not whole(raw.gender, 0, 1)
      or not whole(raw.look, 0, LOOKS - 1) then return nil end
  return { name = raw.name, gender = raw.gender, look = raw.look }
end

local function trainer(self, raw)
  local out = person(raw)
  if not out or type(raw.team) ~= "table" or #raw.team ~= TEAM then return nil end
  out.team = {}
  for i, mon in ipairs(raw.team) do
    if type(mon) ~= "table" or mon.nickname ~= nil and not Videos.named(mon.nickname) then return nil end
    local ran, entry = pcall(self.check, mon)
    if not ran or not entry then return nil end
    out.team[i] = entry
  end
  if type(raw.lines) == "table" and #raw.lines == LINES then
    local lines = {}
    for i = 1, LINES do lines[i] = line(self, raw.lines[i]) end
    if lines[1] and lines[2] and lines[3] then out.lines = lines end
  end
  return out
end

-- How many rooms a rank has, or nil and a reason, as for all of these.
function Rooms:count(rank)
  local data, why = self:ask("rooms/count", { rank = rank })
  if not data then return nil, why end
  if not whole(data.rooms, 1, MOST) then return nil, "offline" end
  return data.rooms
end

-- Up to seven trainers, the best first. One whose team this game can't use is
-- left out.
function Rooms:enter(rank, room)
  local data, why = self:ask("rooms/enter", { rank = rank, room = room })
  if not data then return nil, why end
  if type(data.trainers) ~= "table" then return nil, "offline" end
  local out = {}
  for _, raw in ipairs(data.trainers) do
    if #out < TRAINERS then out[#out + 1] = trainer(self, raw) end
  end
  return out
end

function Rooms:send(result)
  local data, why = self:ask("rooms/send", result)
  if not data then return nil, why end
  return data.sent == true or nil, "offline"
end

function Rooms:leaders(rank, room)
  local data, why = self:ask("rooms/leaders", { rank = rank, room = room })
  if not data then return nil, why end
  if type(data.leaders) ~= "table" then return nil, "offline" end
  local out = {}
  for _, raw in ipairs(data.leaders) do
    local one = #out < LEADERS and person(raw)
    if one then
      one.line = line(self, raw.line)
      out[#out + 1] = one
    end
  end
  return out
end

return Rooms
