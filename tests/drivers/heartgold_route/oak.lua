-- Phases: call rockclimb
-- After the last Badge: Oak rings outside Viridian's Center, then along Route
-- 1 to Pallet Town, to Daisy and Red's mother, and to the Lab for HM08.
-- Starts in Viridian's Center with all 16 Badges. Ends there too, with HM08
-- and the way from the Reception Gate to Mt. Silver open.
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,VIRIDIAN,ROUTE1,PALLET,LAB=501,500,50,9,49,505
local BLUES,REDS=504,503
local HM08=427
local trainers={362,545,327,546}

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local function rest() walk(CENTER,8,13,"up") end
  local phases={}
  phases.call={needs=function()
    for badge=0,15 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(p.map==CENTER and (var(0x4096)==1 or var(0x4096)==2) and (p.inventory[tostring(HM08)] or 0)==0,"Oak has something to say")
  end,run=function()
    rest()
    if Fighter.supply(p)<6 then
      P.stock(MART,4,6,"left",{drinks=8,cures={},revive=true})
      rest()
    end
    -- He may have rung on the way from the Gym already.
    if var(0x4096)==1 then
      moment("call",function() return p.map==VIRIDIAN and game.dialog and not game:isPrinting() end)
      P.trigger(VIRIDIAN,1032,263)
      seen("Oak's call")
    end
    assert(var(0x4096)==2,"He waits in his Lab")
    for _,id in ipairs(trainers) do
      P.tend()
      P.beat(ROUTE1,id)
      assert(p.trainers[tostring(id)],"Trainer "..id)
    end
    walk(PALLET,1033,364)
  end,after=function()
    assert(P.at(PALLET,1033,364) and flag(0x9B0) and var(0x4096)==2,"Pallet Town, and it can be flown to")
  end}
  phases.rockclimb={needs=phases.call.after,run=function()
    P.shot("pallet")
    -- Somebody to talk to in both houses. Daisy grooms from three to four.
    P.meet(REDS,0)
    P.shot("mother")
    P.meet(BLUES,0)
    P.shot("daisy")
    moment("rockclimb",function() return p.map==LAB and (p.inventory[tostring(HM08)] or 0)>0 and game.dialog and not game:isPrinting() end)
    P.meet(LAB,0)
    if P.observe then P.meet(LAB,0) end
    seen("HM08")
    assert(p.inventory[tostring(HM08)]==1 and flag(0x185) and flag(0x12B) and var(0x4110)==2,"The way to Mt. Silver")
    P.shot("lab")
    rest()
    P.equip(HM08)
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp and P.knower(431),"Rock Climb, rested in Viridian")
    assert(var(0x4096)==0 and var(0x4110)==2,"The call is over")
  end}
  return phases
end
