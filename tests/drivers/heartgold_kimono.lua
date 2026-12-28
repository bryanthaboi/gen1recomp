-- Pictures of the way from the Rising Badge to the Bell Tower's roof, from the
-- real scripts: the lab, the rival, the Kimono Girls, the Bellchime Trail and
-- every floor of the tower. The maps are opened for this even while their
-- region file is shut. Battles are won at once. Use a fresh, imported test
-- identity.
--   HG_OUT=/out/kimono hg-driver tests/drivers/heartgold_kimono.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="belltower" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local LAB,TOWN,CITY,THEATER,STATION,HALL,TRAIL,ROOF=61,60,78,86,83,216,6,340
  local p
  local date,hour=os.date,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=hour end
    return now
  end
  local function person(sprite,vars,flags)
    p=Profile.new(sprite,sprite==Actors.female and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=TOWN,684,396,"up"
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,1,20000,"Silver",true,true
    p.party={{species=155,level=50,moves={33},pp={["33"]=35}}}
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
    -- The first visit starts the story from the beginning.
    for id,value in pairs(vars) do p.vars[tostring(id)]=value end
    for id,value in pairs(flags) do p.flags[tostring(id)]=value end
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
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s message %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),tostring(game.dialog)))
  end
  local function wait(ticks) for _=1,ticks do game:update(1/30) end end
  -- The next message, all of it on the screen.
  local function line() play(speak) end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
  end
  local ELM,EAST,RIVAL,GIRLS,TOWER,MONK=0x4108,0x4081,0x4079,0x410C,0x40FA,0x40F3
  local function var(id) return p.vars[tostring(id)] or 0 end

  local story=os.getenv("HG_KIMONO") or "lab rival girls trail tower"
  local function part(name) return story:find(name,1,true) end
  if part("lab") then
    for _,sprite in ipairs({Actors.male,Actors.female}) do
      local who=sprite==Actors.female and "lyra-" or "ethan-"
      person(sprite,{[ELM]=8,[EAST]=1,[RIVAL]=2,[GIRLS]=3},{["422"]=false,["571"]=true})
      p.map,p.x,p.z=LAB,4,13
      game:place()
      play(function() local o=game.world:object(LAB,3);return o.emote end);wait(5);shot(who.."lab-notices")
      line();shot(who.."lab-friend")
      game:action("z");play(function() return not game.dialog end);wait(40);shot(who.."lab-walks")
      line();shot(who.."lab-elm")
      play();shot(who.."lab-after")
    end
  end
  if part("rival") then
    person(Actors.male,{[ELM]=9,[EAST]=2,[RIVAL]=3,[GIRLS]=3},{["575"]=true,["572"]=true,["744"]=false})
    go(TOWN,699,400,"right");shot("east-friend")
    game:walk("right");line();shot("east-stop");play()
    go(CITY,397,175,"up")
    game:walk("up")
    play(function() return game.events.thread end)
    for i=1,4 do wait(4);shot("rival-push"..i) end
    line();shot("rival-thud")
    game:action("z");line();shot("rival-says");play(function() return game.world:object(CITY,6).emote end);wait(6);shot("rival-notices")
    play();assert(var(GIRLS)==4,"The girls wait")
    shot("rival-gone")
  end
  if part("girls") then
    person(Actors.male,{[ELM]=9,[EAST]=2,[RIVAL]=4,[GIRLS]=4},
      {["570"]=true,["571"]=true,["572"]=false,["576"]=true,["577"]=true,["580"]=true})
    go(CITY,397,175,"up")
    game:walk("up");play()
    game:walk("up")
    play(function() return p.map==THEATER and game.events.thread and not game.fade and not game.motion end);wait(20);shot("theater-walk")
    line();shot("theater-zuki")
    -- Every sister walks to the middle and dances first.
    for i=1,5 do
      local said=i
      play(function() return game.events.tracks end);wait(14);shot("sister"..said.."-turns")
      line();shot("sister"..said.."-speaks")
      game:action("z")
      if i<5 then play(function() return not game.dialog end) end
    end
    play(function() return game.world.quake end);wait(1);shot("quake1");wait(3);shot("quake2")
    play(function() local o=game.world:object(THEATER,11);return not o.hidden and o.z<9 end);shot("little-sister")
    line();shot("little-sister-speaks")
    play(function() return var(GIRLS)==6 end);play();shot("theater-empty")
  end
  local up={[ELM]=9,[EAST]=2,[RIVAL]=4,[GIRLS]=6,[TOWER]=1,[MONK]=1}
  local stage={["147"]=true,["259"]=true,["572"]=true,["576"]=true,["578"]=true,["580"]=false,["714"]=true}
  if part("trail") then
    person(Actors.male,up,stage)
    go(STATION,15,8,"up");shot("station")
    game:talk();line();shot("station-monk");play();shot("station-aside")
    go(HALL,3,18,"up");shot("corridor")
    go(HALL,6,5,"up");shot("corridor-end")
    for _,at in ipairs({{12,"noon"},{18,"evening"},{22,"night"}}) do
      hour=at[1]
      go(TRAIL,11,9,"right");shot("trail-"..at[2])
      go(TRAIL,24,12,"right");shot("trail-middle-"..at[2])
      go(TRAIL,37,18,"up");shot("trail-door-"..at[2])
    end
    hour=12
    go(TRAIL,29,11,"right")
    game.world:object(TRAIL,0).hidden=false;shot("trail-morty")
  end
  if part("tower") then
    person(Actors.male,up,stage)
    go(TRAIL,37,17,"up")
    game:walk("up")
    play(function() return game.motion and game.motion.card and game.motion.tick>20 end);shot("tower-card")
    play();shot("tower-1f-entrance")
    p.vars[tostring(MONK)],p.flags["147"]=0,nil
    go(111,8,13,"up");shot("tower-1f")
    game:walk("up");line();shot("tower-monk");play();shot("tower-turned-away")
    p.vars[tostring(MONK)]=1
    for _,at in ipairs({{332,11,8},{332,14,16},{333,14,24},{334,23,8},{334,14,16},{335,7,8},{335,14,20},{336,14,24},{336,14,14},
        {337,8,19},{337,14,16},{338,14,22},{338,17,15},{339,12,22},{339,15,10},{341,12,17},{341,14,24}}) do
      go(at[1],at[2],at[3],"down");shot(("tower-%d-%d-%d"):format(at[1],at[2],at[3]))
    end
    go(337,15,25,"down")
    game:walk("down")
    play(function() return game.motion and (game.motion.tick or 0)>14 end);shot("panel-up")
    play(function() return p.map==338 end);wait(12);shot("panel-down")
    play();shot("panel-done")
    for _,at in ipairs({{12,"noon"},{18,"evening"},{22,"night"}}) do
      hour=at[1]
      go(ROOF,15,23,"up");shot("roof-"..at[2])
      go(ROOF,12,21,"up");shot("roof-side-"..at[2])
    end
  end
  print("HeartGold Kimono Girls: "..n.." pictures")
end
