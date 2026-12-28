-- Pictures of Viridian Gym: the way in with the man at the door, a slide with
-- its lights update by update, the floor that mirrors people, and Blue. The
-- maps are opened for this even while their region file is shut. Battles are
-- won at once. Use a fresh, imported test identity. HG_GIRL=1 is the girl.
--   HG_OUT=/out/spin hg-driver tests/drivers/heartgold_spin.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local girl=os.getenv("HG_GIRL")=="1"
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="viridian" then Maps[id]=row end end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.ViridianGym")
  local p
  local function begin(x,z,dir,change)
    p=Profile.new(girl and 97 or 0,girl and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=Gym.map,x,z,dir
    p.starter,p.money,p.rivalName=157,20000,"Silver"
    p.party={{species=157,level=60,moves={53},pp={["53"]=15}}}
    Profile.prepare(p)
    p.badges=0
    for i=0,14 do Profile.giveBadge(p,i) end
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    for _,id in ipairs({681,682,683,684}) do p.trainers[tostring(id)]=true end
    if change then change() end
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    game.areaTimer,game.fade=0,nil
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
  local function play(found,updates)
    for _=1,updates or 900 do
      if found and found() then return true end
      game:step(1/30)
    end
    return not found
  end
  local function still() return not game.motion and not game.events.thread and not game.events.checkFrame and not game.fade end

  begin(4,47,"up")
  play(still)
  shot("entrance")
  game:walk("up")
  assert(play(speak),"The man says something")
  shot("guide")
  while not still() do if speak() then game:action("z") end; game:step(1/30); end
  shot("alone")

  -- (3,43) leads right to the stop in the middle.
  begin(2,42,"down",function() p.flags[tostring(0x13A)],p.recalled=true,true;p.vars={[tostring(0x4127)]=1} end)
  play(still)
  shot("floor")
  game:walk("down")
  play(function() return game.events.thread end)
  for i=0,40 do
    if i%2==0 then shot(("slide-%02d"):format(i)) end
    game:step(1/30)

  end
  play(still)
  shot("stopped")
  for _,v in ipairs({{5,40,"up","below-arabella"},{8,13,"left","top-floor"},{5,5,"up","blue"}}) do
    begin(v[1],v[2],v[3],function() p.recalled=true end)
    p.recalled=true
    play(still)
    shot(v[4])
  end
  game:talk()
  assert(play(speak),"Blue says something")
  shot("blue-speaks")
  print("HeartGold Viridian Gym: "..n.." pictures")
end
