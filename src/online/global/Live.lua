local Videos = require("src.online.global.Videos")

-- Meets another player and passes messages on. The server gives neither the
-- other's message before it has both.
local Live = setmetatable({}, { __index = Videos })
Live.__index = Live

Live.QUIET, Live.PAUSE, Live.TRIES = 20, 2, 12

local LOOKS, TEXT = 16, 2000

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function card(raw)
  if type(raw) ~= "table" or not whole(raw.rating, 0, 1e5) or not whole(raw.battles, 0, 1e9)
      or not whole(raw.wins, 0, 1e9) or not whole(raw.losses, 0, 1e9) then
    return nil
  end
  return { rating = raw.rating, battles = raw.battles, wins = raw.wins, losses = raw.losses }
end

Live.record = card

function Live.new(terminal, gen, game)
  local self = setmetatable(Videos.new(terminal, gen, game), Live)
  self.clock = os.time
  return self
end

function Live:pause(seconds)
  local till = self.clock() + seconds
  while self.clock() < till do coroutine.yield("pending") end
end

-- The player's record under a rule, or nil and a reason, as for all of these.
function Live:card(rule)
  local data, why = self:ask("live/card", { rule = rule })
  if not data then return nil, why end
  return card(data.card), "offline"
end

local function met(data)
  local rival = data.rival
  local record = type(rival) == "table" and card(rival.card)
  if not Live.matched(data) or not whole(data.seat, 0, 1) or not whole(data.seed, 1, 2147483646) or not record
      or not whole(rival.gender, 0, 1) or type(rival.team) ~= "table" or #rival.team < 1 or #rival.team > 6 then
    return nil
  end
  local pair = type(data.pair) == "string" and #data.pair == 32 and not data.pair:find("[^0-9a-f]") and data.pair or nil
  return { match = data.match, seat = data.seat, seed = data.seed, pair = pair, rival = { name = rival.name, gender = rival.gender,
    look = rival.look, line = rival.line, team = rival.team, card = record } }
end

function Live.matched(data)
  local rival = data.rival
  return type(data.match) == "string" and #data.match == 24 and not data.match:find("[^0-9a-f]")
    and type(rival) == "table" and Videos.named(rival.name) and whole(rival.look, 0, LOOKS - 1)
end

function Live:seek(wish) return self:meet("live/seek", wish, met) end

-- Goes on until somebody comes.
function Live:meet(route, wish, read)
  local tries = 0
  while true do
    local data, why = self:ask(route, wish)
    wish.again = true
    if data and data.match then
      local found = read(data)
      return found, not found and "offline" or nil
    end
    if data then
      tries = 0
      coroutine.yield("pending")
    else
      tries = tries + 1
      if why ~= "offline" and why ~= "rate_limited" or tries > 3 then return nil, why end
      self:pause(Live.PAUSE)
    end
  end
end

function Live:stop() return self:ask("live/stop", {}) end

-- result is "win", "lose", "draw" or "void". Answers the player's record and
-- whether the battle counts.
function Live:finish(match, result)
  local tries = 0
  while true do
    local data, why = self:ask("live/finish", { match = match, result = result })
    if data and not data.waiting then return card(data.card), data.counted == true end
    if not data then
      tries = tries + 1
      if why ~= "offline" and why ~= "rate_limited" or tries > 3 then return nil, why end
      self:pause(Live.PAUSE)
    else coroutine.yield("pending") end
  end
end

-- ------- a stream for Exchange

local Link = { swap = "live/swap", here = "live/here" }
Link.__index = Link

function Link.read(data)
  if type(data.text) == "string" and #data.text <= TEXT then return data.text end
end

function Live:link(match)
  return setmetatable({ live = self, match = match, n = 0, last = self.clock(), come = {} }, Link)
end

function Link:send(text) self:post({ text = text }) end

function Link:post(body)
  self.n = self.n + 1
  body.match, body.n = self.match, self.n
  self.out = body
end

local function swap(self, out)
  local tries = 0
  while true do
    local data, why = self.live:ask(self.swap, out)
    if data and data.left then return "gone" end
    local value
    if data then value = self.read(data) end
    if value ~= nil then
      self.late = data.over == true
      self.come[#self.come + 1] = value
      return
    end
    if data then
      tries = 0
      coroutine.yield("pending")
    else
      tries = tries + 1
      if why ~= "offline" and why ~= "rate_limited" or tries > Live.TRIES then return why == "offline" and "lost" or "gone" end
      self.live:pause(Live.PAUSE)
    end
  end
end

local function here(self)
  local data, why = self.live:ask(self.here, { match = self.match })
  if data and data.left or why == "no_match" then return "gone" end
end

-- Once a frame. A player who is thinking is still there.
function Link:beat()
  if self.closed then return end
  if not self.thread then
    local work
    if self.out then
      local out = self.out
      self.out, work = nil, function() return swap(self, out) end
    elseif self.live.clock() - self.last >= Live.QUIET then work = function() return here(self) end
    else return end
    self.thread = coroutine.create(work)
  end
  local ok, over = coroutine.resume(self.thread)
  if not ok then error(debug.traceback(self.thread, over), 0) end
  if coroutine.status(self.thread) == "dead" then
    self.thread, self.last = nil, self.live.clock()
    self.closed = over
  end
end

function Link:take()
  self:beat()
  if self.come[1] ~= nil then return table.remove(self.come, 1) end
  return nil, self.closed
end

return Live
