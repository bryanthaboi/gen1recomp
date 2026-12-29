-- Phases: crossing pharmacy swimmers suicune winch chuck fly
-- Over the sea to Cianwood: the medicine Jasmine asked for, Eusine, the winch,
-- Chuck, and HM02 from his wife. Starts in or near Olivine City after the talk
-- on top of the Lighthouse and ends in Cianwood's Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.CianwoodGym")
local CITY,GYM,CENTER,PHARMACY=75,139,236,233
local SURF,FLY,TM01,POTION=422,421,328,464

return function(game,P)
  local p,walk=P.player,P.walk
  local function count(id) return Inventory.count(p,id) end
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  -- Totodile's line swims by itself. Anyone else takes a Miltank along, which
  -- lives in the grass of Route 39 at any hour.
  local function swimmer()
    for _,mon in ipairs(p.party) do
      if Inventory.canTeach(game.cart,SURF,mon) then return end
    end
    assert(#p.party<6,"No room for a Pokémon that can swim")
    walk(43,262,195)
    local rolls=0
    game.world.random=function() rolls=rolls+1;return rolls%3==0 and 93 or 1 end
    P.catching=true
    for _=1,40 do
      if not P.catching then break end
      P.press(p.z==195 and "down" or "up")
    end
    game.world.random=P.quiet
    assert(not P.catching and p.party[#p.party].species==241,"Caught Miltank")
  end
  local phases={}
  phases.crossing={needs=function()
    assert(p.badges>=4 and Profile.hasBadge(p,3) and count(SURF)==1,"Surf and the Fog Badge")
    assert(var(0x40A5)==1 and count(POTION)==0,"Jasmine asked for medicine")
    assert(var(0x4090)==1 and var(0x4076)==1,"The beach is free and Suicune waits")
  end,run=function()
    if not P.knower(57) then swimmer();P.equip(SURF) end
    walk(226,8,13,"up")
    walk(94,252,272)
    P.shot("beach")
    walk(95,241,352)
    assert(p.travel=="surf","On the water")
    P.shot("sea")
    rest()
    P.shot("center")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.spawn==5 and p.hp==p.maxHp and not p.travel,"Cianwood Center")
  end}
  phases.pharmacy={needs=phases.crossing.after,run=function()
    walk(PHARMACY,5,7,"up")
    P.shot("medicine")
    assert(count(POTION)==1 and flag(0xB9),"The SecretPotion")
    -- Now it is a shop like any other. Haunter puts the lead to sleep.
    P.stock(PHARMACY,5,7,"up",{drinks=5,cures={"sleep"},revive=true})
    rest()
  end,after=function()
    assert(count(POTION)==1 and flag(0xB9) and p.map==CENTER,"One SecretPotion")
  end}
  -- Everyone on a map who is not beaten yet, with a rest in between.
  local function challenge(map)
    for _,o in ipairs(game.world:allObjects(map)) do
      local id=o.trainer and tostring(o.trainer)
      if id and id~="34" and not p.trainers[id] then
        P.beat(map,o.trainer)
        assert(p.trainers[id],"Trainer "..id.." on map "..map.." was not met")
        if p.party[1].hp*2<p.party[1].maxHp then rest() end
      end
    end
  end
  phases.swimmers={needs=phases.pharmacy.after,run=function()
    challenge(95)
    rest()
    -- Poliwrath takes little from any of the starters. Mantine near the
    -- beach is the best practice there is at this point.
    P.train(p.starter==152 and 38 or 41,95,193,350,97,rest)
    P.stock(PHARMACY,5,7,"up",{drinks=9,cures={"sleep"},revive=true})
    rest()
  end,after=function()
    phases.pharmacy.after()
    assert(p.hp==p.maxHp and not p.travel,"Rested")
  end}
  phases.suicune={needs=function()
    phases.pharmacy.after()
    assert(var(0x4076)==1,"Suicune is still here")
  end,run=function()
    walk(CITY,176,335)
    P.shot("waiting")
    P.trigger(CITY,176,334)
    assert(P.log[#P.log]==498 and P.at(CITY,178,334),"Eusine")
    P.shot("gone")
    rest()
  end,after=function()
    assert(var(0x4076)==2 and var(0x4092)==1 and flag(481) and flag(482) and not flag(670),"Suicune is on Route 42")
  end}
  phases.winch={needs=function()
    phases.suicune.after()
    assert(not Profile.hasBadge(p,4),"Before Chuck")
  end,run=function()
    walk(GYM,13,11,"up")
    assert(not p.trainers["34"],"Chuck hears nobody")
    P.shot("falls")
    walk(GYM,10,3)
    P.refuse=true
    P.talk("up")
    P.refuse=nil
    assert(not Gym.isShut(p),"Left alone")
    local seen=0
    P.observe=function()
      local turn=game.world.winch
      if turn and turn.tick and seen==0 and turn.tick>40 then seen=1;P.shot("turning") end
    end
    P.talk("up")
    P.observe=nil
    assert(seen==1 and Gym.isShut(p) and flag(0x981) and not game.world.focus,"The water is off")
    P.shot("dry")
  end,after=function()
    assert(P.at(GYM,10,3) and Gym.isShut(p),"The water stays off")
  end}
  -- Continue on the same visit: the falls must still be dry.
  phases.chuck={needs=phases.winch.after,run=function()
    P.shot("continued")
    walk(GYM,13,11,"up")
    assert(P.log[#P.log]==34,"Chuck")
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Chuck")
  end,after=function()
    assert(Profile.hasBadge(p,4) and p.badges>=5 and count(TM01)==1 and flag(0xBA),"Storm Badge and TM01")
    assert(var(0x4116)==1 and var(0x4134)>=2,"His wife is waiting")
  end}
  phases.fly={needs=phases.chuck.after,run=function()
    walk(GYM,13,18)
    P.trigger(CITY,172,358)
    assert(count(FLY)==1 and flag(0xBB) and var(0x4116)==2,"HM02 from Chuck's wife")
    P.shot("wife")
    P.equip(FLY)
    rest()
  end,after=function()
    assert(count(FLY)==1 and P.knower(19) and count(POTION)==1 and var(0x40A5)==1,"Ready to go back")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Cianwood")
  end}
  return phases
end
