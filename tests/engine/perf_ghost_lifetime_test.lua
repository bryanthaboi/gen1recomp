local G = require("src.core.game3.ghosts")
local map, def = {}, {}
local ticks, ctx = 0
package.loaded["src.core.game3.map"] = map
package.loaded["src.core.game3.objects"] = {
  tickPool = function(_, _, c) ticks, ctx = ticks + 1, c end,
  playerBlocks = function(x, y) return x == 7 and y == 9 end,
}
package.loaded["src.core.game3.collision"] = {
  directionallyImpassableOn = function(d, _, _, _, _, dir) return d == def and dir == "up" end,
}
local weak = setmetatable({}, {__mode="v"})
local function churn()
  for i=1,1000 do
    map.world = {{id=1, def=def}}
    G._pools[1] = {}
    weak[i], weak[i+1000] = map.world[1], G._pools[1]
    G.update()
  end
end
churn()
map.world, ctx = {}, nil
G.clear()
collectgarbage()
collectgarbage()
local n = 0
for _ in pairs(weak) do n = n + 1 end
assert(ticks == 1000)
assert(n == 0, "retained entries and pools " .. n)
local entry = {id=1, def=def}
map.world, G._pools[1] = {entry}, {}
local function tick()
  local last = ctx
  G.update()
  return last ~= ctx
end
assert(tick() and not tick())
entry.ox, entry.oy = 6, 8
assert(tick() and ctx.blocks(1,1))
def.midLayout = {width=5, height=5, collAt=function() return 0 end}
assert(tick() and ctx.canEnter(2,2) and not ctx.canEnter(2,2,2,3,"up"))
local npc = {visible=true, moving=true, targetX=3, targetY=4}
G._pools[1] = {order={1}, byId={npc}}
assert(tick() and ctx.blocks(3,4) and not ctx.blocks(3,4,1))
npc.targetX = 4
assert(not ctx.blocks(3,4) and ctx.blocks(4,4))
