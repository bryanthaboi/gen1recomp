-- The Wi-Fi Club, overlay 21 command 0x161: archive a/0/8/9 with the texts of
-- bank 209. One waits for something and a friend joins in.
local App = require("src.core.game5.gts.App")
local Matchup = require("src.core.game5.global.Matchup")
local Screen = require("src.core.game5.club.Screen")
local Talks = require("src.core.game5.gts.Talks")
local TalkClient = require("src.online.global.Talks")
local Train = require("src.core.game5.activities.WifiTrain")
local Club = setmetatable({}, { __index = Screen })
Club.__index = Club

Club.quiet, Club.nested, Club.bank = true, true, 209
Club.picture = "a/0/8/9"
Club.pictures = { act = { 8, 9, 10, 16, stride = 4, own = true } }
local TILES, COLORS = 2, 0
local LIST, PAGE, UPPER = 3, 4, 11
local ROWS, TALL = 3, 64
local REFRESH = 6 * 60
local OUT = { 232, 168, 24, 24 }
local ACTS = { battle = 0, trade = 1 }

local function sheet(self, map, opts) return self.art:layer(TILES, map, COLORS, opts) end
local function centred(self, text, x, y)
  for line in (text .. "\n"):gmatch("(.-)\n") do
    self:put(line, x, y, false, "center")
    y = y + 16
  end
end

-- What a friend is up to, in the words of their row.
function Club:state(one)
  local act = one.doing
  if not act then return Matchup.greeting(self.game, one.line) or "" end
  if act.busy then return self:text(act.act == "trade" and 52 or 51, { one.name }) end
  if act.act == "trade" then return self:text(25) end
  return self:text(60 + act.rule % 4) .. "\n" .. self:text(act.rule < 4 and 64 or 65)
end

function Club:upperScreen()
  local g, scene = love.graphics, self.scene
  g.setColor(1, 1, 1)
  g.draw(sheet(self, UPPER))
  local one = scene and scene.rows and scene.rows[scene.at]
  local known = one and one.known
  if not known then
    self:light(self.player.name, 128, 40, "center")
    self:person(Train.look(self.player), 128, 96)
    local code = self.friends:kept().code
    if code then
      self:light(self:text({ 46, 13 }), 128, 128, "center")
      self:light(Screen.spaced(code), 128, 146, "center")
    end
  else
    self:light(one.name, 72, 32, "center")
    self:person(one.look, 72, 88)
    self:light(self:text(35), 136, 40)
    self:light(self:text(36, { known.wins }), 144, 58)
    self:light(self:text(37, { known.losses }), 192, 58)
    self:light(self:text(38), 136, 80)
    self:light(tostring(known.trades), 144, 98)
    self:light(self:text(42), 16, 128)
    if known.last then self:light(Screen.dated(known.last), 240, 128, "right") end
  end
  self:shut(self.high)
end

function Club:roomPage(page)
  local g = love.graphics
  g.setColor(1, 1, 1)
  g.draw(sheet(self, LIST))
  for i = 1, ROWS do
    local one, y = page.rows[page.from + i], TALL * (i - 1)
    if not one then
      g.setColor(1, 1, 1)
      g.draw(sheet(self, PAGE, { x = 0, y = 3, w = 29, h = 6 }), 0, y + 8)
    else
      g.setColor(1, 1, 1)
      if i ~= (one.own and 1 or 2) then
        g.draw(sheet(self, LIST, { x = 0, y = one.own and 1 or 9, w = 29, h = 7 }), 0, y + 8)
      end
      self:light(one.name, 12, y + 8)
      local lines = one.own and self:text(5) or self:state(one)
      local at = 0
      for line in (lines .. "\n"):gmatch("(.-)\n") do
        if at < 2 then self:put(line, 12, y + 24 + 15 * at) end
        at = at + 1
      end
      if one.doing then self.art:sprite("act", ACTS[one.doing.act], 208, y + 40, { tick = self.tick / 2 }) end
    end
    if page.from + i == page.at then
      g.setColor(1, .55, .1)
      g.setLineWidth(2)
      g.rectangle("line", 5, y + 8, 222, 48, 3)
      g.setLineWidth(1)
      g.setColor(1, 1, 1)
    end
  end
  g.setColor(1, 1, 1)
  g.draw(sheet(self, PAGE, { x = 5, y = 0, w = 2, h = 2 }), OUT[1] + 4, OUT[2] + 4)
end

function Club:waitPage(page)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(sheet(self, PAGE))
  if page.about then centred(self, self:text(page.about, { page.name }), 120, 72) end
  if page.leave then self:button(self:text(32), 152, 164, 72, true, true) end
end

-- ------- the steps

local function enter(self)
  local look, line = Train.look(self.player), Train.line(self.player, 1)
  return self.friends:list(look, line)
end

local function rows(self, list)
  local out = { { own = true, name = self.player.name } }
  for _, one in ipairs(list) do if one.here then out[#out + 1] = one end end
  return out
end

-- Reads the list again and again while the player looks at it.
local function freshen(self, page)
  self.since = (self.since or 0) + 1
  if self.job then
    local ran, list = coroutine.resume(self.job)
    if not ran then error(debug.traceback(self.job, list), 0) end
    if coroutine.status(self.job) ~= "dead" then return end
    self.job, self.since = nil, 0
    if not list then return end
    local on = page.rows[page.at]
    page.rows = rows(self, list)
    page.at = math.min(page.at, #page.rows)
    for i, one in ipairs(page.rows) do if on and not on.own and one.pair == on.pair then page.at = i end end
    page.from = math.max(math.min(page.from, page.at - 1), page.at - ROWS)
  elseif self.since >= REFRESH then self.job = coroutine.create(function() return enter(self) end) end
end

-- The connection carries one request at a time.
local function quiet(self)
  if self.job then self.friends.terminal:cancel() end
  self.job, self.since = nil, 0
end

local function mates(self, list)
  local out = {}
  for _, one in ipairs(list) do if one.pair then out[#out + 1] = one.pair end end
  return out
end

local function battle(self)
  self:say(101)
  local format = self:choice({ 60, 61, 62, 63, 32 })
  if format == 5 then return end
  self:say(101)
  local rule = self:choice({ 64, 65, 32 })
  if rule == 3 then return end
  return format - 1 + 4 * (rule - 1)
end

-- Answers a wish: what to do, under which rule and with whom.
local function wish(self, pairs, question, name)
  self:say(question, { name })
  local what = self:choice({ 22, 25, 32 })
  if what == 1 then
    local rule = battle(self)
    return rule and { act = "battle", rule = rule, pairs = pairs, name = name }
  elseif what == 2 then
    if #self.player.party < 2 then return self:tell(121) end
    return { act = "trade", pairs = pairs, name = name }
  end
end

local function join(self, one)
  local act = one.doing
  if act.act == "battle" then
    if self:ask(105 + act.rule) then return { act = "battle", rule = act.rule, pairs = { one.pair }, name = one.name } end
  elseif #self.player.party < 2 then self:tell(121)
  elseif self:ask(99, { one.name }) then return { act = "trade", pairs = { one.pair }, name = one.name } end
end

local function pick(self, page)
  local one = page.rows[page.at]
  if one.own then
    local all = mates(self, self.friends:kept().list)
    if #all == 0 then return self:tell({ 40, 29 }) end
    return wish(self, all, 5)
  end
  if not one.doing then return wish(self, { one.pair }, 96, one.name) end
  if one.doing.busy then return self:tell(one.doing.act == "trade" and 52 or 51, { one.name }) end
  return join(self, one)
end

local function room(self, list)
  local page = { lower = self.roomPage, rows = rows(self, list), at = 1, from = 0 }
  self:turn(page)
  self.asked = self.asked or {}
  while true do
    freshen(self, page)
    local key, x, y = self:poll()
    local at, hit = page.at, nil
    if key == "up" then at = math.max(1, at - 1) elseif key == "down" then at = math.min(#page.rows, at + 1)
    elseif key == "z" then hit = at
    elseif key == "x" or Screen.within(x, y, unpack(OUT)) then hit = 0
    elseif x and x < 230 and page.rows[page.from + math.floor(y / TALL) + 1] then hit = page.from + math.floor(y / TALL) + 1 end
    if hit or at ~= page.at then self:effect("select") end
    if hit ~= 0 then page.at = hit or at end
    page.from = math.max(math.min(page.from, page.at - 1), page.at - ROWS)
    local own
    if hit then
      quiet(self)
      if hit == 0 then return end
      own = pick(self, page)
    else
      for _, one in ipairs(page.rows) do
        local act = one.doing
        local only = act and act.only and not act.busy
        if not only then self.asked[one.pair or ""] = nil
        elseif not self.asked[one.pair] then
          self.asked[one.pair] = true
          quiet(self)
          self:tell(94, { one.name })
          if self:ask(95, { one.name }) then own = join(self, one) end
          break
        end
      end
    end
    if own then return own end
  end
end

-- Waits until the friend comes, and answers what the server says of them.
local function seek(self, own)
  local client = own.act == "battle" and self.friends or TalkClient.new(self.friends.terminal, 5, self.game)
  local out = { look = Train.look(self.player), line = Train.line(self.player, 1), pairs = own.pairs }
  if own.act == "battle" then out.rule, out.mode, out.team = own.rule, "friend", own.team end
  self:turn({ lower = self.waitPage, about = own.name and 126 or 6, name = own.name, leave = true })
  local job = coroutine.create(function() return client:seek(out) end)
  while true do
    local ran, got, why = coroutine.resume(job)
    if not ran then error(debug.traceback(job, got), 0) end
    if coroutine.status(job) == "dead" then
      if not got then self:trouble(why) end
      return got
    end
    local key, x, y = self:poll()
    if key == "x" or key == "z" or Screen.within(x, y, 152, 164, 72, 24) then
      self:effect("select")
      client.terminal:cancel()
      self:busyWith(function() return client:stop() end)
      return self:tell(74)
    end
  end
end

function Club:main()
  self.scene = { lower = self.waitPage }
  self:both(0)
  self:fade(0, 3)
  local function out(outcome)
    quiet(self)
    self:both(16)
    self.outcome = outcome
    return self:close()
  end
  local own = self.pending
  if own then
    local got = seek(self, own)
    if got then
      self:effect("arrive")
      self:tell(46, { got.rival.name })
      own.got = got
      return out(own)
    end
  else
    local features = self:busyWith(function() return self.friends.terminal:features() end)
    if not (features and features.friends) then
      self:tell({ 470, 7, true })
      return out()
    end
  end
  local list, why = self:busyWith(function() return enter(self) end)
  if not list then
    self:trouble(why)
    return out()
  end
  if #list == 0 then self:tell({ 211, 60 }, self:codeParts()) end
  local choice = room(self, list)
  if not choice then self:busyWith(function() return self.friends:leave() end) end
  return out(choice)
end

function Club:codeParts()
  local code = self.friends:kept().code
  return { self.player.name, [2] = code:sub(1, 4), [3] = code:sub(5, 8), [4] = code:sub(9) }
end

-- ------- between the screens

local function open(g, pending)
  local Now = setmetatable({ pending = pending }, { __index = Club })
  Now.__index = Now
  return App.open(g, Now)
end

local function counted(g, pair, what)
  local Friends = require("src.online.global.Friends")
  local friends = Friends.new(require("src.core.game5.global.Link").terminal(g), 5, g)
  friends:played(pair, what, require("src.core.game5.Clock").date(g.player))
end

local RESULT = { win = "wins", lose = "losses", draw = false }

function Club.open(g)
  for _, path in ipairs({ Club.picture, Screen.people }) do
    local ok, why = pcall(g.cart.archive, g.cart, path)
    if not ok then return g:say((tostring(why):gsub("^.-:%d+: ", ""))) end
  end
  local Friends = require("src.online.global.Friends")
  local Scenes = require("src.core.game5.Scenes")
  Scenes.cover(g, "field", 16)
  local pending
  while true do
    local own = open(g, pending)
    pending = nil
    if not own then break end
    if not own.got then
      if own.act == "trade" then
        Talks.friend(g)
        pending = own
      else
        own.regulation, own.team, own.mine = Matchup.gather(g, own.rule)
        if own.regulation then pending = own end
      end
    elseif own.act == "trade" then
      if Talks.friend(g, own.got) then counted(g, own.got.pair, "trades") end
    else
      local live = Friends.new(require("src.core.game5.global.Link").terminal(g), 5, g)
      local result = RESULT[Matchup.friend(g, own.regulation, live, own.got, own.mine)]
      if result ~= nil and own.got.pair then counted(g, own.got.pair, result or nil) end
    end
  end
  Scenes.reveal(g, 16)
end

return Club
