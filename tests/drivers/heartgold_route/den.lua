-- Phases: whirlpool quiz dratini
-- The Dragon's Den after Clair: over the lake and through its whirlpool, the
-- Master's questions and the Rising Badge in the Shrine, TM59 from Clair at
-- the way out, Dratini if the party has room for it, and Elm's call in
-- Blackthorn City. Starts in Blackthorn's Center with Clair beaten, ends there.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,CITY,ENTRANCE,DEN,SHRINE=293,292,89,125,253,288
local HM05,TM59,DRATINI,EXTREMESPEED=424,386,147,245

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local phases={}
  phases.whirlpool={needs=function()
    assert(flag(209) and not Profile.hasBadge(p,7),"Clair is beaten and keeps her Badge")
    assert(flag(514) and not flag(515),"The guard stands beside the cave")
  end,run=function()
    walk(CENTER,8,13,"up")
    if Fighter.supply(p)<5 then
      P.stock(MART,4,6,"left",{drinks=8,cures={},revive=true})
      walk(CENTER,8,13,"up")
    end
    P.equip(HM05)
    walk(ENTRANCE,6,7)
    P.shot("entrance")
    walk(DEN,28,8)
    P.shot("den")
    P.beat(DEN,500)
    moment("whirlpool",function() return game.world.effect and p.z<38 and p.z>36 or game.world.effect and p.z%1==.5 end)
    walk(DEN,28,51)
    seen("the whirlpool")
  end,after=function()
    assert(P.at(DEN,28,51) and not p.travel and not game.world.effect,"Ashore at the Shrine")
    assert(var(0x40C3)==0 and not Profile.hasBadge(p,7),"The Master is waiting")
  end}
  phases.quiz={needs=phases.whirlpool.after,run=function()
    local asked,wrong=0
    P.choose=function(list)
      -- One answer to each question counts 1, and that one is refused. The
      -- first time the player falls for it.
      if P.asking~=list then
        P.asking,asked=list,asked+1
        if asked==1 then P.shot("question") end
        tap("x")
        assert(game.list==list,"B is no answer")
      end
      local bad=list.items[list.cursor].value==1
      if asked==3 and not bad or asked~=3 and bad then return "down" end
      if bad then wrong=true end
      return "z"
    end
    moment("badge",function() return Profile.hasBadge(p,7) and game.dialog end)
    walk(SHRINE,6,10)
    P.choose,P.asking=nil,nil
    seen("the Badge")
    assert(asked==6 and wrong and flag(0xDB),"Six questions, one of them twice: "..asked)
    P.talk("up")
    assert(not p.party[7],"No Dratini yet")
  end,after=function()
    assert(P.at(SHRINE,6,10) and Profile.hasBadge(p,7) and p.badges==8,"The Rising Badge")
    assert(var(0x4108)==8 and var(0x40C3)==1 and var(0x40C4)==1 and var(0x407B)==1 and not flag(521),"Clair is on her way out")
  end}
  phases.dratini={needs=phases.quiz.after,run=function()
    local had=Inventory.count(p,TM59)
    P.trigger(DEN,28,14)
    assert(var(0x40C4)==2 and flag(0xDA) and Inventory.count(p,TM59)==had+1,"TM59")
    P.shot("clair")
    -- Back to the Master for his Dratini.
    local size=#p.party
    walk(SHRINE,6,10)
    P.talk("up")
    if size==6 then
      assert(#p.party==6 and not flag(0xDC),"No room for Dratini")
    else
      local mon=p.party[size+1]
      assert(mon and mon.species==DRATINI and mon.level==15 and flag(0xDC),"Dratini")
      for _,move in ipairs(mon.moves) do assert(move~=EXTREMESPEED,"Not after a wrong answer") end
    end
    P.shot("master")
    walk(ENTRANCE,6,7)
    moment("elm",function() return p.map==CITY and game.dialog and not game:isPrinting() end)
    walk(CENTER,8,13,"up")
    seen("Elm's call")
  end,after=function()
    assert(Profile.hasBadge(p,7) and var(0x4108)==8 and var(0x407B)==2 and var(0x40C4)==2,"Elm is waiting in New Bark Town")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Blackthorn")
  end}
  return phases
end
