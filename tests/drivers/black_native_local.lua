-- Partner profile and control routing. This driver works against the real
-- packaged application. Use a black-test-* profile, never a player's saves.
return function(game)
  io.stdout:setvbuf("no")
  local fs=love.filesystem
  local path=assert(os.getenv("BLACK_TEST_SAVE"))
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(game.native,game.problem)
  assert(not love.audio or love.audio.getVolume()==0,"run with POKEPORT_BACKGROUND=1")
  local function wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  local function press(key,n)
    game:keypressed(key)
    wait(4)
    game:keyreleased(key)
    wait(n or 17)
  end
  local function boot()
    wait(560)
    press("z",222)
    press("z",215)
    assert(game:atTitleMenu())
  end
  local home="saves/black/full/saves/pokeblack.sav"
  local original=fs.read(home)
  local primary=game.native
  game.speedOverride=1
  boot()
  press("f8")
  assert(game.peer==primary and game.player==2,"F8 did not open a second console")
  local partner=game.native
  boot()
  assert(partner.paths.data==primary.paths.data and partner.paths.profile~=primary.paths.profile)
  if partner.frame.slot_count==0 then
    love.filedropped({getSize=function() return 524288 end,
      getFilename=function() return path end})
    wait(138)
  end
  assert(partner.frame.slot_count==1 and game:atTitleMenu())
  press("z",295)
  for _=1,5 do
    if game:quickSaveAllowed() then break end
    press("x",115)
  end
  if not game:quickSaveAllowed() then press("z",400) end
  assert(game:quickSaveAllowed())
  game:draw()
  local zone=partner.frame.zone
  local tick=partner.frame.frame
  print("Partner",zone,partner.frame.party,tick)
  press("f8")
  assert(game.native==primary and game:atTitleMenu() and partner.frame.frame>tick)
  assert(game.player==1)
  press("f5")
  press("tab")
  local root=game.menu.recomp:top()
  local row
  for i,r in ipairs(root.view) do if r.id=="localPlay" then row=i end end
  assert(row,"local play not visible")
  for i=2,row do press("down") end
  press("z")
  assert(game.native==partner and game.player==2 and partner.frame.zone==zone)
  assert(game:quickSaveAllowed() and not game.menu.recomp)
  press("f1",239)
  assert(game:quickSaveAllowed() and fs.read(home)==original)
  press("f9")
  assert(game.peer and game.closeTime)
  press("f9")
  assert(not game.peer and game.native==primary and game:atTitleMenu())
  assert(primary.input.radio_size==0)
  assert(fs.read(home)==original)
  print("Black Native: muted, two local profiles, display, F8, menu switching, saves and F9 passed")
end
