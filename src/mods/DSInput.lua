local DSHost = require("src.mods.DSHost")
local Runtime = require("src.mods.Runtime")
local GameViewport = require("src.render.GameViewport")
local DSInput = {}

local wrapped = {
  ["input.key"] = function() return Runtime.wantsHook("input.key") end,
  ["input.gamepad"] = function() return Runtime.wantsHook("input.gamepad") end,
  ["input.wheel"] = function() return Runtime.wantsHook("input.wheel") end,
  ["input.pointer"] = function() return Runtime.wantsHook("input.pointer") end,
}
local function wanted(game, name) return DSHost.active(game) and wrapped[name]() end

function DSInput.install(class)
  local function wrap(name, hook, event)
    local native = class[name]
    class[name] = function(self, ...)
      if not wanted(self, hook) then return native(self, ...) end
      local args, count = { ... }, select("#", ...)
      return Runtime.call(hook, function() return native(self, unpack(args, 1, count)) end, self, event(...))
    end
  end

  for name, phase in pairs({ keypressed = "pressed", keyreleased = "released" }) do
    wrap(name, "input.key", function(key) return { phase = phase, key = key } end)
  end
  for name, phase in pairs({ gamepadpressed = "pressed", gamepadreleased = "released" }) do
    wrap(name, "input.gamepad", function(joystick, button)
      return { phase = phase, joystick = joystick, button = button }
    end)
  end
  wrap("gamepadaxis", "input.gamepad", function(joystick, axis, value)
    return { phase = "axis", joystick = joystick, axis = axis, value = value }
  end)
  wrap("wheelmoved", "input.wheel", function(_, dy) return dy end)

  local held = setmetatable({}, { __mode = "k" })
  local function pointer(self, phase, row, dx, dy, pressure, button, native)
    if not wanted(self, "input.pointer") then return native and native() end
    local gameX, gameY, inside = GameViewport.toLocal(row.x, row.y)
    return Runtime.call("input.pointer", function() return native and native() end, self, {
      phase = phase, source = row.source, id = row.id, x = row.x, y = row.y,
      gameX = gameX, gameY = gameY, insideGame = inside,
      dx = dx or 0, dy = dy or 0, pressure = pressure, button = button })
  end

  local current = setmetatable({}, { __mode = "k" })
  local press = class.pointer
  function class:pointer(x, y, ...)
    local start = current[self]
    if not start or not wanted(self, "input.pointer") then return press(self, x, y, ...) end
    held[self] = held[self] or {}
    local row = { source = start.source, id = start.id, x = x, y = y }
    held[self][start.id] = row
    local args, count = { ... }, select("#", ...)
    return pointer(self, "pressed", row, 0, 0, start.pressure, start.button, function()
      return press(self, x, y, unpack(args, 1, count))
    end)
  end

  local function began(self, start, native, ...)
    current[self] = start
    local ok, result = pcall(native, self, ...)
    current[self] = nil
    if not ok then error(result, 0) end
    return result
  end

  local touched, clicked = class.touchpressed, class.mousepressed
  function class:touchpressed(id, x, y, dx, dy, pressure)
    return began(self, { source = id == "mouse" and "mouse" or "touch", id = id, pressure = pressure },
      touched, id, x, y, dx, dy, pressure)
  end
  function class:mousepressed(x, y, button, istouch)
    if button ~= 1 and not istouch and wanted(self, "input.pointer") then
      held[self] = held[self] or {}
      local row = { source = "mouse", id = "mouse", x = x, y = y }
      held[self].mouse = row
      return pointer(self, "pressed", row, 0, 0, nil, button)
    end
    return began(self, { source = "mouse", id = "mouse", button = button }, clicked, x, y, button, istouch)
  end

  local function moved(self, id, x, y, dx, dy, pressure)
    local row = held[self] and held[self][id]
    if not row and id == "mouse" then row = { source = "mouse", id = "mouse", x = x, y = y } end
    if not row then return end
    if not dx then dx, dy = x - row.x, y - row.y end
    row.x, row.y = x, y
    pointer(self, "moved", row, dx, dy, pressure)
  end
  local function released(self, id, x, y, dx, dy, pressure, button)
    local row = held[self] and held[self][id]
    if not row then return end
    held[self][id] = nil
    row.x, row.y = x, y
    pointer(self, "released", row, dx, dy, pressure, button)
  end

  local slid, lifted = class.touchmoved, class.touchreleased
  function class:touchmoved(id, x, y, dx, dy, pressure)
    slid(self, id, x, y, dx, dy, pressure)
    moved(self, id, x, y, dx, dy, pressure)
  end
  function class:touchreleased(id, x, y, dx, dy, pressure)
    lifted(self, id, x, y, dx, dy, pressure)
    released(self, id, x, y, dx, dy, pressure)
  end
  function class:mousemoved(x, y, dx, dy, istouch)
    if not istouch then moved(self, "mouse", x, y, dx, dy) end
  end
  function class:mousereleased(x, y, button, istouch)
    if not istouch then released(self, "mouse", x, y, 0, 0, nil, button) end
  end
end

return DSInput
