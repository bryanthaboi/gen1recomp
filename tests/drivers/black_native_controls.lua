-- Start in a fresh black-test-controls-* LÖVE profile, with BLACK_TEST_SAVE
-- pointing at a quiet field checkpoint. Both returns use the real launcher.
return function(game)
  io.stdout:setvbuf("no")
  local fs=love.filesystem
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-controls%-"))
  assert(os.getenv("POKEPORT_BACKGROUND")=="1" and os.getenv("ALSOFT_DRIVERS")=="null")
  assert(not love.audio or love.audio.getVolume()==0)
  local marker="black-controls-test.txt"
  local phase=fs.read(marker)
  if game.launcher then
    assert(game.tab=="black" and game.ready.black,"return did not restore Black")
    for _=1,3 do coroutine.yield() end
    if phase=="finished" then
      fs.remove(marker)
      print("Black Native: muted launcher, remaps, field menu, save guards and both returns passed")
      return
    end
    assert(phase=="launcher","unexpected launcher")
    assert(fs.write(marker,"reopened"))
    game:gamepadpressed(nil,"start")
    for _=1,480 do coroutine.yield() end
    error("Start did not launch Black")
  end
  assert(game.native,game.problem)
  local f=game.native.frame
  local function wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  local function press(key,n)
    love.keypressed(key,key,false)
    wait(3)
    love.keyreleased(key,key)
    wait(n or 14)
  end
  local function row(id)
    local page=game.menu.recomp:top()
    local list=page.view or page.items
    for i,r in ipairs(list) do
      if (r.id or r.button and r.button.id)==id then
        for _=1,#list do
          if page.index==i then break end
          press(page.index<i and "down" or "up",1)
        end
        assert(page.index==i,"failed to focus "..id)
        game:draw()
        return r
      end
    end
    error("missing control "..id)
  end
  game.speedOverride=1
  wait(560)
  press("z",222)
  press("z",215)
  assert(game:atTitleMenu(),"title menu unavailable")
  if phase=="reopened" then
    assert(game.input.keyBindings.j=="dsx" and game.input.padBindings.y=="dsx")
    assert(game.input.padBindings.x=="dsy")
    assert(f.slot_count==1 and f.slot==1)
    print("Black launcher reopened with saved bindings and slot")
  else
    assert(not phase,"use a fresh test identity")
    if f.slot_count==0 then
      local path=assert(os.getenv("BLACK_TEST_SAVE"))
      love.filedropped({getSize=function() return 524288 end,getFilename=function() return path end})
      wait(122)
    end
    assert(game:atTitleMenu() and f.slot_count==1)
  end
  if f.title_cursor~=0 then press("up",66) end
  assert(f.title_rows[f.title_cursor]==0,"Continue not selected")
  press("z",295)
  -- The game may ask whether to turn on the C-Gear.
  for _=1,5 do
    if game:quickSaveAllowed() then break end
    press("x",115)
  end
  if not game:quickSaveAllowed() then press("z",400) end
  print("Field",f.zone,f.x,f.z,f.flags,f.root)
  assert(game:quickSaveAllowed(),"use a quiet field save")
  if phase=="reopened" then
    press("j",65)
    assert(game.mode=="menu","remapped X did not open the field menu")
    press("x",115)
    assert(game:quickSaveAllowed())
    if f.zone==253 and f.x==156 then
      press("=")
      wait(9)
      local view=require("src.core.game4.Preferences")
      local wx,wy,scale=view.viewport(true)
      local zoom=game.native.displayZoom
      local sx,sy=require("src.core.game5.native.Walk").project(f,159,47)
      local x=wx+scale*2*(128+zoom*(sx-128))
      local y=wy+scale*2*(96+zoom*(sy-96))
      game:mousepressed(x,y,1,false)
      game:mousereleased(x,y,1)
      wait(135)
      assert(game:quickSaveAllowed() and f.x==159 and f.z==47,"zoomed click missed")
      print("Zoomed upper-screen click",zoom,f.x,f.z)
      press("-")
    end
    press("f6")
    assert(not game.dualScreen)
    press("f7")
    assert(game:singleIndex()==2)
    press("f6")
    assert(game.dualScreen)
    love.keypressed("f1","f1",false)
    assert(game:submit(true,true))
    love.keyreleased("f1","f1")
    love.keypressed("f10","f10",false)
    assert(game.native.busy and not game.leaving and game.pendingExit~=nil)
    wait(4)
    assert(game.saving)
    press("f10",1)
    press("f10",1)
    assert(not game.exitTime and not game.leaving)
    wait(265)
    assert(game:quickSaveAllowed())
    press("f10")
    love.keypressed("f10","f10",true)
    assert(game.exitTime and not game.leaving)
    assert(fs.write(marker,"finished"))
    press("f10")
    assert(game.leaving)
  else
    press("escape",55)
    assert(game.mode=="menu")
    press("tab")
    assert(game.menu.recomp)
    row("controls")
    press("z")
    press("p")
    local reset=game.menu.recomp:top()
    assert(reset.labels and reset.index==2)
    press("up")
    press("z",25)
    assert(row("start").label=="MENU")
    assert(row("dsstart").right=="P/RS")
    assert(row("dsy").right=="V/Y")
    assert(row("dsx").right=="C/X")
    press("z")
    press("j")
    assert(row("dsx").right=="J/X")
    press("z")
    love.gamepadpressed(nil,"y")
    wait(1)
    love.gamepadreleased(nil,"y")
    wait(1)
    assert(row("dsx").right=="J/Y" and row("dsy").right=="V/X")
    press("f5")
    assert(not game.menu.recomp and game.input.keyBindings.j=="dsx")
    press("x",115)
    assert(game:quickSaveAllowed())
    love.gamepadpressed(nil,"y")
    wait(5)
    love.gamepadreleased(nil,"y")
    wait(72)
    assert(game.mode=="menu","remapped pad failed")
    press("x",115)
    press("f5")
    press("tab")
    row("returnToLauncher")
    press("z")
    local prompt=game.menu.recomp:top()
    assert(prompt.labels and prompt.index==2)
    game:draw()
    press("z",25)
    assert(not game.leaving and game.menu.recomp:top()~=prompt)
    press("z")
    press("up")
    assert(fs.write(marker,"launcher"))
    press("z",25)
    assert(game.leaving)
  end
  for _=1,60 do coroutine.yield() end
  error("launcher did not take control")
end
