-- Pictures of the Battle Hall: the type board, the summary, the corridor, the
-- stage, a battle and Argenta, on both screens and on one.
--   HG_HALL_OUT=/out hg-driver tests/drivers/heartgold_hall.lua
-- HG_HALL_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_HALL_OUT"),"set HG_HALL_OUT")
  local only=(os.getenv("HG_HALL_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
  local App=require("src.core.game4.frontier.App")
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
    p.map,p.x,p.z,p.dir=276,7,9,"left"
    p.starter,p.level=155,60
    p.party={}
    for i=1,2 do p.party[i]={species=157,level=60,moves={126,53,98,89},pid=1000*i,ot="Ethan",otId=p.trainerId} end
p.vars["16614"],p.vars["16710"],p.vars["16709"]=1,type or 0,battle and 0 or 255
    p.flags["2404"]=true
    p.frontier={points=0}
    if streak then
      Save.setStat(p,34,streak) Save.setStat(p,35,streak) Save.setStat(p,36,157) Save.setGoing(p,"hall",0,true)
      for i=37,45 do Save.setStat(p,i,i==39 and 10 or i%4+1+16*(i%3+2)) end
    end
    if battle then -- taken up again after a rest
      local none={} for i=1,20 do none[i]=0 end
      Save.keep(p,"hall",{type=type,battle=battle,slots={0},trainers=none,sets=none})
    end
    game.player,game.menu,game.fieldPanel,game.pc,game.battle,game.frontier=p,nil,nil,nil,nil,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.list,game.pages=nil,nil,nil,nil,{}
    -- What the desk leaves in passing. Arriving clears these.
    p.vars["16387"],p.vars["16386"],p.vars["16389"]=battle and 1 or 0,0,1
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
  -- The board of a challenge that got this far.
  local function board(streak,battle)
    place(0,streak,battle)
    local app=App.open(game,9,nil,function() end)
    until_(function() return app.child end)
    opened(app.child)
    return app.child,app
  end
  scene("board",function()
    local s=board(23)
    shot()
    press("right");shot()
    press("down","down","down");shot()
    press("right","down");shot() -- the button
    s.cursor=1
    press("right","z");shot() -- sure?
    press("down");shot()
    press("up")
    if not game.dualScreen then press("x");wait(20);press("select");shot() press("select") end
  end)
  scene("matron",function()
    local s=board(49,9)
    press("z");shot()
    press("z")
    until_(function() return s.words end)
    for _=1,3 do wait(70);shot() game.pc:action("z") end
    for _=1,60 do if s.ready then break end game.pc:action("z") wait(8) end
    wait(6);shot()
    press("z");shot()
  end)
  scene("summary",function()
    board(23)
    press("up","right","z");wait(40);shot()
    for _=1,2 do press("right");wait(20);shot() end
    if not game.dualScreen then press("select");shot() press("select") end
    press("x");wait(50);shot()
  end)
  scene("stage",function()
    place(0,49,9)
    local app=App.open(game,9,nil,function() end)
    wait(24);shot()
    until_(function() return app.text end)
    wait(60);shot()
    local s
    until_(function() return app.child end)
    s=app.child
    opened(s)
    for _=1,90 do if s.over then break end game.pc:action("z") wait(12) end
    for i=1,2400 do
      if game.battle then break end
      if i%12==0 then app.pressed.a=true end
      if i%45==0 and #list<12 then shot() end
      wait(1)
    end
    wait(30);shot()
    until_(function() return game.battle.phase=="choose" end)
    wait(5);shot()
    game.battle:_finish("won","")
    until_(function() return not game.battle end)
    for _=1,6 do wait(40);shot() app.pressed.a=true end
  end)
  scene("double",function()
    place(1)
    local app=App.open(game,9,nil,function() end)
    until_(function() return app.child end)
    local s=app.child
    opened(s)
    for _=1,40 do if s.over then break end game.pc:action("z") wait(12) end
    until_(function() return app.room.id==10 end)
    for _=1,6 do wait(30);shot() end
    until_(function() return game.battle end)
    until_(function() return game.battle.phase=="choose" end)
    wait(5);shot()
    game.battle:_finish("won","")
    until_(function() return app.menu end)
    wait(12);shot()
  end)
  -- Everybody who can come here.
  scene("people",function()
    place(0)
    local app=App.open(game,10,nil,function() end)
    app.system.run=function() end
    local Trainers=require("src.core.game4.frontier.Trainers")
    local at,seen=0,{}
    for id=0,308 do
      local sprite=Trainers.sprite(game.cart,Trainers.record(game.cart,id).class)
      if not seen[sprite] then
        seen[sprite]=true
        app.room:gfx(sprite,1)
        app.room:add({id=100+at,sprite=sprite,dir=1,x=app.room.x+12+at%10*24,y=app.room.y+90},at%10+1)
        at=at+1
        if at%10==0 then
          wait(1) app.light={main=0,sub=0} wait(1);shot()
          for slot=1,10 do app.room.objects[slot]=nil end
        end
      end
    end
    wait(2);shot()
  end)
  game.pc=nil
end
