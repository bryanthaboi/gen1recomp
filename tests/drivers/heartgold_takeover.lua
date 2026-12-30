-- Pictures of the takeover: the costume from every side, the Ball held up in
-- it, the picture shaking from poison, and the Radio Tower's scenes from the
-- real scripts. The maps are opened for this even while their region file is
-- shut. Battles are won at once. Use a fresh, imported test identity.
--   HG_OUT=/out/takeover hg-driver tests/drivers/heartgold_takeover.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="takeover" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local CENTER,CITY,B1=185,76,199
  local F1,F3,F4,F5,DECK,LIFT=112,187,188,189,190,447
  local p
  local date=os.date
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=12 end
    return now
  end
  local function person(sprite)
    p=Profile.new(sprite,sprite==Actors.female and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=CITY,356,366,"down"
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,6,20000,"Silver",true,true
    p.party={{species=155,level=45,moves={33},pp={["33"]=35}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.vars,p.flags=p.vars or {},p.flags or {}
    p.vars[tostring(0x4077)],p.vars[tostring(0x40F8)]=2,2
    p.flags[tostring(0x99B)],p.flags["2411"]=true,true
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    game.fade=nil
  end
  game.challenge=function(_,_,_,after) after("won") end
  game.audio.fanfarePlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(game.canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function speak() return game.dialog and not game:isPrinting() end
  local function play(found,seconds)
    for _=1,(seconds or 90)*30 do
      if found and found() then return true end
      if speak() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s message %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),tostring(game.dialog)))
  end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
  end

  for _,sprite in ipairs({Actors.male,Actors.female}) do
    person(sprite)
    local who=sprite==Actors.female and "lyra" or "ethan"
    go(B1,15,11,"up")
    game:walk("up")
    play(speak);shot(who.."-tunnel")
    play()
    assert(p.flags["2409"],"dressed")
    go(CITY,356,366,"down");shot(who.."-down")
    for _,dir in ipairs({"up","left","right"}) do p.dir=dir;shot(who.."-"..dir) end
    p.dir="right"
    game:walk("right")
    for i=1,3 do for _=1,2 do game:update(1/30) end;shot(who.."-step"..i) end
    play()
    go(CENTER,8,13,"up");shot(who.."-center")
    game:talk()
    local function held(tick) return function()
      local hero=game.world.pose and game:cast()[1]
      return hero and hero.runTick>=tick
    end end
    play(held(2));shot(who.."-ball1")
    play(held(8));shot(who.."-ball2")
    play(held(20));shot(who.."-ball3")
    play()
    shot(who.."-done")
  end

  -- Poison, one picture for each of the seven updates.
  p.flags["2409"]=nil
  go(CITY,356,366,"down")
  p.party[1].status,p.poisonSteps="poison",3
  game:walk("down")
  play(function() return game.poisonAt end)
  for i=0,7 do game.time=game.poisonAt+(i+0.5)/30;shot("poison"..i);if not game.poisonAt then break end end
  play()
  p.party[1].hp,p.poisonSteps=1,3
  game:walk("down")
  play(speak);shot("poison-says")
  play()

  -- The Tower.
  p.flags["2409"]=true
  p.vars[tostring(0x4077)]=3
  go(F1,22,5,"right");shot("stairs")
  game:talk();play();shot("aside")
  game:walk("right")
  play(function() return speak() and not game.world:object(F1,5).hidden end);shot("rival")
  play();shot("free")
  assert(p.vars[tostring(0x4077)]==4,"found out")
  go(F3,22,12,"up");shot("shutters")
  p.inventory["475"]=1
  game:talk()
  play();shot("shutters-open")
  go(F4,20,11,"right");shot("mary")
  go(F5,4,13,"right");shot("office")
  game:talk();play();shot("petrel")
  go(F5,12,4,"left");shot("ariana")
  go(LIFT,3,4,"down");shot("lift")
  go(DECK,8,4,"up");shot("deck")
  game:talk()
  play(speak);shot("archer")
  play();shot("deck-after")
  assert(p.flags[tostring(0x93)],"The Rainbow Wing")
  print("HeartGold takeover: "..n.." pictures")
end
