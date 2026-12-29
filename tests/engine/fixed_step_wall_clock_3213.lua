package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check = T.check
local FixedStep = require("src.core.FixedStep")

local STEP = FixedStep.STEP
local ticks, frame

local function start(hz)
  FixedStep.refreshPeriod = 1 / hz
  ticks, frame = 0, 0
  FixedStep:init(function() ticks = ticks + 1 end)
end

local function run(cadence, seconds, speed)
  local wall, before, idle, longest = 0, ticks, 0, 0
  while wall < seconds do
    frame = frame + 1
    local dt = cadence[frame % #cadence + 1] / 1000
    wall = wall + dt
    FixedStep.maxAccum = FixedStep.catchupLimit(speed, dt)
    local had = ticks
    FixedStep:update(dt, speed)
    idle = ticks == had and idle + dt or 0
    longest = math.max(longest, idle)
  end
  return (ticks - before) * STEP, wall * speed, longest
end

local function holds(label, cadence, seconds, speed)
  local simulated, expected, longest = run(cadence, seconds, speed)
  check(math.abs(simulated - expected) <= STEP * 2 * speed,
    ("%s: %.3fs simulated for %.3fs"):format(label, simulated, expected))
  check(longest <= STEP * 2, ("%s: longest stall %.3fs"):format(label, longest))
  check(math.abs(FixedStep.timeDebt or math.huge) < STEP,
    ("%s: under one step is owed"):format(label))
end

local FAST, SLOW = { 6.58, 14.94 }, { 9.8, 10.4, 9.6 }

start(120)
holds("frames that snap long", FAST, 12, 1)
start(120)
holds("frames that snap short", SLOW, 12, 1)
start(60)
holds("60Hz jitter", { 14.1, 19.3 }, 12, 1)

start(120)
for _, speed in ipairs({ 2, 1, 4, 1, 10, 1 }) do
  holds(("game speed %dx"):format(speed), FAST, 6, speed)
end

start(120)
run(FAST, 1, 1)
FixedStep:discardCatchup()
check(FixedStep.timeDebt == 0, "a discarded catch-up owes nothing")

FixedStep.refreshPeriod = nil
FixedStep.maxAccum = FixedStep.MAX_ACCUM
FixedStep:init(nil)

T.finish("fixed step wall clock (#3213)")
