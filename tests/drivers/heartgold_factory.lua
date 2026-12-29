-- Pictures of the Battle Factory: renting, trading, the summary, both rooms
-- with their belt and lamps, and a battle, on both screens and on one.
--   HG_FACTORY_OUT=/out hg-driver tests/drivers/heartgold_factory.lua
-- HG_FACTORY_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FACTORY_OUT"),"set HG_FACTORY_OUT")
  local only=(os.getenv("HG_FACTORY_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
  local App=require("src.core.game4.frontier.App")
  local Factory=require("src.core.game4.frontier.Factory")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Rooms=require("src.core.game4.frontier.FactoryRooms")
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
    p.map,p.x,p.z,p.dir=275,21,7,"up"
    p.starter,p.level=155,60
    p.party={{species=157,level=60,moves={126,53,98,89},pid=1000,ot="Ethan",otId=p.trainerId}}
    p.vars["16614"],p.vars["16707"],p.vars["16708"],p.vars["16706"]=1,type or 0,0,255
    p.flags["2404"]=true
    p.frontier={points=0}
    if streak then
      Save.setStat(p,11,streak) Save.setGoing(p,"factory",0,true)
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
  local function opened(s) for _=1,200 do if s.ready then break end wait(1) end wait(4) end
  local function scene(name,run)
    if only and not only:find(name,1,true) then return end
    for i,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      run()
      sheet(name.."-"..i,5)
    end
    game.dualScreen=nil
  end
  -- The rental or trade screen on its own.
  local function app(trading)
    local p=place()
    local app=App.open(game,3,nil,function() end)
    app.system.run=function() end
    local challenge=Factory.new(app,false,0,0)
    challenge:begin()
    if trading then challenge:rent() end
    app.data=challenge
    app:launch(require("src.core.game4.frontier.FactoryRental").new(app,challenge,trading),function() end)
    return app.child,p
  end

  scene("rent",function()
    local s=app(false)
    wait(24);shot() -- the belt moves
    wait(24);shot()
    opened(s)
    shot()
    wait(6);shot()
    press("right","z");shot()
    press("right");game.pc:action("z");wait(2);shot() -- the button flashes
    wait(14);shot()
    press("right","right","z","right","z");shot()
    press("right");shot()
    press("z","down");shot()
    press("up","right","z");wait(10);shot() -- sure?
    press("down");shot()
    press("up","z");wait(1)
    if not game.dualScreen then
      app(false)
      wait(110)
      press("select");shot()
      press("x");shot()
    end
  end)
  scene("trade",function()
    local s=app(true)
    opened(s)
    wait(6);shot()
    press("left");shot()
    press("right","right","z");shot()
    press("right");game.pc:action("z")
    for _=1,6 do wait(11);shot() end
    for _=1,300 do if s.ready and s.kind=="take" then break end wait(1) end
    wait(6);shot()
    press("right");shot()
    press("z");shot()
    press("z");wait(6);shot()
    press("x");press("down");shot()
    press("right");shot()
    press("z");wait(10);shot()
  end)
  scene("summary",function()
    local s=app(false)
    opened(s)
    press("z","z");wait(40);shot()
    press("right");wait(20);shot()
    press("z");wait(20);shot()
    if not game.dualScreen then press("select");shot() press("select") end
    press("x");wait(20);press("x");wait(50);shot()
  end)
  scene("rooms",function()
    place(0,14)
    local app=App.open(game,3,nil,function() end)
    wait(24);shot()
    until_(function() return app.text end)
    wait(60);shot()
    until_(function() return app.child end)
    opened(app.child)
    press("z","right","z","right","z","right","z","right","z","right","z") wait(6);shot() press("z")
    wait(40);shot()
    until_(function() return app.room.id==4 end)
    wait(20);shot()
    until_(function() return game.battle end)
    wait(30);shot()
    until_(function() return game.battle.phase=="choose" end)
    wait(5);shot()
    game.battle:_finish("won","")
    until_(function() return not game.battle end)
    wait(30);shot()
    until_(function() return app.menu end)
    wait(12);shot()
  end)
  scene("lamps",function()
    place()
    local app=App.open(game,4,nil,function() end)
    app.system.run=function() end
    wait(3)
    for colors=0,4 do
      Rooms.lamps(app.room,colors)
      app.light={main=0,sub=0}
      wait(1);shot()
    end
  end)
  scene("brain",function()
    local p=place(0,20)
    p.vars["16706"]=255
    local app=App.open(game,3,nil,function() end)
    local rental
    for i=1,6000 do
      if app.room.id==4 or not game.pc then break end
      if app.child then
        local s=app.child
        if s.ready and i%16==0 then
          s.key=(s.key or 0)+1
          app:action(s.ask and "z" or s.menu and s.at==6 and "right" or not s.menu and s:chosen(s.at) and "right" or "z")
        end
      elseif i%12==0 then app.pressed.a=true end
      wait(1)
    end
    for i=1,900 do
      if game.battle then break end
      if i%12==0 then app.pressed.a=true end
      if i%45==0 and #list<14 then shot() end
      wait(1)
    end
    wait(20);shot()
  end)
  game.pc=nil
end
