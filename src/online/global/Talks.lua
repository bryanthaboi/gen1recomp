local Live = require("src.online.global.Live")
local State = require("src.online.global.State")

-- GTS Negotiations: meets another player and goes through the steps of a
-- trade, in rounds of offer, pick and agree. Gts.talk makes the trade itself.
local Talks = setmetatable({}, { __index = Live })
Talks.__index = Talks

Talks.OFFERS = 3
Talks.BANDS = { [0] = { 1, 100 }, { 1, 49 }, { 50, 50 }, { 51, 100 } }

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Talks.new(terminal, gen, game)
  return setmetatable(Live.new(terminal, gen, game), Talks)
end

local function met(data)
  if not Live.matched(data) or type(data.pair) ~= "string" or #data.pair ~= 32 or data.pair:find("[^0-9a-f]")
      or not whole(data.level, 0, 3) then
    return nil
  end
  local rival = data.rival
  return { match = data.match, pair = data.pair, level = data.level,
    rival = { name = rival.name, look = rival.look, line = rival.line } }
end

function Talks:seek(wish) return self:meet("talks/seek", wish, met) end
function Talks:stop() return self:ask("talks/stop", {}) end

function Talks:link(match)
  local link = Live.link(self, match)
  link.swap, link.here = "talks/step", "talks/here"
  link.read = function(data) return data.value end
  return link
end

-- What the other says of each step.
Talks.sound = {
  offer = function(value, cargo, level)
    if type(value) ~= "table" or #value < 1 or #value > Talks.OFFERS then return false end
    local band = Talks.BANDS[level]
    for _, mon in ipairs(value) do
      if type(mon) ~= "table" or not cargo:shown(mon) or mon.level < band[1] or mon.level > band[2] then return false end
    end
    return true
  end,
  pick = function(value, _, _, count) return whole(value, 1, count) end,
  agree = function(value) return type(value) == "boolean" end,
}

-- ------- who may be met again

function Talks:partners() return State.of(self.terminal.save()).partners or {} end

function Talks:partner(pair)
  for i, one in ipairs(self:partners()) do
    if one.pair == pair then return one, i end
  end
end

function Talks:met(got)
  local state = State.of(self.terminal.save())
  local known, at = self:partner(got.pair)
  state.partners = state.partners or {}
  if known then table.remove(state.partners, at) end
  table.insert(state.partners, 1, { pair = got.pair, name = got.rival.name, look = got.rival.look,
    trades = math.min(9999, (known and known.trades or 0) + 1) })
  state.partners[State.PARTNERS + 1] = nil
  return self.terminal.write()
end

return Talks
