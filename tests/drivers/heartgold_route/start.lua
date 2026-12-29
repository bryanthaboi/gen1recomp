-- Phases: gym south return
-- New Bark Town to the Zephyr Badge, on to Route 33, and back to Violet City.
local SaveData=require("src.core.SaveData")
local Checkpoints=require("tests.drivers.heartgold_route.checkpoints")
local Rules=require("src.core.game4.battle.Rules")

return function(game,P,opts)
  local p,world,starter,lyra=P.player,game.world,opts.starter,opts.lyra
  local tap,shot,settle,walk=P.tap,P.shot,P.settle,P.walk
  local phases={}
  local function verifyGym(player)
    assert(player.starter==starter and #player.party==2 and player.caught[tostring(player.party[2].species)])
    assert(player.dex and player.gear and player.shoes and player.eggReturned and player.towerCleared)
    assert(player.badges==1 and player.inventory["378"]==1 and player.inventory["397"]==1)
    assert(player.map==135 and player.liftUp and player.x==15 and player.z==5)
  end
  local function blocked(x)
    walk(36,x,304)
    tap("down");settle()
    assert(p.map==36 and p.x==x and p.z==303 and not p.inventory["239"],
      "Route 32 guard must send the player north before the Egg")
  end
  local function wild(map,x,z)
    local wins
    P.wildMap=nil
    -- A trainer who looks this way may step in first.
    for _=1,4 do
      walk(map,x,z-1)
      wins=p.wins
      world.random=function() return 1 end
      walk(map,x,z)
      world.random=P.quiet
      if P.wildMap then break end
    end
    assert(P.wildMap==map and p.wins==wins+1,"Expected a wild victory on map "..map)
  end
  local function center()
    walk(169,8,13,"up")
    assert(p.spawn==28 and p.hp==p.maxHp,"Route 32 healing and respawn point")
    for _,mon in ipairs(p.party) do
      if not mon.egg then
        assert(mon.hp==mon.maxHp and not mon.status,"Nurse did not heal the party")
        for _,id in ipairs(mon.moves) do
          local move=Rules.move(game.cart,id,{},mon.ppUps)
          assert(mon.pp[move.key]==move.maxPP,"Nurse did not restore PP")
        end
      end
    end
    walk(169,4,16,"up")
    walk(169,2,18,"left")
    assert(p.inventory["445"]==1 and p.inventory["494"]==2,"Old Rod and Lure Balls")
  end
  local function endpoint()
    assert(p.map==37 and p.x==448 and p.z==469,"Route 33 checkpoint")
    assert(p.starter==starter and p.badges==1 and p.party[3].egg and p.party[4].species==95)
    assert(p.spawn==28 and p.inventory["239"]==1 and p.inventory["445"]==1 and p.inventory["494"]==2)
    assert(p.inventory["79"]==1 and p.inventory["3"]==1,"Route and cave pickups")
    assert(p.trainers["49"] and p.trainers["25"] and p.trainers["61"],"Missing trainer victories")
  end
  phases.gym={needs=function() end,run=function()
    walk(61,8,5,"up")
    assert(p.starter==starter and p.sprite==(lyra and 97 or 0))
    walk(63,5,7,"right")
    assert(p.gear and p.bag)
    walk(33,654,387,"up")
    assert(p.inventory["17"]==6 and p.taken["33:8"])
    walk(143,5,8)
    assert(p.dex and p.shoes)
    walk(61,4,11)
    assert(p.eggReturned)
    walk(33,665,403)
    assert(p.inventory["4"]==5)
    P.catching=true
    world.random=function() return 1 end
    tap("down");settle()
    assert(#p.party==2 and p.inventory["4"]==4,("Catch failed: party %d, %s Poké Balls"):format(#p.party,tostring(p.inventory["4"])))
    world.random=P.quiet
    -- The menu and the Bag open where they were left, if used on the way.
    P.openMenu(2);shot("party");tap("x");shot("menu")
    tap("down");tap("z")
    while game.menu.panel.pocket~=1 do tap("q") end
    for i=1,8 do
      assert(game.menu.panel.pocket==i)
      if i==3 or i==4 then shot("bag_"..i) end
      tap("e")
    end
    tap("x");tap("up");tap("z");tap("x");tap("x")
    walk(68,4,6,"left")
    assert(P.bought)
    walk(69,8,13,"up")
    assert(p.hp==p.maxHp)
    walk(69,4,9,"up")
    P.storage=1
    walk(69,11,13,"up")
    assert(P.storage==3)
    walk(158,8,13,"up")
    blocked(475)
    walk(156,12,10,"up")
    assert(p.towerCleared and p.inventory["397"]==1)
    shot("tower")
    walk(158,8,13,"up")
    -- Exercise evolution on all three branches. Recover PP between
    -- training sessions and on the way back to the Gym.
    -- Falkner's Pidgeotto knows what to use against a Bayleef.
    local evolve=({[152]=19,[158]=18})[starter]
    if evolve then
      P.train(evolve,155,5,8,92,function() walk(158,8,13,"up") end)
      assert(p.party[1].species==starter+1)
    end
    walk(135,15,5,"up")
    assert(P.healed)
    verifyGym(p)
    shot("gym")
  end,after=function()
    print(game.label..": route, catching, inventory, trainers, tower and badge passed")
  end}
  phases.south={needs=function()
    verifyGym(p)
    shot("continue")
    P.openMenu(6);tap("z")
    assert(game.menu.saving.overwrite)
    tap("x")
    assert(not game.menu.saving)
    tap("x")
    print(game.label..": Continue restored the Violet Gym save")
  end,run=function()
    blocked(476)
    walk(157,6,9,"up")
    assert(#p.party==3 and p.party[3].egg and p.party[3].species==175)
    -- Restock Potions for the longer crossing.
    for _=1,3 do walk(157,4,6,"left") end
    walk(158,8,13)
    assert(p.vars[tostring(0x4074)]==4)
    print(game.label..": Elm's call, Togepi Egg and Kimono Girl passed")
    walk(35,520,275)
    local rolls=0
    world.random=function()
      rolls=rolls+1
      return rolls==3 and 65 or 1
    end
    P.catching=true
    walk(35,520,276)
    world.random=P.quiet
    assert(p.party[4] and p.party[4].species==69)
    walk(162,2,6,"up")
    assert(p.party[4].species==95 and p.party[4].nickname=="Rocky" and p.party[4].item==156)
    print(game.label..": Route 31 capture and Violet City Onix trade passed")
    walk(158,8,13,"up")
    walk(36,475,305)
    assert(p.inventory["239"]==1,"Route 32 guard did not give Miracle Seed")
    wild(36,475,313)
    walk(36,470,327)
    P.beat(36,49)
    assert(p.trainers["49"],"Missed Youngster Albert")
    walk(36,456,336,"down")
    center()
    wild(99,21,51)
    walk(99,19,51)
    P.beat(99,25)
    assert(p.trainers["25"],"Missed Hiker Russel")
    walk(99,28,72,"right")
    wild(37,463,472)
    walk(37,458,466)
    P.beat(37,61)
    walk(37,448,469)
    endpoint()
  end,after=function()
    print(game.label..": Route 32, Center, Union Cave and Route 33 boundary passed")
  end}
  -- Leaves no save of its own.
  phases["return"]={unsaved=true,needs=function() end,run=function()
    -- F6 persists a full options snapshot. It must keep the original Gym
    -- save and every later checkpoint, even if the active ID isn't highest.
    local dual=game.dualScreen
    tap("f6")
    assert(game.dualScreen~=dual)
    tap("f6")
    assert(game.dualScreen==dual)
    Checkpoints.verify(opts.initial,Checkpoints.read(love.filesystem),opts.phase)
    assert(SaveData.activeSlot(game.version)==opts.initial.active,"Wrong active checkpoint")
    verifyGym(SaveData.decode(assert(SaveData.readSlotSource(game.version,opts.initial.list[1]))))
    endpoint()
    print(game.label..": F6 retained the original Gym and active Route 33 saves")
    local wins=p.wins
    walk(37,458,466)
    assert(p.wins==wins,"Route 33 trainer challenged twice")
    walk(99,29,72) -- Great Ball tile must now be walkable.
    walk(99,19,51)
    center()
    walk(36,456,337) -- Repel tile.
    walk(36,475,305)
    assert(p.inventory["239"]==1,"Duplicate Miracle Seed")
    walk(158,8,13,"up")
    assert(p.spawn==3 and p.hp==p.maxHp)
    print(game.label..": Route 33 Continue, Union Cave return and backtrack to Violet passed")
  end,after=function() end}
  return phases
end
