-- The on-screen buttons over the real game, at the sizes of a phone and a
-- tablet, with one and two screens. Use a fresh, imported test identity.
--   POKEPORT_TOUCH=1 HG_TOUCH_OUT=/out/touch hg-driver tests/drivers/heartgold_touch.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_TOUCH_OUT"),"set HG_TOUCH_OUT")
  local U=require("tests.drivers.util")
  local Input=require("src.core.Input")
  local Pad=require("src.core.TouchControls")
  local Profile=require("src.core.game4.Profile")
  game.strict=true
  assert(game.touchControls==Pad and Pad:visible(),"run with POKEPORT_TOUCH=1")
  local function size(w,h)
    assert(love.window.updateMode(w,h,{resizable=true}))
    U.wait(3)
  end
  local function shot(name) U.shot(game,out.."/"..name..".png"); U.wait(2) end
  local function press(name) local z=Pad:layout()[name]; game:touchpressed(name,z.cx,z.cy) end
  local function lift(name) game:touchreleased(name,0,0) end
  local function tap(name) press(name); U.wait(2); lift(name); U.wait(2) end
  size(475,751)
  shot("title")
  game.title=nil
  game.world.random=function() return 100 end -- no wild battles
  local p=Profile.new(0,"Ethan")
  p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
  p.trainers=setmetatable({},{__index=function() return true end})
  game.player=p
  game:place()
  game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
  p.map,p.x,p.z,p.dir=73,467,263,"right"
  game.fade,game.areaTimer,game.toastTimer=nil,0,0
  for _,v in ipairs({{"phone",475,751},{"tablet",932,704},{"wide",844,390}}) do
    size(v[2],v[3])
    shot(v[1])
    game:keypressed("f6"); U.wait(3)
    shot(v[1].."-dual")
    game:keypressed("f6"); U.wait(3)
  end
  size(475,751)
  -- Walk with a finger, and slide it to turn.
  local x,z=p.x,p.z
  local d=Pad:layout().dpad
  game:touchpressed(1,d.cx+d.w*0.4,d.cy)
  U.wait(40)
  shot("walking")
  assert(p.x>x,"the d-pad did not walk right")
  game:touchmoved(1,d.cx-d.w*0.4,d.cy)
  U.wait(60)
  game:touchreleased(1,0,0)
  assert(p.dir=="left","sliding did not turn")
  U.wait(30)
  x,z=p.x,p.z
  U.wait(20)
  assert(p.x==x and p.z==z,"still walking after the finger left")
  -- Tap to walk. Find the pixel of a tile the way a finger would.
  local Route=require("src.core.game4.field.Route")
  local Prefs=require("src.core.game4.Preferences")
  local function aim(tx,tz,up)
    local gx,gy,s=game.scene:project(tx*16+8,game.world:height(p.map,tx,tz,p.y),tz*16+8)
    local left,top,scale=Prefs.viewport(game.dualScreen)
    return left+gx*scale,top+(gy-(up or 0)*s)*scale
  end
  local function tapTile(tx,tz,up)
    local wx,wy=aim(tx,tz,up)
    local t0=love.timer.getTime()
    game:touchpressed(2,wx,wy); game:touchreleased(2,wx,wy)
    return (love.timer.getTime()-t0)*1000
  end
  local function settle(n)
    for _=1,n or 600 do
      U.wait(1)
      if not game.route and not game.motion then return end
    end
    error("still walking")
  end
  -- Every tile on the picture is found again from its own pixel.
  local seen,wrong=0,0
  for dz=-4,3 do for dx=-6,6 do
    local tx,tz=p.x+dx,p.z+dz
    local gx,gy=game.scene:project(tx*16+8,game.world:height(p.map,tx,tz,p.y),tz*16+8)
    local goal=Route.pick(game,gx,gy)
    if goal and not goal.use and not goal.warp then
      seen=seen+1
      if goal.x~=tx or goal.z~=tz then wrong=wrong+1 end
    end
  end end
  print(("tiles found from their pixels: %d of %d"):format(seen-wrong,seen))
  for _,dual in ipairs({false,true}) do
    if game.dualScreen~=dual then game:keypressed("f6"); U.wait(3) end
    if dual then
      -- Open Options on the lower screen, then return to the field menu.
      p.optionsButton=true
      local left,top,scale=Prefs.viewport(true)
      local function lower(x,y)
        game:touchpressed(3,left+2*x*scale,top+(384+2*y)*scale)
        game:touchreleased(3,0,0)
      end
      lower(124,118)
      U.wait(2)
      assert(game.menu and game.menu.options,"Options did not open")
      lower(212,180) -- Quit
      U.wait(24)
      assert(game.menu and not game.menu.options,"did not return to the field menu")
    end
    local tx,tz
    for r=6,2,-1 do for _,c in ipairs({{r,0},{-r,0},{r,-1},{-r,-1},{2,-r},{-2,-r}}) do
      if not tx and game.world:canStand(p.map,p.x+c[1],p.z+c[2],nil,{y=p.y}) and c[2]>=-4 then tx,tz=p.x+c[1],p.z+c[2] end
    end end
    local ms=tapTile(tx,tz)
    assert(not game.menu,"the field tap did not close the menu")
    assert(game.route,"the tap planned nothing")
    U.wait(12)
    shot("tap-walk"..(dual and "-dual" or ""))
    settle()
    -- Somebody may have walked onto the tile meanwhile.
    local taken
    for _,o in ipairs(game.world:objects(p.map)) do taken=taken or o.x==tx and o.z==tz end
    assert(p.x==tx and p.z==tz or taken and math.abs(p.x-tx)+math.abs(p.z-tz)==1,("walked to %d,%d instead of %d,%d"):format(p.x,p.z,tx,tz))
    print(("walked to a tapped tile in %.1f ms of planning"):format(ms))
  end
  -- The person nearby, by the head, with two screens.
  local who
  for _,o in ipairs(game.world:objects(p.map)) do
    if o.script>0 and o.script<8800 and math.abs(o.x-p.x)<=7 and o.z-p.z>=-5 and o.z-p.z<=3 then who=who or o end
  end
  assert(who,"nobody to talk to")
  tapTile(who.x,who.z,16)
  U.wait(6)
  shot("tap-person-dual")
  settle()
  U.wait(30)
  assert(game.dialog or game.events.thread,"no conversation")
  shot("tap-talk-dual")
  for _=1,40 do
    if game:roaming() then break end
    local left,top,scale=Prefs.viewport(true)
    game:touchpressed(3,left+256*scale,top+100*scale); game:touchreleased(3,0,0)
    U.wait(12)
  end
  assert(game:roaming(),"taps did not end the conversation")
  -- The longest search: somewhere that can't be reached.
  local worst=0
  for _,c in ipairs({{-6,-4},{6,-4},{0,-5},{-6,2},{6,2}}) do
    worst=math.max(worst,tapTile(p.x+c[1],p.z+c[2])); game.route=nil
    U.wait(30)
  end
  print(("slowest plan %.1f ms"):format(worst))
  -- Through a door, and out again over the mat.
  local town=p.map
  local door
  for dz=-6,2 do for dx=-7,7 do
    local x,z=p.x+dx,p.z+dz
    if not door and game.world:leadsOut(p.map,x,z) and game.world:warp(p.map,x,z) then door={x,z} end
  end end
  if door then
    tapTile(door[1],door[2])
    for _=1,900 do U.wait(1); if p.map~=town and not game.motion and game:roaming() then break end end
    assert(p.map~=town,"did not go through the door")
    U.wait(20)
    shot("inside-dual")
    local inside=p.map
    local mat
    for dz=-3,3 do for dx=-3,3 do
      if not mat and game.world:leadsOut(p.map,p.x+dx,p.z+dz) then mat={p.x+dx,p.z+dz} end
    end end
    tapTile(mat[1],mat[2])
    for _=1,900 do U.wait(1); if p.map~=inside and not game.motion and game:roaming() then break end end
    assert(p.map==town,"did not leave over the mat")
    print("in and out of a building")
  else print("no door in sight") end
  game:keypressed("f6"); U.wait(3)
  tap("start")
  assert(game.menu,"Start did not open the menu")
  shot("menu")
  tap("b")
  U.wait(10)
  assert(not game.menu,"B did not close the menu")
  tap("hotbar")
  shot("key-bar")
  tap("hotbar")
  -- RECOMP options.
  game:action("escape"); U.wait(3)
  game.menu.recomp=require("src.core.game4.Recomp").new(game)
  local ids={}
  for _,row in ipairs(game.menu.recomp:top().view) do ids[row.id]=true end
  assert(ids.touchControls and ids.haptics and ids.hotbar,"touch rows missing from RECOMP")
  shot("options")
  tap("b"); tap("b"); U.wait(10)
  print("HeartGold touch: buttons, taps, key bar, options and three window shapes passed")
end
