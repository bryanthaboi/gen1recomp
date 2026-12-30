-- Pictures of the scenes that a Pokémon of an event sets off, from the real
-- scripts: the Mystri Stage with its film, the way through time with Celebi
-- and the Spiky-eared Pichu. The maps are opened for this even while their
-- region files are shut. Use a fresh, imported test identity.
--   HG_OUT=/out/events hg-driver tests/drivers/heartgold_events.lua
-- HG_PART plays only some parts, of sinjoh, film, celebi, pichu and gift, the
-- menu of the Mystery Gifts. HG_DUAL=1 also writes the lower screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only=os.getenv("HG_PART") or ""
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do
    if Maps.region[id]=="sinjoh" or Maps.region[id]=="viridian" then Maps[id]=row end
  end
  package.loaded["src.core.game4.World"]=nil -- it lists the open maps when it is loaded
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local Identity=require("src.core.game4.Identity")
  local Shiny=require("src.core.game4.battle.Shiny")
  local p
  local date=os.date
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=12 end
    return now
  end
  local function event(species,level,extra)
    local mon=Identity.new(game.cart,species)
    mon.species,mon.level,mon.ball,mon.fateful,mon.otId,mon.ot=species,level,4,true,4000,"GAME"
    for k,v in pairs(extra or {}) do mon[k]=v end
    return mon
  end
  local function person(mon,map,x,z,dir,vars,flags)
    p=Profile.new(Actors.male,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,6,20000,"Silver",true,true
    p.party={mon}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.level,p.experience,p.maxHp,p.hp,p.pp=5,135,20,20,{}
    p.vars,p.flags=p.vars or {},p.flags or {}
    game.title,game.player,game.pc,game.shade=nil,p,nil,nil
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    for id,value in pairs(vars or {}) do p.vars[tostring(id)]=value end
    for id,on in pairs(flags or {}) do p.flags[tostring(id)]=on end
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    game.fade,game.areaTimer=nil,0
  end
  local n=0
  local function write(canvas,name)
    local f=assert(io.open(("%s/%s.png"):format(out,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    write(game.canvas,("%03d-%s"):format(n,name))
    if game.dualScreen and game.bottom then write(game.bottom,("%03d-%s-low"):format(n,name)) end
  end
  local fought
  function game.challenge(_,_,_,after) fought=true;after("won") end
  function game.naming(_,_,_,after) after("Silver") end
  local function step()
    if game.dialog and not game:isPrinting() then game:action("z") end
    game:update(1/30)
    if game.scene then game:draw() end
  end
  local function play(found,at,name)
    for i=1,9000 do
      if found and found() then return end
      step()
      if at and at[i] then shot(name.."-"..i) end
      if not found and not game.events.thread and not game.motion and not game.dialog and not game.shade then return end
    end
    error("The scene did not end at message "..tostring(game.dialog))
  end
  local function set(...) local t={} for _,v in ipairs({...}) do t[v]=true end return t end
  local function every(first,last,by) local t={} for i=first,last,by do t[i]=true end return t end
  local function part(name) return only=="" or only:find(name,1,true)~=nil end
  local function scene() return game.world.legend end
  if os.getenv("HG_DUAL") then game.dualScreen=true end

  if part("sinjoh") then
    local ARCEUS={[0x40FB]=8,[0x4104]=1,[0x403E]=6}
    for _,at in ipairs({{12,15,"dialga"},{20,15,"palkia"},{16,8,"giratina"}}) do
      person(event(493,100),522,at[1],at[2]+1,"up",ARCEUS,{[0x2DC]=false})
      play();shot(at[3].."-stage")
      game:walk("up")
      play(function() return game.list or game.prompt end)
      for _=1,40 do step() if game.dialog==nil then break end end
      play(function() return scene() and scene().cue end,set(5,20,40),at[3].."-chosen")
      play(function() return game.pc end,set(2,4,6,20,60,100,110,130,160,200,240,254,256,258),at[3].."-unown")
      if at[3]=="dialga" then play(function() return not game.pc end,every(60,2500,150),"film")
      else
        while game.pc do game.pc:update(1/30) end
      end
      play(function() return scene().cue end,set(100,160,175),at[3].."-after")
      play(function() return not scene().cue end,set(2,4,6,30,60,90,120,180,250,256),at[3].."-egg")
      play(function() return p.party[2] end,set(10,30,60),at[3].."-got")
      play(nil,set(40,120,200),at[3].."-end")
    end
  end
  if part("film") then
    person(event(493,100,{pid=Shiny.personality(4000)}),522,16,20,"up",{[0x40FB]=8})
    play();game:draw()
    require("src.core.game4.field.Legend.ArceusFilm").start(game)
    play(function() return not game.pc end,every(30,2510,60),"film")
  end
  if part("celebi") then
    person(event(251,50),117,16,56,"up",{},{[0xC6]=true,[0x29B]=true,[0x29C]=true,[0x310]=true,[0x301]=true,[0x302]=true,[0x303]=true})
    play();shot("shrine")
    game:talk()
    play(scene,set(30,90,150),"friend")
    play(function() return not scene() end,set(1,3,5,7,9,15,30,42,50,60,75,90,110,120,132,140,150,170,200),"travel")
    play(scene,every(20,1400,120),"route22")
    play(function() return not scene() end,set(20,90),"travel2")
    play(scene,every(20,1400,120),"room")
    assert(fought)
    play(function() return not scene() end,set(20,90),"travel3")
    play(nil,every(20,900,120),"home")
  end
  if part("pichu") then
    person(event(172,30,{pid=Shiny.personality(4000)}),117,16,56,"up",{},{[0x29B]=true,[0x29C]=true,[0x310]=true})
    play();shot("pichu")
    game:talk()
    play(function() return p.party[2] end,every(20,1500,90),"pichu")
    play(nil,every(20,600,90),"pichu-end")
  end
  if part("gift") then
    person(event(155,20),68,2,9,"up",{},{})
    p.dex,p.party[1].fateful=true,nil
    local App=require("src.core.game4.mystery.App")
    local MysteryGift=require("src.core.game4.MysteryGift")
    require("src.online.GiftFeed").fetch=function() return {status="ok",gifts=MysteryGift.list} end
    App.write=function() return true end -- the test identity keeps its save
    local Title=require("src.core.game4.Title")
    game.player=nil
    game.title=Title.new(game,p)
    for _,slot in ipairs({false,2}) do
      game.nextSlot=slot or nil
      game.title.mode,game.title.index="menu",slot and 5 or 3
      shot("gift-title")
    end
    game.nextSlot=nil
    local function go(frames) for _=1,frames do if game.pc then game.pc:update(1/30) end end end
    local function press(...) for _,key in ipairs({...}) do game:action(key);go(2) end end
    local over
    App.open(game,p,function() over=true end)
    local app=game.pc
    go(3);shot("gift-fade");go(20);shot("gift-menu")
    press("z");shot("gift-ways")
    press("down","down","z");shot("gift-ask")
    press("z");go(20);shot("gift-search");go(90)
    while app.list.items[app.list.at][1]~="The Enigma Stone!" do press("down") end shot("gift-stone");press("z");shot("gift-title")
    press("z");go(20);shot("gift-receiving")
    for _=1,200 do if app.arrow then break end go(1) end
    shot("gift-received");press("z");go(60);shot("gift-where")
    press("z");go(20);shot("gift-card")
    press("z");go(20)
    assert(over and not game.pc)
    -- the show, which no American card has: Celebi's says 2011 here
    MysteryGift.of(62).place=66
    App.open(game,p,function() end)
    app=game.pc
    go(20);press("z","down","z","z");go(100);shot("gift-list")
    press("down","down","z","z")
    for i=1,700 do
      if not app.sparkle then break end
      if i<470 and i%25==0 or i>300 and i%12==0 then shot("gift-show-"..i.."-"..app.sparkle.state) end
      go(1)
    end
    go(10);shot("gift-after")
    game.pc=nil
    MysteryGift.of(62).place=nil
    -- the Egg of a Pokémon Ranger, and a list that is longer than its window
    App.open(game,p,function() end)
    app=game.pc
    go(20);press("z","z","z");go(100);shot("gift-rangers")
    press("z","z");for _=1,300 do if app.arrow then break end go(1) end
    go(180);shot("gift-egg")
    game.pc=nil
    for i=1,5 do MysteryGift.list[#MysteryGift.list+1]={id=1000+i,route="wfc",kind=3,item=1,title="TEST "..i,about="Test "..i} end
    App.open(game,p,function() end)
    go(20);press("z","down","down","z","z");go(100);shot("gift-long")
    for _=1,20 do press("down") end
    shot("gift-long2")
    for _=1,4 do press("down") end
    shot("gift-long3")
    for _=1,5 do table.remove(MysteryGift.list) end
    game.pc=nil
    -- the notice for a save without a Pokédex
    p.dex=nil
    game.title.mode,game.title.index,game.title.since="menu",1,game.time-2
    game.title:update(game,0);shot("gift-notice")
    p.dex,game.title.notice=true,nil
    -- the album
    MysteryGift.receive(p,MysteryGift.of(19))
    App.open(game,p,function() end)
    app=game.pc
    go(20);shot("gift-menu3");press("down","z");go(20);shot("gift-album")
    press("down");go(5);shot("gift-album2");press("z");shot("gift-options")
    press("z");go(8);shot("gift-turn");go(10);shot("gift-turn2");go(30);shot("gift-back")
    press("z");go(40);press("down","z");shot("gift-trash")
    game.pc=nil
    -- the deliveryman
    p.vars["1000"]=nil
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world:setPlayer(p)
    game:place()
    game.fade,game.areaTimer=nil,0
    play();shot("gift-mart")
    game:talk()
    play(function() return p.party[2] or (p.inventory["536"] or 0)>0 end,set(20,60),"gift-man")
    play(nil,set(5,20,60,100),"gift-man2")
  end
  print("PASS heartgold_events")
end
