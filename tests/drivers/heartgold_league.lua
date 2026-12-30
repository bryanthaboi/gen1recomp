-- Pictures of Victory Road, Indigo Plateau and the Pokémon League from the
-- real scripts: a boulder, a fall through a hole, the rival, the lobby, every
-- room with its doors, and Lance's scene up to the Hall of Fame. The maps are
-- opened for this even while their region files are shut. Battles are won at
-- once, but for the pictures of how they begin at the end. Use a fresh,
-- imported test identity.
--   HG_OUT=/out/league [HG_ONLY=battles] hg-driver tests/drivers/heartgold_league.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  local open={victoryroad=true,league=true,tohjo=true}
  for id,row in pairs(Maps.all) do if open[Maps.region[id]] then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  -- The ceremony has a driver of its own.
  local halted
  require("src.core.game4.field.ops.Index").ops[514]={"HallOfFameAnim","h",run=function(s)
    halted,s.stop=true,true
    s.game.events.data.conditions={}
  end}
  local ONE,TWO,THREE,PLATEAU,LOBBY,LANCE,HALL,WIFI=124,178,179,58,300,305,306,539
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=ONE,46,58,"up"
  p.starter,p.spawn,p.money,p.rivalName=155,7,20000,"Silver"
  p.party={{species=157,level=50,moves={33,70},pp={["33"]=35,["70"]=15}}}
  p.badges=0
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  for badge=0,7 do Profile.giveBadge(p,badge) end
  for _,id in ipairs({522,592,593}) do p.flags[tostring(id)]=true end
  local challenge=game.challenge
  game.challenge=function(_,_,_,after) after("won") end
  game.audio.fanfarePlaying=function() return false end
  local date,wday=os.date,5
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour=wday,12 end
    return now
  end
  local n=0
  local function write(name,canvas)
    local f=assert(io.open(("%s/%03d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    write(name,game.canvas)
    if game.dualScreen then write(name.."-lower",game.bottom) end
  end
  local function speak() return game.dialog and not game:isPrinting() end
  local last
  function game.onMessage(_,bank,id) last=bank.."/"..id end
  local function says(id) return function() return last==id and speak() end end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if speak() then game:action("z") end
      if game.list then game:action("x") end
      game:update(1/30)
      if not found and not game.events.thread and not game.events.checkFrame and not game.motion
        and not game.dialog and not game.fade and not game.shade then return true end
    end
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s message %s %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),
      tostring(game.dialog),table.concat({tostring(e.checkFrame),tostring(game.motion),tostring(game.fade),tostring(game.shade),
        tostring(game.battle),tostring(game.menu)}," ")))
  end
  local function wait(seconds) for _=1,seconds*30 do game:update(1/30) end end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
  end
  local function walk(dir,times)
    for _=1,times or 1 do game:walk(dir);play() end
  end
  -- The follower comes out with the first steps.
  local function stroll(back,forth) walk(back);walk(forth) end

  -- How the battles begin: with HG_ONLY=battles, just this.
  local function battles()
    for _,row in ipairs({{301,245,"will"},{302,247,"koga"},{303,418,"bruno"},{304,246,"karen"},{LANCE,244,"lance"},{THREE,272,"rival"}}) do
      go(row[1],6,row[1]==LANCE and 14 or 12,"up")
      if row[1]==THREE then go(THREE,38,20,"up") end
      game.dualScreen=row[1]==LANCE
      game:draw() -- the battle opens over the last picture of the room
      challenge(game,"trainer",row[2],function() end)
      for i=1,row[1]==THREE and 9 or 34 do
        wait(row[1]==THREE and 0.6 or i<=30 and 0.1 or 0.5)
        shot(("battle-%s-%02d"):format(row[3],i))
      end
      game.battle,game.dualScreen=nil,false
    end
  end
  if os.getenv("HG_ONLY")=="battles" then return battles() end
  go(ONE,46,58,"up");shot("gate-1f")
  go(ONE,43,53,"up");shot("boulder")
  game:talk();play(function() return speak() end);shot("strength");play()
  game:walk("up");wait(0.2);shot("push");play();shot("pushed")
  go(ONE,19,9,"up");shot("stairs-1f")
  go(TWO,8,30,"up");shot("second-west")
  go(TWO,9,27,"up");shot("second-boulder")
  go(TWO,51,28,"left");shot("second-east")
  go(THREE,50,38,"up");shot("third")
  -- Into a hole, a picture every fifth of a second.
  go(THREE,55,40,"down");walk("down")
  game:walk("down")
  for i=1,40 do
    wait(0.2)
    shot(("fall-%02d"):format(i))
    if p.map==TWO and not game.events.thread and not game.motion then break end
    if speak() then game:action("z") end
  end
  play()
  assert(p.map==TWO,"No fall")
  go(THREE,38,24,"up");walk("up");walk("up");shot("corner")
  game:walk("up");play(says("128/0"));shot("rival")
  play(says("128/1"));shot("rival-after")
  play()
  go(PLATEAU,912,216,"up");shot("plateau-south")
  go(PLATEAU,913,203,"right");shot("sign")
  go(PLATEAU,912,202,"up");shot("plateau")
  game:walk("up");play();walk("up");play();shot("lobby-door")
  assert(p.map==LOBBY,"No way in")
  go(LOBBY,11,20,"up");stroll("down","up");shot("lobby")
  go(LOBBY,6,21,"up");game:talk();play(function() return game.world.heal end);wait(1);shot("nurse");play()
  go(LOBBY,16,21,"up");shot("clerk")
  game:talk();play(function() return game.list end);game:action("z");play(function() return game.menu end);wait(1);shot("mart")
  game.menu=nil;game.fieldPanel=nil;play()
  go(LOBBY,15,13,"up");shot("rankings")
  go(LOBBY,11,10,"up");walk("up");shot("guard")
  game:talk();play(function() return speak() end);shot("guard-says");play();shot("guard-aside")
  go(WIFI,8,8,"up");shot("wifi")
  -- On a Monday the rival is about.
  wday=2;p.vars[tostring(0x40FC)]=2
  go(LOBBY,11,17,"up");walk("up");walk("up");game:walk("up")
  play(function() return speak() end);shot("rematch");play()
  p.vars[tostring(0x40FC)]=0
  go(LOBBY,11,9,"up");game:talk();play();walk("up")
  for _,room in ipairs({{301,"will",11},{302,"koga",12},{303,"bruno",11},{304,"karen",11}}) do
    game:walk("up")
    play(function() return p.map==room[1] and not game.fade and game.events.thread and p.z<20 end);shot(room[2].."-in")
    play();shot(room[2].."-door")
    walk("up",16-room[3]);shot(room[2])
    game:talk();play(function() return speak() end);shot(room[2].."-says")
    play();shot(room[2].."-beaten")
    p.x,p.z,p.y=6,3,nil;p.dir="up"
    game.follower=nil
    wait(0.5);shot(room[2].."-exit")
  end
  game:walk("up");play(function() return p.map==LANCE and not game.fade end);wait(1);shot("lance-in")
  play();assert(p.x==6 and p.z==22,"In Lance's room");shot("lance-door")
  walk("up",6);shot("lance-hall")
  walk("up",5);shot("lance")
  game:walk("up")
  for i=1,60 do
    if halted then break end
    play(function() return halted or speak() end)
    if halted then break end
    shot(("scene-%02d-map%d"):format(i,p.map))
    game:action("z");wait(0.1)
  end
  assert(halted and p.map==HALL,"No Hall of Fame")
  shot("machine")
  battles()
  print("HeartGold Pokémon League: "..n.." pictures")
end
