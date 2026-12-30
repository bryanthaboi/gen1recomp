-- Phases: mineral
-- Olivine Gym: two guests, and Jasmine with her Steelix.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local TM23=350

return function(_,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  return {mineral={needs=function()
    assert(p.map==226 and var(0x410E)==1 and not flag(473) and not Profile.hasBadge(p,5),"Jasmine waits")
  end,run=function()
    P.stock(227,4,6,"left",{drinks=8,cures={"paralyze"},revive=true})
    walk(138,6,26)
    P.shot("gym")
    walk(138,6,22)
    assert(var(0x410E)==2,"Past the first guest")
    walk(138,6,14)
    assert(var(0x410E)==3,"Past the second")
    walk(138,6,6)
    P.shot("jasmine")
    P.talk("up")
    assert(P.log[#P.log]==33,"Jasmine")
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Jasmine")
    walk(226,8,13,"up")
  end,after=function()
    assert(Profile.hasBadge(p,5) and flag(0xC2) and Inventory.count(p,TM23)==1,"Mineral Badge and TM23")
    assert(p.badges>=5 and var(0x4134)>=2,"One more towards the Radio Tower")
    assert(p.map==226 and p.hp==p.maxHp,"Olivine Center")
  end}}
end
