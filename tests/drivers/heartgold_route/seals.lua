-- Phases: sealsberries sealsmiltank sealsball sealsoff
-- PokéSeals from a finished adventure: seven Oran Berries, out of the Berry
-- Pots, for the sick Miltank of Moomoo Farm, the Seal Case and the first
-- Seals from the twins there, more from the girl in Olivine, and a Ball
-- Capsule that is decorated at the PC, worn into a battle and taken off.
local CENTER,HOUSE,STABLE,OLIVINE=185,214,215,229
local ORAN,POTS,CASE,BICYCLE,HEALTHY=155,470,434,450,0x0AA
local BerryPots=require("src.core.game4.BerryPots")
local Capsules=require("src.core.game4.BallCapsules")
local Editor=require("src.core.game4.BallCapsuleEditor")

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local flag,count,told,hush,await=S.flag,S.count,S.told,S.hush,S.await
  local phases={}
  local function key(name) tap(name);for _=1,4 do P.tick() end end
  local function rest() walk(CENTER,8,13,"up") end
  local function owned() local n=0;for _,amount in pairs((Capsules.counts(p))) do n=n+amount end return n end

  -- Out of the Bag, and run with the pots on the screen.
  local function pots(run)
    P.openBag(POTS)
    key("z")
    key("z")
    local screen=await("the pots",function() return game.pc and game.pc.plants and game.pc end)
    for _=1,40 do P.tick() end
    run(screen)
    key("x")
    await("the Bag",function() return not game.pc end)
    P.closeMenu()
  end
  -- Opens this pot's menu, and chooses from it.
  local function at(screen,index,row)
    await("a quiet moment",function() return not next(screen.sparkles) end)
    for _=1,4 do if screen.at~=index then key("right") end end
    key("z")
    await("the menu",function() return screen.list end)
    for _=2,row do key("down") end
    key("z")
  end
  local function pot(index) return BerryPots.pot(p,index) end

  phases.sealsberries={needs=function() assert(count(ORAN)==3 and count(POTS)==1 and not flag(HEALTHY),"Three Oran Berries") end,run=function()
    pots(function(screen)
      for i=1,3 do
        at(screen,i,2)
        local bag=await("the Bag's Berries",function() return screen.bag end)
        for _=1,20 do P.tick() end
        P.bagTo(bag,ORAN)
        key("z")
        await("planted",function() return pot(i) and pot(i).stage==1 and not screen.bag end,"z")
        await("the pots",function() return not screen.still end,"z")
        for _=1,30 do P.tick() end
      end
    end)
    assert(count(ORAN)==0,"All of them are in the soil")
    -- They get water twice a day.
    local days=0
    while BerryPots.stage(pot(1))<BerryPots.ripe do
      days=days+1
      assert(days<20,"The Berries never ripen")
      P.later(6*3600)
      pots(function(screen)
        for i=1,3 do
          if BerryPots.stage(pot(i))<BerryPots.ripe then
            at(screen,i,1)
            await("watered",function() return pot(i).water==100 and not screen.can end)
            await("the pots",function() return not screen.still end,"z")
          end
        end
      end)
    end
    pots(function(screen)
      P.shot("pots_ripe")
      for i=1,3 do
        at(screen,i,1)
        await("picked",function() return not pot(i) end,"z")
        await("the pots",function() return not screen.still end,"z")
      end
    end)
    assert(count(ORAN)>=7,"Enough for Moomoo, not "..count(ORAN))
    rest()
  end,after=function() assert(count(ORAN)>=7 and not pot(1),"Enough for Moomoo") end}

  phases.sealsmiltank={needs=phases.sealsberries.after,run=function()
    local oran=count(ORAN)
    -- The twins say she is sick, and so does the farmer.
    walk(HOUSE,6,9)
    hush();S.greet(0);told("397/0")
    walk(STABLE,7,9)
    hush();S.greet(0);told("398/5")
    S.greet(2);told("398/0")
    for n=1,7 do
      hush();S.greet(1)
      told("398/13","398/14")
      assert(flag(HEALTHY)==(n==7) and count(ORAN)==oran-n,"Berry "..n)
    end
    hush();S.greet(1);told("398/11","398/12")
    -- The Seals need the Seal Case first.
    S.greet(2);told("398/2")
    assert(owned()==0 and count(CASE)==0)
    S.greet(0);told("398/6","398/7")
    assert(count(CASE)==1,"The Seal Case")
    S.greet(2);told("398/1","398/20","398/20","398/20")
    assert(owned()==9,"Nine Seals, not "..owned())
    hush();S.greet(0);told("398/8")
    S.greet(2);told("398/4")
    -- One to three a day from the girl in Olivine.
    for _=1,2 do
      local before=owned()
      walk(OLIVINE,4,8)
      hush();S.greet(2);told("609/2","609/6","609/11")
      assert(owned()>before,"More Seals")
      before=owned()
      hush();S.greet(2);told("609/4")
      assert(owned()==before,"Once a day")
      rest()
      P.later(86400)
    end
  end,after=function() assert(flag(HEALTHY) and count(CASE)==1 and owned()>=11,"Seals in the Seal Case") end}

  -- At the PC: BALL CAPSULES of the player's own PC.
  local function open(editor)
    await("the capsules",function() return not editor.party and not editor.editing and editor.black==0 and editor.prompt==7 end)
    for _=1,6 do P.tick() end
  end
  local function capsules(run)
    local done
    S.rows={2,2,function(list) return #list.items end,function(list) return #list.items end}
    S.screen=function()
      local editor=game.pc
      if not editor then return false end
      if not done then
        open(editor)
        run(editor)
        done=true
      end
      key("x")
      return true
    end
    walk(CENTER,11,13,"up")
    S.rows,S.screen=nil,nil
    assert(done and not game.pc,"The Ball Capsules")
  end
  -- A line of the menu beside the capsules, by its message.
  local function choose(editor,line)
    key("z")
    local menu=await("the menu",function() return editor.menu end)
    for _=1,#menu.items do if menu.items[menu.choice]==line then break end;key("down") end
    assert(menu.items[menu.choice]==line,"Line "..line)
    key("z")
  end
  local EDIT,SET,REMOVE,SWITCH=0,2,3,4
  local function edit(editor)
    choose(editor,EDIT)
    await("the Seal Case",function() return editor.editing and editor.active and editor.black==0 end)
    for _=1,6 do P.tick() end
  end
  -- Moves the frame on to a kind in the case, a button or a Seal.
  local function frame(editor,what,number)
    for _=1,30 do
      local from,to=editor:focused()
      if from and from[what]==number then return end
      for _,area in ipairs(Editor.targets(editor)) do if area[what]==number then to=area end end
      assert(to,"No "..what.." "..number)
      if not from then key("down")
      else
        local x,z=to.x+to.w/2-from.x-from.w/2,to.y+to.h/2-from.y-from.h/2
        if math.abs(x)>math.abs(z) then key(x<0 and "left" or "right") else key(z<0 and "up" or "down") end
      end
    end
    error("No way to "..what.." "..number)
  end
  -- Puts a Seal of the case on the capsule, some way off the middle.
  local function stick(editor,place,dir,steps)
    frame(editor,"case",place)
    key("z")
    assert(editor.held,"A Seal in the hand")
    for _=1,steps do key(dir) end
    key("z")
    assert(not editor.held,"The Seal is on")
  end
  phases.sealsball={needs=phases.sealsmiltank.after,run=function()
    local before,far=owned(),nil
    local function free() local n=0;for _,amount in pairs(Capsules.case(p).owned) do n=n+amount end return n end
    capsules(function(editor)
      edit(editor)
      stick(editor,1,"left",6)
      assert(free()==before-1)
      -- What it looks like, and then out without keeping it.
      key("tab")
      await("the preview",function() return editor.show and editor.show.size>=8 end)
      P.shot("seals_preview")
      local function case() return not editor.show and not editor.question and editor.active and editor.dark==0 end
      await("the case",case)
      key("x")
      await("leave it like that",function() return editor.question end)
      key("down");key("z")
      await("the case",case)
      key("x")
      await("leave it like that",function() return editor.question end)
      for _=1,12 do P.tick() end
      key("z")
      open(editor)
      assert(not Capsules.design(p,1) and free()==before,"Nothing was kept")
      -- Three on it. One is dragged off again and goes back to the case.
      edit(editor)
      stick(editor,1,"left",6)
      stick(editor,2,"right",12)
      stick(editor,3,"down",8)
      frame(editor,"slot",3)
      key("z")
      assert(editor.held==3,"The third Seal")
      for _=1,90 do key("down") end
      key("z")
      assert(not editor.held and not editor.slots[3],"Beside the capsule")
      frame(editor,"button",4)
      P.shot("seals_editor")
      key("z")
      open(editor)
      far=assert(Capsules.design(p,1),"A design")
      assert(#far==2 and free()==before-2 and owned()==before,"Two Seals on the capsule")
      -- For the Pokémon in front, by way of another capsule.
      choose(editor,SET)
      local party=await("the party",function() return editor.party end)
      for _=1,20 do P.tick() end
      P.card(party,1)
      key("z");key("z")
      assert(party.notice==118 and p.party[1].capsule==1,"It wears the capsule")
      key("z")
      open(editor)
      choose(editor,SWITCH)
      await("with which one",function() return editor.other end)
      key("right");key("z")
      await("the exchange",function() return Capsules.design(p,2) end)
      key("z")
      for _=1,10 do P.tick() end
      assert(p.party[1].capsule==2 and not Capsules.design(p,1),"The second capsule")
    end)
    rest()
  end,after=function() assert(p.party[1].capsule==2 and #Capsules.design(p,2)==2,"Two Seals on the lead's Ball") end}

  phases.sealsoff={needs=phases.sealsball.after,run=function()
    -- They fly out of the Ball in a battle.
    S.graze(43,240,150,275,200)
    -- The one that walks behind the player needs no Ball. On the Bicycle it
    -- is in one.
    local function bicycle(on)
      P.openBag(BICYCLE)
      key("z");key("z")
      for _=1,30 do P.tick() end
      P.settle()
      assert((p.travel=="bike")==on,"The Bicycle")
    end
    bicycle(true)
    local open,seen=Capsules.open,0
    function Capsules.open(...)
      local sealed=open(...)
      if sealed then seen=seen+1 end
      return sealed
    end
    S.meet(1,100)
    Capsules.open=open
    assert(seen==1,"No Seals came out of the Ball")
    bicycle(false)
    walk(CENTER,8,13,"up")
    -- A Box takes nobody with a capsule.
    local mon=p.party[1]
    S.swap(1,game.version=="soulsilver" and 249 or 250,CENTER,"Capsule")
    assert(p.party[1]==mon and mon.capsule==2)
    capsules(function(editor)
      key("right")
      choose(editor,REMOVE)
      await("it came off",function() return editor.message==9 end)
      key("z")
      for _=1,10 do P.tick() end
      assert(not mon.capsule and #Capsules.design(p,2)==2,"Off, and the design stays")
    end)
    rest()
  end,after=function() assert(not p.party[1].capsule and #Capsules.design(p,2)==2,"The capsule is free") end}

  return phases
end
