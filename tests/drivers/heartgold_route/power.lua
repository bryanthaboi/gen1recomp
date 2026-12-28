-- Phases: lavender plant part misty power
-- The Machine Part: from Lavender Town through the Rock Tunnel to the Power
-- Plant, the Rocket in Cerulean Gym and on Route 24, Misty at the Cape and in
-- her Gym, and back to the Plant and the Radio Tower. Starts anywhere the
-- walker can reach Lavender's Center from, in Kanto after the League. Ends
-- in that Center, with TM57, the EXPN Card and the Cascade Badge.
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local LAVENDER,TOWER,TUNNEL,CELLAR=434,439,108,452
local ROUTE10,CENTER10,BROKEN,PLANT=18,466,489,467
local CITY,CERULEAN,MART,GYM,BRIDGE,CAPE=52,428,426,427,28,29
local PART,TM57,NUGGET=481,384,92
local GRUNT,MISTY=353,254

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function count(id) return p.inventory[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local function fought(id)
    for _,n in ipairs(P.log) do if n==id then return true end end
    return false
  end
  local function stock(least)
    if Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=16,cures={},revive=true})
    walk(CERULEAN,8,13,"up")
  end

  local phases={}
  phases.lavender={needs=function()
    assert(Profile.hasBadge(p,7) and flag(2404),"In Kanto, after the League")
    assert(not flag(0x120) and not flag(0x118) and var(0x411C)==0,"Before the Machine Part")
  end,run=function()
    walk(LAVENDER,8,13,"up")
    P.meet(TOWER,2)
    P.shot("silent")
    assert(not flag(0x11F),"No broadcasts, no card")
  end,after=function()
    assert(p.map==TOWER and shown(2) and not shown(5),"The manager without power")
  end}
  phases.plant={needs=phases.lavender.after,run=function()
    walk(TUNNEL,20,30)
    walk(CENTER10,8,13,"up")
    walk(ROUTE10,1423,185)
    P.shot("route10")
    P.trigger(ROUTE10,1423,184)
    assert(P.at(BROKEN,7,20),"Into the dark hall")
    P.shot("dark")
    walk(BROKEN,13,7,"down")
    P.shot("manager")
    assert(flag(0x120) and var(0x411B)==1,"The Machine Part is gone")
    moment("call",function() return game.dialog and p.z==15 end)
    P.trigger(BROKEN,14,16)
    seen("the call")
  end,after=function()
    assert(p.map==BROKEN and var(0x411B)==0 and var(0x411C)==1 and not flag(596),"The Rocket is in Cerulean")
  end}
  phases.part={needs=phases.plant.after,run=function()
    walk(CERULEAN,8,13,"up")
    stock(8)
    walk(CITY,1318,135)
    moment("rocket",function() return game.dialog and p.map==GYM end)
    walk(GYM,9,23)
    seen("the Rocket")
    assert(var(0x4087)==1 and var(0x4088)==1 and flag(596),"He is off to Route 24")
    walk(CERULEAN,8,13,"up")
    walk(BRIDGE,1326,88)
    P.trigger(BRIDGE,1326,85)
    P.shot("bridge")
    P.meet(BRIDGE,2)
    assert(fought(GRUNT) and var(0x4087)==3 and not flag(599),"He gives the place away")
    walk(CERULEAN,8,13,"up")
    walk(GYM,3,9,"down")
    P.shot("part")
  end,after=function()
    assert(p.map==GYM and count(PART)==1 and var(0x4087)==4 and flag(599),"The Machine Part")
  end}
  phases.misty={needs=phases.part.after,run=function()
    walk(CERULEAN,8,13,"up")
    stock(8)
    -- The way to the Cape is full of trainers. The two who fight together need
    -- a rested lead.
    for _,id in ipairs({329,419,330}) do P.beat(CAPE,id) end
    walk(CERULEAN,8,13,"up")
    for try=1,3 do
      P.losing=true
      P.beat(CAPE,354)
      P.losing=nil
      if not P.lost then break end
      print("lost to the pair on Route 25",try)
      assert(try<3 and p.map==CERULEAN,"Back in the Center")
      stock(12)
    end
    walk(CAPE,1391,45,"right")
    assert(count(NUGGET)>=1 and flag(0x122),"Kevin's Nugget")
    moment("cape",function() return game.dialog and p.map==CAPE and p.x==1418 end)
    P.trigger(CAPE,1418,41)
    seen("Misty")
    assert(var(0x4088)==2 and flag(598) and not flag(595),"She goes back")
    walk(CERULEAN,8,13,"up")
    stock(8)
    for try=1,3 do
      walk(GYM,10,2)
      P.shot("gym")
      P.losing=true
      P.talk("up")
      P.losing=nil
      assert(fought(MISTY),"Misty")
      if not P.lost then break end
      print("lost to Misty",try)
      assert(try<3 and p.map==CERULEAN,"Back in the Center")
      stock(12)
    end
    walk(CERULEAN,8,13,"up")
  end,after=function()
    assert(P.at(CERULEAN,8,13) and Profile.hasBadge(p,9) and flag(0x180),"The Cascade Badge and TM03")
    assert(count(PART)==1 and p.hp==p.maxHp,"And still the Machine Part")
  end}
  phases.power={needs=phases.misty.after,run=function()
    walk(ROUTE10,1423,185)
    P.trigger(ROUTE10,1423,184)
    moment("part",function() return game.dialog and p.map==PLANT end)
    walk(BROKEN,13,7)
    P.talk("down")
    seen("the new hall")
    assert(p.map==PLANT and count(PART)==0 and count(TM57)==1 and flag(0x118),"TM57 and power")
    P.shot("power")
    walk(LAVENDER,8,13,"up")
    walk(TOWER,9,4,"up")
    P.shot("expn")
    walk(LAVENDER,8,13,"up")
  end,after=function()
    assert(P.at(LAVENDER,8,13) and flag(0x11F) and flag(600) and not flag(601),"The EXPN Card")
  end}
  return phases
end
