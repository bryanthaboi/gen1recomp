-- The scenes that a Pokémon of an event sets off: 698, 778, 810 and 816 to
-- 820. Their film is 773, in Legend.lua.
local Movement = require("src.core.game4.field.Movement")
local EventMons = require("src.core.game4.EventMons")
local Mystri = require("src.core.game4.field.Legend.Mystri")
local TimeTravel = require("src.core.game4.field.Legend.TimeTravel")

local function ticks(n) coroutine.yield("wait",n/Movement.rate) end

return {ops={
  [698]={"FollowerPokeIsEventTrigger","bhh",run=function(s,event,slot,to)
    s:set(to,EventMons.trigger(s.p,event,s:get(slot)))
  end},
  [778]={"GiveSpikyEarPichu","",run=function(s) EventMons.spikyEared(s.cart,s.p) end},
  [810]={"CelebiTimeTravel","",run=function(s)
    s:flush()
    local travel = TimeTravel.start(s.game)
    ticks(TimeTravel.white)
    s.game.shade = {time=0, length=TimeTravel.whiter/Movement.rate, out=true, white=true}
    ticks(TimeTravel.length-TimeTravel.white)
    travel:stop()
  end},
  [816]={"UnownCircle","",run=function(s)
    s:flush()
    Mystri.on(s.game):whirl()
    ticks(Mystri.circle)
  end},
  [817]={"SinjohGetEggCutscene","b",run=function(s,which)
    s:flush()
    Mystri.on(s.game):lay(which)
    ticks(Mystri.egg)
    Mystri.on(s.game):clear()
  end},
  -- Mystri.enter puts the pictures there, once the map is ready.
  [818]={"MystriStageGymmickInit","",run=function() end},
  [819]={"SinjohFreezeAllModels","",run=function(s) Mystri.on(s.game):rest() end},
  [820]={"SinjohSetChosenLegend","b",run=function(s,choice)
    s:flush()
    ticks(Mystri.on(s.game):choose(choice))
  end},
}}
