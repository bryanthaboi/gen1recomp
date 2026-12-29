-- Phases: costume undercover impostor
-- Team Rocket has taken the Goldenrod Radio Tower: the costume from the tunnel,
-- the rival who gives the player away, and the Director who isn't one. Starts
-- anywhere the walker can reach Ecruteak City from, with four of the mid-game
-- Badges. Ends in Goldenrod's Center with the Basement Key.
local Actors=require("src.core.game4.Actors")
local Inventory=require("src.core.game4.Inventory")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,CITY,SHOPS=185,79,76,199
local F1,F2,F3,F4,F5=112,186,187,188,189
local BASEMENT_KEY=476
local GUARD,PETREL=185,487

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id and not obj.unseen then return true end end
    return false
  end
  local function look() return game:cast()[1].sprite end
  local function rocket() return p.sprite==Actors.female and 259 or 258 end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  local phases={}
  phases.costume={needs=function()
    assert(var(0x4077)==2 and flag(0x99B) and var(0x4134)==5,"Elm has called about the Radio Tower")
  end,run=function()
    if Fighter.supply(p)<8 then P.stock(MART,4,6,"left",{drinks=9,cures={"poison"},revive=true}) end
    walk(CENTER,8,13,"up")
    walk(CITY,356,364)
    P.shot("city")
    assert(shown(12) and not shown(1),"Rockets in Goldenrod")
    walk(F1,22,5,"right")
    P.shot("guard")
    assert(P.at(F1,22,5) and not P.reachable(F1,23,5),"Nobody else may go up")
    P.trigger(SHOPS,15,10)
    assert(var(0x4077)==3 and flag(2409) and look()==rocket(),"The costume")
    P.shot("dressed")
    moment("ball",function()
      local hero=game.world.pose and game:cast()[1]
      return hero and hero.sprite==rocket()+2 and hero.runTick>=20
    end)
    walk(CENTER,8,13,"up")
    seen("the Ball held up")
  end,after=function()
    assert(p.map==CENTER and var(0x4077)==3 and flag(2409) and look()==rocket(),"Goldenrod Center in the costume")
  end}
  phases.undercover={needs=phases.costume.after,run=function()
    P.shot("continued")
    P.trigger(CITY,358,376)
    assert(p.map==CITY and p.z==375 and flag(2409),"Nobody leaves the city in a costume")
    P.shot("turned")
    walk(F1,22,5,"right")
    P.shot("aside")
    P.trigger(F1,23,5)
    assert(P.log[#P.log]==GUARD and var(0x4077)==4 and not flag(2409),"The rival gives the player away")
    assert(look()==p.sprite and not shown(6),"The way up")
    P.shot("free")
    for _,id in ipairs({187,198,188,186}) do P.beat(F2,id) end
    P.shot("second")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(p.map==CENTER and p.hp==p.maxHp and var(0x4077)==4 and look()==p.sprite,"Rested in Goldenrod")
    for _,id in ipairs({187,198,188,186}) do assert(p.trainers[tostring(id)],"Trainer "..id) end
  end}
  phases.impostor={needs=phases.undercover.after,run=function()
    for _,id in ipairs({189,190,471}) do P.beat(F3,id) end
    walk(F3,22,12,"up")
    P.shot("shutters")
    assert(not flag(0x90) and not P.reachable(F3,23,10),"The shutters want a Card Key")
    P.beat(F4,472);P.beat(F4,192)
    walk(F5,4,13)
    P.shot("office")
    P.talk("right")
    assert(P.log[#P.log]==PETREL and Inventory.count(p,BASEMENT_KEY)==1,"Petrel has the Basement Key")
    assert(var(0x40E7)==2 and not flag(567) and shown(2) and not shown(0),"and looks like himself")
    P.shot("petrel")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(P.at(CENTER,8,13) and p.spawn==6 and p.hp==p.maxHp,"Rested in Goldenrod")
    assert(var(0x4077)==4 and var(0x40E7)==2 and Inventory.count(p,BASEMENT_KEY)==1,"With the Basement Key")
  end}
  return phases
end
