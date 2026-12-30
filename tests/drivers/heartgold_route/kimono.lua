-- Phases: masterball sisters belltower
-- SoulSilver: masterball sisters islands
-- After the Rising Badge: the Master Ball from Elm, the rival in Ecruteak City,
-- the five Kimono Girls in a row and the Clear Bell, then past both monks and
-- up the Bell Tower to its roof, where the Kimono Girls wait. Starts anywhere
-- the walker can reach New Bark Town from. Ends in Ecruteak's Center, before
-- the scene on the roof. In SoulSilver the tower is a return trip after Pewter.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local TOWN,BLACKTHORN,LAB,CITY,CENTER,MART,THEATER,STATION,HALL,TRAIL,ROOF=60,89,61,78,81,79,86,83,216,6,340
local floors={111,332,333,334,335,336,337,338,339,341}
local MASTER_BALL,RAINBOW_WING,CLEAR_BELL,FLY=1,483,474,421
-- Zuki, Naoko, Miki, Sayo and Kuni, as they come.
local sisters={162,160,164,161,163}

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local silver=game.version=="soulsilver"
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function shown(id)
    for _,obj in ipairs(game.world:objects(p.map)) do if obj.id==id then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  -- The Ice Path only leads one way, and the slopes of Route 45 are still
  -- closed. HM02 has been in the Bag since Cianwood City.
  local function fly(town)
    P.equip(FLY)
    local member=assert(P.knower(19),"Nobody knows Fly")
    local party=assert(P.openMenu(2).panel,"Party")
    if party.cursor%2~=member%2 then tap(member%2==0 and "right" or "left") end
    for _=1,3 do if party.cursor~=member then tap(party.cursor<member and "down" or "up") end end
    assert(party.cursor==member,"Party card "..member)
    tap("z")
    tap("left")
    for _=1,4 do
      local at=party.buttons[party.choice]
      if at and at.field and at.field.move==19 then break end
      tap("down")
    end
    tap("z")
    local map=game.menu
    local function ready() for _=1,120 do if map.fade or map.move then P.tick() end end end
    ready()
    local goal
    for _,row in ipairs(map.towns) do if row.map==town then goal=row end end
    for _=1,60 do
      local key=map.x<goal.x and "right" or map.x>goal.x and "left" or map.y<goal.y+2 and "down" or map.y>goal.y+2 and "up"
      if not key then break end
      tap(key);ready()
    end
    assert(map:destination()==goal,"No flight to map "..town)
    P.shot("fly")
    tap("z");tap("z")
    for _=1,60 do P.tick() end
    P.settle()
    assert(p.map==town,"Landed on map "..p.map)
  end
  local function rest() walk(CENTER,8,13,"up") end
  local phases={}
  phases.masterball={needs=function()
    assert(Profile.hasBadge(p,7) and var(0x4108)==8 and flag(silver and 0x94 or 0x93),"With the Rising Badge and the Director’s Wing")
  end,run=function()
    if not P.reachable(TOWN,684,395) then
      -- Out of the Center first.
      walk(BLACKTHORN,669,153)
      fly(TOWN)
    end
    walk(TOWN,684,395)
    moment("masterball",function() return p.map==LAB and Inventory.count(p,MASTER_BALL)>0 and game.dialog and not game:isPrinting() end)
    P.trigger(LAB,4,13)
    seen("the Master Ball")
    assert(P.at(LAB,4,7) and not shown(3),"The friend has gone")
    walk(LAB,4,6,"up")
    walk(CITY,397,176)
    moment("rival",function() return p.map==CITY and game.dialog and not game:isPrinting() and shown(6) end)
    P.trigger(CITY,397,174)
    seen("the rival")
    rest()
  end,after=function()
    assert(Inventory.count(p,MASTER_BALL)==1 and var(0x4108)==9 and flag(571),"The Master Ball")
    assert(var(0x4079)==4 and var(0x410C)==4 and flag(575) and not flag(572),"The Kimono Girls are waiting")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Ecruteak City")
  end}
  phases.sisters={needs=phases.masterball.after,run=function()
    -- There is no rest between the five.
    P.stock(MART,4,6,"left",{drinks=12,cures={"paralyze","burn"},revive=true})
    rest()
    for try=1,4 do
      local n=#P.log
      P.losing=true
      if try==1 then
        walk(CITY,397,176)
        moment("zuki",function() return p.map==THEATER and game.dialog and not game:isPrinting() end)
        P.trigger(THEATER,7,16)
        seen("Zuki")
      else walk(THEATER,7,7,"up") end
      P.losing=nil
      for i=n+1,#P.log do assert(P.log[i]==sisters[i-n],"Kimono Girl "..i-n) end
      if not P.lost then assert(#P.log==n+5,"All five");break end
      print("lost to the Kimono Girls",try,#P.log-n)
      assert(try<4 and p.map==CENTER and var(0x410C)==5 and not flag(silver and 0x104 or 0x103),"Back in the Center")
      P.stock(MART,4,6,"left",{drinks=12,cures={"paralyze","burn"},revive=true})
      rest()
    end
    assert(p.map==THEATER and not shown(10) and not shown(7),"They have left the theater")
    P.shot("alone")
    rest()
  end,after=function()
    assert(Inventory.count(p,silver and 503 or CLEAR_BELL)==1 and flag(silver and 0x104 or 0x103),"The Kimono Girls’ Bell")
    assert(var(0x410C)==6 and var(0x40FA)==1 and flag(576) and not flag(silver and 581 or 580),"The Kimono Girls await the ceremony")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Ecruteak City")
  end}
  phases.belltower={needs=function()
    if silver then
      assert(flag(0x93) and Inventory.count(p,RAINBOW_WING)==1 and not flag(0x108),"Rainbow Wing from Pewter")
    else phases.sisters.after() end
  end,run=function()
    walk(STATION,15,8,"up")
    P.shot("monk")
    walk(HALL,3,18)
    walk(TRAIL,24,12)
    P.shot("trail")
    walk(floors[1],8,13)
    P.trigger(floors[1],8,12)
    assert(p.map==floors[1] and var(0x40F3)==1,"Past the monk with the Rainbow Wing")
    P.shot("tower")
    for i,at in ipairs({{10,8},{14,25},{23,8},{7,8},{14,25},{7,19},{15,25},{11,23},{12,17}}) do
      walk(floors[i+1],at[1],at[2])
      P.shot("floor"..i+1)
    end
    walk(ROOF,15,22)
    P.shot("roof")
    assert(flag(0x105) and shown(0)~=silver and shown(4)~=silver and shown(5)==silver,
      silver and "Ho-Oh alone" or "Five Kimono Girls and no Ho-Oh yet")
    -- The monk of the station is back in his place, and must move once more.
    walk(STATION,15,6,"down")
    rest()
  end,after=function()
    assert(var(0x40F3)==1 and var(0x40FA)==(silver and 2 or 1) and flag(0x105) and not flag(0x108),"Before Ho-Oh")
    assert(Inventory.count(p,RAINBOW_WING)==1 and p.map==CENTER and p.hp==p.maxHp,"Rested in Ecruteak City")
  end}
  return phases
end
