-- Pictures of the Battle Castle: the screens for the player's own Pokémon and
-- for the opponent's, both rooms with the Castle Points and the banner, and
-- Darach, on both screens and on one.
--   HG_CASTLE_OUT=/out hg-driver tests/drivers/heartgold_castle.lua
-- HG_CASTLE_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_CASTLE_OUT"),"set HG_CASTLE_OUT")
  local only=(os.getenv("HG_CASTLE_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
  local App=require("src.core.game4.frontier.App")
  local Castle=require("src.core.game4.frontier.Castle")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Rooms=require("src.core.game4.frontier.CastleRooms")
  local Save=require("src.core.game4.frontier.Save")
  package.loaded["src.core.game4.World"]=nil
  game.strict,game.title=true,nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.world.random=function() return 100 end

  -- As the desk leaves it.
  local function place(type,streak)
    math.randomseed(4)
    local p=Profile.new(0,"Ethan") Profile.prepare(p)
    p.map,p.x,p.z,p.dir=277,6,9,"left"
    p.starter,p.level=155,60
    p.party={}
    for i,row in ipairs({{157,126,53,98,89},{113,57,242,240},{32,94,247,7,115}}) do
      p.party[i]={species=row[1],level=60,moves={unpack(row,2)},pid=1000*i+7,ot="Ethan",otId=p.trainerId}
    end
    for var,value in pairs({[16387]=0,[16712]=type or 0,[16386]=0,[16389]=1,[16390]=2,[16711]=255}) do
      p.vars[tostring(var)]=value
    end
    p.flags["2404"]=true
    p.frontier={points=0}
    if streak then
      Save.setStat(p,71,streak) Save.setStat(p,72,500) Save.setGoing(p,"castle",0,true)
    end
    game.player,game.menu,game.fieldPanel,game.pc,game.battle,game.frontier=p,nil,nil,nil,nil,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.list,game.pages=nil,nil,nil,nil,{}
    Roster.prepare(game.cart,p)
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function picture()
    game:draw()
    local top=game.canvas:newImageData()
    if not game.dualScreen then return top end
    local image=love.image.newImageData(512,768)
    image:paste(top,0,0,0,0,512,384)
    image:paste(game.bottom:newImageData(),0,384,0,0,512,384)
    return image
  end
  local list={}
  local function shot() list[#list+1]=picture() end
  local function sheet(name,columns)
    local w,h=0,0
    for _,one in ipairs(list) do local a,b=one:getDimensions();w,h=math.max(w,a),math.max(h,b) end
    local image=love.image.newImageData(w*columns,h*math.ceil(#list/columns))
    for i,one in ipairs(list) do
      image:paste(one,(i-1)%columns*w,math.floor((i-1)/columns)*h,0,0,one:getWidth(),one:getHeight())
    end
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    list={}
  end
  local function wait(n) for _=1,n do game:step(1/30) end end
  local function press(...) for _,key in ipairs({...}) do game.pc:action(key);wait(14) end end
  local function until_(test,limit)
    for i=1,limit or 9000 do
      if test() then return true end
      local app=game.pc
      if app and app.system and app.state=="run" and i%12==0 then app.pressed.a=true end
      if game.battle and i%20==0 then game.battle:keypressed("z") end
      wait(1)
    end
  end
  local function scene(name,run)
    if only and not only:find(name,1,true) then return end
    for i,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      run()
      sheet(name.."-"..i,4)
    end
    game.dualScreen=nil
  end
  -- One of the two screens on its own.
  local function app(which)
    place(0,14)
    local app=App.open(game,11,nil,function() end)
    app.system.run=function() end
    local challenge=Castle.new(app,false,0,{0,1,2})
    challenge:begin()
    challenge.party[1].hp,challenge.party[2].hp,challenge.party[3].hp=80,5,40
    challenge.party[2].item=158
    app.data=challenge
    app:launch(require("src.core.game4.frontier.Castle"..which).new(app,challenge),function() end)
    wait(40)
    return app.child,challenge
  end

  scene("party",function()
    app("Party")
    shot() wait(5) shot()
    press("right") shot()
    press("down") wait(4) shot()
    press("up","z") shot()
    press("z") shot() press("down") shot()
    press("up","z") shot() press("down") shot()
    press("up") game.pc:action("z") for _=1,3 do wait(9) shot() end
    wait(30) press("z")
    if not game.dualScreen then press("select") shot() press("select") end
  end)
  scene("shop",function()
    local _,c=app("Party")
    c:setRank(1,3)
    local function tap(...)
      for _,key in ipairs({...}) do game.pc:action(key) wait(26) end
    end
    tap("z","down","z","down","z","right","right") shot()
    game.pc:action("left") wait(2) game.pc:action("left") wait(3) shot() wait(20) shot()
    tap("right","down") shot() tap("z") shot()
    if not game.dualScreen then tap("select") shot() tap("select") end
    game.pc:action("z") wait(14) shot() wait(8) shot() wait(60) shot()
  end)
  scene("foes",function()
    local _,c=app("Foes")
    -- The screen's own words tell where it is.
    local function tap(...)
      for _,key in ipairs({...}) do game.pc:action(key) wait(26) end
    end
    shot()
    tap("z") shot() tap("z") shot()
    tap("z") shot() tap("z")
    tap("z","down","z") shot() tap("z") tap("z") shot() tap("z") shot()
    tap("down","z","z","z") shot() tap("z") wait(20) shot()
    tap("z","z","z") shot() tap("x")
    tap("right","z","down","z") shot() tap("z") game.pc:action("z") for _=1,3 do wait(7) shot() end
    wait(60) tap("z") shot()
    if not game.dualScreen then tap("select") shot() end
  end)
  scene("rooms",function()
    place(0,21)
    local app=App.open(game,11,nil,function() end)
    wait(24) shot()
    until_(function() return app.text end)
    wait(60) shot()
    until_(function() return app.menu and app.menu.items end)
    wait(12) shot()
    app.menu.cursor=2
    until_(function() return app.room.id==12 end)
    wait(30) shot()
    until_(function() return app.text end)
    wait(20) shot()
    until_(function() return game.battle end)
    wait(30) shot()
    until_(function() return game.battle.phase=="choose" end)
    wait(5) shot()
    game.battle:_finish("won","")
    until_(function() return not game.battle end)
    wait(30) shot()
    until_(function() return app.text end)
    wait(30) shot()
    until_(function() return app.room.id==11 and app.menu end)
    wait(12) shot()
  end)
  scene("banner",function()
    place()
    local app=App.open(game,12,nil,function() end)
    app.system.run=function() end
    wait(3)
    for round=0,7 do
      Rooms.banner(app.room,round)
      app.light={main=0,sub=0}
      wait(1) shot()
    end
  end)
  scene("brain",function()
    place(0,20)
    local app=App.open(game,11,nil,function() end)
    until_(function() return app.menu and app.menu.items end)
    app.data.battle=6 -- his is the seventh of the set
    app.data:meet()
    app.menu.cursor=2
    until_(function() return app.room.id==12 end)
    for i=1,1500 do
      if game.battle then break end
      if i%12==0 then app.pressed.a=true end
      if i%45==0 and #list<14 then shot() end
      wait(1)
    end
    for _=1,6 do wait(25) shot() end
    until_(function() return game.battle.phase=="choose" end)
    game.battle:_finish("won","You did well.")
    for _=1,3 do wait(20) shot() end
  end)
  game.pc=nil
end
