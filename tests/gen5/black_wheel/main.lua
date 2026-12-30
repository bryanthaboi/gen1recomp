-- Isolated LÖVE frame checks for zone 64 Ferris wheel rendering, unobscured
-- dialogue, daily rider actor 8 texture resolution, and clean state return.
-- Prepared fixture on verified player IRBO; no full playthrough or save writes.
local function regionContrast(data, x0, y0, x1, y1)
  local lo, hi = 3, 0
  for y = y0, y1, 4 do
    for x = x0, x1, 4 do
      local r, g, b = data:getPixel(x, y)
      local s = r + g + b
      if s < lo then lo = s end
      if s > hi then hi = s end
    end
  end
  return hi - lo, lo, hi
end

local function capture(g)
  g:draw()
  local data = g.canvas:newImageData()
  local upperC = regionContrast(data, 8, 8, 504, 272)
  local lowerC, _, lowerHi = regionContrast(data, 16, 296, 496, 376)
  local hash = love.data.hash("sha256", data:getString())
  data:release()
  return hash, upperC, lowerC, lowerHi
end

local function verify()
  local romPath = assert(os.getenv("BLACK_ROM"), "BLACK_ROM required")
  local file = assert(io.open(romPath, "rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()

  require("src.core.GameVersion").set("black")
  local Game5 = require("src.core.Game5")
  local Wheel = require("src.core.game5.field.Wheel")

  local g = Game5.new()
  g:init(cart, { speedOverworld = 1, audioMode = "external_only", musicVol = 0, sfxVol = 0 })
  g.dualScreen = false
  g.canvas = love.graphics.newCanvas(512, 384, { dpiscale = 1 })
  g.canvas:setFilter("nearest", "nearest")
  g.depth = love.graphics.newCanvas(512, 384, { format = "depth24stencil8", readable = false, dpiscale = 1 })
  local p = g.player
  p.map, p.x, p.y, p.dir, p.stage, p.season, p.name = "zone:64", 54, 15, "up", 5, 1, "Test"
  p.flags = { [1157] = true }
  p.vars = {}
  g:scene("field")
  g.banner = nil
  g.time = 0

  -- 1. Ordinary zone 64 frame + spinning prop 129 motion.
  local beforeHash, beforeUpper = capture(g)
  assert(beforeUpper > 0.4, "blank zone 64 baseline frame")
  g.time = 1.0
  local beforeSpinHash = capture(g)
  assert(beforeSpinHash ~= beforeHash, "prop 129 Ferris wheel did not animate in zone 64")

  -- 2. Active story ride (param=0): visible change, continuous motion,
  -- unobscured dialogue, touch blocked from moving player, and clean return.
  g.time = 0
  g:event(function(self) Wheel.play(self, 3, 0) end)
  assert(g.mode == "dialogue" and g.wheelScene and g.wheelScene.line == 1 and g.field.wheelScene == g.wheelScene)
  g.printTime = 10
  local line1Hash, line1Upper, line1Dlg, line1DlgHi = capture(g)
  assert(line1Hash ~= beforeHash, "wheel scene did not change rendered frame")
  assert(line1Upper > 0.35, "wheel scene upper view blank")
  assert(line1Dlg > 0.5 and line1DlgHi > 2.2, "dialogue box obscured during wheel scene")

  g.time = 1.2
  local line1MovedHash = capture(g)
  assert(line1MovedHash ~= line1Hash, "wheel scene did not animate over time")

  -- Touch/click during wheel dialogue must not walk the player on the field.
  local left, top, scale = require("src.core.game4.Preferences").viewport(g.dualScreen)
  g:mousepressed(left + 2 * scale * 128, top + 2 * scale * 80, 1, false)
  assert(p.x == 54 and p.y == 15 and not g.motion, "touch moved player during wheel scene")

  -- Advance to line 2 and line 3 (note: mousepressed above may have advanced line 1 -> line 2).
  if g.wheelScene.line == 1 then g:press("a") end
  assert(g.wheelScene and g.wheelScene.line == 2, "expected line 2")
  g.printTime = 10
  local line2Hash, line2Upper, line2Dlg = capture(g)
  assert(line2Hash ~= line1MovedHash and line2Upper > 0.35 and line2Dlg > 0.5, "line 2 render failed")

  g:press("a")
  assert(g.wheelScene and g.wheelScene.line == 3, "expected line 3")
  g.printTime = 10
  local line3Hash, line3Upper, line3Dlg = capture(g)
  assert(line3Hash ~= line2Hash and line3Upper > 0.35 and line3Dlg > 0.5, "line 3 render failed")

  -- Finish ride and verify exact restoration of camera, actors, and controls.
  g:press("a")
  for _ = 1, 8 do g:update(1 / 60) end
  assert(not g.wheelScene and not g.field.wheelScene and g.mode == "field", "wheel state not restored")
  g.time = 0
  local afterHash = capture(g)
  assert(afterHash == beforeHash, "field frame did not restore cleanly after wheel scene")

  -- Ordinary movement works again immediately after return.
  g:press("left")
  assert(g.motion, "movement blocked after wheel scene return")
  while g.motion do g:update(1 / 60) end
  assert(p.x == 53 and p.y == 15, "player did not step after wheel scene return")

  -- 3. Abort/error path restores ordinary state cleanly.
  p.x, p.y = 54, 15
  local ok = pcall(Wheel.play, {
    time = 0, text = g.text, field = g.field,
    say = function() error("cancel") end,
  }, 3, 0)
  assert(not ok and not g.field.wheelScene, "error path leaked field.wheelScene")

  -- 4. Daily rider ride (param=3) differs visually from story ride (param=0).
  g.time = 0
  g:event(function(self) Wheel.play(self, 3, 3) end)
  g.printTime = 10
  local dailyRideHash = capture(g)
  assert(dailyRideHash ~= line1Hash, "daily rider wheel frame matched story frame")
  for _ = 1, 3 do
    g.printTime = 10
    g:press("a")
    for _ = 1, 8 do g:update(1 / 60) end
  end
  assert(not g.wheelScene and not g.field.wheelScene and g.mode == "field")

  -- 5. Daily rider actor 8 at (49,25) switches sprite via verified p.vars[0x4010].
  p.flags[1157] = nil
  p.x, p.y, p.dir = 49, 26, "up"
  g.time = 0
  p.vars[0x4010] = nil
  local actor8Default = capture(g)
  p.vars[0x4010] = Wheel.model(0) -- Spring/Boy (model 15)
  local actor8Spring = capture(g)
  p.vars[0x4010] = Wheel.model(2) -- Summer/Boy (model 64)
  local actor8Summer = capture(g)
  assert(actor8Spring ~= actor8Default, "actor 8 did not reflect p.vars[0x4010] model 15")
  assert(actor8Summer ~= actor8Spring, "actor 8 did not change between seasonal models")

  g:reset()
  assert(not package.loaded["src.core.game5.native.Client"], "legacy client loaded")
end

function love.load()
  local ok, err = xpcall(verify, debug.traceback)
  love.graphics.setCanvas()
  print(ok and "PASS Black Ferris wheel visuals, dialogue, actor 8 and clean return" or err)
  love.event.quit(ok and 0 or 1)
end
