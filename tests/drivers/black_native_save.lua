-- An isolated LÖVE profile accepts a Black cartridge save at the menu.
return function(game)
  io.stdout:setvbuf("no")
  local fs=love.filesystem
  local Client=require("src.core.game5.native.Client")
  local path=assert(os.getenv("BLACK_TEST_SAVE"))
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(game.native,game.problem)
  local f=game.native.frame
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
    wait(n or 14)
  end
  local function touch(x,y,upper)
    local l,t,s=require("src.core.game4.Preferences").viewport(true)
    local a,b=l+2*s*x,t+2*s*(y+(upper and 0 or 192))
    game:mousepressed(a,b,1,false)
    wait(4)
    game:mousereleased(a,b,1)
  end
  local function source()
    local file=assert(io.open(path,"rb"))
    local s=file:read("*a")
    file:close()
    return s
  end
  local original=source()
  assert(#original==524288)
  local function drop()
    love.filedropped({getSize=function() return #original end,
      getFilename=function() return path end})
    wait(100)
  end
  game.speedOverride=1
  wait(560)
  assert(not pcall(Client.new,game.paths),"a second worker opened the same save")
  press("z",222)
  press("z",215)
  assert(game:atTitleMenu() and f.slot_count==0)
  drop()
  assert(game:atTitleMenu() and f.slot_count==1 and f.slot==1,game.hint)
  drop()
  assert(f.slot_count==2 and f.slot==2,game.hint)
  press("left",85)
  assert(f.slot==1)
  press("f3")
  local base="saves/black/full/saves/"
  assert(fs.read(base.."exports/Pokemon Black - Slot 1.sav")==original,game.hint)
  touch(187,91,false)
  wait(85)
  assert(f.slot==2)
  press("down",55)
  assert(f.title_cursor==1,"expected New Game")
  touch(125,75,true)
  wait(430)
  print("Continue",f.slot,f.badges,f.party,f.zone)
  assert(game:quickSaveAllowed() and f.slot==2)
  press("f1",225)
  local old=f.zone
  press("f2",310)
  assert(game:quickSaveAllowed() and f.zone==old and f.slot==2)
  assert(fs.read(base.."pokeblack.sav")==original and source()==original)
  press("escape",55)
  assert(game.mode=="menu" and not game:quickSaveAllowed())
  press("tab")
  assert(game.menu.recomp)
  press("f5")
  press("x",110)
  assert(game:quickSaveAllowed())
  local returned=false
  game.returnToLauncher=function() returned=true end
  press("f10")
  assert(not returned,"first exit key should warn about unsaved progress")
  press("f10")
  assert(returned)
  print("Black Native: profile exclusion, drop, export, slot switch, Continue and F1/F2 passed")
end
