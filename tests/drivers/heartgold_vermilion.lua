-- Pictures of Vermilion City from the real scripts: the electric gates of the
-- Gym on, half off and off, Suicune and Eusine from both sides, the Fan Club,
-- Steven, Routes 5 and 6, the Underground Path and Diglett's Cave. The maps
-- are opened for this even while their region file is shut. Battles are won at
-- once. Use a fresh, imported test identity. HG_ONLY picks parts by name,
-- HG_DUAL=1 adds the lower screen.
--   HG_OUT=/out/vermilion hg-driver tests/drivers/heartgold_vermilion.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only=os.getenv("HG_ONLY")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="vermilion" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.VermilionGym")
  local CITY,GYM,CLUB,ROUTE6,PATH,CAVE=54,365,362,14,532,106
  local date,wday,hour=os.date,2,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour,now.min=wday,hour,0 end
    return now
  end
  game.dualScreen=os.getenv("HG_DUAL")=="1"
  local p
  local function begin(girl)
    p=Profile.new(girl and 97 or 0,girl and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=CITY,1309,338,"up"
    p.starter,p.money,p.rivalName=157,20000,"Silver"
    p.party={{species=157,level=60,moves={53},pp={["53"]=15}}}
    p.badges=0
    for i=0,7 do Profile.giveBadge(p,i) end
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
  end
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) after("won") end
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  game.audio.effectPlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local first
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local image=canvas:newImageData()
      first=first or image:getString()
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(image:encode("png"):getString())
      f:close()
    end
    return first
  end
  local function speak() return game.dialog and not game:isPrinting() end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if speak() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s message %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),tostring(game.dialog)))
  end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
  end
  local function var(id,value) p.vars[tostring(id)]=value end
  local function flag(id,on) p.flags[tostring(id)]=on end
  local function wait(seconds) for _=1,seconds*30 do game:update(1/30) end end
  local function part(name,run)
    if only and not (" "..only.." "):find(" "..name.." ",1,true) then return end
    begin(name=="club")
    run()
    print("part "..name)
  end

  part("town",function()
    for _,at in ipairs({{"center",1297,296,"down"},{"club",1293,311,"up"},{"gym",1300,317,"down"},
        {"rocks",1323,303,"right"},{"port",1309,338,"up"},{"pier",1338,328,"left"}}) do
      go(CITY,at[2],at[3],at[4])
      shot("town-"..at[1])
    end
  end)
  part("gym",function()
    go(GYM,6,21,"up")
    shot("gym-entrance")
    go(GYM,6,13,"up")
    local on=shot("gates-on")
    wait(0.2)
    assert(shot("gates-on-later")~=on,"the lightning stands still")
    p.vermilionGym={first=0,second=1,open=0}
    go(GYM,2,14,"up")
    p.vermilionGym={first=0,second=1,open=0}
    game:talk()
    play(speak)
    shot("switch")
    play()
    assert(p.vermilionGym.open==1)
    p.x,p.z=6,12
    game.world:setPlayer(p)
    shot("first-off")
    Gym.lock(game,1,false):update(1)
    assert(p.vermilionGym.open==2)
    shot("both-off")
    p.x,p.z=6,5
    shot("surge")
  end)
  part("suicune",function()
    for i,at in ipairs({{1322,332,"right"},{1335,327,"left"}}) do
      var(0x4070,1);var(0x4071,1)
      flag(671,false)
      go(CITY,at[1],at[2],at[3])
      shot("suicune-"..i)
      game:walk(at[3])
      play(function() return game.dialog~=nil end)
      play(speak)
      shot("eusine-"..i)
      local suicune=game.world:object(CITY,15)
      print("Suicune",suicune.x,suicune.z)
      play()
      shot("gone-"..i)
    end
  end)
  part("club",function()
    flag(0x118,true);flag(764,false);flag(0x119,true)
    go(CLUB,7,10,"up")
    shot("club")
    go(CLUB,14,6,"up")
    game:talk()
    play(speak)
    shot("chairman")
    play()
    go(CLUB,6,8,"left")
    game:talk()
    play()
    shot("doll-given")
    go(CITY,1294,311,"left")
    var(0x4130,1);flag(765,false)
    p.map,p.x,p.z,p.dir=CITY,1293,311,"down"
    game:place()
    play(function() return speak() and game.dialog:find("LATIAS") end)
    shot("steven")
    play()
    shot("steven-gone")
  end)
  part("routes",function()
    go(ROUTE6,1307,270,"up")
    shot("route6")
    go(ROUTE6,1309,267,"up")
    shot("route6-shut")
    flag(600,true)
    go(470,6,7,"up");shot("route6-gate")
    go(PATH,6,29,"right");shot("underground")
    go(469,5,8,"up");shot("route5-gate")
    go(13,1306,187,"up");shot("route5")
    go(13,1300,173,"up");shot("route5-north")
    go(517,4,7,"up");shot("route5-house")
    go(389,6,7,"up");shot("saffron-gate")
  end)
  part("cave",function()
    go(CAVE,4,5,"up");shot("cave-far")
    Profile.giveBadge(p,15)
    hour=13
    go(CAVE,36,6,"up");shot("brock")
    go(CAVE,37,9,"down");shot("cave-near")
  end)
  part("houses",function()
    go(358,8,14,"up");shot("center")
    go(360,5,6,"left");shot("mart")
    go(361,5,6,"up");shot("fishing-dude")
    go(363,5,6,"up");shot("central-house")
    go(364,5,6,"up");shot("south-house")
    var(0x4117,1) -- the wireless corner has been explained
    go(359,6,8,"up");shot("center-basement")
  end)
  print("HeartGold Vermilion: "..n.." pictures")
end
