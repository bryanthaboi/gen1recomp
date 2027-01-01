-- Black and White: every kind of ledge can be jumped one way (issue 3283).
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness").suite("Black ledge jumps")
local Field = require("src.core.game5.Field")
local field = setmetatable({},Field)
local landing = "floor"
local ledge
function field:attribute(_,x,y) return x==5 and y==5 and ledge or 4 end
function field:tile(_,x,y) return x==5 and y==5 and "wall" or landing end
function field:objectAt() end
local steps = {right={1,0,114},left={-1,0,115},up={0,-1,116},down={0,1,117}}
for dir,step in pairs(steps) do
  ledge = step[3]
  for other,d in pairs(steps) do
    local p = {map="zone:319",x=5-d[1],y=5-d[2],dir=other}
    local kind,x,y = field:ledge(p,5,5)
    if other==dir then
      T.eq(kind,"floor","jumps "..dir)
      T.eq(x..","..y,(5+d[1])..","..(5+d[2]),"lands behind the ledge, "..dir)
    else T.eq(kind,nil,"no jump "..other.." over a ledge that leads "..dir) end
  end
  landing = "wall"
  T.eq(field:ledge({map="zone:423",x=5-step[1],y=5-step[2]},5,5),nil,"no jump into a wall, "..dir)
  landing = "floor"
end
T.finish()
