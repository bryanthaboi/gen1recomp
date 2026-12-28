-- Pictures of the Rocket hideout: the alarm of a statue, one floor trap of each
-- kind, the generators with and without their Electrode, and every message of
-- the story down there, from the real scripts. Battles are won at once, so the
-- one beside Lance only needs its command (562), as the end needs 530. Use a
-- fresh, imported test identity.
--   HG_OUT=/out/hideout hg-driver tests/drivers/heartgold_hideout.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  assert(require("src.core.game4.Maps")[247],"The hideout isn't open yet")
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=247,48,6,"left"
  p.starter,p.spawn=155,7
  p.party={{species=155,level=30,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  for _,id in ipairs({485,488,499}) do p.flags[tostring(id)]=true end
  p.vars[tostring(0x40A8)],p.vars[tostring(0x40A9)]=2,1
  game.challenge=function(_,_,_,after) after("won") end
  game.startBattle=function(_,_,_,after) after("won") end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(game.canvas:newImageData():encode("png"):getString())
    f:close()
  end
  -- Plays until found() or the end of the scene, with A for the messages.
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
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
  end
  go(247,46,4,"left");shot("statue")
  game:walk("left");play();game:walk("left")
  for _,part in ipairs({3,8,12}) do
    play(function() return (game.alarm or 0)>=part/16 end);shot("alarm"..part)
  end
  play(function() return game.dialog and not game:isPrinting() end);shot("grunt")
  play();shot("statue-off")
  for _,trap in ipairs({{"koffing",12,18,"up",ticks={2,10,20,35,50}},{"voltorb",13,18,"right",ticks={2,8,15,22,28}},
      {"geodude",14,16,"right",ticks={2,8,16,26,36}}}) do
    go(247,trap[2],trap[3],trap[4])
    game:walk(trap[4])
    for _,tick in ipairs(trap.ticks) do
      play(function() return game.world.effect and game.world.effect.tick>=tick end)
      shot(trap[1]..tick)
    end
    play();assert(not game.world.effect)
  end
  go(248,30,20,"up");shot("generators")
  for _=1,12 do game:update(1/30) end
  shot("generators-later")
  go(248,23,14,"left");shot("electrodes")
  p.flags[tostring(0x96C)],p.flags[tostring(0x1F6)]=true,true
  go(248,30,20,"up");shot("second-off")
  for _=1,12 do game:update(1/30) end
  shot("second-off-later")
  p.flags[tostring(0x96C)],p.flags[tostring(0x1F6)]=nil,nil
  -- The story: every message of a scene, once it is printed.
  local function scene(name,map,x,z,dir,progress,lance,shown,talk)
    p.vars[tostring(0x40AC)],p.vars[tostring(0x40A9)]=progress,lance
    for _,id in ipairs({485,486,500,509,587,588,589,594}) do p.flags[tostring(id)]=true end
    for _,id in ipairs(shown) do p.flags[tostring(id)]=false end
    go(map,x,z,dir)
    local count,last,press=0,nil,game.action
    function game.action(...)
      if game.dialog and game.dialog~=last and not game:isPrinting() then
        last,count=game.dialog,count+1
        shot(name..count)
      end
      return press(...)
    end
    if talk then game:talk() else game:walk(dir) end
    play()
    game.action=nil
    shot(name.."-end")
  end
  scene("rival",249,21,18,"left",2,1,{})
  p.flags["586"],p.flags["640"]=false,false
  scene("petrel",249,23,13,"up",3,1,{})
  scene("murkrow",248,12,4,"left",4,1,{587})
  scene("murkrow-b3f",249,49,5,"right",5,1,{588})
  scene("murkrow-end",248,49,29,"right",6,1,{589})
  scene("door",248,30,26,"down",7,2,{594})
  scene("ariana",248,30,20,"up",8,3,{})
  for _,id in ipairs({0xCB,0xCC,0x96B,0x96C,0x1F5,0x1F6}) do p.flags[tostring(id)]=true end
  scene("electrode",248,20,16,"right",9,4,{485},true)
  go(248,30,20,"up");shot("cleared")
  print("HeartGold hideout: "..n.." pictures")
end
