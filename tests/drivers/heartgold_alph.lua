-- Pictures of the Ruins of Alph: each stone panel on both screens and on one,
-- a tile being carried and turned, the glow of a finished panel and the
-- question of QUIT, the word on the slab, the message in the letters of Unown
-- and every page of the UNOWN Report.
--   HG_ALPH_OUT=/out hg-driver tests/drivers/heartgold_alph.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_ALPH_OUT"),"set HG_ALPH_OUT")
  local only=(os.getenv("HG_ALPH_ONLY") or ""):match(".+")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="alph" or Maps.region[id]=="sinjoh" then Maps[id]=row end end
  local Profile=require("src.core.game4.Profile")
  local Puzzle=require("src.core.game4.AlphPuzzle")
  local Report=require("src.core.game4.UnownReport")
  local Roster=require("src.core.game4.battle.Roster")
  package.loaded["src.core.game4.World"]=nil
  game.strict,game.title=true,nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.world.random=function() return 100 end
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,30,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player,game.menu,game.fieldPanel=p,nil,nil
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    Roster.prepare(game.cart,p)
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  -- Both screens below each other, or the only one.
  local function picture()
    game:draw()
    local top=game.canvas:newImageData()
    if not game.dualScreen then return top end
    local image=love.image.newImageData(512,768)
    image:paste(top,0,0,0,0,512,384)
    image:paste(game.bottom:newImageData(),0,384,0,0,512,384)
    return image
  end
  local function sheet(name,list,columns)
    local w,h=list[1]:getDimensions()
    local image=love.image.newImageData(w*columns,h*math.ceil(#list/columns))
    for i,one in ipairs(list) do image:paste(one,(i-1)%columns*w,math.floor((i-1)/columns)*h,0,0,w,h) end
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
  end
  local function wait(n) for _=1,n do game:step(1/30) end end
  local function show(screen) game.menu,game.fieldPanel=screen,true;return screen end
  local function scene(name,run) if not only or only:find(name,1,true) then run() end end
  local maps={[0]=312,314,316,318}

  scene("panels",function()
    local list={}
    for puzzle=0,3 do
      place(maps[puzzle],6,6,"up")
      game.dualScreen=true
      show(Puzzle.new(game,puzzle,function() game.menu=nil end))
      wait(8)
      list[#list+1]=picture()
    end
    sheet("panels",list,4)
  end)
  scene("moves",function()
    local list={}
    local function shot() list[#list+1]=picture() end
    place(312,6,6,"up")
    game.dualScreen=nil
    local screen=show(Puzzle.new(game,0,function() game.menu=nil end))
    wait(8);shot() -- the hint first
    local function press(...) for _,key in ipairs({...}) do screen:keypressed(key);wait(1) end end
    press("z","z");shot() -- the cursor
    press("left","z");shot() -- tile 6 in the hand, above its square
    press("up");shot() -- a corner stops it
    press("down","down");shot()
    press("right");shot() -- over tile 5
    press("x","z","z");wait(4);shot() -- turning
    wait(8)
    press("x");wait(4);shot()
    wait(16);shot();wait(60);shot()
    press("up","z");wait(3);shot()
    wait(3);shot()
    sheet("moves",list,4)
  end)
  scene("glow",function()
    local list={}
    place(318,6,6,"up")
    game.dualScreen=true
    local screen=show(Puzzle.new(game,3,function() game.menu=nil end))
    wait(8)
    for i,t in ipairs(screen.tiles) do t.x,t.y,t.turns=(i-1)%4+1,math.floor((i-1)/4)+1,0 end
    screen.tiles[1].stuck,screen.tiles[1].turns=nil,3
    for _,key in ipairs({"z","z","z"}) do screen:keypressed(key) end
    for _=1,8 do wait(5);if game.menu then list[#list+1]=picture() end end
    sheet("glow",list,4)
  end)
  scene("field",function()
    local list={}
    local function shot() list[#list+1]=picture() end
    for i,dual in ipairs({true,false}) do
      place(312,6,4,"up")
      game.dualScreen=dual or nil
      list={};shot()
      game.events:begin(2);wait(3)
      shot()
      sheet("slab-"..i,list,2)
      game.menu:keypressed("z");wait(2)
    end
    game.dualScreen=nil
    list={}
    for puzzle=0,3 do
      place(maps[puzzle],6,4,"up")
      game.events:begin(2);wait(3);shot()
      game.menu:keypressed("z");wait(2)
    end
    -- The new writing at the end of the entrance.
    place(323,25,20,"up")
    game.player.vars[tostring(0x403E)]=6
    game.events:begin(2)
    for _=1,1200 do
      wait(1)
      if game.dialog and not game.motion and not game.fade then
        game.textTime=1e6;shot();game:advance("z")
      elseif not game.events.thread then break end
    end
    sheet("field",list,4)
    -- The hall, the research center and the doors outside.
    list={}
    for _,spot in ipairs({{315,15,24},{321,7,6},{113,20,20},{313,6,6}}) do
      local x,z=spot[2],spot[3]
      place(spot[1],x,z,"up")
      local w=game.world.events[spot[1]].warps[1]
      if not game.world:canStand(spot[1],x,z) then game.player.x,game.player.z=w.x,w.z+1 end
      wait(2);game.areaTimer=0;shot()
    end
    sheet("places",list,4)
  end)
  scene("report",function()
    local function forms(n) local t={} for i=1,n do t[i]=(i*11)%26 end return t end
    for i,row in ipairs({{3,1,true},{26,8,true},{17,4,false}}) do
      local p=place(321,7,6,"up")
      p.caughtForms={["201"]=forms(row[1])}
      if i==2 then local l=p.caughtForms["201"];l[27],l[28]=27,26 end
      p.vars[tostring(0x403E)]=row[2]
      game.dualScreen=row[3] or nil
      local list={}
      local screen=show(Report.new(game,function() game.menu=nil end))
      wait(8)
      list[1]=picture()
      for _=1,24 do
        local page,lower=screen.page,screen.lower
        screen:keypressed("down")
        if #list==1 then wait(3);list[#list+1]=picture() end
        wait(16)
        if page==screen.page and lower==screen.lower then break end
        list[#list+1]=picture()
      end
      screen:keypressed("x");wait(1);list[#list+1]=picture()
      sheet("report-"..i,list,6)
    end
  end)
  -- Letters in the hall: against the player's Pokémon, sent out by the player,
  -- and as icons of the party.
  scene("unown",function()
    local list={}
    for _,form in ipairs({0,5,13,22,26,27}) do
      local p=place(315,15,24,"up")
      p.party[1]={species=201,form=form,level=20}
      p.party[2]={species=201,form=(form+1)%28,level=20,pid=0}
      Roster.prepare(game.cart,p)
      game.dualScreen=true
      game:startBattle(201,20,function() end,nil,nil,{form=form})
      for _=1,4000 do
        game:update(1/60)
        if game.battle.phase=="choose" then break end
      end
      list[#list+1]=picture()
      game.battle:keypressed("down");game.battle:keypressed("right");game.battle:keypressed("z")
      for _=1,40 do game:update(1/60) end
      list[#list+1]=picture()
      game.battle=nil
    end
    sheet("unown",list,6)
  end)
  love.event.quit()
end
