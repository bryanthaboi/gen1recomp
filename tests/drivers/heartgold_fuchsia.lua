-- Pictures of Fuchsia City and what is around it: the maps, the unseen walls
-- of the Gym while they flash, a pupil of Janine's out of disguise, Suicune on
-- Route 14 and Pal Park's entrance, from the real scripts. Battles are won at
-- once. Needs the region open. Use a fresh, imported test identity.
--   HG_OUT=/out/fuchsia hg-driver tests/drivers/heartgold_fuchsia.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  assert(require("src.core.game4.Maps")[480],"Fuchsia isn't open yet")
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Gym=require("src.core.game4.FuchsiaGym")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=482,8,13,"up"
  p.starter,p.spawn=155,20
  p.party={{species=157,level=66,moves={33},pp={["33"]=35}}}
  require("src.core.game4.Profile").prepare(p)
  -- What a new game hides (script bank 149), as far as these maps go.
  for _,id in ipairs({614,615,616,617,638,666,672,677,684,795}) do p.flags[tostring(id)]=true end
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  game.world:setPlayer(p)
  game:place()
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) after("won") end
  local n=0
  local function picture(canvas,name)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    picture(game.canvas,name)
    if game.dualScreen and game.bottom then picture(game.bottom,name.."-lower") end
  end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    error("The scene did not end")
  end
  local function printed() return game.dialog and not game:isPrinting() end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
    game.areaTimer=0
  end
  local function see(name,map,x,z,dir) go(map,x,z,dir or "down");shot(name) end
  see("route11",19,1390,303);see("snorlax",19,1356,305,"left")
  see("route12",20,1424,300);see("bridge",20,1410,303);see("route13",21,1390,372)
  see("route14",22,1357,400);see("route15",23,1290,430)
  see("city",56,1209,441);see("city-gym",56,1195,441,"up");see("city-park",56,1214,406,"up")
  see("route19",91,1204,456);see("mart",478,4,6,"left");see("center",482,8,13,"up")
  see("warden",483,5,7,"up");see("rod",533,5,6,"up")
  -- Nothing gives the walls away until somebody walks into one.
  see("gym",480,7,24,"up")
  local function bump(name,x,z,dir,frames)
    go(480,x,z,dir)
    shot(name.."-before")
    game:walk(dir)
    assert(not game.motion and game.world.walls,"No wall at "..x..","..z)
    for update=1,16 do
      if not frames or frames[update] then shot(("%s-%02d"):format(name,update)) end
      game:update(1/30)
    end
  end
  bump("wall",3,21,"up")
  bump("side",12,18,"left",{[3]=true,[7]=true,[11]=true})
  -- Three at once.
  go(480,3,21,"up")
  for _,id in ipairs({"1,20","5,20","9,20"}) do
    local walls=Gym.walls(game.cart)
    p.x,p.z=walls[walls[id]].x,21
    assert(Gym.bump(game,"up"),id)
    for _=1,2 do game:update(1/30) end
  end
  p.x=5
  shot("three")
  -- Linda, from the first spin to her own words.
  go(480,3,19,"up")
  shot("linda-before")
  game:action("z")
  local seen=0
  local linda=game.world:object(480,1)
  play(function()
    seen=seen+1
    if seen%3==1 and seen<36 then shot(("linda-%02d"):format(seen)) end
    return printed()
  end)
  assert(not p.flags["614"] and linda,"Linda")
  shot("linda");play();shot("linda-after")
  -- Janine herself, seen from the front.
  go(480,7,17,"up");shot("janine")
  game:action("z");play(printed);shot("janine-talks");play();shot("janine-after")
  -- Suicune.
  p.vars[tostring(0x4086)]=1
  p.flags["672"]=false
  go(22,1358,408,"down");shot("suicune")
  game:walk("down")
  local cat=game.world:object(22,11)
  local frame=0
  play(function()
    frame=frame+1
    if frame%10==1 then shot(("suicune-%03d"):format(frame)) end
    return printed()
  end)
  assert(cat,"Suicune")
  shot("eusine");play();shot("eusine-after")
  see("palpark",479,7,17,"up");see("palpark-desk",479,7,13,"up")
  print("HeartGold Fuchsia: "..n.." pictures")
end
