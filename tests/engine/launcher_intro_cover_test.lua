package.path = "./?.lua;./?/init.lua;" .. package.path
local W, H = 390, 844
love = love or {}
love.graphics = love.graphics or {}
love.graphics.getDimensions = function() return W, H end

local LauncherIntro = require("src.import.LauncherIntro")
local passed, failed = 0, 0
local function check(name, got, want)
  if got == want then passed = passed + 1
  else failed = failed + 1; print(("FAIL %s: got %s, want %s"):format(name, tostring(got), tostring(want))) end
end

local intro = setmetatable({ elapsed = 0, drawnW = W, drawnH = H }, LauncherIntro)
check("launcher draws on the first frames", intro:covers(), false)
intro.elapsed = 2.5
check("launcher is skipped while hidden", intro:covers(), true)
W, H = 844, 390
check("launcher lays out again after a turn", intro:covers(), false)
intro.drawnW, intro.drawnH = W, H
check("hidden again once redrawn", intro:covers(), true)
intro.elapsed = 5.3
check("launcher is back before the fade", intro:covers(), false)
intro.elapsed = 6.0
check("launcher draws during the fade", intro:covers(), false)

local played, tell = true, 1.0
intro.elapsed, intro.started, intro.skipped, intro.volume = 0.2, true, nil, 1
intro.scene = { update = function() end }
intro.source = { isPlaying = function() return played end, tell = function() return tell end, setVolume = function() end }
intro:update(1 / 60)
check("a slow start catches up with the sound", intro.elapsed, 1.0)
tell = 1.05
intro:update(1 / 60)
check("small drift is left alone", math.abs(intro.elapsed - (1 + 1 / 60)) < 1e-9, true)

print(("launcher_intro_cover: %d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
