local DSHost = require("src.mods.DSHost")
local Logger = require("src.core.Logger")
local Runtime = require("src.mods.Runtime")
local DSScreens = {}

local WIDTH, HEIGHT = 256, 192
local installed

local function callback(state, name)
  local fn = state and state[name]
  return type(fn) == "function" and fn or nil
end

local Stack = {}
Stack.__index = Stack

function Stack:push(state, ...)
  self.states[#self.states + 1] = state
  local enter = callback(state, "enter")
  if enter then enter(state, ...) end
  if Runtime.wants("screen.pushed") then Runtime.emit("screen.pushed", { state = state }) end
end

function Stack:pop()
  local state = table.remove(self.states)
  local exit = callback(state, "exit")
  if exit then exit(state) end
  if state and Runtime.wants("screen.popped") then Runtime.emit("screen.popped", { state = state }) end
  return state
end

function Stack:top() return self.states[#self.states] end
function Stack:clear() while self:top() do self:pop() end end

function Stack:update(dt)
  local update = callback(self:top(), "update")
  if update then update(self:top(), dt) end
end

local function shown() return true end

function Stack:renderVisible(state)
  if not state then return false end
  if not Runtime.wantsHook("screen.render_visible") then return true end
  return Runtime.call("screen.render_visible", shown, state) ~= false
end

function Stack:draw()
  local visible, base = {}, 1
  for i, state in ipairs(self.states) do
    visible[i] = self:renderVisible(state)
    if visible[i] and state.isOpaque then base = i end
  end
  local g = love.graphics
  for i = base, #self.states do
    local state = self.states[i]
    if visible[i] and callback(state, "draw") then
      g.push("all")
      if state.isOpaque then
        g.setColor(0, 0, 0, 1)
        g.rectangle("fill", 0, 0, WIDTH, HEIGHT)
      end
      g.setColor(1, 1, 1, 1)
      if state.gbaCanvas then g.translate(8, 16)
      elseif not state.dsCanvas then g.translate(48, 24) end
      local ok, err = pcall(state.draw, state)
      g.pop()
      if not ok then error(err, 0) end
    end
  end
end

local function open(game)
  local stack = DSHost.active(game) and game.stack
  return stack and getmetatable(stack) == Stack and stack:top() and stack or nil
end

function DSScreens.isOpen(game) return open(game) ~= nil end

function DSScreens.step(game, dt)
  local stack = open(game)
  if not stack then return false end
  DSHost.step(game, dt)
  game.input:step()
  stack:update(dt)
  return true
end

function DSScreens.draw(game)
  local stack = open(game)
  if not stack then return end
  love.graphics.push("all")
  local ok, err = pcall(stack.draw, stack)
  love.graphics.pop()
  if not ok then error(err, 0) end
end

local function skin(game)
  if game.mods.generation == 5 then return require("src.core.game5.ModScreens") end
  return require("src.core.game4.ModScreens")
end

local TextBox = {}
TextBox.__index = TextBox

local Public = {}

function Public.new(game, text, onDone, opts)
  if opts and (opts.choice or opts.stay) then
    error("mod.ui.TextBox on DS games does not support the choice or stay options", 2)
  end
  return setmetatable({ game = game, text = tostring(text), onDone = onDone, dsCanvas = true }, TextBox)
end

function TextBox:enter()
  self.pages, self.page, self.count, self.time = {}, 1, 0, 0
  for part in (self.text:gsub("\r", "\f") .. "\f"):gmatch("(.-)\f") do
    local lines = skin(self.game).wrap(self.game, part)
    for i = 1, #lines, 2 do
      self.pages[#self.pages + 1] = lines[i] .. (lines[i + 1] and "\n" .. lines[i + 1] or "")
    end
  end
  if not self.pages[1] then self.pages[1] = "" end
end

local function letters(text)
  local count = 0
  for _ in text:gmatch("[^\128-\191]") do count = count + 1 end
  return count
end

function TextBox:update(dt)
  local input, length = self.game.input, letters(self.pages[self.page])
  self.time = self.time + dt
  local quick = input:isDown("a") or input:isDown("b")
  self.count = math.min(length, self.count + dt * (quick and 180 or 45))
  if not (input:wasPressed("a") or input:wasPressed("b")) then return end
  if self.count < length then self.count = length
  elseif self.pages[self.page + 1] then self.page, self.count = self.page + 1, 0
  else
    self.game.stack:pop()
    if self.onDone then self.onDone() end
  end
end

function TextBox:draw()
  local page, count = self.pages[self.page], math.floor(self.count)
  local text, seen = page, 0
  for at in page:gmatch("()[^\128-\191]") do
    seen = seen + 1
    if seen > count then text = page:sub(1, at - 1) break end
  end
  skin(self.game).message(self.game, text, count >= letters(page) and self.pages[self.page + 1] ~= nil, self.time)
end

DSScreens.TextBox = setmetatable(Public, { __index = function(_, key)
  return require("src.render.TextBox")[key]
end })

DSScreens.PokemonIcon = {}
function DSScreens.PokemonIcon.draw(game, summary, x, y, opts)
  opts = type(opts) == "table" and opts or {}
  local number, why = nil, "Pokemon icon presentation needs a species."
  if type(summary) == "table" and type(summary.species) == "string" then
    number, why = require("src.mods.UnifiedRecords").nativeId(summary.species, "species",
      game.mods.generation, game.data)
  end
  if not number or type(x) ~= "number" or type(y) ~= "number" then
    return false, "invalid_pokemon_preview", why
  end
  local time = opts.selected and (tonumber(opts.counter) or 0) / 60 or 0
  local ok, message = pcall(skin(game).icon, game, number, x, y, time)
  if not ok then return false, "pokemon_icon_failed", tostring(message) end
  return true
end

local BASE = 0x110000
local pattern = "[%z\1-\127\194-\244][\128-\191]*"

local function codepoint(ch)
  local a, b, c, d = ch:byte(1, 4)
  if d then return (a % 8) * 262144 + (b % 64) * 4096 + (c % 64) * 64 + d % 64 end
  if c then return (a % 16) * 4096 + (b % 64) * 64 + c % 64 end
  if b then return (a % 32) * 64 + b % 64 end
  return a
end

local characters = {}
local MACROS = {
  ["<PK>"] = { code = BASE - 1, text = "PK" }, ["<MN>"] = { code = BASE - 2, text = "MN" },
  ["<ED>"] = { code = BASE - 3, text = "ED" }, ["<DOT>"] = { code = BASE - 4, text = "." },
  ["¥"] = { code = BASE - 5, text = "$" },
}

local function fontFor(game)
  local Theme = require("src.ui.Theme")
  local out = {}

  function out.split(text)
    local spans, at = {}, 1
    text = tostring(text)
    while at <= #text do
      local macro = text:match("^<%u+>", at)
      local ch = macro and MACROS[macro] and macro or text:match("^" .. pattern, at) or text:sub(at, at)
      local code = MACROS[ch] and MACROS[ch].code or BASE + codepoint(ch)
      characters[code] = MACROS[ch] and MACROS[ch].text or ch
      spans[#spans + 1] = { from = at, to = at + #ch - 1, code = code }
      at = at + #ch
    end
    return spans
  end

  local function plain(text)
    return (tostring(text):gsub("<%u+>", function(name) return MACROS[name] and MACROS[name].text end)
      :gsub("¥", "$"))
  end

  function out.encode(text)
    local codes = {}
    for i, span in ipairs(out.split(text)) do codes[i] = span.code end
    return codes
  end

  function out.glyphCount(text) return #out.encode(text) end
  function out.width(text) return skin(game).width(game, plain(text)) end
  function out.lineHeight() return 16 end

  function out.draw(text, x, y)
    text = plain(text)
    skin(game).text(game, text, x, y)
    return out.width(text)
  end

  local function character(code)
    return characters[code] or code == Theme.cursor and "▶" or code == Theme.cursorHollow and "▷"
      or code == Theme.moreArrow and "▼" or nil
  end

  function out.advanceOf(code)
    local ch = character(code)
    return ch and out.width(ch) or 8
  end

  function out.drawCode(code, x, y)
    local arrow = code == Theme.cursor and "right" or code == Theme.cursorHollow and "hollow"
      or code == Theme.moreArrow and "down"
    if not arrow then
      if characters[code] then out.draw(characters[code], x, y) end
      return
    end
    local g = love.graphics
    local r, green, b, a = g.getColor()
    if r + green + b == 3 then g.setColor(0.35, 0.35, 0.32, a) end
    if arrow == "down" then g.polygon("fill", x, y + 1, x + 7, y + 1, x + 3.5, y + 6)
    else g.polygon(arrow == "right" and "fill" or "line", x + 1, y - 1, x + 7, y + 3.5, x + 1, y + 8) end
    g.setColor(r, green, b, a)
  end

  function out.drawBox(tx, ty, tw, th, fill)
    local g = love.graphics
    local r, green, b, a = g.getColor()
    skin(game).window(game, tx * 8, ty * 8, tw * 8, th * 8)
    if type(fill) == "table" and fill[1] and fill[2] and fill[3] then
      g.setColor(fill[1] / 255, fill[2] / 255, fill[3] / 255, 1)
      g.rectangle("fill", (tx + 1) * 8, (ty + 1) * 8, (tw - 2) * 8, (th - 2) * 8)
    end
    g.setColor(r, green, b, a)
  end

  return out
end

local function sounds(game)
  local Sound = require("src.core.Sound")
  local play = Sound.play
  return Sound, {
    play = function(data, name, ...)
      if name == "Press_AB" then return skin(game).sound(game) end
      return play(data, name, ...)
    end,
    playPress = function() return skin(game).sound(game) end,
  }
end

local function install(module, functions)
  for name, fn in pairs(functions) do
    installed.saved[#installed.saved + 1] = { module, name, module[name] }
    module[name] = fn
  end
end

function DSScreens.start(game)
  game.stack = setmetatable({ states = {} }, Stack)
  installed = { game = game, saved = {} }
  install(require("src.render.Font"), fontFor(game))
  install(sounds(game))
  install(require("src.render.TextBox"), { new = Public.new })
end

function DSScreens.stop(game)
  if game.stack and getmetatable(game.stack) == Stack then
    local ok, err = pcall(game.stack.clear, game.stack)
    if not ok then Logger.error("a mod screen failed to close: %s", tostring(err)) end
    game.stack = nil
  end
  if not installed or installed.game ~= game then return end
  for i = #installed.saved, 1, -1 do
    local old = installed.saved[i]
    old[1][old[2]] = old[3]
  end
  installed = nil
end

function DSScreens.push(game, id, ...)
  local screens = game.data and game.data.screens
  if not (screens and screens[id]) then
    error("mod.ui.push: no registered screen '" .. tostring(id)
      .. "' (DS games have no builtin screen of that id; register it in content.screens)", 2)
  end
  return require("src.ui.Screens").push(game, id, ...)
end

local function same(_, rows) return rows end

local function valid(rows, fields)
  if type(rows) ~= "table" then return false end
  local count = 0
  for key, row in pairs(rows) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 or type(row) ~= "table"
        or type(row.label) ~= "string" then return false end
    for _, field in ipairs(fields) do
      if row[field] ~= nil and type(row[field]) ~= "function" then return false end
    end
    count = count + 1
  end
  return count == #rows
end

function DSScreens.optionRows(game, rows)
  if not (DSHost.active(game) and Runtime.wantsHook("ui.options.rows")) then return rows end
  local copy = {}
  for i, row in ipairs(rows) do copy[i] = row end
  local hooked = Runtime.call("ui.options.rows", same, game, copy)
  if valid(hooked, { "value", "step", "activate" }) then
    local native, out = {}, {}
    for _, row in ipairs(rows) do native[row] = true end
    for i, row in ipairs(hooked) do
      out[i] = row
      if not native[row] then
        local bound = {}
        for key, value in pairs(row) do bound[key] = value end
        for _, key in ipairs({ "value", "step", "activate" }) do
          local fn = row[key]
          bound[key] = fn and function(_, ...) return fn(game, ...) end
        end
        out[i] = bound
      end
    end
    return out
  end
  Logger.error("ui.options.rows returned invalid rows (%s); keeping the vanilla rows", type(hooked))
  return rows
end

function DSScreens.wantsStartRows(game)
  return DSHost.active(game) and Runtime.wantsHook("ui.start_menu.items")
end

function DSScreens.startRows(game, rows)
  local items, native = {}, {}
  for i, row in ipairs(rows) do
    items[i] = { id = row.id, label = row.label, onSelect = row.onSelect }
    native[items[i]], native[row.id] = row, row
  end
  local hooked = Runtime.call("ui.start_menu.items", same, game, items)
  if not valid(hooked, { "onSelect" }) then
    Logger.error("ui.start_menu.items returned invalid items (%s); keeping the vanilla items", type(hooked))
    return rows, {}
  end
  local kept, extra = {}, {}
  for _, item in ipairs(hooked) do
    local row = native[item] or item.id and native[item.id]
    if row then
      kept[#kept + 1] = { id = row.id, place = row.place, label = item.label,
        onSelect = item.onSelect ~= row.onSelect and item.onSelect or nil }
    elseif item.onSelect then extra[#extra + 1] = item end
  end
  return kept, extra
end

function DSScreens.addRows(game, view, extra, close)
  for i, item in ipairs(extra or {}) do
    table.insert(view, i, { id = item.id or "mod." .. i, label = item.label,
      activate = function()
        if item.keepOpen then return item.onSelect(game) end
        close(function() item.onSelect(game) end)
      end })
  end
end

return DSScreens
