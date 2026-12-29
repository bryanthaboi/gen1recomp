-- Launch in a fresh black-test-* identity using a build with black-runtime/.
return function(game)
  local bit=require("bit")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(game.native,game.problem or "expected the Aletheia game core")
  local fs=love.filesystem
  local output=os.getenv("BLACK_FRAMES")
  local function snap(label)
    game:draw()
    local function export(canvas,suffix)
      if not output or os.getenv("BLACK_CAPTURE")~=label..suffix then return end
      local data=canvas:newImageData()
      local file=assert(io.open(output.."/"..label..suffix..".png","wb"))
      file:write(data:encode("png"):getString())
      file:close()
      data:release()
    end
    export(game.canvas,"")
    if game.dualScreen then export(game.bottom,"-lower") end
    print(("Black %s: %d / %d / %d / %d"):format(label,game.native.frame.frame,
      game.native.frame.root,game.native.frame.overlay,game.native.frame.zone))
  end
  local peak=0
  local function wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
      for i=0,game.native.frame.samples*2-1 do
        peak=math.max(peak,math.abs(game.native.sound[i]))
      end
    end
  end
  local function press(key)
    game:keypressed(key)
    wait(5)
    game:keyreleased(key)
    wait(14)
  end
  assert(game.dualScreen)
  snap("startup")
  wait(180)
  snap("boot")
  assert(game.native.frame.frame==180,"driver and cartridge clocks differ")
  assert(game.native.frame.samples>=547 and game.native.frame.samples<=548)
  wait(380)
  snap("opening")
  assert(peak>0,"silent opening")
  assert(game.audio.source and game.audio.queued>0,"LÖVE audio not queued")
  print("peak",peak,"queued",game.audio.queued)
  press("z")
  wait(220)
  snap("title")
  press("f5")
  assert(game.menu.recomp)
  snap("recomp")
  press("down")
  press("right")
  snap("zoom")
  press("f5")
  assert(not game.menu.recomp)
  press("f6")
  assert(not game.dualScreen)
  -- The title uses the LCD with the moving scene as its background.
  -- The logo can be on either screen. F7 must show the other LCD.
  local primary=game:singleIndex()
  press("f7")
  local other=game:singleIndex()
  assert(other==3-primary,("F7 kept LCD %d on sub %d"):format(primary,game.native.frame.sub))
  snap("single")
  press("f7")
  assert(game:singleIndex()==primary and not game.native.singleView.manual,
         "F7 did not restore the automatic layout")
  print("Black Native: F7",primary,other,game:singleIndex())
  press("f6")
  assert(game.dualScreen)
  game.speedOverride=nil
  game:keypressed("1")
  assert(game:logicSpeed()>1)
  game:keypressed("0")
  assert(game:logicSpeed()==1)
  game.speedOverride=1
  press("z")
  wait(120)
  snap("menu")
  print("Black Native: dual-screen boot, sound, inputs and settings passed",fs.getSaveDirectory())
end
