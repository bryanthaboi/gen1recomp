-- Key bar per generation, HOME with confirm, and notify() feedback.
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local TC = require("src.core.TouchControls")

love.window = love.window or {}
love.window.getSafeArea = function() return 0, 0, 380, 720 end
love.graphics.getDimensions = function() return 380, 720 end

local clock = 100
love.timer = love.timer or {}
love.timer.getTime = function() return clock end

local function labels()
  local out = {}
  for _, ctl in ipairs(TC:hotbarItems()) do out[#out + 1] = ctl.label end
  return table.concat(out, " ")
end

TC:init()
TC:applyOptions({ touchControls = { enabled = true }, generation = 1 })
eq(labels(), "SAVE LOAD SPEED COLOR TILT ZOOM HOME", "Gen 1 keeps COLOR")

TC:applyOptions({ touchControls = { enabled = true }, generation = 3 })
eq(labels(), "SAVE LOAD SPEED TILT ZOOM HOME", "Gen 3 drops the dead COLOR cell")

-- HOME: first tap arms, second within the window quits
local quits = 0
love.event = love.event or {}
local origQuit = love.event.quit
love.event.quit = function() quits = quits + 1 end

local home
for _, ctl in ipairs(TC:hotbarItems()) do
  if ctl.baseLabel == "HOME" then home = ctl end
end
check(home ~= nil, "HOME cell exists")

TC:_armOrQuit(home)
eq(quits, 0, "first tap does not quit")
eq(home.label, "SURE?", "first tap relabels the cell")
check(TC.notice ~= nil, "first tap explains itself")

clock = clock + 1
TC:_armOrQuit(home)
eq(quits, 1, "second tap inside the window quits")
eq(home.label, "HOME", "label restored")

-- a late second tap only re-arms
TC:_armOrQuit(home)
clock = clock + 10
TC:_armOrQuit(home)
eq(quits, 1, "a tap after the window re-arms instead of quitting")

-- notify() clears after its hold
TC:notify("SAVED")
eq(TC.notice and TC.notice.text, "SAVED", "notice stored")
TC:notify(nil)
eq(TC.notice, nil, "notify(nil) clears")

love.event.quit = origQuit
TC:init()
T.finish("touch_hotbar_per_gen_home")
