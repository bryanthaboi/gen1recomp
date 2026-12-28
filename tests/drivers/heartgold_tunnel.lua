-- Pictures of the Goldenrod Tunnel: the Fashion Case, the shops, a haircut, the
-- locked door, the gates of B2F before and after each switch, the warehouse
-- and the containers under the Department Store, from the real scripts. The
-- maps are opened for this even while their region file is shut. Battles are
-- won at once. Use a fresh, imported test identity.
--   HG_OUT=/out/tunnel hg-driver tests/drivers/heartgold_tunnel.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do
    if Maps.region[id]=="takeover" or Maps.region[id]=="deptstore" then Maps[id]=row end
  end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local CITY,HALL,SHOPS,GATES,WAREHOUSE,STORE=76,118,199,201,202,200
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=CITY,347,335,"up"
  p.starter,p.spawn,p.money,p.rivalName=155,7,20000,"Silver"
  p.party={{species=155,level=30,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) after("won") end
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  local date,wday=os.date,4
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour=wday,12 end
    return now
  end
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
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if speak() then game:action("z") end
      if game.menu and game.menu.onTarget then game:keypressed("z");game:keyreleased("z") end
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
  local function var(id,value) p.vars[tostring(id)]=value end

  go(CITY,347,335,"up")
  game:walk("up")
  play(function() return p.map==HALL and speak() end);shot("friend")
  play();shot("stairs")
  -- Wednesday: the younger of the Haircut Brothers.
  go(SHOPS,8,22,"right");shot("brother")
  game:talk()
  play(function() return game.menu and game.menu.onTarget end);shot("whose-hair")
  play();shot("cut")
  go(SHOPS,20,7,"right");shot("dress-up")
  go(SHOPS,4,51,"down");shot("frames")
  -- The takeover.
  var(0x4077,4);var(0x409F,1);var(0x40E7,2)
  p.flags["567"]=false
  go(SHOPS,15,31,"right");shot("kimono")
  game:walk("right")
  play(function() return speak() end);shot("kimono-says")
  play()
  go(SHOPS,25,32,"up");game:walk("up");play();shot("door")
  p.inventory["476"]=1
  game:talk()
  play(function() return speak() end);shot("key")
  play();shot("door-open")
  go(GATES,20,5,"left");shot("rival")
  game:walk("left");play(function() return speak() end);shot("rival-says");play()
  for id in pairs(p.trainers) do p.trainers[id]=true end
  for _,id in ipairs({193,228,195,199,283,14,196,197,227}) do p.trainers[tostring(id)]=true end
  -- Every room from the same three places, so that the gates can be compared.
  local rooms={{3,10},{9,9},{15,10},{9,15},{15,15}}
  local function round(name)
    local x,z,dir=p.x,p.z,p.dir
    for i,at in ipairs(rooms) do
      p.x,p.z,p.y=at[1],at[2],nil
      for _=1,40 do game:update(1/30) end
      shot(name..i)
    end
    p.x,p.z,p.dir=x,z,dir
    for _=1,10 do game:update(1/30) end
  end
  go(GATES,10,9,"up");round("gates")
  for i,name in ipairs({"red","green","blue"}) do
    p.x,p.z,p.dir=11-i,9,"up"
    game:talk()
    for _=1,8 do game:update(1/30) end
    shot(name.."-turns")
    play();round(name)
  end
  p.x,p.z,p.dir=23,15,"up"
  for _=1,40 do game:update(1/30) end
  shot("purple-shut")
  game:talk();play();shot("purple-open")
  p.x,p.z=21,13
  for _=1,40 do game:update(1/30) end
  shot("purple-way")
  go(WAREHOUSE,4,17,"down");shot("warehouse")
  go(WAREHOUSE,20,14,"up");shot("director")
  game:talk();play()
  go(STORE,17,15,"up");shot("container")
  game:talk();play(function() return speak() end);play();shot("container-moved")
  go(STORE,8,15,"left");shot("containers")
  print("HeartGold Goldenrod Tunnel: "..n.." pictures")
end
