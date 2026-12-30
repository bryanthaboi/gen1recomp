local Live = require("src.online.global.Live")

-- The rooms of the Wi-Fi Plaza. Nobody tells where they walk. What is said is
-- a number: 0 to 5 for the steps of a talk, then the answers to 30 questions.
local Plaza = setmetatable({}, { __index = Live })
Plaza.__index = Plaza

Plaza.SLOTS, Plaza.TOYS, Plaza.LOOKS, Plaza.TURN = 20, 27, 18, 126

local EVENTS = { NEON_A1 = true, NEON_A2 = true, NEON_A3 = true, NEON_A4 = true, NEON_A5 = true, NEON_B1 = true,
  NEON_B2 = true, NEON_B3 = true, FIREWORKS_START = true, FIREWORKS_END = true, PARADE = true, CLOSE = true }
local DAY = 86400000

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end
local function hex(value, length)
  return type(value) == "string" and #value == length and not value:find("[^0-9a-f]")
end

local function each(raw, most, read)
  if type(raw) ~= "table" or #raw > most then return end
  local out = {}
  for i, one in ipairs(raw) do
    out[i] = type(one) == "table" and read(one) or nil
    if not out[i] then return end
  end
  return out
end

local function visitor(raw)
  if not whole(raw.slot, 0, Plaza.SLOTS - 1) or not whole(raw.look, 0, Plaza.LOOKS - 1) or not whole(raw.number, 0, 65535)
      or not whole(raw.toy, 0, Plaza.TOYS - 1) or not whole(raw.plays, 0, 1e6) or not whole(raw.gender, 0, 1)
      or not Live.named(raw.name) or type(raw.types) ~= "table" or #raw.types > 2 then
    return
  end
  for _, kind in ipairs(raw.types) do if not whole(kind, 0, 17) then return end end
  return { slot = raw.slot, look = raw.look, number = raw.number, toy = raw.toy, plays = raw.plays, gender = raw.gender,
    name = raw.name, types = { raw.types[1], raw.types[2] }, talks = raw.talks == true }
end

local function story(raw)
  if not whole(raw.n, 0, 1e9) or raw.kind ~= "talk" and raw.kind ~= "toy" or not Live.named(raw.who)
      or not Live.named(raw.other) or raw.kind == "toy" and not whole(raw.toy, 0, Plaza.TOYS - 1) then
    return
  end
  return { n = raw.n, kind = raw.kind, who = raw.who, other = raw.other, toy = raw.toy }
end

local function event(raw)
  if whole(raw[1], 0, DAY) and EVENTS[raw[2]] then return { raw[1], raw[2] } end
end

local function turn(raw)
  if whole(raw[1], 0, 1) and whole(raw[2], 0, Plaza.TURN) then return { raw[1] == 1, raw[2] } end
end

local function talk(raw)
  if type(raw) ~= "table" then return nil, true end
  local turns = each(raw.turns, 1000, turn)
  if not hex(raw.id, 12) or not whole(raw.with, 0, Plaza.SLOTS - 1) or raw.stage ~= "ask" and raw.stage ~= "talk"
      or not turns then
    return
  end
  return { id = raw.id, mine = raw.mine == true, with = raw.with, stage = raw.stage, turns = turns }, true
end

-- Answers the room, false when nothing is new, or nil and a reason.
local function read(data, why)
  if not data then return nil, why end
  if data.waiting then return false end
  local visitors, news, plan = each(data.visitors, Plaza.SLOTS, visitor), each(data.news, 50, story), each(data.plan, 50, event)
  local said, fine = talk(data.talk)
  if not hex(data.room, 24) or not whole(data.rev, 0, 1e9) or not whole(data.slot, 0, Plaza.SLOTS - 1)
      or not whole(data.kind, 0, 4) or not whole(data.season, 0, 4) or not whole(data.at, 0, DAY)
      or not whole(data.over, 0, DAY) or not visitors or not news or not plan or not fine then
    return nil, "offline"
  end
  return { room = data.room, rev = data.rev, slot = data.slot, kind = data.kind, season = data.season, at = data.at,
    over = data.over, visitors = visitors, news = news, plan = plan, talk = said }
end

function Plaza.new(terminal, gen, game) return setmetatable(Live.new(terminal, gen, game), Plaza) end

function Plaza:enter(look, toy, number)
  return read(self:ask("plaza/enter", { look = look, toy = toy, number = number }))
end
-- hold is how many milliseconds the server may think about it. On a Mac nothing
-- else can be sent in that time: src/core/HostShell.lua:158.
function Plaza:wait(room, rev, hold) return read(self:ask("plaza/wait", { room = room, rev = rev, hold = hold })) end
function Plaza:types(room, types) return read(self:ask("plaza/types", { room = room, types = types })) end
function Plaza:play(room) return read(self:ask("plaza/play", { room = room })) end
function Plaza:invite(room, slot) return read(self:ask("plaza/ask", { room = room, slot = slot })) end
function Plaza:answer(room, id, yes) return read(self:ask("plaza/answer", { room = room, talk = id, yes = yes })) end
function Plaza:turn(room, id, value) return read(self:ask("plaza/turn", { room = room, talk = id, value = value })) end
function Plaza:toy(room, id) return read(self:ask("plaza/toy", { room = room, talk = id })) end
function Plaza:stop(room) return read(self:ask("plaza/end", { room = room })) end
function Plaza:leave() return self:ask("plaza/leave", {}) end

return Plaza
