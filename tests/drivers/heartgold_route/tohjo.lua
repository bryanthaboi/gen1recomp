-- Phases: border falls gate
-- From Johto to the door of the League: somebody who can climb a waterfall,
-- over the water to Route 27, up and down the Tohjo Falls, the trainers of
-- Routes 27 and 26 and the guard who looks at the Badges. Starts anywhere the
-- walker can reach Cherrygrove City from, once Ho-Oh has flown off and New Bark
-- Town lets the player go east. Ends inside the Reception Gate.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Fighter=require("tests.drivers.heartgold_route.fighter")
local CENTER,MART,TOWN=69,68,60
local WEST,FALLS,EAST,HOUSE,REST,DIARY,GATE=31,126,30,322,296,297,299
local HM07,TM37,TENTACOOL,SURF,WATERFALL=426,364,72,57,127
local western={115,103,104,412,114}

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  -- Watches something that only lasts a moment.
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  local function seen(what) assert(not P.observe,"Never saw "..what) end
  -- Leaves whoever is weakest and knows no field move in the PC.
  local function makeRoom()
    local member
    for i=2,#p.party do
      local mon,needed=p.party[i],false
      for _,id in ipairs(mon.moves) do needed=needed or Inventory.locked(id) end
      if not needed and (not member or mon.level<p.party[member].level) then member=i end
    end
    local size,stored=#p.party
    P.choose=function() return stored and "x" or "z" end
    P.observe=function()
      if stored or not game.pc then return end
      stored=true
      if (member-1)%2==1 then P.box("right") end
      for _=1,math.floor((member-1)/2) do P.box("down") end
      P.box("z","z","z")
      assert(#p.party==size-1,"Left one in the PC")
      P.box("x","x")
    end
    walk(CENTER,11,13,"up")
    P.choose,P.observe=nil,nil
    assert(stored,"The PC did not open")
  end
  -- Of the six so far maybe nobody can learn Waterfall. The sea has many who do.
  local function climber()
    if P.knower(WATERFALL) then return end
    for _,mon in ipairs(p.party) do
      if Inventory.canTeach(game.cart,HM07,mon) then return end
    end
    if #p.party==6 then makeRoom() end
    walk(TOWN,701,400)
    assert(p.travel=="surf","On the water of New Bark Town")
    game.world.random=function() return 1 end
    P.catching=true
    for _=1,40 do
      if not P.catching then break end
      P.press(p.x==701 and "right" or "left")
    end
    game.world.random=P.quiet
    assert(not P.catching and p.party[#p.party].species==TENTACOOL,"Caught Tentacool")
  end
  local phases={}
  phases.border={needs=function()
    assert(var(0x4081)==3 and Profile.hasBadge(p,7) and p.badges==8,"Ho-Oh has gone, and eight Badges")
    assert(Inventory.count(p,HM07)==1 and P.knower(SURF) and var(0x408A)==0,"HM07, and Surf to go east")
  end,run=function()
    walk(CENTER,8,13,"up")
    if Fighter.supply(p)<8 then
      P.stock(MART,4,6,"left",{drinks=12,cures={},revive=true})
      walk(CENTER,8,13,"up")
    end
    climber()
    P.equip(HM07)
    P.shot("ready")
    P.trigger(WEST,734,403)
    assert(var(0x408A)==1 and p.mapUnlock==1,"The first step into Kanto")
    P.shot("kanto")
    -- Whoever swims past the first trainers of Kanto meets the falls next.
    walk(FALLS,30,21)
  end,after=function()
    assert(P.at(FALLS,30,21) and not p.travel and P.knower(WATERFALL) and p.mapUnlock==1,"In front of the falls")
  end}
  phases.falls={needs=phases.border.after,run=function()
    moment("up",function() return p.travel=="surf" and game.world.effect and game.world.effect.y>70 end)
    walk(FALLS,27,12,nil,152)
    seen("the way up")
    assert(p.travel=="surf","On the water over the edge")
    P.shot("edge")
    moment("down",function() return p.travel=="surf" and game.world.effect and game.world.effect.y<120 end)
    walk(FALLS,39,14)
    seen("the way down")
    walk(WEST,755,395)
    P.shot("east")
    walk(HOUSE,5,6,"up")
    print("TM37",Inventory.count(p,TM37),"friendship",p.party[1].friendship)
    -- 414 waits behind a whirlpool.
    for _,id in ipairs(western) do P.tend();P.beat(WEST,id) end
    P.shot("route27")
    walk(EAST,914,404)
  end,after=function()
    assert(p.map==EAST and not p.travel,"On Route 26")
    for _,id in ipairs(western) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
  end}
  phases.gate={needs=phases.falls.after,run=function()
    for _,id in ipairs({413,411}) do P.tend();P.beat(EAST,id) end
    walk(DIARY,7,11,"up")
    -- A bed half way up.
    walk(REST,5,6,"up")
    assert(p.hp==p.maxHp,"Rested on Route 26")
    P.shot("rested")
    for _,id in ipairs({36,102,28,113}) do
      P.beat(EAST,id)
      walk(REST,5,6,"up")
    end
    walk(EAST,910,297)
    P.shot("league")
    P.trigger(GATE,11,16)
    assert(var(0x4110)==1 and flag(2513),"The guard has seen eight Badges")
    P.shot("guard")
    walk(GATE,11,8)
  end,after=function()
    assert(P.at(GATE,11,8) and var(0x4110)==1 and var(0x4121)==0,"Inside the Reception Gate")
    for _,id in ipairs({413,411,36,102,28,113}) do assert(p.trainers[tostring(id)],"Trainer "..id.." counts as beaten") end
  end}
  return phases
end
