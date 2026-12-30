local Strings = require("src.core.Strings")

local Ui = {}
Ui.__index = Ui

Ui.W, Ui.H, Ui.ROW = 256, 192, 16

function Ui.new(game, skin)
  return setmetatable({ game = game, skin = skin, states = {}, time = 0 }, Ui)
end

function Ui:push(state)
  state.ui = self
  self.states[#self.states + 1] = state
  self.game.unionUi = self
  return state
end

function Ui:remove(state)
  for i = #self.states, 1, -1 do
    if self.states[i] == state then table.remove(self.states, i) end
  end
  if #self.states == 0 and self.game.unionUi == self then self.game.unionUi = nil end
end

function Ui:clear()
  self.states = {}
  if self.game.unionUi == self then self.game.unionUi = nil end
end

function Ui:top() return self.states[#self.states] end

function Ui:update(dt)
  self.time = self.time + dt
  local s = self:top()
  if s and s.update then s:update(dt) end
end

function Ui:key(key)
  local s = self:top()
  if s and s.key then s:key(key) end
end

function Ui:pointer(x, y, screen)
  local s = self:top()
  if s and s.pointer then s:pointer(x, y, screen) end
end

function Ui:covers()
  for _, s in ipairs(self.states) do if s.opaque then return true end end
  return false
end

function Ui:draw(screen)
  local first = 1
  for i, s in ipairs(self.states) do if s.opaque then first = i end end
  for i = first, #self.states do
    local s = self.states[i]
    if s.opaque or screen ~= 2 then s:draw(screen) end
  end
  love.graphics.setColor(1, 1, 1, 1)
end

function Ui.hit(x, y, bx, by, w, h) return x >= bx and x < bx + w and y >= by and y < by + h end

local Message = {}
Message.__index = Message

local function count(text) return select(2, text:gsub("[^\128-\191]", "")) end

local function cut(text, n)
  local at = 0
  for pos in text:gmatch("()[^\128-\191][\128-\191]*") do
    if at == n then return text:sub(1, pos - 1) end
    at = at + 1
  end
  return text
end

function Ui:message(text, opts)
  local pages = {}
  for page in ((text or "") .. "\f"):gmatch("(.-)\f") do
    local lines = self.skin:wrap((page:gsub("[\n\v]", " ")))
    for i = 1, math.max(1, #lines), 2 do
      pages[#pages + 1] = lines[i + 1] and lines[i] .. "\n" .. lines[i + 1] or lines[i] or ""
    end
  end
  local m = setmetatable({ pages = pages, at = 1, shown = 0 }, Message)
  for k, v in pairs(opts or {}) do m[k] = v end
  return self:push(m)
end

function Message:printing() return self.shown < count(self.pages[self.at]) end
function Message:last() return self.at == #self.pages end
function Message:asking() return self.choice and self:last() and not self:printing() end

function Message:update(dt)
  if self:printing() then self.shown = self.shown + dt * self.ui.skin:rate() end
  if self.tick then
    local pressed = self.pressed
    self.pressed = nil
    self.tick(self, pressed)
    if self.closed then return end
  end
  if self:last() and not self:printing() and self.onShown then
    local after = self.onShown
    self.onShown = nil
    after()
  end
end

function Message:key(key)
  if self.tick then self.pressed = key end
  if self:asking() then
    if key == "up" or key == "down" then
      self.no = not self.no
      self.ui.skin:sfx("select")
    elseif key == "a" or key == "b" then
      self.ui.skin:sfx(key == "a" and "prompt" or "cancel")
      self:close()
      self.choice(key == "a" and not self.no)
    end
    return
  end
  if key ~= "a" and key ~= "b" then return end
  if self:printing() then
    self.shown = math.huge
  elseif not self:last() then
    self.at, self.shown = self.at + 1, 0
    self.ui.skin:sfx("select")
  elseif not self.stay then
    self.ui.skin:sfx("select")
    self:close()
    if self.after then self.after() end
  end
end

function Message:pointer(x, y, screen)
  if not self:asking() then return self:key("a") end
  if screen == 2 then return end
  local at = self.ui.skin:yesNoAt(x, y)
  if at then
    self.no = at == 2
    self:key("a")
  end
end

function Message:close()
  self.closed = true
  self.ui:remove(self)
end

function Message:shownFully() return self:last() and not self:printing() end

function Message:draw()
  local skin = self.ui.skin
  skin:message(self:printing() and cut(self.pages[self.at], math.floor(self.shown)) or self.pages[self.at])
  if self:asking() then skin:yesNo(self.no and 2 or 1)
  elseif not self:printing() and not self.stay then skin:arrow(self.ui.time) end
end

function Ui:say(text, after) return self:message(text, { after = after }) end
function Ui:ask(text, choice) return self:message(text, { choice = choice }) end
function Ui:hold(text, tick) return self:message(text, { stay = true, tick = tick }) end

local Menu = {}
Menu.__index = Menu

function Ui:menu(text, labels, onChoose)
  local box
  box = self:message(text, { stay = true, onShown = function()
    local width = 48
    for _, label in ipairs(labels) do width = math.max(width, self.skin:width(Strings(label)) + 16) end
    width = math.ceil(width / 8) * 8
    self:push(setmetatable({ box = box, labels = labels, onChoose = onChoose, cursor = 1, w = width,
      h = #labels * Ui.ROW, x = Ui.W - 8 - width, y = Ui.H - 56 - #labels * Ui.ROW }, Menu))
  end })
  return box
end

function Menu:choose(index)
  self.ui:remove(self)
  self.box:close()
  self.onChoose(index)
end

function Menu:key(key)
  local skin = self.ui.skin
  if key == "up" or key == "down" then
    self.cursor = (self.cursor - 1 + (key == "up" and -1 or 1)) % #self.labels + 1
    skin:sfx("select")
  elseif key == "a" then
    skin:sfx("select")
    self:choose(self.cursor)
  elseif key == "b" then
    skin:sfx("cancel")
    self:choose(#self.labels)
  end
end

function Menu:pointer(x, y, screen)
  if screen == 2 or not Ui.hit(x, y, self.x - 8, self.y, self.w + 16, self.h) then return end
  self.cursor = math.floor((y - self.y) / Ui.ROW) + 1
  self:key("a")
end

function Menu:draw()
  local skin = self.ui.skin
  skin:window(self.x, self.y, self.w, self.h)
  for i, label in ipairs(self.labels) do
    skin:text(Strings(label), self.x + 12, self.y + (i - 1) * Ui.ROW)
  end
  skin:cursor(self.x, self.y + (self.cursor - 1) * Ui.ROW)
end

local List = {}
List.__index = List
List.opaque = true
List.ROWS = 9

function Ui:list(title, items, onChoose)
  return self:push(setmetatable({ title = title, items = items, onChoose = onChoose, cursor = 1, first = 0 }, List))
end

function List:frame()
  return 24, 40, 208, List.ROWS * Ui.ROW
end

function List:scroll()
  self.first = math.max(math.min(self.first, self.cursor - 1), self.cursor - List.ROWS, 0)
end

function List:key(key)
  local skin, n = self.ui.skin, #self.items
  if key == "up" or key == "down" then
    self.cursor = (self.cursor - 1 + (key == "up" and -1 or 1)) % n + 1
    self:scroll()
    skin:sfx("select")
  elseif key == "left" or key == "right" then
    self.cursor = math.max(1, math.min(n, self.cursor + (key == "left" and -List.ROWS or List.ROWS)))
    self:scroll()
    skin:sfx("select")
  elseif key == "a" or key == "b" then
    local item = key == "a" and self.items[self.cursor] or nil
    if item and item.disabled then return skin:sfx("wrong") end
    skin:sfx(key == "a" and "select" or "cancel")
    self.ui:remove(self)
    self.onChoose(item)
  end
end

function List:pointer(x, y, screen)
  if self.ui.game.dualScreen and screen ~= 2 then return end
  local lx, ly, w, h = self:frame()
  if not Ui.hit(x, y, lx - 8, ly, w + 16, h) then return end
  local at = self.first + math.floor((y - ly) / Ui.ROW) + 1
  if not self.items[at] then return end
  self.cursor = at
  self:key("a")
end

function List:draw(screen)
  local skin = self.ui.skin
  skin:background()
  if screen ~= 2 then
    skin:window(24, 8, 208, Ui.ROW)
    skin:text(self.title, Ui.W / 2, 8, { align = "center", color = "title" })
  end
  if screen == 1 then return end
  local x, y, w, h = self:frame()
  skin:window(x, y, w, h)
  for row = 1, List.ROWS do
    local item = self.items[self.first + row]
    if item then
      local ry = y + (row - 1) * Ui.ROW
      local color = item.disabled and "dim" or nil
      skin:text(item.label, x + 12, ry, { color = color, maxWidth = item.right and w - 60 or w - 12 })
      if item.right then skin:text(item.right, x + w, ry, { align = "right", color = color }) end
    end
  end
  skin:cursor(x, y + (self.cursor - self.first - 1) * Ui.ROW)
  if self.first > 0 then skin:more(x + w / 2, y - 6, true) end
  if self.first + List.ROWS < #self.items then skin:more(x + w / 2, y + h + 1) end
end

return Ui
