-- Phases: celadon slope erika
-- Celadon City after the League: the store, the flats and the roof room, then
-- over Cycling Road to Route 18 and back, whose bikers are good practice, and
-- last the trees of the Gym and Erika.
-- Starts anywhere the walker can reach Celadon's Center from. Somebody in the
-- party has to know Cut, or be able to learn it. Ends in that Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CITY,CENTER,GYM,STORE,ROOF=55,393,395,371,380
local FLATS,FREAK,LEFT,RIGHT=376,378,443,444
local EAST,GATE,WEST,ROAD,SOUTH,SOUTHGATE=422,421,24,25,26,423
local TWINS,ERIKA,BADGE,TM19,TM67,TM72=326,256,11,346,394,399
local LOCK=0x149

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function count(id) return p.inventory[tostring(id)] or 0 end
  local function rest() walk(CENTER,8,13,"up") end
  local function stock(least)
    if least and Fighter.supply(p)>=least then return end
    P.stock(STORE,14,8,"right",{drinks=12,cures={},revive=true})
    rest()
  end
  local function helped()
    for i=2,#p.party do if p.party[i].level>=45 and p.party[i].hp>0 and not p.party[i].egg then return true end end
  end
  -- A bicycle rolls on a little after the last key.
  local function still()
    for _=1,120 do P.tick();P.settle();if not (game.bike and game.bike.moving) then return end end
    error("It rolls on")
  end
  local function bicycle()
    still()
    local bag=P.openBag(450)
    tap("z")
    assert(bag.actions[1]==(p.travel=="bike" and 6 or 0),"Walk or Use")
    tap("z")
    P.settle()
    if game.menu then P.closeMenu() end
  end
  -- Somebody who wants a word, or a battle.
  local function stopped() return game.events.thread or game.battle or game.dialog end
  -- One tile with the key held down. On the slope a tap isn't enough: the
  -- bicycle rolls back between two of them.
  local function hold(dir)
    local map,x,z=p.map,p.x,p.z
    game:keypressed(dir)
    for _=1,120 do
      P.tick()
      if stopped() or p.map~=map or p.x~=x or p.z~=z then break end
    end
    game:keyreleased(dir)
    if stopped() or game.fade then P.settle();P.tend() end
  end
  local function climb(map,x,z)
    -- Searching takes a while. Only do so again off the path.
    local path,at
    for _=1,900 do
      if P.at(map,x,z) then return end
      if path and path[at] and P.at(path[at].to.map,path[at].to.x,path[at].to.z) then at=at+1
      else path,at=P.path(map,x,z,nil,true),1 end
      if path and path[at] then hold(path[at].dir) else P.tick() end
    end
    error(("Never got up to %d/%d/%d from %d/%d/%d"):format(map,x,z,p.map,p.x,p.z))
  end
  -- Rides a lift from the tile in front of its door. The left one shows a list
  -- of floors, the right one only asks.
  local function lift(id,row,to)
    P.choose=row and function(list)
      return list.cursor==row and "z" or P.toRow(list,row)
    end
    P.press("up")
    P.choose=nil
    assert(p.map==id,"Inside the lift")
    P.shot("lift"..to)
    walk(id,3,5)
    P.press("down")
    if p.map==id then P.press("down") end
    assert(p.map==to,"The lift arrived at "..to..", not "..p.map)
  end
  local phases={}

  phases.celadon={needs=function()
    assert(flag(2404),"The League is behind us")
    for badge=0,7 do assert(Profile.hasBadge(p,badge),"Badge "..badge) end
    assert(not Profile.hasBadge(p,BADGE),"No Rainbow Badge yet")
    -- A starter alone wins from 59 on, but Erika's Grass is hard on Feraligatr.
    assert(p.party[1].level>=(p.starter==158 and 65 or 59),"The lead is strong enough")
  end,run=function()
    rest()
    P.shot("rested")
    P.equip(420)
    walk(CITY,1196,226,"left")
    assert(count(TM67)==1,"TM67")
    stock()
    P.shot("stocked")
    -- The left lift of the flats goes to Game Freak, the right one to the roof.
    walk(FLATS,3,3)
    lift(LEFT,2,FREAK)
    P.meet(FREAK,3)
    P.shot("gamefreak")
    walk(FREAK,3,3)
    lift(LEFT,1,FLATS)
    -- That one is reached over the stairs only.
    walk(FLATS+1,7,3)
    lift(RIGHT,nil,FLATS+3)
    -- The man in the room has a story by night.
    walk(ROOF,5,6,"right")
    P.shot("roof")
    walk(FLATS+3,6,5)
    lift(RIGHT,nil,FLATS+1)
    rest()
  end,after=function()
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Celadon")
    assert(p.spawn==19,"Celadon is where one wakes up")
  end}

  phases.slope={needs=phases.celadon.after,run=function()
    assert(count(450)==1,"The Bicycle")
    walk(GATE,6,7)
    P.press("left")
    assert(P.at(GATE,6,7) and not flag(LOCK),"Not on foot")
    P.shot("refused")
    bicycle()
    assert(p.travel=="bike","On the Bicycle")
    climb(GATE,5,7)
    assert(flag(LOCK) and game.bikeLocked,"Locked")
    still()
    -- The Bag says no now.
    P.openBag(450);tap("z");tap("z")
    P.shot("locked")
    P.closeMenu();P.settle()
    assert(p.travel=="bike","Still on it")
    climb(ROAD,1131,302)
    -- Hands off.
    local top=p.z
    for _=1,3000 do
      P.tick()
      if stopped() then P.settle();P.tend() end
      if p.map~=ROAD or p.z>top+60 then break end
    end
    assert(p.travel=="bike" and p.z>top+30,"It rolls by itself")
    P.shot("rolling")
    climb(SOUTHGATE,2,7)
    P.shot("south")
    climb(SOUTHGATE,9,7)
    assert(not flag(LOCK) and not game.bikeLocked,"Free again")
    bicycle()
    assert(not p.travel,"On foot")
    walk(SOUTH,1164,426)
    walk(SOUTHGATE,6,7)
    bicycle()
    -- Up the road again, not round by Lavender Town.
    climb(ROAD,1131,302)
    climb(WEST,1150,276)
    climb(GATE,9,7)
    bicycle()
    walk(EAST,1160,276)
    rest()
  end,after=function()
    assert(not p.travel and not flag(LOCK) and not game.bikeLocked,"On foot")
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Celadon")
  end}
  phases.erika={needs=phases.slope.after,run=function()
    stock(8)
    walk(GYM,7,45)
    P.shot("gym")
    assert(not P.reachable(GYM,7,4),"Trees in the way")
    for _,id in ipairs({356,TWINS,336,346}) do
      -- The twins' two Pokémon are too much for a lead without real help.
      if id~=TWINS or helped() then
        P.beat(GYM,id)
        if p.hp*3<p.maxHp*2 then rest() end
      end
    end
    -- Avalanche from the store, for a Water type among Erika's Grass, rather
    -- than Thrash or Superpower, which cost it more than they do.
    if Inventory.canTeach(game.cart,TM72,p.party[1]) and p.money>=3000 then
      P.shopping=TM72
      walk(STORE+1,17,6,"up")
      P.shopping=nil
      local forget
      for _,move in ipairs(p.party[1].moves) do if move==37 or move==276 then forget=move end end
      -- Else Earthquake, which does little to anybody in this Gym.
      for _,move in ipairs(p.party[1].moves) do if move==89 then forget=forget or move end end
      -- Four hidden machines leave no room for it.
      local free=forget or #p.party[1].moves<4
      for _,move in ipairs(p.party[1].moves) do free=free or not Inventory.locked(move) and not (P.keep and P.keep[move]) end
      if free then P.teach(TM72,1,forget) end
    end
    stock(8)
    rest()
    for try=1,3 do
      walk(GYM,7,4)
      P.shot("erika")
      P.losing=true
      tap("up");P.settle();tap("z");P.settle()
      P.losing=nil
      assert(P.log[#P.log]==ERIKA,"Erika")
      if not P.lost then break end
      print("lost to Erika",try)
      assert(try<3 and p.map==CENTER and not Profile.hasBadge(p,BADGE),"Back in the Center")
      stock()
    end
    P.shot("badge")
    local n=#P.log
    P.talk("up")
    assert(#P.log==n,"No second fight with Erika")
    rest()
  end,after=function()
    assert(Profile.hasBadge(p,BADGE) and count(TM19)>0,"The Rainbow Badge and TM19")
    for _,id in ipairs({356,336,346}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(p.map==CENTER and p.hp==p.maxHp,"Rested in Celadon")
  end}

  return phases
end
