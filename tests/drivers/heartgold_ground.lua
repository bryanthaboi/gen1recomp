-- Pictures of what steps stir up, of mirrors in water, ice and floors, of the
-- partner's Ball, a new Apricorn, the words after a blackout and the map on a
-- wall. Use a fresh, imported test identity. HG_ONLY picks parts by name,
-- HG_DUAL=1 adds the lower screen.
--   HG_OUT=/out/ground hg-driver tests/drivers/heartgold_ground.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out,only=assert(os.getenv("HG_OUT"),"set HG_OUT"),os.getenv("HG_ONLY")
  local PartnerBall=require("src.core.game4.field.PartnerBall")
  local Profile=require("src.core.game4.Profile")
  local Scene=require("src.core.game4.Scene")
  local Travel=require("src.core.game4.field.Travel")
  local Trees=require("src.core.game4.field.Trees")
  local World=require("src.core.game4.World")
  local date=os.date
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour,now.min=12,0 end
    return now
  end
  game.dualScreen=os.getenv("HG_DUAL")=="1"
  local p
  local function begin(species)
    p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=59,1290,210,"down"
    p.starter,p.rivalName=157,"Silver"
    p.party={{species=species or 157,level=60,moves={57,53},pp={["57"]=15,["53"]=15}}}
    p.badges=0
    for i=0,7 do Profile.giveBadge(p,i) end
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world:setPlayer(p)
    game:place()
  end
  game.startBattle=function() end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
  end
  local function ticks(count) for _=1,count do game:update(1/30) end end
  local function rest()
    for _=1,600 do
      if game.dialog and not game:isPrinting() then game:action("z") end
      game:update(1/30)
      if not game.events.thread and not game.motion and not game.dialog and not game.fade and not game.shade then break end
    end
    game.areaTimer,game.toastTimer=0,0
  end
  local function go(map,x,z,dir)
    p.map,p.x,p.z,p.dir,p.y,p.travel=map,x,z,dir,nil,nil
    game:place()
    rest()
  end
  -- A step, with pictures of its updates.
  local function step(dir,name,...)
    game:walk(dir)
    local at=0
    for _,tick in ipairs({...}) do
      ticks(tick-at)
      at=tick
      shot(name..tick)
    end
    rest()
  end
  local function shore(map,kind,x1,x2,z1,z2)
    local w=game.world
    for z=z1,z2 do for x=x1,x2 do
      if (w:tile(map,x,z+1) or 0)%256==kind and w:canStand(map,x,z) and w:canStand(map,x+1,z)
          and (w:tile(map,x+1,z+1) or 0)%256==kind then return x,z end
    end end
    error("No shore")
  end
  local parts={}
  function parts.puddle()
    go(29,1334,53,"down")
    step("down","puddle",1,2,4,8,11,14)
    step("down","puddle-on",2,6,10)
    step("up","puddle-out",3)
  end
  function parts.shallow()
    go(75,177,339,"down")
    step("down","shallow",4,8)
  end
  function parts.dust()
    go(60,695,398,"down")
    game.scene.ground:land(60,p.x,p.z,p.y,game.time)
    for i=1,3 do ticks(i==1 and 1 or 3);shot("dust") end
  end
  function parts.river()
    begin()
    p.map=34
    local x,z=shore(34,16,540,590,330,370)
    go(34,x,z,"down")
    step("right","river",3)
    shot("river")
    p.x,p.z=x,z+2
    Travel.set(game,"surf")
    rest()
    for i=1,3 do ticks(4);shot("surf"..i) end
  end
  function parts.ice() go(454,5,8,"down");step("down","ice",4) end
  -- The polished floor of the Gym in Viridian City. The Hall of Fame has one
  -- too, but its scene would begin.
  function parts.floor()
    local map,w=require("src.core.game4.ViridianGym").map,game.world
    for z=1,30 do for x=1,30 do
      if (w:tile(map,x,z) or 0)%256==45 and (w:tile(map,x,z+1) or 0)%256==45
          and w:canStand(map,x,z) and w:canStand(map,x,z+1) then
        go(map,x,z,"down")
        shot("floor")
        step("down","floor",4)
        return
      end
    end end
    error("No polished floor")
  end
  function parts.ball()
    begin()
    go(60,695,398,"down")
    for _=1,3 do game:walk("left");rest() end
    assert(game.follower,"no partner")
    for _,kind in ipairs({"recall","release","burst"}) do
      if game.follower then game.follower.hidden=nil end
      PartnerBall.play(game,kind)
      for i=1,6 do ticks(3);shot(kind..i*3) end
      ticks(40)
    end
  end
  function parts.tree()
    local map,tree
    for id in pairs(require("src.core.game4.Maps")) do
      if type(id)=="number" and not map then
        for _,o in ipairs(game.world:allObjects(id)) do if o.sprite==Trees.bare then map,tree=id,o end end
      end
    end
    p.map=map
    for _,at in ipairs({{0,1,"up"},{1,0,"left"},{-1,0,"right"},{0,-1,"down"}}) do
      if game.world:canStand(map,tree.x+at[1],tree.z+at[2]) then go(map,tree.x+at[1],tree.z+at[2],at[3]);break end
    end
    Trees.pick(p,map,tree)
    shot("tree-bare")
    p.trees=nil
    for i=1,4 do shot("tree"..i);ticks(5) end
  end
  function parts.wall()
    go(185,8,14,"down")
    game.menu=require("src.core.game4.FlyMap").new(game,function() game.menu=nil end,true)
    game.fieldPanel=true
    ticks(10);shot("wall")
    for _=1,3 do game.menu:keypressed("up");ticks(3) end
    shot("wall-moved")
    game.menu=nil
  end
  function parts.blackout()
    go(185,8,14,"down")
    game:whiteOut()
    ticks(23);shot("blackout-in")
    ticks(20);shot("blackout")
    game:action("z")
    ticks(4);shot("blackout-out")
    ticks(20);shot("blackout-after")
  end
  begin()
  for _,name in ipairs({"puddle","shallow","dust","ice","floor","river","ball","tree","wall","blackout"}) do
    if not only or (" "..only.." "):find(" "..name.." ",1,true) then
      local ok,why=xpcall(parts[name],debug.traceback)
      print(name,ok and "done" or why)
    end
  end
  love.event.quit()
end
