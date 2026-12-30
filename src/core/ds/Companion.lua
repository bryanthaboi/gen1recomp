-- The lower screen on a handheld's own second display. Without one, or while a
-- mod uses it, both screens stay in the window.
local Companion = {}
local PERIOD, PROBE = 1 / 30, 0.5
-- The lower screen's place below the upper one, out of reach of any window.
Companion.AWAY = 16384

local state = { nextPush = 0, nextProbe = 0 }

local function bridge() return require("src.render.SecondScreen") end

function Companion.apart() return state.apart == true end

-- Two screens for the DS games that start with one, on a device made with two
-- displays, until the player picks.
function Companion.dual(options)
  return options.dualScreen == true or state.built == true and not options.screensPicked
end

local function size()
  require("src.core.FaithfulRes").setNativeSize(256, state.dual and not state.apart and 384 or 192)
end

local function part(apart)
  if state.apart == apart then return end
  state.apart = apart
  size()
end

function Companion.apply(dual)
  state.dual = dual == true
  size()
end

local function lift(game)
  local at = state.at
  state.at = nil
  if at and game then game:touchreleased("companion", at[1], at[2]) end
end

function Companion.close(game)
  lift(game)
  if state.enabled then bridge().setEnabled(false) end
  if state.canvas then state.canvas:release() end
  state.enabled, state.canvas, state.fresh = nil, nil, nil
  state.nextProbe = 0
  part(false)
end

-- Where a point of the second display's picture lies for the window.
local function place(x, y)
  local left, top, w, h = require("src.core.game4.Preferences").lower()
  local cw, ch = state.canvas:getDimensions()
  return left + (x + 0.5) / cw * w, top + (y + 0.5) / ch * h
end

local function touches(game)
  for _ = 1, 64 do
    local event = bridge().pollTouch()
    if not event then return end
    local phase, x, y = event:match("^(%a+),(%-?[%d.]+),(%-?[%d.]+)$")
    if phase == "down" and state.apart then
      lift(game)
      state.at = { place(tonumber(x), tonumber(y)) }
      game:touchpressed("companion", state.at[1], state.at[2])
    elseif phase == "move" and state.at and state.apart then
      state.at = { place(tonumber(x), tonumber(y)) }
      game:touchmoved("companion", state.at[1], state.at[2])
    elseif phase == "up" or phase == "cancel" then lift(game) end
  end
end

-- Shows the last picture and reads the touches. The window gives the lower
-- screen up only once the display has taken a picture.
function Companion.update(game)
  local modded = require("src.core.ds.FieldLayer").modded(game)
  local now, probed, seen = love.timer.getTime(), false, false
  if modded or now >= state.nextProbe then
    state.nextProbe, probed = now + PROBE, true
    seen = not modded and bridge().detected()
    local built = seen and bridge().builtIn()
    if built ~= state.built then
      state.built = built
      if game.displaysChanged then game:displaysChanged() end
    end
  end
  if not game.dualScreen or modded then
    if state.enabled then Companion.close(game) end
    return
  end
  if probed then
    if not seen then
      if state.enabled then Companion.close(game) end
      return
    end
    if not state.enabled then
      state.enabled = true
      bridge().setEnabled(true)
    end
  end
  if not state.enabled then return end
  if state.fresh and now >= state.nextPush then
    state.fresh, state.nextPush = nil, now + PERIOD
    local image = state.canvas:newImageData()
    local w, h = image:getDimensions()
    local shown = bridge().push(image, w, h, 0, "auto:fit:sharp") == true
    image:release()
    if not shown then lift(game) end
    part(shown)
  end
  touches(game)
end

-- Keeps a copy of the lower screen for the display.
function Companion.draw(bottom, display)
  if not state.enabled then return end
  local g = love.graphics
  if not state.canvas then state.canvas = g.newCanvas(512, 384, { dpiscale = 1 }) end
  g.push("all")
  g.setCanvas(state.canvas)
  g.origin()
  g.setScissor()
  g.setColor(1, 1, 1, 1)
  g.clear(0, 0, 0, 1)
  display(bottom)
  g.pop()
  state.fresh = true
end

local finger = {
  isDown = function(button) return state.at ~= nil and button == 1 end,
  getPosition = function() return state.at[1], state.at[2] end,
}

-- The finger on the second display while it is down, else the mouse.
function Companion.mouse()
  return state.at and finger or love and love.mouse
end

return Companion
