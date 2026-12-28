-- Key bar cells per generation, and notify() feedback.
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
eq(labels(), "SAVE LOAD SPEED COLOR TILT ZOOM", "Gen 1 keeps COLOR")

TC:applyOptions({ touchControls = { enabled = true }, generation = 2 })
eq(labels(), "SAVE LOAD SPEED COLOR TILT ZOOM", "Gen 2 keeps COLOR")

TC:applyOptions({ touchControls = { enabled = true }, generation = 3 })
eq(labels(), "SAVE LOAD SPEED TILT ZOOM", "Gen 3 drops the dead COLOR cell")

TC:applyOptions({ touchControls = { enabled = true }, generation = 1 })
eq(labels(), "SAVE LOAD SPEED COLOR TILT ZOOM", "switching back rebuilds the cells")

TC:notify("SAVED")
eq(TC.notice and TC.notice.text, "SAVED", "notice stored")
eq(TC.notice and TC.notice.at, 100, "notice stamped with the current time")
TC:notify(nil)
eq(TC.notice, nil, "notify(nil) clears")

TC:init()
T.finish("touch_hotbar_per_gen_notice")
