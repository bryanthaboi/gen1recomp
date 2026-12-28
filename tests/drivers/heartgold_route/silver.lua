-- Phases: foot caves
-- Route 28 and Mt. Silver: the Center at its foot, the house behind the tree if
-- somebody can Cut it, then through the caves with Surf, Waterfall and Rock
-- Climb to Moltres and the Expert Belt, and up to the Summit. Starts anywhere
-- the walker can reach Route 28 from, once Professor Oak has given HM08 away.
-- Ends in the snow of the Upper Mountainside, before the last cave.
local Inventory=require("src.core.game4.Inventory")
local Maps=require("src.core.game4.Maps")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local MART,R28,HOUSE,MOUNTAIN,CENTER=500,32,510,90,514
local CAVE,UPPER,BELT,MOLTRES,SECOND=122,459,461,462,463
local HM08,CUT,SURF,FALLS,CLIMB,TM47=427,15,57,127,431,374

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  -- Takes a Ball from the ground, from whichever side can be reached.
  local function take(map,x,z,item)
    local before=Inventory.count(p,item)
    for _,side in ipairs({{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}) do
      if game.world:canStand(map,x+side[1],z+side[2]) then walk(map,x+side[1],z+side[2],side[3]);break end
    end
    assert(Inventory.count(p,item)==before+1,"Item "..item.." on map "..map)
  end
  local phases={}
  phases.foot={needs=function()
    assert(flag(0x12B) and var(0x4110)==2 and Inventory.count(p,HM08)==1,"The guard lets the player through to Mt. Silver")
    assert(p.badges==16 and P.knower(SURF) and P.knower(FALLS),"All sixteen Badges, Surf and Waterfall")
  end,run=function()
    if not P.knower(CLIMB) then P.equip(HM08) end
    -- Nobody sells anything on the mountain.
    if Fighter.supply(p)<20 and Maps[MART] then P.stock(MART,4,6,"left",{drinks=20,cures={},revive=true}) end
    walk(R28,882,267,"up")
    P.shot("route28")
    if P.knower(CUT) and not flag(0x137) then
      walk(HOUSE,5,6,"up")
      assert(Inventory.count(p,TM47)>=1 and flag(0x137),"A present for keeping quiet")
      P.shot("house")
    end
    walk(MOUNTAIN,820,267)
    P.shot("mountain")
    rest()
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp and flag(0x9C6) and P.knower(CLIMB),"Rested at the foot of Mt. Silver")
  end}
  phases.caves={needs=phases.foot.after,run=function()
    walk(MOUNTAIN,811,262)
    walk(CAVE,40,59)
    P.shot("cave")
    take(CAVE,54,15,23)
    P.tend()
    take(BELT,5,4,268)
    P.tend()
    walk(MOLTRES,10,11)
    P.shot("moltres")
    local wins=p.wins
    walk(MOLTRES,10,10,"up")
    assert(flag(775) and p.wins>=wins,"Moltres is gone")
    P.tend()
    take(SECOND,17,11,41)
    P.tend()
    walk(UPPER,14,40)
    P.shot("snow")
  end,after=function()
    assert(p.map==UPPER and P.at(UPPER,14,40),"In front of the last cave")
  end}
  return phases
end
