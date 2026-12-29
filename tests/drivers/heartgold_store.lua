-- Pictures of the Goldenrod Department Store: every floor, the shop's pages
-- with one screen and with two, a machine, the drawing and the lift. Use a
-- fresh, imported test identity.
--   HG_OUT=/out/store hg-driver tests/drivers/heartgold_store.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  assert(require("src.core.game4.Maps")[191],"The Department Store isn't open yet")
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.map,p.x,p.z,p.dir=191,12,9,"up"
  p.starter,p.spawn,p.money=155,7,60000
  p.party={{species=155,level=30,moves={33},pp={["33"]=35}}}
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world=World.new(game.cart)
  game.scene=Scene.new(game.cart,game.world)
  game.world.random=function() return 100 end
  game.world:setPlayer(p)
  game:place()
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  local n=0
  local function save(canvas,name)
    local f=assert(io.open(("%s/%02d-%s.png"):format(out,n,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    save(game.canvas,name)
    if game.dualScreen then save(game.bottom,name.."-lower") end
  end
  local function play(found,seconds)
    for _=1,(seconds or 60)*30 do
      if found and found() then return true end
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.fade and not game.shade then return true end
    end
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s, %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),
      tostring(game.dialog or game.motion and "walking" or game.fade and "fading" or game.shade and "shaded")))
  end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    play()
  end
  local function tap(...) for _,key in ipairs({...}) do game.menu:keypressed(key) end end
  local function speak() return game.dialog and not game:isPrinting() end
  for floor=1,6 do go(190+floor,18,9,"up");game.areaTimer=0;shot("floor"..floor) end
  go(196,12,4,"up");shot("machines")
  game:talk()
  play(function() return game.list end);shot("drinks")
  game:action("z");play(speak);shot("clang")
  play(function() return game.list end);game:action("x");play()
  go(196,21,7,"right");game:talk()
  play(function() return game.prompt and speak() end);shot("drawing")
  play()
  for _,two in ipairs({false,true}) do
    if two then game.options.dualScreen=true;game:applyOptions() end
    local tag=two and "two-" or ""
    go(195,21,7,"right");game:talk()
    play(function() return game.menu end)
    game.menu.game=game -- what Events is asked to set
    shot(tag.."welcome");tap("z");shot(tag.."machines-list")
    tap("right","down");shot(tag.."chosen")
    tap("z","up");shot(tag.."number");tap("z");shot(tag.."sure");tap("z");shot(tag.."thanks")
    tap("z","x");shot(tag.."more");tap("x")
    play()
  end
  game.options.dualScreen=false;game:applyOptions()
  go(191,19,3,"up")
  game:walk("up");play()
  game:walk("left");play();game:talk()
  play(function() return game.list end);shot("lift-floors")
  game:action("z")
  play(function() return game.world.playing and game.world.playing.tick>=10 end);shot("lift-up")
  play()
  go(200,18,7,"down");shot("basement")
  print("HeartGold Department Store: "..n.." pictures")
end
