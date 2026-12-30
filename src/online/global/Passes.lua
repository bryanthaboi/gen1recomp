local State = require("src.online.global.State")
local Videos = require("src.online.global.Videos")
local City = require("src.core.game5.script.CityActivities")

-- The cards that Black and White players leave for each other.
local Passes = setmetatable({}, { __index = Videos })
Passes.__index = Passes

local MOST, RESIDENTS, THANKS = 30, 30, 60
local STARTERS = { [495] = true, [498] = true, [501] = true }
-- These answers are read off the card.
local READ = { [0] = true, [1] = true, [8] = true, [29] = true }

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function pair(value) return type(value) == "string" and #value == 32 and not value:find("[^0-9a-f]") end

local function count(set)
  local n = 0
  for _, one in pairs(set or {}) do if one then n = n + 1 end end
  return n
end

function Passes.new(terminal, game)
  return setmetatable(Videos.new(terminal, 5, game), Passes)
end

-- All that others learn of a player, next to the name.
function Passes.card(p)
  local services = p.services or {}
  local card = { badges = math.min(8, count(p.badges)), seen = math.min(649, count(p.seen)),
    hours = math.min(999, math.floor((p.playtime or 0) / 3600)), answers = {}, visitors = {},
    starter = STARTERS[p.starter] and p.starter or nil }
  for key, answer in pairs(services.answers or {}) do
    local question = tonumber(key)
    if question and not READ[question] and City.counts[question] and whole(answer, 1, City.counts[question]) then
      card.answers[tostring(question)] = answer
    end
  end
  for i, person in ipairs(services.city and services.city.visitors or {}) do
    if i <= 10 then card.visitors[i] = person.id end
  end
  return card
end

-- A card as the player table that a local card would be, or nil.
local function read(raw)
  local card = type(raw) == "table" and raw.card
  if type(card) ~= "table" or not pair(raw.pair) or not Videos.named(raw.name) or not whole(raw.gender, 0, 1)
      or raw.version ~= "black" and raw.version ~= "white" or not whole(card.badges, 0, 8)
      or not whole(card.seen, 0, 649) or not whole(card.hours, 0, 999)
      or card.starter ~= nil and not STARTERS[card.starter]
      or type(card.answers) ~= "table" or type(card.visitors) ~= "table" or #card.visitors > 10 then
    return
  end
  local answers, visitors, known = {}, {}, {}
  for key, answer in pairs(card.answers) do
    local question = tonumber(key)
    if not question or READ[question] or not City.counts[question] or not whole(answer, 1, City.counts[question]) then
      return
    end
    answers[tostring(question)] = answer
  end
  for i, id in ipairs(card.visitors) do
    if not whole(id, 0, RESIDENTS - 1) or known[id] then return end
    known[id], visitors[i] = true, { id = id }
  end
  return { key = raw.pair, name = raw.name, gender = raw.gender == 1 and "girl" or "boy", version = raw.version,
    starter = card.starter, playtime = card.hours * 3600, badges = card.badges, seen = card.seen,
    fresh = raw.fresh == true, thanked = raw.thanks == true,
    services = { answers = answers, city = { visitors = visitors } } }
end

function Passes.agreed(p) return State.of(p).passing == true end
function Passes.agree(p, on) State.of(p).passing = on and true or nil end

-- Answers the players of today, the new ones first, and who said thanks.
function Passes:look(p)
  local data, why = self:ask("passes/look", { card = Passes.card(p) })
  if not data then return nil, why end
  if type(data.cards) ~= "table" or #data.cards > MOST or type(data.thanks) ~= "table" or #data.thanks > THANKS then
    return nil, "offline"
  end
  local out, thanks = {}, {}
  for _, raw in ipairs(data.cards) do
    local one = read(raw)
    if one then out[#out + 1] = one end
  end
  for i, key in ipairs(data.thanks) do
    if not pair(key) then return nil, "offline" end
    thanks[i] = key
  end
  return out, thanks
end

function Passes:thank(key) return self:ask("passes/thank", { pair = key }) end

return Passes
