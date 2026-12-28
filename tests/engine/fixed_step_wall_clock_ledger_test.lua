-- issue #3213: snapping / smoothing a frame's dt against the refresh
-- period is a scheduling decision, not a license to invent or drop elapsed
-- time.  Feed a 120Hz panel an uneven cadence and compare simulated time
-- against wall time; the paced accumulator has to stay within one logic step.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check = T.check
local FixedStep = require("src.core.FixedStep")

local STEP = FixedStep.STEP

local function cadence(seq, duration)
  local ticks, wall, frames = 0, 0, 0
  FixedStep.refreshPeriod = 1 / 120
  FixedStep.maxAccum = FixedStep.MAX_ACCUM
  FixedStep:init(function() ticks = ticks + 1 end)
  while wall < duration do
    local dt = seq[frames % #seq + 1] / 1000
    wall = wall + dt
    frames = frames + 1
    FixedStep.maxAccum = FixedStep.catchupLimit(1, dt)
    FixedStep:update(dt, 1)
  end
  FixedStep.refreshPeriod = nil
  FixedStep.maxAccum = FixedStep.MAX_ACCUM
  return ticks, wall, frames
end

local ticks, wall, frames = cadence({ 6.58, 14.94 }, 12)
local simulated = ticks * STEP

check(math.abs(wall - 12) < 0.02,
  ("uneven 120Hz cadence covers 12s of wall time (got %.6fs in %d frames)")
    :format(wall, frames))
check(math.abs(simulated - wall) <= STEP,
  ("simulation stays within one logic step of wall time (%.6fs vs %.6fs)")
    :format(simulated, wall))
check(math.abs(ticks - 720) <= 1,
  ("12 seconds at 1x costs 720 logic steps (got %d)"):format(ticks))
check(math.abs(FixedStep.timeDebt or 0) <= STEP,
  "unpaid wall-clock debt stays below one logic step")

-- A change of reported refresh period must not bank time either.
FixedStep.refreshPeriod = 1 / 90
FixedStep:init(function() end)
for _ = 1, 180 do
  FixedStep.refreshPeriod = (1 / 90) * (1 + (math.random() - 0.5) * 1e-9)
  FixedStep:update(1 / 90, 1)
end
FixedStep.refreshPeriod = nil
check(math.abs(FixedStep.timeDebt or 0) <= STEP,
  "re-phasing leaves no accumulated wall-clock debt")

T.finish("fixed step wall clock ledger")
