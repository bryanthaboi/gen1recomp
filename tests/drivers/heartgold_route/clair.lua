-- Phases: platforms clair
-- Blackthorn Gym: over the magma on its three platforms, then Clair. She keeps
-- her Badge until the Dragon's Den. Starts anywhere the walker can reach
-- Blackthorn City from, once the Radio Tower is free and the guard has left
-- the door of the Gym. Ends in Blackthorn's Center.
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.BlackthornGym")
local solve=require("tests.drivers.heartgold_route.platforms")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,CITY,GYM=293,292,89,141
local CLAIR=35
local START="13,75,0 9,58,1 14,32,0"

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function poses()
    local list={}
    for i,at in ipairs(p.blackthornGym) do list[i]=at.x..","..at.z..","..at.turn end
    return table.concat(list," ")
  end
  -- To a place in the Gym. The way is looked up again before every key, since
  -- the people here walk up to the player and stay there.
  local function cross(x,z)
    local way,waited,rides,before="",0,0,poses()
    while not P.at(GYM,x,z) do
      assert(p.map==GYM and #way<400,"Lost on the magma after "..way)
      P.tend()
      local keys=solve(game.world,p,function(a,b) return a==x and b==z end)
      if keys then
        P.press(({N="up",S="down",W="left",E="right"})[keys:sub(1,1)])
        way=way..keys:sub(1,1)
        local now=poses()
        if now~=before then before,rides=now,rides+1 end
      else
        waited=waited+1
        assert(waited<40,("No way from %d,%d to %d,%d: %s"):format(p.x,p.z,x,z,before))
        for _=1,20 do P.tick() end
      end
    end
    print("crossed",way,rides.." rides",before)
    return rides
  end
  -- The only way back from Clair is down through the floor.
  local function fall()
    cross(5,8)
    P.press("down")
    assert(P.at(GYM,8,83) and poses()==START and not p.recalled,"Down at the entrance again")
    P.shot("fallen")
  end
  local function stock(least)
    if least and Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=12,cures={},revive=true})
    walk(CENTER,8,13,"up")
  end
  local phases={}
  phases.platforms={needs=function()
    assert(flag(512) and not flag(513),"The guard has left the door")
    assert(not flag(209) and not Profile.hasBadge(p,7),"Clair is yet to come")
  end,run=function()
    walk(CENTER,8,13,"up")
    P.shot("rested")
    stock(8)
    -- Clair's Dragons outlast a lead that has skipped too much on the way.
    P.train(50,120,55,38,60,function() walk(CENTER,8,13,"up") end)
    walk(CITY,669,153,"up")
    P.shot("door")
    walk(GYM,13,87)
    assert(poses()==START and not p.recalled,"The platforms wait")
    cross(13,81)
    assert(p.recalled and flag(0x138) and not game.follower,"The partner is in its Ball")
    P.shot("magma")
    assert(cross(13,67)>0,"Over the first platform")
    P.shot("island")
    assert(cross(20,50)>0,"Over the second")
    P.shot("ledge")
    assert(cross(12,4)>0,"Over the third")
    -- Her pupils took their toll. Rest, and come back over platforms that lie
    -- where they did at first.
    fall()
    walk(CENTER,8,13,"up")
    stock()
    walk(GYM,13,87)
    assert(cross(12,4)>6,"All the way once more")
    P.shot("before")
  end,after=function()
    assert(P.at(GYM,12,4) and p.recalled and not flag(209),"Before Clair")
    -- The platforms are saved where they lie.
    assert(poses()~=START and Gym.state(p)==p.blackthornGym,"The platforms have moved")
  end}
  phases.clair={needs=phases.platforms.after,run=function()
    P.shot("continued")
    -- Her Kingdra can still win. Then it's back from the Center once more.
    for try=1,3 do
      P.losing=true
      tap("up");P.settle();tap("z");P.settle()
      P.losing=nil
      assert(P.log[#P.log]==CLAIR,"Clair")
      if not P.lost then break end
      print("lost to Clair",try)
      assert(try<3 and p.map==CENTER and not flag(209) and p.trainers["111"],"Back in the Center")
      P.train(p.party[1].level+3,120,55,38,60,function() walk(CENTER,8,13,"up") end)
      stock()
      walk(GYM,13,87)
      cross(12,4)
    end
    P.shot("beaten")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Clair")
    fall()
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(flag(209) and not Profile.hasBadge(p,7),"Beaten, but no Badge yet")
    assert(flag(514) and not flag(515),"The way into the Dragon's Den is free")
    for _,id in ipairs({110,111,112,117,119}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Blackthorn")
  end}
  return phases
end
