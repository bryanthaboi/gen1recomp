-- Pictures of the Battle Arcade: the board and its button, the hall with an
-- event on its floor, a battle and Dahlia, on both screens and on one.
--   HG_ARCADE_OUT=/out hg-driver tests/drivers/heartgold_arcade.lua
-- HG_ARCADE_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_ARCADE_OUT"),"set HG_ARCADE_OUT")
  local only=(os.getenv("HG_ARCADE_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
  local App=require("src.core.game4.frontier.App")
  local Board=require("src.core.game4.frontier.ArcadeBoard")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Save=require("src.core.game4.frontier.Save")
  package.loaded["src.core.game4.World"]=nil
  game.strict,game.title=true,nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.world.random=function() return 100 end

  -- As the desk leaves it.
  local function place(type,streak,battle)
    math.randomseed(4)
    local p=Profile.new(0,"Ethan") Profile.prepare(p)
    p.map,p.x,p.z,p.dir=278,14,6,"up"
    p.starter,p.level=155,60
    p.party={}
    for i,row in ipairs({{157,126,53,98,89},{130,57,242,240,89},{65,94,247,7,115}}) do
      p.party[i]={species=row[1],level=60,moves={unpack(row,2)},pid=1000*i,ot="Ethan",otId=p.trainerId}
    end
    p.vars["16614"],p.vars["16714"],p.vars["16713"]=1,battle and 2 or 255,type or 0
    p.flags["2404"]=true
    p.frontier={points=0}
    if streak then Save.setStat(p,94,streak) Save.setStat(p,95,streak) Save.setGoing(p,"arcade",0,true) end
    if battle then -- taken up again after a rest
      local people={} for i=1,14 do people[i]=20+i end
      Save.keep(p,"arcade",{type=type or 0,battle=battle,speed=3,random=0,slots={0,1,2},items={158,158,158},trainers=people,sets={300,310,320}})
    end
    game.player,game.menu,game.fieldPanel,game.pc,game.battle,game.frontier=p,nil,nil,nil,nil,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.list,game.pages=nil,nil,nil,nil,{}
    -- What the desk leaves in passing. Arriving clears these.
    p.vars["16387"],p.vars["16386"],p.vars["16389"],p.vars["16390"]=battle and 1 or 0,0,1,2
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
  local function until_(test,limit)
    for i=1,limit or 9000 do
      if test() then return true end
      local app=game.pc
      if app and app.system and app.state=="run" and i%12==0 then app.pressed.a=true end
      if game.battle and i%20==0 then game.battle:keypressed("z") end
      wait(1)
    end
    error("The Arcade waits for something else")
  end
  -- Each board brings what the scene wants.
  local want
  local fill=Board.fill
  Board.fill=function(...)
    local panels=fill(...)
    if want then for i=0,15 do panels[i]=want end end
    return panels
  end
  local function scene(name,run)
    if only and not only:find(name,1,true) then return end
    for i,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      want=nil
      run()
      sheet(name.."-"..i,5)
    end
    game.dualScreen=nil
  end
  local function open(type,streak,battle)
    place(type,streak,battle)
    return App.open(game,15,nil,function() end)
  end
  local function playBoard(app)
    until_(function() return app.child and app.child.running end)
    wait(3)
    game.pc:action("z")
    until_(function() return not app.child end)
  end
  scene("board",function()
    local app=open(0,42,3)
    until_(function() return app.child end)
    local s=app.child
    for _=1,3 do wait(22);shot() end
    until_(function() return s.running end)
    wait(4);shot()
    if not game.dualScreen then game.pc:action("select");wait(3);shot() game.pc:action("up") wait(3) end
    wait(30);shot()
    game.pc:action("z");wait(1);shot()
    if game.dualScreen then wait(3);shot() end
    wait(9);shot()
    until_(function() return not app.child end)
    wait(8);shot()
  end)
  scene("hall",function()
    want=9
    local app=open(0)
    for _=1,3 do wait(40);shot() end
    playBoard(app)
    for _=1,9 do wait(26);shot() if app.text then app.pressed.a=true end end
    until_(function() return game.battle end)
    until_(function() return game.battle.phase=="choose" end)
    wait(5);shot()
    game.battle:_finish("won","")
    until_(function() return not game.battle end)
    for _=1,5 do wait(30);shot() app.pressed.a=true end
  end)
  scene("events",function()
    for _,id in ipairs({15,20,23,6}) do
      want=id
      local app=open(0)
      playBoard(app)
      wait(40);shot()
      wait(50);shot()
      app.pressed.a=true
      wait(60);shot()
    end
  end)
  -- Both teams change sides.
  scene("swap",function()
    want=27
    local app=open(0,0,2)
    playBoard(app)
    for _=1,20 do
      wait(14);shot()
      if app.text then app.pressed.a=true end
    end
    until_(function() return game.battle and game.battle.phase=="choose" end)
    wait(5);shot()
  end)
  -- How she gets into the hall.
  scene("arrival",function()
    want=30
    local app=open(0,20,6)
    until_(function() return app.menu end)
    app.pressed.a=true
    for i=1,3000 do
      if app.child then break end
      if app.text and i%12==0 then app.pressed.a=true end
      if i%25==0 and #list<20 then shot() end
      wait(1)
    end
  end)
  scene("dahlia",function()
    want=30
    local app=open(0,20,6)
    until_(function() return app.room.id==16 end)
    for i=1,1500 do
      if app.child then break end
      if i%12==0 then app.pressed.a=true end
      if i%30==0 and #list<9 then shot() end
      wait(1)
    end
    playBoard(app)
    for i=1,1500 do
      if game.battle then break end
      if i%12==0 then app.pressed.a=true end
      if i%40==0 and #list<14 then shot() end
      wait(1)
    end
    until_(function() return game.battle.phase=="choose" end)
    wait(5);shot()
    game.battle:_finish("won","")
    until_(function() return not game.battle end)
    for _=1,4 do wait(40);shot() app.pressed.a=true end
  end)
  Board.fill=fill
  game.pc=nil
end
