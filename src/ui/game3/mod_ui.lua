local Stack = require("src.ui.game3.stack")
local ModRuntime = require("src.mods.Runtime")

local Bridge = {}

Bridge.VIEW = { w = 240, h = 160, innerW = 160, innerH = 144, ox = 40, oy = 8 }

local serial = 0
local facades = setmetatable({}, { __mode = "k" })

local function callback(state, name)
  local fn = state and state[name]
  return type(fn) == "function" and fn or nil
end

local function emit(name, state)
  if ModRuntime.wants(name) then ModRuntime.emit(name, { state = state }) end
end

local sinks = {}

local function layerOf(id)
  for _, layer in ipairs(Stack._layers) do
    if layer.id == id then return layer end
  end
  return nil
end

local function flushSinks()
  for id in pairs(sinks) do
    sinks[id] = nil
    Stack.pop(id)
  end
end

local function adapterFor(state, id)
  local adapter = { isMenu = true, state = state, id = id }
  function adapter.close()
    adapter.closed = true
    sinks[id] = true
    local layer = layerOf(id)
    if layer then
      layer.hideBelow = false
      layer.fullscreen = nil
    end
  end
  local function drop()
    sinks[id] = nil
    Stack.pop(id)
  end
  function adapter.update(dt)
    if adapter.closed then return drop() end
    local update = callback(state, "update")
    if not update then return end
    adapter.ticking = true
    local ok, err = pcall(update, state, dt)
    adapter.ticking = false
    if not ok then error(err, 0) end
  end
  function adapter.handleInput()
    if adapter.closed then drop() end
  end
  function adapter.draw()
    if adapter.closed then return end
    local draw = callback(state, "draw")
    if not draw then return end
    local offset = not state.gbaCanvas
    love.graphics.push()
    if offset then love.graphics.translate(Bridge.VIEW.ox, Bridge.VIEW.oy) end
    local ok, err = pcall(draw, state)
    love.graphics.pop()
    if not ok then error(err, 0) end
  end
  return adapter
end

local Facade = {}
Facade.__index = Facade

local function release(entry)
  local exit = callback(entry.state, "exit")
  if exit then exit(entry.state) end
  emit("screen.popped", entry.state)
end

function Facade:prune()
  for i = #self.entries, 1, -1 do
    local entry = self.entries[i]
    if not Stack.has(entry.id) then
      table.remove(self.entries, i)
      release(entry)
    end
  end
end

function Facade:push(state, ...)
  serial = serial + 1
  local id = "modui:" .. serial
  local opaque = state.isOpaque == true
  local adapter = adapterFor(state, id)
  flushSinks()
  self.entries[#self.entries + 1] = { id = id, state = state, adapter = adapter }
  Stack.push(id, adapter, { isMenu = true, hideBelow = opaque, fullscreen = opaque })
  local enter = callback(state, "enter")
  if enter then enter(state, ...) end
  emit("screen.pushed", state)
end

function Facade:pop()
  self:prune()
  local entry = table.remove(self.entries)
  if not entry then return nil end
  if entry.adapter and entry.adapter.ticking then
    entry.adapter.close()
  else
    Stack.pop(entry.id)
  end
  release(entry)
  return entry.state
end

function Facade:top()
  self:prune()
  local entry = self.entries[#self.entries]
  return entry and entry.state
end

function Facade:clear()
  while self:top() do self:pop() end
end

function Facade:update(dt)
  local top = self:top()
  if top and top.update then top:update(dt) end
end

function Facade:draw()
  for _, entry in ipairs(self.entries) do
    if entry.state.draw then entry.state:draw() end
  end
end

Stack.onClear(function()
  sinks = {}
  for facade in pairs(facades) do facade:prune() end
end)

function Bridge.stackFor(game)
  local existing = game.stack
  if existing and getmetatable(existing) == Facade then return existing end
  local facade = setmetatable({ entries = {} }, Facade)
  facades[facade] = true
  game.stack = facade
  return facade
end

function Bridge.push(game, id, ...)
  local Screens = require("src.ui.Screens")
  local screens = game.data and game.data.screens
  if not (screens and screens[id]) then
    error("mod.ui.push: no registered screen '" .. tostring(id)
      .. "' (Gen 3 has no builtin Gen 1 screen of that id; register it in content.screens)", 2)
  end
  Bridge.stackFor(game)
  return Screens.push(game, id, ...)
end

local TextBox = {}
TextBox.__index = TextBox

local Public = {}

function Public.new(game, text, onDone, opts)
  if opts and (opts.choice or opts.stay) then
    error("mod.ui.TextBox on Gen 3 does not support the choice or stay options", 2)
  end
  return setmetatable({ game = game, text = text, onDone = onDone }, TextBox)
end

function TextBox:enter()
  local Message = require("src.ui.game3.message")
  self.finished = false
  Message.show(self.text, { done = function() self.finished = true end })
end

function TextBox:update()
  local Message = require("src.ui.game3.message")
  local input = self.game.input
  if Message.isOpen() and input then
    Message.setSpeedUp(input:isDown("a") or input:isDown("b"))
    if input:wasPressed("a") or input:wasPressed("b") then
      if Message.isWaiting() then Message.advance() else Message.pressAB() end
    end
  end
  if self.finished or not Message.isOpen() then
    self.finished = true
    self.game.stack:pop()
    if self.onDone then self.onDone() end
  end
end

function TextBox:exit()
  local Message = require("src.ui.game3.message")
  if not self.finished and Message.isOpen() then
    Message._done = nil
    Message.close()
  end
end

Bridge.TextBox = setmetatable(Public, { __index = function(_, key)
  return require("src.render.TextBox")[key]
end })

local Font = {}

local function glyphFont()
  return require("src.ui.game3.frlg_font")
end

local function textOpts(FrlgFont)
  return { colors = FrlgFont.COLOR.NORMAL }
end

function Font.width(text)
  local FrlgFont = glyphFont()
  return FrlgFont.measure(tostring(text), textOpts(FrlgFont)) or 0
end

function Font.draw(text, x, y)
  local FrlgFont = glyphFont()
  text = tostring(text)
  FrlgFont.draw(text, x, y, textOpts(FrlgFont))
  return Font.width(text)
end

function Font.lineHeight()
  return glyphFont().linePitch()
end

function Font.drawCode(code, x, y)
  local Theme = require("src.ui.Theme")
  local ch = (code == Theme.cursor and "▶") or (code == Theme.moreArrow and "▼") or nil
  if ch then Font.draw(ch, x, y) end
end

function Font.drawBox(tx, ty, tw, th, fill)
  require("src.ui.game3.chrome").stdFrame(tx + 1, ty + 1, tw - 2, th - 2)
  if type(fill) == "table" and fill[1] and fill[2] and fill[3] then
    local r, g, b, a = love.graphics.getColor()
    love.graphics.setColor(fill[1] / 255, fill[2] / 255, fill[3] / 255, 1)
    love.graphics.rectangle("fill", (tx + 1) * 8, (ty + 1) * 8, (tw - 2) * 8, (th - 2) * 8)
    love.graphics.setColor(r, g, b, a)
  end
end

Bridge.Font = setmetatable(Font, { __index = function(_, key)
  return require("src.render.Font")[key]
end })

return Bridge
