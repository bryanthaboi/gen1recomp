-- The Apricorn Box on the lower screen (apricorn_box_screens.c and
-- apricorn_box_input.c): to look at, to fill the Apriblender from, or to give
-- Kurt some. The upper screen tells about what the hand points at. With one
-- screen Select or a tap on a free spot turns to that.
local Aprijuice = require("src.core.game4.Aprijuice")
local Art = require("src.core.game4.UiArt")
local Screen = require("src.core.game4.mail.Screen")
local Box = Screen.class()
local g = love and love.graphics
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local path, bank = "a/2/1/8", 21
-- SEQ_SE_DP_BOX01, _BOX02, _HYUN2 and SEQ_SE_GS_BON01.
local DROP, LIFT, RETURN, LID = 1514, 1515, 1666, 2278
-- Below 7 the hand is at an Apricorn.
local BLENDER, CLOSE = 7, 8
local places = {[0]={27,49},{75,65},{27,81},{75,97},{27,113},{75,129},{27,145}}
-- The header and messages, from number 27 of the bank.
local COLLECTED, FILL, SPACE, FULL, MENU, TASTED, GIVE, MANY, CONFIRM, APRICORN, ABOUT_BLENDER, ABOUT_JUICE =
  0, 1, 6, 7, 8, 9, 10, 11, 12, 13, 20, 21
local HOW, MADE, CHANGED, NOT_DONE, SHAKE, MAKING, IMPROVING = 22, 23, 24, 25, 26, 27, 28

local function say(self, id, slots) return self.text:message(bank, 27 + id, slots, true) end

-- What is shown changes later than the box does.
local function look(self)
  local p, state = self.player, Aprijuice.state(self.player)
  self.counts = {}
  for i = 0, 6 do self.counts[i] = Aprijuice.owned(p, i) end
  self.queued, self.servings, self.stage = #state.queue, state.servings, Aprijuice.stage(p)
  self.juice = Aprijuice.own(p)
end

local function header(self, id, slots) self.title = say(self, id, slots) end
local function status(self) header(self, self.queued == 0 and FILL or FILL + self.stage) end

-- ------- the hand
local function target(self)
  if self.area < 2 then return 2*self.row + self.area end
  return self.area == 2 and self.mode == "blender" and BLENDER or CLOSE
end

local function describe(self, at)
  self.about = nil
  if at < BLENDER then
    if self.counts[at] > 0 then self.about = say(self, APRICORN + at) end
  elseif at == BLENDER then
    local juice = self.juice
    self.about = self.servings > 0 and say(self, ABOUT_JUICE, {self.text:message(bank, Aprijuice.name(juice)),
      tostring(Aprijuice.richness(juice)), tostring(juice.mildness), tostring(Aprijuice.slots - self.queued)})
      or say(self, ABOUT_BLENDER)
  end
end

local function pose(self, sequence)
  local hand = self.hand
  if hand.sequence ~= sequence then hand.sequence, hand.tick = sequence, 0 end
end

local function point(self)
  local at, hand = target(self), self.hand
  if at == BLENDER then
    hand.x, hand.y = 200, 92
    status(self)
  elseif at == CLOSE then hand.x, hand.y = 240, 168
  else hand.x, hand.y = places[at][1] + 4, places[at][2] - 16 end
  describe(self, at)
end

-- Between the columns the hand goes back to the row it came from, if that is
-- one of the two next to it.
local function across(self, right)
  local row = self.row
  if right then
    self.left, self.area = row, 1
    if row == 1 or row == 2 then self.row = row ~= self.right and row - 1 ~= self.right and 1 or self.right
    else self.row = row == 3 and 2 or 0 end
  else
    local left = self.left
    self.right, self.area = row, 0
    if row == 0 then self.row = min(left, 1)
    elseif row == 1 then self.row = max(1, min(left, 2))
    else self.row = max(2, left) end
  end
end

local function move(self, key)
  local area = self.area
  if area < 2 then
    local by = key == "up" and -1 or key == "down" and 1
    if by then
      if self.row + by < 0 or self.row + by > 3 - area then return end
      if area == 0 then self.right = 0 else self.left = 0 end
      self.row = self.row + by
    elseif area == 0 and key == "right" or area == 1 and key == "left" then across(self, area == 0)
    elseif area == 1 and key == "right" then self.right, self.row, self.area = self.row, 0, 2
    else return end
  elseif area == 2 and key == "left" then self.row, self.area = self.right, 1
  elseif area == 2 and self.mode == "blender" and (key == "right" or key == "down") then self.area = 3
  elseif area == 3 and (key == "left" or key == "up") then self.area = 2
  else return end
  return true
end

local function touched(self)
  local touch = self.touch
  for i = 0, 6 do
    local x, y = touch.x - places[i][1] + 1, touch.y - places[i][2] + 1
    if x*x + y*y < 24*24 then return i end
  end
  if Screen.inside(touch, 192, 160, 64, 32) then return CLOSE end
  return self.mode == "blender" and Screen.inside(touch, 152, 72, 80, 88) and BLENDER or nil
end

-- What was chosen, by key or touch.
local function choose(self)
  while true do
    coroutine.yield()
    if self.touch then
      local at = touched(self)
      if at then
        self.game.stylus = true
        self.left, self.right, self.row = 0, 0, 0
        if at == BLENDER then self.area = 2
        elseif at == CLOSE then self.area = self.mode == "blender" and 3 or 2
        else self.area, self.row = at % 2, floor(at / 2) end
        return at
      end
      self.above = not self.game.dualScreen
    elseif self.key then
      self.game.stylus = false
      if self.key == "x" then return CLOSE elseif self.key == "z" then return target(self) end
      if move(self, self.key) then
        self:effect(Screen.select)
        point(self)
      end
    end
  end
end

-- ------- messages
-- Apricorns grow faint and the hand stands still while there is something else
-- to do. With one of them in hand that one stays as it is.
local function focus(self, faint, held)
  self.faint, self.carried, self.closing = faint, held, faint and 2 or 0
end

local function wait(self)
  repeat coroutine.yield() until self.touch or self.key == "z" or self.key == "x"
  self:byTouch()
  self:effect(Screen.select)
end

local function tell(self, text, typed)
  self:show(text, 22)
  if typed then
    text = text .. "\r"
    for page, stop in text:gmatch("([^\r]*)()\r") do
      self:type(page, 22)
      if stop < #text then
        self.more = 0
        wait(self)
        self.more = nil
      end
    end
  end
  wait(self)
  self.message = nil
end

-- ------- an Apricorn in the hand
-- In a straight line, 8 pixels a frame.
local function glide(self, things)
  local last = 0
  for _, it in ipairs(things) do
    it.fromX, it.fromY = it.thing.x, it.thing.y
    it.frames = floor(max(abs(it.x - it.fromX), abs(it.y - it.fromY)) / 8)
    last = max(last, it.frames)
  end
  for i = 0, last + 1 do
    for _, it in ipairs(things) do
      if i > it.frames then it.thing.x, it.thing.y = it.x, it.y
      else
        local t = it.frames > 0 and i / it.frames or 0
        it.thing.x, it.thing.y = it.fromX + (it.x - it.fromX) * t, it.fromY + (it.y - it.fromY) * t
      end
    end
    coroutine.yield()
  end
end

local function grip(self, item)
  pose(self, 4)
  coroutine.yield()
  for i = 1, item and 3 or 4 do
    self.hand.y = self.hand.y + (item and 2 or -2)
    if item then item.y = item.y - 1 end
    if i < (item and 3 or 4) then coroutine.yield() end
  end
  pose(self, item and 5 or 3)
end

local function putBack(self, at)
  local item, home = self.items[at], places[at]
  self.lid = {sequence=20, tick=0}
  glide(self, {{thing=item, x=home[1], y=home[2]}, {thing=self.hand, x=home[1] + 4, y=home[2] - 10}})
  grip(self)
  focus(self)
end

local function blend(self, at)
  if self.queued >= Aprijuice.slots then
    header(self, FULL)
    tell(self, say(self, SHAKE))
    return putBack(self, at)
  end
  self.area, self.row = 2, 0
  coroutine.yield()
  grip(self)
  self.items[at].hidden = true
  self.lid = {sequence=22, tick=0}
  Screen.frames(21)
  self:effect(LID)
  self.lid = {sequence=20, tick=0}
  Aprijuice.put(self.player, at)
  look(self)
  glide(self, {{thing=self.hand, x=196, y=86}})
  if self.queued >= Aprijuice.slots then header(self, FULL)
  else header(self, SPACE, {tostring(Aprijuice.slots - self.queued)}) end
  self.items[at] = {x=places[at][1], y=places[at][2]}
  focus(self)
end

-- With keys it goes to the Apriblender by itself, and waits there.
local function lift(self, at)
  local item = self.items[at]
  focus(self, true, at)
  coroutine.yield()
  grip(self, item)
  glide(self, {{thing=item, x=192, y=96}, {thing=self.hand, x=196, y=86}})
  self:effect(LID)
  self.lid = {sequence=21, tick=0}
  while true do
    if self.key == "z" then
      self:effect(DROP)
      return blend(self, at)
    elseif self.key == "x" or self.touch then
      self:effect(RETURN)
      return putBack(self, at)
    end
    coroutine.yield()
  end
end

local function over(item) return Screen.inside(item, 152, 72, 80, 88) end

local function drag(self, at)
  local item, inside = self.items[at], false
  focus(self, true, at)
  coroutine.yield()
  grip(self, item)
  while true do
    coroutine.yield()
    local hit, x, y = over(item), self:touching()
    if not x then
      self:effect(hit and DROP or RETURN)
      return (hit and blend or putBack)(self, at)
    end
    item.x, item.y, self.hand.x, self.hand.y = x, y, x, y - 6
    if hit ~= inside then
      inside = hit
      self:effect(LID)
      self.lid = {sequence=hit and 21 or 20, tick=0}
    end
  end
end

-- ------- the juice
-- True to have somebody drink it.
local function juice(self)
  self:effect(Screen.select)
  point(self)
  if self.servings == 0 or self.queued > 0 then
    focus(self, true)
    tell(self, say(self, self.queued == 0 and NOT_DONE or self.servings == 0 and MAKING or IMPROVING))
    status(self)
    return focus(self)
  end
  header(self, MENU)
  focus(self, true)
  local picked = self:menu({self.text:message(bank, 2), self.text:message(bank, 3), self.text:message(bank, 4)}, 22, 14, 8)
  if picked == 1 then return true end
  if picked == 2 then
    header(self, TASTED)
    local lines = {}
    for _, line in ipairs(Aprijuice.taste(self.juice)) do lines[#lines+1] = self.text:message(bank, line[1], nil, true) end
    tell(self, table.concat(lines, "\n"))
  end
  status(self)
  focus(self)
end

-- ------- Kurt
local function step(value, most, by)
  if by > 0 then return value == most and 1 or min(most, value + by) end
  return value == 1 and most or max(1, value + by)
end

local OKAY, CANCEL = 1, 2
local arrows = {{94,88,14,16,1},{94,128,14,16,-1},{74,88,14,16,10},{74,128,14,16,-10}}
local keys = {up=1, down=-1, right=10, left=-10}

-- True once he has them.
local function hand(self, at)
  local panel = {color=at, value=1, most=self.counts[at], arrows={}}
  focus(self, true, at)
  self.panel = panel
  header(self, MANY)
  local answer
  repeat
    coroutine.yield()
    local by
    if self.touch then
      if Screen.inside(self.touch, 136, 104, 48, 16) then answer = OKAY
      elseif Screen.inside(self.touch, 136, 128, 48, 16) then answer = CANCEL end
      for i, box in ipairs(arrows) do
        if Screen.inside(self.touch, unpack(box, 1, 4)) and (i < 3 or panel.most >= 10) then by, panel.arrows[i] = box[5], 0 end
      end
      if answer or by then self.game.stylus = true end
    elseif self.key then
      self.game.stylus = false
      answer = self.key == "x" and CANCEL or self.key == "z" and OKAY or nil
      by = keys[self.key]
    end
    if by then panel.value = step(panel.value, panel.most, by) end
    if by or answer then self:effect(Screen.select) end
  until answer
  panel.pressed, panel.tick = answer, 0
  Screen.frames(5)
  self.panel = nil
  if answer == OKAY then
    header(self, CONFIRM, {self.text:message(panel.value > 1 and 224 or 222, 485 + at), tostring(panel.value)})
    if self:ask(200, 40, true) then
      local p, key = self.player, tostring(at)
      p.apricorns[key] = p.apricorns[key] - panel.value
      p.kurt = {apricorn=at, quantity=panel.value}
      return true
    end
  end
  focus(self)
  header(self, GIVE)
end

-- ------- the whole
function Box:run()
  look(self)
  self.area, self.row, self.left, self.right = self.rows and 2 or 0, 0, 0, 0
  if self.rows then self.left, self.right = unpack(self.rows) end
  self.hand, self.lid, self.closing = {sequence=3, tick=0}, {sequence=20, tick=0}, 0
  self.items = {}
  for i = 0, 6 do self.items[i] = {x=places[i][1], y=places[i][2]} end
  -- The glass keeps the level and color it has now.
  self.glass, self.tint = self.servings, min(5, Aprijuice.rank(self.juice)[1].stat)
  point(self)
  if self.mode == "blender" then status(self) else header(self, self.mode == "kurt" and GIVE or COLLECTED) end
  self:fade(false, 6)
  local state = Aprijuice.state(self.player)
  if self.mode == "blender" and state.news ~= Aprijuice.quiet then
    local news = state.news
    state.news = Aprijuice.quiet
    focus(self, true)
    tell(self, say(self, news == Aprijuice.howTo and HOW or news == Aprijuice.made and MADE or CHANGED),
      news == Aprijuice.howTo)
    focus(self)
  end
  local result
  while true do
    local at = choose(self)
    if at == CLOSE then
      self:effect(Screen.select)
      self.closing = 1
      break
    elseif at == BLENDER then
      if juice(self) then result = {rows={self.left, self.right}}; break end
    elseif self.mode == "blender" then
      point(self)
      if self.counts[at] > 0 then
        self:effect(LIFT);
        (self.game.stylus and drag or lift)(self, at)
      end
    else
      self:effect(Screen.select)
      point(self)
      if self.mode == "kurt" and self.counts[at] > 0 and hand(self, at) then
        result = {apricorn=at, quantity=self.player.kurt.quantity}
        break
      end
    end
  end
  self:fade(true, 6)
  return result
end

function Box:action(key)
  if not self.game.dualScreen then
    if key == "select" or key == "tab" then self.above = not self.above; return end
    -- What is chosen happens below.
    if self.above and not ({up=1, down=1, left=1, right=1})[key] then self.above = nil; return end
  end
  Screen.action(self, key)
end
function Box:pointer(x, y)
  if self.above and not self.game.dualScreen then self.above = nil; return end
  Screen.pointer(self, x, y)
end

function Box:update(dt)
  local before = self.tick
  Screen.update(self, dt)
  for _ = before + 2, self.tick, 2 do
    -- The hand opens and closes, but not while it is told to wait.
    if self.hand and not self.faint then self.hand.tick = self.hand.tick + 2 end
    if self.lid then self.lid.tick = self.lid.tick + 2 end
    if self.more then self.more = self.more + 2 end
    local panel = self.panel
    if panel then
      if panel.tick then panel.tick = panel.tick + 2 end
      for i in pairs(panel.arrows) do panel.arrows[i] = panel.arrows[i] + 2 end
    end
  end
end

-- ------- drawing
local common = {path=path, tiles=8, cells=9, anims=10, colors=7, stride=1}
local glasses = {}
for i = 0, 5 do glasses[i] = {path=path, tiles=8, cells=9, anims=10, colors=7, palette=5 + i, stride=1} end

-- fore and shade are colors of palette 12, or of colors from first on.
local function write(self, font, text, x, y, fore, shade, colors, first)
  colors, first = colors or self:colors("a/0/1/6", 8), first or 0
  self:font(font):draw(text, x, y, {color=colors[first + (fore or 1)], shadow=colors[first + (shade or 2)]})
end
local function center(self, font, text, x, y, width, ...)
  write(self, font, text, x + floor((width - self:font(font):width(text)) / 2), y, ...)
end
-- This one prints on white.
local function plain(self, text, x, y)
  local row = y
  g.setColor(self:colors("a/0/1/6", 8)[15])
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    g.rectangle("fill", x, row, self:font(0):width(line), 16)
    row = row + 16
  end
  g.setColor(1, 1, 1)
  write(self, 0, text, x, y)
end

function Box:drawUpper()
  g.draw(self:picture("above", Art.screen, path, 1, 2, 0, {opaque=true}))
  g.setColor(self:colors("a/0/1/6", 8)[15])
  g.rectangle("fill", 16, 136, 224, 48)
  g.setColor(1, 1, 1)
  if self.about then plain(self, self.about, 16, 136) end
end

local function drawItem(self, i)
  local item = self.items[i]
  if not item or item.hidden or self.counts[i] == 0 then return end
  if self.faint and i ~= self.carried then
    -- G2_SetBlendAlpha with 6 and 26: six sixteenths come on top.
    g.setBlendMode("add")
    g.setColor(1, 1, 1, 6/16)
  end
  self:sprite(common, 9 + i, item.x, item.y, 0)
  g.setColor(1, 1, 1)
  g.setBlendMode("alpha")
end

local function drawPanel(self)
  local panel = self.panel
  g.draw(self:picture("panel", Art.screen, path, 4, 6, 3))
  for i, x in ipairs({103, 103, 81, 81}) do
    local down = i % 2 == 0
    local still = i > 2 and panel.most < 10
    self:sprite(common, (down and 26 or 24) + (still and 1 or 0), x, down and 136 or 96, panel.arrows[i] or 0)
  end
  for i = 1, 2 do
    local pressed = panel.pressed == i
    self:sprite(common, 26 + 2*i + (pressed and 1 or 0), 160, 88 + 24*i, pressed and panel.tick or 0)
    center(self, 4, self.text:message(bank, 4 + i), 136, 80 + 24*i, 48, 15, i == 1 and 3 or 5)
  end
  write(self, 0, self.text:message(bank, 7 + panel.color), 72, 56)
  write(self, 0, tostring(panel.value % 10), 98, 107)
  if panel.most >= 10 then write(self, 0, tostring(floor(panel.value / 10)), 80, 107) end
end

function Box:drawLower()
  if not self.items then return end
  g.draw(self:picture("below", Art.screen, path, 4, 5, 3, {opaque=true}))
  -- The blender and the button lie behind all writing and what is carried.
  if self.mode == "blender" then
    self:sprite(glasses[self.tint], 16 + self.glass, 192, 152, 0)
    self:sprite(common, self.lid.sequence, 192, 96, self.lid.tick)
  end
  self:sprite(common, self.closing, 224, 176)
  if self.title then plain(self, self.title, 24, 8) end
  center(self, 0, self.text:message(bank, 0), 16, 168, 80, 15, 2)
  center(self, 4, self.text:message(bank, 1), 200, 168, 48, 1, 2, self:colors(path, 3), 9*16)
  for i = 0, 6 do
    if self.counts[i] > 0 then
      center(self, 0, ("%2d"):format(self.counts[i]), i % 2 * 48 + 40, 48 + 16*i, 16)
    end
  end
  for i = 6, 0, -1 do if i ~= self.carried then drawItem(self, i) end end
  if self.carried then drawItem(self, self.carried) end
  self:sprite(common, self.hand.sequence, floor(self.hand.x), floor(self.hand.y), self.hand.tick)
  if self.panel then drawPanel(self) end
  if self.message then
    g.push()
    g.translate(24, -64)
    self:drawMessage(6)
    if self.more then self.hud:arrow(self.more / 60, self.hud.frameId) end
    g.pop()
  end
  self:drawMenu()
  self:drawPrompt()
end

return Box
