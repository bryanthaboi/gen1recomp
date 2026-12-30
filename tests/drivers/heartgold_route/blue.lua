-- Phases: arrows blue
-- Viridian Gym: over its spinners past all the pupils, then Blue, the last
-- Badge there is. Starts anywhere the walker can reach Viridian's Center
-- from, with the seven other Badges of Kanto, once Blaine is beaten and Blue
-- is back from Cinnabar. Ends in that Center.
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,GYM=501,500,496
local BLUE,EARTH=261,15
local pupils={681,682,683,684}

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  local function stock(least)
    if least and Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=12,cures={},revive=true})
    rest()
  end
  -- The man at the door comes over on the first visit.
  local function inside()
    P.trigger(GYM,5,46)
    P.settle()
    assert(P.at(GYM,5,46) and p.recalled and not game.follower,"The partner is in its Ball")
  end
  local phases={}
  phases.arrows={needs=function()
    for badge=0,14 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(not Profile.hasBadge(p,EARTH),"No Earth Badge yet")
    assert(var(0x4135)==7 and flag(760),"Seven Badges of Kanto, and the guard has left the door")
    assert(p.party[1].level>=74,"The lead is strong enough")
  end,run=function()
    rest()
    P.shot("rested")
    stock(8)
    inside()
    P.shot("guide")
    for i,id in ipairs(pupils) do
      P.beat(GYM,id)
      assert(p.trainers[tostring(id)],"Trainer "..id)
      if i==1 then P.shot("arrows") end
      if p.hp*3<p.maxHp*2 then rest();inside() end
    end
    -- The doors are never shut, so rest before the last battle.
    rest()
    stock(6)
    inside()
    walk(GYM,5,5)
    P.shot("before")
  end,after=function()
    assert(P.at(GYM,5,5) and p.recalled and not Profile.hasBadge(p,EARTH),"Before Blue")
  end}
  phases.blue={needs=phases.arrows.after,run=function()
    P.shot("continued")
    -- Nothing near here is worth training on, and the lead learns from a
    -- lost battle too.
    for try=1,10 do
      walk(GYM,5,5)
      P.losing=true
      tap("up");P.settle();tap("z");P.settle()
      P.losing=nil
      assert(P.log[#P.log]==BLUE,"Blue")
      if not P.lost then break end
      print("lost to Blue",try)
      assert(try<10 and not Profile.hasBadge(p,EARTH),"Back in the Center")
      rest()
      stock()
      inside()
    end
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Blue")
    rest()
  end,after=function()
    assert(Profile.hasBadge(p,EARTH) and p.badges==16 and (p.inventory["419"] or 0)>0,"The Earth Badge and TM92")
    assert(var(0x4135)==8 and flag(0x97F),"What hangs on the Badge")
    -- Outside the door his call came at once.
    assert(var(0x4096)==2,"Oak has called")
    for _,id in ipairs(pupils) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Viridian")
  end}
  return phases
end
