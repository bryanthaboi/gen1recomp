-- Pictures of Route 28 and its house, Mt. Silver, Moltres, the Summit in snow
-- and in diamond dust, and Red with his way into the battle, both screens one
-- below the other. The maps are opened for this even while their region file
-- is shut. Use a fresh, imported test identity. HG_ONLY picks parts by name.
--   HG_OUT=/out/summit hg-driver tests/drivers/heartgold_summit.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only=os.getenv("HG_ONLY")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="silver" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local date,today=os.date,{month=12,day=28,wday=2,hour=12,min=0}
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then for key,value in pairs(today) do now[key]=value end end
    return now
  end
  game.dualScreen=true
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=32,882,267,"up"
  p.starter,p.money,p.rivalName=157,20000,"Silver"
  p.party={{species=157,level=80,moves={53,15,431,9}},{species=73,level=70,moves={57,127,58,398}}}
  p.badges,p.flags,p.vars,p.inventory=0,p.flags or {},p.vars or {},p.inventory or {}
  p.nationalDex=true
  for badge=0,15 do Profile.giveBadge(p,badge) end
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.touchControls,game.player=nil,nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  game.audio.effectPlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local w,h=game.canvas:getDimensions()
    local both=love.image.newImageData(w,h*2)
    both:paste(game.canvas:newImageData(),0,0,0,0,w,h)
    both:paste(game.bottom:newImageData(),0,h,0,0,w,h)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(both:encode("png"):getString())
    f:close()
    coroutine.yield()
  end
  local function wait(ticks) for _=1,ticks do game:update(1/60) end end
  local function speak() return game.dialog and not game:isPrinting() end
  local function busy()
    return game.events.thread or game.motion or game.dialog or game.fade or game.shade or game.pc or game.list
  end
  -- Reads on until the scene is over or a battle begins.
  local function play(name)
    local count=0
    for i=1,60*120 do
      if game.battle then return true end
      if speak() then count=count+1;if name then shot(name..count) end;game:action("z") end
      game:update(1/60)
      -- The way into a battle starts from what was drawn last.
      game:draw()
      if i>40 and not busy() then return end
    end
    error("The scene did not end: "..name)
  end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game.world:reshape()
    game:place()
    p.y=game.world:height(map,x,z)
    play()
    game.areaTimer=0
    wait(120)
  end
  -- Goes on to the first choice, with a picture every so many updates.
  local function battle(name,every,most)
    local b,count=game.battle,0
    for tick=1,60*90 do
      if b.phase=="choose" and not b.transition then break end
      game:update(1/60)
      if tick%every==0 and count<most then count=count+1;shot(name..count) end
    end
    assert(b.phase=="choose","The battle does not begin")
    wait(30)
    shot(name.."-choose")
    return b
  end
  local parts={}
  function parts.route()
    go(32,882,267,"up");shot("route28")
    go(510,5,6,"up");shot("house")
    go(90,820,267,"up");shot("mountain")
    go(514,8,13,"up");shot("center")
    go(122,40,59,"up");shot("cave")
    go(459,14,40,"up");shot("mountainside")
    today.hour=22
    go(90,820,267,"up");shot("mountain-night")
    today.hour=12
  end
  function parts.moltres()
    go(462,10,11,"up");shot("moltres")
    game:action("up");wait(40)
    game:action("z")
    assert(play("moltres-cry"),"Moltres fights")
    battle("moltres-battle",60,4)
    game.battle=nil
  end
  function parts.snow()
    go(465,30,18,"up");shot("snow")
    p.x,p.z=25,18
    wait(200);shot("snow-later")
    today.day=31
    go(465,30,18,"up")
    for i=1,3 do wait(25);shot("dust"..i) end
    today.day=28
  end
  function parts.red()
    go(465,30,12,"up");shot("red")
    game:action("z")
    assert(play("red-words"),"Red fights")
    for i=1,12 do wait(13);shot("intro"..i) end
    local b=battle("red-battle",80,8)
    b:_select()
    wait(20);shot("moves")
    b:_select()
    wait(20)
    if b.phase=="choose" then b:_select() end
    for i=1,14 do
      wait(70);shot("turn"..i)
      if b.phase=="choose" then break end
    end
    game.battle=nil
  end
  for _,name in ipairs({"route","moltres","snow","red"}) do
    if not only or (","..only..","):find(","..name..",",1,true) then parts[name]() end
  end
  print("PASS "..n.." pictures")
end
