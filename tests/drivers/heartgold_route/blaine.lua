-- Phases: cinnabar volcano ruins
-- Aside: passage articuno
-- Over the water to Cinnabar Island, where Blue sends the player on, Blaine's
-- Gym in the Seafoam Islands, and Blue again, who goes home to Viridian City.
-- Starts anywhere the walker can reach Pewter's Center from, with every Badge
-- of Kanto but Blaine's and Blue's; somebody knows Surf. Ends in Cinnabar's
-- Center. The asides start there too and want Strength: the only way from
-- Cinnabar to Fuchsia City is through the boulders of the Islands, and the
-- other one goes down to Articuno.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local PEWTER,MART,CENTER,ISLAND=475,474,508,57
local SEA,CAVES,GYM,ROAD,FUCHSIA=92,146,457,91,482
local B1F,B2F,B3F,B4F=453,454,455,456
local BLAINE,VOLCANO,EARTH,TM50=259,14,15,377
local HM04,SURF=423,57
-- Who stands in the way to Blaine, nearest first, and the flags that remember.
local helpers={{2,0x13E},{5,0x13B},{7,0x13D},{3,0x13F},{4,0x140},{6,0x13C}}

return function(game,P)
  local p,walk=P.player,P.walk
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(map,id)
    for _,o in ipairs(game.world:objects(map)) do if o.id==id then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function rested()
    walk(CENTER,8,13,"up")
    assert(p.hp==p.maxHp,"Rested on Cinnabar Island")
  end
  local function stock(least)
    if Fighter.supply(p)>=least then return end
    P.stock(MART,4,6,"left",{drinks=16,cures={},revive=true})
  end
  -- No Center is near, so here even the last drinks go.
  local function drink()
    local mon=p.party[1]
    while mon.hp*3<mon.maxHp*2 do
      local id=Fighter.sip(p,mon.maxHp-mon.hp)
      if not id then return end
      P.treat(id,1)
    end
  end
  local phases={}
  phases.cinnabar={needs=function()
    for badge=0,13 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(not Profile.hasBadge(p,VOLCANO) and var(0x4135)==6,"Six Badges of Kanto")
    assert(P.knower(SURF),"Surf")
    assert(not flag(0x128) and not flag(0x129),"Blue is on Cinnabar Island")
  end,run=function()
    walk(PEWTER,8,13,"up")
    stock(14)
    walk(ISLAND,1036,500)
    P.shot("island")
    assert(shown(ISLAND,0) and not shown(ISLAND,1),"Blue is there and Blaine isn't")
    moment("blue",function() return game.dialog and flag(0x128) end)
    walk(ISLAND,1036,495,"up")
    assert(not P.observe and flag(0x128) and not flag(0x129) and shown(ISLAND,0),"Blue wants to see seven Badges")
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and flag(0x128) and not flag(0x129),"Cinnabar's Center")
  end}
  phases.volcano={needs=phases.cinnabar.after,run=function()
    walk(CAVES,55,26)
    P.shot("seafoam")
    walk(GYM,16,24,"up")
    P.shot("gym")
    for i,h in ipairs(helpers) do
      P.tend()
      if not flag(h[2]) then P.meet(GYM,h[1]) end
      assert(flag(h[2]),"Helper "..h[1].." of Blaine")
      if i==1 then P.shot("aside") end
    end
    if p.hp*3<p.maxHp*2 then rested() end
    moment("blaine",function() return game.battle and game.battle.phase=="action" and not game.battle.anim end)
    -- A loss leads back to the last Center that counts, which is Pewter's.
    for try=1,4 do
      P.losing=true
      -- Who is out of the way shows only once the player is inside.
      walk(GYM,14,24)
      walk(GYM,13,13,"up")
      P.losing=nil
      if not P.lost then break end
      print("lost to Blaine",try)
      assert(try<4 and not Profile.hasBadge(p,VOLCANO),"Back in a Center")
      walk(PEWTER,8,13,"up")
      stock(12)
    end
    assert(P.log[#P.log]==BLAINE and Profile.hasBadge(p,VOLCANO) and var(0x4135)==7,"The Volcano Badge")
    assert(Inventory.count(p,TM50)>=1 and flag(0x17D),"TM50")
    P.shot("badge")
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and p.hp==p.maxHp,"Cinnabar's Center")
    assert(Profile.hasBadge(p,VOLCANO) and var(0x4135)==7 and flag(613) and flag(665) and not flag(666),"Route 19 is free")
  end}
  phases.ruins={needs=phases.volcano.after,run=function()
    walk(ISLAND,1036,496)
    assert(shown(ISLAND,0),"Blue is still there")
    moment("blue",function() return game.world:object(ISLAND,0).z>499 end)
    walk(ISLAND,1036,495,"up")
    assert(not P.observe and not shown(ISLAND,0) and flag(0x129),"Blue has gone home")
    P.shot("gone")
    rested()
  end,after=function()
    assert(P.at(CENTER,8,13) and flag(0x129) and flag(0x25A),"Cinnabar's Center")
    assert(var(0x4135)==7 and flag(760) and not flag(761),"Viridian's Gym is open")
    assert(not Profile.hasBadge(p,EARTH),"One Badge is left")
  end}
  -- In by the door on Cinnabar's side as far as the boulder that is in the
  -- way there, and past it.
  local function boulders()
    P.equip(HM04)
    walk(B1F,45,21)
    P.keys("NWWWWWNNN")
    P.talk("up")
    assert(flag(2402),"Strength is in use")
    P.shot("boulder")
    P.keys("NNWWSWWW")
    assert(P.at(B1F,35,17),"Past the first boulder")
  end
  local function able()
    assert(P.knower(SURF) and Inventory.count(p,HM04)==1 and Profile.hasBadge(p,VOLCANO),"Surf and Strength")
  end
  phases.passage={needs=able,run=function()
    boulders()
    P.keys("NWWWWNWNWWWWWWWWWWWWWWWWWNWWWWWSWWWNNNWNWNNWWWW")
    assert(p.map==CAVES,"Through to the other side")
    walk(SEA,1113,496)
    P.shot("west")
    walk(ROAD,1205,466)
    P.shot("route19")
    walk(FUCHSIA,8,13,"up")
  end,after=function()
    assert(P.at(FUCHSIA,8,13) and p.hp==p.maxHp,"Fuchsia's Center")
  end}
  -- The boulders of B1F, the ice of B2F with its trainers, the blocks of B3F,
  -- and two pools below, of which the second is Articuno's.
  phases.articuno={needs=function() able();assert(not flag(774),"Articuno is on its island") end,run=function()
    boulders()
    P.keys("NNNNNNNNWWWWW")
    if P.at(B1F,30,9) then P.talk("left") end -- a ball on the ledge
    walk(B2F,18,13)
    P.shot("ice")
    -- A battle would stop a slide in the wrong place.
    for _,id in ipairs({688,687,686}) do drink();P.beat(B2F,id) end
    walk(B3F,43,14)
    P.shot("blocks")
    P.keys("WWWWSSSSWWWSNWWSESWWNWSWWWWWWWSWWWWW")
    assert(P.at(B4F,12,20),"Past the blocks of ice")
    walk(B4F,28,14)
    P.shot("pool")
    walk(B2F,42,22)
    P.shot("bridge")
    walk(B4F,27,23)
    P.shot("articuno")
    drink()
    P.catching=true
    P.talk("up")
    P.catching=false
    assert(flag(774),"Articuno has left its island")
    P.shot("empty")
  end,after=function()
    assert(P.at(B4F,27,23) and flag(774),"Articuno's island")
  end}
  return phases
end
