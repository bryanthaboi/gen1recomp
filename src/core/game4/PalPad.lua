-- src/application/palpad/palpad.c. The codes and the friends are those of the
-- server.
local Art = require("src.core.game4.UiArt")
local BattleTrainer = require("src.core.game4.battle.Trainer")
local CodeEntry = require("src.core.game4.CodeEntry")
local Friends = require("src.online.global.Friends")
local Link = require("src.core.game4.global.Link")
local Naming = require("src.core.game4.field.Naming")
local Screen = require("src.core.game4.mail.Screen")
local Widgets = require("src.core.game4.battle.Widgets")
local Pad = Screen.class()
local g = love and love.graphics
local yield, inside = coroutine.yield, Screen.inside
local bank, path = 779, "a/0/8/5"
local sprites = {path=path, tiles=1, cells=2, anims=3, colors=0, stride=4} -- 128K mapping
local decide, move, turn = 1501, 1509, 1505
local entries = {1, 2, 3, 4}
local club, busy, trouble, months = 778, 102, {800, 14}, 239
local wipe = 1576

local function spaced(code) return {code:sub(1, 4), code:sub(5, 8), code:sub(9)} end
local function coded(name, code) return {name, unpack(spaced(code))} end
local function called(one) return one.name or table.concat(spaced(one.code), " ") end

-- A picture of the backgrounds, made again after each change.
local function layer(self, name, paint)
  local map = Widgets.map(self.cart, path, 10)
  paint(map)
  self.layers[name] = map:render(7, 5)
end

local function title(self, id)
  self.title = {text=self.text:message(bank, id, {self.player.name}), from=self.tick}
end

-- Tabs and the RETURN button are on the background itself.
local function backdrop(self, page, lit)
  layer(self, "back", function(map)
    map:copy(10, 0, 0, 32, 24, 0, 0)
    if page then
      map:copy(17, 3, 0, 14, 4, 17, 20, lit and 9)
      map:copy(17, 0, 4, 16, 4, 16, 0)
      map:copy(17, page*4, 8, 4, 4, page*4+16, 0)
    end
  end)
end

local function menuPanel(self, chosen)
  layer(self, "panel", function(map)
    map:copy(11, 0, 0, 32, 24, 0, 0)
    for i = 0, 3 do map:copy(11, 2, 4+5*i, 28, 4, 2, 4+5*i, i == chosen and 9 or 2) end
  end)
end

function Pad:menu()
  title(self, 0)
  self.panel = "menu"
  menuPanel(self)
  while true do
    yield()
    local picked
    for i = 0, 3 do if inside(self.touch, 18, 34+40*i, 220, 28) then self.at, picked = i, true end end
    if self.key == "z" then picked = true
    elseif self.key == "x" then self.at, picked = 3, true
    elseif self.again == "up" or self.again == "down" then
      self.at = (self.at+(self.again == "up" and 3 or 1))%4
      self:effect(move)
    end
    if picked then
      self:effect(decide)
      if self.key ~= "x" then menuPanel(self, self.at) end
      self.frames(3)
      return self.at
    end
  end
end

local function slot(at) return at < 4 and 2 or 16, 4+at%4*4 end

local function rosterPanel(self)
  layer(self, "panel", function(map)
    map:copy(16, 0, 0, 32, 24, 0, 0)
    for i = 0, 7 do
      local x, y = slot(i)
      if not self.people[self.page*8+i+1] then map:copy(17, 0, 0, 3, 4, x, y) end
      if self.pressed == i then map:copy(16, x, y, 15, 4, x, y, 2) end
    end
  end)
end

-- Four pages of eight places. 8 is RETURN.
function Pad:roster()
  local page, at, before = self.page, self.place, 0
  title(self, 5)
  self.panel, self.arrows, self.spot = "roster", {self.tick, self.tick}, 0
  self.spot = at
  backdrop(self, page)
  rosterPanel(self)
  local paging = (self.player.settings or {})[5] ~= 1
  local function goTo(to, right)
    self.arrows.pressed, self.arrows[right and 2 or 1] = right and 2 or 1, self.tick
    self:effect(turn)
    self.spot = nil
    local from = page
    page = to%4
    for i = 0, 7 do
      self.scroll = (right and -1 or 1)*32*i
      if i == 3 then backdrop(self, page) elseif i == 1 then backdrop(self, from) end
      if i == 4 then
        self.page = page
        rosterPanel(self)
      end
      yield()
    end
    self.scroll, self.spot, self.arrows.pressed = nil, at, nil
  end
  while true do
    yield()
    local key, again, old = self.key, self.again, at
    local leave, chosen
    if self.touch then
      for i = 0, 7 do
        local x, y = i < 4 and 16 or 128, 32+i%4*32
        if inside(self.touch, x, y, 112, 32) then at, chosen = i, true end
      end
      if inside(self.touch, 136, 160, 112, 32) then at, leave = 8, true end
      if at ~= old then self:effect(move) end
      if inside(self.touch, 0, 88, 16, 16) then goTo(page-1, false)
      elseif inside(self.touch, 240, 88, 16, 16) then goTo(page+1, true) end
      for i = 0, 3 do
        if inside(self.touch, 128+32*i, 0, 32, 32) and i ~= page then goTo(i, i > page) end
      end
    elseif key == "z" then leave, chosen = at == 8, at < 8
    elseif key == "x" then at, leave = 8, true
    elseif at == 8 then if again == "up" then at = before end
    elseif again == "up" then if at%4 > 0 then at = at-1 end
    elseif again == "down" then at = at%4 == 3 and 8 or at+1
    elseif again == "left" or again == "right" then
      at = (at+4)%8
      if again == "left" and old < 4 then goTo(page-1, false)
      elseif again == "right" and old > 3 then goTo(page+1, true) end
    elseif paging and again == "l" then goTo(page-1, false)
    elseif paging and again == "r" then goTo(page+1, true) end
    if at ~= old then
      before = old
      if not self.touch and not leave then self:effect(move) end
    end
    self.spot = at
    local one = chosen and self.people[page*8+at+1]
    if one then
      self:effect(decide)
      self.place, self.pressed = at, at
      rosterPanel(self)
      self.frames(4)
      self.arrows, self.spot, self.pressed = nil, nil, nil
      backdrop(self)
      self:friend(one)
      return self:roster()
    end
    if leave then
      self:effect(decide)
      backdrop(self, page, true)
      yield()
      break
    end
  end
  self.page, self.place, self.arrows, self.spot = 0, 0, nil, nil
  backdrop(self)
end

-- What the server answers, or nothing after saying what is wrong.
function Pad:online(run)
  self:show(self.text:message(club, busy, nil, true))
  local out, why = run()
  self.message = nil
  if out then return out end
  if why ~= "no_code" and why ~= "own_code" then self:tell(trouble[1], trouble[2]) end
  return nil, why
end

function Pad:tell(from, id, values)
  self:type(self.text:message(from, id, values, true))
  self:wait()
  self.message = nil
end

function Pad:confirm(id, values)
  self:type(self.text:message(bank, id, values, true))
  local yes = self:ask(200, 88)
  self.message = nil
  return yes
end

-- src/application/palpad/palpad_roster.c:584
function Pad:friend(one)
  local own = one.pair and 8 or 61
  self:type(self.text:message(bank, 12, {called(one)}, true))
  local rows = {}
  for i, id in ipairs({own, 10, 11}) do rows[i] = self.text:message(bank, id) end
  local picked = Screen.menu(self, rows, 13, 8, 17)
  self.message = nil
  if picked == 1 and one.pair then self:details(one)
  elseif picked == 1 then self:tell(bank, 60, coded(called(one), one.code))
  elseif picked == 2 and self:confirm(57, {called(one)}) then
    local list = self:online(function() return self.friends:drop(one.code) end)
    if list then
      self:effect(wipe)
      self.people = self.friends:kept().list
    end
  end
end

-- src/application/palpad/palpad_details.c:640
function Pad:details(one)
  self.panel, self.title, self.about = nil, nil, one
  layer(self, "panel", function(map)
    map:copy(13, 0, 0, 32, 20, 0, 0)
    map:copy(17, 3, 0, 14, 4, 17, 20)
  end)
  self.panel = "details"
  self.frames(2)
  local met = {}
  for i, each in ipairs(self.people) do if each.pair then met[#met+1] = i end end
  self.numbers = met
  repeat
    yield()
    local way = self.again == "up" and -1 or self.again == "down" and 1
    if way then
      for i, at in ipairs(met) do
        local to = self.people[at] == self.about and self.people[met[i+way]]
        if to then
          self:effect(move)
          self.about, self.page, self.place = to, math.floor((met[i+way]-1)/8), (met[i+way]-1)%8
          break
        end
      end
    end
  until self.key == "z" or self.key == "x" or self.touch
  self:effect(decide)
  self.panel, self.about = nil, nil
end

-- src/application/palpad/palpad_friend_code.c:38
function Pad:register()
  local game = self.game
  if #self.people >= Friends.MOST then return self:tell(bank, 58) end
  self:fade(true, 6)
  local name = Naming.new(game, "rival", nil, function()
    game.namingScreen, game.pc = nil, self
  end)
  name.kind, name.prompt = "friend", game.dialogue:message(249, 8)
  game.namingScreen, game.pc = name, nil
  yield()
  name = table.concat(name.name):match("^%s*(.-)%s*$")
  local code
  if name ~= "" then
    CodeEntry.open(game, function(digits) code = digits end)
    yield()
  end
  self:fade(false, 6)
  if not code then return end
  local values = coded(name, code)
  if self.friends:find(code) then return self:tell(bank, 59) end
  if code == self.friends:kept().code then return self:tell(bank, 56, values) end
  if not self:confirm(55, values) then return end
  local list, why = self:online(function() return self.friends:add(code) end)
  if list then
    local one = self.friends:find(code)
    if one and not one.name then
      one.name = name
      self.friends.terminal.write()
    end
    self.people = self.friends:kept().list
  elseif why == "no_code" or why == "own_code" then self:tell(bank, 56, values) end
end

function Pad:ownCode()
  title(self, 50)
  self.panel = "code"
  local function paint(lit)
    layer(self, "panel", function(map)
      map:copy(14, 0, 0, 32, 24, 0, 0)
      if lit then map:copy(14, 17, 20, 14, 4, 17, 20, 9) end
    end)
  end
  paint()
  repeat yield() until self.key == "z" or self.key == "x" or inside(self.touch, 136, 160, 112, 32)
  self:effect(decide)
  paint(true)
  self.frames(4)
end

function Pad:run()
  self.layers, self.at, self.page, self.place = {}, 0, 0, 0
  self.friends = Friends.new(Link.terminal(self.game), 4, self.game)
  self.people = self.friends:kept().list
  backdrop(self)
  menuPanel(self)
  self.panel = "menu"
  title(self, 0)
  self:fade(false, 6)
  while true do
    local at = self:menu()
    if at == 3 then break end
    if at == 1 then
      self:register()
      menuPanel(self)
    else
      self.panel, self.title = nil, nil
      self.frames(4)
      if at == 0 then self:roster()
      else
        if not self.friends:kept().code or #self.people > 0 then
          self:online(function() return self.friends:list() end)
          self.people = self.friends:kept().list
        end
        self:ownCode()
      end
      self.panel, self.title = nil, nil
      self.frames(4)
    end
  end
  self:fade(true, 6)
end

function Pad:drawUpper()
  g.draw(self:picture("upper", Art.screen, path, 6, 8, 4, {opaque=true}))
  local one = self.about
  if not one then return end
  g.draw(self:picture("card", Art.screen, path, 6, 9, 4))
  local colors, font = self:colors("a/0/1/6", 8), self:font(0)
  local light, dark = {color=colors[15], shadow=colors[2]}, {color=colors[1], shadow=colors[2]}
  local ink = one.look == 1 and {color=colors[3], shadow=colors[4]} or {color=colors[5], shadow=colors[6]}
  font:draw(self.text:message(bank, 13, {called(one)}), 8, 4, light)
  font:draw(called(one), 176, 48, ink)
  font:draw(self.text:message(bank, 15), 8, 136, light)
  for i, at in ipairs(self.numbers or {}) do
    if self.people[at] == one then
      font:draw(self.text:message(bank, 18, {("%02d"):format(i), ("%02d"):format(#self.numbers)}), 200, 8, light)
    end
  end
  font:draw(self.text:message(bank, 27), 8, 168, light)
  if one.last then font:draw(self:date(one.last), 152, 168, dark) end
  self.faces = self.faces or {}
  local class = one.look == 1 and 1 or 0
  self.faces[class] = self.faces[class] or {class=class}
  g.setColor(1, 1, 1)
  BattleTrainer.draw(self.cart, self.faces[class], 32, 32, 1)
end

function Pad:date(last)
  return self.text:message(bank, 28, {tostring(last[1]), self.text:message(months, last[2]-1), tostring(last[3])})
end

function Pad:drawLower()
  local colors = self:colors("a/0/1/6", 8)
  local dark, light = {color=colors[1], shadow=colors[2]}, {color=colors[15], shadow=colors[2]}
  local caption = {color=colors[1], shadow=colors[15], align="center"}
  g.draw(self.layers.back)
  if self.panel then g.draw(self.layers.panel, self.scroll or 0, 0) end
  if self.scroll then g.draw(self.layers.panel, self.scroll+(self.scroll > 0 and -256 or 256), 0) end
  if self.title then
    self:font(1):draw(self.title.text:sub(1, math.floor((self.tick-self.title.from)/2)+1), 8, 4, light)
  end
  if self.panel == "menu" then
    self:sprite(sprites, 0, 128, 48+40*self.at)
    for i, id in ipairs(entries) do
      self:font(4):draw(self.text:message(bank, id, {self.player.name}), 128, 40*i, caption)
    end
  elseif self.panel then
    self:font(4):draw(self.text:message(bank, self.panel == "code" and 51 or 7), 168, 168,
      {color=colors[1], shadow=colors[15]})
  end
  if self.panel == "roster" and not self.scroll then
    for i = 0, 7 do
      local one = self.people[self.page*8+i+1]
      if one then
        local x, y = slot(i)
        local ink = not one.look and {color=colors[1], shadow=colors[2]}
          or one.look == 1 and {color=colors[3], shadow=colors[4]} or {color=colors[5], shadow=colors[6]}
        self:font(one.name and 4 or 0):draw(called(one), 8*x+(one.name and 32 or 8), 8*y+8, ink)
      end
    end
  elseif self.panel == "details" then
    local one = self.about
    self:font(0):draw(self.text:message(bank, 19), 16, 40, dark)
    self:font(0):draw(self.text:message(bank, 23), 16, 96, dark)
    local right = {color=dark.color, shadow=dark.shadow, align="right"}
    for i, id in ipairs({20, 21}) do
      self:font(0):draw(self.text:message(bank, id), 152, 16+24*i, dark)
      self:font(0):draw(tostring(i == 1 and one.wins or one.losses), 216, 16+24*i, right)
    end
    self:font(0):draw(tostring(one.trades), 216, 96, right)
  end
  if self.panel == "roster" then
    if self.spot then
      local x, y = slot(self.spot)
      if self.spot == 8 then x, y = 17, 20 end
      self:sprite(sprites, 1, (x+7)*8, (y+2)*8)
    end
    for i = 1, self.arrows and 2 or 0 do
      self:sprite(sprites, 3+2*i+(self.arrows.pressed == i and 1 or 0), i == 1 and 8 or 248, 98, self.tick-self.arrows[i])
    end
  elseif self.panel == "code" then
    local code = self.friends:kept().code
    if code then
      self:font(4):draw(self.text:message(bank, 52, coded("", code)), 128, 48,
        {color=colors[15], shadow=colors[2], align="center"})
    end
    local lines = self:font(0):wrap(self.text:message(bank, code and 53 or 54, nil, true), 192)
    local width = 0
    for _, line in ipairs(lines) do width = math.max(width, self:font(0):width(line)) end
    for i, line in ipairs(lines) do
      self:font(0):draw(line, 32+math.floor((192-width)/2), 72+16*i, dark)
    end
  end
  self:drawMessage(4)
  self:drawMenu()
  self:drawPrompt()
end

function Pad.open(game, done) return Screen.open(Pad, game, {}, done) end
return Pad
