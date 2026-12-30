-- Exercise the host menu through the same key and touch routes as a
-- player, with a real renderer, fixed-step clock and disposable options.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local SaveData=require("src.core.SaveData")
  local Prefs=require("src.core.game4.Preferences")
  local original=SaveData.loadOptions()
  local function tick(n)
    for _=1,n or 1 do game:update(1/60) end
  end
  local function tap(key)
    game:keypressed(key)
    game:keyreleased(key)
    tick()
  end
  local function click(x,y)
    local l,t,s=Prefs.viewport(game.dualScreen)
    game:mousepressed(l+2*x*s,t+2*(y+(game.dualScreen and 192 or 0))*s,1,false)
    tick()
  end
  local function draw(name)
    game:draw()
    local image=game.canvas:newImageData()
    if os.getenv("HEARTGOLD_CAPTURES") then
      local f=assert(io.open(".build/options-"..name..".png","wb"))
      local data=image:encode("png")
      f:write(data:getString())
      f:close()
      data:release()
    end
    local pixels=image:getString()
    image:release()
    return pixels
  end
  game.title=nil
  game.speedOverride=nil
  game:newGame(0,"Ethan")
  local p=game.player
  p.starter,p.level,p.map,p.x,p.z,p.dir=155,10,60,691,392,"down"
  p.bag,p.gear,p.dex,p.trainerCard,p.canSave,p.optionsButton=true,true,true,true,true,true
  game:place()
  game.areaTimer,game.fade=0,nil
  local opts=game.options
  opts.dualScreen=false
  opts.speedOverworld,opts.speedBattle,opts.speedMenu,opts.heartgoldZoom=1,1,1,0
  opts.performance="high"
  game:applyOptions(opts)
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  tick(30)
  local fit=draw("fit")
  -- The first field app can be opened from the touch display without
  -- entering Start or opening the party first.
  tap("f6")
  assert(game.dualScreen)
  draw("field_dual")
  click(44,116)
  assert(game.menu and game.menu.panel and game.menu.panel.pocket==1,"lower screen Bag")
  draw("bag_dual")
  click(48,16)
  assert(game.menu.panel.pocket==2,"Bag pocket touch")
  tap("x")
  tick(40)
  tap("x")
  tick(40)
  assert(not game.menu,"close Bag and field menu")
  tap("f6")
  assert(not game.dualScreen)
  tap("-")
  local survey=draw("survey")
  assert(opts.heartgoldZoom==-1 and game.scene.zoom<1 and survey~=fit,"zoom out")
  game:wheelmoved(0,1)
  assert(opts.heartgoldZoom==0 and Prefs.scale()==1,"wheel zoom")
  tap("4")
  assert(opts.heartgoldZoom==1 and Prefs.scale()>1,"cycle zoom")
  tap("-")
  tap("-")
  tap("1")
  tap("1")
  assert(game:logicSpeed()==3 and opts.speedBattle==3 and opts.speedMenu==3)
  local saved=SaveData.loadOptions()
  assert(saved.speedOverworld==3 and saved.zoom==-1,"persistent shared settings")
  local before,elapsed=game.time,0
  local update=game.audio.update
  function game.audio:update(dt,...)
    elapsed=elapsed+dt
    update(self,dt,...)
  end
  tick(20)
  assert(math.abs(game.time-before-1)<.02,"3x field clock")
  assert(math.abs(elapsed-1/3)<1e-5 and game.audio.source:getPitch()==1,"normal audio clock")
  game.audio.update=nil
  tap("0")
  tap("0")
  assert(game:logicSpeed()==1)
  tap("=")
  tap("escape")
  assert(game.menu and not game.menu.icons[8],"one options button")
  tick(20)
  draw("field")
  click(124,122)
  assert(game.menu.recomp,"Options touch")
  local page=game.menu.recomp
  local function enter(id)
    for i,row in ipairs(page:top().view) do if row.id==id then page:top().index=i end end
    tap("z")
    assert(#page.pages==2,id)
    draw(id:gsub("group.",""))
  end
  tick(20)
  draw("main")
  enter("group.speed")
  tap("down")
  tap("right")
  tap("x")
  assert(game.options.speedOverworld==2,"speed row")
  enter("group.extras")
  click(232,36)
  assert(game.options.tilt==1,"tilt row")
  click(122,36)
  click(232,60)
  assert(game.options.heartgoldZoom==1 and game.options.tilt==0,"zoom row")
  click(122,60)
  assert(game.options.heartgoldZoom==0,"restore fit")
  tap("x")
  enter("group.video")
  click(232,36)
  assert(game.dualScreen and SaveData.loadOptions().dualScreen,"dual layout persists")
  draw("dual")
  click(122,36)
  assert(not game.dualScreen,"touch target moves with the lower screen")
  tap("x")
  tap("x")
  tick(20)
  assert(game.menu and not game.menu.recomp,"return to the field menu")
  click(124,122)
  page=assert(game.menu.recomp,"Options opens again")
  page:top().index=#page:top().view
  assert(page:top().view[page:top().index].id=="launcher","last row")
  tap("z")
  assert(not game.menu and game.prompt and game.dialog,"ask before leaving for the launcher")
  while not game.no do tap("down") end
  while game.dialog do tap("z") end
  assert(not game.dialog and not game.title,"stay")
  game:applyOptions(original)
  assert(game:writeOptions())
  print("HeartGold options: lower-screen Bag, Options, speed, zoom, touch, persistence and clocks passed")
end
