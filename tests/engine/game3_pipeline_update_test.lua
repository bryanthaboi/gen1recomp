local T = require("tests.harness")
love = require("tests.love_stub")

local Game3 = require("src.core.Game3")
local calls = {}
package.loaded["src.render.Tilt"] = { update = function() calls[#calls + 1] = "tilt" end }
package.loaded["src.render.Pipelines"] = { update = function(dt) calls[#calls + 1] = dt end }
package.loaded["src.core.DiscordPresence"] = { update = function() calls[#calls + 1] = "discord" end }
require("src.core.FixedStep").update = function() end
require("src.core.game3.warm").step = function() end

for _, phase in ipairs({ "boot", "field" }) do
  calls = {}
  local game = setmetatable({ phase = phase, logicSpeed = function() return 1 end }, Game3)
  game:update(0.01)
  T.eq(table.concat(calls, ","), "tilt,0.01,discord", phase .. " ticks pipelines once with frame dt")
end
T.finish()
