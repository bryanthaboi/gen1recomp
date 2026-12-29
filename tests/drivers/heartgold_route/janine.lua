-- Phases: silence soul
-- From the gate between Routes 11 and 12, over the Silence Bridge and down the
-- coast to Fuchsia City, with the Super Rod and Suicune on the way, then the
-- Gym with its unseen walls. Starts anywhere the walker can reach Route 12
-- from, once Kanto is open. Ends in Fuchsia's Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Walls=require("src.core.game4.FuchsiaGym")
local ROUTE12,ROUTE14,HOUSE,CITY,CENTER,MART,GYM=20,22,533,56,482,478,480
local JANINE,TM84,ROD,SOUL=257,411,447,12
-- Suicune shows itself once it has been seen in Vermilion City.
local SUICUNE,GONE=0x4086,672
-- The pupils in Janine's clothes, and as they are.
local pupils={{suit=8,own=1},{suit=7,own=5},{suit=9,own=4},{suit=6,own=0}}

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function lit()
    local any=false
    Walls.each(game.world,p.map,game.time,function(_,_,_,n) any=any or n>3 end)
    return any
  end
  local function shown(id)
    for _,o in ipairs(game.world:objects(p.map)) do if o.id==id then return true end end
    return false
  end
  local function sudowoodo()
    for i,mon in ipairs(p.party) do if mon.species==185 then return i end end
  end
  local phases={}
  phases.silence={needs=function()
    assert(flag(2404) and not Profile.hasBadge(p,SOUL),"In Kanto, before Janine")
    assert(P.path(ROUTE12,1410,303),"A way to Route 12")
  end,run=function()
    walk(ROUTE12,1410,303)
    P.shot("bridge")
    P.meet(HOUSE,0)
    P.shot("rod")
    if var(SUICUNE)==1 then
      walk(ROUTE14,1358,408)
      P.shot("suicune")
      moment("leaps",function() return game.world:object(ROUTE14,11).z<410 end)
      P.trigger(ROUTE14,1358,409)
      assert(not P.observe,"Never saw Suicune leap")
      assert(P.at(ROUTE14,1361,411) and var(SUICUNE)==0 and flag(GONE),"Eusine came too late")
    end
    walk(CENTER,8,13,"up")
    P.stock(MART,4,6,"left",{drinks=10,cures={"poison"},revive=true})
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(Inventory.count(p,ROD)==1 and var(SUICUNE)~=1,"The rod, and Suicune gone")
    assert(flag(0x9B7) and p.map==CENTER and p.hp==p.maxHp,"Rested in Fuchsia City")
  end}
  phases.soul={needs=phases.silence.after,run=function()
    walk(GYM,7,24)
    P.shot("gym")
    -- The wall that shuts the first corner. It flashes and is out again.
    walk(GYM,3,21)
    -- The first press may only turn the player.
    P.press("up")
    P.press("up")
    for _=1,60 do if not lit() then P.tick() end end
    assert(P.at(GYM,3,21) and lit(),"A wall that nobody sees")
    P.shot("wall")
    for _,one in ipairs(pupils) do
      assert(shown(one.suit) and not shown(one.own),"Another Janine")
      local n=#P.log
      P.meet(GYM,one.suit)
      assert(#P.log==n+1 and shown(one.own) and not shown(one.suit),"Unmasked")
      P.tend()
    end
    P.shot("pupils")
    walk(CENTER,8,13,"up")
    -- Poison is no fight for Meganium: Sudowoodo's rocks go first.
    local rocks=p.party[1].species==154 and sudowoodo()
    if rocks then P.lead(rocks) end
    P.meet(GYM,2)
    if rocks then P.lead(rocks) end
    assert(P.log[#P.log]==JANINE,"Janine")
    P.shot("badge")
    local n=#P.log
    P.meet(GYM,2)
    assert(#P.log==n,"No second fight with Janine")
    walk(CITY,1195,441)
    P.shot("city")
    walk(CENTER,8,13,"up")
  end,after=function()
    assert(Profile.hasBadge(p,SOUL) and Inventory.count(p,TM84)==1 and flag(0x12D),"Soul Badge and TM84")
    for id=614,617 do assert(not flag(id) and flag(id+4),"Everybody wears their own clothes") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Fuchsia City")
  end}
  return phases
end
