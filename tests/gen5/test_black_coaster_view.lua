-- Isolated LuaJIT verification of CoasterView asset decoding, real BCA0
-- ride trajectories, paired unequal switch channel binding, and older-cache fallback.
local T = require("tests.harness")
local Coaster = require("src.core.game5.field.Coaster")
local CoasterView = require("src.core.game5.field.CoasterView")
local Field = require("src.core.game5.Field")
local Cart = require("src.import.gen5.Cart")
local Script = require("src.core.game5.script.Script")
local Scenes = require("src.core.game5.Scenes")
local Text = require("src.core.game5.Text")

local path = os.getenv("BLACK_ROM")
if not path then
  print("Black coaster view skipped (set BLACK_ROM)")
  return
end

local f = assert(io.open(path, "rb"))
local cart = Cart.open(f:read("*a"))
f:close()

local field = Field.new(cart)
local z = assert(field:zone("zone:63"))

-- 1. Load real a/1/0/7 resources and verify all BMD0/BTA0/BCA0 tables + binding.
local res = assert(CoasterView.load(field), "a/1/0/7 loads cleanly from IRBO")
for _, id in ipairs({0, 2, 19, 20, 21, 22}) do
  T.check(res.bmd[id] ~= nil, "BMD0 " .. id .. " decoded")
end
for _, id in ipairs({1, 3, 4, 5, 6, 7, 8, 9, 10, 23, 24, 25, 26, 27, 28, 29, 30}) do
  T.check(res.bta[id] ~= nil, "BTA0 " .. id .. " decoded")
end
for id = 11, 18 do
  T.check(res.bca[id] ~= nil, "BCA0 " .. id .. " decoded")
end
T.check(type(field.coasterAnimDone) == "function", "coasterAnimDone bound when visuals load")

-- 2. At rest returns platform height (32) with zero lift.
local p = {map = "zone:63", name = "A", x = 14, y = 39, dir = "up", stage = 5, flags = {}, vars = {},
  services = {visited = {}, claimed = {}, care = {}, objects = {},
    coaster = {switches = {0, 0, 0, 0}, trainers = {false, false}}}}
local fx, fy, fh, fl = CoasterView.frame(field, p, 14, 39, 0)
T.eq(fx, 14, "rest x")
T.eq(fy, 39, "rest y")
T.eq(fh, 32, "rest floor height")
T.eq(fl, 0, "rest lift 0")

-- 3. Mid-ride tracks real BCA0 3D coordinates between start & end stations.
local plan = assert(Coaster.route(field, p))
field.coasterRide = {
  track = plan.track, from = plan.from, to = plan.to, looped = false,
  waypoints = plan.waypoints, start = 10, elapsed = 0, duration = 1.0,
}
local rx0, ry0, rh0, rl0 = CoasterView.frame(field, p, 14, 39, 10.0)
local rxM, ryM, rhM, rlM = CoasterView.frame(field, p, 14, 39, 10.5)
local rx1, ry1, rh1, rl1 = CoasterView.frame(field, p, 14, 39, 11.0)
T.eq(rl0, 10, "hero seated in car at start")
T.eq(rlM, 10, "hero seated in car mid-ride")
T.check(math.abs(rx0 - 14) < 0.2 and math.abs(ry0 - 37) < 0.2, "start aligns with station 0 car stop")
T.check(math.abs(rx1 - 22) < 0.2 and math.abs(ry1 - 37) < 0.2, "end aligns with station 1 car stop")
T.check(rxM ~= rx0 or ryM ~= ry0 or rhM ~= rh0, "mid-ride advances along real BCA0 curve")
field.coasterRide = nil

-- 4. Paired switch completion signals (index+4 pad, index+8 arch) unlock ONLY after BOTH finish!
local g = {
  time = 0, mode = "field", cart = cart, field = field, text = Text.new(cart), player = p,
  audio = {effect = function() end, stopEffect = function() end, effectPlaying = function() return false end},
  say = function(self) self.mode = "dialogue"; coroutine.yield() end,
  music = function() end,
}
function g:resume(answer)
  local ok, err = coroutine.resume(self.script, answer)
  assert(ok, err)
  if coroutine.status(self.script) == "dead" then self.script = nil; self.mode = "field" end
end
local trig = assert(field:triggerAt(p, 29, 33))
local swOk, swErr
g.script = coroutine.create(function() swOk, swErr = Script.run(g, z, trig.script, trig) end)
g:resume()
CoasterView.stepSwitch(field, g.time)
T.check(field.coasterSwitch ~= nil, "0x180 waits for paired visual signals")
T.eq(Coaster.switchState(p, 0), 0, "not toggled at t=0")
T.eq(Coaster.saveAllowed(g), false, "save locked during visual switch")

-- Step 1..5 ticks: neither channel done yet (pad=6 ticks, arch=12 ticks).
for tick = 1, 5 do
  g.time = tick / 60
  CoasterView.stepSwitch(field, g.time)
  Scenes.update(g, 1 / 60, false)
  T.check(field.coasterSwitch ~= nil, "still locked at tick " .. tick)
  T.eq(Coaster.switchState(p, 0), 0, "no premature toggle at tick " .. tick)
end

-- Tick 6: channel 4 (pad) done, channel 8 (arch) NOT done -> MUST stay locked!
g.time = 6 / 60
CoasterView.stepSwitch(field, g.time)
T.eq(field.coasterAnimDone(4), true, "channel index+4 (pad) completes at tick 6")
T.eq(field.coasterAnimDone(8), false, "channel index+8 (arch) still running at tick 6")
Scenes.update(g, 1 / 60, false)
T.check(field.coasterSwitch ~= nil, "still locked when only pad channel finished")
T.eq(Coaster.switchState(p, 0), 0, "no premature unlock on pad alone")

-- Skip attempts cannot bypass switch timing!
Scenes.update(g, 1 / 60, true)
T.check(field.coasterSwitch ~= nil, "skip=true cannot unlock switch")

-- Tick 12: channel 8 (arch) finishes -> toggles ONCE and restores controls/saving!
g.time = 12 / 60
CoasterView.stepSwitch(field, g.time)
T.eq(field.coasterAnimDone(8), true, "channel index+8 (arch) completes at tick 12")
Scenes.update(g, 1 / 60, false)
for _ = 1, 10 do if not g.script then break end; g:resume() end
T.check(swOk, swErr or "paired visual switch completed cleanly")
T.eq(Coaster.switchState(p, 0), 1, "switch toggled once after both channels finished")
T.eq(field.coasterSwitch, nil, "pending switch cleared")
T.eq(Coaster.saveAllowed(g), true, "saving restored")

-- 5. Older-cache fallback (missing a/1/0/7) leaves coasterAnimDone nil & timing unchanged!
local oldCart = {
  archive = function(_, pth)
    if pth == "a/1/0/7" then error("missing archive a/1/0/7") end
    return cart:archive(pth)
  end,
  member = function(_, pth, idx)
    if pth == "a/1/0/7" then error("missing archive a/1/0/7") end
    return cart:member(pth, idx)
  end,
}
local oldField = Field.new(oldCart)
local oldRes, oldErr = CoasterView.load(oldField)
T.eq(oldRes, nil, "missing a/1/0/7 returns nil safely")
T.eq(oldErr, "Missing or damaged coaster data. Please re-import Black.", "matches importer re-import message")
T.eq(oldField.coasterAnimDone, nil, "coasterAnimDone not attached on missing visuals")
-- Fallback frame still uses Coaster.ridePose without crashing.
oldField.coasterRide = {
  track = 0, from = plan.from, to = plan.to, looped = false,
  waypoints = plan.waypoints, start = 0, elapsed = 0, duration = 1.0,
}
local bx, by, bh, bl = CoasterView.frame(oldField, p, 14, 39, 0.5)
T.check(bx ~= 14 or by ~= 39, "fallback ridePose still moves camera/hero")
T.eq(bl, 10, "fallback hero lift")
oldField.coasterRide = nil

T.finish("Black coaster view")
