-- Pictures of Saffron City: the Magnet Train both ways, the Gym and its
-- panels, the Dojo with the Gym Leaders, Silph Co., the Copycat and Mr.
-- Psychic, from the real scripts. The maps are opened for this even while
-- their region file is shut. Battles are won at once. Use a fresh, imported
-- test identity. HG_ONLY picks parts by name, HG_DUAL=1 adds the lower screen.
--   HG_OUT=/out/saffron hg-driver tests/drivers/heartgold_saffron.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only=os.getenv("HG_ONLY")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do
    if Maps.region[id]=="saffron" or id==197 or id==198 then Maps[id]=row end
  end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local date,wday,hour=os.date,4,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour,now.min=wday,hour,0 end
    return now
  end
  game.dualScreen=os.getenv("HG_DUAL")=="1"
  local p
  local function begin(girl)
    p=Profile.new(girl and 97 or 0,girl and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=59,1290,210,"down"
    p.starter,p.money,p.rivalName=157,20000,"Silver"
    p.party={{species=157,level=60,moves={53},pp={["53"]=15}}}
    p.badges=0
    for i=0,7 do Profile.giveBadge(p,i) end
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
  end
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) after("won") end
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  game.audio.effectPlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
  end
  local no -- answers every question with no
  local function speak() return game.dialog and not game:isPrinting() end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if speak() then game:action(no and game.prompt and "x" or "z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade and not game.pc then return true end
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
  local function ticks(count) for _=1,count do game:update(1/30) end end
  local parts={}

  -- Both ways, by day and by night, as a boy and as a girl.
  local TrainRide=require("src.core.game4.TrainRide")
  local function film(way,girl,at)
    begin(girl)
    hour=at
    local film=TrainRide.start(game,way)
    local name=(way==1 and "west" or "east")..(at==12 and "-day" or "-night")..(girl and "-girl" or "-boy")
    local t=0
    for _,stop in ipairs({4,30,60,88,93,95,120,200,300,390,402,430,500,560,614}) do
      while t<stop do film:advance();t=t+1 end
      shot(name.."-"..stop)
    end
    while game.pc do film:advance();t=t+1 end
    print(name.." took "..t.." ticks")
    hour=12
  end
  function parts.film()
    film(1,false,12);film(0,true,12);film(1,true,22);film(0,false,22)
  end

  local function person(map,id)
    for _,o in ipairs(game.world:allObjects(map)) do if o.id==id then return o end end
  end
  -- Speaks to somebody and takes a picture of each message.
  local function talk(name)
    local seen,count={},0
    game:action("z")
    play(function()
      if speak() and not seen[game.dialog] then
        seen[game.dialog]=true
        count=count+1
        if count<=3 then shot(name..count) end
      end
      return not game.events.thread and not game.dialog and not game.shade and not game.fade
    end)
  end

  function parts.gym()
    go(410,15,26,"up");shot("gym")
    -- Up onto a panel, and out at its partner.
    go(410,12,18,"right");shot("panel")
    go(410,18,23,"up")
    game:walk("up")
    for i=1,12 do ticks(4);shot("panel-"..i) end
    play()
    go(410,12,18,"up")
    game:walk("up")
    for i=1,10 do ticks(5);shot("spin-"..i) end
    play()
    go(410,15,14,"up");shot("sabrina");talk("sabrina")
    shot("badge")
  end
  function parts.ride()
    go(400,14,10,"up");shot("station")
    p.flags["280"],p.inventory["480"]=true,1
    go(400,14,8,"up");shot("gate")
    game:walk("up");play()
    shot("behind")
    go(400,3,3,"left")
    game:walk("left")
    local before
    play(function()
      local now=p.map
      if now~=before then before=now;ticks(12);shot("ride-"..now) end
      return game.pc
    end)
    ticks(130);shot("film")
    play(function() return not game.pc end)
    ticks(4);shot("arrived")
    play();shot("goldenrod")
    var(0x411E,1)
    go(519,11,14,"left")
    play();shot("back")
  end
  function parts.silph()
    go(402,11,12,"up");shot("silph")
    go(402,5,4,"left");talk("guard")
    begin()
    var(0x40FD,1);var(0x4130,2)
    go(402,11,12,"up")
    local o=person(402,2)
    go(402,o.x,o.z+1,"up");shot("steven")
    game:action("z")
    play(function() return game.list end,20)
    shot("starters")
    -- The third, without a nickname.
    game.list.cursor,no=3,true
    game:action("z")
    play(function() return not game.events.thread end)
    no=nil
    print("Steven's Pokémon",p.party[2].species)
  end
  function parts.copycat()
    go(405,6,7,"left");shot("room");talk("copycat")
    begin(true)
    p.flags["280"],p.flags["763"],p.inventory["479"]=true,true,1
    go(405,6,7,"left");talk("doll");shot("doll")
  end
  function parts.dojo()
    local Calls=require("src.core.game4.Calls")
    go(398,7,13,"up");shot("dojo")
    for _,id in ipairs({17,18,26,27,28,29,30,31,32,33,34,35,36,37,38,39}) do Calls.seek(p,id,true) end
    go(398,7,9,"up");shot("leaders")
    go(398,3,8,"up");shot("north")
    go(398,11,9,"up");shot("east")
    go(398,3,8,"up");talk("rematch");shot("gone")
  end
  function parts.city()
    for i,at in ipairs({{1300,250},{1300,205},{1325,206},{1308,232},{1328,240},{1290,215}}) do
      go(59,at[1],at[2],"up");shot("city"..i)
    end
    go(15,1262,230,"up");shot("route7")
    go(399,9,5,"left");shot("psychic");talk("psychic")
    go(409,4,8,"up");shot("mart")
    go(407,8,15,"up");shot("center")
    go(404,7,8,"up");shot("house")
  end

  for _,name in ipairs({"film","gym","ride","silph","copycat","dojo","city"}) do
    if parts[name] and (not only or (" "..only.." "):find(" "..name.." ",1,true)) then
      begin()
      parts[name]()
    end
  end
  print("HeartGold Saffron City: "..n.." pictures")
end
