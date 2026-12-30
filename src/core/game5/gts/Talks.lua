-- GTS Negotiations. Its screens are archive a/1/4/4, with texts of the system
-- banks 40 and 159. The Pokémon are chosen and shown as at the GTS.
local App = require("src.core.game5.gts.App")
local Buttons = require("src.core.game5.menu.Buttons")
local Client = require("src.online.global.Talks")
local Gts = require("src.online.global.Gts")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game5.global.Link")
local Matchup = require("src.core.game5.global.Matchup")
local Train = require("src.core.game5.activities.WifiTrain")
local Talks = setmetatable({}, { __index = App })
Talks.__index = Talks

Talks.globes = "a/1/4/4"
local SETS = { main = { 7, 11, 23, 2, stride = 4, own = true } }
local FIND, DEAL = 40, 159
local WHITE = { color = { 1, 1, 1 }, shadow = { .3, .3, .3 }, align = "center" }
local LOOK = 11
local ROWS, TALL = 3, 48
local CANCEL = { 164, 191, 184, 255 }
local SEARCH = { 164, 191, 104, 175 }

-- What the shared pages say here instead.
local OWN = { [17] = { DEAL, 113 }, [26] = { DEAL, 142 }, [87] = { DEAL, 3 }, [88] = { DEAL, 0 }, [89] = { DEAL, 5 } }

function Talks:text(id, values)
  local own = type(id) == "table" and id or OWN[id]
  if own then return self:line(own[1], own[2], values) end
  return App.text(self, id, values)
end

function Talks.open(game) return App.open(game, Talks) end

function Talks:prepare()
  self.globe = Kit.new(self.cart, self.kit.ui, Talks.globes, SETS)
  self.buttons = Buttons.new(self.cart, self.game.font)
  self.talks = Client.new(Link.terminal(self.game), 5, self.game)
  self.gts = Gts.new(self.talks.terminal, self.cargo, "talk")
  local cargo, refusal = self.cargo, self.cargo.refusal
  cargo.club = self.nested
  cargo.refusal = function(own, ref)
    local mon = own.adapter:listFor(ref)[ref.index]
    for _, one in ipairs(self.offered or {}) do if one.mon == mon then return "chosen" end end
    local band = self.got and mon and Client.BANDS[self.got.level]
    if band and (mon.level < band[1] or mon.level > band[2]) then return "level" end
    return refusal(own, ref)
  end
end

-- The other game hears of this one while the player thinks.
function Talks:frame()
  if self.link then self.link:beat() end
end

-- ------- the pictures

function Talks:label(text, x, y, align)
  WHITE.align = align
  self.kit.ui.normal:draw(text, x, y, WHITE)
end

local function centred(self, text, x, y, dark)
  for line in (text .. "\n"):gmatch("(.-)\n") do
    if dark then self:put(line, x, y, false, "center") else self:label(line, x, y, "center") end
    y = y + 16
  end
end

function Talks:card()
  local got, globe = self.got, self.globe
  love.graphics.draw(globe:layer(6, 15, 1))
  globe:sprite("main", LOOK + got.rival.look, 144, 68, { tick = self.tick / 2 })
  centred(self, got.rival.name, 128, 80, true)
  centred(self, self:text({ FIND, 40 }), 208, 34)
  centred(self, tostring(got.trades), 208, 52)
  centred(self, self:text({ FIND, 35 }), 128, 106)
  if got.greeting then centred(self, got.greeting, 128, 124) end
end

function Talks:upperScreen()
  local scene, globe = self.scene, self.globe
  love.graphics.setColor(1, 1, 1)
  if scene and scene.upper then scene.upper(self, scene)
  else
    globe:back(1)
    love.graphics.draw(globe:layer(6, 12, 1))
    if scene and scene.code then
      local code = globe:layer(6, 14, 1, { h = 32 })
      local y = math.floor(self.tick / 2) % 256
      love.graphics.draw(code, 0, y - 256)
      love.graphics.draw(code, 0, y)
    elseif self.got then self:card() end
  end
  self:shut(self.high)
end

local function base(self)
  self.on = nil
  self.globe:back(1)
  love.graphics.draw(self.globe:layer(6, 17, 1))
end

local function button(self, box, text, no, lit) self.buttons:draw(text, box[3], box[1], box[4] - box[3] + 1, lit, no) end
local function cancel(self, lit) button(self, CANCEL, self:text({ FIND, 33 }), true, lit) end
local function within(box, x, y) return x and x >= box[3] and x <= box[4] and y >= box[1] and y <= box[2] end

function Talks:waysPage(page)
  local globe = self.globe
  base(self)
  love.graphics.draw(globe:layer(8, 18, 3))
  centred(self, self:text({ FIND, 32 }), 128, 6)
  for i = 0, 1 do centred(self, self:text({ FIND, i }), 129, 57 + 48 * i, true) end
  if page.at < 3 then globe:sprite("main", 5, 129, 17 + 48 * page.at, { tick = self.tick / 2 }) end
  cancel(self, page.at == 3)
end

local LEVELS, KINDS = { [0] = 7, 4, 5, 6 }, { [0] = 12, 8, 9, 10, 11 }
local WISH = { { "level", 3, LEVELS, 168, 48 }, { "want", 23, KINDS, 180, 88 }, { "have", 24, KINDS, 180, 128 } }

function Talks:wishPage(page)
  local globe = self.globe
  base(self)
  love.graphics.draw(globe:layer(8, 19, 3))
  centred(self, self:text({ FIND, 20 }), 128, 0)
  for i, row in ipairs(WISH) do
    self:label(self:text({ FIND, row[2] }), 16, row[5])
    centred(self, row[1] == "level" and page.wish.level == 0 and self:text({ DEAL, 123 })
      or self:text({ FIND, row[3][page.wish[row[1]]] }), row[4], row[5], true)
    if i == page.at then globe:sprite("main", i == 1 and 6 or 7, 168, row[5] + 8, { tick = self.tick / 2 }) end
  end
  button(self, SEARCH, self:text({ FIND, 18 }), false, page.at == 4)
  cancel(self, page.at == 5)
end

function Talks:huntPage()
  base(self)
  centred(self, self:text({ FIND, 14 }), 128, 80)
  cancel(self, true)
end

-- Up to three rows: Pokémon, people met before, or just a text.
function Talks:rowsPage(page)
  local globe, from = self.globe, page.from or 0
  base(self)
  for i = 1, ROWS do
    local row = page.rows[from + i]
    if row then
      local y = TALL * i - TALL
      love.graphics.setColor(1, 1, 1)
      love.graphics.draw(globe:layer(8, 21, 3, { w = 31, h = 6 }), 4, y)
      if from + i == page.at then globe:sprite("main", 8, 128, y + 24, { tick = self.tick / 2 }) end
      if row.mon then
        love.graphics.setColor(1, 1, 1)
        self.game.battle:icon({ id = row.mon.species, form = row.mon.form, gender = ({ 0, 1 })[row.mon.gender] }, 8, y + 8, 0)
        self:label(self:called(row.mon), 56, y + 8)
        self:label(self:text(106) .. " " .. row.mon.level, 152, y + 8)
        if (row.mon.item or 0) > 0 then self:label(self:item(row.mon.item), 56, y + 25) end
      else
        self:label(row.text, 56, y + 8)
        if row.trades then self:label(self:text({ FIND, 40 }) .. " " .. row.trades, 56, y + 25) end
      end
    end
  end
  if page.leave then cancel(self, page.at > #page.rows) end
end

-- ------- choosing

-- Answers the row, or nil to go back.
local function rowOf(self, page)
  while true do
    local key, x, y = self:poll()
    local at = page.at
    if key == "up" or key == "l" then at = math.max(1, at - (key == "l" and ROWS or 1))
    elseif key == "down" or key == "r" then at = math.min(#page.rows, at + (key == "r" and ROWS or 1))
    elseif key == "x" or page.leave and within(CANCEL, x, y) then
      self:effect("select")
      return
    elseif key == "z" then
      self:effect("select")
      return at
    elseif x and y < ROWS * TALL then
      local hit = page.from + math.floor(y / TALL) + 1
      if page.rows[hit] then
        page.at = hit
        self:effect("select")
        return hit
      end
    end
    if at ~= page.at then
      page.at, page.from = at, math.max(math.min(page.from, at - 1), at - ROWS)
      self:effect("select")
    end
  end
end

local function wishes(self)
  self.wish = self.wish or { level = 0, want = 0, have = 0 }
  local wish = self.wish
  local page = { lower = self.wishPage, wish = wish, at = 1 }
  self:turn(page)
  while true do
    local key, x, y = self:poll()
    local at, by, done = page.at, nil, nil
    if key == "up" then at = at > 3 and 3 or math.max(1, at - 1)
    elseif key == "down" then at = math.min(4, at + 1)
    elseif key == "left" or key == "right" then
      if at > 3 then at = key == "left" and 4 or 5 else by = key == "left" and -1 or 1 end
    elseif key == "z" then
      if at > 3 then done = at else at = at + 1 end
    elseif key == "x" or within(CANCEL, x, y) then done = 5
    elseif within(SEARCH, x, y) then done = 4
    elseif x then
      for i, row in ipairs(WISH) do
        if y >= row[5] - 6 and y < row[5] + 24 and x >= 88 then at, by = i, x < row[4] and -1 or 1 end
      end
    end
    if by then
      local row = WISH[at]
      wish[row[1]] = (wish[row[1]] + by) % (#row[3] + 1)
    end
    if by or done or at ~= page.at then self:effect("select") end
    page.at = at
    if done then return done == 4 and { level = wish.level, want = wish.want, have = wish.have } or nil end
  end
end

local function rendezvous(self)
  local known = self.talks:partners()
  if #known == 0 then return self:tell({ FIND, 29 }) end
  local rows, all = { { text = self:text({ FIND, 44 }) } }, {}
  for i, one in ipairs(known) do rows[i + 1], all[i] = { text = one.name, trades = one.trades }, one.pair end
  local page = { lower = self.rowsPage, rows = rows, at = 1, from = 0, leave = true }
  self:turn(page)
  while true do
    self:say({ FIND, 30 })
    local at = rowOf(self, page)
    if not at then return self:hush() end
    if self:ask({ FIND, at == 1 and 45 or 31 }) then return { pairs = at == 1 and all or { known[at - 1].pair } } end
  end
end

-- ------- a talk

local function seek(self, wish)
  wish.look, wish.line = Train.look(self.player), Train.line(self.player, 1)
  self:turn({ lower = self.huntPage, code = true })
  local job = coroutine.create(function() return self.talks:seek(wish) end)
  while true do
    local ran, got, why = coroutine.resume(job)
    if not ran then error(debug.traceback(job, got), 0) end
    if coroutine.status(job) == "dead" then return got, why end
    local key, x, y = self:poll()
    if key == "x" or key == "z" or within(CANCEL, x, y) then
      self:effect("select")
      self.talks.terminal:cancel()
      self:during({ DEAL, 6 }, function() return self.talks:stop() end)
      return
    end
  end
end

local function leave(self)
  self.link = nil
  self.talks.terminal:cancel()
  self:during({ DEAL, 6 }, function() return self.talks:stop() end)
  self:tell({ DEAL, 141 })
end

-- Says one step and hears that of the other, or answers nil when it is over.
local function swap(self, kind, value, count)
  self.link:post({ [kind == "offer" and "records" or kind] = value })
  local answer, over
  self:say({ DEAL, 6 })
  while true do
    answer, over = self.link:take()
    if answer ~= nil or over then break end
    local key = self:poll()
    if key == "x" and kind ~= "agree" then
      if self:ask({ DEAL, 140 }) then return leave(self) end
      self:say({ DEAL, 6 })
    end
  end
  self:hush()
  if answer ~= nil and Client.sound[kind](answer, self.cargo, self.got.level, count) then return answer end
  self.link = nil
  self.talks.terminal:cancel()
  if over ~= "gone" then self:during({ DEAL, 6 }, function() return self.talks:stop() end) end
  self:tell({ DEAL, over == "lost" and 157 or 138 })
end

local function offers(self)
  self.offered = {}
  while #self.offered < Client.OFFERS do
    local ref, mon = self:pick(true)
    if ref then
      table.insert(self.offered, { ref = ref, mon = mon })
      if #self.offered == Client.OFFERS or self:ask({ DEAL, 135 }) then break end
    elseif #self.offered > 0 then self.offered = {}
    elseif self:ask({ DEAL, 140 }) then return leave(self) end
  end
  local records = {}
  for i, one in ipairs(self.offered) do records[i] = self.cargo:pack(one.mon) end
  return swap(self, "offer", records)
end

local function one(self, theirs)
  local rows = {}
  for i, mon in ipairs(theirs) do rows[i] = { mon = self:sheet(mon) } end
  local page = { lower = self.rowsPage, rows = rows, at = 1, from = 0 }
  self:turn(page)
  while true do
    self:say({ DEAL, 145 })
    local at = rowOf(self, page)
    if not at then
      if self:ask({ DEAL, 140 }) then return leave(self) end
    else
      local what = self:choice({ { DEAL, 3 }, { DEAL, 4 }, { DEAL, 5 } })
      if what == 1 then
        self:turn({ lower = self.detail4, mon = rows[at].mon, trainer = self.got.rival.name })
        repeat
          local key, x = self:poll()
        until key == "z" or key == "x" or x
        self:effect("select")
        self:turn(page)
      elseif what == 2 then
        local pick = swap(self, "pick", at, #self.offered)
        return pick and at, pick
      end
    end
  end
end

local function deal(self)
  local theirs = offers(self)
  if not theirs then return end
  local at, pick = one(self, theirs)
  if not at then return end
  local mine, mon = self.offered[pick], theirs[at]
  self:turn({ lower = self.rowsPage, rows = { { mon = self:sheet(mon) }, { mon = self:own(mine.mon) } }, from = 0 })
  local agreed
  local _, why = self.cargo:space(mon.item)
  if why == "mail" and mine.ref.where == "box" then
    self:tell(28)
    agreed = false
  else agreed = self:ask({ DEAL, 146 }, { self:called(self:sheet(mon)), self:called(mine.mon) }) end
  local other = swap(self, "agree", agreed)
  if other == nil then return end
  if agreed and other then return mine.ref end
  self:tell({ DEAL, agreed and 147 or 149 })
  return deal(self)
end

local function talk(self, got)
  local known = self.talks:partner(got.pair)
  got.trades, got.greeting = known and known.trades or 0, Matchup.greeting(self.game, got.rival.line)
  self.got, self.link = got, self.talks:link(got.match)
  self:turn({ lower = self.waitPage })
  self:effect("arrive")
  if not self:dual() then self.view = 1 end
  self:tell({ FIND, 17 })
  self:tell({ FIND, 39 })
  self.view = 2
  local ref = deal(self)
  self.offered, self.link = nil, nil
  if ref then
    local out = self:during({ DEAL, 6 }, function() return self.gts:talk(ref, got.match) end)
    if out.what == "received" then self.talks:met(got)
    elseif out.refusal then
      self:tell({ DEAL, 138 })
      out.refusal = nil
    end
    self:report(out)
    if out.what == "received" then self:tell({ DEAL, 141 }) end
  end
  self.got = nil
  return ref ~= nil and not self.gts:holding()
end

-- What is still under way from before comes first. Answers whether it is over.
function Talks:settled()
  if not self.gts:holding() then return true end
  self:report(self:during({ DEAL, 6 }, function() return self.gts:settle() end))
  return not self.gts:holding()
end

-- A trade with a friend who has been met in the Wi-Fi Club. Without one, only
-- what was under way is settled.
function Talks.friend(game, got)
  local Direct = setmetatable({ quiet = true, nested = true }, { __index = Talks })
  Direct.__index = Direct
  function Direct:main()
    self.scene = { lower = self.waitPage }
    self:both(0)
    self:fade(0, 3)
    if self:settled() and got then self.outcome = talk(self, got) end
    self:both(16)
    self:close()
  end
  return App.open(game, Direct)
end

function Talks:waitPage() base(self) end

function Talks:main()
  self.scene = { lower = self.waitPage }
  self:both(0)
  self:fade(0, 3)
  local function out()
    self:both(16)
    return self:close()
  end
  local features = self:during({ DEAL, 6 }, function() return self.talks.terminal:features() end)
  if not (features and features.talks) then
    self:tell(155)
    return out()
  end
  if not self:settled() then return out() end
  if #self.player.party < 2 then
    self:tell({ FIND, 43 })
    return out()
  end
  local at = 1
  while true do
    local page = { lower = self.waysPage, at = at }
    self:turn(page)
    local hit
    repeat
      local key, x, y = self:poll()
      if key == "up" then page.at = math.max(1, page.at - 1) elseif key == "down" then page.at = math.min(3, page.at + 1)
      elseif key == "z" then hit = page.at
      elseif key == "x" or within(CANCEL, x, y) then hit = 3
      elseif x and x >= 58 and x <= 200 then hit = self.hit({ { 52, 78, 58, 200 }, { 100, 126, 58, 200 } }, x, y) end
      if key == "up" or key == "down" then self:effect("select") end
    until hit
    self:effect("select")
    page.at, at = hit, hit
    if hit == 3 then return out() end
    local wish = (hit == 1 and wishes or rendezvous)(self)
    if wish then
      local got, why = seek(self, wish)
      if got then talk(self, got)
      elseif why then self:tell(why == "rate_limited" and 151 or 152) end
      if self.gts:holding() then return out() end
    end
  end
end

return Talks
