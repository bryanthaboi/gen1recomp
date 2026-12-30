-- Phases: choice orb chuckgate route47 route48 embedded
-- Behind Cianwood, after Red and Oak's Kanto starter: Mr. Pokémon's Orb, the
-- Cliff Edge Gate, the trainers, items and people of Routes 47 and 48, the
-- cave between them, and Kyogre or Groudon in the Embedded Tower. Starts anywhere the
-- walker can reach Cherrygrove City from and ends in Cianwood's Center.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local CHERRYGROVE,VIOLET,ECRUTEAK,OLIVINE,CIANWOOD=69,158,81,226,236
local HOUSE,GATE,R47,R48,CAVE=143,279,151,152,342
local TOWER,CLEAR,HM07,HM08,MASTER_BALL=0x40F9,0x964,426,427,1

return function(game,P)
  local p,walk=P.player,P.walk
  local silver=game.version=="soulsilver"
  local ROOM=silver and 524 or 525
  local ORB,species=silver and 534 or 535,silver and 383 or 382
  local legend=silver and "Groudon" or "Kyogre"
  local function count(id) return Inventory.count(p,id) end
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function rest() walk(CIANWOOD,8,13,"up") end
  -- Something on the ground, seen or not.
  local function take(id,map,x,z,dir)
    local before=count(id)
    walk(map,x,z,dir)
    assert(count(id)==before+1,("Item %d from %d/%d/%d"):format(id,map,x,z))
  end
  -- Something hidden where the player could walk: come up to it and look.
  local function find(id,map,x,z,dir)
    local before=count(id)
    walk(map,x,z)
    P.press(dir);P.settle()
    assert(p.dir==dir and (p.x~=x or p.z~=z),"Up to the hidden item")
    P.tap("z");P.settle()
    assert(count(id)==before+1,("Hidden item %d near %d/%d/%d"):format(id,map,x,z))
  end
  local function beat(id)
    P.beat(R47,id)
    assert(p.trainers[tostring(id)],"Trainer "..id.." was not met")
  end
  local function balls()
    local n=0
    for id=MASTER_BALL,16 do n=n+count(id) end
    -- Kurt's own.
    for id=492,499 do n=n+count(id) end
    return n
  end
  local phases={}
  -- After Red three Balls are on the table in Oak's Lab. The one who knows
  -- least of use makes room for what is in the first of them.
  phases.choice={needs=function()
    assert(flag(CLEAR) and p.nationalDex and var(0x4131)==1,"Oak has a gift after Red")
  end,run=function()
    if #p.party==6 then
      local spare
      for i=2,6 do
        local useful=false
        for _,move in ipairs(p.party[i].moves) do
          local others=0
          for j,other in ipairs(p.party) do
            for _,m in ipairs(other.moves) do if j~=i and m==move then others=others+1 end end
          end
          if Inventory.locked(move) and others==0 then useful=true end
        end
        if not useful and not p.party[i].egg and (not spare or p.party[i].level<p.party[spare].level) then spare=i end
      end
      walk(501,8,13,"up")
      P.stow,P.storage=assert(spare,"Somebody to spare"),1
      walk(501,11,13,"up")
      assert(#p.party==5,"Room for one more")
    end
    walk(505,8,5)
    P.shot("balls")
    assert(var(0x4131)==2,"Oak has shown them")
    walk(505,8,4,"up")
    assert(#p.party==6 and var(0x4131)==4 and p.party[6].species==7,"Squirtle")
    P.shot("squirtle")
    walk(501,8,13,"up")
  end,after=function()
    assert(var(TOWER)==1 and p.caught["7"] and p.map==501,"The next story")
  end}
  phases.orb={needs=function()
    assert(flag(CLEAR) and p.nationalDex and p.badges==16 and var(TOWER)==1,"After Red, with Oak's Kanto starter chosen")
    assert(count(ORB)==0 and count(HM07)==1 and count(HM08)==1,"No Orb yet, and both climbing moves")
    assert(P.knower(57) and Profile.hasBadge(p,15),"Surf and the Earth Badge")
  end,run=function()
    walk(VIOLET,8,13,"up")
    walk(CHERRYGROVE,8,13,"up")
    P.trigger(HOUSE,4,9)
    P.shot("orb")
    assert(count(ORB)==1 and var(TOWER)==2,"The Orb from Mr. Pokemon")
    walk(HOUSE,4,8)
  end,after=function()
    assert(p.map==HOUSE and count(ORB)==1 and count(silver and 535 or 534)==0 and var(TOWER)==2,"With the Orb")
  end}
  phases.chuckgate={needs=phases.orb.after,run=function()
    walk(VIOLET,8,13,"up")
    walk(ECRUTEAK,8,13,"up")
    walk(OLIVINE,8,13,"up")
    rest()
    P.equip(HM07)
    P.equip(HM08)
    P.trigger(GATE,40,22)
    assert(var(TOWER)==3 and flag(0x2CE),"Chuck has told of the tower")
    P.shot("chuck")
    walk(GATE,34,21,"up")
    walk(GATE,38,20,"up")
    find(89,GATE,40,27,"up")
    P.shot("climbed")
  end,after=function()
    assert(p.map==GATE and var(TOWER)==3 and flag(8209-7200),"The gate and its hidden Big Pearl")
    assert(P.knower(127) and P.knower(431),"Somebody climbs waterfalls and somebody rocks")
  end}
  phases.route47={needs=phases.chuckgate.after,run=function()
    walk(R47,149,386)
    P.shot("route47")
    assert(var(0x40EB)==1 and flag(0x9C9),"Been to Route 47")
    for _,id in ipairs({730,731,732,729}) do beat(id) end
    -- Everybody asks about the cave, and it has something to find.
    walk(CAVE,6,4,"up")
    take(2,CAVE,9,29,"down")
    rest()
    take(279,R47,108,384,"down")
    take(28,R47,117,394,"down")
    walk(R47,99,391,nil,208)
    P.shot("bridge")
    find(88,R47,114,395,"left")
    take(69,R47,78,364,"up")
    P.shot("waterfall")
  end,after=function()
    for _,id in ipairs({729,730,731,732}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
    assert(flag(1267) and flag(1281) and flag(1283),"What lies about on Route 47")
  end}
  phases.route48={needs=phases.route47.after,run=function()
    rest()
    walk(R48,102,350)
    P.shot("route48")
    for _,o in ipairs(game.world:objects(R48)) do if o.id==1 then P.meet(R48,1);P.shot("cameron") end end
    take(92,R48,76,336,"left")
    walk(R48,83,320)
    P.shot("safari")
  end,after=function()
    assert(P.at(R48,83,320) and flag(1284),"The end of Route 48")
  end}
  phases.embedded={needs=function()
    phases.route47.after()
    assert(var(TOWER)==3 and count(ORB)==1 and balls()>0,"The Orb and a Ball for "..legend)
  end,run=function()
    rest()
    take(90,R47,81,396,"left")
    take(317,R47,79,399,"left")
    walk(R47,87,390,"left")
    assert(flag(0x151),"The hiker before the tower")
    P.shot("hiker")
    walk(ROOM,16,28)
    P.shot("room")
    walk(ROOM,16,12)
    P.shot(legend:lower())
    -- The route's dice let any Ball catch it.
    local before=balls()
    P.catching=true
    P.talk("up")
    assert(not P.catching and p.caught[tostring(species)] and balls()==before-1,"Caught "..legend)
    assert(var(TOWER)==4 and flag(silver and 0x179 or 0x17A) and flag(0x2CF) and flag(silver and 0x2D3 or 0x2D4),"And the hiker has spoken of the other one")
    P.shot("caught")
    rest()
  end,after=function()
    assert(p.map==CIANWOOD and var(TOWER)==4 and count(ORB)==1 and not p.travel,"Back with "..legend)
  end}
  return phases
end
