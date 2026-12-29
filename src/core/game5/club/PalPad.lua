-- The Pal Pad, overlay 128: archive a/0/6/3 with the texts of bank 211.
local App = require("src.core.game5.gts.App")
local Friends = require("src.online.global.Friends")
local Screen = require("src.core.game5.club.Screen")
local PalPad = setmetatable({}, { __index = Screen })
PalPad.__index = PalPad

PalPad.nested, PalPad.bank = true, 211
PalPad.picture = "a/0/6/3"
PalPad.pictures = { main = { 4, 15, 16, 0, stride = 4, own = true } }
local TILES, COLORS = 3, 0
local FRAME, CODE, SLOTS, CARD, MENU, UPPER = 5, 6, 8, 11, 13, 14
local PAGE = 8
local BACK = { 184, 168, 72, 24 }
local ENTER, MEMO, FULL, DONE = { 25, 0 }, 53, { 211, 58 }, { 46, 42 }

function PalPad.open(game)
  local ok, why = pcall(game.cart.archive, game.cart, PalPad.picture)
  if not ok then return game:say((tostring(why):gsub("^.-:%d+: ", ""))) end
  return App.open(game, PalPad)
end

local function sheet(self, map, opts) return self.art:layer(TILES, map, COLORS, opts) end
local function frame(self, map, title)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(sheet(self, map))
  self:light(title, 10, 5)
end
local function back(self, lit) self:button(self:text({ 25, 3 }), BACK[1], BACK[2], BACK[3], lit, true) end
local function isBack(x, y) return Screen.within(x, y, unpack(BACK)) end
local function mark(x, y, w, h)
  local g = love.graphics
  g.setColor(1, .55, .1)
  g.setLineWidth(2)
  g.rectangle("line", x, y, w, h, 3)
  g.setLineWidth(1)
  g.setColor(1, 1, 1)
end

function PalPad:upperScreen()
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(sheet(self, UPPER))
  local y = 32
  for line in (self:text(MEMO) .. "\n"):gmatch("(.-)\n") do
    self:light(line, 128, y, "center")
    y = y + 16
  end
  self:light((self:text({ 46, 34 }, { #self.friends:kept().list }):gsub("\n", "  ")), 128, 128, "center")
  self:shut(self.high)
end

-- ------- the four pages

local ROWS = { 1, 2, 61 }
function PalPad:menuPage(page)
  frame(self, MENU, self:text(0))
  for i, id in ipairs(ROWS) do self:put(self:text(id), 128, 7 + 40 * i, false, "center") end
  if page.at <= #ROWS then mark(19, 2 + 40 * page.at, 216, 26) end
  back(self, page.at > #ROWS)
end

function PalPad:codePage()
  frame(self, CODE, self:text(3, { self.player.name }))
  local code = self.friends:kept().code
  self:light(code and Screen.spaced(code) or "---- ---- ----", 128, 46, "center")
  local y = 84
  for line in (self:text(code and MEMO or 54) .. "\n"):gmatch("(.-)\n") do
    self:put(line, 128, y, false, "center")
    y = y + 15
  end
  back(self, true)
end

local function slot(i) return i <= PAGE / 2 and 19 or 131, 34 + 32 * ((i - 1) % (PAGE / 2)) end

function PalPad:rosterPage(page)
  frame(self, FRAME, self:text(5))
  love.graphics.draw(sheet(self, SLOTS))
  local list = self.friends:kept().list
  self.art:sprite("main", 1 + page.page, 184, 14, { tick = 0 })
  for i = 1, PAGE do
    local one = list[(page.page - 1) * PAGE + i]
    local x, y = slot(i)
    if one then self:put(self:called(one), x + 52, y + 6, false, "center") end
    if page.at == i then mark(x, y, 105, 27) end
  end
  back(self, page.at > PAGE)
end

function PalPad:cardPage(page)
  local one = page.one
  frame(self, CARD, self:called(one))
  if one.look then self:person(one.look, 55, 88) end
  self:light(self:text(19), 110, 40)
  self:light(self:text(20), 124, 62)
  self:light(tostring(one.wins), 236, 62, "right")
  self:light(self:text(21), 124, 78)
  self:light(tostring(one.losses), 236, 78, "right")
  self:light(self:text(23), 110, 102)
  self:light(tostring(one.trades), 236, 102, "right")
  self:light(self:text(27), 14, 134)
  if one.last then self:light(Screen.dated(one.last), 236, 134, "right") end
  back(self, true)
end

local KEYS, LEFT, TOP = 5, 28, 82
local function pad(i) return LEFT + 40 * ((i - 1) % KEYS), TOP + 28 * math.floor((i - 1) / KEYS) end
function PalPad:enterPage(page)
  frame(self, FRAME, self:text(2))
  love.graphics.draw(sheet(self, CODE, { x = 0, y = 4, w = 32, h = 5 }), 0, 32)
  self:light(Screen.spaced(page.digits .. ("-"):rep(12 - #page.digits)), 128, 46, "center")
  for i = 1, 10 do
    local x, y = pad(i)
    self:button(tostring(i % 10), x, y, 32, page.at == i)
  end
  self:button(self:text({ 25, 3 }), LEFT, TOP + 56, 88, page.at == 11, true)
  self:button(self:text({ 25, 4 }), LEFT + 104, TOP + 56, 88, page.at == 12)
end

-- ------- the steps

local function refresh(self, work)
  local list, why = self:busyWith(work or function() return self.friends:list() end)
  if not list then return nil, why end
  return list
end

local function leave(self)
  while true do
    local key, x, y = self:poll()
    if key == "x" or key == "z" or isBack(x, y) then return self:effect("select") end
  end
end

-- Answers twelve digits, or nil to go back.
local function digits(self)
  local page = { lower = self.enterPage, digits = "", at = 1 }
  self:turn(page)
  while true do
    local key, x, y = self:poll()
    local at, hit = page.at, nil
    if key == "left" then at = at == 1 and 1 or at - 1
    elseif key == "right" then at = math.min(12, at + 1)
    elseif key == "up" then at = at > 10 and (at == 11 and 6 or 9) or at > KEYS and at - KEYS or at
    elseif key == "down" then at = at <= KEYS and at + KEYS or at <= 8 and 11 or 12
    elseif key == "z" then hit = at
    elseif key == "x" then hit = 11
    elseif x then
      for i = 1, 10 do
        local left, top = pad(i)
        if Screen.within(x, y, left, top, 32, 24) then hit = i end
      end
      if Screen.within(x, y, LEFT, TOP + 56, 88, 24) then hit = 11
      elseif Screen.within(x, y, LEFT + 104, TOP + 56, 88, 24) then hit = 12 end
    end
    if at ~= page.at or hit then self:effect("select") end
    page.at = hit and hit <= 10 and hit or at
    if hit == 12 and #page.digits == 12 then return page.digits end
    if hit == 11 then
      if page.digits == "" then return end
      page.digits = page.digits:sub(1, -2)
    elseif hit and hit <= 10 and #page.digits < 12 then
      page.digits = page.digits .. hit % 10
      if #page.digits == 12 then page.at = 12 end
    end
  end
end

local function register(self)
  if #self.friends:kept().list >= Friends.MOST then return self:tell(FULL) end
  self:tell(ENTER)
  local code = digits(self)
  if not code then return end
  local groups = { [2] = code:sub(1, 4), [3] = code:sub(5, 8), [4] = code:sub(9) }
  if self.friends:find(code) then return self:tell(59) end
  local list, why = refresh(self, function() return self.friends:add(code) end)
  if list then return self:tell(DONE) end
  if why == "no_code" or why == "own_code" then self:tell(56, groups)
  elseif why == "full" then self:tell(FULL)
  else self:trouble(why) end
end

local function about(self, one)
  self:say(12, { self:called(one) })
  local what = self:choice({ 8, 10, 11 })
  if what == 1 then
    self:turn({ lower = self.cardPage, one = one })
    leave(self)
  elseif what == 2 and self:ask({ 211, 57 }, { self:called(one) }) then
    local list, why = refresh(self, function() return self.friends:drop(one.code) end)
    if not list then self:trouble(why) end
  end
end

local function roster(self)
  if self.friends:kept().code then refresh(self) end
  local page = { lower = self.rosterPage, page = 1, at = 1 }
  self:turn(page)
  while true do
    local key, x, y = self:poll()
    local at, hit, turn = page.at, nil, 0
    local half = PAGE / 2
    if key == "x" or isBack(x, y) then hit = PAGE + 1
    elseif key == "z" then hit = at
    elseif key == "up" then at = at > PAGE and half or (at - 1) % half > 0 and at - 1 or at
    elseif key == "down" then at = at > PAGE and at or (at - 1) % half < half - 1 and at + 1 or PAGE + 1
    elseif key == "left" then if at > half and at <= PAGE then at = at - half else turn = -1 end
    elseif key == "right" then if at <= half then at = at + half else turn = 1 end
    elseif key == "l" or key == "r" then turn = key == "l" and -1 or 1
    elseif x then
      for i = 1, PAGE do
        local left, top = slot(i)
        if Screen.within(x, y, left, top, 105, 27) then hit = i end
      end
      for i = 1, 4 do if Screen.within(x, y, 124 + 24 * i, 2, 24, 24) then turn = i - page.page end end
    end
    if turn ~= 0 then page.page = (page.page + turn - 1) % 4 + 1 end
    if hit or turn ~= 0 or at ~= page.at then self:effect("select") end
    page.at = hit or at
    if hit == PAGE + 1 then return end
    local one = hit and self.friends:kept().list[(page.page - 1) * PAGE + hit]
    if one then
      about(self, one)
      self:turn(page)
    end
  end
end

local function own(self)
  if not self.friends:kept().code then refresh(self) end
  self:turn({ lower = self.codePage })
  leave(self)
end

function PalPad:main()
  local page = { lower = self.menuPage, at = 1 }
  self.scene = page
  self:both(0)
  self:fade(0, 3)
  while true do
    local key, x, y = self:poll()
    local at, hit = page.at, nil
    if key == "up" then at = math.max(1, at - 1) elseif key == "down" then at = math.min(#ROWS + 1, at + 1)
    elseif key == "z" then hit = at
    elseif key == "x" or isBack(x, y) then hit = #ROWS + 1
    elseif x then for i = 1, #ROWS do if Screen.within(x, y, 19, 2 + 40 * i, 216, 26) then hit = i end end end
    if hit or at ~= page.at then self:effect("select") end
    page.at = hit or at
    if hit and hit > #ROWS then break end
    if hit then
      ({ roster, register, own })[hit](self)
      self:turn(page)
    end
  end
  self:both(16)
  return self:close()
end

return PalPad
