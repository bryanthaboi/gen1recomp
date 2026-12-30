-- Real input across every map link from Violet City to Route 33. Use a
-- fresh, imported test identity. The story route is tested separately.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Profile=require("src.core.game4.Profile")
  local Regions=require("tests.gen4.support.regions")
  game.strict=true
  game.title=nil
  game.world.random=function() return 100 end -- no wild battles
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    game.fade,game.areaTimer=nil,0
    game:update(1/60)
    -- A Center's lower floor greets first-time visitors. Skip the tour.
    if game.events.thread then
      for _,v in ipairs(game.events.data.conditions) do p.vars[tostring(v[1])]=99 end
      game.events.thread,game.dialog,game.pages=nil,nil,{}
      p.map,p.x,p.z,p.dir=map,x,z,dir
      game:place()
      game:update(1/60)
    end
    assert(not game.dialog and not game.events.thread,"unexpected entry script on map "..map)
    return p
  end
  local function press(p,dir,map,x,z)
    game:keypressed(dir)
    game:keyreleased(dir)
    for _=1,360 do
      game:update(1/60)
      game:draw()
      if p.map==map and p.x==x and p.z==z and not game.motion and not game.fade then return true end
    end
    return false
  end
  local function crossing(name,a,dir,b,back)
    local p=place(a[1],a[2],a[3],dir)
    assert(press(p,dir,b[1],b[2],b[3]),("%s: stopped at %d/%d/%d"):format(name,p.map,p.x,p.z))
    assert(Profile.valid(game.world,p),"cannot save after "..name)
    p=place(b[1],b[2],b[3],back)
    assert(press(p,back,a[1],a[2],a[3]),("%s back: stopped at %d/%d/%d"):format(name,p.map,p.x,p.z))
    assert(Profile.valid(game.world,p),"cannot save after leaving "..name)
  end
  crossing("Violet to Route 32",{73,471,287},"down",{36,471,288},"up")
  crossing("Route 32 gate",{36,454,293},"left",{98,10,7},"right")
  crossing("Route 32 Center",{36,468,419},"up",{169,8,19},"down")
  crossing("Center escalator",{169,13,17},"right",{170,13,10},"right")
  crossing("north cave mouth",{36,462,431},"up",{99,27,43},"down")
  crossing("south cave mouth",{37,467,462},"up",{99,27,93},"down")
  for _,edge in ipairs({{37,448,470},{98,1,7},{99,4,25}}) do
    local beyond=Regions.beyond(game.world,edge[1],edge[2],edge[3],"left")
    if not game.world.names[beyond] then
      local p=place(edge[1],edge[2],edge[3],"left")
      press(p,"left",0,0,0)
      assert(p.map==edge[1] and p.x==edge[2] and p.z==edge[3],"left the supported area")
    end
  end
  -- Banners and rain, compared pixel by pixel at noon.
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function shot(time,timer)
    game.time,game.areaTimer,game.toastTimer=time,timer or 0,0
    game:draw()
    local image=game.canvas:newImageData()
    local pixels=image:getString()
    image:release()
    return pixels
  end
  local views={{73,471,232},{36,471,290},{36,462,431},{98,8,7},{169,8,16},{170,12,10},
    {99,27,43},{99,18,64},{37,467,462},{37,452,470}}
  local banner={[73]=true,[36]=true,[99]=true,[37]=true}
  for _,v in ipairs(views) do
    local map=v[1]
    place(map,v[2],v[3],"down")
    local clear=shot(4)
    assert((shot(4,1.2)~=clear)==(banner[map]==true),"wrong arrival banner on map "..map)
    local rolls,random,loveRandom=0,math.random,love.math.random
    math.random=function(...) rolls=rolls+1; return random(...) end
    love.math.random=function(...) rolls=rolls+1; return loveRandom(...) end
    local again=shot(4)
    math.random,love.math.random=random,loveRandom
    assert(rolls==0,"drawing map "..map.." used random numbers")
    assert(again==clear,"redrawing map "..map.." changed the picture")
    local draw=game.scene.weather.draw
    game.scene.weather.draw=function() end
    local dry=shot(4)
    game.scene.weather.draw=nil
    assert(game.scene.weather.draw==draw)
    assert((dry~=clear)==(map==37),map==37 and "no rain on Route 33" or "rain on map "..map)
    if map==37 then
      assert(shot(4+1/30)~=clear,"rain stands still")
      assert(shot(4)==clear,"rain is not repeatable")
    end
  end
  print("HeartGold south: six links both ways, saves, three closed edges, banners and rain passed")
end
