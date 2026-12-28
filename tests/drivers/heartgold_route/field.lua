-- Phases: ride dismount tune smash wooper surf ashore coast
-- Optional short trips from the party and items earned on the route.
local Inventory=require("src.core.game4.Inventory")

return function(game,P)
  local p,walk=P.player,P.walk
  local phases={}
  local function bicycle()
    local bag=P.openBag(450)
    P.tap("z")
    assert(bag.actions[1]==(p.travel=="bike" and 6 or 0),"Walk or Use")
    P.tap("z")
    P.settle()
    assert(not game.menu and Inventory.count(p,450)==1,"The Bicycle stays in the Bag")
  end
  local function riding()
    assert(P.at(78,394,184) and p.travel=="bike" and p.song==1013,"Riding in Ecruteak")
    assert(not game.follower and game:cast()[1].sprite==(p.sprite==97 and 98 or 21),"Rider without a partner")
  end
  phases.ride={needs=function()
    assert(p.map==81 and not p.travel and Inventory.count(p,450)==1,"Ecruteak Center on foot")
  end,run=function()
    walk(78,392,184)
    walk(78,393,184)
    local n=p.bikeSteps or 0
    bicycle()
    P.press("right")
    assert(p.bikeSteps==n+1,"One tile ridden")
    P.shot("bike")
  end,after=riding}
  phases.dismount={needs=riding,run=function()
    local n=p.bikeSteps
    P.shot("continued")
    P.press("right")
    assert(P.at(78,395,184) and p.travel=="bike" and p.bikeSteps==n+1,"Ride on after Continue")
    bicycle()
    P.press("right")
    P.shot("walk")
  end,after=function()
    assert(P.at(78,396,184) and not p.travel and not p.song and game:followerVisible(),"Partner back on foot")
  end}
  phases.tune={needs=function()
    assert(p.map==78 and p.radioCard and p.mapCard and not p.travel,"On foot with the Radio Card")
  end,run=function()
    local gear=assert(P.openMenu(4).panel)
    P.gearCard(gear,"radio")
    local radio=assert(gear.radio,"Radio Card")
    assert(radio.active and gear.tuning,"Radio card")
    P.shot("card")
    P.tap("z")
    assert(gear.tuning and radio.show=="music" and radio.signal==2 and p.radioX==112 and p.radioY==76,
      "Music station")
    P.shot("music")
    P.tap("z")
    for _=1,60 do P.tick() end
    assert(radio.show=="talk" and radio.signal==2 and radio.title and radio.lines[1],"Pokémon Talk")
    P.shot("talk")
    P.tap("x")
    assert(radio.active and not gear.tuning,"Back to the cards")
    P.closeMenu()
    if type(game.audio.id)=="number" then
      assert(game.audio.id==1103,"Pokémon Talk continues in the field")
      print("HeartGold: radio song",game.audio.id)
    end
  end,after=function()
    assert(p.radioCard and p.radioX==152 and p.radioY==76,"Tuned to Pokémon Talk")
  end}
  phases.smash={needs=function()
    assert(not p.travel and p.badgeSet["0"] and Inventory.count(p,425)==1,"Zephyr Badge and HM06")
  end,run=function()
    walk(73,503,262)
    P.talk("up")
    P.press("up")
    assert(not p.flags["16"] and P.at(73,503,262),"The rock still blocks the path")
    P.shot("rock")
    assert(p.party[4].species==95,"Rocky is fourth in the earned party")
    P.teach(425,4,300) -- replace Mud Sport
    -- Violet's first item roll is a Max Ether. P.quiet would always miss.
    local ethers=Inventory.count(p,39)
    game.world.random=function() return 1 end
    P.talk("up")
    game.world.random=P.quiet
    assert(Inventory.count(p,39)==ethers+1,"One Max Ether from the rock")
    P.press("up")
    P.shot("clear")
  end,after=function()
    assert(p.flags["16"] and P.at(73,503,261) and P.knows(249),"Standing on the smashed rock's tile")
  end}
  -- None of the five members of the Cyndaquil party can learn Surf.
  phases.wooper={needs=phases.smash.after,run=function()
    local hour=os.date("*t").hour
    assert(hour>=20 or hour<4,"Wooper comes out at night. Use --clock 21:00")
    assert(#p.party==5 and p.badgeSet["3"] and Inventory.count(p,422)==1,"Room for a Surf user")
    P.wild(36,474,292,194)
    P.teach(422,6)
    walk(73,483,232)
  end,after=function()
    assert(P.at(73,483,232) and P.knows(57) and p.party[6].species==194,"Wooper knows Surf")
    assert(not p.flags["16"],"The rock returns on re-entry")
  end}
  -- The eastern bank of Violet's pond is reachable on foot from Route 32.
  local function jump(name)
    local waiting=name=="boarding"
    P.observe=function()
      local mount=game.world.mount
      if not mount then return end
      assert(mount.x==482 and mount.z==232,"The mount waits on the water")
      if waiting then
        P.shot("waiting")
        waiting=false
      elseif (game:cast()[1].jump or 0)>=8 then
        P.shot(name)
        P.observe=nil
      end
    end
  end
  local function swim(dir,n)
    for _=1,n do assert(P.step(dir) and p.travel=="surf","Water step "..dir) end
  end
  local function onWater()
    assert(P.at(73,476,236) and p.travel=="surf" and game:cast()[1].surf,"Surf on Violet's pond")
    assert(not game.follower and not game.world.mount,"Riding alone")
  end
  phases.surf={needs=phases.wooper.after,run=function()
    P.press("left")
    assert(P.at(73,483,232),"On the bank")
    P.shot("bank")
    jump("boarding")
    P.tap("z");P.settle()
    assert(not P.observe and P.at(73,482,232) and p.travel=="surf","Boarded")
    swim("down",4);swim("left",6)
    P.shot("left")
    swim("right",1);P.shot("right")
    swim("left",1);swim("up",1);P.shot("up")
    swim("down",1)
    -- Take two views half a bobbing cycle apart (24 updates at 60 Hz).
    for _=1,48 do
      if math.floor(game.time*30+1e-6)%24==0 then break end
      P.tick()
    end
    P.shot("down",true)
    for _=1,23 do P.tick() end
    P.shot("bob",true)
  end,after=onWater}
  phases.ashore={needs=onWater,run=function()
    P.shot("continued")
    swim("right",6);swim("up",4)
    jump("landing")
    P.press("right")
    assert(not P.observe and P.at(73,483,232) and not p.travel and not game.world.mount,"Back on shore")
    P.shot("bank")
    P.press("down")
  end,after=function()
    assert(P.at(73,483,233) and game:followerVisible(),"Partner back on shore")
  end}
  -- The same mount in the sea and on a cave lake, with different lighting.
  phases.coast={needs=function()
    assert(p.map==73 and not p.travel and P.knows(57),"Back in Violet with Surf")
  end,run=function()
    walk(36,467,356,"right")
    swim("right",3)
    P.shot("sea")
    -- Route 32's first Surf slot is Tentacool. Take one water encounter.
    local wins=p.wins
    P.observe=function()
      local b=game.battle
      if b and b.phase=="action" and not b.anim then
        P.shot("ocean")
        P.observe=nil
      end
    end
    game.world.random=function() return 1 end
    swim("left",1)
    game.world.random=P.quiet
    local battle=P.pictured
    assert(not P.observe and p.wins==wins+1 and battle.foe.species==72 and battle.backdrop==1 and battle.terrain==7,
      "Defeated Tentacool at sea")
    swim("left",2)
    P.press("left")
    assert(P.at(36,467,356) and not p.travel,"Back on Route 32")
    walk(99,9,43,"down")
    swim("right",3)
    P.shot("lake")
    swim("left",3)
    P.press("up")
  end,after=function()
    assert(P.at(99,9,43) and not p.travel,"Back on the cave bank")
  end}
  return phases
end
