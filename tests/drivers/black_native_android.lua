-- Use the guest's real worker and cartridge, replacing only the Android
-- file provider. The supplied checkpoint remains a read-only input.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(os.getenv("ALSOFT_DRIVERS")=="null")
  local fs=love.filesystem
  local input=assert(io.open(assert(os.getenv("BLACK_TEST_SAVE")),"rb"))
  local source=input:read("*a")
  input:close()
  assert(#source==524288 and game.native)
  local f=game.native.frame
  local function wait(count)
    for i=1,count do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  local function advance(delay)
    love.keypressed("z","z",false)
    wait(4)
    love.keyreleased("z","z")
    wait(delay)
  end
  game.android,game.speedOverride=true,1
  local function toolbar(x)
    game:draw()
    local v=game.androidView
    assert(v.bar>0)
    local a,b=v.bx+x*v.bar,v.by+12*v.bar
    love.touchpressed(1,a,b)
    love.touchreleased(1,a,b)
  end
  wait(560)
  advance(222)
  advance(215)
  assert(game:atTitleMenu() and f.slot_count==0)
  local copy
  love.system.pickFile=function(kind)
    assert(kind=="sav")
    return fs.write("picked_save.sav",source)
  end
  love.system.createFile=function(name,root)
    assert(name=="Pokemon Black - Slot 1.sav" and root==fs.getSaveDirectory())
    copy=fs.read("pending_export.sav")
    return fs.write("export_done.flag","ok")
  end
  toolbar(40)
  wait(100)
  assert(f.slot_count==1 and f.slot==1 and not game.androidFile,game.hint)
  assert(not fs.getInfo("picked_save.sav"))
  game:toggleScreens(true)
  toolbar(130)
  wait(25)
  assert(copy==source and not game.androidFile,game.hint)
  assert(not fs.getInfo("pending_export.sav"))
  toolbar(215)
  wait(2)
  assert(game.menu.recomp)
  love.keypressed("escape","acback",false)
  love.keyreleased("escape","acback")
  assert(not game.menu.recomp and game:atTitleMenu())
  print("Black Android: real slot import, byte-identical export and Back passed with a simulated document picker")
end
