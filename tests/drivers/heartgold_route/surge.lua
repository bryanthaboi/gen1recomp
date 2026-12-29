-- Phases: club surge
-- Aside: doll
-- Vermilion after the Fast Ship: the town, Route 6, Suicune on the quay, then
-- the bins and gates of the Gym and Lt. Surge. Starts anywhere the walker can
-- reach Vermilion's Center from, after the League. Ends in that Center.
-- doll is played once the Power Plant works and the Copycat has asked for her
-- Poke Doll: the Fan Club, Steven, Latias, and the Underground Path.
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.VermilionGym")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,CITY,GYM,CLUB,ROUTE6,PATH=358,360,54,365,362,14,532
local SURGE=255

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
  local function pick(map,id,x,z,dir,item)
    if flag(game.world:object(map,id).flag) then return end
    local had=count(item)
    walk(map,x,z,dir)
    assert(count(item)==had+1,"Item "..item)
  end
  -- Looks into a bin from a side where nobody stands. One of his pupils may
  -- end up there on the way, and stays.
  local function search(bin)
    local x,z=2+2*(bin%5),13+2*math.floor(bin/5)
    for _,side in ipairs({{0,1,"up"},{0,-1,"down"},{-1,0,"right"},{1,0,"left"}}) do
      local a,b=x+side[1],z+side[2]
      if P.at(GYM,a,b) or P.path(GYM,a,b) then
        local there,why=pcall(walk,GYM,a,b)
        if there then return P.talk(side[3]) end
        if not tostring(why):find("Off route",1,true) then error(why,0) end
      end
    end
    error("No way to bin "..bin)
  end
  -- Finds both switches the way a player does, by looking into every bin and
  -- then beside the one that worked.
  local function gates()
    local first,looks=nil,0
    local function open() return p.vermilionGym.open end
    while open()<2 do
      assert(looks<400,"No switch after "..looks.." bins")
      for bin=0,14 do
        search(bin);looks=looks+1
        if open()==1 then first=bin;break end
      end
      assert(first,"One of the bins has a switch")
      P.shot("gate")
      search(Gym.beside(first)[looks%2+1]);looks=looks+1
      first=nil
    end
    print("both gates are off after "..looks.." bins")
  end
  local phases={}

  phases.club={needs=function()
    assert(flag(2404),"The League is behind us")
    for badge=0,7 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(not Profile.hasBadge(p,Gym.badge),"No Thunder Badge yet")
    assert(p.party[1].level>=54,"The lead is strong enough")
  end,run=function()
    rest()
    P.shot("rested")
    stock(8)
    P.meet(CITY,1)
    P.meet(CITY,4)
    pick(CITY,12,1321,329,"up",319)
    P.meet(CLUB,0)
    P.shot("chairman")
    assert(flag(0xF8),"The Rare Candy")
    -- Suicune waits here once it has been met on Route 42.
    if var(0x4070)==1 then
      P.trigger(CITY,1324,331)
      P.settle()
      assert(flag(671) and not flag(672) and var(0x4086)==1,"Suicune has moved on")
      P.shot("eusine")
    end
    for _,id in ipairs({600,599,598}) do P.beat(ROUTE6,id) end
    pick(ROUTE6,5,1291,283,"up",389)
    rest()
  end,after=function()
    for _,id in ipairs({598,599,600}) do assert(p.trainers[tostring(id)],"Trainer "..id.." is beaten") end
    assert(flag(0x9B5) and p.spawn==18,"Vermilion is on the Fly map")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Vermilion")
  end}

  phases.surge={needs=phases.club.after,run=function()
    stock()
    -- Two of his pupils may see the player at once, and any of them can win.
    -- The walker then comes back from the Center.
    P.losing=true
    for try=1,3 do
      -- Cut the tree again: it is back after every visit.
      walk(GYM,6,21)
      P.shot("gym")
      gates()
      P.shot("free")
      -- Rest once his pupils are beaten. The gates are on again after that.
      if try==1 and p.hp*3<p.maxHp*2 then
        rest()
        walk(GYM,6,21)
        assert(p.vermilionGym.open==0,"The gates are on again")
        gates()
      end
      walk(GYM,6,5)
      tap("up");P.settle();tap("z");P.settle()
      assert(P.log[#P.log]==SURGE,"Surge")
      if not P.lost then break end
      print("lost to Surge",try)
      assert(try<3 and p.map==CENTER and not Profile.hasBadge(p,Gym.badge),"Back in the Center")
      stock()
    end
    P.losing=nil
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Surge")
    rest()
    walk(GYM,6,5)
    assert(p.vermilionGym.open==2,"The gates stay off")
    rest()
  end,after=function()
    assert(Profile.hasBadge(p,Gym.badge) and flag(0x181) and count(361)>0,"The Thunder Badge and TM34")
    assert(var(0x4135)>=1 and p.badges>=9,"The first Badge of Kanto")
    for _,id in ipairs({232,337,396}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Vermilion")
  end}

  phases.doll={needs=function()
    assert(flag(0x118) and flag(0x119),"The power is back and the Copycat has asked")
    assert(not flag(764) and count(479)==0,"The Doll is still in the Fan Club")
    assert(var(0x4130)==0,"No word of Steven yet")
  end,run=function()
    walk(CLUB,7,11)
    P.shot("doll")
    P.meet(CLUB,3)
    assert(count(479)==1 and flag(764),"The Lost Item")
    P.trigger(CITY,1293,311)
    P.settle()
    local silver=game.version=="soulsilver"
    assert(var(0x4130)==2 and p.roamers[silver and "3" or "2"].species==(silver and 381 or 380),"Steven’s roamer")
    P.shot("steven")
    local sweet=count(504)
    P.meet(PATH,0)
    assert(sweet==0 or count(504)==sweet-1 and count(391)==1,"TM64 for a RageCandyBar")
    P.shot("path")
    walk(469,5,8)
    rest()
  end,after=function()
    assert(count(479)==1 and flag(765) and var(0x4130)==2,"The Doll can go back to Saffron")
  end}
  return phases
end
