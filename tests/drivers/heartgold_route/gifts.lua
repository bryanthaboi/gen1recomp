-- Phases: presents deliver shrine stone ranger
-- The Mystery Gifts, from the title's menu to what they lead to: Celebi from a
-- shop, the Enigma Stone over the server and an Egg from a Pokémon Ranger, the
-- deliveryman in Olivine's Mart, the shrine in Ilex Forest, the museum in
-- Pewter City and what hatches. Starts anywhere the walker can reach Olivine City from.
local Inventory=require("src.core.game4.Inventory")
local MysteryGift=require("src.core.game4.MysteryGift")
local SaveData=require("src.core.SaveData")
local Shiny=require("src.core.game4.battle.Shiny")
local CENTER,MART,FOREST,MUSEUM=236,227,117,471
local PEWTER,LATI=51,0x4083
local CELEBI,MANAPHY,ENIGMA=251,490,536

return function(game,P)
  local tap,tick,walk=P.tap,P.tick,P.walk
  local function wait(what,why)
    for _=1,20000 do if what() then return end tick() end
    error("Nothing came of it: "..why)
  end
  -- A key for the Mystery Gift menu, which looks once every other frame.
  local function press(...)
    for _,key in ipairs({...}) do tap(key);for _=1,6 do tick() end end
  end
  -- From the opening to the main menu, without a key too many.
  local function menu()
    wait(function()
      local title=game.title
      if title.mode=="menu" then return true end
      if not title.exitAt then tap("z") end
    end,"the main menu")
  end
  local function calm() for _=1,40 do tick() end end
  -- Off and on again: what the game has now is what is on the disk.
  local function restart()
    game:restart()
    menu()
  end
  local function continue()
    wait(function() if not game.title then return true end tap("z") end,"Continue")
    P.start(game.player)
    P.settle()
  end
  -- One gift by its line in the menu of ways and its place in the list there.
  local function receive(way,id)
    local before=game.title
    assert(game.title.mode=="menu" and game.title.save.dex,"MYSTERY GIFT is in the main menu")
    tap("down");tap("down");tap("z")
    local app=assert(game.pc,"The Mystery Gift menu")
    calm()
    P.shot("menu"..id)
    press("z")
    for _=2,way do press("down") end
    press("z","z")
    wait(function() return app.list and app.list.moved end,"the gifts of this way")
    P.shot("list"..id)
    while app.list.items[app.list.at][2].id~=id do press("down") end
    press("z","z")
    wait(function() return app.arrow end,"the gift")
    P.shot("gift"..id)
    -- Where to fetch it, its card if it has one, and the game starts over.
    wait(function()
      if game.title~=before then return true end
      if app.card then P.shot("card"..id) end
      press("z")
    end,"the start")
    menu()
    local kept=game.title.save.mysteryGift
    assert(kept.received[tostring(id)],"Gift "..id.." is in the save")
  end
  local function again()
    -- Saves over the slot of this phase, by the menu.
    P.openMenu(6)
    tap("z")
    if game.menu and game.menu.saving.overwrite then tap("z") end
    assert(not game.menu,"The game did not finish saving")
    love.filesystem.remove("saves/"..game.version.."/"..P.loaded..".lua.bak") -- a checkpoint has none
  end

  -- Those who know the least of use go into the Box, down to so many.
  local function room(left)
    local p=P.player
    while #p.party>left do
      local spare
      for i=2,#p.party do
        local useful=p.party[i].egg
        for _,move in ipairs(p.party[i].moves) do
          local others=0
          for j,other in ipairs(p.party) do
            for _,m in ipairs(other.moves) do if j~=i and m==move then others=others+1 end end
          end
          if Inventory.locked(move) and others==0 then useful=true end
        end
        if not useful and (not spare or p.party[i].level<p.party[spare].level) then spare=i end
      end
      if not spare then break end
      walk(CENTER,8,13,"up")
      local n=#p.party
      P.stow,P.storage=spare,1
      walk(CENTER,11,13,"up")
      assert(#p.party==n-1,"Into the Box")
    end
  end

  local phases={}
  phases.presents={unsaved=true,needs=function()
    local kept=P.player.mysteryGift
    assert(P.player.dex and not (kept and next(kept.received)),"With a Pokédex and without any gift")
  end,run=function()
    -- The gifts go into a slot of their own.
    P.save()
    P.loaded=SaveData.activeSlot(game.version)
    require("src.online.GiftFeed").fetch=function() return {status="ok",gifts=MysteryGift.list} end
    restart()
    receive(2,62)
    receive(3,54)
    receive(1,2001)
    continue()
    again()
  end,after=function()
    local kept=P.player.mysteryGift
    assert(kept.cards["1"].id==62 and kept.cards["2"].id==54 and not kept.cards["3"],"Two cards")
    assert(kept.gifts["1"].id==62 and kept.gifts["2"].id==54 and kept.gifts["3"].id==2001,"Three presents")
  end}
  phases.deliver={needs=phases.presents.after,run=function()
    local p=P.player
    room(4)
    print("room for "..6-#p.party)
    walk(MART,2,9)
    P.shot("man")
    P.talk("up")
    local mon=p.party[#p.party]
    assert(mon.species==CELEBI and mon.ot=="WIN2011" and mon.fateful and not Shiny.of(p,mon),"Celebi")
    P.talk("up")
    assert(Inventory.count(p,ENIGMA)==1,"The Enigma Stone")
    local n=#p.party
    P.talk("up")
    if n<6 then assert(p.party[n+1].egg and p.party[n+1].species==MANAPHY,"The Egg")
    else assert(MysteryGift.next(p).id==2001,"The Egg waits for room") end
    P.shot("egg")
  end,after=function()
    local p=P.player
    assert(Inventory.count(p,ENIGMA)==1 and p.caught[tostring(CELEBI)],"With Celebi and the stone")
  end}
  phases.shrine={needs=phases.deliver.after,run=function()
    local p=P.player
    for i,mon in ipairs(p.party) do if mon.species==CELEBI then P.lead(i) break end end
    assert(p.party[1].species==CELEBI,"Celebi leads")
    walk(FOREST,16,56)
    P.shot("shrine")
    local fights=#P.log
    P.talk("up")
    P.shot("back")
    assert(#P.log==fights+1,"Giovanni fought")
  end,after=function() assert(P.player.map==FOREST,"Back in Ilex Forest") end}
  -- Steven waits in the museum for whoever has the stone, and the Pokémon in it
  -- wakes up outside.
  phases.stone={needs=phases.deliver.after,run=function()
    local p=P.player
    P.trigger(MUSEUM,25,7)
    P.shot("steven")
    assert(p.vars[tostring(LATI)]==2,"Steven goes ahead")
    walk(PEWTER,1041,83)
    assert(p.vars[tostring(LATI)]==3,"Steven outside")
    P.shot("latios")
    local fights=#P.log
    P.meet(PEWTER,9)
    assert(#P.log==fights+1 and P.pictured.foe.species==(game.version=="soulsilver" and 380 or 381)
      and P.pictured.foe.level==40,"Enigma Stone encounter at level 40")
    P.shot("after")
  end,after=function()
    local p=P.player
    assert(p.map==PEWTER and p.vars[tostring(LATI)]>=4,"Enigma Stone encounter resolved")
  end}
  -- The Egg, once there is room for it, and what comes out of it.
  phases.ranger={needs=phases.stone.after,run=function()
    local p=P.player
    local function egg() for _,mon in ipairs(p.party) do if mon.species==MANAPHY then return mon end end end
    if not egg() then
      -- Celebi has seen its shrine and may rest.
      local best=1
      for i,mon in ipairs(p.party) do if mon.level>p.party[best].level then best=i end end
      P.lead(best)
      room(5)
      walk(MART,2,9)
      P.talk("up")
    end
    local mon=assert(egg(),"The Egg")
    assert(mon.egg and mon.fateful and mon.eggLocation==3001,"From a Pokémon Ranger")
    for _=1,40 do
      if not mon.egg then break end
      walk(CENTER,8,13,"up")
      walk(MART,4,9)
    end
    assert(not mon.egg and mon.level==1 and not Shiny.of(p,mon),"Manaphy")
    P.shot("manaphy")
  end,after=function()
    assert(P.player.caught[tostring(MANAPHY)] and not MysteryGift.next(P.player),"All presents were fetched")
  end}
  return phases
end
