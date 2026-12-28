-- Pictures of the Game Corners: every page and state of Voltorb Flip on both
-- screens and on one, and the rooms with their prize lists. The region must be
-- open: the driver opens it in memory.
--   HG_CASINO_OUT=/out hg-driver tests/drivers/heartgold_casino.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_CASINO_OUT"),"set HG_CASINO_OUT")
  local only=os.getenv("HG_CASINO_ONLY")
  local Board=require("src.core.game4.voltorb.Board")
  local Flip=require("src.core.game4.VoltorbFlip")
  local Maps=require("src.core.game4.Maps")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  -- The driver comes after World.lua, which keeps the open maps to itself.
  local World=require("src.core.game4.World")
  local name,open=debug.getupvalue(World.weather,1)
  assert(name=="maps")
  for id,row in pairs(Maps.all) do
    if Maps.region[id]=="gamecorner" then Maps[id],open[id],World.names[id]=row,row,row.name end
  end
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  local function place(map,x,z,dir,coins)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,30,true,true,true,true
    p.coins,p.inventory=coins,{["444"]=1}
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    Roster.prepare(game.cart,p)
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function shot(name)
    game:draw()
    local image=game.canvas:newImageData()
    if game.dualScreen then
      local w,h=image:getDimensions()
      local both=love.image.newImageData(w,h*2)
      both:paste(image,0,0,0,0,w,h)
      both:paste(game.bottom:newImageData(),0,h,0,0,w,h)
      image=both
    end
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
  end
  -- Both ways the game can be shown.
  local function picture(name)
    game.dualScreen=true
    shot(name.."-two")
    game.dualScreen=nil
    shot(name.."-one")
  end
  local function scene(name,run) if not only or only=="" or only==name then run() end end

  scene("flip",function()
    local p=place(536,7,8,"up",1234)
    local panel=Flip.new(game,function() game.menu,game.fieldPanel=nil,nil end)
    game.menu,game.fieldPanel=panel,true
    -- Without a sound the messages that wait for one would be gone at once.
    local left,cheer={},0
    panel.audio={effect=function(_,id) left[id]=6 end,effectPlaying=function(_,id) return (left[id] or 0)>0 end,
      fanfare=function() cheer=60 end,fanfarePlaying=function() return cheer>0 end}
    local cards="2311411111444411311112111"
    function panel.board:deal()
      Board.deal(self)
      for id=0,24 do self.cards[id]=tonumber(cards:sub(id+1,id+1)) end
      for axis,step in pairs({row={5,1},col={1,5}}) do
        for i=0,4 do
          local points,voltorbs=0,0
          for j=0,4 do
            local card=self.cards[i*step[1]+j*step[2]]
            if card==4 then voltorbs=voltorbs+1 else points=points+card end
          end
          self.points[axis][i],self.voltorbs[axis][i]=points,voltorbs
        end
      end
      self.maxPayout=36
    end
    local function tick(n)
      for _=1,n or 1 do
        for id in pairs(left) do left[id]=left[id]-1 end
        cheer=cheer-1
        if game.menu then panel:update(1/30) end
      end
    end
    local function key(k) panel:keypressed(k);tick() end
    local function to(test)
      for _=1,4000 do
        if test(panel) then return end
        if panel.words.pause then key("z") else tick() end
      end
      error("stuck in "..tostring(panel.doing))
    end
    local function doing(name) return function() return panel.doing==name end end
    local function menu() return panel.menu end
    tick(3);picture("flip-01-fade")
    tick(20);picture("flip-02-typing")
    to(menu);tick();picture("flip-03-menu")
    key("down");key("z");to(function() return panel.doing=="info" and panel.menu end);tick()
    picture("flip-04-info")
    for i,view in ipairs({"how","hint","marks"}) do
      for _=2,i do key("down") end
      key("z")
      to(function() return panel.view==view and not panel.upperFade and panel.words.pause end)
      picture("flip-0"..(4+i).."-"..view)
      to(function() return panel.doing=="info" and panel.menu end)
    end
    key("x");to(function() return panel.doing=="menu" and panel.menu end);key("z")
    to(doing("wait"));tick(10);picture("flip-08-cards")
    key("z");tick(3);picture("flip-09-turning")
    to(function() return panel.box=="small" end);tick(3);picture("flip-10-first")
    to(function() key("z");return panel.doing=="wait" end)
    key("right");key("z")
    to(function() return panel.box=="small" end);tick(8)
    to(function() key("z");return panel.doing=="wait" end)
    key("right");key("select")
    to(function() return panel.padFocus and panel.marking end)
    key("z");key("right");key("down");key("z");tick(3);picture("flip-11-memo-buttons")
    key("x");to(function() return panel.doing=="memo" and not panel.padFocus end);tick(4)
    key("right");key("right");tick(3);picture("flip-12-memo-touch")
    key("left");key("select");tick(3);picture("flip-13-memo-closing")
    to(function() return panel.doing=="wait" and not panel.panel end)
    key("x");to(function() return panel.ask end);tick();picture("flip-14-quit")
    key("x");to(doing("wait"))
    panel:mousepressed(2*(20+4*32),40,1);tick()
    to(function() return panel.sprites.burst and panel.sprites.burst.id==1 end);tick(8);picture("flip-15-voltorb")
    to(function() return panel.box=="small" and panel.paid==0 end);tick(20);picture("flip-16-lost")
    to(function() return panel.doing=="reveal" and panel.tiles[24] end);tick(12);picture("flip-17-reveal")
    key("z");tick(8);picture("flip-18-down")
    to(function() return panel.doing=="menu" and panel.menu end)
    key("z");to(doing("wait"))
    for _,id in ipairs({0,1,16,20,21}) do
      if panel.board.cards[id]>1 then
        panel:mousepressed(2*(20+id%5*32),2*(20+math.floor(id/5)*32),1);tick(4)
        to(function() if panel.box=="small" then key("z") end;return panel.doing~="flip" end)
      end
    end
    to(doing("award"));tick(24);picture("flip-19-award")
    to(function() return panel.doing=="reveal" and panel.tiles[24] end);tick(20);key("z")
    to(function() return panel.doing=="round" and #panel.words.lines[2]>12 end);picture("flip-20-level")
    panel.thread,game.menu,game.fieldPanel=nil,nil,nil
    p.coins=50000
  end)
  scene("rooms",function()
    for _,at in ipairs({{"goldenrod",536,7,10,"up"},{"celadon",537,7,10,"up"},{"prizes",382,4,5,"up"}}) do
      place(at[2],at[3],at[4],at[5],1234)
      for _=1,30 do game:step(1/60) end
      shot("room-"..at[1])
    end
    local function list(name,map,x,z,choices)
      place(map,x,z,"up",12345)
      game:talk()
      local n,last=1,nil
      for _=1,4000 do
        if game.list and game.list~=last then
          if not choices[n] then break end
          game.list.cursor,last=choices[n],game.list
          game:action("z")
          n=n+1
        elseif game.dialog then game.textTime=1e7;game:advance("z") end
        game:step(1/60)
      end
      assert(game.list,"no list in "..name)
      for _=1,20 do game:step(1/60) end
      picture(name)
      game.list=nil
    end
    list("list-machines",536,13,6,{1})
    list("list-mons",536,11,6,{})
    list("list-held",382,3,3,{2})
    list("list-celadon",382,6,3,{})
  end)
  love.event.quit()
end
