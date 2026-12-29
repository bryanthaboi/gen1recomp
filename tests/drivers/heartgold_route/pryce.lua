-- Phases: iceblocks glacier
-- Mahogany Gym: the blocks of ice in its first two rooms, then the Leader's
-- room and Pryce. Starts anywhere the walker can reach Mahogany Town from,
-- once the hideout is cleared and nobody stands before the Gym any more. Ends
-- in Mahogany's Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local solve=require("tests.drivers.heartgold_route.iceroom")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART=246,79
local FIRST,SECOND,LEADER=397,396,140
local PRYCE,TM07=32,334

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function blocks()
    local list={}
    for _,o in ipairs(game.world:allObjects(p.map)) do
      if o.sprite==406 then list[#list+1]=o.x..","..o.z..o.dir end
    end
    return table.concat(list," ")
  end
  -- To a place in the room the player is in. The way is looked up again before
  -- every key, since the people here walk up to the player and stay there.
  local function cross(x,z)
    local map,way,waited=p.map,"",0
    P.tend()
    while not P.at(map,x,z) do
      assert(p.map==map and #way<80,"Lost on the ice of map "..map.." after "..way)
      local keys=solve(game.world,p,function(a,b) return a==x and b==z end)
      if keys then
        P.keys(keys:sub(1,1))
        way=way..keys:sub(1,1)
        P.tend()
      else
        -- Somebody is in the way for the moment.
        waited=waited+1
        assert(waited<40,("No way over the ice from %d,%d to %d,%d: %s"):format(p.x,p.z,x,z,blocks()))
        for _=1,20 do P.tick() end
      end
    end
    print("crossed",map,way,blocks())
  end
  local function through(x,z,map)
    cross(x,z)
    P.press("up")
    assert(p.map==map,"Through the door to map "..map)
  end
  local phases={}
  phases.iceblocks={needs=function()
    assert(flag(505) and not Profile.hasBadge(p,6) and not p.trainers[tostring(PRYCE)],"The Gym is open")
  end,run=function()
    walk(CENTER,8,13,"up")
    -- The souvenir shop has nothing until the Radio Tower is free again, so
    -- the nearest Mart is the one in Ecruteak City.
    if Fighter.supply(p)<6 then
      P.stock(MART,4,6,"left",{drinks=8,cures={},revive=true})
      walk(CENTER,8,13,"up")
    end
    walk(FIRST,4,18)
    P.shot("first")
    local before=blocks()
    through(3,3,SECOND)
    P.shot("second")
    cross(6,3)
    assert(before~="" and p.map==SECOND,"In the second room")
    P.shot("solved")
  end,after=function()
    assert(P.at(SECOND,6,3) and not Profile.hasBadge(p,6),"At the door to the Leader")
    -- The blocks are saved where they lie: this room has no way without them.
    assert(blocks()~="5,10down 8,10down","The blocks have moved")
  end}
  phases.glacier={needs=phases.iceblocks.after,run=function()
    P.shot("continued")
    local badges=var(0x4134)
    P.press("up")
    assert(p.map==LEADER,"In the Leader's room")
    P.shot("leader")
    cross(7,5)
    P.shot("pryce")
    P.talk("up")
    assert(P.log[#P.log]==PRYCE,"Pryce")
    P.shot("badge")
    assert(var(0x4134)==badges+1,"One more towards the Radio Tower")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Pryce")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(Profile.hasBadge(p,6) and Inventory.count(p,TM07)==1,"Glacier Badge and TM07")
    for id=480,484 do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(var(0x4134)<3 or var(0x4077)>=1,"The third of these Badges sets off the takeover")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Mahogany")
  end}
  return phases
end
