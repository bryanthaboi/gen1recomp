local function object(id)
  return { localId = id, cellX = 1, cellY = 1, def = {}, sprite = "npc" }
end

local npc, ghost = object(1), object(2)
local mapDef = { midLayout = { width = 16, height = 16 } }
local neighbor = { id = "neighbor", ox = 1, oy = 0, def = mapDef }
package.loaded["src.core.game3.map"] = { world = { neighbor } }
package.loaded["src.core.game3.objects"] = {
  hasMap = function() return true end,
  forDraw = function() return { npc } end,
  walkPhase = function() return 0 end,
  fadeAlpha = function() return 1 end,
}
package.loaded["src.core.game3.ghosts"] = { forDraw = function() return { ghost } end }
package.loaded["src.core.game3.player"] = { isVisible = function() return false end }
package.loaded["src.core.game3.field_effects"] = {}
package.loaded["src.core.game3.ow_sprites"] = {}
package.loaded["src.world.game3.Follower"] = {}

local FieldView = require("src.core.game3.field_view")
local collectActors
for i = 1, math.huge do
  local name, value = debug.getupvalue(FieldView.draw, i)
  if not name then break end
  if name == "collectGame3Actors" then collectActors = value; break end
end
assert(collectActors)

local function draw()
  local under, over = collectActors({}, {}, 0, 0, 0, 0, "down")
  assert(#under + #over == 2)
end

draw()
local prior = setmetatable({ npc, ghost }, { __mode = "v" })
npc, ghost = object(1), object(2)
draw()
collectgarbage("collect")
collectgarbage("collect")
assert(prior[1] == nil and prior[2] == nil, "draw retained removed event objects")
draw()
print("PASS 3160 removed active and neighbor event objects are collected after draw")
