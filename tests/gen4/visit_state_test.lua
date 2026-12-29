local T=require("tests.harness").suite("HeartGold visit state on Continue")
local World=require("src.core.game4.World")
local Stage=require("src.core.game4.field.Stage")
local Common=require("src.core.game4.field.ops.Common")
local Save=require("src.core.SaveSerializer")

-- One person and two doors in a synthetic zone event record.
local function words(...)
  local out={}
  for i=1,select("#",...) do
    local v=select(i,...)
    out[i]=string.char(v%256,math.floor(v/256))
  end
  return table.concat(out)
end
local bytes=words(0,0,1,0, 8,1,0,0,0,0,1,0,0,0,0,0,5,4,0,0,
  2,0, 2,4,82,0,0,0, 3,6,83,1,0,0)
local w=World.new({member=function(_,path)
  assert(path=="a/0/3/2")
  return bytes
end})
local map=81
local script={p={map=map},game={world=w}}
function script:get(n) return n end
function script:actor(id) return w:object(map,id) end
local function continued(state)
  local p=assert(Save.decode(Save.encode({actors=state})))
  w:resetObjects(map)
  w:restore(map,p.actors)
  return w:object(map,8),w:warps(map)[2]
end

local original=w:snapshot(map)
T.eq(original.warps,nil,"a visit with no moved doors needs no warp state")
Stage.command(script,375,8)
Common.ops[342].run(script,1,0,9)
local saved=w:snapshot(map)
Stage.command(script,374,8)
Common.ops[342].run(script,1,6,6)
for _=1,2 do
  local actor,door=continued(saved)
  T.check(actor.unseen and not actor.hidden,"an invisible actor still occupies its tile")
  T.same({door.x,door.z,door.map,door.anchor},{0,9,83,1},"only the second door moved")
  T.eq(w:warps(map)[1].x,2,"first door unchanged")
  saved=w:snapshot(map)
end
Stage.command(script,374,8)
T.eq(continued(w:snapshot(map)).unseen,nil,"showing the actor persists too")
local actor,door=continued(original)
T.eq(actor.unseen,nil,"legacy snapshots still load")
T.same({door.x,door.z},{3,6},"a fresh visit uses the map coordinates")
original["8"].unseen="bad"
for _,pos in ipairs({{x=-1,z=1},{x=1.5,z=1},{x=1,z=65536},{x=1},false}) do
  original.warps={["1"]=pos,["2"]={x=9,z=4}}
  actor,door=continued(original)
  T.eq(actor.unseen,nil,"ignore an invalid visibility value")
  T.same({door.x,door.z,#w:warps(map)},{3,6,2},"ignore malformed moves and unknown doors")
end
T.finish()
