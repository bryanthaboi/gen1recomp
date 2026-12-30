-- Pictures of Cianwood's back door, from the real maps and scripts: the Cliff
-- Edge Gate, Routes 47 and 48, the Cliff Cave and the Embedded Tower's rooms.
-- The maps are opened for this even while their region file is shut. Use a
-- fresh, imported test identity. HG_CLIFFS picks parts of it.
--   HG_OUT=/out hg-driver tests/drivers/heartgold_cliffs.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="cliffs" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local Travel=require("src.core.game4.field.Travel")
  local CIANWOOD,GATE,R47,R48,CAVE,KYOGRE,RAYQUAZA=75,279,151,152,342,525,526
  local TOWER=0x40F9
  local date,hour,weekday=os.date,12,3
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour,now.wday=hour,weekday end
    return now
  end
  local p=Profile.new(Actors.male,"Ethan")
  p.map,p.x,p.z,p.dir=CIANWOOD,173,347,"left"
  p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,5,20000,"Silver",true,true
  p.party={{species=157,level=66,moves={53},pp={["53"]=15}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  p.badges,p.badgeSet=p.badges or 0,p.badgeSet or {}
  for id=0,15 do Profile.giveBadge(p,id) end
  p.nationalDex=true
  p.inventory=p.inventory or {}
  p.inventory["1"],p.inventory["535"]=1,1
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  game.fade=nil
  p.flags[tostring(0x964)],p.flags[tostring(0xF5)]=true,true
  p.vars[tostring(TOWER)]=2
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
  local function go(map,x,z,dir,y)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,y
    game:place()
    if y then p.y=y end
    play()
    game.areaTimer=0
  end
  local story=os.getenv("HG_CLIFFS") or "gate route47 cave route48 kyogre rayquaza battle"
  local function part(name) return story:find(name,1,true) end

  if part("gate") then
    go(CIANWOOD,171,347,"left");shot("cianwood-door")
    game:walk("left")
    line();shot("gate-chuck")
    game:action("z");line();shot("gate-chuck-tells")
    play();shot("gate-chuck-gone")
    go(GATE,34,21,"up");game:talk();line();shot("gate-woman");play()
    go(GATE,24,36,"right");shot("gate-below")
    go(GATE,39,28,"up",16);shot("gate-water")
  end
  p.vars[tostring(TOWER)]=3
  if part("route47") then
    p.flags[tostring(0x2DF)]=false
    go(R47,149,385,"down");shot("r47-gate")
    go(R47,131,392,"down");shot("r47-cave-mouths")
    go(R47,99,391,"up",208);shot("r47-bridge")
    game:talk();line();shot("r47-wake");play()
    go(R47,103,377,"left",208);shot("r47-upper-bridge")
    go(R47,99,365,"up");shot("r47-pair")
    go(R47,117,392,"down");shot("r47-below")
    go(R47,79,399,"left");shot("r47-incense")
    go(R47,87,391,"up");shot("r47-tower")
    game:walk("up");play(function() return game.motion or game.fade or p.map==KYOGRE end);wait(4);shot("r47-tower-enter")
    play()
    -- Chuck stays away while the player is expected at the tower.
    weekday=1
    p.flags[tostring(0x964)],p.vars[tostring(TOWER)]=true,4
    go(R47,80,372,"up");shot("r47-chuck")
    weekday,p.vars[tostring(TOWER)]=3,3
    for _,at in ipairs({{18,"evening"},{22,"night"}}) do
      hour=at[1];go(R47,87,391,"up");shot("r47-tower-"..at[2])
    end
    hour=12
    -- Arriving anywhere ends Surf, so the mount comes last.
    go(R47,99,386,"up",8);Travel.set(game,"surf");wait(2);shot("r47-falls")
    Travel.set(game,nil)
  end
  if part("cave") then
    go(CAVE,6,4,"up");shot("cave-man")
    go(CAVE,27,11,"up");shot("cave-rocks")
    go(CAVE,7,26,"down");shot("cave-lower")
  end
  if part("route48") then
    weekday=6
    go(R48,101,344,"up");shot("r48-cameron")
    weekday=3
    go(R48,102,349,"up");shot("r48-south")
    go(R48,93,338,"left");shot("r48-bridge")
    go(R48,83,335,"left");shot("r48-grass")
    go(R48,85,322,"up");shot("r48-end")
  end
  local start=game.startBattle
  if part("kyogre") then
    game.startBattle=function(_,_,_,after) after("caught") end
    go(KYOGRE,16,28,"up");shot("kyogre-room")
    go(KYOGRE,16,15,"up");shot("kyogre-near")
    for i=1,6 do wait(10);shot("kyogre-glow"..i) end
    go(KYOGRE,16,12,"up");game:talk();line();shot("kyogre-cry")
    play(function() local o=game.world:object(KYOGRE,1);return not o.hidden and o.z<19 end);shot("kyogre-hiker-comes")
    line();shot("kyogre-hiker")
    play();shot("kyogre-after")
  end
  if part("rayquaza") then
    game.startBattle=function(_,_,_,after) after("won") end
    p.vars[tostring(TOWER)]=5
    p.map,p.x,p.z,p.dir,p.y=R47,87,390,"up",nil
    game:place();play()
    game:walk("up")
    play(function() return p.map==RAYQUAZA and game.events.thread and not game.fade end);wait(30);shot("rayquaza-walk")
    local ray=game.world:object(RAYQUAZA,0)
    local x=ray.x
    play(function() return ray.x~=x end)
    for i=1,4 do shot("rayquaza-shakes"..i);wait(1) end
    line();shot("rayquaza-cry")
    play();shot("rayquaza-waits")
    game:walk("up");play();game:talk();line();game:action("z")
    line();shot("rayquaza-gone")
    play();shot("rayquaza-after")
  end
  -- Last, because nobody plays it to its end.
  if part("battle") then
    game.startBattle=start
    p.vars[tostring(TOWER)],p.flags[tostring(0x18B)]=3,nil
    go(KYOGRE,16,12,"up");game:talk();line();game:action("z")
    for i=1,8 do wait(10);shot("battle-intro"..i) end
    for _=1,60 do
      local b=game.battle
      if b and b.phase=="choose" then break end
      if b then b:keypressed("z") end
      wait(15)
    end
    wait(10);shot("battle")
  end
  print("HeartGold cliffs: "..n.." pictures")
end
