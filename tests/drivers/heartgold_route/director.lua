-- Phases: shutters archer
-- The end of the takeover: the Card Key opens the Radio Tower's shutters, and
-- Proton, Ariana and Archer are beaten on the way to the Director. Starts
-- anywhere the walker can reach Goldenrod City from. Ends in Goldenrod's
-- Center with the version’s Wing.
local Inventory=require("src.core.game4.Inventory")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,CITY=185,79,76
local F1,F3,F4,F5,DECK,LIFT=112,187,188,189,190,447
local CARD_KEY,TM11=475,338
local WOMAN,PROTON,ARIANA,ARCHER=200,706,478,485

return function(game,P)
  local p,walk=P.player,P.walk
  local silver=game.version=="soulsilver"
  local wing,received=silver and 482 or 483,silver and 0x94 or 0x93
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  -- The lift sets off by itself, whichever way the player comes in.
  local function lift(to)
    P.press("up")
    assert(p.map==LIFT and var(0x4125)==1,"Inside the lift")
    P.shot("lift"..to)
    walk(LIFT,3,5)
    P.press("down")
    if p.map==LIFT then P.press("down") end
    assert(p.map==to,"The lift arrived at "..to..", not "..p.map)
  end
  local phases={}
  phases.shutters={needs=function()
    assert(var(0x4077)==4 and Inventory.count(p,CARD_KEY)==1,"With the Card Key")
  end,run=function()
    if Fighter.supply(p)<8 then P.stock(MART,4,6,"left",{drinks=9,cures={"poison"},revive=true}) end
    walk(CENTER,8,13,"up")
    walk(F3,22,12,"up")
    P.shot("open")
    assert(flag(0x90) and not shown(7) and not shown(8),"The shutters are open")
    P.beat(F3,191)
    P.meet(F4,2)
    assert(p.trainers[tostring(WOMAN)],"The Rocket beside Mary")
    P.beat(F4,PROTON)
    P.shot("proton")
    P.beat(F5,ARIANA)
    P.shot("ariana")
    -- The lift still leads back to the last one taken until somebody steps in.
    walk(F1,20,6)
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(p.map==CENTER and p.hp==p.maxHp and flag(0x90) and var(0x4077)==4,"Rested in Goldenrod")
    for _,id in ipairs({191,WOMAN,PROTON,ARIANA}) do assert(p.trainers[tostring(id)],"Trainer "..id) end
  end}
  phases.archer={needs=phases.shutters.after,run=function()
    walk(F5,13,3)
    lift(DECK)
    walk(DECK,8,4)
    P.shot("deck")
    P.talk("up")
    assert(P.log[#P.log]==ARCHER and flag(received) and Inventory.count(p,wing)==1,"The Director’s Wing")
    P.shot("wing")
    walk(DECK,8,13)
    lift(F5)
    P.meet(F3,4)
    assert(Inventory.count(p,TM11)==1,"TM11")
    walk(F1,20,6)
    P.shot("normal")
    walk(CITY,356,364)
    assert(not shown(12) and shown(1),"Goldenrod without Rockets")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp,"Rested in Goldenrod")
    assert(var(0x4077)==5 and var(0x407A)==1 and flag(received) and not flag(0x99B) and flag(0x97D),"The takeover is over")
  end}
  return phases
end
