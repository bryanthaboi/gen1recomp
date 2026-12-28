-- Pictures of the S.S. Aqua: the harbours, the film from both ports by day and
-- at night, the cabins on every trip and the scenes on board, from the real
-- scripts. The maps are opened for this even while their region file is shut.
-- Use a fresh, imported test identity.
--   HG_OUT=/out/ship hg-driver tests/drivers/heartgold_ship.lua
-- HG_PART plays only some parts, of film, maps and story.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out,only=assert(os.getenv("HG_OUT"),"set HG_OUT"),os.getenv("HG_PART") or ""
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="aqua" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local HARBOUR,PIER,DECK,CAPTAIN,SE,SW,NE,NW,B1F,PORT,QUAY=240,330,307,308,309,310,311,328,329,386,387
  local p
  local date,hour,weekday=os.date,12,1
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour,now.wday=hour,weekday+1 end
    return now
  end
  -- quest is how far the first trip is; boat 1 sails to Vermilion, 2 back.
  local function person(quest,boat,shown,map,x,z,dir,sprite)
    p=Profile.new(sprite or Actors.male,sprite==Actors.female and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,7,20000,"Silver",true,true
    p.party={{species=157,level=60,moves={33},pp={["33"]=35}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.vars,p.flags=p.vars or {},p.flags or {}
    game.title,game.player,game.pc,game.shade,game.dialog=nil,p,nil,nil,nil
    local function fresh()
      game.world=World.new(game.cart)
      game.scene=Scene.new(game.cart,game.world)
      game.world.random=function() return 100 end
      game.world:setPlayer(p)
      game:place()
    end
    -- The first visit fills in the flags of a new adventure.
    fresh()
    p.inventory["456"]=1
    for var,value in pairs({[0x40CB]=quest,[0x40E1]=boat,[0x40DC]=1,[0x411A]=0}) do p.vars[tostring(var)]=value end
    p.flags["2404"]=true
    for id=554,556 do p.flags[tostring(id)]=true end
    p.flags[tostring(553+shown)]=false
    p.flags["593"],p.flags["713"]=true,true
    for id,at in pairs({[533]=2,[535]=4,[538]=3}) do p.flags[tostring(id)]=quest>=at end
    p.map,p.x,p.z,p.y,p.dir=map,x,z,nil,dir
    fresh()
    game.fade,game.areaTimer=nil,0
  end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    for which,canvas in pairs({[""]=game.canvas,["-lower"]=game.dualScreen and game.bottom or nil}) do
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,which),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
  end
  local function step()
    if game.dialog and not game:isPrinting() then game:action("z") end
    game:update(1/30)
  end
  local function idle() return not (game.events.thread or game.events.checkFrame or game.motion or game.dialog or game.shade or game.pc) end
  -- Until found says so, with pictures at some of the ticks counted from here.
  local function play(found,at,name)
    for i=1,3600 do
      if (found or idle)() then return i end
      step()
      if at and at[i] then shot(name.."-"..i) end
    end
    error("The scene did not end at message "..tostring(game.dialog))
  end
  local function set(...) local t={} for _,v in ipairs({...}) do t[v]=true end return t end
  local function part(name) return only=="" or only:find(name,1,true) end
  local function wait(ticks) for _=1,ticks do game:update(1/30) end end

  if part("film") then
    for _,row in ipairs({{PIER,27,23,1,12},{QUAY,23,20,2,12},{PIER,27,23,1,22},{QUAY,23,20,2,18}}) do
      hour=row[5]
      for _,dual in ipairs(row[1]==PIER and hour==12 and {true,false} or {false}) do
        game.dualScreen=dual
        person(row[1]==PIER and 0 or 7,0,1,row[1],row[2],row[3],"up")
        p.vars[tostring(0x40DC)]=0
        play()
        local name=(row[1]==PIER and "olivine" or "vermilion")..hour..(dual and "-two" or "")
        shot(name)
        game:talk()
        play(function() return game.pc end,set(60),name)
        play(function() return not game.pc end,set(3,30,75,110,145,153),name)
        play(nil,set(3,30),name.."-aboard")
        shot(name.."-aboard")
      end
    end
    game.dualScreen,hour=false,12
  end
  if part("maps") then
    for _,row in ipairs({{HARBOUR,7,6},{PIER,18,23},{PIER,11,17},{PORT,7,6},{QUAY,18,20},{DECK,24,11},{DECK,10,11},
        {DECK,36,11},{CAPTAIN,5,8},{SE,7,6},{SE,19,6},{SW,7,7},{SW,20,7},{NE,6,8},{NE,20,9},{NW,8,9},{NW,20,8},
        {B1F,10,8},{B1F,29,10},{B1F,37,15},{B1F,46,6}}) do
      person(2,1,1,row[1],row[2],row[3],"down",row[2]%2==0 and Actors.female or nil)
      -- Trainers would see the player.
      game.events.checkFrame=nil
      shot(("map%d-%d"):format(row[1],row[2]))
    end
    for trip=2,3 do for _,row in ipairs({{SE,4,6},{SW,7,7},{NE,7,9},{NE,20,9},{NW,14,5},{NW,20,8},{B1F,12,11},{B1F,29,10}}) do
      person(7,trip-1,trip,row[1],row[2],row[3],"down")
      game.events.checkFrame=nil
      shot(("trip%d-map%d-%d"):format(trip,row[1],row[2]))
    end end
    weekday=5
    person(7,0,1,PIER,18,24,"up")
    require("src.core.game4.Profile").giveBadge(p,13)
    p.map=PIER;game:place();game.areaTimer=0
    shot("sabrina")
    weekday=1
  end
  if part("story") then
    local function scene(name,at,quest,shown,...)
      person(quest,1,shown,...)
      game.events.checkFrame=nil
      return function(go) go();play(nil,at,name);shot(name) end
    end
    scene("oak",set(40,80,120,200,400),0,1,HARBOUR,7,3,"down")(function()
      p.vars[tostring(0x411A)]=1;p.flags["593"]=false;game:place();game.areaTimer=0
    end)
    scene("sailor",set(60,150,260),0,1,HARBOUR,7,8,"down")(function() game:talk() end)
    scene("grandfather",set(30,45,60,75,90,150),0,1,DECK,24,15,"up")(function() game:walk("up") end)
    scene("below",set(20,40),2,1,B1F,37,17,"right")(function() game:walk("right") end)
    scene("captain",set(10,40),3,1,CAPTAIN,10,3,"down")(function() game:talk() end)
    scene("girl",set(10,60,200,300),4,1,B1F,1,12,"down")(function() game:talk() end)
    scene("bed",set(20,60,110,160),7,3,SE,17,4,"left")(function() game:walk("left") end)
    scene("plate",set(40,120),7,3,CAPTAIN,9,3,"down")(function()
      require("src.core.game4.Profile").giveBadge(p,15);game:talk() end)
    scene("quay",set(10,40),7,1,QUAY,23,18,"down")(function()
      p.vars[tostring(0x40E1)]=1;p.y=nil;game:place();game.areaTimer=0 end)
    wait(1)
  end
  print("PASS heartgold_ship")
end
