-- The Apricorn trees: one kind each, one Apricorn a day. Without it a tree
-- stands bare (ApricornTreeObject_Update). Reference: apricorn_tree_sys.c and
-- apricorn_tree_anim.c.
local Actors = require("src.core.game4.Actors")
local Trees = {}
-- SPRITE_BONGURI, bare, and the seven with an Apricorn after it. The Apricorns
-- themselves are SPRITE_BONMI_R and on. SPRITE_SHAKEHERO and its heroine.
local bare, fruit, shaker, shakeress = 262, 270, 423, 424
Trees.bare = bare
-- SEQ_SE_GS_KI_YURERU and SEQ_SE_GS_FW255E.
local RUSTLE, POP = 2303, 2277
-- sTreeApricorns, one color for each tree from Route 1 to Azalea Town: Red,
-- Yellow, Blue, Green, Pink, White and Black, as the Apricorn Box counts.
local colors = {6,4,1,3,2,3,3,4,6,4,6,3,2,0,2,6,5,3,4,3,1,6,0,3,3,1,2,5,0,1,5}
-- How far the Apricorn rises in each tick of its jump.
local jump = {4,3,3,2,2,1,1,0,0,-1,-2,-3,-4,-5,-6,-7}
local towards = {up={0,1}, down={0,-1}, left={1,0}, right={-1,0}}
local rate = 30

-- The tree's zone_event parameter is its number in the table.
function Trees.color(object)
  return assert(colors[object.param0+1], "Unknown Apricorn tree "..tostring(object.param0))
end

local function key(map,object) return map..":"..object.id end
local function today(p) return p.day or os.date("%Y%m%d") end
function Trees.picked(p,map,object) return p.trees ~= nil and p.trees[key(map,object)] == today(p) end
function Trees.pick(p,map,object)
  p.trees = p.trees or {}
  p.trees[key(map,object)] = today(p)
end

function Trees.sprite(p,map,object)
  if not colors[object.param0+1] or Trees.picked(p or {},map,object) then return bare end
  return bare + 1 + Trees.color(object)
end

-- The player shakes a tree and the Apricorn jumps out of it, in ticks of the
-- field. wait lets one pass.
local function scene(game,tree,wait)
  local p, world = game.player, game.world
  local before = world.pose
  world.pose = {sprite=p.sprite == Actors.female and shakeress or shaker, tick=0}
  for tick = 1, 25 do
    wait()
    world.pose.tick = tick
  end
  world.pose = before
  wait()
  game:effect(RUSTLE)
  tree.frame = 1
  for tick = 0, 31 do
    tree.runTick = tick
    wait()
  end
  tree.frame, tree.runTick = nil, nil
  Trees.pick(p,p.map,tree)
  for _ = 1, 4 do wait() end
  -- It comes from the tile in front of the player.
  local color, by = Trees.color(tree), towards[p.dir]
  local x, z = p.x - by[1], p.z - by[2]
  local fallen = {id="apricorn", sprite=fruit+color, movement=0, type=0, flag=0, script=0, hidden=true, dir="down",
    x=x, z=z, floor=tree.floor, y=world:height(p.map,x,z,tree.floor)+12, shiftX=0, shiftZ=0,
    home={x=x,z=z,dir="down",rangeX=-1,rangeZ=-1}}
  local objects = world:allObjects(p.map)
  objects[#objects+1] = fallen
  tree.frame = 2
  for tick = 0, 7 do
    tree.runTick = tick
    wait()
  end
  fallen.hidden = false
  game:effect(POP)
  for i, rise in ipairs(jump) do
    tree.runTick = 7 + i
    fallen.y = fallen.y + rise
    fallen.shiftX, fallen.shiftZ = fallen.shiftX + by[1], fallen.shiftZ + by[2]
    wait()
  end
  for i = #objects, 1, -1 do if objects[i] == fallen then table.remove(objects,i) end end
  tree.frame, tree.runTick = nil, nil
end

-- A task for the script that shook it.
function Trees.shake(game,tree)
  local time, script = 0, coroutine.create(scene)
  return {update=function(_,dt)
    time = time + dt*rate
    while time >= 1 and coroutine.status(script) ~= "dead" do
      time = time - 1
      local ok, err = coroutine.resume(script,game,tree,coroutine.yield)
      if not ok then error(debug.traceback(script,err),0) end
    end
    return coroutine.status(script) == "dead"
  end}
end

return Trees
