-- Pictures of the Battle Frontier: the screen where a team is put together,
-- the Tower's rooms and battles, a Brain stepping in, the record boards, the
-- scratch cards and the grounds, on both screens and on one.
--   HG_FRONTIER_OUT=/out hg-driver tests/drivers/heartgold_frontier.lua
-- HG_FRONTIER_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FRONTIER_OUT"),"set HG_FRONTIER_OUT")
  local only=(os.getenv("HG_FRONTIER_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="frontier" then Maps[id]=row end end
  local App=require("src.core.game4.frontier.App")
  local Board=require("src.core.game4.frontier.Board")
  local BrainIntro=require("src.core.game4.frontier.BrainIntro")
  local Transition=require("src.core.game4.frontier.Transition")
  local Card=require("src.core.game4.frontier.ScratchCard")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Save=require("src.core.game4.frontier.Save")
  local Select=require("src.core.game4.frontier.Select")
  local Tower=require("src.core.game4.frontier.Tower")
  package.loaded["src.core.game4.World"]=nil
  game.strict,game.title=true,nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.world.random=function() return 100 end
  math.randomseed(4)

  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan") Profile.prepare(p)
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,60,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    p.party={}
    for i,row in ipairs({{157,126,53,98,89},{130,57,242,240,89},{65,94,247,7,115},{143,34,89,8,156},{150,94},{175,45}}) do
      p.party[i]={species=row[1],level=i==6 and 12 or 60,moves={unpack(row,2)},pid=1000*i,ot="Ethan",otId=p.trainerId,egg=i==6 or nil}
    end
    p.party[1].item,p.party[2].item=234,158
    p.vars["16614"]=1
    p.flags["2404"]=true
    p.frontier={points=1234}
    game.player,game.menu,game.fieldPanel,game.pc,game.battle,game.frontier=p,nil,nil,nil,nil,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.list,game.pages=nil,nil,nil,nil,{}
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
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
  local function press(...) for _,key in ipairs({...}) do game.pc:action(key);wait(1) end end
  local function scene(name,run) if not only or only:find(name,1,true) then run() end end
  -- Both screens the first time, one the second.
  local function twice(name,columns,run)
    for i,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      run()
      sheet(name.."-"..i,columns)
    end
    game.dualScreen=nil
  end

  scene("select",function()
    twice("select",4,function()
      place(265,15,7,"up")
      Select.open(game,"tower",3,function() end)
      wait(8);shot()
      press("z");shot()
      press("z","right");shot()
      press("z","z","down","z","z");shot()
      press("up","z");shot() -- an Egg may not enter
      press("x","left","z");shot() -- nor may Mewtwo
      press("x","up","z","z");shot() -- one too many
      press("x","down","down","down");shot()
    end)
  end)

  -- A challenge as the desk sends it up the lift.
  local function challenge(mode)
    local p=place(265,15,7,"up")
    local tower=Tower.new(game,false,mode)
    game.frontier=tower
    tower:choose(mode==0 and {0,1,2} or mode==1 and {0,1,2,3} or {0,1})
    tower:shuffle()
    if mode==2 then tower.ally=0;tower:invite() end
    tower:draw()
    -- What the desk, or the partner in the hall of trainers, has left behind.
    local left=mode==2 and {[16715]=255,[16717]=2,[16719]=1,[16720]=1} or {[16715]=255,[16716]=1,[16717]=1,[16718]=1}
    for id,value in pairs(left) do p.vars[tostring(id)]=value end
    return tower
  end
  -- Goes on until test is true, choosing the first row of everything.
  local function until_(test,limit)
    for i=1,limit or 9000 do
      if test() then return true end
      local app=game.pc
      if app and app.system and app.state=="run" and i%12==0 then app.pressed.a=true end
      if game.battle and i%20==0 then game.battle:keypressed("z") end
      wait(1)
    end
  end
  for mode,name in pairs({[0]="single",[1]="double",[2]="multi"}) do
    scene(name,function()
      twice(name,5,function()
        local tower=challenge(mode)
        App.open(game,mode==2 and 6 or 5,tower,function() end)
        wait(30);shot()
        wait(50);shot()
        until_(function() return game.pc.room and game.pc.room.id>6 end)
        wait(30);shot()
        until_(function() return game.pc.text end)
        wait(80);shot()
        until_(function() return game.battle end)
        wait(20);shot()
        until_(function() return game.battle.phase=="choose" end)
        wait(5);shot()
        game.battle:keypressed("down");game.battle:keypressed("right");shot()
        for _=1,3 do game.battle:keypressed("right") end
        game.battle.cursor=3
        game.battle:keypressed("z")
        wait(40);shot()
        until_(function() return not game.battle end)
        wait(90);shot()
        until_(function() return not game.pc or game.pc.menu end)
        wait(10);shot()
      end)
    end)
  end

  scene("menu",function()
    twice("menu",4,function()
      local tower=challenge(0)
      tower.number=4 tower.wins=3
      local app=App.open(game,5,tower,function() end)
      app.commands=setmetatable({TowerStartBattle=function() tower.won=true return true end},{__index=app.commands})
      until_(function() return app.menu end)
      wait(12);shot()
      app.pressed.down=true wait(2)
      app.pressed.down=true wait(2);shot()
      app.pressed.a=true wait(30);shot()
      app:pointer(210,112) wait(40);shot()
    end)
  end)

  scene("brain",function()
    for brain=1,6 do
      game.dualScreen=brain==1 or nil
      local app=App.open(game,({7,3,4,12,10,16})[brain] or 7,challenge(0),function() end)
      app.system.run=function() end
      wait(3)
      app.light={main=0,sub=0}
      local show=BrainIntro.new(app,brain)
      app.effect=show
      for i=1,400 do
        wait(1)
        if i%12==0 and #list<8 then shot() end
        if show.over then break end
      end
      sheet("brain-"..brain,8)
    end
    for kind=0,4 do
      local app=App.open(game,7,challenge(0),function() end)
      app.system.run=function() end
      wait(3)
      app.light={main=0,sub=0}
      local show=Transition.new(app,kind)
      app.effect=show
      for i=1,200 do
        wait(1)
        if i%7==0 and #list<8 then shot() end
        if show:step() then break end
      end
      sheet("transition-"..kind,8)
    end
    game.dualScreen=nil
  end)

  scene("boards",function()
    twice("boards",6,function()
      local p=place(265,13,6,"up")
      for id=0,110 do Save.setStat(p,id,id*7+3) end
      for id=0,35,3 do Save.setFlag(p,id,true) end
      for id=1,493 do if id%7>0 then Save.raiseSpecies(p,0,id,id) end end
      for _,row in ipairs({{0,1},{2,1},{0,2},{1,4},{2,6}}) do
        Board.open(game,row[1],row[2],0,function() end)
        wait(25);shot()
        game.pc=nil
      end
      Board.open(game,0,5,0,function() end)
      wait(25);shot()
      press("down","down","right","right","right","right");shot() -- S
      press("z");wait(3);shot()
      wait(6);shot()
      press("down","right","right");shot()
      press("z");wait(8);shot()
      Board.results(game,function() end)
      wait(12);shot()
    end)
  end)

  scene("cards",function()
    twice("cards",6,function()
      local p=place(272,47,37,"left")
      p.frontier.points=3
      math.randomseed(9)
      local card=Card.open(game,function() end)
      wait(34);shot()
      wait(60);shot()
      press("z","right");shot()
      press("z");wait(5);shot()
      wait(8);shot()
      wait(80);press("z");wait(110);press("z");wait(30)
      until_(function() return card.state=="show" end)
      wait(8);shot()
      until_(function() return card.state=="ready" end)
      wait(20);shot()
      until_(function() return card.state=="scratch" end)
      wait(5);shot()
      -- Three that match, the first of them wild.
      card.cells={4,0,0,1,1,1,2,2,4}
      card:action("z") wait(2)
      card:action("z") wait(8);shot()
      until_(function() return not card.coin end) wait(4)
      press("right","z") until_(function() return not card.coin end) wait(5);shot()
      card:pointer(200,172) wait(3)
      card:action("x") wait(2);shot()
      card:action("x") wait(14)
      press("right","z") until_(function() return card.state=="won" end) wait(14);shot()
      wait(20);shot()
      wait(4);shot()
      until_(function() return card.card==2 and card.state=="scratch" end)
      card:action("x") wait(3) card:action("z") until_(function() return card.card==3 and card.state=="scratch" end)
      wait(3);shot()
      card.cells={0,1,2,3,0,1,4,2,4}
      for i=1,3 do card.cursor=i card:action("z") until_(function() return not card.coin end) end
      wait(10);shot()
      wait(70);shot()
    end)
  end)

  scene("grounds",function()
    for _,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      for _,at in ipairs({{265,15,8},{272,47,24},{272,47,43},{273,8,11},{275,14,14},{276,12,14},{277,12,14},{278,13,14},
          {366,8,8},{411,18,24},{271,8,10},{531,4,8}}) do
        place(at[1],at[2],at[3],"up")
        wait(3)
        game.areaTimer=0
        shot()
      end
      sheet("grounds-"..(dual and 1 or 2),6)
    end
    game.dualScreen=nil
    -- The Exchange Service Corner with its points.
    place(272,47,43,"left")
    game.events:begin(23)
    for i=1,900 do
      wait(1)
      if game.dialog then game.textTime=1e6 if i%8==0 then if #list==0 then shot() end game:advance("z") end end
      if game.list then
        wait(2);shot()
        if #list>=4 then break end
        game:action("z")
      end
    end
    sheet("shop",4)
  end)
  -- Resting saves and goes back to the title.
  scene("rest",function()
    local tower=challenge(0)
    tower.number=4 tower.wins=3
    local app=App.open(game,5,tower,function() end)
    app.commands=setmetatable({TowerStartBattle=function() tower.won=true return true end},{__index=app.commands})
    until_(function() return app.menu end)
    wait(12)
    app.pressed.down=true wait(2)
    app.pressed.down=true wait(2)
    app.pressed.a=true
    wait(100);shot()
    app.pressed.a=true
    for i=1,600 do
      wait(1)
      if i%12==0 and #list<11 then shot() end
      if game.title then break end
    end
    wait(60);shot()
    sheet("rest",4)
  end)
  love.event.quit()
end
