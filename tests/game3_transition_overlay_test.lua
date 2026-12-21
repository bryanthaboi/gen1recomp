package.path = "./?.lua;./?/init.lua;" .. package.path

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

love = require("tests.love_stub")
local lg = love.graphics
lg.getDimensions = function() return 700, 600 end
lg.getPixelDimensions = function() return 700, 600 end

local log = {}
local target, blend
local setCanvas, setBlendMode = lg.setCanvas, lg.setBlendMode
function lg.setCanvas(c, ...) target = c; return setCanvas(c, ...) end
function lg.setBlendMode(m, a) blend = { m, a or "alphamultiply" }; return setBlendMode(m, a) end
function lg.clear(r, g, b, a) log[#log + 1] = { op = "clear", target = target, c = { r, g, b, a } } end
function lg.draw(what, ...)
  local args = { ... }
  if type(args[1]) == "table" and args[1].x and args[1].w then table.remove(args, 1) end
  log[#log + 1] = { op = "draw", target = target, what = what, args = args, blend = blend }
end

local noop = function() end
package.loaded["src.ui.game3.help_system"] = { isOpen = function() return false end, draw = noop }
package.loaded["src.core.game3.battle"] = { isActive = function() return false end }
local active, needs = false, false
local seenInDrawWorld
local Transition = {
  isActive = function() return active end,
  needsField = function() return needs end,
  drawWorld = function(canvas)
    seenInDrawWorld = {}
    for i, e in ipairs(log) do seenInDrawWorld[i] = e end
    log[#log + 1] = { op = "transition", target = canvas }
    return true
  end,
}
package.loaded["src.core.game3.battle_transition"] = Transition

local Renderer = require("src.render.Renderer")
Renderer:init()
local Display = require("src.core.game3.display")

local function upvalueIndex(fn, wanted)
  for i = 1, 255 do
    local name = debug.getupvalue(fn, i)
    if not name then return nil end
    if name == wanted then return i end
  end
end
local presentPlanes = select(2, debug.getupvalue(Display.present, upvalueIndex(Display.present, "presentPlanes")))
local override = lg.newCanvas(350, 300)
local claimed = true
debug.setupvalue(presentPlanes, upvalueIndex(presentPlanes, "drawFieldPlane"), function(_, _, _, R)
  if claimed then R:setWorldOverride(override) end
end)
debug.setupvalue(presentPlanes, upvalueIndex(presentPlanes, "drawUiPlane"), noop)
debug.setupvalue(presentPlanes, upvalueIndex(presentPlanes, "frameZones"), function() return nil end)

local game = { options = {} }
local function frame()
  log, seenInDrawWorld = {}, nil
  presentPlanes(game)
  return log
end

local function find(list, pred)
  for i, e in ipairs(list or {}) do
    if pred(e) then return e, i end
  end
end

frame()
check(not Renderer.worldOverlay, "no transition, no overlay")
check(find(log, function(e) return e.op == "draw" and e.what == Renderer.worldCanvas end) == nil,
  "no transition, the world canvas is not laid over the pipeline")

active = true
frame()
local world = Renderer.worldCanvas
check(Renderer.worldOverlay == true, "a transition over a pipeline sets the overlay")
check(find(seenInDrawWorld, function(e)
  return e.op == "clear" and e.target == world and e.c[4] == 0
end) ~= nil, "the world canvas is cleared transparent before the transition draws")
local over, overI = find(log, function(e) return e.op == "draw" and e.what == override end)
local lay, layI = find(log, function(e) return e.op == "draw" and e.what == world end)
check(over ~= nil and lay ~= nil and layI > overI, "endFrame lays the world canvas over the pipeline image")
check(lay ~= nil and lay.blend[1] == "alpha" and lay.blend[2] == "premultiplied",
  "the overlay composites premultiplied")

needs = true
frame()
local copy = find(seenInDrawWorld, function(e)
  return e.op == "draw" and e.what == override and e.target == Renderer.worldCanvas
end)
check(copy ~= nil, "a redraw transition sees the pipeline image in the world canvas")
lay = find(log, function(e) return e.op == "draw" and e.what == Renderer.worldCanvas end)
if copy and lay then
  local R = Renderer:frameRects()
  local cx, cy, _, csx, csy = unpack(copy.args)
  local lx, ly, _, lsx, lsy = unpack(lay.args)
  local ow, oh = override:getWidth(), override:getHeight()
  local function screenOfOverride(px, py)
    return R.vux + px * R.vuw / ow, R.vuy + py * R.vuh / oh
  end
  local ok = true
  for _, w in ipairs({ { 0, 0 }, { 37, 11 }, { 120, 90 } }) do
    local px, py = (w[1] - cx) / csx, (w[2] - cy) / csy
    local ex, ey = screenOfOverride(px, py)
    local gx, gy = lx + w[1] * lsx, ly + w[2] * lsy
    if math.abs(ex - gx) > 1e-6 or math.abs(ey - gy) > 1e-6 then
      ok = false
      print(string.format("  world %d,%d: copy -> %.3f,%.3f overlay -> %.3f,%.3f", w[1], w[2], ex, ey, gx, gy))
    end
  end
  check(ok, "the copied pipeline image lands back on itself through the overlay")
end

claimed = false
frame()
check(not Renderer.worldOverlay, "a flat frame never sets the overlay")
claimed = true
active, needs = false, false

local wiped
package.loaded["src.ui.game3.fade"] = {
  barnDoorWipeActive = function() return true end,
  drawWorldWipe = function()
    wiped = {}
    for i, e in ipairs(log) do wiped[i] = e end
  end,
}
frame()
check(Renderer.worldOverlay == true and wiped ~= nil and find(wiped, function(e)
  return e.op == "clear" and e.target == Renderer.worldCanvas and e.c[4] == 0
end) ~= nil, "the barn-door wipe is laid over the pipeline image")
package.loaded["src.ui.game3.fade"] = nil

print((failures == 0 and "PASS " or "FAIL ") .. "game3_transition_overlay_test")
os.exit(failures == 0 and 0 or 1)
