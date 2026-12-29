-- Pictures of the fall from the Lighthouse, its lift and its light, from the
-- real scripts. Use a fresh, imported test identity.
--   HG_OUT=/out/olivine hg-driver tests/drivers/heartgold_olivine.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local hour,date=tonumber(os.getenv("HG_HOUR") or 12),os.date
  os.date=function(format,...)
    local d=date(format,...)
    if format=="*t" then d.hour=hour end
    return d
  end
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=223,14,9,"right"
  p.starter,p.spawn=155,7
  p.party={{species=155,level=30,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  for id,on in pairs({[473]=true,[476]=true,[477]=true,[638]=true}) do p.flags[tostring(id)]=on end
  game:place()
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
  game:walk("right");play()
  game:walk("right")
  play(function() return p.map==221 and not game.shade and (p.jump or 0)>0 and p.jump<90 end)
  shot("fall")
  play(function() return game.world.quake end);shot("landing")
  play();shot("outside")
  go(225,8,14,"up");shot("door")
  go(225,7,9,"up");shot("ill")
  p.vars[tostring(0x40A5)],p.flags["472"],p.flags["185"]=1,true,true
  p.inventory["464"]=1
  go(225,7,9,"up")
  game:talk()
  for _,tick in ipairs({10,40,70,95,115,130}) do
    play(function() return (game.world.beam or 0)>=tick end)
    shot("light"..tick)
  end
  play(function() return game.scene.lighting.lit and not game.shade end);shot("lit")
  play();shot("after")
  go(225,8,5,"up");shot("lift-door")
  game:walk("up")
  for i,tick in ipairs({0,10,20}) do
    play(function() return game.world.playing and game.world.playing.tick>=tick end)
    shot("lift"..i)
  end
  play(function() return game.dialog and not game.world.playing end);shot("arrived")
  play()
  for _=1,4 do if p.map==446 then game:walk("down");play() end end
  assert(p.map==115,"the lift")
  shot("ground")
  p.vars[tostring(0x40A5)]=3
  go(77,273,241,"left")
  shot("city")
  game:walk("left")
  play(function() return game.dialog end);shot("rival")
  play()
  p.vars[tostring(0x410E)],p.flags["473"],p.flags["476"],p.flags["477"]=1,false,false,false
  go(138,6,10,"up");shot("gym")
  os.date=date
  print("HeartGold Olivine: "..n.." pictures")
end
