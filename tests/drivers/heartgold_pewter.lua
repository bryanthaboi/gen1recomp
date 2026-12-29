-- Pictures from Route 2 to Mt. Moon, from the real scripts: every place by day,
-- the fossils and Brock in Pewter City, the rival, and the square by day, on a
-- quiet night and with the Clefairy. The maps are opened for this even while
-- their region file is shut. Battles are won at once. Use a fresh, imported
-- test identity. HG_PEWTER picks parts: places museum brock rival square dance.
--   HG_OUT=/out/pewter hg-driver tests/drivers/heartgold_pewter.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="pewter" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile,Inventory=require("src.core.game4.Profile"),require("src.core.game4.Inventory")
  local CITY,MUSEUM,GYM,R3,MOON,CAVE,SQUARE,DANCE=51,471,473,11,107,448,449,513
  local p
  local date,hour,weekday=os.date,12,4
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour,now.wday=hour,weekday end
    return now
  end
  local function person(vars,flags)
    p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=CITY,1048,108,"up"
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,1,20000,"Silver",true,true
    p.party={{species=157,level=66,moves={53,91},pp={}},{species=25,level=40,moves={85},pp={}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.badges,p.badgeSet=p.badges or 0,p.badgeSet or {}
    for id=0,7 do Profile.giveBadge(p,id) end
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    game.fade=nil
    p.flags["2404"]=true
    for id,value in pairs(vars or {}) do p.vars[tostring(id)]=value end
    for id,value in pairs(flags or {}) do p.flags[tostring(id)]=value end
  end
  game.challenge=function(_,_,_,after) after("won") end
  game.audio.fanfarePlaying=function() return false end
  game.audio.effectPlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(game.canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function speak() return game.dialog and not game:isPrinting() end
  local function play(found,seconds)
    for _=1,(seconds or 120)*30 do
      if found and found() then return true end
      if speak() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    error(("The scene did not end: map %d %d,%d message %s"):format(p.map,p.x,p.z,tostring(game.dialog)))
  end
  local function wait(ticks) for _=1,ticks do game:update(1/30) end end
  local function line() play(speak) end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    wait(10)
    game.areaTimer=0
  end
  local function press(dir) game:action(dir) end
  local function step(dir)
    game.input:keypressed(dir)
    for _=1,40 do game:update(1/30);if game.motion then break end end
    game.input:keyreleased(dir)
  end
  local story=os.getenv("HG_PEWTER") or "places museum brock rival square dance"
  local function part(name) return story:find(name,1,true) end

  if part("places") then
    person({[0x40F5]=1},{["604"]=true})
    for _,at in ipairs({{"route2",414,1048,140,"down"},{"nugget-house",417,4,6,"up"},{"route2-gate",418,5,8,"up"},
      {"forest-south",147,32,72,"up"},{"forest-middle",147,40,45,"up"},{"route2-south",10,1040,205,"up"},
      {"city",CITY,1048,95,"up"},{"city-gym",CITY,1048,109,"down"},{"museum",MUSEUM,10,14,"up"},{"gym",GYM,7,20,"up"},
      {"center",475,8,15,"up"},{"mart",474,4,8,"left"},{"house-northeast",472,5,8,"up"},{"house-southwest",477,5,8,"up"},
      {"route3-west",R3,1100,118,"up"},{"route3-stones",R3,1096,117,"up"},{"route3-moon",R3,1172,104,"up"},
      {"moon",MOON,10,8,"up"},{"moon-inner",CAVE,5,5,"down"},{"shop",518,5,8,"up"}}) do
      go(at[2],at[3],at[4],at[5]);shot(at[1])
    end
  end
  if part("museum") then
    person()
    for _,id in ipairs({103,101,102,99,100,104,105}) do Inventory.add(p,id,1) end
    local man=game.world:object(MUSEUM,0)
    go(MUSEUM,man.x,man.z+1,"up")
    game:action("z");line();shot("fossil-asks")
    play(function() return game.menu or game.list or game.choices end,20);wait(10);shot("fossil-list")
  end
  if part("brock") then
    person()
    p.trainers["308"],p.trainers["685"]=true,true
    local man=game.world:object(GYM,1)
    go(GYM,man.x,man.z+1,"up")
    shot("brock");game:action("z");line();shot("brock-speaks")
    play();shot("brock-after")
  end
  if part("rival") then
    person({[0x40F5]=0},{["604"]=false})
    go(R3,1172,103,"up")
    step("up")
    play(function() return p.map==MOON and not game.fade end,20);wait(8);shot("rival-waits")
    line();shot("rival-speaks")
    game:action("z");play(function() return not game.dialog end);wait(25);shot("rival-leaves")
    play();shot("rival-gone")
  end
  if part("square") then
    for _,at in ipairs({{"day",12},{"night",21}}) do
      hour=at[2]
      person({[0x40F5]=1},{["604"]=true})
      go(SQUARE,28,10,"down");shot("square-"..at[1])
      go(SQUARE,18,11,"up");shot("shop-door-"..at[1])
    end
  end
  if part("dance") then
    hour,weekday=21,2
    person({[0x40F5]=1},{["604"]=true})
    go(CAVE,5,5,"down")
    -- Onto the last tile, and through the way out.
    step("down");play();step("down")
    if p.map==CAVE and not game.fade then step("down") end
    play(function() return p.map~=CAVE and not game.fade end,20)
    assert(p.map==DANCE,"The dance is on another map: "..p.map)
    play();shot("dance-square")
    go(DANCE,9,17,"up");shot("dance-before")
    step("up")
    for i=1,14 do wait(54);shot("dance-"..i) end
    play();shot("dance-over")
  end
  print("heartgold_pewter: "..n.." pictures")
end
