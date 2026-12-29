-- Drive the packaged game through the same key and touch callbacks as a
-- player. Keep test saves, settings and screenshots in isolated profiles.
return function(game)
  io.stdout:setvbuf("no")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(os.getenv("POKEPORT_BACKGROUND")=="1")
  assert(not love.audio or love.audio.getVolume()==0,"test must run muted")
  assert(game.native,game.problem)
  local view=require("src.core.game4.Preferences")
  local f=game.native.frame
  local host={frame=f}
  function host.wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  function host.press(key,n)
    game:keypressed(key)
    host.wait(4)
    game:keyreleased(key)
    host.wait(n or 14)
  end
  function host.touch(x,y,upper,n)
    if game.android then game:draw() end
    local l,t,s=view.viewport(game.dualScreen)
    local offset=game.dualScreen and not upper and 192 or 0
    local px,py=l+2*s*x,t+2*s*(y+offset)
    local v=game.androidView
    if v then
      px,py=v.x+px*v.k,v.y+py*v.k
      love.touchpressed(1,px,py)
      host.wait(4)
      love.touchreleased(1,px,py)
    else
      game:mousepressed(px,py,1,false)
      host.wait(4)
      game:mousereleased(px,py,1)
    end
    host.wait(n or 14)
  end
  function host.saveCanvas(canvas,name)
    local dir=os.getenv("BLACK_FRAMES")
    if not dir then return end
    local sample=os.getenv("BLACK_CAPTURE")
    if sample~=name then return end
    local pixels=canvas:newImageData()
    local file=assert(io.open(dir.."/"..name..".png","wb"))
    file:write(pixels:encode("png"):getString())
    file:close()
    pixels:release()
  end
  function host.snap(name)
    print(name,f.frame,f.root,f.overlay,f.flags,f.zone,f.x,f.z)
    game:draw()
    host.saveCanvas(game.canvas,name.."-1")
    if game.dualScreen then host.saveCanvas(game.bottom,name.."-2") end
  end
  function host.title()
    game.speedOverride=1
    host.wait(560)
    host.press("z",222)
    host.press("z",215)
    assert(game:atTitleMenu())
    if f.slot_count==0 then
      local path=assert(os.getenv("BLACK_TEST_SAVE"))
      love.filedropped({getSize=function() return 524288 end,getFilename=function() return path end})
      host.wait(145)
    end
    assert(game:atTitleMenu() and f.slot_count>0,game.hint)
  end
  function host.continueSingle()
    local C=require("src.core.game5.native.Client").bind()
    local bit=require("bit")
    assert(not game.dualScreen and game:atTitleMenu())
    assert(f.title_rows[f.title_cursor]==0,"expected Continue")
    host.touch(125,f.title_y+49,true,302)
    if bit.band(f.flags,C.BLACK_FIELD_CHOICE)~=0 and f.root==88 then
      -- No to turning the C-Gear on, then Yes to staying offline.
      host.touch(218,128,true,91)
      assert(bit.band(f.flags,C.BLACK_FIELD_CHOICE)~=0 and f.root==88,"C-Gear confirmation")
      host.touch(218,112,true,365)
    end
    for _=1,240 do
      if game:quickSaveAllowed() then break end
      host.wait(1)
    end
    host.wait(66)
    assert(game:quickSaveAllowed(),"Continue did not return to the field")
  end
  return host
end
