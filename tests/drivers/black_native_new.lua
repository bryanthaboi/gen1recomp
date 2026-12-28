-- A real, new save through the packaged launcher and LÖVE input paths.
-- Use a fresh POKEPORT_IDENTITY=black-test-* to leave player data alone.
return function(game)
  io.stdout:setvbuf("no")
  local bit=require("bit")
  local c=require("src.core.game5.native.Client").bind()
  local view=require("src.core.game4.Preferences")
  local Walk=require("src.core.game5.native.Walk")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(game.native,game.problem)
  local f=game.native.frame
  local function snap(id)
    print(id,f.frame,f.root,f.overlay,f.zone,f.x,f.z,f.party,f.flags)
    game:draw()
    local dir=os.getenv("BLACK_FRAMES")
    if dir then
      for i,canvas in ipairs({game.canvas,game.bottom}) do
        local name=id.."-"..i
        if os.getenv("BLACK_CAPTURE")==name then
          local pix=canvas:newImageData()
          local file=assert(io.open(dir.."/"..name..".png","wb"))
          file:write(pix:encode("png"):getString())
          file:close()
          pix:release()
        end
      end
    end
  end
  local function wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  local function press(key)
    game:keypressed(key)
    wait(4)
    game:keyreleased(key)
    wait(12)
  end
  local function touch(x,y,upper)
    local l,t,s=view.viewport(true)
    local px,py=l+2*s*x,t+2*s*(y+(upper and 0 or 192))
    game:mousepressed(px,py,1,false)
    wait(5)
    game:mousereleased(px,py,1)
    wait(12)
  end
  local function mash(n,stop)
    for _=1,n do
      if stop and stop() then return end
      press("z")
    end
  end
  local function idle() return game:quickSaveAllowed() end
  local function fieldTap(x,z,h)
    local a,b=Walk.project(f,x,z,h)
    local k=game.field.zoom
    touch(128+k*(a-128),96+k*(b-96-(h and 8 or 0)),true)
  end
  assert(game.dualScreen)
  game.speedOverride=1
  wait(560)
  press("z")
  wait(202)
  press("z")
  wait(210)
  snap("title")
  press("z")
  mash(94)
  snap("professor")
  press("z")
  wait(300)
  mash(4)
  wait(300)
  press("z")
  wait(175)
  press("z")
  wait(175)
  snap("keyboard")
  for _,p in ipairs({{143,52},{159,52},{47,76},{47,52},{95,52},{143,76},{175,76},{199,171}}) do
    touch(p[1],p[2])
  end
  mash(345,idle)
  wait(18)
  snap("bedroom")
  assert(idle() and f.zone==391 and f.x==5 and f.z==6,"expected to be by the gift box")
  press("f1")
  wait(200)
  assert(idle() and game.hint=="Game saved." or love.filesystem.getInfo(
    "saves/black/full/saves/pokeblack.sav").size==524288)
  press("=")
  wait(8)
  fieldTap(6,7)
  wait(65)
  snap("moved")
  assert(idle() and f.x==6 and f.z==7,"upper screen movement failed")
  press("f2")
  wait(340)
  snap("restored")
  assert(idle() and f.zone==391 and f.x==5 and f.z==6,"field load failed")
  press("escape")
  wait(50)
  snap("field-menu")
  assert(not idle() and bit.band(f.flags,c.BLACK_IN_GAME)~=0)
  press("x")
  wait(85)
  assert(idle())
  fieldTap(5,8,8)
  wait(80)
  snap("gift")
  assert(f.z==7 and not idle() and f.direction==1,"gift interaction failed")
  mash(19)
  wait(320)
  assert(f.overlay==223,"starter selector")
  touch(129,72)
  wait(80)
  snap("starter")
  touch(124,178)
  wait(80)
  mash(230,function() return f.battle_screen==1 and f.battle_busy==0 end)
  wait(18)
  snap("bianca")
  assert(f.battle_screen==1 and f.party==1)
  touch(124,92)
  wait(36)
  assert(f.battle_screen==2)
  snap("moves")
  touch(55,50)
  wait(130)
  snap("tackle")
  assert(f.battle_screen~=2)
  print("Black Native: new game, menu, zoom, taps, save, reload, starter and first battle passed")
end
