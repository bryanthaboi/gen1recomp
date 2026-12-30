-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/terrain_test.lua
-- Floors over each other, cliffs and the edges that railings close.
local S = require("tests.harness").suite("HeartGold terrain")
local Terrain = require("src.core.game4.field.Terrain")

local function plate(left, top, right, bottom, height, slope)
  return {left=left, top=top, right=right, bottom=bottom, nx=slope or 0, ny=1, nz=0, d=-height}
end
local ground = Terrain.new({plate(-256,-256,0,256,0), plate(-64,-16,0,16,52), plate(0,-256,64,256,0,-0.5)})
S.eq(ground:height(-8,8,0), 0, "under a bridge")
S.eq(ground:height(-8,8,52), 52, "on the bridge")
S.eq(ground:height(-8,8,25), 0, "closer to the ground")
S.eq(ground:height(-8,8,27), 52, "closer to the bridge")
S.eq(ground:height(-100,8,52), 0, "a single floor counts from any height")
S.eq(ground:height(32,8,0), 16, "halfway up a slope")
S.eq(ground:height(0,100,0), 0, "plates include their edges")
S.eq(ground:height(200,200,30), 0, "no plate")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local World = require("src.core.game4.World")
  local w = World.new(cart)
  w:setPlayer({flags={}, vars={}, taken={}, fieldVersion=2, starter=152, dex=true, eggReturned=true, towerCleared=true})
  local GYM = 137
  local function go(x, z, y, ...)
    local s = {x=x, z=z, y=y}
    for _, dir in ipairs({...}) do
      local n = w:step(GYM, s.x, s.z, dir, true, nil, {y=s.y, travel="foot"})
      if not n then return ("%d,%d@%.0f blocked %s"):format(s.x, s.z, s.y, dir) end
      s = n
    end
    return ("%d,%d@%.0f"):format(s.x, s.z, s.y)
  end

  -- Goldenrod Gym: the paths under the bridges run north to south, the
  -- bridges east to west, 52 units higher.
  for _, b in ipairs({{13,10}, {19,11}, {22,22}}) do
    local x, z = b[1], b[2]
    local name = "bridge at "..x..","..z.." "
    S.eq(go(x,z-1,0,"down","down"), ("%d,%d@0"):format(x,z+1), name.."under, southwards")
    S.eq(go(x,z+1,0,"up","up"), ("%d,%d@0"):format(x,z-1), name.."under, northwards")
    S.eq(go(x-1,z,52,"right","right"), ("%d,%d@52"):format(x+1,z), name.."over, eastwards")
    S.eq(go(x+1,z,52,"left","left"), ("%d,%d@52"):format(x-1,z), name.."over, westwards")
    S.eq(go(x,z,52,"up"), ("%d,%d@52 blocked up"):format(x,z), name.."no jumping off")
    S.eq(go(x,z,52,"down"), ("%d,%d@52 blocked down"):format(x,z), name.."no jumping off to the south")
    S.eq(go(x,z,0,"left"), ("%d,%d@0 blocked left"):format(x,z), name.."no climbing up")
    S.eq(go(x,z,0,"right"), ("%d,%d@0 blocked right"):format(x,z), name.."no climbing up from the west")
    for _, y in ipairs({0, 52}) do
      S.check(w:canStand(GYM,x,z,nil,{y=y}), name.."continue at height "..y)
      S.eq(math.floor(w:height(GYM,x,z,y)+0.5), y, name.."stays at height "..y)
    end
    S.eq(w:canStand(GYM,x,z,nil,{y=26}), false, name.."no floor halfway")
    S.eq(math.floor(w:height(GYM,x,z)+0.5), 0, name.."arrivals start from the bottom")
  end

  -- Someone on the bridge isn't in the way of the path below it.
  local girl = w:object(GYM,4)
  girl.x, girl.z, girl.floor = 13, 10, 52
  S.eq(go(13,9,0,"down","down"), "13,11@0", "walk under a trainer")
  S.eq(go(12,10,52,"right"), "12,10@52 blocked right", "a trainer on the bridge blocks it")
  S.check(w:canStand(GYM,13,10,nil,{y=0}) and not w:canStand(GYM,13,10,nil,{y=52}), "save below a trainer")
  S.check(w:level(GYM,girl,52) and not w:level(GYM,girl,0) and w:level(GYM,girl), "who is on this floor")
  S.eq(w:canStand(GYM,13,10), false, "without a height, people always block")
  girl.floor = 0
  S.eq(go(13,9,0,"down"), "13,9@0 blocked down", "a trainer on the path blocks it")
  S.eq(go(12,10,52,"right","right"), "14,10@52", "walk over a trainer")
  w:resetObjects(GYM)

  -- Every closed edge in the Gym, from both sides. pokeheartgold's
  -- metatile_behavior.c names them; the list is from the floor plan.
  local rails = {
    {5,11,"left"}, {23,11,"down"}, {25,11,"right"}, {25,13,"down"}, {3,16,"left"}, {5,16,"down"},
    {3,18,"down"}, {6,19,"left"}, {7,21,"left"}, {24,22,"left"}, {9,23,"left"}, {10,23,"down"},
    {9,24,"left"}, {9,25,"left"},
  }
  local delta = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
  local back = {up="down", down="up", left="right", right="left"}
  local found = 0
  for z = 0, 31 do for x = 0, 31 do
    local kind = (w:tile(GYM,x,z) or 0)
    if kind < 0x8000 and kind%256 >= 48 and kind%256 <= 55 then found = found + 1 end
  end end
  S.eq(found, #rails, "every railing is on the list")
  for _, r in ipairs(rails) do
    local x, z, dir = unpack(r)
    local d = delta[dir]
    S.eq(w:step(GYM,x,z,dir,true), nil, ("closed edge %d,%d %s"):format(x,z,dir))
    S.eq(w:step(GYM,x+d[1],z+d[2],back[dir],true), nil, ("closed edge into %d,%d from the %s"):format(x,z,dir))
  end

  -- Warps start on the lowest floor and tell the height.
  S.eq(w:step(76,366,335,"up",true,nil,{y=0}).y, 0, "into the Gym")
  S.eq(w:step(76,366,335,"up",true).y, nil, "no height without a state")

  -- A Bicycle stops at very tall grass, from every side it can be entered.
  local stopped = 0
  for z = 0, 95 do for x = 0, 95 do
    for dir, d in pairs(delta) do
      local walked = (w:tile(96,x,z) or 0x8000) < 0x8000 and w:step(96,x,z,dir,true,nil,{y=0})
      if walked and walked.map == 96 and not walked.warp then
        local tall = w:tile(96,walked.x,walked.z)%256 == 3
        local ridden = w:step(96,x,z,dir,true,nil,{y=0,travel="bike"})
        if tall and ridden or not tall and not ridden then
          S.check(false, ("bicycle in the park at %d,%d %s"):format(x,z,dir))
        elseif tall then stopped = stopped + 1 end
      end
    end
  end end
  S.check(stopped > 387, "very tall grass keeps the Bicycle out ("..stopped.." edges)")

  -- Surfing on Ecruteak's pond: on from the bank, about the water, and off.
  local surf = {y=40,travel="surf"}
  local on = w:canSurf(78,395,154,"right",48)
  S.check(on and on.x == 396 and on.y == 40, "the pond can be surfed from its bank")
  S.eq(w:canSurf(78,395,154,"left",48), nil, "but not dry land")
  S.eq(w:step(78,395,154,"right",true,nil,{y=48}), nil, "nobody walks onto the water")
  local out = w:step(78,396,154,"right",true,nil,surf)
  S.check(out and out.x == 397 and not out.land and out.y == 40, "over the water")
  local off = w:step(78,396,154,"left",true,nil,surf)
  S.check(off and off.land and off.x == 395 and off.y == 48, "back onto the bank")
  S.check(w:canStand(78,396,154,nil,surf) and not w:canStand(78,396,154,nil,{y=40})
    and not w:canStand(78,396,154), "only a surfer can be saved on the water")
  S.check(not w:canStand(78,395,154,nil,{y=48,travel="surf"}), "and only there")
  -- All water on the way so far, tile by tile. It never leads off the open maps.
  local edges, stray, landed = 0, 0, 0
  local queue, seen = {{78,396,154}}, {}
  for _, start in ipairs({{73,471,232,"right"},{36,467,356,"right"},{38,356,405,"down"},{67,571,389,"up"},{99,9,43,"down"},{117,14,24,"down"},{177,21,20,"down"}}) do
    local map, x, z, dir = unpack(start)
    local step = w:canSurf(map,x,z,dir,w:height(map,x,z,0))
    S.check(step, "surf from map "..map)
    queue[#queue+1] = {map,step.x,step.z,step.y}
  end
  while #queue > 0 do
    local at = table.remove(queue)
    local id = at[1].."/"..at[2].."/"..at[3]
    if not seen[id] then
      seen[id] = true
      for dir in pairs(delta) do
        local step = w:step(at[1],at[2],at[3],dir,true,nil,{y=at[4],travel="surf"})
        if step and step.land then
          landed = landed + 1
          if not w:canStand(step.map,step.x,step.z,nil,{y=step.y}) then stray = stray + 1 end
        elseif step then
          edges = edges + 1
          if step.warp or not w:canStand(step.map,step.x,step.z,nil,{y=step.y,travel="surf"}) then stray = stray + 1 end
          queue[#queue+1] = {step.map,step.x,step.z,step.y}
        end
      end
    end
  end
  S.check(edges > 3000 and landed > 150 and stray == 0, ("every step on the water is safe (%d, %d ashore, %d not)"):format(edges,landed,stray))
  -- Wild Pokémon in the water need a surfing player.
  local random = w.random
  w.random = function() return 1 end
  S.eq(w:encounter(73,476,232,12,{}), nil, "no wild Pokémon from the water on foot")
  S.check(w:encounter(36,468,356,12,{surf=true}), "wild Pokémon in the water while surfing")
  S.check(w:encounter(36,474,293,12,{}), "wild Pokémon in tall grass on foot")
  S.eq(w:encounter(36,474,293,12,{surf=true}), nil, "none from tall grass while surfing")
  w.random = random
end
S.finish()
