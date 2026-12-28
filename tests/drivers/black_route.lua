return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  -- The OrbStack reference DS clock runs in June. Match its season
  -- without changing the host clock or the player's options.
  if os.getenv("BLACK_REFERENCE") then
    local date=os.date
    os.date=function(fmt,...)
      local value=date(fmt,...)
      if fmt=="*t" then value.month,value.hour,value.min=6,12,0 end
      return value
    end
  end
  local output=os.getenv("BLACK_FRAMES")
  local function saveImage(label,target)
    local data = target:newImageData()
    if output then
      local png = assert(io.open(output.."/"..label..".png","wb"))
      png:write(data:encode("png"):getString())
      png:close()
    end
    data:release()
  end
  local function snap(label)
    game:draw()
    saveImage(label,game.canvas)
    if game.dualScreen then saveImage(label.."-lower",game.bottom) end
    coroutine.yield()
  end
  assert(game.dualScreen)
  if os.getenv("BLACK_MUTED_HOST") then
    assert(game.host.musicVol==0 and game.host.sfxVol==0,"expected muted shared levels")
    assert(game.audio.musicGain==4/7 and game.audio.sfxGain==4/7,"Black mixer defaults")
  end
  if os.getenv("BLACK_CONTINUE") then
    game:press("a")
    game:press("a")
    for _=1,23 do game:update(0.1) end
    assert(game.mode=="titlesave" and game.continue)
    snap("continue")
    game:press("a")
    assert(game.mode=="startrow")
    for _=1,30 do game:update(1/60) end
    assert(game.mode=="season")
    for _=1,44 do game:update(0.1) end
    assert(game.mode=="field" and game.player.map=="route" and #game.player.party==2)
    snap("resumed")
    game:keypressed("f6")
    assert(not game.dualScreen)
    snap("single")
    game:keypressed("f6")
    assert(game.dualScreen)
    local x,y,s=require("src.core.game4.Preferences").viewport(true)
    game:mousepressed(x+2*s*60,y+2*s*(192+44),1,false)
    assert(game.mode=="menu","tap the lower panel to open the field menu")
    game:mousepressed(x+2*s*60,y+2*s*(192+44),1,false)
    for _=1,14 do game:update(1/60) end
    assert(game.mode=="party","lower touch menu")
    game:press("b")
    for _=1,14 do game:update(1/60) end
    assert(game.mode=="field")
    if os.getenv("BLACK_SETTINGS") then
      game.speedOverride=nil
      local function tap(px,py)
        local left,top,scale=require("src.core.game4.Preferences").viewport(game.dualScreen)
        game:mousepressed(left+2*scale*px,top+2*scale*(py+(game.dualScreen and 192 or 0)),1,false)
      end
      game:press("start")
      tap(52,180)
      assert(game.menu.recomp)
      snap("recomp")
      tap(204,36)
      tap(232,36)
      tap(232,60)
      tap(232,60)
      snap("speed")
      tap(216,180)
      tap(236,60)
      assert(game.host.zoom==1 and game.field.zoom>1)
      tap(224,84)
      assert(not game.dualScreen)
      snap("single-recomp")
      tap(224,84)
      for _=1,4 do game:press("down") end
      tap(190,156)
      tap(146,36)
      tap(146,60)
      local level=os.getenv("BLACK_MUTED_HOST") and 3 or 6
      assert(game.host.blackMusicVol==level and game.host.blackSfxVol==level)
      assert(math.abs(game.audio.source:getVolume()-level/7)<0.001)
      snap("audio")
      tap(216,180)
      for _=1,3 do game:press("up") end
      tap(190,108)
      snap("controls")
      game:press("start")
      snap("reset-controls")
      game:press("b")
      for _=1,20 do game:update(1/60) end
      game:press("b")
      tap(144,180)
      snap("more")
      game:press("b")
      game:press("b")
      assert(game.mode=="field" and game:logicSpeed()==2)
      snap("zoom")
      game:keypressed("1")
      assert(game:logicSpeed()==3)
      snap("hotkey")
      game:keypressed("f1")
      assert(game.hint=="Game saved")
      local saved=game.player.playtime
      game:update(1/60)
      assert(game.player.playtime>saved)
      game:keypressed("f2")
      assert(game.hint=="Game loaded" and math.abs(game.player.playtime-saved)<0.0001)
      assert(game.player.map=="route" and #game.player.party==2)
      snap("loaded")
      print("PASS Black RECOMP via lower-screen taps, single screen, audio, speed and zoom")
    end
    print("PASS Black Continue in a new process")
  else
    require("tests.support.black_route")(game,tonumber(os.getenv("BLACK_CHOICE")) or 1,snap)
  end
end
