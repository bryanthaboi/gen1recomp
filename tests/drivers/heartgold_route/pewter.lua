-- Phases: pewter boulder mtmoon
-- Through Diglett's Cave and Viridian Forest to Pewter City, Brock, and the
-- rival inside Mt. Moon. Starts in Vermilion's Center, once Snorlax no longer
-- sleeps before the cave; the trees of Route 2 want Cut. A Typhlosion fetches
-- Dig from the store in Celadon first, for Brock's Rocks. Ends in Pewter's
-- Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local VERMILION,CAVE,R2,HOUSE,GATE,FOREST=358,106,414,417,418,147
local CITY,CENTER,MART,GYM,STORE=51,475,474,473,372
local R3,REST,MOON,INNER,SQUARE,SHOP=11,511,107,448,449,518
local BROCK,CUT=253,15
local TYPHLOSION,TM28,DIG,DOUBLEEDGE,OMASTAR,KABUTOPS=157,355,91,38,139,141
local NUGGET,SACREDASH,SILVERWING,TM80=92,44,482,407
local rivals={[152]=286,[155]=287}

return function(game,P)
  local p,walk=P.player,P.walk
  local silver=game.version=="soulsilver"
  local received=silver and 0x93 or 0x94
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function has(id) return Inventory.count(p,id) end
  local function knows(move)
    for _,id in ipairs(p.party[1].moves) do if id==move then return true end end
    return false
  end
  local function shown(map,id)
    for _,o in ipairs(game.world:objects(map)) do if o.id==id then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function rested() walk(CENTER,8,13,"up") end
  local function stock(least)
    if least and Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=12,cures={},revive=true})
    rested()
  end
  -- The third floor of the store in Celadon has the machine. The lead has
  -- fought with Fire until now.
  local function digger()
    if p.party[1].species~=TYPHLOSION or knows(DIG) or knows(89) then return end -- or Earthquake
    if has(TM28)==0 then
      P.shopping=TM28
      P.stock(STORE,17,6,"up")
      P.shopping=nil
    end
    P.teach(TM28,1,DOUBLEEDGE)
  end
  local phases={}
  phases.pewter={needs=function()
    assert(flag(0xF9) and flag(0x261) and not flag(0x968),"Snorlax is gone from Diglett's Cave")
    assert(p.party[1].level>=60,"The lead is strong enough")
    assert(Profile.hasBadge(p,1) and P.knower(CUT),"Somebody can cut the trees of Route 2")
    assert(not Profile.hasBadge(p,8) and not flag(received) and has(SACREDASH)==0,"Pewter is yet to come")
  end,run=function()
    if not P.at(VERMILION,8,13) then walk(VERMILION,8,13,"up") end
    digger()
    walk(CAVE,34,84)
    P.shot("cave")
    walk(R2,1048,138)
    P.shot("route2")
    local nuggets=has(NUGGET)
    P.meet(HOUSE,0)
    assert(has(NUGGET)==nuggets+1,"A Nugget from the house on Route 2")
    P.meet(GATE,0)
    assert(has(SACREDASH)==1,"The Sacred Ash from Oak's aide")
    P.shot("aide")
    walk(FOREST,32,75)
    P.shot("forest")
    for _,id in ipairs({695,696,697,698,699}) do P.tend();P.beat(FOREST,id) end
    assert(p.trainers["699"],"Everybody in Viridian Forest")
    walk(CITY,1048,108)
    P.shot("city")
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp,"Pewter Center")
    assert(has(SACREDASH)==1,"The Sacred Ash")
  end}
  phases.boulder={needs=phases.pewter.after,run=function()
    P.meet(CITY,0)
    assert(flag(received) and has(silver and 483 or SILVERWING)==1,"The other Wing")
    assert(not flag(silver and 0x242 or 0x243) and flag(silver and 0x244 or 0x245),"The other legendary awaits")
    P.shot("wing")
    stock(10)
    walk(GYM,7,26)
    P.shot("gym")
    for _,id in ipairs({685,308}) do P.tend();P.beat(GYM,id) end
    rested()
    -- After the Earth Badge he goes out to eat.
    assert(shown(GYM,1) or Profile.hasBadge(p,15),"Brock is in")
    local badges=p.badges
    moment("brock",function() return game.battle and game.battle.phase=="action" and not game.battle.anim end)
    -- Fire does little to his Rocks, and less in the sandstorm they raise.
    -- Dig hits those hard that the Fire cannot melt, and only takes a blow
    -- every other turn. The forecast knows nothing of its second half.
    local order=Fighter.order
    Fighter.order=function(b,state)
      for i,m in ipairs(b.moves) do
        if m.id==DIG and Fighter.usable(b.ally,m) and (b.foe.species==KABUTOPS or b.foe.species==OMASTAR)
            and b.ally.hp*5>b.ally.maxHp*3 then
          return {kind="fight",move=i,target=1,foe=b.foe},Fighter.duel(b.ally,b.foe)
        end
      end
      return order(b,state)
    end
    -- They can still win. Then it's back from the Center.
    for try=1,6 do
      P.losing=true
      P.meet(GYM,1)
      P.losing=nil
      if not P.lost then break end
      print("lost to Brock",try)
      assert(try<6 and p.map==CENTER and not Profile.hasBadge(p,8),"Back in the Center")
      stock()
    end
    Fighter.order=order
    assert(Profile.hasBadge(p,8) and p.badges==badges+1,"The Boulder Badge")
    assert(has(TM80)>=1 and flag(0x17F),"TM80")
    P.shot("badge")
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and Profile.hasBadge(p,8) and flag(received),"The Boulder Badge and the other Wing")
    assert(var(0x40F5)==0 and not flag(604),"The rival waits in Mt. Moon")
  end}
  phases.mtmoon={needs=phases.boulder.after,run=function()
    stock(8)
    for i,id in ipairs({378,15,379,549,547,548,318,550,551,552}) do
      P.tend();P.beat(R3,id)
      if i%2==0 then walk(REST,8,13,"up") end
    end
    local rival=rivals[p.starter] or 285
    for try=1,6 do
      walk(REST,8,13,"up")
      walk(R3,1172,103)
      P.shot("entrance")
      moment("rival",function() return game.battle and game.battle.phase=="action" and not game.battle.anim end)
      P.losing=true
      P.press("up")
      P.settle()
      P.losing=nil
      assert(not P.observe and P.log[#P.log]==rival,"The rival with the right Pokémon, "..rival)
      if not P.lost then break end
      print("lost to the rival",try)
      assert(try<6 and var(0x40F5)==0 and not flag(604),"He waits for another try")
      stock()
    end
    assert(p.map==MOON and var(0x40F5)==1 and flag(604) and not shown(MOON,0),"He has gone on")
    P.tend()
    walk(INNER,5,3)
    P.shot("inside")
    -- The Clefairy dance by night leads to another map of the same place.
    walk(INNER,5,5)
    P.press("down");P.press("down");P.settle()
    if p.map==SQUARE then
      P.shot("square")
      if game.world:object(SQUARE,0).x==19 then
        walk(SHOP,5,8)
        P.shot("shop")
      end
    else assert(p.map==513,"Mt. Moon Square") end
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp,"Pewter Center")
    assert(Profile.hasBadge(p,8) and var(0x40F5)==1 and var(0x40FC)==1 and flag(604),"The rival has been to Mt. Moon")
  end}
  return phases
end
