-- Real GPU checks for terrain animation and paired door warps. Use a fresh
-- test identity so that the field camera starts at its default zoom.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Profile=require("src.core.game4.Profile")
  game.strict=true
  game.title=nil
  game.world.random=function() return 100 end -- keep Sprout Tower free of wild battles
  game.options.heartgoldZoom,game.options.highResModels,game.options.highResPicked=0,false,true
  game:applyOptions(game.options)
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.delivered,p.eggReturned=155,10,true,true
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    game:update(1/60)
    assert(not game.dialog and not game.events.thread,"unexpected entry script")
    return p
  end
  local function snapshot()
    game:draw()
    return game.canvas:newImageData()
  end
  local function crop(image,x,y,w,h)
    local pixels,rows=image:getString(),{}
    for row=y,y+h-1 do
      local first=(row*512+x)*4
      rows[#rows+1]=pixels:sub(first+1,first+w*4)
    end
    return table.concat(rows)
  end
  -- Sample just the water, without actors, wind effects or turbines. The
  -- same frame must be reproducible even after sampling a later time.
  local function water(map,x,z,u,v)
    place(map,x,z,"right")
    local function read(frame)
      game.time=frame/30
      local image=snapshot()
      local pixels=crop(image,u,v,80,54)
      image:release()
      return pixels
    end
    local start=read(64)
    assert(start~=read(71),"water stayed still on map "..map)
    assert(start==read(64),"stale water material on map "..map)
  end
  water(60,700,399,330,200)
  water(67,526,392,330,230)
  water(35,537,268,320,78)
  water(73,471,232,330,234)
  print("HeartGold field: both coasts and both ponds animated")

  local function cross(p,direction,destination,hold)
    if p.dir~=direction then
      game:keypressed(direction)
      game:keyreleased(direction)
      repeat game:update(1/60) until not game.motion
    end
    local start=p.map
    local original=snapshot()
    local closed=crop(original,231,124,50,28)
    original:release()
    game:keypressed(direction)
    if not hold then game:keyreleased(direction) end
    local faded,opened=false,false
    for tick=1,240 do
      game:update(1/60)
      if tick==1 then assert(p.map==start,"instantaneous warp") end
      if tick%2==0 or (game.motion and game.motion.opacity==1) then
        local image=snapshot()
        local r,g,b=image:getPixel(256,192)
        if r+g+b==0 then
          if not faded and image:getString()==string.rep("\0\0\0\255",512*384) then
            faded=true
            if game.dualScreen then
              local lower=game.bottom:newImageData()
              assert(lower:getString()==image:getString(),"menu visible during map change")
              lower:release()
            end
          end
        end
        if p.map==start and direction=="up" and not faded then
          local hero=game:cast()[1]
          if hero.x==p.x and hero.z==p.z and not hero.hidden then
            opened=opened or crop(image,231,124,50,28)~=closed
          end
        end
        image:release()
      end
      local resumed=game.motion and not game.motion.update
      if p.map==destination and not game.fade and (hold and resumed or not hold and not game.motion) then
        if hold then game:keyreleased(direction) end
        assert(faded,"missing blackout between maps "..start.." and "..destination)
        if direction=="up" then assert(opened,"door did not animate on map "..start) end
        return
      end
    end
    error("warp timed out from map "..start.." to "..destination)
  end
  local function door(map,x,z,interior)
    local p=place(map,x,z,"up")
    cross(p,"up",interior)
    assert(game.world:exitDirection(interior,p.x,p.z)=="down","must arrive on interior mat")
    if interior==63 then
      -- At the first exit the player has no partner. With a partner
      -- the reverse tap turns to face it before walking.
      p.starter=nil
      local function tap(dir)
        game:keypressed(dir)
        game:keyreleased(dir)
        for _=1,20 do game:update(1/60) end
        assert(not game.motion and p.map==interior,"single tap must stay indoors")
      end
      tap("up")
      tap("down")
      assert(p.z==9 and p.dir=="down","the first tap turns")
      tap("down")
      assert(p.z==10 and p.dir=="down")
      local first=snapshot()
      assert(game.hud.warpArrow,"missing warp arrow")
      for _=1,32 do game:update(1/60) end
      local second=snapshot()
      assert(crop(first,240,206,32,28)~=crop(second,240,206,32,28),"warp arrow did not animate")
      first:release()
      second:release()
      if game:logicSpeed()>1 then tap("up") end
    end
    local hold=interior==63 and game:logicSpeed()>1
    cross(p,"down",map,hold)
    assert(p.x==x and p.z==z and p.dir=="down","door exit was not aligned with the entrance")
    for _=1,30 do game:update(1/60) end
    assert(p.map==map and p.z==z+(hold and 1 or 0) and not game.motion and not game.fade,
      "door exit did not respect held direction and release")
    print("HeartGold field: door round trip passed",map,interior)
  end
  local function carry(map,x,z,dir,to,tx,tz)
    local p=place(map,x,z,dir)
    game:keypressed(dir)
    for _=1,240 do
      game:update(1/60)
      if p.map==to and game.motion and not game.motion.update then
        game:keyreleased(dir)
        assert(game.motion.dest.x==tx and game.motion.dest.z==tz,"wrong step after map change")
        for _=1,20 do game:update(1/60) end
        game:draw()
        assert(p.map==to and p.x==tx and p.z==tz and not game.motion,"release after crossing")
        return
      end
    end
    error("held direction stopped between maps "..map.." and "..to)
  end
  -- Fast-forward inside the actual clock, not the driver's outer loop.
  -- A short door transition must still present a full black frame.
  game.speedOverride=nil
  for _,speed in ipairs({1,3}) do
    game.options.dualScreen=speed==3
    game:applyOptions()
    game.options.speedOverworld=speed
    assert(game:logicSpeed()==speed)
    door(60,695,397,63)
    door(67,564,392,69)
    door(73,479,258,135)
    carry(60,695,397,"up",63,3,9)
    carry(60,672,397,"left",33,670,397)
    carry(35,518,269,"left",97,9,7)
    carry(97,1,7,"left",73,510,269)
    carry(110,10,15,"up",155,11,12)
    print("HeartGold field: held movement through house, route, gates and ladder passed",speed)
  end
end
