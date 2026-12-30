-- Phases: saffron sabrina
-- Aside: asks train
-- Saffron City from Vermilion: Silph Co., the Copycat, Mr. Psychic and the
-- station while the power is out, then the panels of the Gym and Sabrina.
-- Starts anywhere the walker can reach Saffron's Center from, after the
-- League. Ends in that Center.
-- asks is played once the Power Plant works: the Copycat asks for her doll.
-- train is played once the Power Plant works and the player carries the
-- Copycat's Lost Item: the Pass, and the Magnet Train to Goldenrod and back.
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CITY,PSYCHIC,STATION,SILPH,ROOM,CENTER,MART,GYM=59,399,400,402,405,407,409,410
local SABRINA,BADGE=258,13
local JOHTO=197

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function count(id) return p.inventory[tostring(id)] or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  local function stock(least)
    if least and Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=12,cures={},revive=true})
    rest()
  end
  local phases={}

  phases.saffron={needs=function()
    assert(flag(2404),"The League is behind us")
    for badge=0,7 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(not Profile.hasBadge(p,BADGE),"No Marsh Badge yet")
    assert(not flag(0x118) and not flag(0x130),"The power is out")
    assert(p.party[1].level>=54,"The lead is strong enough")
  end,run=function()
    rest()
    P.shot("rested")
    walk(SILPH,5,4,"left")
    assert(count(252)>0 and flag(0x130),"The Up-Grade")
    assert(not P.path(445,3,6),"The lift is out of reach")
    P.shot("silph")
    walk(ROOM,6,7,"left")
    assert(not flag(0x119),"The Copycat asks for nothing yet")
    P.shot("copycat")
    walk(PSYCHIC,9,5,"left")
    assert(count(356)>0 and flag(0x12F),"TM29")
    walk(STATION,14,10,"up")
    assert(not P.path(STATION,14,7),"No train without power")
    P.shot("station")
    rest()
  end,after=function()
    assert(flag(0x9BA) and p.spawn==23,"Saffron is on the Fly map")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Saffron")
  end}

  phases.sabrina={needs=phases.saffron.after,run=function()
    stock(8)
    P.meet(GYM,4)
    P.shot("guide")
    -- Her pupils wait two in each half. All of them can be walked round, so
    -- go and see them, and rest in between.
    for i,id in ipairs({368,230,369,415}) do
      P.beat(GYM,id)
      if i==1 then P.shot("panels") end
      if p.hp*3<p.maxHp*2 then rest() end
    end
    rest()
    -- The spot in front of her wall that sends everybody back.
    P.trigger(GYM,12,17)
    P.settle()
    assert(P.at(GYM,15,23),"Back at the entrance")
    for try=1,3 do
      walk(GYM,15,14)
      P.losing=true
      tap("up");P.settle();tap("z");P.settle()
      P.losing=nil
      assert(P.log[#P.log]==SABRINA,"Sabrina")
      if not P.lost then break end
      print("lost to Sabrina",try)
      assert(try<3 and p.map==CENTER and not Profile.hasBadge(p,BADGE),"Back in the Center")
      stock()
    end
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Sabrina")
    rest()
  end,after=function()
    assert(Profile.hasBadge(p,BADGE) and flag(0x182) and count(375)>0,"The Marsh Badge and TM48")
    assert(var(0x4135)>=1 and p.badges>=9,"A Badge of Kanto")
    for _,id in ipairs({230,368,369,415}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Saffron")
  end}

  phases.asks={needs=function()
    assert(flag(0x118) and not flag(0x119),"Power, and the Copycat has not asked")
  end,run=function()
    walk(ROOM,6,7,"left")
    P.shot("asks")
    rest()
  end,after=function()
    assert(flag(0x119) and count(479)==0,"The Copycat asked for her doll")
  end}
  phases.train={needs=function()
    assert(flag(0x118) and flag(0x119) and count(479)==1,"Power, and the Lost Item")
    assert(count(480)==0,"No Pass yet")
  end,run=function()
    walk(ROOM,6,7,"left")
    assert(count(480)==1 and count(479)==0,"The Pass")
    P.shot("doll")
    -- The attendant is out of the way once the player has come in.
    walk(STATION,14,18)
    P.trigger(STATION,14,7)
    P.settle()
    assert(var(0x411D)==1 and var(0x411F)==1,"Through the gate")
    walk(STATION,3,3)
    -- Up the stairs, maybe only turning to the partner at first. The film
    -- runs by itself and needs no keys.
    for i=1,900 do
      if game.pc then break end
      if i%60==1 and P.at(STATION,3,3) then tap("left") else P.tick() end
    end
    assert(game.pc and game.pc.ids,"The film of the ride")
    for _=1,150 do P.tick() end
    P.shot("ride")
    while game.pc do P.tick() end
    P.settle()
    assert(p.map==JOHTO,"In Goldenrod City, on map "..p.map)
    P.shot("johto")
  end,after=function()
    assert(p.map==JOHTO and var(0x411E)==0,"Off the train")
  end}
  return phases
end
